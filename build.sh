#!/bin/zsh
# Builds "build/Loose Threads.app". Add the word "run" to open the app after the build.
set -euo pipefail
cd "${0:A:h}"

swift build -c release
app="build/Loose Threads.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/LooseThreads" "$app/Contents/MacOS/LooseThreads"
cp Support/Info.plist "$app/Contents/Info.plist"

if [[ ! -f build/AppIcon.icns || Support/make-icon.swift -nt build/AppIcon.icns ]]; then
    set=build/AppIcon.iconset
    mkdir -p "$set"
    swift Support/make-icon.swift build/icon.png
    for size in 16 32 128 256 512; do
        sips -z $size $size build/icon.png --out "$set/icon_${size}x${size}.png" >/dev/null
        sips -z $((size * 2)) $((size * 2)) build/icon.png --out "$set/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$set" -o build/AppIcon.icns
fi
cp build/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
echo "Built $app"
if [[ "${1:-}" == run ]]; then open "$app"; fi
