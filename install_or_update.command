#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [ -d "$SCRIPT_DIR/ThreeThree.app" ]; then
  SRC_APP="$SCRIPT_DIR/ThreeThree.app"
elif [ -d "$SCRIPT_DIR/dist/ThreeThree.app" ]; then
  SRC_APP="$SCRIPT_DIR/dist/ThreeThree.app"
else
  echo "❌ 找不到 ThreeThree.app，請先執行 ./build.sh 編譯。"
  exit 1
fi

DEST_DIR="$HOME/Library/Input Methods"
DEST_APP="$DEST_DIR/ThreeThree.app"

echo "正在安裝／更新三三輸入法..."
killall -9 ThreeThree 2>/dev/null || true
sleep 0.5

mkdir -p "$DEST_DIR"
rm -rf "$DEST_APP"
cp -R "$SRC_APP" "$DEST_APP"
xattr -dr com.apple.quarantine "$DEST_APP" 2>/dev/null || true

echo ""
echo "✅ 安裝／更新完成！"
echo "首次安裝請登出並重新登入 macOS，然後到「系統設定 → 鍵盤 → 輸入方式」加入「三三輸入法」。"
echo "請將自備的 dataset.db 與 default90.png 放入：~/Library/Application Support/ThreeThree/"
echo ""
read -n 1 -s -r -p "按任意鍵關閉此視窗..."
