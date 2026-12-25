#!/bin/bash
# Builds and signs dist.noindex/Stormglass.app.
#
#   SIGN_IDENTITY  signing identity (name or hash), "-" for ad hoc.
#                  Default: the first "Developer ID Application" identity in the keychain.
#   VERSION        marketing version, default: the one in Resources/Info.plist
#   BUILD_NUMBER   default: the number of commits
#   SCRATCH        build folder, default: .build
#   DIST           output folder, default: dist.noindex
set -euo pipefail
cd "$(dirname "$0")/.."

scratch="${SCRATCH:-.build}"
dist="${DIST:-dist.noindex}"
app="$dist/Stormglass.app"

echo "Building"
swift build -c release --arch arm64 --product Stormglass --scratch-path "$scratch"
bin="$(swift build -c release --arch arm64 --product Stormglass --scratch-path "$scratch" --show-bin-path)"

echo "Assembling $app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Stormglass" "$app/Contents/MacOS/Stormglass"
# Kept beside the app, never in it: they make crash reports readable but carry the paths of the build machine.
rm -rf "$dist/Stormglass.dSYM"
dsymutil "$bin/Stormglass" -o "$dist/Stormglass.dSYM" || echo "warning: no debug symbols" >&2
strip -S -x "$app/Contents/MacOS/Stormglass"
# Resource bundles of the package targets, if there are any.
find "$bin" -maxdepth 1 -name 'Stormglass_*.bundle' -exec cp -R {} "$app/Contents/Resources/" \;

plist="$app/Contents/Info.plist"
cp Resources/Info.plist "$plist"
set_key() { plutil -replace "$1" -string "$2" "$plist"; }
[[ -n "${VERSION:-}" ]] && set_key CFBundleShortVersionString "$VERSION"
build="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || true)}"
[[ -n "$build" ]] && set_key CFBundleVersion "$build"

if [[ -f Resources/AppIcon.icns ]]; then
    cp Resources/AppIcon.icns "$app/Contents/Resources/"
    set_key CFBundleIconFile AppIcon
else
    echo "warning: Resources/AppIcon.icns is missing, the app gets the generic icon" >&2
fi

identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    # The hash, because the same name can be in the keychain twice.
    identity="$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ { print $2; exit }')"
fi

xattr -cr "$app"
if [[ -z "$identity" || "$identity" == "-" ]]; then
    echo "warning: no Developer ID Application identity, signing ad hoc." >&2
    echo "         The app runs on this Mac only; Gatekeeper blocks it elsewhere and it cannot be notarized." >&2
    codesign --force --options runtime --sign - "$app"
else
    # Apple's time stamp is required for notarization and needs a network connection.
    codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi

codesign --verify --strict --verbose=2 "$app"
codesign --display --verbose=2 "$app" 2>&1 | grep -E '^(Identifier|Authority|TeamIdentifier|Timestamp|Signature|CodeDirectory)' || true
echo "Done: $app"
