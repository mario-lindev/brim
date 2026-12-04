import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var clip: ClipboardModel
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var vault: VaultModel

    @AppStorage(Prefs.accentColor) private var accentColor = "amber"
    @AppStorage(Prefs.hoverExpand) private var hoverExpand = true
    @AppStorage(Prefs.hoverDelay) private var hoverDelay = 0.12
    @AppStorage(Prefs.haptics) private var haptics = true
    @AppStorage(Prefs.showMedia) private var showMedia = true
    @AppStorage(Prefs.showBattery) private var showBattery = true
    @AppStorage(Prefs.showTimer) private var showTimer = true
    @AppStorage(Prefs.clipboardEnabled) private var clipboardEnabled = true
    @AppStorage(Prefs.ignoreConcealed) private var ignoreConcealed = true
    @AppStorage(Prefs.vaultAutoLock) private var vaultAutoLock = true

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black)
                        IslandShape(top: 4, bottom: 8).fill(Theme.accent).frame(width: 30, height: 12)
                            .frame(maxHeight: .infinity, alignment: .top).padding(.top, 0)
                    }
                    .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Brim").font(.system(size: 17, weight: .semibold))
                        Text("Your notch, put to work. Every feature included.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Appearance") {
                Picker("Accent color", selection: $accentColor) {
                    ForEach(Theme.accentOptions, id: \.id) { option in
                        Text(option.name).tag(option.id)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(Theme.accentOptions, id: \.id) { option in
                        Button { accentColor = option.id } label: {
                            Circle().fill(option.color).frame(width: 22, height: 22)
                                .overlay {
                                    if accentColor == option.id {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(.black)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .help(option.name)
                        .accessibilityLabel(option.name)
                        .accessibilityAddTraits(accentColor == option.id ? .isSelected : [])
                    }
                }
            }

            Section("Island") {
                Toggle("Open when the pointer reaches the notch", isOn: $hoverExpand)
                if hoverExpand {
                    LabeledContent("Hover delay") {
                        HStack {
                            Slider(value: $hoverDelay, in: 0...0.6, step: 0.04).frame(width: 160)
                            Text("\(Int(hoverDelay * 1000)) ms").monospacedDigit().foregroundStyle(.secondary).frame(width: 52)
                        }
                    }
                } else {
                    Text("Click the notch to open the island.").foregroundStyle(.secondary)
                }
                Toggle("Haptic tap on the trackpad when it opens", isOn: $haptics)
                Toggle("Open Brim at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }

            Section("Beside the notch") {
                Toggle("Now playing", isOn: $showMedia)
                Toggle("Charging and unplugging", isOn: $showBattery)
                Toggle("Running timer", isOn: $showTimer)
            }

            Section("Clipboard") {
                Toggle("Keep clipboard history", isOn: $clipboardEnabled)
                Toggle("Skip passwords copied from password managers", isOn: $ignoreConcealed)
                LabeledContent("Saved items") {
                    HStack {
                        Text("\(clip.items.count)").monospacedDigit().foregroundStyle(.secondary)
                        Button("Clear History") { clip.clearUnpinned() }
                    }
                }
            }

            Section("Shelf") {
                LabeledContent("Files on the shelf") {
                    HStack {
                        Text("\(shelf.items.count)").monospacedDigit().foregroundStyle(.secondary)
                        Button("Clear Shelf") { shelf.clear() }
                    }
                }
            }

            FaceSettingsSection()

            MacUnlockSection()

            Section("Vault") {
                LabeledContent("Unlock with") { Text(vault.methodName).foregroundStyle(.secondary) }
                Toggle("Lock when the island closes", isOn: $vaultAutoLock)
                Button("Erase Vault…", role: .destructive) { confirmReset = true }
                    .confirmationDialog("Erase every note in the Vault?", isPresented: $confirmReset) {
                        Button("Erase Vault", role: .destructive) { vault.reset() }
                    } message: {
                        Text("The notes are removed from your Keychain. This can't be undone.")
                    }
            }
        }
        .tint(Theme.accent(for: accentColor))
        .formStyle(.grouped)
        .frame(width: 520, height: 600)
    }
}
