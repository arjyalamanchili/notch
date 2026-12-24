import AppKit
import SwiftUI

/// Talks to Spotify over AppleScript. Detects ads (track URI `spotify:ad:…`) and can
/// quit + relaunch Spotify so playback resumes on the next real song.
final class SpotifyController: ObservableObject {
    static let bundleID = "com.spotify.client"
    private static let sep = "|~|"

    @Published var isInstalled = false
    @Published var isRunning = false
    @Published var isPlaying = false
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var trackURI = ""
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var volume: Double = 50
    @Published var isAd = false
    @Published var isRestarting = false
    @Published var needsPermission = false
    @Published var artwork: NSImage?
    @Published var accent: Color = .green

    @Published var autoSkipAds: Bool = UserDefaults.standard.object(forKey: "autoSkipAds") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoSkipAds, forKey: "autoSkipAds") }
    }
    @Published var adsSkipped: Int = UserDefaults.standard.integer(forKey: "adsSkipped") {
        didSet { UserDefaults.standard.set(adsSkipped, forKey: "adsSkipped") }
    }

    private let queue = DispatchQueue(label: "notch.spotify", qos: .userInitiated)
    private var pollTimer: Timer?
    private var positionDate = Date()
    private var refreshing = false
    private var lastRestart = Date.distantPast
    private var loadedArtURL: URL?
    private var volumeWork: DispatchWorkItem?

    var hasTrack: Bool { !title.isEmpty }
    private var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) }
    private static var runningApps: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { !$0.isTerminated }
    }

    init() {
        isInstalled = appURL != nil
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
        refresh()
    }

    func estimatedPosition(at date: Date) -> Double {
        guard isPlaying else { return position }
        return min(duration, position + date.timeIntervalSince(positionDate))
    }

    // MARK: - State

    private static let stateScript = """
    if application "Spotify" is running then
        tell application "Spotify"
            set ps to (player state as string)
            set vol to sound volume
            set pos to player position
            try
                set t to current track
                set out to {ps, (name of t), (artist of t), (album of t), (artwork url of t), (spotify url of t), (duration of t), pos, vol}
            on error
                set out to {ps, "", "", "", "", "", 0, pos, vol}
            end try
        end tell
        set AppleScript's text item delimiters to "\(sep)"
        set s to out as string
        set AppleScript's text item delimiters to ""
        return s
    else
        return "NOT_RUNNING"
    end if
    """

    func refresh() {
        isInstalled = appURL != nil
        let running = !Self.runningApps.isEmpty
        if isRunning != running { isRunning = running }
        guard running else { if hasTrack || isPlaying { clear() }; return }
        guard !refreshing, !isRestarting else { return }
        refreshing = true
        queue.async {
            let (result, error) = Self.run(Self.stateScript)
            DispatchQueue.main.async {
                self.refreshing = false
                self.needsPermission = (error == -1743 || error == -1744)
                if let result { self.apply(result) }
            }
        }
    }

    private func clear() {
        isPlaying = false; title = ""; artist = ""; album = ""; trackURI = ""
        duration = 0; position = 0; isAd = false
    }

    private func apply(_ result: String) {
        guard !isRestarting else { return }
        if result == "NOT_RUNNING" { clear(); return }
        let p = result.components(separatedBy: Self.sep)
        guard p.count >= 9 else { return }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

        isPlaying = p[0] == "playing"
        if title != p[1] { title = p[1] }
        if artist != p[2] { artist = p[2] }
        if album != p[3] { album = p[3] }
        trackURI = p[5]
        duration = num(p[6]) / 1000
        position = num(p[7])
        positionDate = Date()
        volume = num(p[8])
        loadArtwork(URL(string: p[4]))

        let ad = trackURI.hasPrefix("spotify:ad:")
            || title == "Advertisement"
            || (artist.isEmpty && title == "Spotify")
        if isAd != ad { isAd = ad }

        if ad && autoSkipAds && Date().timeIntervalSince(lastRestart) > 10 {
            restartSpotify(skippingAd: true)
        }
    }

    private func loadArtwork(_ url: URL?) {
        guard url != loadedArtURL else { return }
        loadedArtURL = url
        guard let url, !url.absoluteString.isEmpty else { artwork = nil; return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let image = NSImage(data: data) else { return }
            let color = image.accentColor()
            DispatchQueue.main.async {
                guard let self, self.loadedArtURL == url else { return }
                self.artwork = image
                self.accent = color
            }
        }.resume()
    }

    // MARK: - Commands

    private func send(_ command: String, refreshAfter: Double = 0.2) {
        queue.async {
            _ = Self.run("tell application \"Spotify\" to \(command)")
            DispatchQueue.main.asyncAfter(deadline: .now() + refreshAfter) { self.refresh() }
        }
    }

    func playPause() { isPlaying.toggle(); send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    func seek(to seconds: Double) {
        position = seconds
        positionDate = Date()
        send("set player position to \(String(format: "%.2f", seconds))")
    }

    func setVolume(_ value: Double) {
        volume = value
        volumeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.send("set sound volume to \(Int(value))") }
        volumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work)
    }

    func launch() {
        guard let appURL else { return }
        NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
    }

    func openAutomationSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }

    /// Quits Spotify, relaunches it in the background and resumes playback.
    /// When an ad is playing this jumps straight to the next song.
    func restartSpotify(skippingAd: Bool = false) {
        guard !isRestarting, let appURL else { return }
        isRestarting = true
        lastRestart = Date()
        let resume = isPlaying || skippingAd
        let savedVolume = Int(volume)

        queue.async {
            _ = Self.run("tell application \"Spotify\" to quit")
            for _ in 0..<50 where !Self.runningApps.isEmpty { Thread.sleep(forTimeInterval: 0.1) }
            if !Self.runningApps.isEmpty {
                Self.runningApps.forEach { $0.forceTerminate() }
                Thread.sleep(forTimeInterval: 0.6)
            }
            Thread.sleep(forTimeInterval: 0.4)

            let launched = DispatchSemaphore(value: 0)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.hides = AppSettings.shared.hideSpotifyAfterRestart
            config.addsToRecentItems = false
            NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in launched.signal() }
            _ = launched.wait(timeout: .now() + 10)

            // Wait until Spotify answers AppleScript.
            for _ in 0..<40 {
                Thread.sleep(forTimeInterval: 0.25)
                if let state = Self.run("tell application \"Spotify\" to return player state as string").0, !state.isEmpty { break }
            }
            Thread.sleep(forTimeInterval: 0.8)

            if resume {
                _ = Self.run("tell application \"Spotify\" to set sound volume to \(savedVolume)")
                for _ in 0..<3 {
                    _ = Self.run("tell application \"Spotify\" to play")
                    Thread.sleep(forTimeInterval: 0.8)
                    if Self.run("tell application \"Spotify\" to return player state as string").0 == "playing" { break }
                }
            }

            DispatchQueue.main.async {
                if AppSettings.shared.hideSpotifyAfterRestart { Self.runningApps.forEach { $0.hide() } }
                if skippingAd { self.adsSkipped += 1 }
                self.isRestarting = false
                self.lastRestart = Date()
                self.refresh()
            }
        }
    }

    // MARK: - AppleScript

    /// Returns (string result, error number).
    private static func run(_ source: String) -> (String?, Int?) {
        guard let script = NSAppleScript(source: source) else { return (nil, nil) }
        var error: NSDictionary?
        let output = script.executeAndReturnError(&error)
        if let error {
            return (nil, error[NSAppleScript.errorNumber] as? Int)
        }
        return (output.stringValue, nil)
    }
}

extension NSImage {
    /// Average color of the image, boosted so it reads well on black.
    func accentColor() -> Color {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .green }
        var pixel = [UInt8](repeating: 0, count: 4)
        let ok: Bool = pixel.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok else { return .green }
        let color = NSColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                            blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(hue: Double(h), saturation: Double(min(1, s * 1.3 + 0.1)), brightness: Double(max(b, 0.85)))
    }

    func pngData(maxDimension: CGFloat) -> Data? {
        guard let cg = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let scale = min(1, maxDimension / CGFloat(max(cg.width, cg.height)))
        let w = max(1, Int(CGFloat(cg.width) * scale)), h = max(1, Int(CGFloat(cg.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = ctx.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: out).representation(using: .png, properties: [:])
    }
}
