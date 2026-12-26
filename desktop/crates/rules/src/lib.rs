//! The rules of Loose Threads, without a user interface.
//!
//! [`Round`] runs one round at 120 steps each second. [`Match`] counts the points. [`Bot`] steers the bots.
//! [`Notion`] lists the buttons. The browser game has the same rules in `web/src/rules`.

mod bot;
mod notion;
mod random;
mod round;
mod score;

pub use bot::{Bot, Level};
pub use glam::Vec2;
pub use notion::{Audience, EffectKind, Notion};
pub use random::Random;
pub use round::{Button, Effect, Event, Needle, Round, Rules, Segment};
pub use score::Match;

/// Returns the distance from a point to the line segment a-b.
pub fn distance_to_segment(p: Vec2, a: Vec2, b: Vec2) -> f32 {
    let ab = b - a;
    let length_squared = ab.length_squared();
    if length_squared <= 1e-6 {
        return p.distance(a);
    }
    let t = ((p - a).dot(ab) / length_squared).clamp(0.0, 1.0);
    p.distance(a + ab * t)
}

/// The direction of an angle, as a vector with the length 1.
pub fn heading(angle: f32) -> Vec2 {
    Vec2::new(angle.cos(), angle.sin())
}
