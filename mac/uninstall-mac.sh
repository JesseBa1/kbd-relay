#!/bin/bash
# 卸载 kbd-relay Mac 端：停服务、删 LaunchAgent、删提示音脚本。
set -uo pipefail
cd "$(dirname "$0")"

LA="$HOME/Library/LaunchAgents"
SOUND_DIR="$HOME/Library/Application Support/kbdsend"

echo "==> 停止服务"
launchctl bootout "gui/$(id -u)/com.local.kbdsend"       2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.local.kbdsend.sound" 2>/dev/null || true

echo "==> 删除启动项"
rm -f "$LA/com.local.kbdsend.plist" "$LA/com.local.kbdsend.sound.plist"
rm -rf "$SOUND_DIR"

echo "==> 完成"
echo
echo "日志保留在 ~/Library/Logs/，需要的话手动删："
echo "  rm ~/Library/Logs/kbdsend.log ~/Library/Logs/kbdsend-sound.log"
echo
echo "辅助功能授权项会留在系统设置里，可在"
echo "  系统设置 › 隐私与安全性 › 辅助功能"
echo "手动移除 kbdsend。"
