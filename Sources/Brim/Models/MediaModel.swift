import AppKit
import SwiftUI

/// Now playing for Music and Spotify, read and controlled through AppleScript.
/// Only apps that are already running are asked, so Brim never launches a player.
final class MediaModel: ObservableObject {
    enum Source: String { case music = "Music", spotify = "Spotify" }

    @Published var source: Source?
    @Published var isPlaying = false
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    @Published var tint: Color = Theme.accent
    @Published private(set) var position: Double = 0
    private var positionDate = Date()

    private let queue = DispatchQueue(label: "brim.media")
    private var timer: Timer?
    private var trackKey = ""
    private var busy = false

    private static let bundleIDs: [Source: String] = [.music: "com.apple.Music", .spotify: "com.spotify.client"]

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    func position(at date: Date) -> Double {
        guard isPlaying else { return position }
        return min(duration, position + date.timeIntervalSince(positionDate))
    }

    var hasTrack: Bool { source != nil && !title.isEmpty }

    // MARK: Controls

    func playPause() { command("playpause"); isPlaying.toggle(); positionDate = Date() }
    func next() { command("next track") }
    func previous() { command("previous track") }

    func seek(to seconds: Double) {
        position = seconds; positionDate = Date()
        command("set player position to \(seconds)")
    }

    func openPlayer() {
        let id = Self.bundleIDs[source ?? .music]!
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }

    private func command(_ verb: String) {
        guard let s = source else { return }
        queue.async { [weak self] in
            _ = Self.run("tell application \"\(s.rawValue)\" to \(verb)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.poll() }
        }
    }

    // MARK: Polling

    private func poll() {
        guard !busy else { return }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let candidates = [Source.spotify, .music].filter { running.contains(Self.bundleIDs[$0]!) }
        guard !candidates.isEmpty else { apply(nil); return }
        busy = true
        queue.async { [weak self] in
            var best: Snapshot?
            for s in candidates {
                guard let snap = Self.read(s) else { continue }
                if snap.playing { best = snap; break }
                if best == nil { best = snap }
            }
            DispatchQueue.main.async {
                self?.busy = false
                self?.apply(best)
            }
        }
    }

    private struct Snapshot {
        var source: Source, playing: Bool, title: String, artist: String, album: String
        var duration: Double, position: Double, artURL: String?
    }

    private func apply(_ s: Snapshot?) {
        guard let s else {
            if source != nil {
                source = nil; isPlaying = false; title = ""; artist = ""; album = ""
                artwork = nil; trackKey = ""
            }
            return
        }
        source = s.source
        if isPlaying != s.playing { isPlaying = s.playing }
        title = s.title; artist = s.artist; album = s.album
        duration = s.duration
        position = s.position; positionDate = Date()
        let key = "\(s.source.rawValue)|\(s.title)|\(s.artist)|\(s.album)"
        if key != trackKey {
            trackKey = key
            loadArtwork(for: s, key: key)
        }
    }

    private func loadArtwork(for s: Snapshot, key: String) {
        let done: (NSImage?) -> Void = { [weak self] img in
            DispatchQueue.main.async {
                guard let self, self.trackKey == key else { return }
                withAnimation(.easeOut(duration: 0.35)) {
                    self.artwork = img
                    if let c = img?.averageColor() { self.tint = Color(nsColor: c) } else { self.tint = Theme.accent }
                }
            }
        }
        switch s.source {
        case .spotify:
            guard let str = s.artURL, let url = URL(string: str) else { done(nil); return }
            URLSession.shared.dataTask(with: url) { data, _, _ in done(data.flatMap(NSImage.init(data:))) }.resume()
        case .music:
            queue.async {
                let d = Self.run("""
                tell application "Music"
                  if (count of artworks of current track) > 0 then return raw data of artwork 1 of current track
                end tell
                """)
                done(d.flatMap { NSImage(data: $0.data) })
            }
        }
    }

    private static func read(_ s: Source) -> Snapshot? {
        let src: String
        switch s {
        case .music:
            src = """
            tell application "Music"
              if player state is stopped then return "stopped"
              set t to current track
              return (player state as text) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & ((duration of t) as text) & linefeed & (player position as text) & linefeed & ""
            end tell
            """
        case .spotify:
            src = """
            tell application "Spotify"
              if player state is stopped then return "stopped"
              set t to current track
              return (player state as text) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (album of t) & linefeed & (((duration of t) / 1000) as text) & linefeed & (player position as text) & linefeed & (artwork url of t)
            end tell
            """
        }
        guard let out = run(src)?.stringValue, out != "stopped" else { return nil }
        let f = out.components(separatedBy: "\n")
        guard f.count >= 7 else { return nil }
        let num: (String) -> Double = { Double($0.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return Snapshot(source: s, playing: f[0] == "playing", title: f[1], artist: f[2], album: f[3],
                        duration: num(f[4]), position: num(f[5]), artURL: f[6].isEmpty ? nil : f[6])
    }

    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var err: NSDictionary?
        return NSAppleScript(source: source)?.executeAndReturnError(&err)
    }

    // MARK: Preview data

    func loadPreview() {
        source = .music; isPlaying = true
        title = "Glass Harbour"; artist = "Northern Lines"; album = "Low Tide"
        duration = 236; position = 81; positionDate = Date()
        artwork = NSImage.gradient(size: 300, colors: [NSColor(red: 0.95, green: 0.45, blue: 0.25, alpha: 1),
                                                       NSColor(red: 0.35, green: 0.12, blue: 0.45, alpha: 1)])
        tint = Color(nsColor: artwork!.averageColor()!)
    }
}

extension NSImage {
    func averageColor() -> NSColor? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        guard let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let c = NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return NSColor(hue: h, saturation: min(1, s * 1.15 + 0.1), brightness: max(0.8, b), alpha: 1)
    }

    static func gradient(size: CGFloat, colors: [NSColor]) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
            NSGradient(colors: colors)?.draw(in: r, angle: -55)
            return true
        }
    }
}
