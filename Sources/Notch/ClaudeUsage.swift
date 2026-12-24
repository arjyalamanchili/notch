import Foundation

enum ClaudePeriod: String, CaseIterable, Identifiable {
    case fiveHours, today, week
    var id: String { rawValue }
    var label: String {
        switch self {
        case .fiveHours: return "5 hours"
        case .today: return "Today"
        case .week: return "7 days"
        }
    }

    func start(from now: Date) -> Date {
        switch self {
        case .fiveHours: return now.addingTimeInterval(-5 * 3600)
        case .today: return Calendar.current.startOfDay(for: now)
        case .week: return now.addingTimeInterval(-7 * 86400)
        }
    }
}

/// Adds up tokens from the session logs Claude Code keeps in ~/.claude/projects.
/// Only token counts and timestamps are kept, and nothing leaves the Mac. It doesn't touch the Claude login,
/// so it can't know the percentage of a plan's limit that is left.
final class ClaudeUsageReader {
    private struct Entry { var date: Date; var tokens: Int }
    private struct FileState { var offset: UInt64 = 0; var entries: [String: Entry] = [:] }

    private let root: URL
    private var files: [String: FileState] = [:]
    private let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let plain = ISO8601DateFormatter()

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")) {
        self.root = root
    }

    /// nil when there are no Claude Code logs on this Mac.
    func tokens(_ period: ClaudePeriod, now: Date = Date()) -> Int? {
        guard FileManager.default.fileExists(atPath: root.path) else { return nil }
        refresh(now: now)
        let start = period.start(from: now)
        // A resumed session can copy earlier messages into a new file, so count each message once.
        var counted: [String: Int] = [:]
        for file in files.values {
            for (id, entry) in file.entries where entry.date >= start {
                counted[id] = max(counted[id] ?? 0, entry.tokens)
            }
        }
        return counted.values.reduce(0, +)
    }

    private func refresh(now: Date) {
        let cutoff = ClaudePeriod.week.start(from: now)
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return }
        var seen = Set<String>()
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            guard let info = try? url.resourceValues(forKeys: Set(keys)),
                  let modified = info.contentModificationDate, modified >= cutoff else { continue }
            seen.insert(url.path)
            var state = files[url.path] ?? FileState()
            let size = UInt64(info.fileSize ?? 0)
            if size < state.offset { state = FileState() }  // the file was rewritten
            if size > state.offset { read(url, into: &state) }
            state.entries = state.entries.filter { $0.value.date >= cutoff }
            files[url.path] = state
        }
        files = files.filter { seen.contains($0.key) }
    }

    /// Reads only what was added since last time, up to the last complete line.
    private func read(_ url: URL, into state: inout FileState) {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: state.offset)) != nil else { return }
        let marker = Data("\"usage\"".utf8)
        var pending = Data()
        while true {
            let more: Bool = autoreleasepool {
                guard let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty else { return false }
                pending.append(chunk)
                guard let last = pending.lastIndex(of: 0x0A) else { return true }
                for line in pending[...last].split(separator: 0x0A) where line.range(of: marker) != nil {
                    parse(line, into: &state)
                }
                state.offset += UInt64(last - pending.startIndex + 1)
                pending = Data(pending[(last + 1)...])
                return true
            }
            if !more { break }
        }
    }

    private func parse(_ line: Data, into state: inout FileState) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              object["type"] as? String == "assistant",
              let message = object["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any],
              let stamp = object["timestamp"] as? String,
              let date = withFraction.date(from: stamp) ?? plain.date(from: stamp),
              let id = message["id"] as? String ?? object["uuid"] as? String else { return }
        // Cache reads are left out: they re-count the whole conversation on every message and would swamp the rest.
        let total = ["input_tokens", "output_tokens", "cache_creation_input_tokens"]
            .reduce(0) { $0 + (usage[$1] as? Int ?? 0) }
        // One message is logged several times as it streams in, so keep the largest count.
        state.entries[id] = Entry(date: date, tokens: max(total, state.entries[id]?.tokens ?? 0))
    }
}

final class ClaudeUsage: ObservableObject {
    @Published var tokens: Int?

    private let reader = ClaudeUsageReader()
    private let queue = DispatchQueue(label: "claude-usage", qos: .utility)
    private var timer: Timer?
    private var period = ClaudePeriod.today

    var text: String? { tokens.map(Self.format) }

    func configure(enabled: Bool, period: ClaudePeriod) {
        self.period = period
        timer?.invalidate()
        timer = nil
        guard enabled else { tokens = nil; return }
        refresh()
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func refresh() {
        let period = period
        queue.async { [weak self] in
            guard let self else { return }
            let value = self.reader.tokens(period)
            DispatchQueue.main.async {
                // Ignore a result that arrives after the setting was changed.
                guard self.timer != nil, self.period == period, self.tokens != value else { return }
                self.tokens = value
            }
        }
    }

    static func format(_ n: Int) -> String {
        switch n {
        case ..<1000: return "\(n)"
        case ..<999_500: return "\(Int((Double(n) / 1000).rounded()))K"
        case ..<99_950_000: return String(format: "%.1fM", Double(n) / 1_000_000)
        default: return "\(Int((Double(n) / 1_000_000).rounded()))M"
        }
    }
}
