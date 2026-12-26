use crate::look::Rgb;
use loose_rules::{Random, Segment, Vec2, heading};
use std::f32::consts::TAU;

/// A short loose piece of thread that flies away.
pub struct Lint {
    pub position: Vec2,
    pub velocity: Vec2,
    pub angle: f32,
    pub spin: f32,
    pub length: f32,
    pub radius: f32,
    pub color: Rgb,
    pub life: f32,
    pub age: f32,
}

pub struct Ring {
    pub position: Vec2,
    pub color: Rgb,
    pub reach: f32,
    pub life: f32,
    pub age: f32,
}

pub struct Tear {
    pub position: Vec2,
    pub radius: f32,
    pub seed: f32,
    pub age: f32,
}

/// Threads that a button removed. They go up and become thin.
pub struct Loose {
    pub segments: Vec<Segment>,
    pub age: f32,
}

impl Loose {
    pub const LIFE: f32 = 0.7;
}

/// Short visual effects: lint, rings, tears, loose threads, and a camera shake.
pub struct Effects {
    pub lint: Vec<Lint>,
    pub rings: Vec<Ring>,
    pub tears: Vec<Tear>,
    pub loose: Vec<Loose>,
    pub trauma: f32,
    random: Random,
}

impl Default for Effects {
    fn default() -> Self {
        Self { lint: vec![], rings: vec![], tears: vec![], loose: vec![], trauma: 0.0, random: Random::from_system() }
    }
}

impl Effects {
    pub fn update(&mut self, dt: f32) {
        self.lint.retain_mut(|l| {
            l.age += dt;
            l.position += l.velocity * dt;
            l.velocity *= (-3.2 * dt).exp();
            l.angle += l.spin * dt;
            l.age < l.life
        });
        self.rings.retain_mut(|r| {
            r.age += dt;
            r.age < r.life
        });
        self.loose.retain_mut(|l| {
            l.age += dt;
            l.age < Loose::LIFE
        });
        self.tears.iter_mut().for_each(|t| t.age += dt);
        self.trauma = (self.trauma - dt * 1.7).max(0.0);
    }

    pub fn ring(&mut self, position: Vec2, color: Rgb, reach: f32, life: f32) {
        self.rings.push(Ring { position, color, reach, life, age: 0.0 });
    }

    pub fn burst(&mut self, position: Vec2, color: Rgb, count: usize, force: f32) {
        let random = &mut self.random;
        for _ in 0..count {
            let angle = random.between(0.0..=TAU);
            self.lint.push(Lint {
                position,
                velocity: heading(angle) * force * random.between(0.15..=1.0),
                angle,
                spin: random.between(-9.0..=9.0),
                length: random.between(3.0..=15.0),
                radius: random.between(0.9..=2.1),
                color: if random.between(0.0..=1.0) < 0.25 { [0.93, 0.94, 0.97] } else { color },
                life: random.between(0.5..=1.35),
                age: 0.0,
            });
        }
    }

    pub fn snap(&mut self, position: Vec2, color: Rgb) {
        self.burst(position, color, 70, 620.0);
        self.ring(position, color, 130.0, 0.5);
        self.tears.push(Tear { position, radius: 27.0, seed: self.random.between(0.0..=1.0), age: 0.0 });
        self.trauma = (self.trauma + 0.6).min(1.0);
    }

    pub fn rip(&mut self, segments: Vec<Segment>, color: impl Fn(usize) -> Rgb) {
        for s in &segments {
            if self.random.between(0.0..=1.0) < 0.35 && self.lint.len() < 900 {
                self.burst((s.a + s.b) / 2.0, color(s.owner), 1, 130.0);
            }
        }
        self.loose.push(Loose { segments, age: 0.0 });
        self.trauma = (self.trauma + 0.25).min(1.0);
    }
}
