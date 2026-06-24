#!/bin/bash
# build.sh - compile Midvox and assemble a runnable, signed .app
#
# Usage:  cd into the project folder, then:  ./build.sh
# Output: Midvox.app  (double-click to run)

set -euo pipefail
cd "$(dirname "$0")"

APP="Midvox"
BUNDLE="${APP}.app"
RELEASE_BIN=".build/release/${APP}"

echo "==> [1/4] Compiling (release)..."
swift build -c release

if [[ ! -f "${RELEASE_BIN}" ]]; then
    echo "!! Build produced no binary at ${RELEASE_BIN}" >&2
    exit 1
fi

echo "==> [2/4] Assembling ${BUNDLE}..."
rm -rf "${BUNDLE}"
mkdir -p "${BUNDLE}/Contents/MacOS"
mkdir -p "${BUNDLE}/Contents/Resources"
cp "${RELEASE_BIN}" "${BUNDLE}/Contents/MacOS/${APP}"
cp "Info.plist"     "${BUNDLE}/Contents/Info.plist"

# App icon (optional but expected): drop AppIcon.icns into Resources if present.
if [[ -f "Icon/AppIcon.icns" ]]; then
    cp "Icon/AppIcon.icns" "${BUNDLE}/Contents/Resources/AppIcon.icns"
else
    echo "   (note: Icon/AppIcon.icns not found — bundle will use the generic app icon)"
fi

echo "==> [3/4] Code signing (ad-hoc)..."
# Ad-hoc signing (-) is enough to run on THIS Mac. The stable bundle ID in
# Info.plist lets macOS remember the audio permission across rebuilds.
codesign --force --sign - --entitlements "${APP}.entitlements" "${BUNDLE}"

echo "==> [4/4] Verifying signature..."
codesign --verify --verbose "${BUNDLE}"

echo ""
echo "OK - Done: $(pwd)/${BUNDLE}"
echo ""
echo "Next:"
echo "  - Double-click ${BUNDLE} (or drag it to /Applications)."
echo "  - First run: macOS asks for audio-recording permission -> click Allow."
echo "  - If Gatekeeper blocks it: right-click the app -> Open -> Open."
echo "  - Look in the menu bar for the center-peak icon."
