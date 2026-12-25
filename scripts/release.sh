#!/bin/bash
# Makes the file for a release: tests, builds, notarizes and packs what is committed, nothing else.
# Publishes nothing. NOTARY_PROFILE as in scripts/notarize.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

: "${NOTARY_PROFILE:?set it to the name of your notarytool keychain profile, see scripts/notarize.sh}"
# On a line of its own, so that a failing git stops the script.
changes="$(git status --porcelain)"
[[ -z "$changes" ]] || { echo "error: commit your changes first" >&2; exit 1; }
swift test --scratch-path "${SCRATCH:-.build}"
scripts/build-app.sh
scripts/notarize.sh
echo "Commit: $(git rev-parse HEAD)"
