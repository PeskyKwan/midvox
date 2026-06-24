#!/bin/bash
# make_dmg.sh - build Midvox and wrap it in a branded drag-to-Applications .dmg
#
# Usage:  ./make_dmg.sh
# Output: Midvox-1.0.dmg   (one file — send this to friends)
#
# Preferred path uses `dmgbuild` (pip) to lay out a fancy installer window with
# the Icon/dmg_background.png background and the app + Applications icons in
# fixed positions. If dmgbuild isn't installed, it falls back to a plain
# drag-to-Applications .dmg (still works, just no background art).
#   Install the fancy path once:  pip3 install dmgbuild --break-system-packages
#
# Note: the app is ad-hoc–signed, NOT notarized, so a friend's first launch
# still shows a "can't verify developer" warning — they open it once via
# right-click -> Open (see INSTALL-for-friends.txt). Zero-warning needs an
# Apple Developer ID + notarization ($99/yr).

set -euo pipefail
cd "$(dirname "$0")"

APP="Midvox"
VERSION="1.0"
BUNDLE="${APP}.app"
DMG="${APP}-${VERSION}.dmg"

# 1. Build the app (compiles + signs + bundles the icon).
echo "==> [1/2] Building ${BUNDLE}..."
./build.sh

# 2. Package into a .dmg.
echo "==> [2/2] Packaging ${DMG}..."
rm -f "${DMG}"

if command -v dmgbuild >/dev/null 2>&1; then
    echo "    using dmgbuild (branded background, fixed icon positions)"
    dmgbuild -s Icon/dmg_settings.py "${APP}" "${DMG}"
else
    echo "    dmgbuild not found — building a plain .dmg (no background art)."
    echo "    For the branded installer:  pip3 install dmgbuild --break-system-packages"
    STAGING=".dmg_staging"
    rm -rf "${STAGING}"
    mkdir -p "${STAGING}"
    cp -R "${BUNDLE}" "${STAGING}/${BUNDLE}"
    ln -s /Applications "${STAGING}/Applications"
    hdiutil create -volname "${APP}" -srcfolder "${STAGING}" \
        -fs HFS+ -format UDZO -ov "${DMG}" >/dev/null
    rm -rf "${STAGING}"
fi

echo ""
echo "OK - Done: $(pwd)/${DMG}"
echo ""
echo "To share: send ${DMG} (AirDrop / email / upload). Friends open it and drag"
echo "Midvox onto Applications. First launch: see INSTALL-for-friends.txt."
