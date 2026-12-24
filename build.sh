#!/bin/bash
# Builds Notch.app into ./build. Pass "install" to also copy it to /Applications and launch it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/Notch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Notch "$APP/Contents/MacOS/Notch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --identifier dev.local.notch "$APP"
echo "Built $APP"

if [[ "${1:-}" == "install" ]]; then
  pkill -x Notch || true
  rm -rf /Applications/Notch.app
  cp -R "$APP" /Applications/Notch.app
  open /Applications/Notch.app
  echo "Installed to /Applications/Notch.app"
fi
