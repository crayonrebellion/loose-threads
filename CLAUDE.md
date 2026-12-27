# CLAUDE.md

Loose Threads is a desktop game in Rust for macOS, Windows, and Linux. Up to six players use one computer. Players steer needles that sew threads into denim. The name, the art, the songs, and the code are original. Do not copy names, art, or sounds from a different game. Do not put the name of a different game in store text.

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
| `store/` | The text, the screenshots, and the steps for the App Store |
| `scripts/` | Scripts that belong to no system: the version, the Git account, and the release secrets |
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
./packaging/build.sh tests          # run all tests on Linux in a container
./packaging/build.sh                # write the Windows and Linux archives to dist/
python3 packaging/licenses.py       # make the list of licenses again after a change to Cargo.lock
```

- Git ignores the folder `dist/`. It contains the files for the players.
- Glimmerdeep and Speeders have the same build scripts. Keep the three games equal.
- The release workflow makes the files for the App Store and for GitHub with Xcode. `packaging/macos/project.yml` defines an Xcode project that only makes the bundle and the signature of the macOS app. Cargo compiles the program in `cargo-build.sh` in the same folder. Run `packaging/macos/project.sh` to make the project. Do not commit `LooseThreads.xcodeproj`.
- The Debug app from Xcode has the ID `us.vucetic.loosethreads.debug`. The release app has the ID `us.vucetic.loosethreads`. Their settings are separate.
- The macOS display must be on and unlocked for the exit test. Without it, the system gives no pictures.

## Versions

- `version` in `Cargo.toml` is the version that players see. It has the form `X.Y.Z`.
- A release with new features increases the minor number: `1.0.0` to `1.1.0`.
- A release with only corrections increases the patch number: `1.1.0` to `1.1.1`.
- CI sets the build number from the run number of the workflow. Do not change `CURRENT_PROJECT_VERSION`.

## Release

All changes go to `main` through a pull request. A tag of the form `vX.Y.Z` on `main` starts a release.

1. Make a branch with the name `release/X.Y.Z`.
2. Change `version` in `Cargo.toml`, and run `cargo check` to update `Cargo.lock`.
3. In `CHANGELOG.md`, move the `[Unreleased]` entries to `[X.Y.Z] - YYYY-MM-DD`. Update the links at the end of the file.
4. Open a pull request. Wait until the `Build` workflow is green, and then merge it.
5. Put the tag on the merge commit:

   ```bash
   git checkout main && git pull
   git tag -a vX.Y.Z -m "vX.Y.Z: <short summary>"
   git push origin vX.Y.Z
   ```

6. CI does the remaining work. It stops if the tag and the version in `Cargo.toml` are different.
7. Open App Store Connect. Select the new build, write the release notes, and submit it for review.

Push a tag only when the user asks for a release. Do not move or use a tag again after CI uploads the build. If a release has a defect, release a new patch version.

| Workflow | Start | Result |
| --- | --- | --- |
| `build.yml` | Pull request, push to `main` | Tests and builds on macOS, Windows, and Linux |
| `release.yml`, job `windows-linux` | Change of the game on `main`, tag, manual start | `.zip` for Windows and `.tar.gz` for Linux, without a signature |
| `release.yml`, job `notarized-app` | Change of the game on `main`, tag, manual start | Notarized `.dmg` and `.zip` for macOS |
| `release.yml`, job `test-app` | The same as `notarized-app`, until the variable `TEAM_ID` exists | `.zip` for macOS without a certificate, only for tests |
| `release.yml`, job `github-release` | Tag | GitHub Release with all files |
| `release.yml`, job `app-store` | Tag, manual start | Signed `.pkg` in App Store Connect |

`packaging/RELEASE.md` explains the certificates and secrets. `store/` contains the store text and the store steps.

Do not write a secret, a `.p8` file, or a `.p12` file to the repo. The user runs `scripts/set-secrets.sh` to store the secrets.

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
| `packaging/macos/` | Info.plist, sandbox rights, privacy manifest, icon, Xcode project, disk image, and the scripts for them |
| `packaging/` | The Windows and Linux archives, the container, and the list of licenses |

- `NAME` in `crates/app/src/lib.rs` is the name of the game. The files `crates/app/build.rs`, `packaging/`, and the store text also contain it.
- Keep the versions of `wgpu`, `winit`, and `egui` in agreement. A new `egui` version usually needs a specific `wgpu` version.
- The Mac app leaves full screen before it quits, and it draws nothing after that. Without these steps, macOS can stop for some seconds. Keep this sequence in `mac.rs`.

## Constraints

- The Mac app runs in the App Sandbox with no other rights. It uses no network, and it writes only its settings in its own container. A new right needs a reason in the review notes.
- The App Store refuses private functions of macOS. `packaging/macos/check-app.sh` looks for them.
- `packaging/macos/PrivacyInfo.xcprivacy` declares the file dates and the system clock. Update it if the app uses a different API that Apple lists.
- Keep the Game Mode keys and the category `arcade-games` in `packaging/macos/Info.plist`.
- Each new library needs a license that permits use in a closed program. `packaging/licenses.py` stops at an unknown license.
- Write comments and documents in short, plain sentences. Do not use em dashes.
