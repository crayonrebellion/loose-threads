#!/bin/zsh
# Makes the audio files of the web version from the Mac code. Run it on a Mac after a change to a sound or a song.
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift run --package-path ../mac -c release LooseThreads --export-audio "$work"
mkdir -p public/audio
for f in "$work"/*.wav; do
    rate=$([[ $f == */song-* ]] && echo 80000 || echo 64000)
    afconvert "$f" "public/audio/${f:t:r}.m4a" -f m4af -d aac -b $rate -q 127
done
du -sh public/audio
