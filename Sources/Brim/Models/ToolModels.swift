import AppKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers

// MARK: Shelf

/// Files parked on the shelf. Kept as bookmarks, so they follow the file if it moves.
final class ShelfModel: ObservableObject {
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var name: String
        var bookmark: Data
    }

    @Published var items: [Item] = [] { didSet { save() } }
    private let key = "shelfItems"
    private var thumbs: [UUID: NSImage] = [:]
    var preview = false

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Item].self, from: d) {
            items = saved
        }
    }

    private func save() {
        guard !preview, let d = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(d, forKey: key)
    }

    func url(_ item: Item) -> URL? {
        var stale = false
        return try? URL(resolvingBookmarkData: item.bookmark, options: [.withoutUI], bookmarkDataIsStale: &stale)
    }

    func add(_ urls: [URL]) {
        let existing = Set(items.compactMap { url($0)?.standardizedFileURL })
        let new = urls.filter { !existing.contains($0.standardizedFileURL) }.compactMap { u -> Item? in
            guard let b = try? u.bookmarkData() else { return nil }
            return Item(name: u.lastPathComponent, bookmark: b)
        }
        withAnimation(Theme.spring) { items.append(contentsOf: new) }
    }

    func remove(_ item: Item) { withAnimation(Theme.spring) { items.removeAll { $0.id == item.id } } }
    func clear() { withAnimation(Theme.spring) { items.removeAll() } }

    func thumbnail(_ item: Item) -> NSImage {
        if let t = thumbs[item.id] { return t }
        var img = NSImage(systemSymbolName: "doc.fill", accessibilityDescription: nil)!
        if let u = url(item) {
            if let type = UTType(filenameExtension: u.pathExtension), type.conforms(to: .image),
               let full = NSImage(contentsOf: u) {
                img = full
            } else {
                img = NSWorkspace.shared.icon(forFile: u.path)
            }
        }
        thumbs[item.id] = img
        return img
    }

    func airDrop(_ list: [Item]) {
        let urls = list.compactMap(url)
        guard !urls.isEmpty, let s = NSSharingService(named: .sendViaAirDrop) else { return }
        NSApp.activate(ignoringOtherApps: true)
        s.perform(withItems: urls)
    }

    func open(_ item: Item) { if let u = url(item) { NSWorkspace.shared.open(u) } }
    func reveal(_ item: Item) { if let u = url(item) { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
    func copyPath(_ item: Item) {
        guard let u = url(item) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(u.path, forType: .string)
    }

    func loadPreview() {
        preview = true
        let names = ["build-notes.pdf", "chassis_v3.step", "IMG_4021.HEIC", "budget.numbers"]
        items = names.map { Item(name: $0, bookmark: Data()) }
        let symbols = ["doc.richtext.fill", "cube.fill", "photo.fill", "tablecells.fill"]
        for (i, it) in items.enumerated() {
            thumbs[it.id] = NSImage(systemSymbolName: symbols[i], accessibilityDescription: nil)!
        }
    }
}

// MARK: Clipboard

final class ClipboardModel: ObservableObject {
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var text: String
        var date: Date
        var pinned = false
    }

    @Published var items: [Item] = [] { didSet { save() } }
    @Published var justCopied: UUID?
    private let key = "clipboardItems"
    private let limit = 60
    private var changeCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    var preview = false

    init() {
        if let d = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Item].self, from: d) {
            items = saved
        }
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func save() {
        guard !preview, let d = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(d, forKey: key)
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != changeCount else { return }
        changeCount = pb.changeCount
        guard Prefs.bool(Prefs.clipboardEnabled) else { return }
        let types = pb.types?.map(\.rawValue) ?? []
        // Password managers mark secrets as concealed or transient; never keep those.
        if Prefs.bool(Prefs.ignoreConcealed),
           types.contains("org.nspasteboard.ConcealedType") || types.contains("org.nspasteboard.TransientType") { return }
        guard let s = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
        insert(s)
    }

    private func insert(_ s: String) {
        var pinned = false
        if let i = items.firstIndex(where: { $0.text == s }) { pinned = items[i].pinned; items.remove(at: i) }
        items.insert(Item(text: s, date: Date(), pinned: pinned), at: 0)
        var unpinned = 0
        items = items.filter { $0.pinned || { unpinned += 1; return unpinned <= limit }() }
    }

    func copy(_ item: Item) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.text, forType: .string)
        changeCount = pb.changeCount
        withAnimation(Theme.quick) { insert(item.text); justCopied = items.first?.id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            withAnimation(Theme.quick) { self?.justCopied = nil }
        }
    }

    func togglePin(_ item: Item) {
        guard let i = items.firstIndex(of: item) else { return }
        withAnimation(Theme.quick) { items[i].pinned.toggle() }
    }

    func delete(_ item: Item) { withAnimation(Theme.quick) { items.removeAll { $0.id == item.id } } }
    func clearUnpinned() { withAnimation(Theme.spring) { items.removeAll { !$0.pinned } } }

    func loadPreview() {
        preview = true
        let now = Date()
        items = [
            Item(text: "https://github.com/rishith-c/brim", date: now.addingTimeInterval(-40)),
            Item(text: "M3 x 8 socket head, 12 pcs", date: now.addingTimeInterval(-600), pinned: true),
            Item(text: "let notch = screen.safeAreaInsets.top", date: now.addingTimeInterval(-1800)),
            Item(text: "Meet at the library after 6th period", date: now.addingTimeInterval(-7200)),
        ]
    }
}

// MARK: Timer

final class TimerModel: ObservableObject {
    @Published var total: TimeInterval = 300
    @Published var endDate: Date?
    @Published var pausedRemaining: TimeInterval?
    var onFinish: (() -> Void)?
    private var tick: Timer?

    var isRunning: Bool { endDate != nil }
    var isActive: Bool { endDate != nil || pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let e = endDate { return max(0, e.timeIntervalSince(date)) }
        return pausedRemaining ?? total
    }

    func progress(at date: Date = Date()) -> Double {
        total > 0 ? remaining(at: date) / total : 0
    }

    func start(_ seconds: TimeInterval) {
        total = seconds
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(seconds)
        schedule()
    }

    func toggle() {
        if let e = endDate {
            pausedRemaining = max(0, e.timeIntervalSinceNow); endDate = nil; tick?.invalidate()
        } else {
            endDate = Date().addingTimeInterval(pausedRemaining ?? total); pausedRemaining = nil; schedule()
        }
    }

    func reset() { endDate = nil; pausedRemaining = nil; tick?.invalidate() }

    func add(_ seconds: TimeInterval) {
        total += seconds
        if let e = endDate { endDate = e.addingTimeInterval(seconds) }
        else if let p = pausedRemaining { pausedRemaining = p + seconds }
    }

    private func schedule() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let e = self.endDate, e <= Date() else { return }
            self.reset()
            self.onFinish?()
        }
        RunLoop.main.add(tick!, forMode: .common)
    }

    func loadPreview() { total = 25 * 60; endDate = Date().addingTimeInterval(17 * 60 + 42) }
}

// MARK: Vault

/// Private notes, stored in the Keychain and opened with Touch ID (or the account password).
final class VaultModel: ObservableObject {
    struct Note: Identifiable, Codable, Equatable {
        var id = UUID()
        var title: String
        var body: String
        var updated: Date
    }

    @Published var unlocked = false
    @Published var notes: [Note] = []
    @Published var selection: UUID?
    @Published var error: String?
    var preview = false
    private var pendingSave: DispatchWorkItem?

    private let service = "app.brim.vault"
    private let account = "notes"

    var methodName: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .touchID: return "Touch ID"
        case .faceID: return "Face ID"
        case .opticID: return "Optic ID"
        default: return "Password"
        }
    }

    var methodSymbol: String {
        switch methodName {
        case "Touch ID": "touchid"
        case "Face ID": "faceid"
        default: "key.fill"
        }
    }

    func unlock() {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "Use Password"
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            error = err?.localizedDescription ?? "This Mac can't authenticate right now."
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "unlock your Brim Vault") { [weak self] ok, e in
            DispatchQueue.main.async {
                guard let self else { return }
                if ok {
                    self.error = nil
                    self.load()
                    withAnimation(Theme.spring) { self.unlocked = true }
                } else if let e = e as? LAError, e.code != .userCancel, e.code != .appCancel, e.code != .systemCancel {
                    self.error = e.localizedDescription
                }
            }
        }
    }

    /// Unlocks once the face model has matched the enrolled face.
    func unlock(with face: FaceModel) {
        error = nil
        face.verify { [weak self] ok in
            guard let self, ok else { return }
            self.load()
            withAnimation(Theme.spring) { self.unlocked = true }
        }
    }

    func lock() {
        guard unlocked else { return }
        saveNow()
        withAnimation(Theme.spring) { unlocked = false }
        notes = []
        selection = nil
    }

    func newNote() {
        let n = Note(title: "", body: "", updated: Date())
        withAnimation(Theme.quick) { notes.insert(n, at: 0); selection = n.id }
        scheduleSave()
    }

    func delete(_ id: UUID) {
        withAnimation(Theme.quick) {
            notes.removeAll { $0.id == id }
            if selection == id { selection = notes.first?.id }
        }
        scheduleSave()
    }

    func binding(for id: UUID) -> Binding<Note>? {
        guard notes.contains(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.notes.first { $0.id == id } ?? Note(title: "", body: "", updated: Date()) },
            set: { new in
                guard let i = self.notes.firstIndex(where: { $0.id == id }) else { return }
                var n = new; n.updated = Date()
                self.notes[i] = n
                self.scheduleSave()
            })
    }

    func reset() {
        Keychain.delete(service: service, account: account)
        notes = []; selection = nil; unlocked = false
    }

    private func load() {
        guard !preview else { return }
        if let d = Keychain.read(service: service, account: account),
           let n = try? JSONDecoder().decode([Note].self, from: d) {
            notes = n
        }
        selection = notes.first?.id
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        pendingSave = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    private func saveNow() {
        pendingSave?.cancel()
        guard unlocked, !preview, let d = try? JSONEncoder().encode(notes) else { return }
        Keychain.write(d, service: service, account: account)
    }

    func loadPreview(unlocked u: Bool) {
        preview = true
        unlocked = u
        guard u else { return }
        notes = [
            Note(title: "Locker combo", body: "Left 24, right 8, left 31.\nSpare key is in the front pocket.", updated: Date()),
            Note(title: "Gift ideas", body: "Mechanical keyboard switches, a good soldering tip set.", updated: Date().addingTimeInterval(-86400)),
            Note(title: "Wi-Fi at the lab", body: "", updated: Date().addingTimeInterval(-3 * 86400)),
        ]
        selection = notes.first?.id
    }
}

enum Keychain {
    private static func base(_ service: String, _ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read(service: String, account: String) -> Data? {
        var q = base(service, account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func write(_ data: Data, service: String, account: String) {
        let q = base(service, account)
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = q
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func delete(service: String, account: String) {
        SecItemDelete(base(service, account) as CFDictionary)
    }
}
