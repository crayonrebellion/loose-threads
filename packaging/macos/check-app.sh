#!/bin/zsh
# Makes sure that the app is complete. Usage: packaging/macos/check-app.sh <path-to-.app> [processor types]
set -euo pipefail
app=${1:?usage: check-app.sh <path-to-.app> [processor types]}
program="$app/Contents/MacOS/Loose Threads"
fail() { echo "FAILED: $1" >&2; exit 1; }
for arch in ${=2:-$(uname -m)}; do
    lipo "$program" -verify_arch $arch || fail "the program does not support $arch"
    # A new version of macOS can remove private functions of the window server, so the program must not import them.
    private=$(nm -arch $arch -u "$program" | grep -E '_(CGS|SLS)[A-Z]' || true)
    [[ -z "$private" ]] || fail "the program imports private functions: $private"
done
for file in AppIcon.icns Credits.html; do
    [[ -f "$app/Contents/Resources/$file" ]] || fail "$file is not in the app"
done
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" == "$(awk -F'"' '/^version/ { print $2; exit }' "${0:A:h}/../../Cargo.toml")" ]] || fail "the app has the version $version"
echo "ok: $app, version $version, $(lipo -archs "$program"), $(du -sh "$app" | cut -f1)"
