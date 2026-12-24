import SwiftUI

/// Teleprompter state. Position is a 0…1 fraction of the script, so changing text size
/// or speed mid-read never loses your place.
final class PrompterManager: ObservableObject {
    static let wpmRange: ClosedRange<Double> = 60...260
    static let fontRange: ClosedRange<Double> = 16...44

    @Published var script: String { didSet { d.set(script, forKey: "prompterScript") } }
    @Published private(set) var wpm: Double
    @Published var fontSize: Double { didSet { d.set(fontSize, forKey: "prompterFont") } }
    @Published private(set) var isReading = false
    @Published private(set) var isPlaying = false
    /// 3-2-1 before scrolling starts; 0 when not counting down.
    @Published private(set) var countdown = 0
    @Published var isHovering = false
    /// Height of the laid-out script, reported by the reader view.
    @Published var contentHeight: CGFloat = 0
    private(set) var chunks: [String] = []

    private let d = UserDefaults.standard
    private var words = 1
    private var anchorProgress = 0.0
    private var anchorDate = Date()
    private var countdownEnd: Date?
    private var timer: Timer?

    init() {
        script = d.string(forKey: "prompterScript") ?? ""
        wpm = d.object(forKey: "prompterWPM") as? Double ?? 130
        fontSize = d.object(forKey: "prompterFont") as? Double ?? 24
    }

    var hasScript: Bool { !script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isFinished: Bool { !isPlaying && anchorProgress >= 1 }

    func progress(at date: Date) -> Double {
        guard isPlaying else { return anchorProgress }
        let elapsed = max(0, date.timeIntervalSince(anchorDate))
        return min(1, anchorProgress + elapsed * wpm / 60 / Double(words))
    }

    func start() {
        guard hasScript else { return }
        words = max(1, Self.wordCount(script))
        chunks = Self.split(script)
        contentHeight = 0
        anchorProgress = 0
        isReading = true
        beginCountdown()
        let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer?.invalidate()
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        countdownEnd = nil
        countdown = 0
        isPlaying = false
        isReading = false
    }

    func restart() {
        isPlaying = false
        anchorProgress = 0
        beginCountdown()
    }

    func togglePlay() {
        if countdownEnd != nil {            // cancel the countdown and wait
            countdownEnd = nil
            countdown = 0
        } else if isPlaying {
            rebase()
            isPlaying = false
        } else if anchorProgress >= 1 {
            restart()
        } else {
            play()
        }
    }

    func setSpeed(_ value: Double) {
        rebase()
        wpm = min(max(value, Self.wpmRange.lowerBound), Self.wpmRange.upperBound)
        d.set(wpm, forKey: "prompterWPM")
    }

    func changeFont(by delta: Double) {
        fontSize = min(max(fontSize + delta, Self.fontRange.lowerBound), Self.fontRange.upperBound)
    }

    /// Manual scroll; positive moves forward through the script.
    func nudge(points: CGFloat) {
        guard contentHeight > 0 else { return }
        objectWillChange.send()
        rebase()
        anchorProgress = min(1, max(0, anchorProgress + Double(points / contentHeight)))
    }

    private func play() {
        anchorDate = Date()
        isPlaying = true
    }

    private func beginCountdown() {
        countdownEnd = Date().addingTimeInterval(3)
        countdown = 3
    }

    /// Folds elapsed scrolling into the anchor so speed changes apply only from now on.
    private func rebase() {
        let now = Date()
        anchorProgress = progress(at: now)
        anchorDate = now
    }

    private func tick() {
        if let end = countdownEnd {
            let left = Int(end.timeIntervalSinceNow.rounded(.up))
            if left <= 0 {
                countdownEnd = nil
                countdown = 0
                play()
            } else if left != countdown {
                countdown = left
            }
        } else if isPlaying, progress(at: Date()) >= 1 {
            anchorProgress = 1
            isPlaying = false
        }
    }

    static func wordCount(_ s: String) -> Int {
        var n = 0
        s.enumerateSubstrings(in: s.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        return n
    }

    /// One Text per paragraph, with very long paragraphs broken at sentence ends:
    /// a single huge Text can exceed the maximum layer size and fail to draw.
    static func split(_ s: String) -> [String] {
        var out: [String] = []
        s.enumerateLines { line, _ in
            let line = line.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { return }
            guard line.count > 900 else { out.append(line); return }
            var current = ""
            line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { sentence, _, _, _ in
                guard let sentence else { return }
                if !current.isEmpty && current.count + sentence.count > 700 {
                    out.append(current.trimmingCharacters(in: .whitespaces))
                    current = ""
                }
                current += sentence
            }
            if !current.isEmpty { out.append(current.trimmingCharacters(in: .whitespaces)) }
        }
        return out
    }
}

// MARK: - Editor tab

struct PrompterView: View {
    @ObservedObject var prompter: PrompterManager
    var accent: Color

    var body: some View {
        let words = PrompterManager.wordCount(prompter.script)
        HStack(alignment: .top, spacing: 18) {
            TextEditor(text: $prompter.script)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                .overlay(alignment: .topLeading) {
                    if prompter.script.isEmpty {
                        Text("Paste your script here…").font(.system(size: 13)).foregroundStyle(.white.opacity(0.3))
                            .padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                    }
                }

            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    pill("Paste", "doc.on.clipboard") {
                        if let s = NSPasteboard.general.string(forType: .string) { prompter.script = s }
                    }
                    .help("Replace the script with what's on your clipboard")
                    pill("Clear", "xmark") { prompter.script = "" }
                }
                control("Speed", "\(Int(prompter.wpm)) wpm",
                        Binding(get: { prompter.wpm }, set: { prompter.setSpeed($0) }), PrompterManager.wpmRange)
                control("Text size", "\(Int(prompter.fontSize)) pt", $prompter.fontSize, PrompterManager.fontRange)
                Button { prompter.start() } label: {
                    Label("Start reading", systemImage: "play.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 7)
                        .background(Capsule().fill(accent)).foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                .disabled(!prompter.hasScript)
                .opacity(prompter.hasScript ? 1 : 0.4)
                Text("\(words) words · about \(TimerManager.format(Double(words) / prompter.wpm * 60))")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
            }
            .frame(width: 180)
        }
    }

    private func control(_ title: String, _ value: String, _ binding: Binding<Double>,
                         _ range: ClosedRange<Double>) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundStyle(.white.opacity(0.5)).monospacedDigit()
            }
            .font(.system(size: 11))
            Slider(value: binding, in: range).controlSize(.mini).tint(accent)
        }
    }

    private func pill(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.system(size: 11, weight: .medium))
                .frame(maxWidth: .infinity).padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Reader (scrolls directly under the camera)

struct PrompterReader: View {
    @ObservedObject var prompter: PrompterManager
    var topInset: CGFloat
    var accent: Color

    private var showControls: Bool { prompter.isHovering || (!prompter.isPlaying && prompter.countdown == 0) }

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: topInset + 4)
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: nil, paused: !prompter.isPlaying)) { ctx in
                    // When paused the timeline date is stale, but progress() ignores it then.
                    text.offset(y: -prompter.progress(at: ctx.date) * prompter.contentHeight)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.55),
                                             .init(color: .white.opacity(0.15), location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .opacity(prompter.countdown > 0 ? 0.35 : 1)
                .contentShape(Rectangle())
                .onTapGesture { prompter.togglePlay() }
            }
            .overlay {
                if prompter.countdown > 0 {
                    Text("\(prompter.countdown)")
                        .font(.system(size: 60, weight: .bold, design: .rounded)).foregroundStyle(accent)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) { if showControls { controls } }
        }
        .padding(.horizontal, 34)
        .padding(.bottom, 12)
        .foregroundStyle(.white)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: prompter.fontSize * 0.5) {
            ForEach(Array(prompter.chunks.enumerated()), id: \.offset) { _, chunk in
                Text(chunk)
                    .font(.system(size: prompter.fontSize, weight: .semibold))
                    .lineSpacing(prompter.fontSize * 0.15)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { g in
            Color.clear
                .onAppear { prompter.contentHeight = g.size.height }
                .onChange(of: g.size.height) { prompter.contentHeight = g.size.height }
        })
    }

    private var controls: some View {
        HStack(spacing: 4) {
            button("backward.end.fill", "Start over") { prompter.restart() }
            button(prompter.isPlaying || prompter.countdown > 0 ? "pause.fill" : "play.fill", "Play or pause") {
                prompter.togglePlay()
            }
            Spacer(minLength: 0)
            button("minus", "Slower") { prompter.setSpeed(prompter.wpm - 10) }
            Text("\(Int(prompter.wpm)) wpm").font(.system(size: 11, weight: .medium)).monospacedDigit()
            button("plus", "Faster") { prompter.setSpeed(prompter.wpm + 10) }
            Spacer(minLength: 0)
            button("textformat.size.smaller", "Smaller text") { prompter.changeFont(by: -2) }
            button("textformat.size.larger", "Larger text") { prompter.changeFont(by: 2) }
            Spacer(minLength: 0)
            button("xmark", "Stop reading") { prompter.stop() }
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(Color(white: 0.16)))
    }

    private func button(_ icon: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
