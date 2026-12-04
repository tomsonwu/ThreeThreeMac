#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/ThreeThree.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"

if [ ! -f "$ROOT_DIR/Resources/files/dataset.db" ] || [ ! -f "$ROOT_DIR/Resources/files/default90.png" ]; then
  echo "[1/4] Generating default placeholder assets..."
  python3 "$ROOT_DIR/Resources/generate_assets.py"
else
  echo "[1/4] Using existing dataset.db and default90.png..."
fi

echo "[2/4] Running unit tests..."
mkdir -p "$DIST_DIR"
swiftc -parse-as-library \
  -lsqlite3 \
  "$ROOT_DIR/Sources/TTConfig.swift" \
  "$ROOT_DIR/Sources/TTCore.swift" \
  "$ROOT_DIR/Sources/TTFreq.swift" \
  "$ROOT_DIR/Sources/TTStateMachine.swift" \
  "$ROOT_DIR/Tests/TTTests.swift" \
  -o "$DIST_DIR/TTTests"
"$DIST_DIR/TTTests"
rm -f "$DIST_DIR/TTTests"

echo "[3/4] Compiling ThreeThree.app (InputMethodKit)..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR/files"

swiftc -parse-as-library -O \
  -framework Cocoa \
  -framework InputMethodKit \
  -framework Carbon \
  -lsqlite3 \
  "$ROOT_DIR/Sources/TTConfig.swift" \
  "$ROOT_DIR/Sources/TTCore.swift" \
  "$ROOT_DIR/Sources/TTFreq.swift" \
  "$ROOT_DIR/Sources/SpriteSheet.swift" \
  "$ROOT_DIR/Sources/TTStateMachine.swift" \
  "$ROOT_DIR/Sources/TTPanel.swift" \
  "$ROOT_DIR/Sources/TTInputController.swift" \
  "$ROOT_DIR/Sources/AppDelegate.swift" \
  -o "$MACOS_DIR/ThreeThree"

cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"
cp "$ROOT_DIR/Resources/icon.tiff" "$RES_DIR/icon.tiff"
cp "$ROOT_DIR/Resources/files/dataset.db" "$RES_DIR/files/dataset.db"
cp "$ROOT_DIR/Resources/files/default90.png" "$RES_DIR/files/default90.png"

codesign --force --deep --sign - "$APP_DIR"

echo "[4/4] Packaging ThreeThreeMac.zip..."
rm -f "$DIST_DIR/ThreeThreeMac.zip"
(cd "$DIST_DIR" && zip -r -q "$DIST_DIR/ThreeThreeMac.zip" "ThreeThree.app")
(cd "$ROOT_DIR" && zip -r -q "$DIST_DIR/ThreeThreeMac.zip" Sources Resources Tests build.sh README.md)

echo "Build complete: $APP_DIR"
echo "Archive: $DIST_DIR/ThreeThreeMac.zip"
