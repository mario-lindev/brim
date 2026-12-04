import SwiftUI

/// Settings rows for unlocking the whole Mac with your face.
struct MacUnlockSection: View {
    @EnvironmentObject var face: FaceModel
    @EnvironmentObject var mac: MacUnlockModel
    @AppStorage(Prefs.macUnlock) private var on = false
    @State private var password = ""
    @State private var error: String?
    @State private var showSetup = false

    var body: some View {
        Section {
            if !face.enrolled {
                Label("Set up face unlock above first.", systemImage: "faceid").foregroundStyle(.secondary)
            } else if !mac.hasPassword || showSetup {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Enter your Mac login password. Brim checks it against your account, keeps it in your Keychain and types it on the lock screen once it sees your face.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        SecureField("Login password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(save)
                        Button("Turn On", action: save).buttonStyle(.borderedProminent).disabled(password.isEmpty)
                        if mac.hasPassword { Button("Cancel") { showSetup = false; password = "" } }
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(.red) }
                }
                .padding(.vertical, 2)
            } else {
                Toggle("Unlock this Mac when it sees my face", isOn: $on)
                LabeledContent("Accessibility (to type the password)") {
                    if mac.accessibilityOK {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Allow…") { mac.requestAccessibility(); mac.openAccessibilitySettings() }
                    }
                }
                if let r = mac.lastResult { LabeledContent("Last try") { Text(r).foregroundStyle(.secondary) } }
                HStack {
                    Button("Change Password…") { showSetup = true }
                    Button("Turn Off and Forget Password", role: .destructive) { mac.remove() }
                }
            }
        } header: {
            Text("Unlock this Mac")
        } footer: {
            Text("Lock the Mac, then touch any key or the trackpad and look at the camera; blink once. It waits \(Int(MacUnlockModel.lockGrace)) seconds after you lock, stops after \(MacUnlockModel.maxFailures) failed looks, and only types while the screen is locked. After a restart, type your password once as usual.")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func save() {
        error = mac.save(password: password)
        if error == nil { password = ""; showSetup = false }
    }
}
