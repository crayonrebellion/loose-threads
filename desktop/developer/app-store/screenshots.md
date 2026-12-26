# Screenshots

The files are in `desktop/distribution/screenshots/`. Each file has 2880 x 1800 pixels and no transparency, as App Store Connect requires. The store shows 1 to 10 images.

To make them again, run these commands in the folder `desktop`:

```bash
cargo run --release -p loose-threads --example snapshots -- --store ~/Downloads/loose-threads
```

```bash
cp ~/Downloads/loose-threads/store-*.png distribution/screenshots/
```
