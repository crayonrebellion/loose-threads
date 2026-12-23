# Loose Threads

Loose Threads is a native macOS game for two to six players on one keyboard. Each player steers a needle that sews a thread into denim. A needle snaps when it hits a thread or the hem. The last needle wins the round.

The game belongs to the same genre as "Achtung, die Kurve!". The name, the art, the sounds, and the code are original.

## Build and play

The build needs Xcode 16 or later, macOS 14 or later, and XcodeGen (`brew install xcodegen`).

```bash
./build.sh run
```

The app is in `build/Loose Threads.app`.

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
| Control + Command + F | Full screen |

Click a key in the menu to change it. Click a player name to change it, and then press Return.

## Game Mode

The app declares support for the macOS Game Mode. In full screen, macOS decides when Game Mode starts. Click **Full screen** in the menu, or press Control + Command + F.

To open the game in full screen and then see the status, run these commands:

```bash
open "build/Loose Threads.app" --args -fullScreen YES
```

```bash
xcrun gamepolicyctl game-mode status
```

## Code

| Path | Content |
| --- | --- |
| `Sources/LooseThreadsCore` | Rules, collisions, buttons, scores, and bots |
| `Sources/LooseThreads` | Metal graphics, synthesized sounds, and menus |
| `Tests` | Tests of the rules |
| `App` | Info.plist, sandbox rights, privacy manifest, and icon |
| `project.yml` | The definition of the Xcode project |

Run the tests:

```bash
swift test --parallel -Xswiftc -O
```

Write images of each screen to a folder, and test the keyboard and the sounds:

```bash
swift run -c release LooseThreads --snapshots ~/Downloads/loose-threads
```

## Releases

[CLAUDE.md](CLAUDE.md) explains versions and tags. [developer/RELEASE.md](developer/RELEASE.md) explains certificates and secrets.
