# Loose Threads

Loose Threads is a native macOS game for two to six players on one keyboard. Each player steers a needle that sews a thread into denim. A needle snaps when it hits a thread or the hem. The last needle wins the round.

The game belongs to the same genre as "Achtung, die Kurve!". The name, the art, the sounds, and the code are original.

## Build and play

The build needs Xcode 15.3 or later and macOS 14 or later.

```bash
./build.sh run
```

The app is in `build/Loose Threads.app`.

## Rules

- Each player has one key to turn left and one key to turn right.
- A needle skips a stitch at random intervals. Other needles can go through that gap.
- When a needle snaps, each needle that remains gets one point.
- The target is 10 points for each rival in a Standard match. The winner also needs a lead of 2 points.
- Fancy mode adds buttons with special effects. Plain mode has no buttons.

## Keys

| Key | Action |
| --- | --- |
| Space | Start, pause, or continue |
| P | Pause or continue |
| Esc | Pause, or go to the menu |
| Control + Command + F | Full screen |

Click a key in the menu to change it.

## Code

| Path | Content |
| --- | --- |
| `Sources/LooseThreadsCore` | Rules, collisions, buttons, scores, and bots |
| `Sources/LooseThreads` | Metal graphics, synthesized sounds, and menus |
| `Tests` | Tests of the rules |

Run the tests:

```bash
swift test --parallel
```

Write images of each screen to a folder, and test the keyboard and the sounds:

```bash
"build/Loose Threads.app/Contents/MacOS/LooseThreads" --snapshots ~/Downloads/loose-threads
```
