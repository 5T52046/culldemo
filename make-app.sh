#!/bin/bash
# 把 SwiftPM 可执行文件组装成一个可双击运行的 .app
set -euo pipefail

cd "$(dirname "$0")"

CONFIG="${1:-release}"
APP="CullDemo.app"

echo "==> 编译 ($CONFIG)"
swift build -c "$CONFIG"

BIN="$(swift build -c "$CONFIG" --show-bin-path)/CullDemo"

echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/CullDemo"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# 自签名，避免每次运行都弹系统校验
codesign --force --deep --sign - "$APP" 2>/dev/null || echo "（跳过签名）"

echo "==> 完成：$(pwd)/$APP"