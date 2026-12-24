// Only the Swift package contains this file. The app that players get does not.
#if SNAPSHOTS
import AppKit
import LooseThreadsCore
import MetalKit
import SwiftUI

/// A developer tool. It plays a match without a window and writes images of each screen.
/// Usage: LooseThreads --snapshots <folder>
/// The files with the prefix "store-" have the size that App Store Connect needs: 2880 x 1800 pixels.
@MainActor enum Snapshots {
    /// Writes each sound and song as a 16-bit WAV file. The web version uses these files.
    /// A song gets 0.25 s of its own end before it and 0.25 s of its own start after it.
    /// An encoder adds silence at the ends of a file, and the extra parts keep that silence out of the loop.
    static func exportAudio(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for e in Sound.Effect.allCases { write(Synth.effect(e), to: folder.appendingPathComponent("\(e).wav")) }
        for t in Track.allCases {
            let song = t.render(), extra = Int(Synth.rate / 4)
            write(Array(song.suffix(extra)) + song + Array(song.prefix(extra)), to: folder.appendingPathComponent("song-\(t.rawValue).wav"))
            print("\(t.rawValue) \(song.count) samples, \(Double(song.count) / Synth.rate) s")
        }
    }

    private static func write(_ samples: [Float], to url: URL) {
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let rate = UInt32(Synth.rate), size = UInt32(samples.count * 2)
        data.append(contentsOf: "RIFF".utf8); add(size + 36); data.append(contentsOf: "WAVEfmt ".utf8)
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(rate); add(rate * 2); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: "data".utf8); add(size)
        for x in samples { add(Int16(max(-1, min(1, x)) * 32767)) }
        try! data.write(to: url)
    }

    /// Prints the peak and the average level of each sound. A peak above 1 causes distortion.
    private static func checkSounds() {
        var sounds = Sound.Effect.allCases.map { ("\($0)", Synth.effect($0)) }
        let start = Date()
        sounds += Track.allCases.map { ($0.title, $0.render()) }
        print(String(format: "time to make all songs: %.1f s", Date().timeIntervalSince(start)))
        for (name, x) in sounds {
            let peak = x.map(abs).max() ?? 0
            let level = (x.reduce(0) { $0 + $1 * $1 } / Float(x.count)).squareRoot()
            let good = x.allSatisfy(\.isFinite) && peak > 0.05 && peak <= 1
            print(String(format: "%@ sound %@: peak %.2f, level %.3f, %.1f s", good ? "ok " : "BAD", name, peak, level, Double(x.count) / Synth.rate))
        }
    }

    /// Plays one round with two people and tests the keys, the key change, and the pause.
    private static func checkKeyboard() {
        let suite = "local.loosethreads.keyboard"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let s = Session(store: UserDefaults(suiteName: suite)!)
        s.soundOn = false
        s.musicOn = false
        func press(_ code: UInt16, _ label: String) { _ = s.keyDown(Key(code: code, label: label), repeats: false); s.keyUp(code) }
        func check(_ name: String, _ good: Bool) { print(good ? "ok  \(name)" : "BAD \(name)") }

        s.setRole(.person, seat: 1)
        s.setRole(.off, seat: 2)
        s.beginCapture(seat: 1, left: true)
        press(123, "←")
        check("a used key is refused", s.notice != nil && s.seats[1].left.code == 0)
        press(6, "Z")
        press(7, "X")
        check("new keys are stored", s.seats[1].left.code == 6 && s.seats[1].right.code == 7 && s.capture == nil)
        press(49, "Space")
        check("space opens the round", s.phase == .ready)
        press(49, "Space")
        let before = s.round.needles.map(\.angle)
        _ = s.keyDown(Key(code: 123, label: "←"), repeats: false)
        _ = s.keyDown(Key(code: 7, label: "X"), repeats: false)
        for _ in 0 ..< 12 { s.advance(1.0 / 60) }
        check("both people steer at the same time", s.round.needles[0].angle < before[0] - 0.3 && s.round.needles[1].angle > before[1] + 0.3)
        press(35, "P")
        let held = s.round.elapsed
        s.advance(0.1)
        check("pause stops the round", s.phase == .paused && s.round.elapsed == held)
        press(53, "Esc")
        check("escape opens the menu", s.phase == .menu)
    }

    /// Types a name into the real text field of a hidden window.
    private static func checkNames(_ folder: URL) {
        let suite = "local.loosethreads.names"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let store = UserDefaults(suiteName: suite)!
        let s = Session(store: store)
        s.soundOn = false
        s.musicOn = false
        func check(_ name: String, _ good: Bool) { print(good ? "ok  \(name)" : "BAD \(name)") }
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.25)) }

        let window = NSWindow(contentRect: CGRect(x: -5000, y: -5000, width: 1280, height: 860), styleMask: [.titled], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: RootView(session: s))
        window.contentView = host
        window.orderBack(nil)
        wait()
        check("no field has the focus at the start", !(window.firstResponder is NSText))
        s.beginNaming(seat: 0)
        wait()
        let editor = window.firstResponder as? NSTextView
        check("a click opens the text field", editor != nil)
        editor?.selectAll(nil)
        check("space goes to the text field", !s.keyDown(Key(code: 49, label: "Space"), repeats: false) && s.phase == .menu)
        editor?.insertText("Ana Marija Petrovic", replacementRange: editor?.selectedRange() ?? NSRange())
        wait()
        if let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: image)
            try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("9-name-field.png"))
        }
        _ = s.keyDown(Key(code: 36, label: "Return"), repeats: false)
        wait()
        check("a long name becomes 12 characters or less: \(s.name(ofSeat: 0))", s.name(ofSeat: 0) == "Ana Marija P" && s.naming == nil)
        s.beginNaming(seat: 1)
        s.draft = "Nobody"
        _ = s.keyDown(Key(code: 53, label: "Esc"), repeats: false)
        check("escape keeps the old name", s.name(ofSeat: 1) == "Woad")
        check("the name is saved", Session(store: store).name(ofSeat: 0) == "Ana Marija P")
        s.beginNaming(seat: 0)
        s.draft = "   "
        s.finishNaming()
        check("an empty name gives the default name", s.name(ofSeat: 0) == "Madder")
        window.orderOut(nil)

        // Settings from the previous version have no names. The game must still read them.
        let old = #"{"role":"Person","left":{"code":0,"label":"A"},"right":{"code":1,"label":"S"}}"#
        check("old settings stay valid", (try? JSONDecoder().decode(Seat.self, from: Data(old.utf8))) != nil)
    }

    /// Prints the GPU time of a frame on a 5K display. A 60 Hz display gives 16.7 ms for all programs together.
    static func measureGraphics(_ session: Session, _ renderer: Renderer, _ texture: MTLTexture) {
        var times = (0 ..< 90).map { _ in renderer.drawFrame(into: texture, backing: 2, dt: 1.0 / 60) * 1000 }
        times.sort()
        print(String(format: "GPU time at %d x %d: median %.2f ms, 95%% %.2f ms, %d segments, dark %@", texture.width, texture.height,
                     times[45], times[85], session.round.segments.count, session.round.lampOutRemaining > 0 ? "yes" : "no"))
    }

    static func write(to folder: URL) {
        let suite = "local.loosethreads.snapshots"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let session = Session(store: UserDefaults(suiteName: suite)!)
        session.soundOn = false
        session.musicOn = false
        let standard = CGSize(width: 1280, height: 860)
        let store = CGSize(width: 1440, height: 900)
        let small = CGSize(width: 1000, height: 680)
        let large = CGSize(width: 2048, height: 1152)
        let view = MTKView(frame: CGRect(origin: .zero, size: standard), device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        let renderer = try! Renderer(view: view, session: session)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        func makeTexture(_ size: CGSize) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width) * 2, height: Int(size.height) * 2, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            return view.device!.makeTexture(descriptor: d)!
        }

        func save(_ name: String, _ size: CGSize? = nil) {
            let size = size ?? standard
            let texture = makeTexture(size)
            // The first frames let the lamp and hem colors reach their final values.
            for _ in 0 ..< 12 { renderer.drawFrame(into: texture, backing: 2, dt: 0.1) }
            let w = texture.width, h = texture.height
            let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
            texture.getBytes(context.data!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            let overlay = ImageRenderer(content: RootView(session: session).frame(width: size.width, height: size.height))
            overlay.scale = 2
            if let image = overlay.cgImage { context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)) }
            let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
            try! png.write(to: folder.appendingPathComponent("\(name).png"))
            print("wrote \(name)")
        }
        func run(_ seconds: Float, until stop: () -> Bool = { false }) {
            for _ in 0 ..< Int(seconds * 60) { if stop() { return }; session.advance(1.0 / 60) }
        }
        let space = Key(code: 49, label: "Space")
        func press(_ key: Key) { _ = session.keyDown(key, repeats: false); session.keyUp(key.code) }

        checkSounds()
        checkKeyboard()
        checkNames(folder)
        run(6)
        save("1-menu")
        save("1-menu-small", small)
        save("1-menu-large", large)
        session.musicOn = true
        session.soundOn = true
        save("store-2-menu", store)
        session.musicOn = false
        session.soundOn = false
        session.showsGuide = true
        save("2-guide")
        save("store-5-guide", store)
        save("2-guide-small", small)
        session.showsGuide = false
        session.musicOn = true
        session.showsMusic = true
        save("2-music")
        session.showsMusic = false
        session.musicOn = false
        for seat in 0 ..< 6 { session.setRole(seat < 2 ? .person : .bot, seat: seat) }
        for (seat, name) in ["Ana", "WWWWWWWWWWWW", "Konstantin", "Đorđe", "Maximilian B"].enumerated() {
            session.beginNaming(seat: seat)
            session.draft = name
            session.finishNaming()
        }
        save("1-menu-names")
        for seat in 0 ..< 6 {
            session.beginNaming(seat: seat)
            session.draft = ""
            session.finishNaming()
            session.setRole(.bot, seat: seat)
        }
        session.botLevel = .hard
        session.length = .short
        press(space)
        save("3-ready")
        press(space)
        run(9)
        save("4-playing")
        save("4-playing-small", small)
        save("4-playing-large", large)

        measureGraphics(session, renderer, makeTexture(CGSize(width: 2560, height: 1440)))

        // The bots play until each special scene occurs.
        var busy = false, lamp = false, wrap = false, snap = false
        let start = Date()
        while Date().timeIntervalSince(start) < 25 && !(lamp && wrap && snap && session.phase == .matchOver) {
            session.advance(1.0 / 60)
            if session.phase == .playing {
                if !busy && session.round.elapsed > 15 && session.round.needles.filter(\.alive).count >= 4 && session.round.lampOutRemaining == 0 {
                    save("store-1-playing", store)
                    busy = true
                }
                if !lamp && session.round.lampOutRemaining > 3 { save("5-lamp-out"); save("store-3-lamp-out", store); lamp = true }
                if !wrap && session.round.elapsed > 8 && session.round.needles.contains(where: { $0.alive && $0.has(.wrap) }) { save("6-open-hem"); wrap = true }
                if !snap && session.round.elapsed > 12 && session.effects.lint.count > 60 { save("7-snap"); snap = true }
            } else if session.phase == .roundOver {
                run(1.2)
                press(space)
                press(space)
            } else if session.phase == .matchOver {
                save("8-match-over")
                save("store-4-match-over", store)
                break
            }
        }

        measureGraphics(session, renderer, makeTexture(CGSize(width: 2560, height: 1440)))

        // Measures the cost of one frame late in a round.
        let texture = makeTexture(large)
        let begin = CACurrentMediaTime()
        for _ in 0 ..< 120 { renderer.drawFrame(into: texture, backing: 2, dt: 1.0 / 120) }
        print(String(format: "frame time: %.2f ms with %d segments", (CACurrentMediaTime() - begin) / 120 * 1000, session.round.segments.count))
    }
}
#endif
