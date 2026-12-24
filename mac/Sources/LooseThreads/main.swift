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

    func applicationDidFinishLaunching(_ notification: Notification) {
        session = Session()
        let frame = NSRect(x: 0, y: 0, width: 1440, height: 960)
        let cloth = MTKView(frame: frame, device: MTLCreateSystemDefaultDevice())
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
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func windowDidResignKey(_ notification: Notification) { session.windowLostFocus() }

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
