#!/bin/zsh
# Makes LooseThreads.xcodeproj from project.yml, with the version from Cargo.toml.
set -euo pipefail
cd "${0:A:h}"
command -v xcodegen >/dev/null || { echo "Install XcodeGen first: brew install xcodegen" >&2; exit 1; }
VERSION=$(../../scripts/version.sh) xcodegen generate --quiet
