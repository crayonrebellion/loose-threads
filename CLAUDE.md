# Loose Threads

A game for up to 6 people on one keyboard. Players steer needles that sew threads into denim. It is a desktop app in Rust with wgpu, winit, egui, and cpal. All pictures, sounds, and songs come from code. The only asset files are the fonts and the icons.

The name, the art, the songs, and the code are original. Do not copy names, art, or sounds from a different game.

## Parts

- `crates/rules`: the rules without pictures and sound. A round runs at 120 steps in one second.
  - `round.rs` moves the needles and makes the threads. `notion.rs` has the 16 buttons.
  - `score.rs` counts the points of a match. `bot.rs` steers the bots.
- `crates/audio`: the sounds and the four songs.
- `crates/app`: the window, the menus, and the pictures.
  - `session.rs` is the state of the game: the players, the keys, and the events. It does not draw. `settings.rs` has the settings file.
  - `ui.rs` and `look.rs` draw the menus. The design size is 1280 x 860, and all sizes multiply by `scale`.
  - `renderer.rs` and `cloth.wgsl` draw the cloth and the threads. `art.rs` draws the title and the spools.
  - `window.rs` has the window and the keyboard. `mac.rs` has the code that only macOS needs.
- `docs`: the guide for the players. Page 4 explains the build and the release. Change the guide together with the game.
- `packaging`: the files for the players. `game.sh` has the name of the game, and all other scripts read it. `macos/build.sh` makes the Mac app. `build.sh` makes the programs for Windows and Linux in a container.
- `scripts`: `setup-git.sh` selects the GitHub account, and `set-secrets.sh` stores the secrets for a release.

`app` uses `audio` and `rules`. `audio` uses only the random numbers from `rules`. `rules` uses no other part. Keep these directions.

## Commands

```bash
cargo run --release
cargo test --workspace
cargo clippy --workspace --all-targets
cargo run -p loose-threads --example snapshots -- <folder>
cargo run --release -p loose-threads --example exit -- quit
cargo run -p loose-threads --example icon
python3 packaging/licenses.py
packaging/macos/build.sh [--notarize | --test]
packaging/build.sh [windows] [linux]
packaging/test.sh [macos] [linux] [windows]
```

- `snapshots` clicks through the menus without a window and writes an image of each screen. Look at the images after each change of the menus or the pictures.
- `exit` tests the exit in a real window on a Mac. The display must be on and unlocked, because the system gives no pictures without it.
- `icon` makes the small icons from `crates/app/assets/icon.png`. The script `packaging/macos/icon.swift` draws this large picture.
- `clippy` must report nothing. `packaging/test.sh` stops at each warning.
- `licenses.py` writes the licenses page again. Run it after each change of `Cargo.lock`. The game has the MIT license. Each new library needs a license from the list `allowed` in this script.
- The two `build.sh` scripts write to `dist/`, and git ignores this folder.
- `packaging/test.sh` runs all tests on this Mac for macOS, Linux, and Windows. Linux uses a container, and Windows uses Wine in a container. Both run only ARM programs, because the processor of the Mac is ARM too. The results are in `packaging/out/tests`. Run it before each release.
- `packaging/build.sh` makes Intel and ARM files for Windows and Linux. No test runs the Intel files. Wine is not the real Windows. It does not test the graphics or the sound output there.
- `.github/workflows/release.yml` makes the files on GitHub. It starts only by hand or with a tag, because the minutes on GitHub cost money. Do not add tests or other automatic starts to GitHub. The user runs `scripts/set-secrets.sh` to store the secrets.

## Keep the three games equal

Glimmerdeep, Loose Threads, and Speeders have the same folders, scripts, and documents. Only the things that belong to one game can be different. When you change one of these files, make the same change in the other two games:

- `.dockerignore`, `.gitattributes`, `.gitignore`, and `.github/workflows/release.yml`
- `packaging/Dockerfile`, `packaging/build.sh`, `packaging/test.sh`, and `packaging/licenses.py`
- `packaging/macos/build.sh`, and `packaging/macos/check-app.sh`
- `packaging/windows/Dockerfile`, `packaging/windows/run-tests.sh`, and `packaging/windows/collect-tests.py`
- `scripts/setup-git.sh` and `scripts/set-secrets.sh`

These files must be identical. The files `README.md`, `CLAUDE.md`, `CHANGELOG.md`, and the page about the build have the same sections in the same order.

Update the libraries of the three games at the same time, for example before a release. Run `cargo update`, `python3 packaging/licenses.py`, and `packaging/test.sh` in each game. Keep the versions of `wgpu`, `winit`, and `egui` in agreement, because a new `egui` usually needs a specific `wgpu`.

## GitHub

- The repository belongs to the GitHub account `vucetica`. The active `gh` account can be a different one, so put the token before each command: `GH_TOKEN=$(gh auth token --user vucetica) gh pr list`.
- Run `./scripts/setup-git.sh` one time after a clone. It selects the author of the commits and the account for `git push`.
- All changes go to `main` through a pull request.
- Do not write a secret, a `.p8` file, or a `.p12` file to the repository.

## How to make a release

Make a release only when the user asks for it. GitHub Actions costs money, so all tests run on this Mac, and GitHub only builds the files.

1. Go to the latest `main`. The folder must have no other changes.
2. Select the new version. New features increase the minor number: `1.0.0` to `1.1.0`. Corrections increase the patch number: `1.1.0` to `1.1.1`. If the present version has no tag, use it. Ask the user if the choice is not clear.
3. Change `version` in `Cargo.toml`, and run `cargo check` to update `Cargo.lock`. In `CHANGELOG.md`, move the entries below `[Unreleased]` to `[X.Y.Z] - YYYY-MM-DD`.
4. Run `packaging/test.sh`. It tests the game on macOS, Linux, and Windows. Start it in the background, because it needs some minutes, and more than an hour if the container has no saved results. All three systems must pass. If a test fails, correct the problem and run the script again. Do not make a release with a failed test.
5. Open a pull request, and ask the user to merge it. Then run `git switch main` and `git pull --ff-only`.
6. If `main` has other new changes now, run `packaging/test.sh` again. The tests must see the same code as the release.
7. Start the release on GitHub. The workflow makes the tag, the five files, and the release:

   ```bash
   GH_TOKEN=$(gh auth token --user vucetica) gh workflow run release.yml --repo vucetica/loose-threads -f release=true
   ```

8. Wait for the run in the background with `gh run watch <id> --interval 60 --exit-status`.
9. Run `gh release view vX.Y.Z --repo vucetica/loose-threads` with the number of the new version. The release must have five files: one for macOS, two for Windows, and two for Linux.
10. Give the user the link to the release. If the name of the Mac file contains `test`, tell the user that the secrets of Apple are missing.

Do not move or use a tag again. If a release has a defect, make a new release with a higher patch number.

## Conventions

- `NAME` in `crates/app/src/lib.rs` is the name of the game. The files `crates/app/build.rs` and `packaging/game.sh` also contain it.
- The Mac app leaves full screen before it quits, and it draws nothing after that. Without these steps, macOS can stop for some seconds. Keep this sequence in `mac.rs`.
- The game uses no network.
- Settings on the computers of the players must stay readable. Give each new field a default.
- The texts and times of the buttons in the guide come from `notion.rs`.
- The game must not use private functions of macOS. Two empty functions at the end of `mac.rs` replace the private functions of `winit`. `packaging/macos/check-app.sh` looks for others.
- `README.md` is short. Put the details in `docs`.
- Do not run `cargo fmt`. The code has longer lines, and the command changes almost all files.
- Write all texts and comments in short, simple sentences. Do not use em dashes.
