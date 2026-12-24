import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Debug: `Notch --snapshot <dir>` renders every tab to PNG and exits.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            MainActor.assumeIsolated { Snapshot.run(to: URL(fileURLWithPath: CommandLine.arguments[i + 1])) }
            exit(0)
        }
        controller = NotchWindowController()
        controller?.show()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

@MainActor enum Snapshot {
    static func run(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let model = NotchModel()
        model.notchSize = CGSize(width: 185, height: 32)
        model.spotify.title = "Preview Song"; model.spotify.artist = "Preview Artist"
        model.spotify.isRunning = true; model.spotify.isPlaying = true; model.spotify.duration = 200; model.spotify.position = 64
        func save(_ name: String) {
            let r = ImageRenderer(content: NotchRootView().environmentObject(model).background(Color.gray))
            r.scale = 2
            if let img = r.nsImage, let tiff = img.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent(name + ".png"))
            }
        }
        save("collapsed")
        let s = model.settings
        let before = (s.claudeInNotch, s.claudeInHeader, s.middleMusic, s.middleIdle)
        s.claudeInNotch = true; s.claudeInHeader = true
        model.claude.tokens = 1_240_000
        save("collapsed-claude")
        model.hasPhysicalNotch = false
        model.notchSize = CGSize(width: 190, height: 24)
        for option in MiddleMusic.allCases { s.middleMusic = option; save("external-music-" + option.rawValue) }
        model.spotify.isPlaying = false
        s.middleIdle = .date
        save("external-idle-date")
        model.spotify.isPlaying = true
        model.hasPhysicalNotch = true
        model.notchSize = CGSize(width: 185, height: 32)
        (s.middleMusic, s.middleIdle) = (before.2, before.3)
        model.isExpanded = true
        for tab in NotchTab.allCases { model.tab = tab; save("tab-" + tab.rawValue) }
        let saved = model.prompter.script
        model.prompter.script = "Hey everyone, welcome back. Today I want to show you something I've been building.\n\nIt lives in the notch, right under the camera, so it looks like I'm talking to you and not reading."
        model.prompter.start()
        save("prompter-countdown")
        model.prompter.togglePlay()
        save("prompter-paused")
        model.prompter.stop()
        model.prompter.script = saved
        let page = SettingsView(settings: model.settings, spotify: model.spotify, system: model.system,
                                clipboard: model.clipboard, claude: model.claude).content
            .foregroundStyle(.white).padding(24).frame(width: 680).background(Color.black)
            .environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: page)
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("settings-content.png"))
        }
        (s.claudeInNotch, s.claudeInHeader) = (before.0, before.1)
    }
}
