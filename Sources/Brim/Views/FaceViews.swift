import SwiftUI

/// The round camera view with a ring that sweeps while it looks and turns solid on a match.
struct FaceScanCircle: View {
    @EnvironmentObject var face: FaceModel
    var size: CGFloat = 104

    var body: some View {
        ZStack {
            Circle().fill(Theme.accent.opacity(0.1))
            if let f = face.frame {
                Image(decorative: f, scale: 1)
                    .resizable().aspectRatio(contentMode: .fill)
                    .frame(width: size - 10, height: size - 10)
                    .clipShape(Circle())
                    .transition(.opacity)
            } else {
                Image(systemName: icon)
                    .font(.system(size: size * 0.36, weight: .regular))
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
            ring
        }
        .frame(width: size, height: size)
        .animation(Theme.quick, value: face.phase)
    }

    private var icon: String {
        switch face.phase {
        case .matched: return "checkmark"
        case .failed: return "faceid"
        default: return "faceid"
        }
    }

    private var tint: Color {
        if case .failed = face.phase { return Color(red: 1, green: 0.45, blue: 0.4) }
        if case .matched = face.phase { return Color(red: 0.36, green: 0.86, blue: 0.47) }
        return Theme.accent
    }

    @ViewBuilder private var ring: some View {
        switch face.phase {
        case .scanning:
            TimelineView(.animation) { ctx in
                Circle().trim(from: 0, to: 0.28)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360))
            }
        case .enrolling(let p):
            ProgressRing(progress: p, width: 3, tint: Theme.accent)
        case .matched:
            Circle().strokeBorder(Color(red: 0.36, green: 0.86, blue: 0.47), lineWidth: 3)
        default:
            Circle().strokeBorder(tint.opacity(0.35))
        }
    }
}

/// Settings rows: set up, scan again, or remove the face; the blink and auto-scan switches.
struct FaceSettingsSection: View {
    @EnvironmentObject var face: FaceModel
    @AppStorage(Prefs.faceUnlock) private var faceUnlock = true
    @AppStorage(Prefs.faceAutoScan) private var autoScan = true
    @AppStorage(Prefs.faceRequireBlink) private var requireBlink = true

    var body: some View {
        Section {
            HStack(spacing: 16) {
                FaceScanCircle(size: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        if enrolling {
                            Button("Cancel") { face.cancel() }
                        } else if face.enrolled {
                            Button("Scan Again") { face.enroll() }
                            Button("Remove Face", role: .destructive) { face.remove() }
                        } else {
                            Button("Set Up Face Unlock…") { face.enroll() }.buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.vertical, 4)
            Toggle("Unlock the Vault with my face", isOn: $faceUnlock).disabled(!face.enrolled)
            Toggle("Start scanning as soon as the Vault opens", isOn: $autoScan).disabled(!face.enrolled || !faceUnlock)
            Toggle("Require a blink (stops a photo from unlocking it)", isOn: $requireBlink).disabled(!face.enrolled)
        } header: {
            Text("Face unlock")
        } footer: {
            Text("Uses the built-in camera and Apple's Vision framework on this Mac. Nothing leaves the Mac. A flat camera is easier to fool than real Face ID, so Touch ID and your password always work too.")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var enrolling: Bool { if case .enrolling = face.phase { return true }; return false }

    private var title: String {
        switch face.phase {
        case .enrolling(let p): return "Scanning… \(Int(p * 100))%"
        case .failed(let s) where !face.enrolled: return s
        default: return face.enrolled ? "Face unlock is on" : "Not set up"
        }
    }

    private var detail: String {
        if enrolling { return "Look at the camera and turn your head a little side to side." }
        return face.enrolled ? "Open the Vault and look at the camera." : "Touch ID or your password confirms it's you first."
    }
}
