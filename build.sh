#!/bin/zsh
# Build UPSBar.app and install it to ~/Applications
set -euo pipefail
cd "${0:A:h}"
APP=build/UPSBar.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
swiftc -O -parse-as-library -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/UPSBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Version comes from the VERSION file, and the build number from the git commit count.
VERSION=$(tr -d '[:space:]' < VERSION)
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
if [[ "${1:-}" == "--install" ]]; then
  pkill -x UPSBar || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/UPSBar.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/UPSBar.app
  echo "Installed UPSBar $VERSION ($BUILD) to ~/Applications/UPSBar.app"
fi
