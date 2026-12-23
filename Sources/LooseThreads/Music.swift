import Foundation
import LooseThreadsCore

/// The original songs of the game. The app composes them from the note tables in this file.
enum Track: String, CaseIterable {
    case treadle, nightShift, bobbinRace, sundayQuilt

    var title: String {
        switch self {
        case .treadle: return "Treadle"
        case .nightShift: return "Night Shift"
        case .bobbinRace: return "Bobbin Race"
        case .sundayQuilt: return "Sunday Quilt"
        }
    }

    var mood: String {
        switch self {
        case .treadle: return "Plucked strings over a sewing machine beat."
        case .nightShift: return "Slow and dark, with deep bass and bells."
        case .bobbinRace: return "Fast and tense, with electronic arpeggios."
        case .sundayQuilt: return "A calm waltz for a music box."
        }
    }

    func render() -> [Float] {
        switch self {
        case .treadle: return Songs.treadle()
        case .nightShift: return Songs.nightShift()
        case .bobbinRace: return Songs.bobbinRace()
        case .sundayQuilt: return Songs.sundayQuilt()
        }
    }
}

/// Puts notes on a time grid and mixes them into one loop.
private struct Score {
    enum Voice: Hashable { case pluck, softPluck, bell, box, pad, sub, pulse, lead }
    struct Note: Hashable { var voice: Voice; var pitch: Int; var steps: Int }
    /// One melody note: the step in the phrase, the pitch, and the length in steps.
    typealias Line = [(step: Int, pitch: Int, steps: Int)]

    let stepsPerBar: Int
    let step: Double
    let swing: Double
    private(set) var out: [Float]
    private var cache: [Note: [Float]] = [:]

    /// `swing` delays each second step. The value is a part of one step.
    init(bpm: Double, bars: Int, stepsPerBar: Int = 16, swing: Double = 0) {
        self.stepsPerBar = stepsPerBar
        self.swing = swing
        step = 60 / bpm / 4
        out = [Float](repeating: 0, count: Int(Double(bars * stepsPerBar) * step * Synth.rate))
    }

    mutating func hit(_ sound: [Float], _ bar: Int, _ at: Int, _ gain: Float) {
        let index = bar * stepsPerBar + at
        let time = (Double(index) + (index % 2 == 1 ? swing : 0)) * step
        let start = Int(time * Synth.rate)
        // The end of each note continues at the start of the loop, so the loop has no click.
        for i in sound.indices { out[(start + i) % out.count] += sound[i] * gain }
    }

    mutating func play(_ voice: Voice, _ pitch: Int, _ bar: Int, _ at: Int, steps: Int, _ gain: Float) {
        let note = Note(voice: voice, pitch: pitch, steps: steps)
        let sound: [Float]
        if let made = cache[note] { sound = made } else {
            sound = make(note)
            cache[note] = sound
        }
        hit(sound, bar, at, gain)
    }

    mutating func line(_ voice: Voice, _ notes: Line, _ bar: Int, _ gain: Float, up: Int = 0) {
        for n in notes { play(voice, n.pitch + up, bar, n.step, steps: n.steps, gain) }
    }

    /// Gives all songs the same loudness.
    func mastered() -> [Float] {
        let level = (out.reduce(0) { $0 + $1 * $1 } / Float(out.count)).squareRoot()
        let gain = 0.125 / max(level, 0.0001)
        return out.map { tanh($0 * gain) * 0.92 }
    }

    private func make(_ n: Note) -> [Float] {
        let f = Synth.frequency(n.pitch)
        let length = Double(n.steps) * step
        switch n.voice {
        case .pluck: return Synth.pluck(f, min(length + 0.7, 2), damping: 0.996)
        case .softPluck: return Synth.pluck(f, min(length + 0.3, 1.2), damping: 0.990)
        case .bell:
            return tone(length + 1.6) { t in
                let ring = sin(2 * .pi * f * 3.51 * t) * 1.7 * exp(-t * 4)
                return sin(2 * .pi * f * t + ring) * exp(-t * 2.3) * 0.7
            }
        case .box:
            return tone(1.5) { t in
                let body = sin(2 * .pi * f * t) * exp(-t * 3.4)
                let tine = sin(2 * .pi * f * 4.02 * t) * exp(-t * 13) * 0.35
                return (body + tine) * 0.75
            }
        case .pad:
            var smooth = 0.0
            return tone(length + 0.7) { t in
                var saw = 0.0
                for detune in [0.996, 1.0, 1.0045] {
                    let phase = t * f * detune
                    saw += 2 * (phase - (phase + 0.5).rounded(.down))
                }
                smooth += 0.055 * (saw / 3 - smooth)
                let gate = min(1, t / 0.35) * min(1, max(0, length + 0.7 - t) / 0.7)
                return smooth * gate * 1.5
            }
        case .sub:
            return tone(length + 0.06) { t in
                let wave = sin(2 * .pi * f * t) + 0.32 * sin(4 * .pi * f * t) + 0.12 * sin(6 * .pi * f * t)
                return wave * min(1, t / 0.006) * min(1, max(0, length + 0.06 - t) / 0.06) * exp(-t * 0.9) * 0.62
            }
        case .pulse:
            var smooth = 0.0
            return tone(min(length + 0.12, 0.6)) { t in
                let phase = (t * f).truncatingRemainder(dividingBy: 1)
                smooth += 0.34 * exp(-t * 5) * ((phase < 0.27 ? 1.0 : -0.37) - smooth) + 0.03 * (0 - smooth)
                return smooth * exp(-t * 9) * 0.75
            }
        case .lead:
            var smooth = 0.0
            return tone(length + 0.16) { t in
                let vibrato = 0.0035 * sin(2 * .pi * 5.4 * t) * min(1, t / 0.3)
                let phase = (t * f + vibrato * f / 5.4).truncatingRemainder(dividingBy: 1)
                smooth += 0.22 * ((phase < 0.5 ? 1.0 : -1.0) - smooth)
                return smooth * min(1, t / 0.01) * min(1, max(0, length + 0.16 - t) / 0.16) * (0.45 + 0.55 * exp(-t * 3)) * 0.42
            }
        }
    }

    private func tone(_ seconds: Double, _ wave: (Double) -> Double) -> [Float] {
        let count = Int(seconds * Synth.rate)
        return (0 ..< count).map { n in
            // A short fade at the end prevents a click.
            Float(wave(Double(n) / Synth.rate)) * min(1, Float(count - n) / 400)
        }
    }
}

private enum Drums {
    static let kick = Synth.sweep(0.3, from: 130, to: 44, decay: 16)
    static let softKick = Synth.sweep(0.34, from: 92, to: 40, decay: 13)
    static let clap = Synth.noise(0.14, low: 900, high: 3600, decay: 32)
    static let snare: [Float] = {
        var s = Synth.noise(0.2, low: 700, high: 6500, decay: 24)
        Synth.mix(&s, Synth.sweep(0.12, from: 240, to: 160, decay: 30), 0, 0.5)
        return s
    }()
    static let needle = Synth.noise(0.03, low: 2600, high: 7800, decay: 130)
    static let hat = Synth.noise(0.05, low: 5200, high: 14000, decay: 85)
    static let openHat = Synth.noise(0.24, low: 4800, high: 13000, decay: 17)
    static let brush = Synth.noise(0.16, low: 1600, high: 6000, decay: 22)
    static let pedal = Synth.knock(330, decay: 90)
    static let rim = Synth.knock(1150, decay: 95)
    static let tomHigh = Synth.sweep(0.28, from: 210, to: 128, decay: 14)
    static let tomLow = Synth.sweep(0.34, from: 150, to: 82, decay: 12)
}

private enum Songs {
    typealias Chord = (bass: Int, notes: [Int])

    // MARK: Treadle

    /// D minor, 116 beats each minute, 64 bars.
    static func treadle() -> [Float] {
        var s = Score(bpm: 116, bars: 64, swing: 0.10)
        let verse: [Chord] = [
            (38, [57, 62, 65, 72]), (43, [58, 62, 67, 69]), (36, [55, 60, 64, 71]), (41, [57, 60, 64, 69]),
            (34, [58, 62, 65, 69]), (40, [55, 58, 62, 67]), (45, [57, 61, 64, 67]), (45, [55, 61, 64, 70]),
        ]
        let bridge: [Chord] = [
            (43, [58, 62, 65, 69]), (36, [58, 60, 64, 67]), (41, [57, 60, 64, 67]), (46, [58, 62, 65, 69]),
            (40, [58, 62, 64, 67]), (45, [57, 61, 64, 67]), (38, [57, 62, 65, 69]), (38, [57, 60, 62, 66]),
        ]
        let themeA: [Score.Line] = [
            [(0, 69, 3), (3, 74, 3), (6, 77, 4), (12, 76, 2), (14, 74, 2)], [(0, 74, 6), (8, 70, 4), (12, 69, 4)],
            [(0, 67, 3), (3, 72, 3), (6, 76, 4), (12, 74, 2), (14, 72, 2)], [(0, 72, 6), (8, 69, 6)],
            [(0, 70, 3), (3, 74, 3), (6, 77, 4), (12, 81, 4)], [(0, 79, 4), (6, 77, 2), (8, 76, 4), (12, 74, 4)],
            [(0, 73, 6), (8, 76, 4), (12, 79, 4)], [(0, 76, 4), (6, 73, 4), (12, 69, 4)],
        ]
        let themeB: [Score.Line] = [
            [(2, 82, 2), (4, 81, 2), (6, 79, 2), (8, 77, 6)], [(0, 76, 4), (6, 79, 4), (12, 76, 4)],
            [(2, 81, 2), (4, 79, 2), (6, 77, 2), (8, 76, 6)], [(0, 74, 4), (6, 77, 4), (12, 74, 4)],
            [(2, 79, 2), (4, 77, 2), (6, 76, 2), (8, 74, 6)], [(0, 73, 4), (4, 76, 4), (8, 79, 4), (12, 81, 4)],
            [(0, 81, 8), (10, 77, 2), (12, 74, 4)], [(0, 74, 6), (8, 72, 4), (12, 69, 4)],
        ]
        let picks = [[0, 2, 1, 3, 2, 0, 3, 1], [3, 1, 2, 0, 1, 3, 2, 1], [0, 1, 2, 3, 2, 1, 2, 3]]

        for bar in 0 ..< 64 {
            let part = bar / 8, inPart = bar % 8
            let isBridge = part == 3 || part == 6
            let isQuiet = part == 0 || part == 5
            let chord = (isBridge ? bridge : verse)[inPart]
            for t in 0 ..< 16 { s.hit(Drums.needle, bar, t, t % 4 == 0 ? 0.16 : t % 2 == 0 ? 0.09 : 0.05) }
            for t in [2, 6, 10, 14] { s.hit(Drums.pedal, bar, t, 0.08) }
            if !isQuiet || inPart >= 4 {
                for t in inPart % 2 == 0 ? [0, 7, 8] : [0, 8, 10] { s.hit(Drums.kick, bar, t, t % 8 == 0 ? 0.5 : 0.28) }
            }
            if !isQuiet { for t in [4, 12] { s.hit(Drums.clap, bar, t, 0.21) } }
            if inPart == 7 && part != 5 { for (t, g) in [(10, 0.2), (12, 0.27), (14, 0.34)] { s.hit(t == 14 ? Drums.tomLow : Drums.tomHigh, bar, t, Float(g)) } }

            for t in isBridge ? [0, 4, 6, 10, 12] : [0, 3, 8, 11] { s.play(.pluck, chord.bass, bar, t, steps: 3, t == 0 ? 0.5 : 0.34) }
            for (k, pick) in picks[isBridge ? 1 : part % 2 == 0 ? 0 : 2].enumerated() {
                s.play(.softPluck, chord.notes[pick], bar, k * 2, steps: 2, k % 4 == 0 ? 0.25 : 0.17)
            }
            if part == 5 { for n in chord.notes.prefix(3) { s.play(.pad, n, bar, 0, steps: 16, 0.13) } }

            switch part {
            case 1, 4: s.line(.pluck, themeA[inPart], bar, 0.36)
            case 2: s.line(.pluck, themeA[inPart], bar, 0.32); s.line(.box, themeA[inPart].filter { $0.step >= 6 }, bar, 0.10, up: 12)
            case 3: s.line(.pluck, themeB[inPart], bar, 0.36)
            case 5: s.line(.box, themeA[inPart].filter { $0.step % 4 == 0 }, bar, 0.17)
            case 6: s.line(.pluck, themeB[inPart], bar, 0.34); s.line(.box, themeB[inPart], bar, 0.10, up: 12)
            case 7: s.line(.pluck, themeA[inPart], bar, 0.34); s.line(.softPluck, themeA[inPart], bar, 0.2, up: -12)
            default: break
            }
        }
        return s.mastered()
    }

    // MARK: Night Shift

    /// E minor, 88 beats each minute, 48 bars.
    static func nightShift() -> [Float] {
        var s = Score(bpm: 88, bars: 48, swing: 0.22)
        let first: [Chord] = [(28, [55, 59, 62, 66]), (28, [55, 59, 62, 66]), (36, [55, 59, 60, 64]), (35, [54, 57, 62, 64])]
        let second: [Chord] = [(33, [55, 60, 64, 67]), (38, [54, 57, 60, 64]), (31, [55, 59, 62, 66]), (35, [54, 57, 59, 63])]
        let bells: [Score.Line] = [
            [(0, 78, 6), (6, 76, 4), (12, 71, 4)], [(4, 74, 4), (10, 71, 6)], [(0, 76, 6), (8, 72, 4), (14, 71, 2)], [(2, 69, 4), (8, 66, 8)],
        ]
        let answer: [Score.Line] = [
            [(0, 72, 4), (4, 76, 4), (10, 79, 6)], [(0, 78, 6), (8, 74, 6)], [(0, 74, 4), (4, 78, 4), (10, 83, 6)], [(0, 81, 4), (6, 78, 4), (12, 75, 4)],
        ]
        for bar in 0 ..< 48 {
            let part = bar / 8, inPhrase = bar % 4
            let changes = part == 2 || part == 4
            let chord = (changes ? second : first)[inPhrase]
            for n in chord.notes { s.play(.pad, n, bar, 0, steps: 16, 0.17) }
            if part != 0 || bar % 8 >= 4 {
                for (t, len, up) in [(0, 5, 0), (6, 2, 0), (10, 3, 12), (14, 2, 0)] where part != 3 || t == 0 {
                    s.play(.sub, chord.bass + up, bar, t, steps: len, t == 0 ? 0.5 : 0.36)
                }
            }
            if part != 3 {
                s.hit(Drums.softKick, bar, 0, 0.62)
                if bar % 2 == 1 { s.hit(Drums.softKick, bar, 7, 0.4) }
                s.hit(Drums.softKick, bar, 10, 0.46)
                if part > 0 { s.hit(Drums.snare, bar, 8, 0.25) }
                for t in stride(from: 0, to: 16, by: 2) { s.hit(Drums.hat, bar, t, t % 4 == 2 ? 0.10 : 0.05) }
                if bar % 4 == 3 { s.hit(Drums.openHat, bar, 14, 0.10); s.hit(Drums.rim, bar, 13, 0.12) }
            } else {
                for t in [3, 6, 11] { s.hit(Drums.rim, bar, t, 0.08) }
            }
            // Short chord echoes between the beats.
            if part == 1 || part >= 4 {
                for (t, g) in [(3, 0.17), (6, 0.10), (9, 0.055)] { for n in chord.notes.suffix(3) { s.play(.softPluck, n + 12, bar, t, steps: 1, Float(g)) } }
            }
            switch part {
            case 1, 3: s.line(.bell, bells[inPhrase], bar, 0.19)
            case 2, 4: s.line(.bell, answer[inPhrase], bar, 0.18)
            case 5:
                s.line(.bell, bells[inPhrase], bar, 0.18)
                s.line(.box, bells[inPhrase].map { ($0.step, $0.pitch, 2) }, bar, 0.08, up: 12)
            default: if inPhrase == 3 { s.line(.bell, [(8, 71, 6)], bar, 0.14) }
            }
        }
        return s.mastered()
    }

    // MARK: Bobbin Race

    /// A minor, 150 beats each minute, 80 bars.
    static func bobbinRace() -> [Float] {
        var s = Score(bpm: 150, bars: 80)
        let chase: [Chord] = [
            (33, [57, 60, 64, 69]), (33, [57, 60, 64, 71]), (29, [57, 60, 65, 69]), (31, [55, 59, 62, 67]),
            (33, [57, 60, 64, 69]), (36, [55, 60, 64, 67]), (38, [57, 62, 65, 69]), (40, [56, 59, 64, 68]),
        ]
        let climb: [Chord] = [
            (38, [57, 62, 65, 69]), (31, [55, 59, 62, 65]), (36, [55, 60, 64, 67]), (29, [57, 60, 65, 69]),
            (35, [57, 59, 62, 65]), (40, [56, 59, 62, 64]), (33, [57, 60, 64, 69]), (40, [56, 59, 64, 68]),
        ]
        let themeA: [Score.Line] = [
            [(0, 76, 3), (3, 76, 3), (6, 81, 4), (12, 79, 4)], [(0, 76, 6), (8, 72, 4), (12, 74, 4)],
            [(0, 77, 3), (3, 77, 3), (6, 81, 4), (12, 84, 4)], [(0, 83, 6), (8, 79, 8)],
            [(0, 84, 3), (3, 83, 3), (6, 81, 4), (12, 76, 4)], [(0, 79, 6), (8, 76, 4), (12, 72, 4)],
            [(0, 74, 4), (4, 77, 4), (8, 81, 4), (12, 77, 4)], [(0, 76, 4), (4, 80, 4), (8, 83, 8)],
        ]
        let themeB: [Score.Line] = [
            [(0, 81, 8), (8, 77, 4), (12, 74, 4)], [(0, 79, 8), (8, 74, 8)], [(0, 79, 8), (8, 76, 4), (12, 72, 4)], [(0, 77, 8), (8, 72, 8)],
            [(0, 77, 8), (8, 74, 4), (12, 71, 4)], [(0, 76, 8), (8, 80, 8)], [(0, 81, 12), (12, 83, 4)], [(0, 83, 8), (8, 80, 4), (12, 76, 4)],
        ]
        let shapes = [[0, 1, 2, 3, 2, 1, 3, 2], [0, 2, 1, 3, 0, 3, 2, 1]]
        for bar in 0 ..< 80 {
            let part = bar / 8, inPart = bar % 8
            let isClimb = part == 3 || part == 4 || part == 8
            let isBreak = part == 5
            let isIntro = part == 0
            let chord = (isClimb ? climb : chase)[inPart]
            for t in 0 ..< 16 {
                let pick = shapes[isClimb ? 1 : 0][t % 8]
                let octave = t >= 8 && !isBreak ? 12 : 0
                s.play(.pulse, chord.notes[pick] + octave, bar, t, steps: 1, t % 4 == 0 ? 0.27 : 0.18)
            }
            if isBreak {
                s.play(.sub, chord.bass, bar, 0, steps: 14, 0.42)
                for n in chord.notes.prefix(3) { s.play(.pad, n, bar, 0, steps: 16, 0.15) }
                if inPart >= 4 {
                    // The snare rolls faster until the theme returns.
                    for t in stride(from: 0, to: 16, by: inPart < 6 ? 4 : inPart == 6 ? 2 : 1) { s.hit(Drums.snare, bar, t, 0.06 + 0.02 * Float(inPart - 4) + 0.004 * Float(t)) }
                }
            } else {
                for t in stride(from: 0, to: 16, by: 2) where !isIntro || inPart >= 4 {
                    s.play(.sub, chord.bass + (t % 8 == 6 ? 12 : 0), bar, t, steps: 2, t % 4 == 0 ? 0.4 : 0.3)
                }
                for t in [0, 4, 8, 12] { s.hit(Drums.kick, bar, t, 0.5) }
                for t in [2, 6, 10, 14] { s.hit(isIntro ? Drums.hat : Drums.openHat, bar, t, 0.11) }
                if !isIntro {
                    for t in [4, 12] { s.hit(Drums.snare, bar, t, 0.25) }
                    for t in [3, 7, 11, 15] { s.hit(Drums.needle, bar, t, 0.10) }
                }
                if inPart == 7 { for t in 12 ..< 16 { s.hit(t < 14 ? Drums.tomHigh : Drums.tomLow, bar, t, 0.26) } }
            }
            switch part {
            case 1, 2, 6, 7: s.line(.lead, themeA[inPart], bar, 0.30)
            case 3, 4, 8: s.line(.lead, themeB[inPart], bar, 0.30)
            case 5: s.line(.bell, themeB[inPart], bar, 0.12)
            default: break
            }
            if part == 2 || part == 7 { s.line(.lead, themeA[inPart], bar, 0.13, up: -12) }
            if part == 4 || part == 8 { s.line(.box, themeB[inPart], bar, 0.13, up: 12) }
        }
        return s.mastered()
    }

    // MARK: Sunday Quilt

    /// F major, a waltz at 104 beats each minute, 72 bars.
    static func sundayQuilt() -> [Float] {
        var s = Score(bpm: 104, bars: 72, stepsPerBar: 12, swing: 0.08)
        let home: [Chord] = [
            (41, [57, 60, 64]), (38, [57, 60, 65]), (43, [58, 62, 65]), (36, [58, 60, 64]),
            (45, [55, 60, 64]), (38, [57, 60, 66]), (43, [58, 62, 65]), (36, [58, 60, 64]),
        ]
        let away: [Chord] = [
            (46, [58, 62, 65]), (46, [57, 62, 65]), (45, [57, 60, 64]), (38, [57, 60, 65]),
            (43, [58, 62, 65]), (43, [55, 59, 65]), (36, [58, 60, 65]), (36, [58, 60, 64]),
        ]
        let themeA: [Score.Line] = [
            [(0, 81, 4), (4, 84, 4), (8, 88, 4)], [(0, 86, 8), (8, 84, 4)], [(0, 82, 4), (4, 86, 4), (8, 89, 4)], [(0, 88, 10)],
            [(0, 84, 4), (4, 88, 4), (8, 91, 4)], [(0, 90, 6), (6, 86, 6)], [(0, 86, 4), (4, 82, 4), (8, 79, 4)], [(0, 76, 4), (4, 79, 4), (8, 82, 4)],
        ]
        let themeB: [Score.Line] = [
            [(0, 89, 8), (8, 86, 4)], [(0, 81, 4), (4, 82, 2), (6, 86, 6)], [(0, 88, 8), (8, 84, 4)], [(0, 77, 4), (4, 81, 2), (6, 84, 6)],
            [(0, 86, 6), (6, 82, 6)], [(0, 83, 6), (6, 86, 6)], [(0, 89, 8), (8, 86, 4)], [(0, 88, 4), (4, 84, 4), (8, 79, 4)],
        ]
        for bar in 0 ..< 72 {
            let part = bar / 8, inPart = bar % 8
            let isAway = part == 3 || part == 4 || part == 7
            let isThin = part == 0 || part == 5
            let chord = (isAway ? away : home)[inPart]
            s.play(.sub, chord.bass, bar, 0, steps: 6, isThin ? 0.26 : 0.4)
            if part >= 2 && inPart % 2 == 1 && !isThin { s.play(.sub, chord.bass + 7, bar, 8, steps: 3, 0.22) }
            if isThin {
                // A slow broken chord replaces the waltz strum.
                for (k, t) in [0, 2, 4, 6, 8, 10].enumerated() { s.play(.softPluck, chord.notes[[0, 1, 2, 1, 2, 1][k]] + (k == 2 ? 12 : 0), bar, t, steps: 2, 0.2) }
            } else {
                for t in [4, 8] { for (k, n) in chord.notes.enumerated() { s.play(.softPluck, n, bar, t, steps: 2, 0.2 - 0.03 * Float(k)) } }
            }
            if part >= 1 && part != 5 {
                s.hit(Drums.softKick, bar, 0, 0.28)
                for t in [4, 8] { s.hit(Drums.brush, bar, t, 0.10) }
                if inPart % 4 == 3 { s.hit(Drums.brush, bar, 10, 0.07) }
            }
            if isAway || part == 8 { for n in chord.notes { s.play(.pad, n, bar, 0, steps: 12, 0.10) } }
            switch part {
            case 1, 2, 6: s.line(.box, themeA[inPart], bar, 0.30)
            case 3, 4, 7: s.line(.box, themeB[inPart], bar, 0.30)
            case 5: s.line(.bell, themeA[inPart], bar, 0.15, up: -12)
            case 8: s.line(.box, themeA[inPart], bar, 0.28); s.line(.pluck, themeA[inPart], bar, 0.18, up: -12)
            default: if inPart >= 6 { s.line(.box, [(8, inPart == 6 ? 77 : 79, 4)], bar, 0.2) }
            }
            if part == 2 || part == 4 { s.line(.pluck, (part == 2 ? themeA : themeB)[inPart].filter { $0.step == 0 }, bar, 0.16, up: -12) }
        }
        return s.mastered()
    }
}
