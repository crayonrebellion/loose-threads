import AppKit
import MetalKit
import SwiftUI

final class GameWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var renderer: Renderer!
    private var session: Session!
    private var cloth: MTKView!
    private var quits = false
    /// True while the window changes to full screen. macOS ignores a second change during that time.
    private var enters = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        session = Session()
        let frame = NSRect(x: 0, y: 0, width: 1440, height: 960)
        cloth = MTKView(frame: frame, device: MTLCreateSystemDefaultDevice())
        cloth.colorPixelFormat = .bgra8Unorm
        cloth.preferredFramesPerSecond = 120
        do {
            renderer = try Renderer(view: cloth, session: session)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Loose Threads cannot start the graphics."
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        cloth.delegate = renderer

        let overlay = NSHostingView(rootView: RootView(session: session))
        overlay.sizingOptions = []
        // The score strip uses the area of the transparent title bar.
        overlay.safeAreaRegions = []
        overlay.frame = cloth.bounds
        overlay.autoresizingMask = [.width, .height]
        cloth.addSubview(overlay)

        window = GameWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                            backing: .buffered, defer: false)
        // The app delegate owns the window and uses it during the exit, so AppKit must not release it.
        window.isReleasedWhenClosed = false
        window.title = "Loose Threads"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.contentView = cloth
        window.contentMinSize = NSSize(width: 1000, height: 680)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("GameWindow")
        window.makeKeyAndOrderFront(nil)
        // The launch option "-fullScreen YES" opens the game in full screen.
        if UserDefaults.standard.bool(forKey: "fullScreen") { window.toggleFullScreen(nil) }
        NSApp.activate(ignoringOtherApps: true)
        watchKeyboard()
        #if SNAPSHOTS
        testExit()
        #endif
    }

    #if SNAPSHOTS
    /// The option "--exit close" starts a match and closes the window. The option "--exit quit" quits as Command-Q does.
    private func testExit() {
        guard let flag = CommandLine.arguments.firstIndex(of: "--exit"), flag + 1 < CommandLine.arguments.count else { return }
        let closes = CommandLine.arguments[flag + 1] == "close"
        let space = Key(code: 49, label: "Space")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
            for _ in 0 ..< 2 { _ = session.keyDown(space, repeats: false); session.keyUp(space.code) }
            print("match runs:", session.phase == .playing, "full screen:", window.styleMask.contains(.fullScreen))
            fflush(stdout)
        }
        // The exit starts from an event, as it does for a player. The main queue must stay free for the full-screen change.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [self] in
            @MainActor func post(_ type: NSEvent.EventType, at point: NSPoint) {
                NSApp.postEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                   windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
            }
            if closes, let button = window.standardWindowButton(.closeButton), !window.styleMask.contains(.fullScreen) {
                let center = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
                post(.leftMouseDown, at: center)
                post(.leftMouseUp, at: center)
            } else {
                // Command-W closes the window and Command-Q quits.
                NSApp.postEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime,
                                                 windowNumber: window.windowNumber, context: nil, characters: closes ? "w" : "q",
                                                 charactersIgnoringModifiers: closes ? "w" : "q", isARepeat: false, keyCode: closes ? 13 : 12)!, atStart: false)
            }
        }
    }
    #endif

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func windowDidResignKey(_ notification: Notification) { session.windowLostFocus() }

    /// A window that nobody can see needs no frames.
    func windowDidChangeOcclusionState(_ notification: Notification) {
        if !quits { cloth.isPaused = !window.occlusionState.contains(.visible) }
    }

    // MARK: Exit

    /// A full-screen window has its own space. If the app stops while that space exists, macOS must remove the space
    /// of a program that is gone, and the display stops for some seconds. So the window leaves full screen first.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let window, let cloth else { return .terminateNow }
        if quits { return .terminateLater }
        // macOS waits for frames while the window changes to full screen, so the drawing stops after that change.
        cloth.isPaused = !enters
        session.shutDown()
        guard enters || window.styleMask.contains(.fullScreen) else { return .terminateNow }
        quits = true
        if !enters { window.toggleFullScreen(nil) }
        // The app quits after 3 seconds also if macOS does not finish the change.
        let limit = Timer(timeInterval: 3, repeats: false) { _ in
            MainActor.assumeIsolated { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        RunLoop.main.add(limit, forMode: .common)
        RunLoop.main.add(limit, forMode: .modalPanel)
        return .terminateLater
    }

    func windowWillEnterFullScreen(_ notification: Notification) { enters = true }
    func windowDidEnterFullScreen(_ notification: Notification) {
        enters = false
        if quits {
            cloth.isPaused = true
            window.toggleFullScreen(nil)
        }
    }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) {
        enters = false
        if quits { NSApp.reply(toApplicationShouldTerminate: true) }
    }

    func windowDidExitFullScreen(_ notification: Notification) { if quits { NSApp.reply(toApplicationShouldTerminate: true) } }
    func windowDidFailToExitFullScreen(_ window: NSWindow) { if quits { NSApp.reply(toApplicationShouldTerminate: true) } }

    /// The close button of the window uses the same exit.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard enters || sender.styleMask.contains(.fullScreen) else { return true }
        NSApp.terminate(nil)
        return false
    }

    private func watchKeyboard() {
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            guard let self, self.window.isKeyWindow else { return event }
            switch event.type {
            case .keyUp:
                self.session.keyUp(event.keyCode)
                return event
            case .flagsChanged:
                // Shift and Option belong to the text while a player types a name.
                if self.session.naming != nil { return event }
                guard let modifier = Self.modifiers[event.keyCode] else { return event }
                if event.modifierFlags.rawValue & modifier.mask != 0 {
                    _ = self.session.keyDown(Key(code: event.keyCode, label: modifier.label), repeats: false)
                } else {
                    self.session.keyUp(event.keyCode)
                }
                return event
            default:
                // Command shortcuts stay with the menu bar.
                if event.modifierFlags.contains(.command) { return event }
                return self.session.keyDown(Key(code: event.keyCode, label: Self.label(event)), repeats: event.isARepeat) ? nil : event
            }
        }
    }

    /// The device bits tell the left modifier key from the right one.
    private static let modifiers: [UInt16: (label: String, mask: UInt)] = [
        56: ("Left ⇧", 0x2), 60: ("Right ⇧", 0x4), 59: ("Left ⌃", 0x1), 62: ("Right ⌃", 0x2000),
        58: ("Left ⌥", 0x20), 61: ("Right ⌥", 0x40),
    ]

    private static func label(_ event: NSEvent) -> String {
        let names: [UInt16: String] = [
            123: "←", 124: "→", 125: "↓", 126: "↑", 51: "⌫", 117: "⌦", 115: "Home", 119: "End", 116: "Page ↑", 121: "Page ↓",
        ]
        if let name = names[event.keyCode] { return name }
        let text = (event.charactersIgnoringModifiers ?? "").uppercased()
        let printable = text.unicodeScalars.first.map { $0.value > 32 && !(0xF700 ... 0xF8FF).contains($0.value) } ?? false
        return printable ? text : "Key \(event.keyCode)"
    }

    static func makeMenu() -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem()
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            bar.addItem(holder)
        }
        add("Loose Threads", [
            NSMenuItem(title: "About Loose Threads", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""),
            .separator(),
            NSMenuItem(title: "Hide Loose Threads", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
            NSMenuItem(title: "Quit Loose Threads", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ])
        add("Edit", [
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ])
        let full = NSMenuItem(title: "Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        full.keyEquivalentModifierMask = [.command, .control]
        add("Window", [
            NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"),
            NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
            full,
        ])
        return bar
    }
}

MainActor.assumeIsolated {
    #if SNAPSHOTS
    if let flag = CommandLine.arguments.firstIndex(of: "--snapshots"), flag + 1 < CommandLine.arguments.count {
        Snapshots.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
        exit(0)
    }
    if let flag = CommandLine.arguments.firstIndex(of: "--export-audio"), flag + 1 < CommandLine.arguments.count {
        Snapshots.exportAudio(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
        exit(0)
    }
    #endif
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.mainMenu = AppDelegate.makeMenu()
    withExtendedLifetime(delegate) { app.run() }
}
