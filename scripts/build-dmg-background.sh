#!/bin/zsh
# Draws the disk image background again. Run it after a change to dmg-background.swift, then commit the .tiff.
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift scripts/dmg-background.swift "$work"
tiffutil -cathidpicheck "$work/background.png" "$work/background@2x.png" -out distribution/dmg/background.tiff 2>/dev/null
echo "Wrote distribution/dmg/background.tiff"
