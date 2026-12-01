#!/bin/bash
# Builds "Duo Tracker.app" with only the Command Line Tools (no Xcode needed),
# installs it in /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Duo Tracker.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

swiftc -swift-version 5 -O -parse-as-library \
  Sources/Parser.swift Sources/Countries.swift Sources/ApplePickup.swift Sources/BestBuy.swift Sources/Tracker.swift Sources/Welcome.swift Sources/App.swift \
  -o "$APP/Contents/MacOS/DuoTracker"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Duo Tracker</string>
  <key>CFBundleDisplayName</key><string>Duo Tracker</string>
  <key>CFBundleIdentifier</key><string>local.duotracker</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>DuoTracker</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built $APP"

# NO_INSTALL=1 stops here (used by package.sh).
if [ -n "${NO_INSTALL:-}" ]; then exit 0; fi

# Install: replace the copy in /Applications and start it.
pkill -x DuoTracker 2>/dev/null || true
rm -rf "/Applications/Duo Tracker.app"
ditto "$APP" "/Applications/Duo Tracker.app"
rm -rf "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Duo Tracker.app" 2>/dev/null || true
open "/Applications/Duo Tracker.app"
echo "Installed and launched /Applications/Duo Tracker.app"
