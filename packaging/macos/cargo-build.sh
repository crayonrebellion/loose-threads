#!/bin/zsh
# Xcode runs this script. It compiles the program for each processor type in ARCHS and puts it into the app bundle.
set -euo pipefail
# The Xcode project is in packaging/macos, and Cargo.toml is two folders above it.
cd "$SRCROOT/../.."
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
# Xcode sets SDKROOT and other variables that change the build of Cargo's own tools.
unset SDKROOT CC CXX LD CFLAGS CPPFLAGS LDFLAGS
# The debug build uses the optimized code too, but its settings are in a different folder.
if [[ "$CONFIGURATION" == Debug ]]; then flags=() profile=debug; else flags=(--release) profile=release; fi

# A build for only this Mac uses the same folder as "cargo run", so Cargo compiles the libraries one time.
if [[ "$CONFIGURATION" == Debug && "$ARCHS" == "$(uname -m)" ]]; then
    cargo build --locked -p loose-threads --bin loose-threads
    programs=(target/debug/loose-threads) ARCHS=
else
    programs=()
fi
for arch in ${=ARCHS}; do
    target=${${arch/arm64/aarch64}}-apple-darwin
    cargo build --locked -p loose-threads --bin loose-threads --target $target $flags
    programs+=(target/$target/$profile/loose-threads)
done
mkdir -p "$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH" "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
lipo -create $programs -output "$TARGET_BUILD_DIR/$EXECUTABLE_PATH"
# The About window shows this file.
cp packaging/licenses.html "$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH/Credits.html"
