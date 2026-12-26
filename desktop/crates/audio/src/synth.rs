//! The sound formulas: plucked strings, filtered noise, and soft drums.

use loose_rules::Random;
use std::f64::consts::TAU;

/// The number of samples in one second.
pub const RATE: f64 = 44100.0;

/// The short sounds of the game.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Effect {
    Snap,
    PickMe,
    PickRivals,
    PickEveryone,
    Rip,
    Fall,
    Hem,
    Start,
    Point,
    Victory,
    Tap,
    Lamp,
}

impl Effect {
    pub const ALL: [Effect; 12] = [
        Effect::Snap,
        Effect::PickMe,
        Effect::PickRivals,
        Effect::PickEveryone,
        Effect::Rip,
        Effect::Fall,
        Effect::Hem,
        Effect::Start,
        Effect::Point,
        Effect::Victory,
        Effect::Tap,
        Effect::Lamp,
    ];

    /// The name of the audio file in the web version.
    pub fn file_name(self) -> &'static str {
        ["snap", "pickMe", "pickRivals", "pickEveryone", "rip", "fall", "hem", "start", "point", "victory", "tap", "lamp"][self as usize]
    }

    pub fn render(self) -> Vec<f32> {
        match self {
            Effect::Snap => {
                // A tight thread breaks: a sharp crack, a falling twang, and a soft thump.
                let mut out = silence(0.75);
                mix(&mut out, &noise(0.07, 1800.0, 9000.0, 60.0), 0.0, 0.9);
                mix(&mut out, &sweep(0.6, 620.0, 70.0, 7.0), 0.008, 0.42);
                mix(&mut out, &sweep(0.3, 150.0, 42.0, 14.0), 0.0, 0.9);
                mix(&mut out, &noise(0.4, 300.0, 2200.0, 12.0), 0.02, 0.3);
                limit(out)
            }
            Effect::PickMe => arpeggio(&[76, 81, 88], 0.05, 0.996),
            Effect::PickRivals => arpeggio(&[69, 64, 57], 0.06, 0.992),
            Effect::PickEveryone => arpeggio(&[64, 71, 76, 80], 0.018, 0.997),
            Effect::Rip => {
                // Stitches open one after the other, at an increasing rate.
                let mut out = silence(0.85);
                let (mut t, mut gap, mut high) = (0.0, 0.055, 2200.0);
                while t < 0.62 {
                    mix(&mut out, &noise(0.035, 700.0, high, 90.0), t, 0.75);
                    t += gap;
                    gap *= 0.93;
                    high *= 1.07;
                }
                mix(&mut out, &noise(0.5, 1500.0, 7000.0, 7.0), 0.12, 0.2);
                limit(out)
            }
            Effect::Fall => {
                let mut out = silence(0.22);
                mix(&mut out, &knock(1450.0, 55.0), 0.0, 0.5);
                mix(&mut out, &knock(1720.0, 75.0), 0.07, 0.24);
                out
            }
            Effect::Hem => {
                let mut out = silence(0.4);
                mix(&mut out, &sweep(0.35, 320.0, 980.0, 9.0), 0.0, 0.3);
                mix(&mut out, &noise(0.3, 900.0, 4200.0, 12.0), 0.0, 0.25);
                out
            }
            Effect::Start => arpeggio(&[57, 64, 69, 76], 0.075, 0.997),
            Effect::Point => knock(990.0, 26.0).iter().map(|x| x * 0.45).collect(),
            Effect::Victory => {
                let mut out = silence(3.2);
                let tune = [(0.0, 69), (0.16, 73), (0.32, 76), (0.48, 81), (0.80, 78), (0.96, 81), (1.12, 85), (1.12, 76), (1.12, 69), (1.12, 57)];
                for (t, note) in tune {
                    mix(&mut out, &pluck(frequency(note), 2.0, 0.998), t, 0.5);
                }
                limit(out)
            }
            Effect::Tap => knock(720.0, 80.0).iter().map(|x| x * 0.5).collect(),
            Effect::Lamp => {
                let mut out = silence(0.6);
                mix(&mut out, &knock(2100.0, 120.0), 0.0, 0.5);
                mix(&mut out, &sweep(0.5, 260.0, 58.0, 6.0), 0.03, 0.5);
                out
            }
        }
    }
}

// The parts that all sounds and songs use

pub fn frequency(midi: i32) -> f64 {
    440.0 * 2f64.powf((midi - 69) as f64 / 12.0)
}

fn count(seconds: f64) -> usize {
    (seconds * RATE) as usize
}

pub fn silence(seconds: f64) -> Vec<f32> {
    vec![0.0; count(seconds)]
}

/// Adds a sound at a time. The end of the output removes the remaining part of the sound.
pub fn mix(out: &mut [f32], sound: &[f32], at: f64, gain: f32) {
    for (place, x) in out[count(at)..].iter_mut().zip(sound) {
        *place += x * gain;
    }
}

fn limit(x: Vec<f32>) -> Vec<f32> {
    x.iter().map(|x| (x * 1.1).tanh() * 0.9).collect()
}

/// A plucked string: a burst of noise repeats in a short delay line and loses its high tones.
pub fn pluck(frequency: f64, seconds: f64, damping: f32) -> Vec<f32> {
    let mut random = Random::new((frequency * 100.0) as u64);
    let period = RATE / frequency - 0.5;
    let size = period as usize;
    let fraction = (period - size as f64) as f32;
    let mut line: Vec<f32> = (0..size + 1).map(|_| random.between(-1.0..=1.0)).collect();
    for _ in 0..2 {
        for i in 1..line.len() {
            line[i] = (line[i] + line[i - 1]) / 2.0;
        }
    }
    let count = count(seconds);
    let (mut index, mut previous) = (0, 0.0);
    (0..count)
        .map(|n| {
            let following = (index + 1) % line.len();
            let value = line[index] * fraction + line[following] * (1.0 - fraction);
            line[index] = (value + previous) / 2.0 * damping;
            previous = value;
            index = following;
            value * ((count - n) as f32 / 1200.0).min(1.0)
        })
        .collect()
}

fn arpeggio(notes: &[i32], gap: f64, damping: f32) -> Vec<f32> {
    let mut out = silence(0.8 + gap * notes.len() as f64);
    for (i, note) in notes.iter().enumerate() {
        mix(&mut out, &pluck(frequency(*note), 0.8, damping), gap * i as f64, 0.62);
    }
    limit(out)
}

pub fn sweep(seconds: f64, from: f64, to: f64, decay: f64) -> Vec<f32> {
    let mut phase = 0.0f64;
    (0..count(seconds))
        .map(|n| {
            let t = n as f64 / RATE;
            phase += (to + (from - to) * (-t * decay).exp()) / RATE * TAU;
            (phase.sin() * (-t * decay * 0.7).exp() * ((seconds - t) * 80.0).min(1.0)) as f32
        })
        .collect()
}

pub fn knock(frequency: f64, decay: f64) -> Vec<f32> {
    (0..count(6.0 / decay))
        .map(|n| {
            let t = n as f64 / RATE;
            (((t * frequency * TAU).sin() + 0.4 * (t * frequency * 2.76 * TAU).sin()) * (-t * decay).exp()) as f32
        })
        .collect()
}

pub fn noise(seconds: f64, low: f64, high: f64, decay: f64) -> Vec<f32> {
    let mut random = Random::new((low + high) as u64);
    let part = |frequency: f64| (1.0 - (-TAU * frequency / RATE).exp()) as f32;
    let (a, b) = (part(high), part(low));
    let (mut top, mut bottom) = (0.0f32, 0.0f32);
    (0..count(seconds))
        .map(|n| {
            top += a * (random.between(-1.0..=1.0) - top);
            bottom += b * (top - bottom);
            (top - bottom) * (-(n as f64) / RATE * decay).exp() as f32 * 1.6
        })
        .collect()
}
