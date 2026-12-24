# Screenshots

The files are in `mac/distribution/screenshots/`. Each file has 2880 x 1800 pixels and no transparency, as App Store Connect requires. The store shows 1 to 10 images.

To make them again, run these commands in the folder `mac`:

```bash
swift run -c release LooseThreads --snapshots ~/Downloads/loose-threads
```

```bash
cp ~/Downloads/loose-threads/store-*.png distribution/screenshots/
```
