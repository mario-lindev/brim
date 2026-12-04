import AppKit
import ApplicationServices
import OpenDirectory
import SwiftUI

/// Unlocks the Mac's lock screen with your face, the way Glance does it: when the screen is
/// locked and you touch a key or the trackpad, Brim looks through the camera, and once your
/// face matches (several frames in a row and a blink) it types your login password into the
/// lock screen. The password is checked against your account before it is saved, and it is
/// kept in the Keychain. It only ever types while the screen really is locked.
///
/// This needs Accessibility (to type) and Camera. After a restart macOS asks for the password
/// itself, since Brim is not running at the login window.
final class MacUnlockModel: ObservableObject {
    @Published var hasPassword = false
    @Published var accessibilityOK = AXIsProcessTrusted()
    @Published var locked = false
    @Published var lastResult: String?

    private let service = "app.brim.login"
    private let account = NSUserName()
    private weak var face: FaceModel?

    private var lockedAt = Date()
    private var watch: Timer?
    private var scanning = false
    private var failures = 0
    private var lastScanEnded = Date.distantPast

    /// After this many failed looks in one lock, stay out of the way until the Mac is unlocked by hand.
    static let maxFailures = 4
    /// Never scan in the first seconds after locking, so locking while you sit there sticks.
    static let lockGrace: TimeInterval = 4

    var enabled: Bool { Prefs.bool(Prefs.macUnlock) && hasPassword }

    init(face: FaceModel) {
        self.face = face
        hasPassword = Keychain.read(service: service, account: account) != nil
    }

    func start() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.didLock()
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.didUnlock()
        }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            let ok = AXIsProcessTrusted()
            if self?.accessibilityOK != ok { self?.accessibilityOK = ok }
        }
    }

    // MARK: Setup

    /// Checks the password against this Mac's account, then saves it in the Keychain.
    func save(password: String) -> String? {
        guard !password.isEmpty else { return "Enter your login password." }
        do {
            let node = try ODNode(session: .default(), type: ODNodeType(kODNodeTypeLocalNodes))
            let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try record.verifyPassword(password)
        } catch {
            return "That isn't the password for \(NSFullUserName().isEmpty ? NSUserName() : NSFullUserName())."
        }
        Keychain.write(Data(password.utf8), service: service, account: account)
        hasPassword = true
        UserDefaults.standard.set(true, forKey: Prefs.macUnlock)
        requestAccessibility()
        return nil
    }

    func remove() {
        Keychain.delete(service: service, account: account)
        hasPassword = false
        UserDefaults.standard.set(false, forKey: Prefs.macUnlock)
    }

    func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        accessibilityOK = AXIsProcessTrustedWithOptions(opts)
    }

    func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: Lock screen

    private func didLock() {
        locked = true
        lockedAt = Date()
        failures = 0
        guard enabled else { return }
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func didUnlock() {
        locked = false
        watch?.invalidate(); watch = nil
        if scanning { face?.cancel(); scanning = false }
    }

    /// Starts a look when someone touches a key, the mouse or the trackpad at the lock screen.
    private func tick() {
        guard locked, enabled, !scanning, accessibilityOK, failures < Self.maxFailures,
              Date().timeIntervalSince(lockedAt) > Self.lockGrace,
              Date().timeIntervalSince(lastScanEnded) > 2,
              let face, face.enrolled else { return }
        let kinds: [CGEventType] = [.keyDown, .flagsChanged, .mouseMoved, .leftMouseDown, .scrollWheel]
        let idle = kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 99
        guard idle < 1.5 else { return }

        scanning = true
        face.verify(timeout: 7, strict: true) { [weak self] ok in
            guard let self else { return }
            self.scanning = false
            self.lastScanEnded = Date()
            if ok {
                self.typePassword()
            } else {
                self.failures += 1
                self.lastResult = "Face not recognised at the lock screen."
            }
        }
    }

    static var screenIsLocked: Bool {
        guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (d["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    /// Types the saved password and Return, only while the screen is locked.
    private func typePassword() {
        guard Self.screenIsLocked, AXIsProcessTrusted(),
              let data = Keychain.read(service: service, account: account),
              let password = String(data: data, encoding: .utf8) else { return }
        let src = CGEventSource(stateID: .hidSystemState)
        DispatchQueue.global(qos: .userInteractive).async {
            // A tap of Shift first wakes the password field without typing anything.
            Self.key(56, src: src)
            usleep(250_000)
            for ch in password {
                guard Self.screenIsLocked else { return }
                let utf16 = Array(String(ch).utf16)
                for down in [true, false] {
                    let e = CGEvent(keyboardEventSource: src, virtualKey: 0, keyDown: down)
                    e?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
                    e?.post(tap: .cghidEventTap)
                }
                usleep(12_000)
            }
            guard Self.screenIsLocked else { return }
            Self.key(36, src: src)
            DispatchQueue.main.async { self.lastResult = "Unlocked with your face." }
        }
    }

    private static func key(_ code: CGKeyCode, src: CGEventSource?) {
        CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: code, keyDown: false)?.post(tap: .cghidEventTap)
    }
}
