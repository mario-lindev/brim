import SwiftUI

// MARK: Home

struct HomeView: View {
    var body: some View {
        HStack(spacing: 12) {
            MediaCard()
            CalendarCard().frame(width: 210)
        }
    }
}

struct MediaCard: View {
    @EnvironmentObject var media: MediaModel

    var body: some View {
        Card(padding: 14) {
            HStack(spacing: 16) {
                ArtworkView(image: media.artwork, size: 112, radius: 14)
                    .shadow(color: media.tint.opacity(media.artwork == nil ? 0 : 0.35), radius: 18, y: 6)
                VStack(alignment: .leading, spacing: 0) {
                    if media.hasTrack {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(media.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                                Text(media.artist).font(.system(size: 12.5)).foregroundStyle(Theme.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            EqualizerBars(playing: media.isPlaying, tint: media.tint).frame(width: 18, height: 14)
                                .padding(.top, 3)
                        }
                        Spacer(minLength: 8)
                        Scrubber()
                        Spacer(minLength: 6)
                        HStack(spacing: 18) {
                            Spacer()
                            IconButton(symbol: "backward.fill", size: 15, help: "Previous") { media.previous() }
                            IconButton(symbol: media.isPlaying ? "pause.fill" : "play.fill", size: 17, frame: 38,
                                       filled: true, help: media.isPlaying ? "Pause" : "Play") { media.playPause() }
                            IconButton(symbol: "forward.fill", size: 15, help: "Next") { media.next() }
                            Spacer()
                        }
                    } else {
                        Spacer()
                        Text("Nothing playing").font(.system(size: 15, weight: .semibold))
                        Text("Start something in Music or Spotify and it shows up here and beside the notch.")
                            .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 3)
                        PillButton(title: "Open Music", symbol: "music.note") { media.openPlayer() }
                            .padding(.top, 10)
                        Spacer()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

struct Scrubber: View {
    @EnvironmentObject var media: MediaModel
    @State private var dragValue: Double?
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let pos = dragValue ?? media.position(at: ctx.date)
            let frac = media.duration > 0 ? pos / media.duration : 0
            VStack(spacing: 5) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule().fill(media.tint).frame(width: max(0, g.size.width * frac))
                    }
                    .frame(height: hover || dragValue != nil ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in dragValue = max(0, min(1, v.location.x / g.size.width)) * media.duration }
                        .onEnded { _ in if let d = dragValue { media.seek(to: d) }; dragValue = nil })
                }
                .frame(height: 10)
                .onHover { h in withAnimation(Theme.quick) { hover = h } }
                HStack {
                    Text(Format.clock(pos))
                    Spacer()
                    Text("-" + Format.clock(max(0, media.duration - pos)))
                }
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

struct CalendarCard: View {
    @EnvironmentObject var cal: CalendarModel

    var body: some View {
        Card(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Date(), format: .dateTime.day()).font(.system(size: 26, weight: .semibold))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Date(), format: .dateTime.weekday(.wide)).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                        Text(Date(), format: .dateTime.month(.wide)).font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Button { cal.openCalendar() } label: {
                        Image(systemName: "arrow.up.forward").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.tertiary)
                    }
                    .buttonStyle(.plain).help("Open Calendar")
                }
                switch cal.access {
                case .granted:
                    if cal.items.isEmpty {
                        Text("Nothing else on your calendar today.").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(cal.items.prefix(3)) { e in
                                HStack(spacing: 8) {
                                    Capsule().fill(e.color).frame(width: 3, height: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(e.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                        Text(e.allDay ? "All day" : "\(e.start.formatted(date: .omitted, time: .shortened)) – \(e.end.formatted(date: .omitted, time: .shortened))")
                                            .font(.system(size: 10.5)).foregroundStyle(Theme.secondary)
                                    }
                                }
                            }
                        }
                    }
                case .notDetermined, .denied:
                    Text("See what's next without leaving what you're doing.")
                        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    PillButton(title: cal.access == .denied ? "Open Privacy Settings" : "Show Calendar", symbol: "calendar") {
                        cal.requestAccess()
                    }
                }
            }
        }
    }
}

// MARK: Shelf

struct ShelfView: View {
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var island: IslandState

    var body: some View {
        if shelf.items.isEmpty {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(island.dropTargeted ? Theme.accent : Color.white.opacity(0.16),
                              style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(island.dropTargeted ? Theme.accent.opacity(0.08) : Color.clear))
                .overlay {
                    VStack(spacing: 8) {
                        Image(systemName: island.dropTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(island.dropTargeted ? Theme.accent : Theme.secondary)
                            .symbolEffect(.bounce, value: island.dropTargeted)
                        Text("Drop files here").font(.system(size: 14, weight: .semibold))
                        Text("Drag any file to the notch to park it. AirDrop it or drag it out when you need it.")
                            .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    }
                }
        } else {
            HStack(spacing: 12) {
                Scroller(axis: .horizontal) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items) { item in
                            ShelfTile(item: item).transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(island.dropTargeted ? Theme.accent.opacity(0.08) : Color.clear))

                VStack(spacing: 8) {
                    ShelfAction(symbol: "airplayaudio", title: "AirDrop all") { shelf.airDrop(shelf.items) }
                    ShelfAction(symbol: "trash", title: "Clear") { shelf.clear() }
                }
                .frame(width: 96)
            }
        }
    }
}

struct ShelfAction: View {
    var symbol: String
    var title: String
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                Text(title).font(.system(size: 11, weight: .semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(hover ? 0.12 : 0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(PressStyle())
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
    }
}

struct ShelfTile: View {
    let item: ShelfModel.Item
    @EnvironmentObject var shelf: ShelfModel
    @State private var hover = false

    var body: some View {
        VStack(spacing: 7) {
            Image(nsImage: shelf.thumbnail(item))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(Theme.secondary)
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(item.name)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(2).multilineTextAlignment(.center)
                .frame(width: 84, height: 28, alignment: .top)
        }
        .padding(.top, 12).padding(.horizontal, 6).padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(hover ? 0.1 : 0.05)))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove(item) } label: {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .heavy))
                        .frame(width: 18, height: 18).background(Circle().fill(Color.white.opacity(0.2)))
                }
                .buttonStyle(.plain).padding(5).transition(.scale.combined(with: .opacity))
            }
        }
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
        .onTapGesture(count: 2) { shelf.open(item) }
        .onDrag {
            if let u = shelf.url(item), let p = NSItemProvider(contentsOf: u) { return p }
            return NSItemProvider()
        }
        .contextMenu {
            Button("Open") { shelf.open(item) }
            Button("Show in Finder") { shelf.reveal(item) }
            Button("AirDrop") { shelf.airDrop([item]) }
            Button("Copy Path") { shelf.copyPath(item) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(item) }
        }
        .help(item.name)
    }
}

// MARK: Clipboard

struct ClipboardView: View {
    @EnvironmentObject var clip: ClipboardModel
    @AppStorage(Prefs.clipboardEnabled) private var enabled = true
    @State private var query = ""

    private var filtered: [ClipboardModel.Item] {
        let base = clip.items.sorted { ($0.pinned ? 1 : 0, $0.date) > ($1.pinned ? 1 : 0, $1.date) }
        return query.isEmpty ? base : base.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.tertiary)
                    TextField("Search clipboard", text: $query)
                        .textFieldStyle(.plain).font(.system(size: 12.5))
                }
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                PillButton(title: enabled ? "Recording" : "Paused", symbol: enabled ? "record.circle" : "pause.circle") {
                    enabled.toggle()
                }
                PillButton(title: "Clear", symbol: "trash") { clip.clearUnpinned() }
            }
            if filtered.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard").font(.system(size: 24)).foregroundStyle(Theme.tertiary)
                    Text(query.isEmpty ? "Copy something and it lands here." : "No matches.")
                        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Scroller {
                    LazyVStack(spacing: 4) {
                        ForEach(filtered) { item in ClipRow(item: item) }
                    }
                }
            }
        }
    }
}

struct ClipRow: View {
    let item: ClipboardModel.Item
    @EnvironmentObject var clip: ClipboardModel
    @State private var hover = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.tertiary).frame(width: 16)
            Text(item.text.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 12.5)).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if clip.justCopied == item.id {
                Label("Copied", systemImage: "checkmark").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent).transition(.opacity)
            } else if hover {
                Button { clip.delete(item) } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(Theme.tertiary)
            } else {
                Text(Format.ago(item.date)).font(.system(size: 10.5).monospacedDigit()).foregroundStyle(Theme.tertiary)
            }
            Button { clip.togglePin(item) } label: {
                Image(systemName: item.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(item.pinned ? Theme.accent : Theme.tertiary)
                    .rotationEffect(.degrees(35))
            }
            .buttonStyle(.plain).opacity(item.pinned || hover ? 1 : 0).help(item.pinned ? "Unpin" : "Pin")
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(hover ? 0.09 : 0.04)))
        .contentShape(Rectangle())
        .onTapGesture { clip.copy(item) }
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
        .help("Click to copy")
    }

    private var icon: String {
        let t = item.text
        if t.hasPrefix("http://") || t.hasPrefix("https://") { return "link" }
        if t.contains("\n") { return "text.alignleft" }
        return "textformat"
    }
}

// MARK: Timer

struct TimerView: View {
    @EnvironmentObject var timer: TimerModel
    private let presets: [Int] = [1, 5, 10, 15, 25, 45]

    var body: some View {
        HStack(spacing: 20) {
            TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                ZStack {
                    ProgressRing(progress: timer.isActive ? timer.progress(at: ctx.date) : 1, width: 7, tint: Theme.accent)
                    VStack(spacing: 2) {
                        Text(Format.clock(timer.remaining(at: ctx.date)))
                            .font(.system(size: 26, weight: .semibold).monospacedDigit())
                            .contentTransition(.numericText(countsDown: true))
                        Text(timer.isRunning ? "remaining" : timer.isActive ? "paused" : "ready")
                            .font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .frame(width: 136, height: 136)

            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(presets, id: \.self) { m in
                        PresetButton(minutes: m, selected: timer.isActive && Int(timer.total) == m * 60) {
                            withAnimation(Theme.quick) { timer.start(TimeInterval(m * 60)) }
                        }
                    }
                }
                HStack(spacing: 8) {
                    PillButton(title: timer.isRunning ? "Pause" : timer.isActive ? "Resume" : "Start",
                               symbol: timer.isRunning ? "pause.fill" : "play.fill", prominent: true) {
                        withAnimation(Theme.quick) { timer.isActive ? timer.toggle() : timer.start(timer.total) }
                    }
                    PillButton(title: "+1 min", symbol: "plus") { timer.add(60) }
                    PillButton(title: "Reset", symbol: "arrow.counterclockwise") { withAnimation(Theme.quick) { timer.reset() } }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxHeight: .infinity)
    }
}

struct PresetButton: View {
    var minutes: Int
    var selected: Bool
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(minutes)").font(.system(size: 15, weight: .semibold).monospacedDigit())
                Text("min").font(.system(size: 11)).foregroundStyle(selected ? Color.black.opacity(0.6) : Theme.secondary)
            }
            .foregroundStyle(selected ? Color.black : .white)
            .frame(maxWidth: .infinity).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(selected ? Theme.accent : Color.white.opacity(hover ? 0.12 : 0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(PressStyle())
        .onHover { h in withAnimation(Theme.quick) { hover = h } }
    }
}

// MARK: Vault

struct VaultView: View {
    @EnvironmentObject var vault: VaultModel
    @EnvironmentObject var face: FaceModel
    @AppStorage(Prefs.faceUnlock) private var faceUnlock = true
    @AppStorage(Prefs.faceAutoScan) private var autoScan = true

    private var useFace: Bool { faceUnlock && face.enrolled }

    var body: some View {
        if vault.unlocked { VaultNotesView().transition(.opacity) } else { locked.transition(.opacity) }
    }

    private var locked: some View {
        HStack(spacing: 22) {
            Group {
                if useFace { FaceScanCircle() } else {
                    ZStack {
                        Circle().fill(Theme.accent.opacity(0.12))
                        Circle().strokeBorder(Theme.accent.opacity(0.3))
                        Image(systemName: vault.methodSymbol)
                            .font(.system(size: 38, weight: .regular))
                            .foregroundStyle(Theme.accent)
                            .symbolEffect(.pulse, options: .repeating)
                    }
                }
            }
            .frame(width: 104, height: 104)
            .onTapGesture { useFace ? vault.unlock(with: face) : vault.unlock() }

            VStack(alignment: .leading, spacing: 6) {
                Text("Vault is locked").font(.system(size: 17, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 12.5)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .animation(nil, value: subtitle)
                HStack(spacing: 8) {
                    if useFace {
                        PillButton(title: scanning ? "Scanning…" : "Unlock with Face", symbol: "faceid", prominent: true) {
                            vault.unlock(with: face)
                        }
                        PillButton(title: "Use \(vault.methodName)", symbol: vault.methodSymbol) {
                            face.cancel(); vault.unlock()
                        }
                    } else {
                        PillButton(title: "Unlock with \(vault.methodName)", symbol: vault.methodSymbol, prominent: true) { vault.unlock() }
                    }
                }
                .padding(.top, 6)
                if let e = vault.error {
                    Text(e).font(.system(size: 11)).foregroundStyle(Color(red: 1, green: 0.45, blue: 0.4))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        .onAppear { if useFace && autoScan && !IslandView.rendering { vault.unlock(with: face) } }
        .onDisappear { face.cancel() }
    }

    private var scanning: Bool { if case .scanning = face.phase { return true }; return false }

    private var subtitle: String {
        guard useFace else { return "Private notes, kept in your Keychain. It locks again when the island closes." }
        switch face.phase {
        case .scanning(let s): return s
        case .failed(let s): return s
        case .matched: return "Welcome back."
        default: return "Look at the camera to open your private notes."
        }
    }
}

struct VaultNotesView: View {
    @EnvironmentObject var vault: VaultModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 6) {
                HStack {
                    Text("Notes").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    IconButton(symbol: "square.and.pencil", size: 12, frame: 24, help: "New note") { vault.newNote() }
                    IconButton(symbol: "lock.fill", size: 11, frame: 24, help: "Lock") { vault.lock() }
                }
                Scroller {
                    VStack(spacing: 3) {
                        ForEach(vault.notes) { n in
                            let sel = vault.selection == n.id
                            VStack(alignment: .leading, spacing: 1) {
                                Text(n.title.isEmpty ? "New note" : n.title)
                                    .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    .foregroundStyle(sel ? Color.black : (n.title.isEmpty ? Theme.secondary : .white))
                                Text(n.updated, format: .dateTime.month(.abbreviated).day())
                                    .font(.system(size: 10)).foregroundStyle(sel ? Color.black.opacity(0.55) : Theme.tertiary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(sel ? Theme.accent : Color.white.opacity(0.04)))
                            .contentShape(Rectangle())
                            .onTapGesture { withAnimation(Theme.quick) { vault.selection = n.id } }
                            .contextMenu { Button("Delete Note", role: .destructive) { vault.delete(n.id) } }
                        }
                    }
                }
            }
            .frame(width: 170)

            Card(padding: 12) {
                if let id = vault.selection, let note = vault.binding(for: id) {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Title", text: note.title)
                            .textFieldStyle(.plain).font(.system(size: 15, weight: .semibold))
                        TextEditor(text: note.body)
                            .scrollContentBackground(.hidden)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                } else {
                    VStack(spacing: 8) {
                        Text("No notes yet").font(.system(size: 13, weight: .semibold))
                        PillButton(title: "New Note", symbol: "square.and.pencil") { vault.newNote() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}
