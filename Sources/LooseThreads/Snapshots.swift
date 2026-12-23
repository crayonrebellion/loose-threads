import AppKit
import LooseThreadsCore
import MetalKit
import SwiftUI

/// A developer tool. It plays a match without a window and writes images of each screen.
/// Usage: LooseThreads --snapshots <folder>
@MainActor enum Snapshots {
    /// Prints the peak and the average level of each sound. A peak above 1 causes distortion.
    private static func checkSounds() {
        var sounds = Sound.Effect.allCases.map { ("\($0)", Synth.effect($0)) }
        sounds.append(("music", Synth.music()))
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

    static func write(to folder: URL) {
        let suite = "local.loosethreads.snapshots"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        let session = Session(store: UserDefaults(suiteName: suite)!)
        session.soundOn = false
        session.musicOn = false
        let size = CGSize(width: 1280, height: 860)
        let view = MTKView(frame: CGRect(origin: .zero, size: size), device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        let renderer = try! Renderer(view: view, session: session)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width) * 2, height: Int(size.height) * 2, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        let texture = view.device!.makeTexture(descriptor: d)!

        func save(_ name: String) {
            // The first frames let the lamp and hem colors reach their final values.
            for _ in 0 ..< 12 { renderer.drawFrame(into: texture, backing: 2, dt: 0.1) }
            let w = texture.width, h = texture.height
            let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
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
        run(6)
        save("1-menu")
        session.showsGuide = true
        save("2-guide")
        session.showsGuide = false
        for seat in 0 ..< 6 { session.setRole(.bot, seat: seat) }
        session.length = .short
        press(space)
        save("3-ready")
        press(space)
        run(9)
        save("4-playing")

        // The bots play until each special scene occurs.
        var lamp = false, wrap = false, snap = false
        let start = Date()
        while Date().timeIntervalSince(start) < 25 && !(lamp && wrap && snap && session.phase == .matchOver) {
            session.advance(1.0 / 60)
            if session.phase == .playing {
                if !lamp && session.round.lampOutRemaining > 3 { save("5-lamp-out"); lamp = true }
                if !wrap && session.round.elapsed > 8 && session.round.needles.contains(where: { $0.alive && $0.has(.wrap) }) { save("6-open-hem"); wrap = true }
                if !snap && session.round.elapsed > 12 && session.effects.lint.count > 60 { save("7-snap"); snap = true }
            } else if session.phase == .roundOver {
                run(1.2)
                press(space)
                press(space)
            } else if session.phase == .matchOver {
                save("8-match-over")
                break
            }
        }

        // Measures the cost of one frame late in a round.
        let begin = CACurrentMediaTime()
        for _ in 0 ..< 120 { renderer.drawFrame(into: texture, backing: 2, dt: 1.0 / 120) }
        print(String(format: "frame time: %.2f ms with %d segments", (CACurrentMediaTime() - begin) / 120 * 1000, session.round.segments.count))
    }
}
