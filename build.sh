#!/bin/bash
# Builds build/Daybreak.app. Needs only Apple's Command Line Tools (xcode-select --install).
#
#   ./build.sh              build for this Mac
#   ./build.sh --install    build, copy to ~/Applications and open it
#   ./build.sh --universal  build for Apple silicon and Intel, and zip it for a release
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${VERSION:-0.1.0}"
INSTALL=no
UNIVERSAL=no
for option in "$@"; do
  case "$option" in
    --install) INSTALL=yes ;;
    --universal) UNIVERSAL=yes ;;
    *) echo "Unknown option: $option" >&2; exit 2 ;;
  esac
done

mkdir -p build
exec > >(tee build/build.log) 2>&1

if ! command -v swift >/dev/null; then
  echo "Swift is missing. Run: xcode-select --install"
  exit 1
fi
swift --version

APP=build/Daybreak.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [ "$UNIVERSAL" = yes ]; then
  binaries=()
  for arch in arm64 x86_64; do
    swift build -c release --product Daybreak --triple "$arch-apple-macosx13.0" --scratch-path ".build/$arch"
    binaries+=("$(swift build -c release --triple "$arch-apple-macosx13.0" --scratch-path ".build/$arch" --show-bin-path)/Daybreak")
  done
  lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/Daybreak"
else
  swift build -c release --product Daybreak
  cp "$(swift build -c release --show-bin-path)/Daybreak" "$APP/Contents/MacOS/Daybreak"
fi

sed "s/__VERSION__/$VERSION/" Resources/Info.plist > "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns "$APP/Contents/Resources/"; fi

# "-" is an ad hoc signature. With an Apple Developer ID, set SIGN_IDENTITY to it.
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"

if [ "$UNIVERSAL" = yes ]; then
  ditto -c -k --keepParent "$APP" "build/Daybreak-$VERSION.zip"
  echo "Built build/Daybreak-$VERSION.zip"
fi

if [ "$INSTALL" = yes ]; then
  mkdir -p "$HOME/Applications"
  pkill -x Daybreak || true
  rm -rf "$HOME/Applications/Daybreak.app"
  ditto "$APP" "$HOME/Applications/Daybreak.app"
  open "$HOME/Applications/Daybreak.app"
  echo "Installed and opened. Look for the icon in the menu bar."
fi
