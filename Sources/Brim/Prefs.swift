import SwiftUI

/// UserDefaults keys. Views read them with @AppStorage, the controller reads them directly.
enum Prefs {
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
    /// The one accent colour: warm amber.
    static let accent = Color(red: 1.0, green: 0.71, blue: 0.29)
    static let card = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.07)
    static let secondary = Color.white.opacity(0.55)
    static let tertiary = Color.white.opacity(0.32)
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)
    static let quick = Animation.spring(response: 0.3, dampingFraction: 0.86)
}
