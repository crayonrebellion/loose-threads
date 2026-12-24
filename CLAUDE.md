# CLAUDE.md

Loose Threads is a game with two versions: a native macOS app in Swift (`mac/`) and a browser game in TypeScript (`web/`) with online rooms. Players steer needles that sew threads into denim. The name, the art, the songs, and the code are original. Do not copy names, art, or sounds from a different game. Do not put the name of a different game in store text.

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
| `mac/` | The macOS app, its tests, its release scripts, and its changelog |
| `web/` | The browser game and the room server |
| `docs/` | The web site with the support page and the privacy policy. GitHub Pages needs this folder at the top. |
| `scripts/` | Scripts for the complete repo |

The rules are in both versions: `mac/Sources/LooseThreadsCore` and `web/src/rules`. When you change a rule, a button, or a bot, change both. The Mac version runs at 120 ticks each second, and the web version runs at 60.

## Mac version: build and test

Run these commands in `mac/`:

```bash
./build.sh run                                       # build and open the app
swift test --parallel -Xswiftc -O                    # test the rules
swift run -c release LooseThreads --snapshots <dir>  # write images, and test the keyboard and the sounds
```

- `project.yml` defines the Xcode project. Run `xcodegen generate` after you add or remove a file. Do not commit `LooseThreads.xcodeproj`.
- `Package.swift` is only for the tests and the developer tools. The flag `SNAPSHOTS` keeps those tools out of the app.
- The Debug app has the ID `us.vucetic.loosethreads.debug`. The release app has the ID `us.vucetic.loosethreads`. Their settings are separate.

## Web version: build and test

Run these commands in `web/`:

```bash
npm ci                    # install the packages
npm run dev               # build, and start the page and the room server at http://localhost:8787
npm test                  # test the rules, the rooms, and the prediction with a slow network
npm run check:server      # play a match on the running server with several connections
npm run build             # check the types and build the page
./scripts/export-audio.sh # make the audio files again from the Mac code (needs a Mac)
```

| Path | Content |
| --- | --- |
| `src/rules` | The rules. This code has no connection to the browser or the network. |
| `src/room` | `room.ts` runs one room: people, seats, bots, scores, and phases. `protocol.ts` defines and encodes the messages. |
| `src/server/worker.ts` | The Cloudflare Worker. Each room code has one Durable Object, which holds a `Room` in memory. |
| `src/client/game.ts` | The copy of the round in the browser, with the prediction |
| `src/client/renderer.ts`, `sound.ts`, `main.ts` | The canvas graphics, the audio, and the menus |
| `src/client/brand.ts` | The name of the game |

How online play works:

- The server decides everything. A browser sends only inputs, each with the tick when it starts.
- The server sends a snapshot 30 times each second. The browser moves all needles from the last snapshot to the present time with `advance` from `src/rules/needle.ts`. The controls therefore have no delay. Keep this function free of random values and of state outside the needle.
- "Play on this device" uses the same `Room` class in the browser, without a server.
- There are no accounts. A random token in the browser tab gives a player the same seat again after a network error. A bot steers during that time.
- `parse` in `room.ts` checks each message, because any program can connect. Add a check for each new message. Show names only as text, never as HTML.

`web/DEPLOY.md` explains the deployment.

## Versions of the Mac app

- `MARKETING_VERSION` in `mac/project.yml` is the version that players see. It has the form `X.Y.Z`.
- A release with new features increases the minor number: `1.0.0` to `1.1.0`.
- A release with only corrections increases the patch number: `1.1.0` to `1.1.1`.
- CI sets the build number from the run number of the workflow. Do not change `CURRENT_PROJECT_VERSION`.

## Release of the Mac app

All changes go to `main` through a pull request. A tag of the form `vX.Y.Z` on `main` starts a release. The web version has no tags: each web change on `main` goes online if the deployment is configured.

1. Make a branch with the name `release/X.Y.Z`.
2. Change `MARKETING_VERSION` in `mac/project.yml`.
3. In `mac/CHANGELOG.md`, move the `[Unreleased]` entries to `[X.Y.Z] - YYYY-MM-DD`. Update the links at the end of the file.
4. Open a pull request. Wait until the `Build` workflow is green, and then merge it.
5. Put the tag on the merge commit:

   ```bash
   git checkout main && git pull
   git tag -a vX.Y.Z -m "vX.Y.Z: <short summary>"
   git push origin vX.Y.Z
   ```

6. CI does the remaining work. It stops if the tag and `MARKETING_VERSION` are different.
7. Open App Store Connect. Select the new build, write the release notes, and submit it for review.

Push a tag only when the user asks for a release. Do not move or use a tag again after CI uploads the build. If a release has a defect, release a new patch version.

| Workflow | Start | Result |
| --- | --- | --- |
| `build.yml` | Pull request, push to `main` | Tests and builds of both versions |
| `web.yml` | Web change on `main`, manual start | The web version is online |
| `release.yml`, job `notarized-app` | Mac change on `main`, tag, manual start | Notarized `.dmg` and `.zip`. A tag also makes a GitHub Release. |
| `release.yml`, job `app-store` | Tag, manual start | Signed `.pkg` in App Store Connect |

`mac/developer/RELEASE.md` explains the certificates and secrets. `mac/developer/app-store/` contains the store text and the store steps.

Do not write a secret, a `.p8` file, or a `.p12` file to the repo. The user runs `mac/scripts/set-secrets.sh` to store the secrets.

## Structure of the Mac app

These paths are in `mac/`.

| Path | Content |
| --- | --- |
| `Sources/LooseThreadsCore` | The rules, without a user interface. `Round` runs at 120 steps each second. `Match` counts the points. `Bot` steers the bots. `Notion` lists the buttons. |
| `Sources/LooseThreads/Session.swift` | The game state, the players, the keys, and the saved settings |
| `Sources/LooseThreads/Interface.swift` | The SwiftUI menus. All sizes multiply by `\.scale`. |
| `Sources/LooseThreads/Renderer.swift`, `Shaders.swift` | The Metal graphics. The app compiles the shaders when it starts. |
| `Sources/LooseThreads/Sound.swift`, `Music.swift` | The sound effects and the songs. The app calculates them, so there are no audio files. |
| `App/` | Info.plist, sandbox rights, privacy manifest, and icon |
| `distribution/` | The disk image layout and the store screenshots |

## Constraints

- The Mac app runs in the App Sandbox with no other rights. It uses no network and no files. A new right needs a reason in the review notes.
- `mac/App/PrivacyInfo.xcprivacy` declares UserDefaults. Update it if the app uses a different API that Apple lists.
- Keep the Game Mode keys and the category `arcade-games` in `mac/App/Info.plist`.
- Write comments and documents in short, plain sentences. Do not use em dashes.
