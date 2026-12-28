#!/bin/bash
# Makes an image of each menu, starts the game in a real window, starts a match with the keyboard, and closes the window.
# Usage: packaging/linux/window-test.sh <program> <folder for the images>
# A computer without a screen gets one in memory.
[[ -n "${DISPLAY:-}" ]] || exec xvfb-run -s "-screen 0 1600x1000x24" bash "$0" "$@"
program=$1 out=$2
# This program clicks through the menus without a window. The tests already built it.
"$(dirname "$program")/examples/snapshots" "$out/images" > "$out/snapshots.txt" 2>&1 || { echo "FAILED: the images of the menus. Look at snapshots.txt."; exit 1; }
export XDG_CONFIG_HOME=$(mktemp -d)
# Full screen needs a window manager.
openbox 2>/dev/null & manager=$!
trap 'kill $manager 2>/dev/null' EXIT
sleep 1
"$program" 2> >(grep -v "ALSA lib\|XDG_RUNTIME_DIR" >&2) & game=$!
for _ in $(seq 40); do
    sleep 0.5
    window=$(xdotool search --onlyvisible --name "Loose Threads" | tail -1)
    [[ -n "$window" ]] && break
done
[[ -n "$window" ]] || { echo "FAILED: there is no window"; kill $game; exit 1; }
xdotool windowactivate "$window"; sleep 3
import -window root "$out/window-menu.png"
xdotool key space; sleep 1; xdotool key space; sleep 0.5
xdotool keydown Left; sleep 1; xdotool keyup Left; sleep 1
import -window root "$out/window-match.png"
xdotool key Escape; sleep 1; xdotool key Escape; sleep 1
xdotool key F11; sleep 2
import -window root "$out/window-full.png"
kill -0 $game || { echo "FAILED: the game stopped too soon"; exit 1; }
# The Quit button is the last button in the lower row. Its place depends on the size of the window.
eval "$(xdotool getwindowgeometry --shell "$window")"
echo "full screen: $WIDTH x $HEIGHT"
[[ "$WIDTH $HEIGHT" == "$(xdotool getdisplaygeometry)" ]] || { echo "FAILED: the window does not fill the screen"; kill $game; exit 1; }
scale=$(awk "BEGIN { a = $WIDTH / 1280; b = $HEIGHT / 860; print (a < b) ? a : b }")
xdotool mousemove "$(awk "BEGIN { printf \"%d\", $X + $WIDTH / 2 + 322 * $scale }")" "$(awk "BEGIN { printf \"%d\", $Y + $HEIGHT / 2 + 349 * $scale }")"
sleep 0.5; xdotool click 1
for _ in $(seq 10); do sleep 0.5; kill -0 $game 2>/dev/null || break; done
if kill -0 $game 2>/dev/null; then echo "FAILED: the game did not quit"; import -window root "$out/window-end.png"; kill $game; exit 1; fi
wait $game; code=$?
(( code == 0 )) || { echo "FAILED: the game quit with the code $code"; exit 1; }
echo "ok: the game started a match, filled the screen, and quit"
find "$XDG_CONFIG_HOME" -type f
