import AVFoundation
import LooseThreadsCore

/// Makes every sound from mathematics at launch. The app contains no audio files.
final class Sound {
    enum Effect: CaseIterable { case snap, pickMe, pickRivals, pickEveryone, rip, fall, hem, start, point, victory, tap, lamp }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private let musicPlayer = AVAudioPlayerNode()
    private var bank: [Effect: AVAudioPCMBuffer] = [:]
    private var next = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.rate, channels: 1)!

    var effectsOn = true
    var musicOn = true { didSet { updateMusic() } }
    var track = Track.treadle { didSet { if track != oldValue { loadedTrack = nil; updateMusic() } } }
    /// The music is quieter in the menu and between rounds.
    var intensity: Float = 0.5 { didSet { if intensity != oldValue { updateMusic() } } }

    init() {
        for _ in 0 ..< 12 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.attach(musicPlayer)
        engine.connect(musicPlayer, to: engine.mainMixerNode, format: format)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.restart()
        }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            var made: [Effect: AVAudioPCMBuffer] = [:]
            for e in Effect.allCases { made[e] = buffer(Synth.effect(e)) }
            DispatchQueue.main.async { self.bank = made; self.restart() }
        }
    }

    private var song: AVAudioPCMBuffer?
    private var songPlays = false
    private var quits = false
    /// The track that is in `song`, or that the background queue makes now.
    private var loadedTrack: Track?

    /// Makes the selected song in the background. Only one song stays in memory.
    private func loadSong() {
        let wanted = track
        loadedTrack = wanted
        song = nil
        musicPlayer.stop()
        songPlays = false
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let made = buffer(wanted.render())
            DispatchQueue.main.async {
                // The player can select a different track before this one is ready.
                guard self.loadedTrack == wanted else { return }
                self.song = made
                self.updateMusic()
            }
        }
    }

    func play(_ effect: Effect, volume: Float = 1, pan: Float = 0) {
        guard effectsOn, engine.isRunning, let buffer = bank[effect] else { return }
        let p = players[next]
        next = (next + 1) % players.count
        p.stop()
        p.volume = volume
        p.pan = pan
        p.scheduleBuffer(buffer)
        p.play()
    }

    /// Stops the audio before the app quits.
    func shutDown() {
        quits = true
        engine.stop()
    }

    private func restart() {
        if quits { return }
        songPlays = false
        do { try engine.start() } catch { NSLog("Audio did not start: \(error.localizedDescription)") }
        updateMusic()
    }

    private func updateMusic() {
        musicPlayer.volume = 0.42 * intensity
        if musicOn && loadedTrack != track { loadSong() }
        guard engine.isRunning, let song else { return }
        if musicOn && !songPlays {
            musicPlayer.scheduleBuffer(song, at: nil, options: [.loops, .interrupts])
            musicPlayer.play()
            songPlays = true
        } else if !musicOn && songPlays {
            musicPlayer.stop()
            songPlays = false
        }
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        b.frameLength = b.frameCapacity
        samples.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        return b
    }
}

/// The sound formulas: plucked strings, filtered noise, and soft drums.
enum Synth {
    static let rate: Double = 44100

    static func frequency(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    static func effect(_ e: Sound.Effect) -> [Float] {
        switch e {
        case .snap:
            // A tight thread breaks: a sharp crack, a falling twang, and a soft thump.
            var out = silence(0.75)
            mix(&out, noise(0.07, low: 1800, high: 9000, decay: 60), 0, 0.9)
            mix(&out, sweep(0.6, from: 620, to: 70, decay: 7), 0.008, 0.42)
            mix(&out, sweep(0.3, from: 150, to: 42, decay: 14), 0, 0.9)
            mix(&out, noise(0.4, low: 300, high: 2200, decay: 12), 0.02, 0.3)
            return limit(out)
        case .pickMe: return arpeggio([76, 81, 88], gap: 0.05, damping: 0.996)
        case .pickRivals: return arpeggio([69, 64, 57], gap: 0.06, damping: 0.992)
        case .pickEveryone: return arpeggio([64, 71, 76, 80], gap: 0.018, damping: 0.997)
        case .rip:
            // Stitches open one after the other, at an increasing rate.
            var out = silence(0.85)
            var t = 0.0, gap = 0.055, high = 2200.0
            while t < 0.62 {
                mix(&out, noise(0.035, low: 700, high: high, decay: 90), t, 0.75)
                t += gap
                gap *= 0.93
                high *= 1.07
            }
            mix(&out, noise(0.5, low: 1500, high: 7000, decay: 7), 0.12, 0.2)
            return limit(out)
        case .fall:
            var out = silence(0.22)
            mix(&out, knock(1450, decay: 55), 0, 0.5)
            mix(&out, knock(1720, decay: 75), 0.07, 0.24)
            return out
        case .hem:
            var out = silence(0.4)
            mix(&out, sweep(0.35, from: 320, to: 980, decay: 9), 0, 0.3)
            mix(&out, noise(0.3, low: 900, high: 4200, decay: 12), 0, 0.25)
            return out
        case .start: return arpeggio([57, 64, 69, 76], gap: 0.075, damping: 0.997)
        case .point: return knock(990, decay: 26).map { $0 * 0.45 }
        case .victory:
            var out = silence(3.2)
            let tune: [(Double, Int)] = [(0, 69), (0.16, 73), (0.32, 76), (0.48, 81), (0.80, 78), (0.96, 81), (1.12, 85), (1.12, 76), (1.12, 69), (1.12, 57)]
            for (t, note) in tune { mix(&out, pluck(frequency(note), 2, damping: 0.998), t, 0.5) }
            return limit(out)
        case .tap: return knock(720, decay: 80).map { $0 * 0.5 }
        case .lamp:
            var out = silence(0.6)
            mix(&out, knock(2100, decay: 120), 0, 0.5)
            mix(&out, sweep(0.5, from: 260, to: 58, decay: 6), 0.03, 0.5)
            return out
        }
    }

    // MARK: Building blocks

    static func silence(_ seconds: Double) -> [Float] { [Float](repeating: 0, count: Int(seconds * rate)) }

    static func mix(_ out: inout [Float], _ sound: [Float], _ at: Double, _ gain: Float) {
        let start = Int(at * rate)
        for i in 0 ..< min(sound.count, out.count - start) { out[start + i] += sound[i] * gain }
    }

    static func limit(_ x: [Float]) -> [Float] { x.map { tanh($0 * 1.1) * 0.9 } }

    /// A plucked string: a burst of noise repeats in a short delay line and loses its high tones.
    static func pluck(_ frequency: Double, _ seconds: Double, damping: Float) -> [Float] {
        var random = SeededRandom(seed: UInt64(frequency * 100))
        let period = rate / frequency - 0.5
        let size = Int(period)
        let fraction = Float(period - Double(size))
        var line = (0 ..< size + 1).map { _ in Float.random(in: -1 ... 1, using: &random) }
        for _ in 0 ..< 2 { for i in 1 ..< line.count { line[i] = (line[i] + line[i - 1]) / 2 } }
        let count = Int(seconds * rate)
        var out = [Float](repeating: 0, count: count)
        var index = 0, previous: Float = 0
        for n in 0 ..< count {
            let following = (index + 1) % line.count
            let value = line[index] * fraction + line[following] * (1 - fraction)
            out[n] = value * min(1, Float(count - n) / 1200)
            line[index] = (value + previous) / 2 * damping
            previous = value
            index = following
        }
        return out
    }

    static func arpeggio(_ notes: [Int], gap: Double, damping: Float) -> [Float] {
        var out = silence(0.8 + gap * Double(notes.count))
        for (i, note) in notes.enumerated() { mix(&out, pluck(frequency(note), 0.8, damping: damping), gap * Double(i), 0.62) }
        return limit(out)
    }

    static func sweep(_ seconds: Double, from: Double, to: Double, decay: Double) -> [Float] {
        var phase = 0.0
        return (0 ..< Int(seconds * rate)).map { n in
            let t = Double(n) / rate
            phase += (to + (from - to) * exp(-t * decay)) / rate * 2 * .pi
            return Float(sin(phase) * exp(-t * decay * 0.7) * min(1, (seconds - t) * 80))
        }
    }

    static func knock(_ frequency: Double, decay: Double) -> [Float] {
        (0 ..< Int(6 / decay * rate)).map { n in
            let t = Double(n) / rate
            return Float((sin(t * frequency * 2 * .pi) + 0.4 * sin(t * frequency * 2.76 * 2 * .pi)) * exp(-t * decay))
        }
    }

    static func noise(_ seconds: Double, low: Double, high: Double, decay: Double) -> [Float] {
        var random = SeededRandom(seed: UInt64(low + high))
        let a = Float(1 - exp(-2 * .pi * high / rate)), b = Float(1 - exp(-2 * .pi * low / rate))
        var top: Float = 0, bottom: Float = 0
        return (0 ..< Int(seconds * rate)).map { n in
            top += a * (Float.random(in: -1 ... 1, using: &random) - top)
            bottom += b * (top - bottom)
            return (top - bottom) * Float(exp(-Double(n) / rate * decay)) * 1.6
        }
    }
}
