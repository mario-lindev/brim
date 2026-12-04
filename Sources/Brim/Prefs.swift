import SwiftUI

/// UserDefaults keys. Views read them with @AppStorage, the controller reads them directly.
enum Prefs {
    static let accentColor = "accentColor"
    static let hoverExpand = "hoverExpand"
    static let hoverDelay = "hoverDelay"
    static let haptics = "haptics"
    static let showMedia = "showMedia"
    static let showBattery = "showBattery"
    static let showTimer = "showTimer"
    static let clipboardEnabled = "clipboardEnabled"
    static let ignoreConcealed = "ignoreConcealed"
    static let vaultAutoLock = "vaultAutoLock"
    static let faceUnlock = "faceUnlock"
    static let faceAutoScan = "faceAutoScan"
    static let faceRequireBlink = "faceRequireBlink"
    static let macUnlock = "macUnlock"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            accentColor: "amber",
            hoverExpand: true,
            hoverDelay: 0.12,
            haptics: true,
            showMedia: true,
            showBattery: true,
            showTimer: true,
            clipboardEnabled: true,
            ignoreConcealed: true,
            vaultAutoLock: true,
            faceUnlock: true,
            faceAutoScan: true,
            faceRequireBlink: true,
            macUnlock: false,
        ])
    }

    static func bool(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func double(_ key: String) -> Double { UserDefaults.standard.double(forKey: key) }
}

enum Theme {
    static let accentOptions: [(id: String, name: String, color: Color)] = [
        ("amber", "Amber", Color(red: 1.0, green: 0.71, blue: 0.29)),
        ("coral", "Coral", Color(red: 1.0, green: 0.57, blue: 0.49)),
        ("rose", "Rose", Color(red: 1.0, green: 0.60, blue: 0.73)),
        ("violet", "Violet", Color(red: 0.78, green: 0.68, blue: 1.0)),
        ("sky", "Sky", Color(red: 0.46, green: 0.76, blue: 1.0)),
        ("mint", "Mint", Color(red: 0.42, green: 0.86, blue: 0.73)),
        ("lime", "Lime", Color(red: 0.73, green: 0.87, blue: 0.40)),
        ("silver", "Silver", Color(red: 0.82, green: 0.84, blue: 0.88)),
    ]

    static func accent(for id: String) -> Color {
        accentOptions.first { $0.id == id }?.color ?? accentOptions[0].color
    }

    static var accent: Color {
        accent(for: UserDefaults.standard.string(forKey: Prefs.accentColor) ?? "amber")
    }
    static let card = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.07)
    static let secondary = Color.white.opacity(0.55)
    static let tertiary = Color.white.opacity(0.32)
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)
    static let quick = Animation.spring(response: 0.3, dampingFraction: 0.86)
}
