import SwiftUI

enum Format {
    static func clock(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    static func ago(_ d: Date, now: Date = Date()) -> String {
        let s = Int(now.timeIntervalSince(d))
        if s < 60 { return "now" }
        if s < 3600 { return "\(s / 60)m" }
        if s < 86400 { return "\(s / 3600)h" }
        return "\(s / 86400)d"
    }
}

struct ArtworkView: View {
    var image: NSImage?
    var size: CGFloat
    var radius: CGFloat = 12

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.white.opacity(0.08))
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.38, weight: .medium))
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Bars that move while music plays. Not an audio meter: macOS gives apps no tap on other apps' output.
struct EqualizerBars: View {
    var playing: Bool
    var tint: Color
    private let phases: [Double] = [0, 1.7, 0.9, 2.6]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                HStack(alignment: .center, spacing: g.size.width * 0.12) {
                    ForEach(phases.indices, id: \.self) { i in
                        let v = playing ? 0.35 + 0.65 * abs(sin(t * (2.1 + Double(i) * 0.55) + phases[i])) : 0.2
                        Capsule().fill(tint).frame(height: max(2, g.size.height * v))
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

struct ProgressRing: View {
    var progress: Double
    var width: CGFloat
    var tint: Color

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.12), lineWidth: width)
            Circle().trim(from: 0, to: max(0.001, progress))
                .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
    }
}

/// A round icon button that lifts slightly on hover.
struct IconButton: View {
    var symbol: String
    var size: CGFloat = 15
    var frame: CGFloat = 30
    var filled = false
    var tint: Color = .white
    var help: String = ""
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(filled ? Color.black : tint)
                .frame(width: frame, height: frame)
                .background(Circle().fill(filled ? tint : Color.white.opacity(hover ? 0.12 : 0)))
                .scaleEffect(hover ? 1.06 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
        .help(help)
    }
}

struct PillButton: View {
    var title: String
    var symbol: String?
    var prominent = false
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .semibold)) }
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(prominent ? Color.black : .white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Capsule().fill(prominent ? Theme.accent.opacity(hover ? 1 : 0.92)
                                                 : Color.white.opacity(hover ? 0.16 : 0.1)))
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
}

/// A ScrollView in the app; a plain stack in snapshots, which can't draw scroll views.
struct Scroller<Content: View>: View {
    var axis: Axis.Set = .vertical
    @ViewBuilder var content: Content

    var body: some View {
        if IslandView.rendering {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
        } else {
            ScrollView(axis, showsIndicators: false) { content }
        }
    }
}
