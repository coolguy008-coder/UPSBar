#!/bin/zsh
# Build Zircon UPS.app and install it to ~/Applications
set -euo pipefail
cd "${0:A:h}"
APP=build/ZirconUPS.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
swiftc -O -parse-as-library -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/ZirconUPS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
if [[ "${1:-}" == "--install" ]]; then
  pkill -x ZirconUPS || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/ZirconUPS.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/ZirconUPS.app
  echo "Installed to ~/Applications/ZirconUPS.app"
fi
