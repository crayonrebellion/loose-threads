#!/bin/bash
# Packs the app into a disk image with a drag-to-install window.
# Usage: scripts/make-dmg.sh <path-to-.app> <output.dmg>
#
# dmgbuild writes the window layout without Finder, because GitHub runners
# cannot send Apple events to Finder. Install it with: pipx install dmgbuild
set -euo pipefail

app="${1:?usage: make-dmg.sh <path-to-.app> <output.dmg>}"
output="${2:?usage: make-dmg.sh <path-to-.app> <output.dmg>}"
assets="$(cd "$(dirname "${BASH_SOURCE[0]}")/../distribution/dmg" && pwd)"

test -d "$app" || { echo "No such app: $app" >&2; exit 1; }
command -v dmgbuild >/dev/null || { echo "Install dmgbuild first: pipx install dmgbuild" >&2; exit 1; }
app="$(cd "$(dirname "$app")" && pwd)/$(basename "$app")"

rm -f "$output"
dmgbuild -s "$assets/settings.py" -D app_path="$app" -D assets_dir="$assets" "${VOLUME_NAME:-Loose Threads}" "$output"
echo "Wrote $output"
