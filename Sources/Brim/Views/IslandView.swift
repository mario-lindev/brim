import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct IslandView: View {
    var openSettings: () -> Void = {}
    /// Snapshots skip the drop target: ImageRenderer can't draw it.
    static var rendering = false

    @EnvironmentObject var island: IslandState
    @EnvironmentObject var media: MediaModel
    @EnvironmentObject var timer: TimerModel
    @EnvironmentObject var shelf: ShelfModel
    @AppStorage(Prefs.accentColor) private var accentColor = "amber"
    @AppStorage(Prefs.showMedia) private var showMedia = true
    @AppStorage(Prefs.showTimer) private var showTimer = true
    @AppStorage(Prefs.hoverExpand) private var hoverExpand = true

    private var wing: Wing? { island.wing(media: media, timer: timer, showMedia: showMedia, showTimer: showTimer) }

    var body: some View {
        let expanded = island.expanded
        let size = Metrics.size(expanded: expanded, hasWing: wing != nil, notch: island.notch)
        let ears = Metrics.ears(expanded)

        ZStack(alignment: .top) {
            IslandShape(top: ears, bottom: Metrics.bottomRadius(expanded))
                .fill(Color.black)
                .shadow(color: .black.opacity(expanded ? 0.5 : 0), radius: 22, y: 10)

            Group {
                if expanded {
                    ExpandedView(openSettings: openSettings)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.92, anchor: .top)).animation(Theme.spring.delay(0.05)),
                            removal: .opacity.animation(.easeOut(duration: 0.12))))
                } else if let wing {
                    WingsView(wing: wing)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.horizontal, ears)
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(IslandShape(top: ears, bottom: Metrics.bottomRadius(expanded)))

            if island.dropTargeted {
                IslandShape(top: ears, bottom: Metrics.bottomRadius(expanded))
                    .stroke(Theme.accent.opacity(0.8), lineWidth: 1.5)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(IslandShape(top: ears, bottom: Metrics.bottomRadius(expanded)))
        .contextMenu {
            if expanded {
                Button("Quit Brim") { NSApp.terminate(nil) }
            }
        }
        .onTapGesture {
            guard !island.expanded, !hoverExpand else { return }
            withAnimation(Theme.spring) { island.expanded = true }
        }
        .modifier(DropTarget(enabled: !Self.rendering))
        .animation(Theme.spring, value: expanded)
        .animation(Theme.spring, value: wing)
        .animation(Theme.spring, value: island.notch)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .tint(Theme.accent(for: accentColor))
        .environment(\.colorScheme, .dark)
    }
}

struct DropTarget: ViewModifier {
    var enabled: Bool
    @EnvironmentObject var island: IslandState
    @EnvironmentObject var shelf: ShelfModel

    func body(content: Content) -> some View {
        if enabled {
            content.onDrop(of: [.fileURL], isTargeted: $island.dropTargeted) { providers in
                island.tab = .shelf
                for p in providers {
                    _ = p.loadObject(ofClass: URL.self) { url, _ in
                        guard let url else { return }
                        DispatchQueue.main.async { shelf.add([url]) }
                    }
                }
                return true
            }
        } else {
            content
        }
    }
}

// MARK: Collapsed wings

struct WingsView: View {
    let wing: Wing
    @EnvironmentObject var island: IslandState
    @EnvironmentObject var media: MediaModel
    @EnvironmentObject var timer: TimerModel

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: Metrics.wing, alignment: .leading).padding(.leading, 10)
            Spacer(minLength: 0)
            right.frame(width: Metrics.wing, alignment: .trailing).padding(.trailing, 10)
        }
        .frame(height: island.notch.height)
    }

    @ViewBuilder private var left: some View {
        switch wing {
        case .media:
            ArtworkView(image: media.artwork, size: island.notch.height - 10, radius: 6)
        case .timer:
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                ProgressRing(progress: timer.progress(at: ctx.date), width: 2.6, tint: Theme.accent)
                    .frame(width: 16, height: 16)
            }
        case .transient(let t):
            Image(systemName: t.symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(t.tint)
                .symbolEffect(.bounce, value: t.id)
        }
    }

    @ViewBuilder private var right: some View {
        switch wing {
        case .media:
            EqualizerBars(playing: media.isPlaying, tint: media.tint)
                .frame(width: 20, height: 14)
        case .timer:
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                Text(Format.clock(timer.remaining(at: ctx.date)))
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(timer.isRunning ? .white : Theme.secondary)
            }
        case .transient(let t):
            Text(t.text)
                .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(t.tint)
        }
    }
}

// MARK: Expanded

struct ExpandedView: View {
    var openSettings: () -> Void
    @EnvironmentObject var island: IslandState
    @EnvironmentObject var battery: BatteryModel
    @Namespace private var tabNS

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: island.notch.height)
            content
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                ForEach(IslandTab.allCases) { tab in
                    Button {
                        withAnimation(Theme.quick) { island.tab = tab }
                    } label: {
                        Image(systemName: tab.symbol)
                            .symbolRenderingMode(.monochrome)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(island.tab == tab ? .white : Theme.tertiary)
                            .frame(width: 30, height: 22)
                            .background {
                                if island.tab == tab {
                                    Capsule().fill(Color.white.opacity(0.13))
                                        .matchedGeometryEffect(id: "tab", in: tabNS)
                                }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }
            Spacer(minLength: island.notch.width + 12)
            HStack(spacing: 10) {
                if battery.hasBattery {
                    HStack(spacing: 4) {
                        Text("\(battery.percent)%")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Theme.secondary)
                        Image(systemName: battery.symbol)
                            .font(.system(size: 13))
                            .foregroundStyle(battery.color, Theme.secondary)
                    }
                }
                Button(action: openSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.tertiary)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Settings")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
    }

    @ViewBuilder private var content: some View {
        switch island.tab {
        case .home: HomeView()
        case .shelf: ShelfView()
        case .clipboard: ClipboardView()
        case .timer: TimerView()
        case .vault: VaultView()
        }
    }
}
