#!/usr/bin/env bash
# 构建 release 版 Nativee 并安装/覆盖到 /Applications。
# 每次功能更新后运行,使本机启动台里的 app 即为最新版本。
#
# 用法:  ./scripts/install.sh          构建并安装
#        ./scripts/install.sh --open   构建、安装并启动
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="Nativee.app"
BUILT="build/macos/Build/Products/Release/${APP_NAME}"
DEST="/Applications/${APP_NAME}"

echo "▸ flutter build macos --release"
flutter build macos --release

echo "▸ 退出正在运行的 Nativee(若有)"
osascript -e 'quit app "Nativee"' 2>/dev/null || true

echo "▸ 安装到 ${DEST}"
rm -rf "$DEST"
ditto "$BUILT" "$DEST"

# 刷新 Launch Services 缓存(图标/元数据)
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[ -x "$LSREGISTER" ] && "$LSREGISTER" -f "$DEST" 2>/dev/null || true

echo "✓ 已安装最新版本:"
ls -l "$DEST/Contents/MacOS/Nativee"

if [ "${1:-}" = "--open" ]; then
  open "$DEST"
  echo "✓ 已启动 ${DEST}"
fi
