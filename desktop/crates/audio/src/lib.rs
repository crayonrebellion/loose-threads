//! The sounds and the songs of Loose Threads.
//!
//! The game calculates all of them from formulas and note tables, so it has no audio files.

mod player;
mod songs;
mod synth;

pub use player::Audio;
pub use songs::Track;
pub use synth::{Effect, RATE};
