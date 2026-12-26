#!/bin/zsh
# Draws the app icon again. Run it after a change to make-icon.swift, then commit the images.
set -euo pipefail
cd "${0:A:h}/.."

set=macos/Assets.xcassets/AppIcon.appiconset
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift scripts/make-icon.swift "$work/icon.png"
for size in 16 32 64 128 256 512 1024; do
    sips -z $size $size "$work/icon.png" --out "$set/icon-$size.png" >/dev/null
done
echo "Wrote the images to $set"
