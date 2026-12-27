#!/bin/zsh
# Builds "build/Loose Threads.app" for this Mac. Add the word "run" to open the app after the build.
# This copy has its own bundle ID and its own settings, so an installed release does not change.
set -euo pipefail
cd "${0:A:h}/../.."

command -v cargo >/dev/null || { echo "Install Rust first: https://rustup.rs" >&2; exit 1; }
packaging/macos/project.sh
xcodebuild -project packaging/macos/LooseThreads.xcodeproj -scheme LooseThreads -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath build/DerivedData -quiet build

app="build/Loose Threads.app"
# A new folder replaces the old one, so a copy of the game that runs now is not damaged.
rm -rf "$app"
ditto "build/DerivedData/Build/Products/Debug/Loose Threads.app" "$app"
echo "Built $app"
if [[ "${1:-}" == run ]]; then open "$app"; fi
