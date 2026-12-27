#!/bin/bash
# Prints the version of the game from Cargo.toml.
sed -nE 's/^version *= *"([^"]+)".*/\1/p' "$(dirname "${BASH_SOURCE[0]}")/../Cargo.toml" | head -1
