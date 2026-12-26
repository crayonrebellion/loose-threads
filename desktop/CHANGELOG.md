# Changelog

This file lists all important changes to Loose Threads.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed

- The game now uses Rust. One program supports macOS, Windows, and Linux.
- The fonts are Rokkitt and Nunito Sans, as in the browser version.
- The game does not read the settings of the earlier app in Swift.

### Fixed

- The game leaves full screen before it quits, and it stops the graphics and the audio first.
- The game does not crash when you close its window.
- The game does not wait for a slow graphics processor, and it draws nothing while its window is hidden.

### Added

- Matches for two to six players on one keyboard, with people and bots.
- Plain mode, and Fancy mode with 16 buttons that have special effects.
- Three match lengths: 10, 20, and 30 points.
- Three bot levels: Easy, Medium, and Hard.
- Player names and keys that you can change.
- Four original songs and an option to stop the music.
- Support for the macOS Game Mode.
- Programs for Windows and Linux.
- A Quit button in the menu, and the key F11 for full screen.

[Unreleased]: https://github.com/vucetica/loose-threads/commits/main
