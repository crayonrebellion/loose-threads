//! The original songs of the game. The app composes them from the note tables in this file.

use crate::synth::{RATE, frequency, knock, mix, noise, pluck, sweep};
use std::collections::HashMap;
use std::f64::consts::TAU;
use std::rc::Rc;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Track {
    Treadle,
    NightShift,
    BobbinRace,
    SundayQuilt,
}

impl Track {
    pub const ALL: [Track; 4] = [Track::Treadle, Track::NightShift, Track::BobbinRace, Track::SundayQuilt];

    pub fn title(self) -> &'static str {
        ["Treadle", "Night Shift", "Bobbin Race", "Sunday Quilt"][self as usize]
    }

    /// The name in the settings, and in the audio files of the web version.
    pub fn id(self) -> &'static str {
        ["treadle", "nightShift", "bobbinRace", "sundayQuilt"][self as usize]
    }

    pub fn from_id(id: &str) -> Option<Track> {
        Self::ALL.into_iter().find(|t| t.id() == id)
    }

    pub fn mood(self) -> &'static str {
        match self {
            Track::Treadle => "Plucked strings over a sewing machine beat.",
            Track::NightShift => "Slow and dark, with deep bass and bells.",
            Track::BobbinRace => "Fast and tense, with electronic arpeggios.",
            Track::SundayQuilt => "A calm waltz for a music box.",
        }
    }

    /// Makes the complete song. The end continues at the start without a click.
    pub fn render(self) -> Vec<f32> {
        let drums = Drums::new();
        match self {
            Track::Treadle => treadle(&drums),
            Track::NightShift => night_shift(&drums),
            Track::BobbinRace => bobbin_race(&drums),
            Track::SundayQuilt => sunday_quilt(&drums),
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Hash)]
enum Voice {
    Pluck,
    SoftPluck,
    Bell,
    Box,
    Pad,
    Sub,
    Pulse,
    Lead,
}

/// The notes of one melody phrase: the step in the phrase, the pitch, and the length in steps.
type Line = &'static [(usize, i32, usize)];
/// The bass note and the other notes.
type Chord = (i32, &'static [i32]);

/// Puts notes on a time grid and mixes them into one loop.
struct Score {
    steps_per_bar: usize,
    step: f64,
    swing: f64,
    out: Vec<f32>,
    cache: HashMap<(Voice, i32, usize), Rc<Vec<f32>>>,
}

impl Score {
    /// `swing` delays each second step. The value is a part of one step.
    fn new(bpm: f64, bars: usize, steps_per_bar: usize, swing: f64) -> Self {
        let step = 60.0 / bpm / 4.0;
        let count = ((bars * steps_per_bar) as f64 * step * RATE) as usize;
        Self { steps_per_bar, step, swing, out: vec![0.0; count], cache: HashMap::new() }
    }

    fn hit(&mut self, sound: &[f32], bar: usize, at: usize, gain: f32) {
        let index = bar * self.steps_per_bar + at;
        let time = (index as f64 + if index % 2 == 1 { self.swing } else { 0.0 }) * self.step;
        let (start, count) = ((time * RATE) as usize, self.out.len());
        // The end of each note continues at the start of the loop, so the loop has no click.
        for (i, x) in sound.iter().enumerate() {
            self.out[(start + i) % count] += x * gain;
        }
    }

    fn play(&mut self, voice: Voice, pitch: i32, bar: usize, at: usize, steps: usize, gain: f32) {
        let step = self.step;
        let sound = self.cache.entry((voice, pitch, steps)).or_insert_with(|| Rc::new(make(voice, pitch, steps as f64 * step))).clone();
        self.hit(&sound, bar, at, gain);
    }

    /// Plays the notes of a melody that the filter accepts.
    fn line_if(&mut self, voice: Voice, notes: Line, bar: usize, gain: f32, up: i32, accepts: impl Fn(usize) -> bool) {
        for (step, pitch, steps) in notes.iter().filter(|n| accepts(n.0)) {
            self.play(voice, pitch + up, bar, *step, *steps, gain);
        }
    }

    fn line(&mut self, voice: Voice, notes: Line, bar: usize, gain: f32, up: i32) {
        self.line_if(voice, notes, bar, gain, up, |_| true);
    }

    /// Gives all songs the same loudness.
    fn mastered(self) -> Vec<f32> {
        let level = (self.out.iter().fold(0.0, |sum, x| sum + x * x) / self.out.len() as f32).sqrt();
        let gain = 0.125 / level.max(0.0001);
        self.out.iter().map(|x| (x * gain).tanh() * 0.92).collect()
    }
}

fn tone(seconds: f64, mut wave: impl FnMut(f64) -> f64) -> Vec<f32> {
    let count = (seconds * RATE) as usize;
    // A short fade at the end prevents a click.
    (0..count).map(|n| wave(n as f64 / RATE) as f32 * ((count - n) as f32 / 400.0).min(1.0)).collect()
}

/// Makes one note. The length is in seconds.
fn make(voice: Voice, pitch: i32, length: f64) -> Vec<f32> {
    let f = frequency(pitch);
    let mut smooth = 0.0f64;
    // The volume falls to zero at the end of the note.
    let fade = |t: f64, end: f64| ((length + end - t).max(0.0) / end).min(1.0);
    match voice {
        Voice::Pluck => pluck(f, (length + 0.7).min(2.0), 0.996),
        Voice::SoftPluck => pluck(f, (length + 0.3).min(1.2), 0.990),
        Voice::Bell => tone(length + 1.6, |t| {
            let ring = (TAU * f * 3.51 * t).sin() * 1.7 * (-t * 4.0).exp();
            (TAU * f * t + ring).sin() * (-t * 2.3).exp() * 0.7
        }),
        Voice::Box => tone(1.5, |t| {
            let body = (TAU * f * t).sin() * (-t * 3.4).exp();
            let tine = (TAU * f * 4.02 * t).sin() * (-t * 13.0).exp() * 0.35;
            (body + tine) * 0.75
        }),
        Voice::Pad => tone(length + 0.7, |t| {
            let mut saw = 0.0;
            for detune in [0.996, 1.0, 1.0045] {
                let phase = t * f * detune;
                saw += 2.0 * (phase - (phase + 0.5).floor());
            }
            smooth += 0.055 * (saw / 3.0 - smooth);
            smooth * ((t / 0.35).min(1.0) * fade(t, 0.7)) * 1.5
        }),
        Voice::Sub => tone(length + 0.06, |t| {
            let wave = (TAU * f * t).sin() + 0.32 * (2.0 * TAU * f * t).sin() + 0.12 * (3.0 * TAU * f * t).sin();
            wave * (t / 0.006).min(1.0) * fade(t, 0.06) * (-t * 0.9).exp() * 0.62
        }),
        Voice::Pulse => tone((length + 0.12).min(0.6), |t| {
            let wave = if (t * f) % 1.0 < 0.27 { 1.0 } else { -0.37 };
            smooth += 0.34 * (-t * 5.0).exp() * (wave - smooth) + 0.03 * (0.0 - smooth);
            smooth * (-t * 9.0).exp() * 0.75
        }),
        Voice::Lead => tone(length + 0.16, |t| {
            let vibrato = 0.0035 * (TAU * 5.4 * t).sin() * (t / 0.3).min(1.0);
            let wave = if (t * f + vibrato * f / 5.4) % 1.0 < 0.5 { 1.0 } else { -1.0 };
            smooth += 0.22 * (wave - smooth);
            smooth * (t / 0.01).min(1.0) * fade(t, 0.16) * (0.45 + 0.55 * (-t * 3.0).exp()) * 0.42
        }),
    }
}

struct Drums {
    kick: Vec<f32>,
    soft_kick: Vec<f32>,
    clap: Vec<f32>,
    snare: Vec<f32>,
    needle: Vec<f32>,
    hat: Vec<f32>,
    open_hat: Vec<f32>,
    brush: Vec<f32>,
    pedal: Vec<f32>,
    rim: Vec<f32>,
    tom_high: Vec<f32>,
    tom_low: Vec<f32>,
}

impl Drums {
    fn new() -> Self {
        let mut snare = noise(0.2, 700.0, 6500.0, 24.0);
        mix(&mut snare, &sweep(0.12, 240.0, 160.0, 30.0), 0.0, 0.5);
        Self {
            kick: sweep(0.3, 130.0, 44.0, 16.0),
            soft_kick: sweep(0.34, 92.0, 40.0, 13.0),
            clap: noise(0.14, 900.0, 3600.0, 32.0),
            snare,
            needle: noise(0.03, 2600.0, 7800.0, 130.0),
            hat: noise(0.05, 5200.0, 14000.0, 85.0),
            open_hat: noise(0.24, 4800.0, 13000.0, 17.0),
            brush: noise(0.16, 1600.0, 6000.0, 22.0),
            pedal: knock(330.0, 90.0),
            rim: knock(1150.0, 95.0),
            tom_high: sweep(0.28, 210.0, 128.0, 14.0),
            tom_low: sweep(0.34, 150.0, 82.0, 12.0),
        }
    }
}

// Treadle

const TREADLE_VERSE: [Chord; 8] = [
    (38, &[57, 62, 65, 72]),
    (43, &[58, 62, 67, 69]),
    (36, &[55, 60, 64, 71]),
    (41, &[57, 60, 64, 69]),
    (34, &[58, 62, 65, 69]),
    (40, &[55, 58, 62, 67]),
    (45, &[57, 61, 64, 67]),
    (45, &[55, 61, 64, 70]),
];

const TREADLE_BRIDGE: [Chord; 8] = [
    (43, &[58, 62, 65, 69]),
    (36, &[58, 60, 64, 67]),
    (41, &[57, 60, 64, 67]),
    (46, &[58, 62, 65, 69]),
    (40, &[58, 62, 64, 67]),
    (45, &[57, 61, 64, 67]),
    (38, &[57, 62, 65, 69]),
    (38, &[57, 60, 62, 66]),
];

const TREADLE_A: [Line; 8] = [
    &[(0, 69, 3), (3, 74, 3), (6, 77, 4), (12, 76, 2), (14, 74, 2)],
    &[(0, 74, 6), (8, 70, 4), (12, 69, 4)],
    &[(0, 67, 3), (3, 72, 3), (6, 76, 4), (12, 74, 2), (14, 72, 2)],
    &[(0, 72, 6), (8, 69, 6)],
    &[(0, 70, 3), (3, 74, 3), (6, 77, 4), (12, 81, 4)],
    &[(0, 79, 4), (6, 77, 2), (8, 76, 4), (12, 74, 4)],
    &[(0, 73, 6), (8, 76, 4), (12, 79, 4)],
    &[(0, 76, 4), (6, 73, 4), (12, 69, 4)],
];

const TREADLE_B: [Line; 8] = [
    &[(2, 82, 2), (4, 81, 2), (6, 79, 2), (8, 77, 6)],
    &[(0, 76, 4), (6, 79, 4), (12, 76, 4)],
    &[(2, 81, 2), (4, 79, 2), (6, 77, 2), (8, 76, 6)],
    &[(0, 74, 4), (6, 77, 4), (12, 74, 4)],
    &[(2, 79, 2), (4, 77, 2), (6, 76, 2), (8, 74, 6)],
    &[(0, 73, 4), (4, 76, 4), (8, 79, 4), (12, 81, 4)],
    &[(0, 81, 8), (10, 77, 2), (12, 74, 4)],
    &[(0, 74, 6), (8, 72, 4), (12, 69, 4)],
];

/// D minor, 116 beats each minute, 64 bars.
fn treadle(d: &Drums) -> Vec<f32> {
    const PICKS: [[usize; 8]; 3] = [[0, 2, 1, 3, 2, 0, 3, 1], [3, 1, 2, 0, 1, 3, 2, 1], [0, 1, 2, 3, 2, 1, 2, 3]];
    let mut s = Score::new(116.0, 64, 16, 0.10);
    for bar in 0..64 {
        let (part, in_part) = (bar / 8, bar % 8);
        let is_bridge = part == 3 || part == 6;
        let is_quiet = part == 0 || part == 5;
        let (bass, notes) = if is_bridge { TREADLE_BRIDGE[in_part] } else { TREADLE_VERSE[in_part] };
        for t in 0..16 {
            s.hit(&d.needle, bar, t, if t % 4 == 0 { 0.16 } else if t % 2 == 0 { 0.09 } else { 0.05 });
        }
        for t in [2, 6, 10, 14] {
            s.hit(&d.pedal, bar, t, 0.08);
        }
        if !is_quiet || in_part >= 4 {
            for t in if in_part % 2 == 0 { [0, 7, 8] } else { [0, 8, 10] } {
                s.hit(&d.kick, bar, t, if t % 8 == 0 { 0.5 } else { 0.28 });
            }
        }
        if !is_quiet {
            for t in [4, 12] {
                s.hit(&d.clap, bar, t, 0.21);
            }
        }
        if in_part == 7 && part != 5 {
            for (t, gain) in [(10, 0.2), (12, 0.27), (14, 0.34)] {
                s.hit(if t == 14 { &d.tom_low } else { &d.tom_high }, bar, t, gain);
            }
        }

        for t in if is_bridge { &[0, 4, 6, 10, 12][..] } else { &[0, 3, 8, 11][..] } {
            s.play(Voice::Pluck, bass, bar, *t, 3, if *t == 0 { 0.5 } else { 0.34 });
        }
        let picks = PICKS[if is_bridge { 1 } else if part % 2 == 0 { 0 } else { 2 }];
        for (k, pick) in picks.into_iter().enumerate() {
            s.play(Voice::SoftPluck, notes[pick], bar, k * 2, 2, if k % 4 == 0 { 0.25 } else { 0.17 });
        }
        if part == 5 {
            for n in &notes[..3] {
                s.play(Voice::Pad, *n, bar, 0, 16, 0.13);
            }
        }

        let (a, b) = (TREADLE_A[in_part], TREADLE_B[in_part]);
        match part {
            1 | 4 => s.line(Voice::Pluck, a, bar, 0.36, 0),
            2 => {
                s.line(Voice::Pluck, a, bar, 0.32, 0);
                s.line_if(Voice::Box, a, bar, 0.10, 12, |step| step >= 6);
            }
            3 => s.line(Voice::Pluck, b, bar, 0.36, 0),
            5 => s.line_if(Voice::Box, a, bar, 0.17, 0, |step| step % 4 == 0),
            6 => {
                s.line(Voice::Pluck, b, bar, 0.34, 0);
                s.line(Voice::Box, b, bar, 0.10, 12);
            }
            7 => {
                s.line(Voice::Pluck, a, bar, 0.34, 0);
                s.line(Voice::SoftPluck, a, bar, 0.2, -12);
            }
            _ => {}
        }
    }
    s.mastered()
}

// Night Shift

const NIGHT_FIRST: [Chord; 4] = [
    (28, &[55, 59, 62, 66]),
    (28, &[55, 59, 62, 66]),
    (36, &[55, 59, 60, 64]),
    (35, &[54, 57, 62, 64]),
];

const NIGHT_SECOND: [Chord; 4] = [
    (33, &[55, 60, 64, 67]),
    (38, &[54, 57, 60, 64]),
    (31, &[55, 59, 62, 66]),
    (35, &[54, 57, 59, 63]),
];

const NIGHT_BELLS: [Line; 4] = [
    &[(0, 78, 6), (6, 76, 4), (12, 71, 4)],
    &[(4, 74, 4), (10, 71, 6)],
    &[(0, 76, 6), (8, 72, 4), (14, 71, 2)],
    &[(2, 69, 4), (8, 66, 8)],
];

const NIGHT_ANSWER: [Line; 4] = [
    &[(0, 72, 4), (4, 76, 4), (10, 79, 6)],
    &[(0, 78, 6), (8, 74, 6)],
    &[(0, 74, 4), (4, 78, 4), (10, 83, 6)],
    &[(0, 81, 4), (6, 78, 4), (12, 75, 4)],
];

/// E minor, 88 beats each minute, 48 bars.
fn night_shift(d: &Drums) -> Vec<f32> {
    let mut s = Score::new(88.0, 48, 16, 0.22);
    for bar in 0..48 {
        let (part, in_phrase) = (bar / 8, bar % 4);
        let (bass, notes) = if part == 2 || part == 4 { NIGHT_SECOND[in_phrase] } else { NIGHT_FIRST[in_phrase] };
        for n in notes {
            s.play(Voice::Pad, *n, bar, 0, 16, 0.17);
        }
        if part != 0 || bar % 8 >= 4 {
            for (t, steps, up) in [(0, 5, 0), (6, 2, 0), (10, 3, 12), (14, 2, 0)] {
                if part != 3 || t == 0 {
                    s.play(Voice::Sub, bass + up, bar, t, steps, if t == 0 { 0.5 } else { 0.36 });
                }
            }
        }
        if part != 3 {
            s.hit(&d.soft_kick, bar, 0, 0.62);
            if bar % 2 == 1 {
                s.hit(&d.soft_kick, bar, 7, 0.4);
            }
            s.hit(&d.soft_kick, bar, 10, 0.46);
            if part > 0 {
                s.hit(&d.snare, bar, 8, 0.25);
            }
            for t in (0..16).step_by(2) {
                s.hit(&d.hat, bar, t, if t % 4 == 2 { 0.10 } else { 0.05 });
            }
            if bar % 4 == 3 {
                s.hit(&d.open_hat, bar, 14, 0.10);
                s.hit(&d.rim, bar, 13, 0.12);
            }
        } else {
            for t in [3, 6, 11] {
                s.hit(&d.rim, bar, t, 0.08);
            }
        }
        // Short chord echoes between the beats.
        if part == 1 || part >= 4 {
            for (t, gain) in [(3, 0.17), (6, 0.10), (9, 0.055)] {
                for n in &notes[1..] {
                    s.play(Voice::SoftPluck, n + 12, bar, t, 1, gain);
                }
            }
        }
        match part {
            1 | 3 => s.line(Voice::Bell, NIGHT_BELLS[in_phrase], bar, 0.19, 0),
            2 | 4 => s.line(Voice::Bell, NIGHT_ANSWER[in_phrase], bar, 0.18, 0),
            5 => {
                s.line(Voice::Bell, NIGHT_BELLS[in_phrase], bar, 0.18, 0);
                for (t, pitch, _) in NIGHT_BELLS[in_phrase] {
                    s.play(Voice::Box, pitch + 12, bar, *t, 2, 0.08);
                }
            }
            _ if in_phrase == 3 => s.play(Voice::Bell, 71, bar, 8, 6, 0.14),
            _ => {}
        }
    }
    s.mastered()
}

// Bobbin Race

const BOBBIN_CHASE: [Chord; 8] = [
    (33, &[57, 60, 64, 69]),
    (33, &[57, 60, 64, 71]),
    (29, &[57, 60, 65, 69]),
    (31, &[55, 59, 62, 67]),
    (33, &[57, 60, 64, 69]),
    (36, &[55, 60, 64, 67]),
    (38, &[57, 62, 65, 69]),
    (40, &[56, 59, 64, 68]),
];

const BOBBIN_CLIMB: [Chord; 8] = [
    (38, &[57, 62, 65, 69]),
    (31, &[55, 59, 62, 65]),
    (36, &[55, 60, 64, 67]),
    (29, &[57, 60, 65, 69]),
    (35, &[57, 59, 62, 65]),
    (40, &[56, 59, 62, 64]),
    (33, &[57, 60, 64, 69]),
    (40, &[56, 59, 64, 68]),
];

const BOBBIN_A: [Line; 8] = [
    &[(0, 76, 3), (3, 76, 3), (6, 81, 4), (12, 79, 4)],
    &[(0, 76, 6), (8, 72, 4), (12, 74, 4)],
    &[(0, 77, 3), (3, 77, 3), (6, 81, 4), (12, 84, 4)],
    &[(0, 83, 6), (8, 79, 8)],
    &[(0, 84, 3), (3, 83, 3), (6, 81, 4), (12, 76, 4)],
    &[(0, 79, 6), (8, 76, 4), (12, 72, 4)],
    &[(0, 74, 4), (4, 77, 4), (8, 81, 4), (12, 77, 4)],
    &[(0, 76, 4), (4, 80, 4), (8, 83, 8)],
];

const BOBBIN_B: [Line; 8] = [
    &[(0, 81, 8), (8, 77, 4), (12, 74, 4)],
    &[(0, 79, 8), (8, 74, 8)],
    &[(0, 79, 8), (8, 76, 4), (12, 72, 4)],
    &[(0, 77, 8), (8, 72, 8)],
    &[(0, 77, 8), (8, 74, 4), (12, 71, 4)],
    &[(0, 76, 8), (8, 80, 8)],
    &[(0, 81, 12), (12, 83, 4)],
    &[(0, 83, 8), (8, 80, 4), (12, 76, 4)],
];

/// A minor, 150 beats each minute, 80 bars.
fn bobbin_race(d: &Drums) -> Vec<f32> {
    const SHAPES: [[usize; 8]; 2] = [[0, 1, 2, 3, 2, 1, 3, 2], [0, 2, 1, 3, 0, 3, 2, 1]];
    let mut s = Score::new(150.0, 80, 16, 0.0);
    for bar in 0..80 {
        let (part, in_part) = (bar / 8, bar % 8);
        let is_climb = part == 3 || part == 4 || part == 8;
        let is_break = part == 5;
        let is_intro = part == 0;
        let (bass, notes) = if is_climb { BOBBIN_CLIMB[in_part] } else { BOBBIN_CHASE[in_part] };
        for t in 0..16 {
            let pick = SHAPES[is_climb as usize][t % 8];
            let octave = if t >= 8 && !is_break { 12 } else { 0 };
            s.play(Voice::Pulse, notes[pick] + octave, bar, t, 1, if t % 4 == 0 { 0.27 } else { 0.18 });
        }
        if is_break {
            s.play(Voice::Sub, bass, bar, 0, 14, 0.42);
            for n in &notes[..3] {
                s.play(Voice::Pad, *n, bar, 0, 16, 0.15);
            }
            if in_part >= 4 {
                // The snare rolls faster until the theme returns.
                for t in (0..16).step_by([4, 4, 2, 1][in_part - 4]) {
                    s.hit(&d.snare, bar, t, 0.06 + 0.02 * (in_part - 4) as f32 + 0.004 * t as f32);
                }
            }
        } else {
            for t in (0..16).step_by(2) {
                if !is_intro || in_part >= 4 {
                    s.play(Voice::Sub, bass + if t % 8 == 6 { 12 } else { 0 }, bar, t, 2, if t % 4 == 0 { 0.4 } else { 0.3 });
                }
            }
            for t in [0, 4, 8, 12] {
                s.hit(&d.kick, bar, t, 0.5);
            }
            for t in [2, 6, 10, 14] {
                s.hit(if is_intro { &d.hat } else { &d.open_hat }, bar, t, 0.11);
            }
            if !is_intro {
                for t in [4, 12] {
                    s.hit(&d.snare, bar, t, 0.25);
                }
                for t in [3, 7, 11, 15] {
                    s.hit(&d.needle, bar, t, 0.10);
                }
            }
            if in_part == 7 {
                for t in 12..16 {
                    s.hit(if t < 14 { &d.tom_high } else { &d.tom_low }, bar, t, 0.26);
                }
            }
        }
        let (a, b) = (BOBBIN_A[in_part], BOBBIN_B[in_part]);
        match part {
            1 | 2 | 6 | 7 => s.line(Voice::Lead, a, bar, 0.30, 0),
            3 | 4 | 8 => s.line(Voice::Lead, b, bar, 0.30, 0),
            5 => s.line(Voice::Bell, b, bar, 0.12, 0),
            _ => {}
        }
        if part == 2 || part == 7 {
            s.line(Voice::Lead, a, bar, 0.13, -12);
        }
        if part == 4 || part == 8 {
            s.line(Voice::Box, b, bar, 0.13, 12);
        }
    }
    s.mastered()
}

// Sunday Quilt

const QUILT_HOME: [Chord; 8] = [
    (41, &[57, 60, 64]),
    (38, &[57, 60, 65]),
    (43, &[58, 62, 65]),
    (36, &[58, 60, 64]),
    (45, &[55, 60, 64]),
    (38, &[57, 60, 66]),
    (43, &[58, 62, 65]),
    (36, &[58, 60, 64]),
];

const QUILT_AWAY: [Chord; 8] = [
    (46, &[58, 62, 65]),
    (46, &[57, 62, 65]),
    (45, &[57, 60, 64]),
    (38, &[57, 60, 65]),
    (43, &[58, 62, 65]),
    (43, &[55, 59, 65]),
    (36, &[58, 60, 65]),
    (36, &[58, 60, 64]),
];

const QUILT_A: [Line; 8] = [
    &[(0, 81, 4), (4, 84, 4), (8, 88, 4)],
    &[(0, 86, 8), (8, 84, 4)],
    &[(0, 82, 4), (4, 86, 4), (8, 89, 4)],
    &[(0, 88, 10)],
    &[(0, 84, 4), (4, 88, 4), (8, 91, 4)],
    &[(0, 90, 6), (6, 86, 6)],
    &[(0, 86, 4), (4, 82, 4), (8, 79, 4)],
    &[(0, 76, 4), (4, 79, 4), (8, 82, 4)],
];

const QUILT_B: [Line; 8] = [
    &[(0, 89, 8), (8, 86, 4)],
    &[(0, 81, 4), (4, 82, 2), (6, 86, 6)],
    &[(0, 88, 8), (8, 84, 4)],
    &[(0, 77, 4), (4, 81, 2), (6, 84, 6)],
    &[(0, 86, 6), (6, 82, 6)],
    &[(0, 83, 6), (6, 86, 6)],
    &[(0, 89, 8), (8, 86, 4)],
    &[(0, 88, 4), (4, 84, 4), (8, 79, 4)],
];

/// F major, a waltz at 104 beats each minute, 72 bars.
fn sunday_quilt(d: &Drums) -> Vec<f32> {
    let mut s = Score::new(104.0, 72, 12, 0.08);
    for bar in 0..72 {
        let (part, in_part) = (bar / 8, bar % 8);
        let is_away = part == 3 || part == 4 || part == 7;
        let is_thin = part == 0 || part == 5;
        let (bass, notes) = if is_away { QUILT_AWAY[in_part] } else { QUILT_HOME[in_part] };
        s.play(Voice::Sub, bass, bar, 0, 6, if is_thin { 0.26 } else { 0.4 });
        if part >= 2 && in_part % 2 == 1 && !is_thin {
            s.play(Voice::Sub, bass + 7, bar, 8, 3, 0.22);
        }
        if is_thin {
            // A slow broken chord replaces the waltz strum.
            for (k, pick) in [0, 1, 2, 1, 2, 1].into_iter().enumerate() {
                s.play(Voice::SoftPluck, notes[pick] + if k == 2 { 12 } else { 0 }, bar, k * 2, 2, 0.2);
            }
        } else {
            for t in [4, 8] {
                for (k, n) in notes.iter().enumerate() {
                    s.play(Voice::SoftPluck, *n, bar, t, 2, 0.2 - 0.03 * k as f32);
                }
            }
        }
        if part >= 1 && part != 5 {
            s.hit(&d.soft_kick, bar, 0, 0.28);
            for t in [4, 8] {
                s.hit(&d.brush, bar, t, 0.10);
            }
            if in_part % 4 == 3 {
                s.hit(&d.brush, bar, 10, 0.07);
            }
        }
        if is_away || part == 8 {
            for n in notes {
                s.play(Voice::Pad, *n, bar, 0, 12, 0.10);
            }
        }
        let (a, b) = (QUILT_A[in_part], QUILT_B[in_part]);
        match part {
            1 | 2 | 6 => s.line(Voice::Box, a, bar, 0.30, 0),
            3 | 4 | 7 => s.line(Voice::Box, b, bar, 0.30, 0),
            5 => s.line(Voice::Bell, a, bar, 0.15, -12),
            8 => {
                s.line(Voice::Box, a, bar, 0.28, 0);
                s.line(Voice::Pluck, a, bar, 0.18, -12);
            }
            _ if in_part >= 6 => s.play(Voice::Box, if in_part == 6 { 77 } else { 79 }, bar, 8, 4, 0.2),
            _ => {}
        }
        if part == 2 || part == 4 {
            s.line_if(Voice::Pluck, if part == 2 { a } else { b }, bar, 0.16, -12, |step| step == 0);
        }
    }
    s.mastered()
}
