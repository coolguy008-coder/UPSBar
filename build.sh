#!/bin/zsh
# Build UPSBar.app (and optionally install it to ~/Applications or zip it for a release).
#
#   ./build.sh                     build for this Mac's architecture
#   ./build.sh --install           build, then install to ~/Applications and launch
#   ./build.sh --arch x86_64       build for Intel (also: arm64, universal)
#   ./build.sh --arch x86_64 --zip build and write build/UPSBar-<version>-<arch>.zip
set -euo pipefail
cd "${0:A:h}"

ARCH=$(uname -m)
INSTALL=0
ZIP=0
while (( $# )); do
  case "$1" in
    --install) INSTALL=1 ;;
    --zip) ZIP=1 ;;
    --arch) shift; ARCH=${1:-} ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$ARCH" in
  arm64|x86_64) ARCHS=($ARCH) ;;
  universal) ARCHS=(arm64 x86_64) ;;
  *) echo "--arch must be arm64, x86_64 or universal" >&2; exit 2 ;;
esac

APP=build/UPSBar.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
SLICES=()
for a in $ARCHS; do
  swiftc -O -parse-as-library -target $a-apple-macos14.0 \
    Sources/*.swift -o "build/UPSBar-$a"
  SLICES+=("build/UPSBar-$a")
done
if (( ${#SLICES} == 1 )); then
  mv $SLICES[1] "$APP/Contents/MacOS/UPSBar"
else
  lipo -create $SLICES -output "$APP/Contents/MacOS/UPSBar"
  rm -f $SLICES
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"
# Version comes from the VERSION file, and the build number from the git commit count.
VERSION=$(tr -d '[:space:]' < VERSION)
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built UPSBar $VERSION ($BUILD) for $(lipo -archs "$APP/Contents/MacOS/UPSBar")"

if (( ZIP )); then
  OUT="build/UPSBar-$VERSION-$ARCH.zip"
  rm -f "$OUT"
  ditto -c -k --keepParent "$APP" "$OUT"
  echo "Wrote $OUT ($(shasum -a 256 "$OUT" | cut -d' ' -f1))"
fi

if (( INSTALL )); then
  pkill -x UPSBar || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/UPSBar.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/UPSBar.app
  echo "Installed UPSBar $VERSION ($BUILD) to ~/Applications/UPSBar.app"
fi
