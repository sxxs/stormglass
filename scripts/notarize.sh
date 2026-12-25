#!/bin/bash
# Sends dist.noindex/Stormglass.app to Apple for notarization and packs dist.noindex/Stormglass-<version>.zip.
# Run scripts/build-app.sh first.
#
#   NOTARY_PROFILE  keychain profile, created once with:
#                   xcrun notarytool store-credentials <profile> --apple-id <mail> --team-id <team>
#   DIST            folder with the app, default: dist.noindex
set -euo pipefail
cd "$(dirname "$0")/.."

: "${NOTARY_PROFILE:?set it to the name of your notarytool keychain profile, see the top of this script}"
dist="${DIST:-dist.noindex}"
app="$dist/Stormglass.app"

[[ -d "$app" ]] || { echo "error: $app is missing, run scripts/build-app.sh first" >&2; exit 1; }
codesign --verify --strict "$app"
# Captured first: with pipefail, grep -q would end codesign early and fail the test.
signature="$(codesign --display --verbose=2 "$app" 2>&1)"
if ! grep -q '^Authority=Developer ID Application' <<<"$signature"; then
    echo "error: $app is not signed with a Developer ID Application identity" >&2
    exit 1
fi

version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
upload="$dist/upload.zip"
trap 'rm -f "$upload"' EXIT
ditto -c -k --keepParent "$app" "$upload"
xcrun notarytool submit "$upload" --keychain-profile "$NOTARY_PROFILE" --wait
# Fails if Apple rejected the app; "notarytool log <id>" then tells why.
xcrun stapler staple "$app"
spctl --assess --type execute --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$dist/Stormglass-$version.zip"
echo "Done: $dist/Stormglass-$version.zip"
