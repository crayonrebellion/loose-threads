# Loose Threads

Loose Threads is a game for up to six players on one computer. It runs on macOS, Windows, and Linux. Each player steers a needle that sews a thread into denim. A needle snaps when it hits a thread or the hem. The last needle wins the round.

The game belongs to the same genre as "Achtung, die Kurve!". The name, the art, the sounds, and the code are original.

## Build and play

Install Rust from <https://rustup.rs>. Run all commands on this page in the root folder of the repo.

```bash
cargo run --release
```

On Linux, install the package `libasound2-dev` (Debian, Ubuntu) or `alsa-lib-devel` (Fedora) first.

On a Mac with Apple silicon, this command makes the signed app with an icon and the App Sandbox. It writes `Loose Threads 1.0.app` to the folder `dist`.

```bash
./packaging/macos/build.sh
```

With `--notarize`, Apple also checks the app, and the script makes a zip file for other Macs. This needs the saved sign-in for `notarytool` with the name `glimmerdeep`.

## What a computer needs

| System | Version | Graphics |
| --- | --- | --- |
| macOS | 14 or later, Apple silicon | Metal |
| Windows | 10 or later, 64-bit | DirectX 12 or Vulkan |
| Linux | X11 or Wayland, ALSA, 64-bit | Vulkan or OpenGL |

## Rules

- Each player has one key to turn left and one key to turn right.
- A needle skips a stitch at random intervals. Other needles can go through that gap.
- When a needle snaps, each needle that remains gets one point.
- The target is 10 points in a Short match, 20 in a Standard match, and 30 in a Long match. The winner also needs a lead of 2 points.
- Fancy mode adds buttons with special effects. Plain mode has no buttons.
- Bots have three levels: Easy, Medium, and Hard. The level applies to all bots in the match.

## Music

The game has four original songs: Treadle, Night Shift, Bobbin Race, and Sunday Quilt. Each song is longer than two minutes. Click **Music** in the menu to select a song or to stop the music.

## Keys

| Key | Action |
| --- | --- |
| Space | Start, pause, or continue |
| P | Pause or continue |
| Esc | Pause, or go to the menu |
| F11 | Full screen |
| Control + Command + F | Full screen on a Mac |

Click a key in the menu to change it. Click a player name to change it, and then press Return.

## Settings

The game saves its settings in the file `settings.json`. If the game stops because of a problem, it writes the reason to `last-problem.txt` in the same folder.

| System | Folder |
| --- | --- |
| macOS app | `~/Library/Containers/us.vucetic.loosethreads/Data/Library/Application Support/Loose Threads` |
| Windows | `%APPDATA%\Loose Threads` |
| Linux | `~/.config/Loose Threads` |

A debug build uses the folder name `Loose Threads Debug`.

## Game Mode

The Mac app declares support for the macOS Game Mode. In full screen, macOS decides when Game Mode starts.

To open the game in full screen and then see the status, run these commands:

```bash
open dist/"Loose Threads 1.0.app" --args --full-screen
```

```bash
xcrun gamepolicyctl game-mode status
```

## Code

| Path | Content |
| --- | --- |
| `crates/app` | The window, the graphics, the menus, and the settings |
| `crates/audio` | The sound effects and the songs, which the game calculates |
| `crates/rules` | Rules, collisions, buttons, scores, and bots |
| `packaging` | The files and scripts that make the programs for each system, and the list of licenses |
| `scripts` | Scripts for the Git account and the release secrets |
| `docs` | The public web site |

## Tests

```bash
cargo test --workspace
```

This command tests the menus and writes an image of each screen to a folder:

```bash
cargo run -p loose-threads --example snapshots -- ~/Downloads/loose-threads
```

This command opens a window on a Mac, starts a match, and quits. Replace `quit` with `close` to test the close button.

```bash
cargo run --release -p loose-threads --example exit -- quit --full-screen
```

This command runs all tests for macOS, Linux, and Windows on this Mac. Run it before each release. It needs Docker. The results are in `packaging/out/tests`.

```bash
./packaging/test.sh
```

The Windows tests use the program Wine. It is not the real Windows, so start a new version one time on a Windows computer before you share it.

## Programs for Windows and Linux

The release workflow makes these programs on GitHub. To make them on this computer, start Docker and run this command. It writes the archives to the folder `dist`.

```bash
./packaging/build.sh
```

## Libraries

After a change to the libraries, make the list of licenses again. The About window of the Mac app and the archives contain this list.

```bash
python3 packaging/licenses.py
```

## Releases

[packaging/RELEASE.md](packaging/RELEASE.md) shows how to make a release on GitHub with the files for the three systems. [CLAUDE.md](CLAUDE.md) explains the versions.
