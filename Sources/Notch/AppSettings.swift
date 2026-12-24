import SwiftUI

enum AccentChoice: String, CaseIterable, Identifiable {
    case album, green, blue, purple, pink, red, orange, yellow, white
    var id: String { rawValue }

    func color(album: Color) -> Color {
        switch self {
        case .album: return album
        case .green: return Color(red: 0.12, green: 0.84, blue: 0.38)
        case .blue: return Color(red: 0.25, green: 0.56, blue: 1.0)
        case .purple: return Color(red: 0.69, green: 0.45, blue: 1.0)
        case .pink: return Color(red: 1.0, green: 0.42, blue: 0.7)
        case .red: return Color(red: 1.0, green: 0.33, blue: 0.33)
        case .orange: return Color(red: 1.0, green: 0.6, blue: 0.2)
        case .yellow: return Color(red: 1.0, green: 0.84, blue: 0.25)
        case .white: return .white
        }
    }
}

enum OpenTrigger: String, CaseIterable, Identifiable {
    case hover, click
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum PanelSize: String, CaseIterable, Identifiable {
    case compact, regular, large
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var width: CGFloat {
        switch self {
        case .compact: return 620
        case .regular: return 680
        case .large: return 750
        }
    }
}

enum BackgroundStyle: String, CaseIterable, Identifiable {
    case black, tinted, graphite
    var id: String { rawValue }
    var label: String {
        switch self {
        case .black: return "Black"
        case .tinted: return "Color glow"
        case .graphite: return "Graphite"
        }
    }
}

/// What the middle of the closed notch shows on displays without a camera housing.
enum MiddleMusic: String, CaseIterable, Identifiable {
    case song, songArtist, nothing
    var id: String { rawValue }
    var label: String {
        switch self {
        case .song: return "Song"
        case .songArtist: return "Song & artist"
        case .nothing: return "Nothing"
        }
    }
}

enum MiddleIdle: String, CaseIterable, Identifiable {
    case event, date, claude, nothing
    var id: String { rawValue }
    var label: String {
        switch self {
        case .event: return "Event"
        case .date: return "Date"
        case .claude: return "Claude"
        case .nothing: return "Nothing"
        }
    }
}

/// All user preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    @Published var accent: AccentChoice { didSet { d.set(accent.rawValue, forKey: "accent") } }
    @Published var background: BackgroundStyle { didSet { d.set(background.rawValue, forKey: "background") } }
    @Published var enabledTabs: [NotchTab] { didSet { d.set(enabledTabs.map(\.rawValue), forKey: "enabledTabs") } }
    @Published var showCalendarOnHome: Bool { didSet { d.set(showCalendarOnHome, forKey: "showCalendarOnHome") } }
    @Published var rememberLastTab: Bool { didSet { d.set(rememberLastTab, forKey: "rememberLastTab") } }
    @Published var openTrigger: OpenTrigger { didSet { d.set(openTrigger.rawValue, forKey: "openTrigger") } }
    @Published var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var panelSize: PanelSize { didSet { d.set(panelSize.rawValue, forKey: "panelSize") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    @Published var showLiveActivity: Bool { didSet { d.set(showLiveActivity, forKey: "showLiveActivity") } }
    @Published var showVisualizer: Bool { didSet { d.set(showVisualizer, forKey: "showVisualizer") } }
    @Published var showBattery: Bool { didSet { d.set(showBattery, forKey: "showBattery") } }
    @Published var showKeepAwake: Bool { didSet { d.set(showKeepAwake, forKey: "showKeepAwake") } }
    @Published var clipboardLimit: Int { didSet { d.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var timerSound: String { didSet { d.set(timerSound, forKey: "timerSound") } }
    @Published var hideSpotifyAfterRestart: Bool { didSet { d.set(hideSpotifyAfterRestart, forKey: "hideSpotifyAfterRestart") } }

    @Published var claudeInNotch: Bool { didSet { d.set(claudeInNotch, forKey: "claudeInNotch") } }
    @Published var claudeInHeader: Bool { didSet { d.set(claudeInHeader, forKey: "claudeInHeader") } }
    @Published var claudePeriod: ClaudePeriod { didSet { d.set(claudePeriod.rawValue, forKey: "claudePeriod") } }
    @Published var middleMusic: MiddleMusic { didSet { d.set(middleMusic.rawValue, forKey: "middleMusic") } }
    @Published var middleIdle: MiddleIdle { didSet { d.set(middleIdle.rawValue, forKey: "middleIdle") } }

    static let timerSounds = ["Glass", "Hero", "Ping", "Purr", "Submarine", "Funk", "Blow", "Pop", "Sosumi", "Tink"]

    private init() {
        let d = UserDefaults.standard
        func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
        accent = AccentChoice(rawValue: d.string(forKey: "accent") ?? "") ?? .album
        background = BackgroundStyle(rawValue: d.string(forKey: "background") ?? "") ?? .black
        let tabs = (d.stringArray(forKey: "enabledTabs") ?? []).compactMap(NotchTab.init(rawValue:))
        // Tabs added in an update start out visible, even if the tab list was customised before.
        let known = d.stringArray(forKey: "knownTabs") ?? ["home", "clipboard", "shelf", "notes", "timer"]
        enabledTabs = tabs.isEmpty ? NotchTab.userTabs
            : NotchTab.userTabs.filter { tabs.contains($0) || !known.contains($0.rawValue) }
        showCalendarOnHome = bool("showCalendarOnHome", true)
        rememberLastTab = bool("rememberLastTab", true)
        openTrigger = OpenTrigger(rawValue: d.string(forKey: "openTrigger") ?? "") ?? .hover
        hoverDelay = d.object(forKey: "hoverDelay") as? Double ?? 0.12
        panelSize = PanelSize(rawValue: d.string(forKey: "panelSize") ?? "") ?? .regular
        haptics = bool("haptics", true)
        showLiveActivity = bool("showLiveActivity", true)
        showVisualizer = bool("showVisualizer", true)
        showBattery = bool("showBattery", true)
        showKeepAwake = bool("showKeepAwake", true)
        clipboardLimit = d.object(forKey: "clipboardLimit") as? Int ?? 80
        timerSound = d.string(forKey: "timerSound") ?? "Glass"
        hideSpotifyAfterRestart = bool("hideSpotifyAfterRestart", true)
        claudeInNotch = bool("claudeInNotch", false)
        claudeInHeader = bool("claudeInHeader", false)
        claudePeriod = ClaudePeriod(rawValue: d.string(forKey: "claudePeriod") ?? "") ?? .today
        middleMusic = MiddleMusic(rawValue: d.string(forKey: "middleMusic") ?? "") ?? .song
        middleIdle = MiddleIdle(rawValue: d.string(forKey: "middleIdle") ?? "") ?? .event
        d.set(enabledTabs.map(\.rawValue), forKey: "enabledTabs")
        d.set(NotchTab.userTabs.map(\.rawValue), forKey: "knownTabs")
    }

    func toggleTab(_ tab: NotchTab) {
        if enabledTabs.contains(tab) {
            guard enabledTabs.count > 1 else { return }  // keep at least one tab
            enabledTabs.removeAll { $0 == tab }
        } else {
            enabledTabs = NotchTab.userTabs.filter { enabledTabs.contains($0) || $0 == tab }
        }
    }

    func resetAll() {
        for key in ["accent", "background", "enabledTabs", "showCalendarOnHome", "rememberLastTab", "openTrigger",
                    "hoverDelay", "panelSize", "haptics", "showLiveActivity", "showVisualizer", "showBattery",
                    "showKeepAwake", "clipboardLimit", "timerSound", "hideSpotifyAfterRestart",
                    "claudeInNotch", "claudeInHeader", "claudePeriod", "middleMusic", "middleIdle"] {
            d.removeObject(forKey: key)
        }
        accent = .album; background = .black; enabledTabs = NotchTab.userTabs; showCalendarOnHome = true
        rememberLastTab = true; openTrigger = .hover; hoverDelay = 0.12; panelSize = .regular; haptics = true
        showLiveActivity = true; showVisualizer = true; showBattery = true; showKeepAwake = true
        clipboardLimit = 80; timerSound = "Glass"; hideSpotifyAfterRestart = true
        claudeInNotch = false; claudeInHeader = false; claudePeriod = .today
        middleMusic = .song; middleIdle = .event
    }
}
