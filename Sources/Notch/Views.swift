import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shape

/// Notch silhouette: concave "ears" at the top corners and rounded bottom corners.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        let t = topRadius, b = bottomRadius
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY + t), control: CGPoint(x: r.minX + t, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + t, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + t + b, y: r.maxY), control: CGPoint(x: r.minX + t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - t, y: r.maxY - b), control: CGPoint(x: r.maxX - t, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - t, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Root

struct NotchRootView: View {
    @EnvironmentObject var model: NotchModel

    var body: some View {
        let size = model.currentSize
        let shape = NotchShape(topRadius: model.isExpanded ? 16 : 6, bottomRadius: model.isExpanded ? 26 : 10)
        ZStack(alignment: .top) {
            Color.black
            if model.isExpanded {
                switch model.settings.background {
                case .black: EmptyView()
                case .graphite: Color(white: 0.12)
                case .tinted:
                    RadialGradient(colors: [model.accent.opacity(0.38), .clear],
                                   center: .topLeading, startRadius: 0, endRadius: 520)
                }
            }
            if model.isExpanded && model.prompter.isReading {
                PrompterReader(prompter: model.prompter, topInset: model.notchSize.height, accent: model.accent)
                    .transition(.opacity)
            } else if model.isExpanded {
                ExpandedView()
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                CollapsedView()
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .shadow(color: .black.opacity(model.isExpanded ? 0.5 : 0), radius: 16, y: 8)
        .offset(x: model.centerOffset)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: size)
        .frame(width: NotchWindowController.windowSize.width,
               height: NotchWindowController.windowSize.height, alignment: .top)
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Collapsed "live activity"

struct CollapsedView: View {
    @EnvironmentObject var model: NotchModel

    var body: some View {
        let spotify = model.spotify, timer = model.timer
        HStack(spacing: 0) {
            if model.showsLiveActivity {
                Group {
                    if spotify.isRestarting {
                        Image(systemName: "forward.end.fill").foregroundStyle(.green)
                    } else if spotify.isPlaying, let art = spotify.artwork {
                        Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                            .frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6))
                    } else if spotify.isPlaying {
                        Image(systemName: "music.note").foregroundStyle(model.accent)
                    } else {
                        Image(systemName: "timer").foregroundStyle(model.accent)
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .frame(width: model.wingWidth)

            }

            Group {
                if let text = model.middleText {
                    Text(text).font(.system(size: 12, weight: .medium)).lineLimit(1)
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 8)
                } else {
                    Color.clear
                }
            }
            .frame(width: model.middleWidth)

            if model.showsLiveActivity {
                Group {
                    if timer.isRunning {
                        Text(TimerManager.format(timer.remaining))
                            .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(model.accent)
                    } else if spotify.isRestarting {
                        Text("AD").font(.system(size: 10, weight: .heavy)).foregroundStyle(.green)
                    } else if model.settings.showVisualizer {
                        Visualizer(playing: spotify.isPlaying, color: model.accent)
                    }
                }
                .frame(width: model.wingWidth)
            }

            if let usage = model.claudeNotchText {
                ClaudeLabel(text: usage).frame(width: model.claudeWidth)
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ClaudeLabel: View {
    var text: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "sparkle").font(.system(size: 9, weight: .bold))
                .foregroundStyle(Color(red: 0.85, green: 0.47, blue: 0.34))
            Text(text).font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
        }
        .lineLimit(1)
        .fixedSize()
    }
}

struct Visualizer: View {
    var playing: Bool
    var color: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { ctx in
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { _ in
                    Capsule().fill(color)
                        .frame(width: 3, height: playing ? CGFloat.random(in: 4...15) : 3)
                }
            }
            .frame(height: 16)
            .animation(.easeInOut(duration: 0.2), value: ctx.date)
        }
    }
}

// MARK: - Expanded

struct ExpandedView: View {
    @EnvironmentObject var model: NotchModel
    @StateObject private var dropTargeted = Box(false)

    var body: some View {
        VStack(spacing: 10) {
            // The top strip covers the menu bar, where macOS swallows clicks, so controls start below it.
            Color.clear.frame(height: model.notchSize.height - 4)
            HeaderView(system: model.system, spotify: model.spotify)
                .frame(height: 26)
            Group {
                switch model.tab {
                case .home: HomeView()
                case .clipboard: ClipboardView(clipboard: model.clipboard)
                case .shelf: ShelfView(shelf: model.shelf)
                case .notes: NotesView()
                case .prompter: PrompterView(prompter: model.prompter, accent: model.accent)
                case .timer: TimerView(timer: model.timer, accent: model.accent)
                case .settings: SettingsView(settings: model.settings, spotify: model.spotify,
                                             system: model.system, clipboard: model.clipboard,
                                             claude: model.claude)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 16)
        .foregroundStyle(.white)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted.value) { providers in
            model.shelf.add(providers)
            model.tab = .shelf
            return true
        }
        .overlay {
            if dropTargeted.value {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [7]))
                    .padding(EdgeInsets(top: model.notchSize.height + 6, leading: 22, bottom: 8, trailing: 22))
            }
        }
    }
}

struct HeaderView: View {
    @EnvironmentObject var model: NotchModel
    @ObservedObject var system: SystemMonitor
    @ObservedObject var spotify: SpotifyController

    var body: some View {
        HStack(spacing: 4) {
            ForEach(model.settings.enabledTabs) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.2)) { model.tab = tab }
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 32, height: 24)
                        .foregroundStyle(model.tab == tab ? Color.white : Color.white.opacity(0.45))
                        .background(Capsule().fill(Color.white.opacity(model.tab == tab ? 0.16 : 0)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(tab.title)
            }

            Spacer()

            if model.settings.claudeInHeader, let usage = model.claude.text {
                ClaudeLabel(text: usage)
                    .padding(.horizontal, 6)
                    .help("Claude Code tokens, \(model.settings.claudePeriod.label.lowercased())")
            }

            if model.settings.showKeepAwake {
            Button { system.toggleCaffeinate() } label: {
                Image(systemName: system.caffeinated ? "cup.and.saucer.fill" : "cup.and.saucer")
                    .foregroundStyle(system.caffeinated ? Color.orange : Color.white.opacity(0.5))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(system.caffeinated ? "Keeping your Mac awake (screen won't sleep) — click to stop" : "Keep Mac awake")
            }

            if model.settings.showBattery, let level = system.batteryLevel {
                HStack(spacing: 4) {
                    Text("\(level)%").font(.system(size: 11, weight: .medium)).monospacedDigit()
                    Image(systemName: system.batterySymbol)
                        .foregroundStyle(system.isCharging ? Color.green : (level <= 20 ? Color.red : Color.white))
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 4)
            }

            Button {
                withAnimation(.snappy(duration: 0.2)) {
                    model.tab = model.tab == .settings ? (model.settings.enabledTabs.first ?? .home) : .settings
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .foregroundStyle(model.tab == .settings ? Color.white : Color.white.opacity(0.5))
                    .frame(width: 28, height: 24)
                    .background(Capsule().fill(Color.white.opacity(model.tab == .settings ? 0.16 : 0)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Settings")
        }
        .font(.system(size: 12))
    }
}

// MARK: - Home (media + calendar)

struct HomeView: View {
    @EnvironmentObject var model: NotchModel

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            if model.settings.showCalendarOnHome {
                MediaCard(spotify: model.spotify, accent: model.accent).frame(width: 380)
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
                CalendarCard(calendar: model.calendar)
            } else {
                MediaCard(spotify: model.spotify, accent: model.accent)
            }
        }
    }
}

struct MediaCard: View {
    @ObservedObject var spotify: SpotifyController
    var accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !spotify.isInstalled {
                placeholder(icon: "music.note", text: "Spotify isn't installed")
            } else if spotify.isRestarting {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Restarting Spotify…").font(.system(size: 13, weight: .medium))
                }
                .frame(maxWidth: .infinity, minHeight: 92)
            } else if spotify.needsPermission {
                VStack(spacing: 8) {
                    Text("Notch needs permission to control Spotify").font(.system(size: 12))
                    Button("Open Automation Settings") { spotify.openAutomationSettings() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, minHeight: 92)
            } else if !spotify.isRunning {
                VStack(spacing: 8) {
                    Image(systemName: "music.note").font(.system(size: 24)).foregroundStyle(.green)
                    Button("Open Spotify") { spotify.launch() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, minHeight: 92)
            } else {
                player
            }

            if spotify.isInstalled { adBar }
        }
    }

    private var player: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08))
                if let art = spotify.artwork {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note").font(.system(size: 26)).foregroundStyle(.white.opacity(0.4))
                }
            }
            .frame(width: 92, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .shadow(color: accent.opacity(0.35), radius: 10)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(spotify.hasTrack ? spotify.title : "Nothing playing")
                        .font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    if spotify.isAd {
                        Text("AD").font(.system(size: 9, weight: .heavy))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.yellow)).foregroundStyle(.black)
                    }
                }
                Text(spotify.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                Spacer(minLength: 4)
                ProgressRow(spotify: spotify, accent: accent)
                HStack(spacing: 16) {
                    iconButton("backward.fill", size: 14) { spotify.previous() }
                    iconButton(spotify.isPlaying ? "pause.fill" : "play.fill", size: 20) { spotify.playPause() }
                    iconButton("forward.fill", size: 14) { spotify.next() }
                    Spacer(minLength: 4)
                    Image(systemName: "speaker.wave.2.fill").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                    Slider(value: Binding(get: { spotify.volume }, set: { spotify.setVolume($0) }), in: 0...100)
                        .controlSize(.mini)
                        .tint(accent)
                        .frame(width: 80)
                }
            }
        }
        .frame(height: 92)
    }

    private var adBar: some View {
        HStack(spacing: 8) {
            Toggle(isOn: $spotify.autoSkipAds) {
                Text("Auto-skip ads").font(.system(size: 11, weight: .medium))
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(accent)

            Text("\(spotify.adsSkipped) skipped")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))

            Spacer()

            Button { spotify.restartSpotify(skippingAd: spotify.isAd) } label: {
                Label("Restart Spotify", systemImage: "arrow.clockwise")
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .disabled(spotify.isRestarting)
            .help("Quit and reopen Spotify, then resume playback (skips the current ad)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
    }

    private func iconButton(_ name: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size)).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func placeholder(icon: String, text: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 24))
            Text(text).font(.system(size: 12))
        }
        .foregroundStyle(.white.opacity(0.5))
        .frame(maxWidth: .infinity, minHeight: 92)
    }
}

struct ProgressRow: View {
    @ObservedObject var spotify: SpotifyController
    var accent: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
            let pos = spotify.estimatedPosition(at: ctx.date)
            let frac = spotify.duration > 0 ? min(1, pos / spotify.duration) : 0
            HStack(spacing: 6) {
                Text(TimerManager.format(pos)).frame(width: 32, alignment: .leading)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.15))
                        Capsule().fill(accent).frame(width: geo.size.width * frac)
                    }
                    .frame(height: 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                        guard spotify.duration > 0 else { return }
                        spotify.seek(to: max(0, min(1, v.location.x / geo.size.width)) * spotify.duration)
                    })
                }
                .frame(height: 12)
                Text(TimerManager.format(spotify.duration)).frame(width: 32, alignment: .trailing)
            }
            .font(.system(size: 9, weight: .medium)).monospacedDigit()
            .foregroundStyle(.white.opacity(0.5))
        }
    }
}

struct CalendarCard: View {
    @ObservedObject var calendar: CalendarManager

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Date.now, format: .dateTime.month(.abbreviated).day())
                    .font(.system(size: 20, weight: .bold))
                Text(Date.now, format: .dateTime.weekday(.wide))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            }

            if !calendar.authorized {
                Spacer()
                Button(calendar.denied ? "Allow in Privacy Settings" : "Show my events") { calendar.requestAccess() }
                    .controlSize(.small)
                Spacer()
            } else if calendar.events.isEmpty {
                Text("Nothing else today 🎉").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(calendar.events) { ev in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 2).fill(ev.color).frame(width: 3, height: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(ev.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                    Text(timeLabel(ev)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func timeLabel(_ ev: CalEvent) -> String {
        let day = Calendar.current.isDateInToday(ev.start) ? "" : "Tomorrow · "
        if ev.allDay { return day + "All day" }
        let f = Date.FormatStyle.dateTime.hour().minute()
        if ev.start <= Date() { return "Now · until \(ev.end.formatted(f))" }
        return day + "\(ev.start.formatted(f)) – \(ev.end.formatted(f))"
    }
}

// MARK: - Clipboard

struct ClipboardView: View {
    @ObservedObject var clipboard: ClipboardManager
    @StateObject private var queryBox = Box("")
    @StateObject private var copiedBox = Box<UUID?>(nil)

    private var filtered: [ClipItem] {
        let all = clipboard.sorted
        guard !queryBox.value.isEmpty else { return all }
        return all.filter { $0.text.localizedCaseInsensitiveContains(queryBox.value) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.4))
                    TextField("Search clipboard", text: $queryBox.value).textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))

                Button("Clear") { clipboard.clearUnpinned() }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }

            if filtered.isEmpty {
                Text(queryBox.value.isEmpty ? "Copy something and it'll show up here" : "No matches")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.4))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 3) {
                        ForEach(filtered) { item in
                            ClipRow(item: item, copied: copiedBox.value == item.id,
                                    onCopy: {
                                        clipboard.copy(item)
                                        copiedBox.value = item.id
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                            if copiedBox.value == item.id { copiedBox.value = nil }
                                        }
                                    },
                                    onPin: { clipboard.togglePin(item) },
                                    onDelete: { clipboard.delete(item) })
                        }
                    }
                }
            }
        }
    }
}

struct ClipRow: View {
    let item: ClipItem
    let copied: Bool
    let onCopy: () -> Void
    let onPin: () -> Void
    let onDelete: () -> Void
    @StateObject private var hoverBox = Box(false)

    var body: some View {
        HStack(spacing: 10) {
            thumbnail.frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.preview).font(.system(size: 12)).lineLimit(1)
                Text([item.sourceApp, item.date.formatted(.relative(presentation: .named))]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 9)).foregroundStyle(.white.opacity(0.4))
            }
            Spacer(minLength: 4)
            if copied {
                Text("Copied").font(.system(size: 10, weight: .semibold)).foregroundStyle(.green)
            }
            if hoverBox.value || item.pinned {
                Button(action: onPin) {
                    Image(systemName: item.pinned ? "pin.fill" : "pin").foregroundStyle(item.pinned ? Color.yellow : Color.white.opacity(0.5))
                }.buttonStyle(.plain)
            }
            if hoverBox.value {
                Button(action: onDelete) {
                    Image(systemName: "xmark").foregroundStyle(.white.opacity(0.5))
                }.buttonStyle(.plain)
            }
        }
        .font(.system(size: 11))
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(hoverBox.value ? 0.1 : 0.04)))
        .contentShape(Rectangle())
        .onHover { hoverBox.value = $0 }
        .onTapGesture(perform: onCopy)
        .help("Click to copy")
    }

    @ViewBuilder private var thumbnail: some View {
        switch item.kind {
        case .image:
            if let data = item.imageData, let img = NSImage(data: data) {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
        case .file:
            let first = String(item.text.split(separator: "\n").first ?? "")
            Image(nsImage: NSWorkspace.shared.icon(forFile: first)).resizable()
        case .text:
            Image(systemName: item.text.hasPrefix("http") ? "link" : "text.alignleft")
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

// MARK: - Shelf

struct ShelfView: View {
    @ObservedObject var shelf: ShelfManager

    var body: some View {
        if shelf.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down.fill").font(.system(size: 28))
                Text("Drop files here to hold onto them").font(.system(size: 13, weight: .medium))
                Text("Drag them back out to any app when you need them")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
            .foregroundStyle(.white.opacity(0.75))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 16)
                .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6])))
        } else {
            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(shelf.items, id: \.self) { url in
                            ShelfItem(url: url) { shelf.remove(url) }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: .infinity)
                HStack {
                    Text("\(shelf.items.count) item\(shelf.items.count == 1 ? "" : "s") · drag out or double-click to open")
                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                    Spacer()
                    Button { shelf.airDrop() } label: { Label("AirDrop", systemImage: "airplayaudio") }
                    Button { shelf.clear() } label: { Label("Clear", systemImage: "trash") }
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
            }
        }
    }
}

struct ShelfItem: View {
    let url: URL
    let onRemove: () -> Void
    @StateObject private var hoverBox = Box(false)

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().frame(width: 54, height: 54)
            Text(url.lastPathComponent)
                .font(.system(size: 10)).lineLimit(2).multilineTextAlignment(.center)
                .frame(width: 80)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(hoverBox.value ? 0.1 : 0)))
        .overlay(alignment: .topTrailing) {
            if hoverBox.value {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 14)).foregroundStyle(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .onHover { hoverBox.value = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Remove from Shelf", action: onRemove)
        }
    }
}

// MARK: - Notes

struct NotesView: View {
    @AppStorage("notes") private var notes = ""

    var body: some View {
        TextEditor(text: $notes)
            .font(.system(size: 13))
            .scrollContentBackground(.hidden)
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
            .overlay(alignment: .topLeading) {
                if notes.isEmpty {
                    Text("Jot something down…").font(.system(size: 13)).foregroundStyle(.white.opacity(0.3))
                        .padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                }
            }
    }
}

// MARK: - Timer

struct TimerView: View {
    @ObservedObject var timer: TimerManager
    var accent: Color

    var body: some View {
        HStack(spacing: 28) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                Circle().trim(from: 0, to: timer.progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.progress)
                Text(TimerManager.format(timer.remaining))
                    .font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 140, height: 140)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    ForEach([5, 10, 15, 25, 45, 60], id: \.self) { m in
                        Button { timer.set(minutes: m) } label: {
                            Text("\(m)m").font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(Color.white.opacity(timer.duration == TimeInterval(m * 60) ? 0.2 : 0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 10) {
                    Button { timer.toggle() } label: {
                        Label(timer.isRunning ? "Pause" : "Start", systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            .background(Capsule().fill(accent))
                            .foregroundStyle(.black)
                    }
                    Button { timer.add(minutes: 1) } label: {
                        Text("+1 min").font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    Button { timer.reset() } label: {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 12, weight: .semibold))
                            .padding(8).background(Circle().fill(Color.white.opacity(0.1)))
                    }
                }
                .buttonStyle(.plain)
                Text("The notch shows the countdown while it runs and chimes when it's done.")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Stand-in for @State (the Command Line Tools SDK lacks the SwiftUI macro plugin).
final class Box<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}
