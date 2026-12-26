use crate::{EffectKind, Needle, Random, Round, Vec2, heading};
use std::f32::consts::PI;
use std::ops::RangeInclusive;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Level {
    Easy,
    Medium,
    Hard,
}

/// The limits that make a level weaker or stronger.
#[derive(Clone, Debug)]
struct Skill {
    /// The number of simulation steps between two decisions.
    interval: u64,
    /// The distance that the bot sees ahead.
    reach: f32,
    /// The size of the random error when the bot compares two curves.
    error: f32,
    /// The probability that the bot loses attention at a decision, and the length in steps.
    lapse: f32,
    lapse_ticks: RangeInclusive<i64>,
    /// The probability that reversed controls confuse the bot.
    confusion: f32,
    /// True when the bot predicts the path of its rivals.
    predicts: bool,
}

impl Level {
    pub const ALL: [Level; 3] = [Level::Easy, Level::Medium, Level::Hard];

    fn skill(self) -> Skill {
        match self {
            Level::Easy => Skill { interval: 26, reach: 120.0, error: 60.0, lapse: 0.09, lapse_ticks: 40..=85, confusion: 0.45, predicts: false },
            Level::Medium => Skill { interval: 16, reach: 190.0, error: 34.0, lapse: 0.03, lapse_ticks: 30..=60, confusion: 0.28, predicts: false },
            Level::Hard => Skill { interval: 6, reach: 330.0, error: 14.0, lapse: 0.0, lapse_ticks: 0..=0, confusion: 0.12, predicts: true },
        }
    }
}

/// A possible curve: a turn for a limited time, and then a straight line.
#[derive(Clone, Copy)]
struct Plan {
    turn: i32,
    seconds: f32,
}

const CURVES: [Plan; 7] = [
    Plan { turn: 0, seconds: 0.0 },
    Plan { turn: -1, seconds: 0.18 },
    Plan { turn: 1, seconds: 0.18 },
    Plan { turn: -1, seconds: 0.5 },
    Plan { turn: 1, seconds: 0.5 },
    Plan { turn: -1, seconds: 9.0 },
    Plan { turn: 1, seconds: 9.0 },
];
const CORNERS: [Plan; 3] = [Plan { turn: 0, seconds: 0.0 }, Plan { turn: -1, seconds: 0.0 }, Plan { turn: 1, seconds: 0.0 }];

/// A computer player. It compares a few possible curves and follows the safest one.
#[derive(Clone, Debug)]
pub struct Bot {
    skill: Skill,
    random: Random,
    ticks: u64,
    output: i32,
    /// The steps that remain before the bot releases the key.
    hold: i32,
    /// The steps that remain while the bot does not pay attention.
    absent: i64,
}

impl Bot {
    pub fn new(level: Level, seed: u64) -> Self {
        let skill = level.skill();
        Self { ticks: seed % skill.interval, skill, random: Random::new(seed), output: 0, hold: 0, absent: 0 }
    }

    pub fn decide(&mut self, player: usize, round: &Round) -> i32 {
        self.ticks += 1;
        if self.hold > 0 {
            self.hold -= 1;
            if self.hold == 0 {
                self.output = 0;
            }
        }
        if self.absent > 0 {
            self.absent -= 1;
            return self.output;
        }
        if !self.ticks.is_multiple_of(self.skill.interval) {
            return self.output;
        }
        if self.random.between(0.0..=1.0) < self.skill.lapse {
            self.absent = self.random.whole(self.skill.lapse_ticks.clone());
            return self.output;
        }
        let n = &round.needles[player];
        let zigzag = n.has(EffectKind::Zigzag);
        // The needle turns a corner on each key press, so the bot must release the key first.
        if zigzag && self.output != 0 {
            self.output = 0;
            return 0;
        }

        let near = round.buttons.iter().map(|b| (b.position, b.position.distance(n.position))).filter(|b| b.1 < 420.0);
        let goal = near.min_by(|a, b| a.1.total_cmp(&b.1)).map(|b| b.0);

        let mut best = CURVES[0];
        let mut best_score = f32::NEG_INFINITY;
        for plan in if zigzag { &CORNERS[..] } else { &CURVES[..] } {
            let mut score = self.rate(plan, n, player, round, zigzag, goal);
            score += self.random.between(0.0..=self.skill.error);
            if plan.turn == self.output {
                score += 6.0;
            }
            if score > best_score {
                best_score = score;
                best = *plan;
            }
        }
        // Reversed controls confuse a bot some of the time, as they confuse a person.
        if n.has(EffectKind::Flipped) && self.random.between(0.0..=1.0) > self.skill.confusion {
            best.turn = -best.turn;
        }
        self.output = best.turn;
        self.hold = if zigzag || best.turn == 0 { 0 } else { ((best.seconds / Round::TICK) as i32).max(1) };
        self.output
    }

    fn rate(&self, plan: &Plan, n: &Needle, player: usize, round: &Round, zigzag: bool, goal: Option<Vec2>) -> f32 {
        const STRIDE: f32 = 6.0;
        let reach = self.skill.reach;
        let dt = STRIDE / round.speed(n);
        let (rate, r) = (round.turn_rate(n), round.radius(n));
        let (mut p, mut angle) = (n.position, n.angle);
        if zigzag {
            angle += plan.turn as f32 * PI / 2.0;
        }
        let (mut travelled, mut time, mut tight, mut nearest_goal) = (0.0f32, 0.0f32, 0.0f32, f32::INFINITY);
        while travelled < reach {
            if !zigzag && time < plan.seconds {
                angle += plan.turn as f32 * rate * dt;
            }
            p += heading(angle) * STRIDE;
            if n.has(EffectKind::Wrap) {
                p = round.wrapped(p);
            }
            travelled += STRIDE;
            time += dt;
            if round.is_blocked(p, r, player, n.travelled + travelled) {
                break;
            }
            if round.is_blocked(p, r + 9.0, player, n.travelled + travelled) {
                tight += 1.0;
            }
            if self.skill.predicts {
                for (_, rival) in round.needles.iter().enumerate().filter(|(i, rival)| *i != player && rival.alive) {
                    let ahead = rival.position + heading(rival.angle) * travelled.min(120.0);
                    if ahead.distance(p) < 26.0 {
                        tight += 3.0;
                    }
                }
            }
            if let Some(goal) = goal {
                nearest_goal = nearest_goal.min(goal.distance(p));
            }
        }
        let mut score = travelled - tight * 5.0;
        if goal.is_some() && travelled >= reach {
            score += (120.0 - nearest_goal * 0.4).max(0.0);
        }
        score
    }
}
