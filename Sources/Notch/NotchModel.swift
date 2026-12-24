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

    private var bag = Set<AnyCancellable>()

    init() {
        // The collapsed notch grows "wings" when music or a timer is active, so re-render on those changes.
        spotify.objectWillChange
            .merge(with: timer.objectWillChange, settings.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
        prompter.$isReading.removeDuplicates()
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &bag)
    }

    var wingWidth: CGFloat { notchSize.height + 16 }

    var accent: Color { settings.accent.color(album: spotify.accent) }

    var showsLiveActivity: Bool {
        guard settings.showLiveActivity else { return false }
        return (spotify.isPlaying && spotify.hasTrack) || timer.isRunning || spotify.isRestarting
    }

    /// Shape size includes the small outward "ears" at the top corners.
    var collapsedSize: CGSize {
        let base = CGSize(width: notchSize.width + 12, height: notchSize.height)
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
