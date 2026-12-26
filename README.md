# Loose Threads

Loose Threads is a game for up to six players. Each player steers a needle that sews a thread into denim. A needle snaps when it hits a thread or the hem. The last needle wins the round.

The game belongs to the same genre as "Achtung, die Kurve!". The name, the art, the sounds, and the code are original.

| Version | Folder | Players |
| --- | --- | --- |
| Browser | [web](web) | Online with a link, without an account. Also on one device. |
| macOS, Windows, and Linux | [desktop](desktop) | On one computer, with one keyboard |

## Start the browser version

You need Node 22 or later.

```bash
npm --prefix web ci
```

```bash
npm --prefix web run dev
```

Then open <http://localhost:8787>. Click **Create a room**, and send the link to your friends. On this local address, only this computer can open the link. [web/DEPLOY.md](web/DEPLOY.md) explains how to put the game online.

## Start the desktop version

You need [Rust](https://rustup.rs).

```bash
cargo run --release --manifest-path desktop/Cargo.toml
```

[desktop/README.md](desktop/README.md) explains the rules, the keys, and the build. [CLAUDE.md](CLAUDE.md) explains the structure of the code and the releases.
