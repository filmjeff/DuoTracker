#!/bin/bash
# Makes a copy of Duo Tracker you can give to other people: dist/Duo Tracker.dmg and dist/Duo Tracker.zip.
#
#   ./package.sh                      build, sign with your Developer ID, make the dmg and zip
#   ./package.sh notarize <profile>   also send the dmg to Apple for notarization and staple it
#
# <profile> is a notarytool keychain profile. Create one once with:
#   xcrun notarytool store-credentials duotracker --apple-id <you> --team-id <team> --password <app-specific password>
# Without notarization, other Macs will refuse to open the app until its owner allows it
# in System Settings > Privacy & Security.
set -euo pipefail
cd "$(dirname "$0")"

NO_INSTALL=1 ./build.sh
APP="build/Duo Tracker.app"
mkdir -p dist
rm -rf "dist/Duo Tracker.app" "dist/Duo Tracker.dmg" "dist/Duo Tracker.zip" dist/dmg

if security find-identity -v -p codesigning | grep -q "Developer ID Application"; then
  codesign --force --options runtime --timestamp --sign "Developer ID Application" "$APP"
  echo "Signed with Developer ID"
else
  echo "No Developer ID certificate found: the app stays ad-hoc signed and other Macs will warn about it."
fi
codesign --verify --strict "$APP"

ditto "$APP" "dist/Duo Tracker.app"
ditto -c -k --keepParent "dist/Duo Tracker.app" "dist/Duo Tracker.zip"

# Disk image whose window shows the app, an arrow and the Applications folder.
VOL="Duo Tracker"
if [ -d "/Volumes/$VOL" ]; then hdiutil detach "/Volumes/$VOL" -quiet || true; fi
mkdir -p dist/dmg/.background
ditto "dist/Duo Tracker.app" "dist/dmg/Duo Tracker.app"
ln -s /Applications dist/dmg/Applications
cp Resources/dmg-background.png dist/dmg/.background/background.png
hdiutil create -quiet -volname "$VOL" -srcfolder dist/dmg -ov -fs HFS+ -format UDRW dist/rw.dmg
hdiutil attach dist/rw.dmg -readwrite -noautoopen -quiet
# Finder stores the window layout inside the image. (macOS may ask once to let this script control Finder.)
if ! osascript <<'APPLESCRIPT'
tell application "Finder"
  tell disk "Duo Tracker"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 140, 800, 568}
    set opts to icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:background.png"
    set position of item "Duo Tracker.app" of container window to {150, 200}
    set position of item "Applications" of container window to {450, 200}
    update without registering applications
    delay 1
    close
    -- Reopen and set the size once more; Finder only saves it reliably the second time.
    open
    delay 1
    set bounds of container window to {200, 140, 800, 568}
    update without registering applications
    delay 2
    close
  end tell
end tell
APPLESCRIPT
then echo "Could not arrange the dmg window (Finder control was not allowed); the dmg will open as a plain folder."; fi
sync
bless --folder "/Volumes/$VOL" --openfolder "/Volumes/$VOL" 2>/dev/null || true   # open the window when mounted
hdiutil detach "/Volumes/$VOL" -quiet
hdiutil convert dist/rw.dmg -quiet -format UDZO -o "dist/Duo Tracker.dmg"
rm -rf dist/dmg dist/rw.dmg "dist/Duo Tracker.app"
if security find-identity -v -p codesigning | grep -q "Developer ID Application"; then
  codesign --force --timestamp --sign "Developer ID Application" "dist/Duo Tracker.dmg"
fi

if [ "${1:-}" = "notarize" ] && [ -n "${2:-}" ]; then
  xcrun notarytool submit "dist/Duo Tracker.dmg" --keychain-profile "$2" --wait
  xcrun stapler staple "dist/Duo Tracker.dmg"
  echo "Notarized and stapled"
fi
ls -lh dist
