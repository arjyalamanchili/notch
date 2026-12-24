import SwiftUI
import Combine

enum NotchTab: String, CaseIterable, Identifiable {
    case home, clipboard, shelf, notes, prompter, timer, settings

    var id: String { rawValue }

    /// Tabs the user can show or hide (Settings is always reachable from the gear).
    static let userTabs: [NotchTab] = [.home, .clipboard, .shelf, .notes, .prompter, .timer]

    var icon: String {
        switch self {
        case .home: return "music.note.house.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .shelf: return "tray.full.fill"
        case .notes: return "note.text"
        case .prompter: return "scroll.fill"
        case .timer: return "timer"
        case .settings: return "gearshape.fill"
        }
    }

    var title: String {
        switch self {
        case .home: return "Now Playing & Calendar"
        case .clipboard: return "Clipboard History"
        case .shelf: return "File Shelf"
        case .notes: return "Notes"
        case .prompter: return "Teleprompter"
        case .timer: return "Timer"
        case .settings: return "Settings"
        }
    }
}

final class NotchModel: ObservableObject {
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home
    @Published var notchSize = CGSize(width: 200, height: 32)
    @Published var hasPhysicalNotch = true

    let settings = AppSettings.shared
    let spotify = SpotifyController()
    let clipboard = ClipboardManager()
    let shelf = ShelfManager()
    let timer = TimerManager()
    let prompter = PrompterManager()
    let system = SystemMonitor()
    let calendar = CalendarManager()
    let claude = ClaudeUsage()

    private var bag = Set<AnyCancellable>()

    init() {
        // The collapsed notch grows "wings" when music or a timer is active, so re-render on those changes.
        spotify.objectWillChange
            .merge(with: timer.objectWillChange, settings.objectWillChange,
                   claude.objectWillChange, calendar.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        prompter.$isReading.removeDuplicates()
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        settings.$claudeInNotch.combineLatest(settings.$claudeInHeader, settings.$claudePeriod, settings.$middleIdle)
            .map { ($0 || $1 || $3 == .claude, $2) }
            .removeDuplicates { $0 == $1 }
            .sink { [weak self] enabled, period in self?.claude.configure(enabled: enabled, period: period) }
            .store(in: &bag)
        // Keeps the next event and the date in the closed notch current.
        Timer.publish(every: 60, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard let self, !self.hasPhysicalNotch, !self.isExpanded else { return }
                if self.settings.middleIdle == .event { self.calendar.reload() }
                if self.settings.middleIdle != .nothing { self.objectWillChange.send() }
            }
            .store(in: &bag)
    }

    /// Without a camera housing the middle of the closed notch is visible, so it can hold a line of text.
    var middleText: String? {
        guard !hasPhysicalNotch else { return nil }
        if spotify.isPlaying && spotify.hasTrack && !spotify.isRestarting && settings.middleMusic != .nothing {
            return settings.middleMusic == .songArtist && !spotify.artist.isEmpty
                ? "\(spotify.title) · \(spotify.artist)" : spotify.title
        }
        let now = Date()
        switch settings.middleIdle {
        case .nothing: return nil
        case .date: return now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        case .claude: return claude.text.map { "Claude: \($0) tokens" }
        case .event:
            guard let next = calendar.events.first(where: { !$0.allDay && $0.end > now }) else { return nil }
            if next.start <= now { return "Now: \(next.title)" }
            let time = next.start.formatted(date: .omitted, time: .shortened)
            return Calendar.current.isDateInToday(next.start) ? "\(time) \(next.title)" : "Tomorrow \(time) \(next.title)"
        }
    }

    /// Width between the wings: the camera housing, or a bit more when there is text to fit.
    var middleWidth: CGFloat { middleText == nil ? notchSize.width : max(notchSize.width, 230) }

    var claudeNotchText: String? { settings.claudeInNotch ? claude.text : nil }

    /// Extra room for Claude usage. It only grows to the right, so the rest stays centered on the camera.
    var claudeWidth: CGFloat { claudeNotchText == nil ? 0 : 60 }

    /// How far the current shape sits right of the screen's center.
    var centerOffset: CGFloat { isExpanded ? 0 : claudeWidth / 2 }

    var wingWidth: CGFloat { notchSize.height + 16 }

    var accent: Color { settings.accent.color(album: spotify.accent) }

    var showsLiveActivity: Bool {
        guard settings.showLiveActivity else { return false }
        return (spotify.isPlaying && spotify.hasTrack) || timer.isRunning || spotify.isRestarting
    }

    /// Shape size includes the small outward "ears" at the top corners.
    var collapsedSize: CGSize {
        let base = CGSize(width: middleWidth + claudeWidth + 12, height: notchSize.height)
        return showsLiveActivity ? CGSize(width: base.width + wingWidth * 2, height: base.height) : base
    }

    var expandedSize: CGSize { CGSize(width: settings.panelSize.width, height: notchSize.height + 228) }

    /// Narrow column while reading, so your eyes stay close to the camera.
    var readerSize: CGSize { CGSize(width: 520, height: notchSize.height + 170) }

    var currentSize: CGSize {
        guard isExpanded else { return collapsedSize }
        return prompter.isReading ? readerSize : expandedSize
    }
}
