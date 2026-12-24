import AppKit
import SwiftUI

final class NotchPanel: NSPanel {
    var allowKey = false
    override var canBecomeKey: Bool { allowKey }
    override var canBecomeMain: Bool { false }
    // AppKit normally pushes windows below the menu bar; the notch panel must sit on top of it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    // There's no Edit menu to route these, so text fields wouldn't get ⌘V and friends otherwise.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let action: String
        switch (event.charactersIgnoringModifiers?.lowercased(), flags) {
        case ("v", .command): action = "paste:"
        case ("c", .command): action = "copy:"
        case ("x", .command): action = "cut:"
        case ("a", .command): action = "selectAll:"
        case ("z", .command): action = "undo:"
        case ("z", [.command, .shift]): action = "redo:"
        default: return false
        }
        return firstResponder?.tryToPerform(Selector(action), with: nil) ?? false
    }
}

/// Lets buttons respond to the first click even when the panel doesn't have keyboard focus.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchWindowController {
    static let windowSize = CGSize(width: 780, height: 380)
    /// Above the menu bar and its status items, but below pop-up menus so our own pickers still show.
    static let panelLevel = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue - 1)

    let model = NotchModel()
    private let panel: NotchPanel
    private var pollTimer: Timer?
    private var hoverStart: Date?
    private var exitStart: Date?
    private var menuOpen = false
    private var stayOpenUntil: Date?
    private var lastDragCount = NSPasteboard(name: .drag).changeCount
    private var clickMonitor: Any?
    private var scrollMonitor: Any?
    private var wasReading = false
    private var settings: AppSettings { model.settings }

    init() {
        panel = NotchPanel(
            contentRect: CGRect(origin: .zero, size: Self.windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.isFloatingPanel = true
        // Must come after isFloatingPanel, which silently resets the level to .floating.
        panel.level = Self.panelLevel
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true

        let host = NotchHostingView(rootView: NotchRootView().environmentObject(model))
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: Self.windowSize)
        panel.contentView = host

        model.timer.onFinish = { [weak self] in self?.showTemporarily(.timer) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.layout() }
        // "Click to open": global mouse-down monitors need no special permission.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self, self.settings.openTrigger == .click, !self.model.isExpanded,
                  self.hotZone().contains(NSEvent.mouseLocation) else { return }
            self.expand()
        }
        // Scroll by hand while the teleprompter is running.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.model.prompter.isReading else { return event }
            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 12
            self.model.prompter.nudge(points: -event.scrollingDeltaY * scale)
            return nil
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuOpen = true
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            self?.menuOpen = false
        }
    }

    func show() {
        layout()
        panel.orderFrontRegardless()
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private var screen: NSScreen? {
        // screens[0] is the display set as main in System Settings; NSScreen.main just follows keyboard focus.
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first
    }

    private func layout() {
        guard let screen else { return }
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            model.notchSize = CGSize(width: screen.frame.width - left.width - right.width,
                                     height: screen.safeAreaInsets.top)
            model.hasPhysicalNotch = true
        } else {
            // No notch: draw a fake one in the menu bar.
            let menuBar = max(screen.frame.maxY - screen.visibleFrame.maxY, 24)
            model.notchSize = CGSize(width: 190, height: menuBar)
            model.hasPhysicalNotch = false
        }
        let size = Self.windowSize
        panel.setFrame(CGRect(x: screen.frame.midX - size.width / 2,
                              y: screen.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func currentRect() -> CGRect {
        guard let screen else { return .zero }
        let size = model.currentSize
        return CGRect(x: screen.frame.midX - size.width / 2 + model.centerOffset, y: screen.frame.maxY - size.height,
                      width: size.width, height: size.height)
    }

    private func hotZone() -> CGRect {
        let rect = currentRect()
        return CGRect(x: rect.minX - 4, y: rect.minY - 4, width: rect.width + 8, height: rect.height + 10)
    }

    /// Polls the cursor so hovering the notch works without any special permissions.
    private func tick() {
        guard screen != nil else { return }
        let mouse = NSEvent.mouseLocation
        let rect = currentRect()
        let now = Date()

        if !model.isExpanded {
            guard hotZone().contains(mouse) else { hoverStart = nil; return }
            if hoverStart == nil { hoverStart = now }

            let buttonDown = NSEvent.pressedMouseButtons & 1 != 0
            let dragCount = NSPasteboard(name: .drag).changeCount
            let isFileDrag = buttonDown && dragCount != lastDragCount
            if buttonDown && !isFileDrag { return }  // ignore plain clicks/selections passing through
            // In click mode, only a file drag opens it on hover.
            if settings.openTrigger == .click && !isFileDrag { return }

            if now.timeIntervalSince(hoverStart!) >= settings.hoverDelay {
                if isFileDrag {
                    lastDragCount = dragCount
                    model.tab = .shelf
                }
                expand()
            }
        } else {
            let reading = model.prompter.isReading
            if reading != wasReading {
                wasReading = reading
                panel.allowKey = !reading
                if reading { releaseFocus() } else { panel.ignoresMouseEvents = false }
            }
            if reading {
                // Stay open wherever the cursor goes, and only take clicks that land on the panel itself.
                exitStart = nil
                let inside = rect.contains(mouse)
                if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
                if model.prompter.isHovering != inside { model.prompter.isHovering = inside }
                return
            }
            if let until = stayOpenUntil, until > now { exitStart = nil; return }
            let zone = rect.insetBy(dx: -14, dy: -14)
            if zone.contains(mouse) || menuOpen {
                exitStart = nil
            } else {
                if exitStart == nil { exitStart = now }
                if now.timeIntervalSince(exitStart!) > 0.3 { collapse() }
            }
        }
    }

    private func expand() {
        hoverStart = nil
        exitStart = nil
        panel.ignoresMouseEvents = false
        panel.allowKey = true
        if settings.haptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        if !settings.enabledTabs.contains(model.tab) && model.tab != .settings {
            model.tab = settings.enabledTabs.first ?? .home
        }
        model.calendar.reload()
        model.system.refresh()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) { model.isExpanded = true }
    }

    private func collapse() {
        exitStart = nil
        stayOpenUntil = nil
        panel.ignoresMouseEvents = true
        panel.allowKey = false
        lastDragCount = NSPasteboard(name: .drag).changeCount
        releaseFocus()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { model.isExpanded = false }
        if !settings.rememberLastTab || model.tab == .settings {
            model.tab = settings.enabledTabs.first ?? .home
        }
    }

    /// Give keyboard focus back to whatever app the user was in.
    private func releaseFocus() {
        guard panel.isKeyWindow else { return }
        panel.resignKey()
        NSWorkspace.shared.frontmostApplication?.activate()
    }

    private func showTemporarily(_ tab: NotchTab) {
        model.tab = tab
        stayOpenUntil = Date().addingTimeInterval(4)
        expand()
    }
}
