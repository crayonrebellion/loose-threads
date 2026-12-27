#!/bin/zsh
# Makes the programs for Windows and Linux in a container, and writes the files to the folder "dist" of this repository.
# The variable OUTPUT selects a different folder.
# With "windows" or "linux", it makes only that program.
# With "tests", it runs all the tests on Linux instead. The results are in the folder "packaging/out/tests".
# Docker must run. The variable DOCKER_CONTEXT selects a different container system.
set -euo pipefail
cd "${0:A:h}/.."
output=${${OUTPUT:-dist}:A}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Usage: make <target of the Dockerfile> <folder for the results>
make() { docker build -f packaging/Dockerfile --target $1 --output "type=local,dest=$2" . }
if [[ "$*" == tests ]]; then
    # Old results must not stay when a build fails.
    rm -rf packaging/out/tests
    make tests packaging/out/tests
    # The container keeps the results also when a test fails.
    code=$(<packaging/out/tests/exit-code.txt)
    (( code == 0 )) && echo "All tests passed." || echo "A test FAILED. Look at the files in packaging/out/tests." >&2
    exit $code
fi
systems=("$@"); (( $# )) || systems=(windows linux)
for system in $systems; do
    [[ $system == (windows|linux) ]] || { echo "usage: packaging/build.sh [windows] [linux] | tests" >&2; exit 1; }
done
mkdir -p "$output"
for system in $systems; do
    make $system "$work/programs/$system"
    program=loose-threads
    [[ $system == windows ]] && program="Loose Threads.exe"
    # The release workflow on GitHub uses the same script.
    packaging/pack.sh $system "$work/programs/$system/$program" "$output"
done
