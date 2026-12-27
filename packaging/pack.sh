#!/bin/bash
# Packs a program for Linux or Windows with its guide and its licenses.
# Usage: packaging/pack.sh <linux|windows> <program> <output folder>
set -euo pipefail
system=${1:?usage: pack.sh <linux|windows> <program> <output folder>} program=${2:?no program} output=${3:?no output folder}
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
folder="$work/Loose Threads"
mkdir -p "$folder" "$output"
output=$(cd "$output" && pwd)
cp "$here/$system/Read-Me.txt" "$folder/Read Me.txt"
cp "$here/licenses.html" "$folder/Licenses.html"
if [[ $system == linux ]]; then
    cp "$program" "$folder/loose-threads"
    chmod +x "$folder/loose-threads"
    cp "$here/../crates/app/assets/icon.png" "$folder/icon.png"
    options=(); tar --version | grep -q bsdtar && options=(--no-xattrs --no-mac-metadata)
    tar ${options[@]+"${options[@]}"} -C "$work" -czf "$output/LooseThreads-Linux.tar.gz" "Loose Threads"
else
    cp "$program" "$folder/Loose Threads.exe"
    rm -f "$output/LooseThreads-Windows.zip"
    # The runners of GitHub for Windows have 7z, and a Mac has zip.
    (cd "$work" && if command -v zip >/dev/null; then zip -qr "$output/LooseThreads-Windows.zip" "Loose Threads"; else 7z a -tzip "$(cygpath -w "$output/LooseThreads-Windows.zip" 2>/dev/null || echo "$output/LooseThreads-Windows.zip")" "Loose Threads" >/dev/null; fi)
fi
ls -l "$output"/LooseThreads-*
