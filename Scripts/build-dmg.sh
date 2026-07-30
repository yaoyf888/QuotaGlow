#!/bin/zsh

set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
APP_NAME="QuotaGlow"
APP_DIR="$PROJECT_DIR/dist/$APP_NAME.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PROJECT_DIR/Info.plist")"
DMG_PATH="$PROJECT_DIR/dist/$APP_NAME-$VERSION.dmg"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/private/tmp}/QuotaGlow-dmg.XXXXXX")"

cleanup() {
  if [[ -n "${STAGING_DIR:-}" && "$STAGING_DIR" == *"/QuotaGlow-dmg."* ]]; then
    rm -rf "$STAGING_DIR"
  fi
}
trap cleanup EXIT

"$PROJECT_DIR/Scripts/build-app.sh"
codesign --verify --deep --strict "$APP_DIR"

ditto "$APP_DIR" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil makehybrid \
  -hfs \
  -hfs-volume-name "$APP_NAME" \
  -hfs-openfolder "$STAGING_DIR" \
  -ov \
  -o "$DMG_PATH" \
  "$STAGING_DIR"

IMAGE_DESCRIPTION="$(file "$DMG_PATH")"
if [[ "$IMAGE_DESCRIPTION" != *"Apple Driver Map"* || "$IMAGE_DESCRIPTION" != *"Apple_HFS"* ]]; then
  print -u2 -- "DMG validation failed: $IMAGE_DESCRIPTION"
  exit 1
fi

(
  cd "$PROJECT_DIR/dist"
  shasum -a 256 "${DMG_PATH:t}"
) > "$DMG_PATH.sha256"

print -r -- "$DMG_PATH"
print -r -- "$DMG_PATH.sha256"
