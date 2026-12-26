//! The desktop version of the game for macOS, Windows, and Linux.

pub mod art;
pub mod effects;
pub mod look;
#[cfg(target_os = "macos")]
pub mod mac;
pub mod renderer;
pub mod screen;
pub mod session;
pub mod settings;
pub mod ui;
pub mod window;

/// The name of the game. Change it here, and the window, the menus, and the title change too.
pub const NAME: &str = "Loose Threads";
/// The two lines of the title in the menu.
pub const TITLE: [&str; 2] = ["Loose", "Threads"];
