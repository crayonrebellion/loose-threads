#!/bin/zsh
# Makes sure that the app is ready for the App Store. Usage: packaging/macos/check-app.sh <path-to-.app> [processor types]
set -euo pipefail
app=${1:?usage: check-app.sh <path-to-.app> [processor types]}
program="$app/Contents/MacOS/Loose Threads"
fail() { echo "FAILED: $1" >&2; exit 1; }
for arch in ${=2:-$(uname -m)}; do
    lipo "$program" -verify_arch $arch || fail "the program does not support $arch"
    # Apple refuses programs that import private functions of the window server.
    private=$(nm -arch $arch -u "$program" | grep -E '_(CGS|SLS)[A-Z]' || true)
    [[ -z "$private" ]] || fail "the program imports private functions: $private"
done
for file in AppIcon.icns PrivacyInfo.xcprivacy Credits.html; do
    [[ -f "$app/Contents/Resources/$file" ]] || fail "$file is not in the app"
done
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" == "$("${0:A:h}/../../scripts/version.sh")" ]] || fail "the app has the version $version"
echo "ok: $app, version $version, $(lipo -archs "$program"), $(du -sh "$app" | cut -f1)"
