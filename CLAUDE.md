# CLAUDE.md

Loose Threads is a desktop game in Rust for macOS, Windows, and Linux. Up to six players use one computer. Players steer needles that sew threads into denim. The name, the art, the songs, and the code are original. Do not copy names, art, or sounds from a different game.

## GitHub account

This repo belongs to the GitHub account `vucetica`. Do not use a different account. The active `gh` account on this Mac can be a different one, so do not depend on it.

- Put the account token before each `gh` command. This does not change the active account:

  ```bash
  GH_TOKEN=$(gh auth token --user vucetica) gh pr list
  ```

- The remote URL is `https://vucetica@github.com/vucetica/loose-threads.git`.
- Run `./scripts/setup-git.sh` one time after a clone. It sets the commit author `Aleksandar Vucetic <aleksandar@vucetic.us>`. It also makes `git push` use the token of `vucetica` when a different account is active.

## Folders

| Path | Content |
| --- | --- |
| `crates/` | The game: `app`, `audio`, and `rules` |
| `packaging/` | Everything that makes the files that players install. Files for one system are in `macos/`, `linux/`, or `windows/`. |
| `scripts/` | Scripts that belong to no system: the Git account and the release secrets |
| `docs/` | The public web site with the support page and the privacy policy. GitHub Pages needs this name. Do not put internal documents here. |

`app` uses `audio` and `rules`. `audio` uses only the random numbers from `rules`. `rules` uses no other crate of the game. Keep these directions.

## Build and test

Run these commands in the root folder of the repo:

```bash
cargo run --release                 # play
cargo test --workspace              # test the rules, the sounds, and the game
cargo clippy --workspace --all-targets
cargo run -p loose-threads --example snapshots -- <dir>            # test the menus, and write images
cargo run --release -p loose-threads --example exit -- quit        # test the exit in a real window (macOS)
./packaging/macos/build.sh          # write the signed macOS app to dist/ (--notarize: Apple checks it)
./packaging/test.sh                 # run all tests for macOS, Linux, and Windows on this Mac
./packaging/build.sh                # write the Windows and Linux archives to dist/
python3 packaging/licenses.py       # make the list of licenses again after a change to Cargo.lock
```

- Git ignores the folder `dist/`. It contains the files for the players.
- `packaging/test.sh` runs all tests on this Mac for macOS, Linux, and Windows. Linux uses a container, and Windows uses Wine in a container. The results are in `packaging/out/tests`. Run it before each release.
- Wine is not the real Windows. It does not test the graphics or the sound output there.
- `.github/workflows/release.yml` makes the files on GitHub. It starts only by hand or with a tag, because the minutes on GitHub cost money. Do not add tests or other automatic starts to GitHub. The user runs `scripts/set-secrets.sh` to store the secrets.
- Glimmerdeep and Speeders have the same build scripts and the same workflow. Keep the three games equal.
- The macOS display must be on and unlocked for the exit test. Without it, the system gives no pictures.

## How to make a release

Make a release only when the user asks for it. GitHub Actions costs money, so all tests run on this Mac, and GitHub only builds the files.

1. Go to the latest `main`. The folder must have no other changes.
2. Select the new version. New features increase the minor number: `1.0.0` to `1.1.0`. Corrections increase the patch number: `1.1.0` to `1.1.1`. If the present version has no tag, use it. Ask the user if the choice is not clear.
3. Change `version` in `Cargo.toml`, and run `cargo check` to update `Cargo.lock`. Then search the documents for the old version. In `CHANGELOG.md`, move the `[Unreleased]` entries to `[X.Y.Z] - YYYY-MM-DD`.
4. Run `packaging/test.sh`. It tests the game on macOS, Linux, and Windows. Start it in the background, because it needs some minutes, and more than an hour if the container has no saved results. All three systems must pass. If a test fails, correct the problem and run the script again. Do not make a release with a failed test.
5. Open a pull request, and ask the user to merge it. Then run `git switch main` and `git pull --ff-only`.
6. If `main` has other new changes now, run `packaging/test.sh` again. The tests must see the same code as the release.
7. Start the release on GitHub. The workflow makes the tag, the three files, and the release:

   ```bash
   GH_TOKEN=$(gh auth token --user vucetica) gh workflow run release.yml --repo vucetica/loose-threads -f release=true
   ```

8. Wait for the run in the background with `gh run watch <id> --interval 60 --exit-status`.
9. Run `gh release view vX.Y.Z --repo vucetica/loose-threads` with the number of the new version. The release must have one file each for macOS, Windows, and Linux.
10. Give the user the link to the release. If the name of the Mac file contains `test`, tell the user that the secrets of Apple are missing.

Do not move or use a tag again. If a release has a defect, make a new release with a higher patch number.

All changes go to `main` through a pull request. `packaging/RELEASE.md` explains the certificate and the secrets. Do not write a secret, a `.p8` file, or a `.p12` file to the repo.

## Structure of the code

| Path | Content |
| --- | --- |
| `crates/rules` | The rules, without a user interface. `Round` runs at 120 steps each second. `Match` counts the points. `Bot` steers the bots. `Notion` lists the buttons. |
| `crates/audio` | The sound effects and the songs. The game calculates them, so there are no audio files. |
| `crates/app/src/session.rs`, `settings.rs` | The game state, the players, the keys, and the settings file |
| `crates/app/src/ui.rs`, `look.rs` | The menus with egui. All sizes multiply by `scale`. |
| `crates/app/src/renderer.rs`, `cloth.wgsl` | The graphics of the cloth and the threads with wgpu |
| `crates/app/src/art.rs` | The title, the spools, and the icons as images |
| `crates/app/src/window.rs`, `mac.rs` | The window, the keyboard, and the special code for macOS |
| `packaging/macos/` | Info.plist, sandbox rights, icon, and the scripts for them |
| `packaging/` | The Windows and Linux archives, the container, and the list of licenses |

- `NAME` in `crates/app/src/lib.rs` is the name of the game. The files `crates/app/build.rs` and `packaging/` also contain it.
- Keep the versions of `wgpu`, `winit`, and `egui` in agreement. A new `egui` version usually needs a specific `wgpu` version.
- The Mac app leaves full screen before it quits, and it draws nothing after that. Without these steps, macOS can stop for some seconds. Keep this sequence in `mac.rs`.

## Constraints

- The Mac app runs in the App Sandbox with no other rights. It uses no network, and it writes only its settings in its own container. Keep the sandbox, because the settings of the players are in its container.
- A new version of macOS can remove private functions, so the app must not use them. `packaging/macos/check-app.sh` looks for them.
- Keep the Game Mode keys and the category `arcade-games` in `packaging/macos/Info.plist`.
- Each new library needs a license that permits use in a closed program. `packaging/licenses.py` stops at an unknown license.
- Write comments and documents in short, plain sentences. Do not use em dashes.
