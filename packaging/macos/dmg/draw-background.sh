#!/bin/zsh
# Draws the disk image background again. Run it after a change to background.swift, then commit the .tiff.
set -euo pipefail
cd "${0:A:h}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift background.swift "$work"
tiffutil -cathidpicheck "$work/background.png" "$work/background@2x.png" -out background.tiff 2>/dev/null
echo "Wrote ${PWD}/background.tiff"
