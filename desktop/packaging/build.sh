#!/bin/zsh
# Makes the programs for Linux and Windows in a container, and writes the archives to ~/Downloads.
# With the word "linux" or "windows", it makes only that program.
# With the word "tests", it runs all tests on Linux. The results are in the folder "packaging/out/tests".
set -euo pipefail
cd "${0:A:h}/.."
make() { docker build -f packaging/Dockerfile --target "$1" --output "type=local,dest=packaging/out/$1" . }
if [[ "${1:-}" == tests ]]; then make tests; exit; fi
systems=("$@"); (( $# )) || systems=(linux windows)
for system in $systems; do
    make $system
    program=$([[ $system == linux ]] && echo loose-threads || echo "Loose Threads.exe")
    ./packaging/pack.sh $system "packaging/out/$system/$program" ~/Downloads
done
