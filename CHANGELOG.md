# Changelog

This file lists the important changes to Loose Threads. The newest version is at the top.

## [Unreleased]

## [0.2.0] - 2026-12-29

### Added

- The game looks for a new version when it starts. You can update it with one click, or skip the version.
- Windows has a normal installer. It puts the game in the Start menu, and it can also remove the game.

### Changed

- The Mac game comes in a disk image. Drag the game to the Applications folder.
- The Linux game is one AppImage file. You do not extract it.
- Loose Threads is now open source with the MIT license.

## [0.1.0] - 2026-12-28

### Changed

- The game now uses Rust. One program supports macOS, Windows, and Linux.
- The settings of the Mac app are in `~/Library/Application Support/Loose Threads`. The app has no sandbox.
- The icon has no empty border on Windows and Linux.
- The fonts are Rokkitt and Nunito Sans.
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
- Programs for Windows and Linux. Each has one file for Intel and AMD processors, and one file for ARM processors.
- A Quit button in the menu, and the key F11 for full screen.

[Unreleased]: https://github.com/crayonrebellion/loose-threads/compare/v0.2.0...main
[0.2.0]: https://github.com/crayonrebellion/loose-threads/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/crayonrebellion/loose-threads/releases/tag/v0.1.0
