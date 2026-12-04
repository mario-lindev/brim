import AppKit

Prefs.registerDefaults()

let args = CommandLine.arguments
if args.contains("--selftest") { exit(SelfTest.run() ? 0 : 1) }
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    MainActor.assumeIsolated { Snapshot.run(into: args[i + 1]) }
    exit(0)
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
