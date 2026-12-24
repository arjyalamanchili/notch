<img src="docs/icon.png" width="128" alt="Notch icon">

# Notch

A free, open source Mac app that turns the MacBook notch into a hover panel: Spotify controls, clipboard history, a file shelf, a teleprompter, notes, a timer and more. Built with SwiftUI, with no third-party dependencies.

## Install
You need macOS 14 or later and Apple's Command Line Tools (run `xcode-select --install` if you don't have them). Full Xcode isn't required.

```bash
git clone https://github.com/arjyalamanchili/notch.git
cd notch
./build.sh install
```

This builds the app, copies it to `/Applications` (replacing any existing `Notch.app` there) and opens it. To build without installing, run `./build.sh` and look in `build/`.

Hover over the notch to open it and move away to close it. Drag files onto the notch to drop them on the shelf. On screens without a notch, such as an external display with the lid closed, it draws a small one in the menu bar of your main display.

To uninstall, quit from the gear menu, then delete `/Applications/Notch.app` and `~/Library/Application Support/Notch`.

## Features
- **Now playing (Spotify)**: artwork, title, seekable progress bar, play/pause/skip, volume. While music plays, the closed notch shows artwork and a visualizer.
- **Ad skipper**: when Spotify plays an ad (track URI `spotify:ad:…`), Notch quits Spotify, reopens it in the background and resumes playback. You can turn this off, and there's a manual **Restart Spotify** button.
- **Calendar**: today's and tomorrow's upcoming events.
- **Clipboard history**: text, images and files. Search, pin, click to copy again. Skips items password managers mark as secret.
- **File shelf**: hold files temporarily, drag them back out, or AirDrop them.
- **Notes**: a scratchpad that is saved automatically.
- **Teleprompter**: paste a script and press Start. It scrolls right under the camera and stays open while you read. Click the text to pause, scroll to move by hand, hover for speed and text size.
- **Timer**: presets and +1 min. The countdown shows in the closed notch and a chime plays when it ends.
- **Screens without a notch**: there's no camera in the way, so the middle of the closed notch shows the song name while music plays. The rest of the time it shows your next event, the date, your Claude Code usage or nothing.
- **Claude Code usage** (off by default): tokens used in the last 5 hours, today or the last 7 days, to the right of the closed notch, in the open panel, or both. It counts input, output and cache writes from Claude Code's logs on your Mac. It doesn't show how much of your plan's limit is left.
- **Header**: battery level and a keep-awake toggle (☕, stops the screen from sleeping).
- **Settings** (gear icon): accent color (or match the album art), background style, which tabs to show, open on hover or click, hover delay, panel size, closed-notch music/timer and visualizer, what the middle shows on screens without a notch, Claude Code usage, header items, Spotify options, clipboard history size, timer sound, haptics, launch at login, reset, quit.

## Permissions
- **Automation → Spotify**: macOS asks the first time. Because the app is signed ad hoc, it may ask again after each rebuild.
- **Calendars**: requested when you click "Show my events".

## Privacy
Everything stays on your Mac: there are no accounts, analytics or servers. The only network request the app makes is downloading album art from the address Spotify provides. If you turn on Claude Code usage, the app reads the session logs in `~/.claude/projects` and keeps only token counts and times, in memory. It never uses your Claude login. Clipboard history is saved unencrypted in `~/Library/Application Support/Notch`, so clear it if you've copied something sensitive.

## Contributing
Issues and pull requests are welcome. The code is in `Sources/Notch`. To change the app icon, edit `tools/make_icon.swift` and run `swift tools/make_icon.swift`.

## Disclaimer
Notch is not affiliated with or endorsed by Spotify, Apple or Anthropic. The ad skipper works by restarting the Spotify app; it may conflict with Spotify's terms, so use it at your own discretion. You can turn it off in Settings.

## License
[MIT](LICENSE)
