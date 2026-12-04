import AppKit
import SwiftUI
import Vision

/// `Brim --snapshot <dir>` renders every screen with sample data to PNGs, for review.
@MainActor
enum Snapshot {
    static func run(into dir: String) {
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        IslandView.rendering = true

        func models(_ setup: (Models) -> Void) -> Models {
            let m = Models()
            m.island.notch = CGSize(width: 185, height: 32)
            m.shelf.preview = true; m.clipboard.preview = true
            m.shelf.items = []; m.clipboard.items = []
            m.media.loadPreview(); m.calendar.loadPreview(); m.clipboard.loadPreview()
            m.battery.hasBattery = true; m.battery.percent = 84
            setup(m)
            return m
        }

        var shots: [(String, Models)] = []
        shots.append(("01-collapsed-idle", models { $0.media.isPlaying = false }))
        shots.append(("02-collapsed-media", models { _ in }))
        shots.append(("03-collapsed-timer", models { $0.timer.loadPreview() }))
        shots.append(("04-collapsed-charging", models {
            $0.island.transient = Transient(symbol: "bolt.fill", text: "84%", tint: Color(red: 0.36, green: 0.86, blue: 0.47))
        }))
        for tab in IslandTab.allCases {
            shots.append(("1\(IslandTab.allCases.firstIndex(of: tab)!)-\(tab.rawValue)", models {
                $0.island.expanded = true; $0.island.tab = tab
                if tab == .shelf { $0.shelf.loadPreview() }
                if tab == .timer { $0.timer.loadPreview() }
            }))
        }
        shots.append(("20-home-nothing-playing", models {
            $0.island.expanded = true; $0.media.source = nil; $0.media.title = ""; $0.media.artwork = nil
            $0.calendar.access = .notDetermined
        }))
        shots.append(("21-shelf-empty", models { $0.island.expanded = true; $0.island.tab = .shelf }))
        shots.append(("23-vault-face-scanning", models {
            $0.island.expanded = true; $0.island.tab = .vault
            $0.face.enrolled = true; $0.face.phase = .scanning("Blink to unlock")
        }))
        shots.append(("24-vault-face-matched", models {
            $0.island.expanded = true; $0.island.tab = .vault
            $0.face.enrolled = true; $0.face.phase = .matched
        }))
        shots.append(("22-vault-unlocked", models {
            $0.island.expanded = true; $0.island.tab = .vault; $0.vault.loadPreview(unlocked: true)
        }))

        for (name, m) in shots {
            let view = m.inject(IslandView())
                .frame(width: 780, height: 300)
                .background(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.62)], startPoint: .top, endPoint: .bottom))
            write(view, to: out.appendingPathComponent(name + ".png"))
        }
        write(Models().inject(SettingsView()).environment(\.colorScheme, .dark).background(Color(white: 0.12)), to: out.appendingPathComponent("30-settings.png"))
        print("wrote \(shots.count + 1) snapshots to \(out.path)")
    }

    private static func write<V: View>(_ v: V, to url: URL) {
        let r = ImageRenderer(content: v)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("failed: \(url.lastPathComponent)"); return
        }
        try? png.write(to: url)
    }
}

/// `Brim --selftest`: checks the face-unlock logic that does not need a camera.
enum SelfTest {
    static func run() -> Bool {
        var ok = true
        func check(_ name: String, _ cond: Bool) { print((cond ? "PASS " : "FAIL ") + name); ok = ok && cond }

        var b = BlinkDetector()
        for v in [0.30, 0.31, 0.29, 0.30] as [CGFloat] { b.add(v) }
        check("no blink while eyes stay open", !b.blinked)
        for v in [0.12, 0.08, 0.10] as [CGFloat] { b.add(v) }
        check("no blink while eyes are still shut", !b.blinked)
        for v in [0.27, 0.30] as [CGFloat] { b.add(v) }
        check("open, shut, open counts as a blink", b.blinked)

        var photo = BlinkDetector()
        for _ in 0..<60 { photo.add(0.30 + CGFloat.random(in: -0.02...0.02)) }
        check("a still photo (small jitter) never blinks", !photo.blinked)

        var squint = BlinkDetector()
        for v in [0.10, 0.11, 0.09, 0.10] as [CGFloat] { squint.add(v) }
        check("eyes never clearly open: no blink", !squint.blinked)

        check("limit uses the 90th percentile times the scale",
              abs(FaceModel.limit((1...10).map(Float.init), scale: 1.5) - 15) < 0.001)
        check("limit of no data is zero", FaceModel.limit([], scale: 2) == 0)
        check("geometry distance of equal vectors is zero", FaceModel.euclid([1, 2, 3], [1, 2, 3]) == 0)
        check("geometry distance of mismatched vectors is infinite", FaceModel.euclid([1], [1, 2]).isInfinite)
        check("geometry distance is euclidean", abs(FaceModel.euclid([0, 0], [3, 4]) - 5) < 0.0001)

        // Feature prints round-trip through the keyed archive the template uses.
        let img = NSImage.gradient(size: 64, colors: [.red, .blue]).cgImage(forProposedRect: nil, context: nil, hints: nil)!
        let req = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: img).perform([req])
        if let p = req.results?.first,
           let data = try? NSKeyedArchiver.archivedData(withRootObject: [p], requiringSecureCoding: true),
           let back = try? FaceModel.unarchivePrints(data),
           let first = back.first {
            check("feature print survives archiving (distance 0)", (FaceModel.distance(p, first) ?? 1) < 0.0001)
        } else {
            check("feature print survives archiving", false)
        }

        check("screen reads as unlocked now, so Brim would not type", !MacUnlockModel.screenIsLocked)
        let mac = MacUnlockModel(face: FaceModel())
        let had = mac.hasPassword
        check("a wrong login password is refused", mac.save(password: "brim-selftest-not-the-password") != nil)
        check("a refused password is not saved", mac.hasPassword == had)
        return ok
    }
}
