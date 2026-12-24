import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var spotify: SpotifyController
    @ObservedObject var system: SystemMonitor
    let clipboard: ClipboardManager
    @ObservedObject var claude: ClaudeUsage

    private var accent: Color { settings.accent.color(album: spotify.accent) }

    var body: some View {
        ScrollView(showsIndicators: false) { content }
    }

    var content: some View {
            HStack(alignment: .top, spacing: 26) {
                VStack(alignment: .leading, spacing: 14) {
                    section("Accent color") {
                        HStack(spacing: 7) {
                            ForEach(AccentChoice.allCases) { choice in swatch(choice) }
                        }
                    }
                    section("Background") {
                        segmented($settings.background, BackgroundStyle.allCases) { $0.label }
                    }
                    section("Tabs") {
                        HStack(spacing: 6) {
                            ForEach(NotchTab.userTabs) { tab in tabChip(tab) }
                        }
                        row("Calendar on Home", $settings.showCalendarOnHome)
                        row("Reopen on last tab", $settings.rememberLastTab)
                    }
                    section("Opening") {
                        segmented($settings.openTrigger, OpenTrigger.allCases) { "Open on \($0.label.lowercased())" }
                        segmented($settings.hoverDelay, [0.0, 0.12, 0.4]) { $0 == 0 ? "Instant" : $0 < 0.2 ? "Quick" : "Relaxed" }
                            .disabled(settings.openTrigger == .click)
                        segmented($settings.panelSize, PanelSize.allCases) { $0.label }
                    }
                    section("Middle, on screens without a notch") {
                        caption("While music plays")
                        segmented($settings.middleMusic, MiddleMusic.allCases) { $0.label }
                        caption("The rest of the time")
                        segmented($settings.middleIdle, MiddleIdle.allCases) { $0.label }
                    }
                    section("Claude Code usage") {
                        row("Right of the closed notch", $settings.claudeInNotch)
                        row("In the open panel", $settings.claudeInHeader)
                        segmented($settings.claudePeriod, ClaudePeriod.allCases) { $0.label }
                        caption(claudeStatus)
                    }
                }
                .frame(width: 290)

                VStack(alignment: .leading, spacing: 14) {
                    section("Closed notch") {
                        row("Music & timer beside notch", $settings.showLiveActivity)
                        row("Visualizer bars", $settings.showVisualizer)
                    }
                    section("Header") {
                        row("Battery", $settings.showBattery)
                        row("Keep-awake button ☕", $settings.showKeepAwake)
                    }
                    section("Spotify") {
                        row("Auto-skip ads", $spotify.autoSkipAds)
                        row("Hide Spotify after restart", $settings.hideSpotifyAfterRestart)
                        HStack {
                            Text("\(spotify.adsSkipped) ads skipped").foregroundStyle(.white.opacity(0.5))
                            Spacer()
                            Button("Reset count") { spotify.adsSkipped = 0 }.buttonStyle(.plain).foregroundStyle(accent)
                        }
                        .font(.system(size: 11))
                    }
                    section("Clipboard history") {
                        segmented($settings.clipboardLimit, [25, 50, 100, 200]) { "\($0)" }
                            .onChange(of: settings.clipboardLimit) { clipboard.applyLimit() }
                    }
                    section("Timer sound") {
                        Picker("", selection: $settings.timerSound) {
                            ForEach(AppSettings.timerSounds, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 140)
                        .onChange(of: settings.timerSound) { NSSound(named: NSSound.Name(settings.timerSound))?.play() }
                    }
                    section("General") {
                        row("Haptic feedback", $settings.haptics)
                        row("Launch at login", Binding(get: { system.launchAtLogin }, set: { system.setLaunchAtLogin($0) }))
                        HStack(spacing: 8) {
                            pill("Reset settings") { settings.resetAll() }
                            pill("Quit Notch") { NSApp.terminate(nil) }
                        }
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
    }

    private var claudeStatus: String {
        guard settings.claudeInNotch || settings.claudeInHeader || settings.middleIdle == .claude else {
            return "Counts tokens from Claude Code's logs on this Mac."
        }
        guard let text = claude.text else { return "No Claude Code logs found on this Mac yet." }
        return "\(text) tokens, without cache reads. This isn't your plan limit."
    }

    // MARK: - Building blocks

    private func caption(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title.uppercased())
                .font(.system(size: 9, weight: .semibold)).tracking(0.6)
                .foregroundStyle(.white.opacity(0.4))
            content()
        }
    }

    private func row(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 12))
            Spacer(minLength: 8)
            Toggle("", isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(accent)
        }
    }

    private func segmented<T: Hashable>(_ value: Binding<T>, _ options: [T], label: @escaping (T) -> String) -> some View {
        Picker("", selection: value) {
            ForEach(options, id: \.self) { Text(label($0)).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.small)
    }

    private func swatch(_ choice: AccentChoice) -> some View {
        let selected = settings.accent == choice
        return Button { settings.accent = choice } label: {
            ZStack {
                if choice == .album {
                    Circle().fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .red], center: .center))
                    Image(systemName: "music.note").font(.system(size: 9, weight: .bold)).foregroundStyle(.black)
                } else {
                    Circle().fill(choice.color(album: .white))
                }
            }
            .frame(width: 22, height: 22)
            .padding(3)
            .overlay(Circle().strokeBorder(Color.white.opacity(selected ? 0.9 : 0), lineWidth: 2))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(choice == .album ? "Match album art" : choice.rawValue.capitalized)
    }

    private func tabChip(_ tab: NotchTab) -> some View {
        let on = settings.enabledTabs.contains(tab)
        return Button { settings.toggleTab(tab) } label: {
            Image(systemName: tab.icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 40, height: 28)
                .foregroundStyle(on ? Color.black : Color.white.opacity(0.4))
                .background(RoundedRectangle(cornerRadius: 8).fill(on ? accent : Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .help("\(on ? "Hide" : "Show") \(tab.title)")
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }
}
