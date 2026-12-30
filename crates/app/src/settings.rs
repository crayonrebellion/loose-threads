//! The settings of the player. The game keeps them in one JSON file.

use crate::NAME;
use loose_audio::Track;
use loose_rules::Level;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;
use winit::keyboard::{Key as Meaning, KeyCode};

/// A key of the keyboard. The place of the key is important, and the label shows it to the player.
#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Key {
    pub code: KeyCode,
    pub label: String,
}

impl Key {
    pub fn new(code: KeyCode, meaning: &Meaning) -> Self {
        let is_mac = cfg!(target_os = "macos");
        let label = match (code, meaning) {
            (KeyCode::ArrowLeft, _) => "Left arrow".into(),
            (KeyCode::ArrowRight, _) => "Right arrow".into(),
            (KeyCode::ArrowUp, _) => "Up arrow".into(),
            (KeyCode::ArrowDown, _) => "Down arrow".into(),
            (KeyCode::ShiftLeft, _) => "L Shift".into(),
            (KeyCode::ShiftRight, _) => "R Shift".into(),
            (KeyCode::ControlLeft, _) => "L Ctrl".into(),
            (KeyCode::ControlRight, _) => "R Ctrl".into(),
            (KeyCode::AltLeft, _) => if is_mac { "L Option" } else { "L Alt" }.into(),
            (KeyCode::AltRight, _) => if is_mac { "R Option" } else { "R Alt" }.into(),
            (_, Meaning::Character(text)) if text.chars().all(|c| !c.is_control() && !c.is_whitespace()) => text.to_uppercase(),
            (other, _) => format!("{other:?}").trim_start_matches("Key").trim_start_matches("Digit").into(),
        };
        Self { code, label }
    }

    fn letter(code: KeyCode, label: &str) -> Self {
        Self { code, label: label.into() }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
pub enum Role {
    Off,
    Person,
    Bot,
}

impl Role {
    pub const ALL: [Role; 3] = [Role::Off, Role::Person, Role::Bot];

    pub fn title(self) -> &'static str {
        ["Off", "Person", "Bot"][self as usize]
    }
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
pub struct Seat {
    pub role: Role,
    pub left: Key,
    pub right: Key,
    /// The name that the player typed. Without it, the game shows the name of the dye.
    pub name: Option<String>,
}

impl Seat {
    pub const NAME_LIMIT: usize = 12;

    /// Removes line breaks and outer spaces, and limits the length. Returns `None` for an empty name.
    pub fn clean(text: &str) -> Option<String> {
        let line: String = text.trim().chars().map(|c| if c.is_control() { ' ' } else { c }).take(Self::NAME_LIMIT).collect();
        Some(line.trim().to_string()).filter(|name| !name.is_empty())
    }
}

/// The number of points that a player needs to win.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Serialize, Deserialize)]
pub enum Length {
    Short = 10,
    Standard = 20,
    Long = 30,
}

impl Length {
    pub const ALL: [Length; 3] = [Length::Short, Length::Standard, Length::Long];

    pub fn title(self) -> String {
        format!("{self:?}")
    }
}

/// The size of the window in points, and its place on the screens in pixels.
#[derive(Clone, Copy, PartialEq, Debug, Serialize, Deserialize)]
pub struct Place {
    pub size: (f64, f64),
    pub corner: Option<(i32, i32)>,
}

#[derive(Clone, PartialEq, Debug, Serialize, Deserialize)]
#[serde(default)]
pub struct Settings {
    pub seats: [Seat; 6],
    pub is_fancy: bool,
    pub length: Length,
    #[serde(with = "level")]
    pub bot_level: Level,
    #[serde(with = "track")]
    pub track: Track,
    pub music_on: bool,
    pub sound_on: bool,
    pub window: Option<Place>,
    /// The players do not want this new version of the game.
    pub skipped_version: Option<String>,
}

impl Default for Settings {
    fn default() -> Self {
        use KeyCode::*;
        let seat = |role, left: (KeyCode, &str), right: (KeyCode, &str)| Seat { role, left: Key::letter(left.0, left.1), right: Key::letter(right.0, right.1), name: None };
        Self {
            seats: [
                seat(Role::Person, (ArrowLeft, "Left arrow"), (ArrowRight, "Right arrow")),
                seat(Role::Bot, (KeyA, "A"), (KeyS, "S")),
                seat(Role::Bot, (KeyK, "K"), (KeyL, "L")),
                seat(Role::Off, (KeyV, "V"), (KeyB, "B")),
                seat(Role::Off, (Digit1, "1"), (KeyQ, "Q")),
                seat(Role::Off, (Digit9, "9"), (Digit0, "0")),
            ],
            is_fancy: true,
            length: Length::Standard,
            bot_level: Level::Medium,
            track: Track::Treadle,
            music_on: true,
            sound_on: true,
            window: None,
            skipped_version: None,
        }
    }
}

/// Writes the level as a word. The rules have no connection to the settings file.
mod level {
    use super::*;
    use serde::{Deserializer, Serializer};

    pub fn serialize<S: Serializer>(level: &Level, to: S) -> Result<S::Ok, S::Error> {
        to.serialize_str(&format!("{level:?}"))
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(from: D) -> Result<Level, D::Error> {
        let text = String::deserialize(from)?;
        Ok(Level::ALL.into_iter().find(|l| format!("{l:?}") == text).unwrap_or(Level::Medium))
    }
}

mod track {
    use super::*;
    use serde::{Deserializer, Serializer};

    pub fn serialize<S: Serializer>(track: &Track, to: S) -> Result<S::Ok, S::Error> {
        to.serialize_str(track.id())
    }

    pub fn deserialize<'de, D: Deserializer<'de>>(from: D) -> Result<Track, D::Error> {
        Ok(Track::from_id(&String::deserialize(from)?).unwrap_or(Track::Treadle))
    }
}

/// The file with the settings. The tests use a store without a file.
#[derive(Clone, Default, Debug)]
pub struct Store {
    pub file: Option<PathBuf>,
}

impl Store {
    pub fn usual() -> Self {
        Self { file: Some(folder().join("settings.json")) }
    }

    /// Reads the settings. The game starts with the usual settings when the file is absent or damaged.
    pub fn load(&self) -> Settings {
        let data = self.file.as_ref().and_then(|file| fs::read(file).ok());
        data.and_then(|data| serde_json::from_slice(&data).ok()).unwrap_or_default()
    }

    /// Writes the settings. A new file replaces the old file in one step, so a crash cannot damage the settings.
    pub fn save(&self, settings: &Settings) {
        let Some(file) = &self.file else { return };
        let draft = file.with_extension("new");
        let Ok(data) = serde_json::to_vec_pretty(settings) else { return };
        let _ = file.parent().map(fs::create_dir_all);
        if fs::write(&draft, data).is_ok() {
            let _ = fs::rename(draft, file);
        }
    }
}

/// The folder of the game for the present user. A version for development has a separate folder.
pub fn folder() -> PathBuf {
    let variable = |name: &str| std::env::var_os(name).filter(|v| !v.is_empty()).map(PathBuf::from);
    let home = variable("HOME").or_else(|| variable("USERPROFILE")).unwrap_or_else(|| ".".into());
    let base = if cfg!(target_os = "macos") {
        home.join("Library/Application Support")
    } else if cfg!(windows) {
        variable("APPDATA").unwrap_or_else(|| home.join("AppData/Roaming"))
    } else {
        variable("XDG_CONFIG_HOME").unwrap_or_else(|| home.join(".config"))
    };
    base.join(if cfg!(debug_assertions) { format!("{NAME} Debug") } else { NAME.into() })
}
