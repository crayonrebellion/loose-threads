#!/bin/bash
# Packs a program for Linux or Windows with its guide and its licenses.
# Usage: packaging/pack.sh <linux|windows> <program> <output folder>
set -euo pipefail
system=${1:?usage: pack.sh <linux|windows> <program> <output folder>} program=${2:?no program} output=${3:?no output folder}
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# The names do not show a zero at the end: 1.0.0 becomes 1.0.
version=$("$here/../scripts/version.sh")
short=${version%.0}
folder="$work/Loose Threads $short"
mkdir -p "$folder" "$output"
output=$(cd "$output" && pwd)
cp "$here/$system/Read-Me.txt" "$folder/Read Me.txt"
cp "$here/licenses.html" "$folder/Licenses.html"
if [[ $system == linux ]]; then
    cp "$program" "$folder/loose-threads"
    chmod +x "$folder/loose-threads"
    cp "$here/../crates/app/assets/icon.png" "$folder/icon.png"
    options=(); tar --version | grep -q bsdtar && options=(--no-xattrs --no-mac-metadata)
    tar ${options[@]+"${options[@]}"} -C "$work" -czf "$output/LooseThreads-$short-Linux.tar.gz" "Loose Threads $short"
else
    cp "$program" "$folder/Loose Threads.exe"
    zip="$output/LooseThreads-$short-Windows.zip"
    rm -f "$zip"
    # The runners of GitHub for Windows have 7z, and a Mac has zip.
    (cd "$work" && if command -v zip >/dev/null; then zip -qr "$zip" "Loose Threads $short"; else 7z a -tzip "$(cygpath -w "$zip" 2>/dev/null || echo "$zip")" "Loose Threads $short" >/dev/null; fi)
fi
ls -l "$output/LooseThreads-$short"-*
