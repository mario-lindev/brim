import AppKit
import SwiftUI

/// Everything the island views read, created once.
final class Models {
    let island = IslandState()
    let media = MediaModel()
    let battery = BatteryModel()
    let calendar = CalendarModel()
    let shelf = ShelfModel()
    let clipboard = ClipboardModel()
    let timer = TimerModel()
    let vault = VaultModel()
    let face = FaceModel()
    lazy var macUnlock = MacUnlockModel(face: face)

    func inject<V: View>(_ v: V) -> some View {
        v.environmentObject(island).environmentObject(media).environmentObject(battery)
            .environmentObject(calendar).environmentObject(shelf).environmentObject(clipboard)
            .environmentObject(timer).environmentObject(vault).environmentObject(face)
            .environmentObject(macUnlock)
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let m = Models()
    private var panel: NotchPanel!
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var poll: Timer?

    private var hoverSince: Date?
    private var leftSince: Date?
    private var dragBaseline = NSPasteboard(name: .drag).changeCount
    /// `--open <tab>` keeps the island open on that tab (for screenshots and review).
    private var pinned = false

    private let panelSize = CGSize(width: 780, height: 300)

    func applicationDidFinishLaunching(_ note: Notification) {
        makePanel()
        makeStatusItem()

        m.media.start()
        m.battery.start()
        m.calendar.start()
        m.clipboard.start()
        m.macUnlock.start()

        m.battery.onPowerChange = { [weak self] plugged in
            guard let self, Prefs.bool(Prefs.showBattery) else { return }
            let b = self.m.battery
            self.m.island.flash(Transient(symbol: plugged ? "bolt.fill" : "battery.75percent",
                                          text: "\(b.percent)%",
                                          tint: plugged ? Color(red: 0.36, green: 0.86, blue: 0.47) : .white))
        }
        m.timer.onFinish = { [weak self] in
            NSSound(named: "Tink")?.play()
            self?.m.island.flash(Transient(symbol: "checkmark", text: "Done", tint: Theme.accent), for: 5)
        }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }

        poll = Timer(timeInterval: 1.0 / 40, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.track() }
        }
        RunLoop.main.add(poll!, forMode: .default)

        let a = CommandLine.arguments
        if let i = a.firstIndex(of: "--open"), i + 1 < a.count, let tab = IslandTab(rawValue: a[i + 1]) {
            pinned = true
            m.island.tab = tab
            expand()
        }
        if a.contains("--settings") { openSettings() }
        if let i = a.firstIndex(of: "--capture"), i + 1 < a.count {
            let path = a[i + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                self?.captureWindow(to: path)
                NSApp.terminate(nil)
            }
        }
    }

    private static func findScroll(_ v: NSView) -> NSScrollView? {
        if let s = v as? NSScrollView { return s }
        for c in v.subviews { if let s = findScroll(c) { return s } }
        return nil
    }

    /// Writes the live island window to a PNG (the real view hierarchy, text fields included).
    private func captureWindow(to path: String) {
        let window: NSWindow = settingsWindow?.isVisible == true ? settingsWindow! : panel
        if CommandLine.arguments.contains("--scroll-end"),
           let sv = window.contentView.flatMap({ Self.findScroll($0) }), let doc = sv.documentView {
            doc.scroll(NSPoint(x: 0, y: doc.isFlipped ? doc.bounds.height : 0))
            sv.displayIfNeeded()
        }
        guard let v = window.contentView,
              let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    // MARK: Window

    private func makePanel() {
        panel = NotchPanel(contentRect: CGRect(origin: .zero, size: panelSize),
                           styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)

        let root = m.inject(IslandView(openSettings: { [weak self] in self?.openSettings() }))
        let host = NSHostingView(rootView: AnyView(root))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.orderFrontRegardless()
    }

    /// The screen with a notch, or the main screen.
    private var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    private func place() {
        let s = screen
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            m.island.notch = CGSize(width: s.frame.width - l.width - r.width, height: s.safeAreaInsets.top)
        } else {
            m.island.notch = CGSize(width: 185, height: max(24, s.frame.maxY - s.visibleFrame.maxY))
        }
        panel.setFrame(CGRect(x: s.frame.midX - panelSize.width / 2, y: s.frame.maxY - panelSize.height,
                              width: panelSize.width, height: panelSize.height), display: true)
    }

    /// The island's current outline in screen coordinates.
    private func islandRect() -> CGRect {
        let wing = m.island.wing(media: m.media, timer: m.timer)
        let size = Metrics.size(expanded: m.island.expanded, hasWing: wing != nil, notch: m.island.notch)
        let f = screen.frame
        return CGRect(x: f.midX - size.width / 2, y: f.maxY - size.height, width: size.width, height: size.height)
    }

    // MARK: Hover and drag tracking

    private func track() {
        let p = NSEvent.mouseLocation
        let island = m.island
        let buttonDown = NSEvent.pressedMouseButtons & 1 == 1
        let dragCount = NSPasteboard(name: .drag).changeCount
        if !buttonDown { dragBaseline = dragCount }
        let draggingFile = buttonDown && dragCount != dragBaseline

        var rect = islandRect()
        if island.expanded { rect = rect.insetBy(dx: -6, dy: -8) } else { rect = rect.insetBy(dx: -4, dy: -4) }
        let inside = rect.contains(p) || pinned
        panel.ignoresMouseEvents = !inside

        if !island.expanded {
            leftSince = nil
            guard inside else { hoverSince = nil; return }
            if draggingFile {
                island.tab = .shelf
                expand()
                return
            }
            guard Prefs.bool(Prefs.hoverExpand), !buttonDown else { return }
            if hoverSince == nil { hoverSince = Date() }
            if Date().timeIntervalSince(hoverSince!) >= Prefs.double(Prefs.hoverDelay) { expand() }
        } else {
            hoverSince = nil
            if inside { leftSince = nil; return }
            if leftSince == nil { leftSince = Date() }
            if Date().timeIntervalSince(leftSince!) > 0.3 { collapse() }
        }
    }

    func expand() {
        guard !m.island.expanded else { return }
        if Prefs.bool(Prefs.haptics) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        withAnimation(Theme.spring) { m.island.expanded = true }
    }

    func collapse() {
        guard m.island.expanded else { return }
        m.face.cancel()
        if Prefs.bool(Prefs.vaultAutoLock) { m.vault.lock() }
        m.island.dropTargeted = false
        withAnimation(Theme.spring) { m.island.expanded = false }
        if panel.isKeyWindow { panel.resignKey() }
    }

    // MARK: Menu bar and settings

    private func makeStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "capsule.portrait.tophalf.filled", accessibilityDescription: "Brim")
            ?? NSImage(systemSymbolName: "capsule.fill", accessibilityDescription: "Brim")
        let menu = NSMenu()
        for tab in IslandTab.allCases {
            let item = NSMenuItem(title: "Open \(tab.title)", action: #selector(openTab(_:)), keyEquivalent: "")
            item.representedObject = tab.rawValue
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let s = NSMenuItem(title: "Settings…", action: #selector(settingsAction), keyEquivalent: ",")
        s.target = self
        menu.addItem(s)
        menu.addItem(NSMenuItem(title: "Quit Brim", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    @objc private func openTab(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let tab = IslandTab(rawValue: raw) else { return }
        m.island.tab = tab
        expand()
        // Keep it open until the pointer has visited and left.
        leftSince = Date().addingTimeInterval(3)
    }

    @objc private func settingsAction() { openSettings() }

    func openSettings() {
        collapse()
        if settingsWindow == nil {
            let w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 520, height: 600),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Brim Settings"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: m.inject(SettingsView()))
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
