import SwiftUI

enum IslandTab: String, CaseIterable, Identifiable {
    case home, shelf, clipboard, timer, vault
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .shelf: "tray.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .timer: "timer"
        case .vault: "lock.fill"
        }
    }
    var title: String {
        switch self {
        case .home: "Home"
        case .shelf: "Shelf"
        case .clipboard: "Clipboard"
        case .timer: "Timer"
        case .vault: "Vault"
        }
    }
}

/// A short-lived activity shown in the wings beside the notch (charging, timer done).
struct Transient: Equatable {
    var id = UUID()
    var symbol: String
    var text: String
    var tint: Color
}

/// What the collapsed island shows beside the notch, highest priority first.
enum Wing: Equatable {
    case transient(Transient)
    case timer
    case media
}

final class IslandState: ObservableObject {
    @Published var expanded = false
    @Published var tab: IslandTab = .home
    @Published var transient: Transient?
    @Published var dropTargeted = false
    @Published var notch = CGSize(width: 185, height: 32)

    private var clear: DispatchWorkItem?

    func flash(_ t: Transient, for seconds: Double = 2.8) {
        clear?.cancel()
        withAnimation(Theme.spring) { transient = t }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(Theme.spring) { self?.transient = nil }
        }
        clear = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    func wing(media: MediaModel, timer: TimerModel,
              showMedia: Bool = Prefs.bool(Prefs.showMedia),
              showTimer: Bool = Prefs.bool(Prefs.showTimer)) -> Wing? {
        if let t = transient { return .transient(t) }
        if showTimer && timer.isActive { return .timer }
        if showMedia && media.isPlaying { return .media }
        return nil
    }
}

enum Metrics {
    static let wing: CGFloat = 66
    static let expandedWidth: CGFloat = 640
    static let contentHeight: CGFloat = 196

    static func ears(_ expanded: Bool) -> CGFloat { expanded ? 14 : 7 }
    static func bottomRadius(_ expanded: Bool) -> CGFloat { expanded ? 30 : 13 }

    /// Outer size of the island, ears included.
    static func size(expanded: Bool, hasWing: Bool, notch: CGSize) -> CGSize {
        let e = ears(expanded)
        if expanded {
            return CGSize(width: expandedWidth + 2 * e, height: notch.height + contentHeight)
        }
        let body = notch.width + (hasWing ? 2 * wing : 0)
        return CGSize(width: body + 2 * e, height: notch.height)
    }
}

/// The island outline: concave ears where it meets the bezel, rounded bottom corners.
struct IslandShape: Shape {
    var top: CGFloat
    var bottom: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(top, bottom) }
        set { top = newValue.first; bottom = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        let t = top, b = min(bottom, (r.height - t) / 1.0, (r.width - 2 * t) / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY + t), control: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + t, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + t + b, y: r.maxY), control: CGPoint(x: r.minX + t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - t, y: r.maxY - b), control: CGPoint(x: r.maxX - t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - t, y: r.minY))
        p.closeSubpath()
        return p
    }
}
