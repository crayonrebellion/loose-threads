# Loose Threads

Loose Threads is a game for up to six players on one keyboard. Each player steers a needle that sews a thread into denim. A needle snaps when it hits a thread or the hem. The last needle wins the round.

The game belongs to the same genre as "Achtung, die Kurve!". The name, the art, the sounds, and the code are original.

## Play

1. Select **Person** or **Bot** for each player. Click a name to change it.
2. Press Space two times to start.
3. Press your left key and your right key to steer. The needle moves by itself.
4. Do not touch a thread or the hem. When a needle snaps, each needle that remains gets one point.

The folder [docs](docs/README.md) shows all options: the keys, the points, the two modes, and the 16 buttons with special effects.

## Requirements

- macOS 14 or later on a Mac with Apple silicon, Windows 10 or later, or 64-bit Linux. Windows and Linux can have an Intel, AMD, or ARM processor.
- Rust from <https://rustup.rs>, only to build the game
- Docker, only to make the files for Windows and Linux on a Mac, and to run all tests

## Build

| Command | Result |
| --- | --- |
| `cargo run --release` | Starts the game |
| `cargo test --workspace` | Runs the tests on this computer |
| `./packaging/test.sh` | Runs all tests for macOS, Linux, and Windows on a Mac |
| `./packaging/macos/build.sh` | Makes the signed app for this Mac in the folder `dist` |
| `./packaging/macos/build.sh --notarize` | Apple also checks the app. It also makes a disk image for other Macs. |
| `./packaging/build.sh` | Makes the Windows installer and the AppImage files for Linux in the folder `dist` |
| `python3 packaging/licenses.py` | Makes the page with the licenses again after a change of the libraries |

The page [4. Build and share the game](docs/4-Build-and-Share.md) shows all the details.

## Files

| Folder | Contents |
| --- | --- |
| `crates/app` | The game: the window, the menus, the pictures, and the settings |
| `crates/rules` | The rules of the game: needles, threads, buttons, scores, and bots |
| `crates/audio` | The sounds and the songs |
| `docs` | Instructions for players and for the person who makes the game |
| `packaging` | Scripts and files for each system: `macos`, `windows`, and `linux`. The folder `art` has the pictures of the installation. The file `game.sh` has the name of the game. |
| `scripts` | The scripts for the Git account and for the secrets of a release on GitHub |
| `dist` | The files for the players, after a build. Git ignores this folder. |

[CHANGELOG.md](CHANGELOG.md) lists the changes of each version.

## License

Loose Threads has the [MIT license](LICENSE). The fonts have the SIL Open Font License, and its text is in `crates/app/fonts`. The file `packaging/licenses.html` has the licenses of the libraries.
