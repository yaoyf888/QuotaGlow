#!/bin/zsh

set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
BUILD_DIR="$PROJECT_DIR/.build"
APP_DIR="$PROJECT_DIR/dist/QuotaGlow.app"
SWIFT_EXECUTABLE="swift"
USES_MACOS_27_SDK=false

MACOS_27_SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX27.0.sdk"
MACOS_27_SWIFT="/Library/Developer/CommandLineTools/usr/bin/swift"
if [[ -d "$MACOS_27_SDK" && -x "$MACOS_27_SWIFT" ]]; then
  MACOS_27_SWIFT_VERSION="$($MACOS_27_SWIFT --version 2>&1)"
  if [[ "$MACOS_27_SWIFT_VERSION" == *"Apple Swift version 6.4"* ]]; then
    SWIFT_EXECUTABLE="$MACOS_27_SWIFT"
    USES_MACOS_27_SDK=true
    export DEVELOPER_DIR="/Library/Developer/CommandLineTools"
    export SDKROOT="$MACOS_27_SDK"
  fi
fi

export SWIFTPM_MODULECACHE_OVERRIDE="$BUILD_DIR/ModuleCache"
export CLANG_MODULE_CACHE_PATH="$BUILD_DIR/ModuleCache"

"$SWIFT_EXECUTABLE" build \
  --package-path "$PROJECT_DIR" \
  --scratch-path "$BUILD_DIR" \
  --disable-sandbox \
  -debug-info-format none \
  -c release

BUILT_EXECUTABLE="$BUILD_DIR/release/QuotaGlow"
if $USES_MACOS_27_SDK; then
  MACOS_27_EXECUTABLE="$BUILD_DIR/QuotaGlow.macos27"
  vtool \
    -set-build-version macos 13.0 27.0 \
    -replace \
    -output "$MACOS_27_EXECUTABLE" \
    "$BUILT_EXECUTABLE"
  BUILT_EXECUTABLE="$MACOS_27_EXECUTABLE"
fi

mkdir -p "$APP_DIR/Contents/MacOS"
install -m 755 "$BUILT_EXECUTABLE" "$APP_DIR/Contents/MacOS/QuotaGlow"
install -m 644 "$PROJECT_DIR/Info.plist" "$APP_DIR/Contents/Info.plist"

codesign --force --sign - "$APP_DIR"
print -r -- "$APP_DIR"
