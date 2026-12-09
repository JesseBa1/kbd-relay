#!/bin/bash
# kbd-relay Mac 端一键安装：
#   1) 编译 kbdsend（如果还没编译）
#   2) 把提示音脚本装到 ~/Library/Application Support/kbdsend/
#   3) 写两个 LaunchAgent 并加载（登录自启 + 崩溃重启）
#
# 用法： ./install-mac.sh <Windows 的地址>
#   例：  ./install-mac.sh 100.75.152.72
set -euo pipefail
cd "$(dirname "$0")"

BIN="$PWD/kbdsend"
LA="$HOME/Library/LaunchAgents"
SOUND_DIR="$HOME/Library/Application Support/kbdsend"
LOG="$HOME/Library/Logs/kbdsend.log"

echo "==> kbd-relay Mac 端安装"
echo

HOST="${1:-}"
if [ -z "$HOST" ]; then
    printf "Windows 的地址（推荐填 Tailscale IP，例如 100.x.y.z）: "
    read -r HOST
fi
if [ -z "$HOST" ]; then
    echo "没有地址，退出。" >&2
    exit 1
fi

if [ ! -x "$BIN" ]; then
    echo "==> 编译 kbdsend"
    ./build.sh
fi

echo "==> 安装提示音脚本"
mkdir -p "$SOUND_DIR"
cp -f toggle-sound.sh "$SOUND_DIR/toggle-sound.sh"
chmod 755 "$SOUND_DIR/toggle-sound.sh"

echo "==> 写入 LaunchAgent"
mkdir -p "$LA"

cat > "$LA/com.local.kbdsend.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>com.local.kbdsend</string>
    <key>ProgramArguments</key>
    <array>
        <string>$BIN</string>
        <string>--host</string>
        <string>$HOST</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>ThrottleInterval</key><integer>10</integer>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
    <key>StandardOutPath</key><string>$LOG</string>
    <key>StandardErrorPath</key><string>$LOG</string>
    <key>EnvironmentVariables</key>
    <dict><key>NSUnbufferedIO</key><string>YES</string></dict>
</dict>
</plist>
PLIST

cat > "$LA/com.local.kbdsend.sound.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>com.local.kbdsend.sound</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SOUND_DIR/toggle-sound.sh</string>
    </array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><true/>
    <key>ThrottleInterval</key><integer>10</integer>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
    <key>StandardOutPath</key><string>$HOME/Library/Logs/kbdsend-sound.log</string>
    <key>StandardErrorPath</key><string>$HOME/Library/Logs/kbdsend-sound.log</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>NSUnbufferedIO</key><string>YES</string>
        <key>KBDSEND_LOG</key><string>$LOG</string>
    </dict>
</dict>
</plist>
PLIST

chmod 644 "$LA/com.local.kbdsend.plist" "$LA/com.local.kbdsend.sound.plist"
plutil -lint "$LA/com.local.kbdsend.plist" "$LA/com.local.kbdsend.sound.plist" >/dev/null
echo "    OK"

echo "==> 加载服务"
launchctl bootout "gui/$(id -u)/com.local.kbdsend"        2>/dev/null || true
launchctl bootout "gui/$(id -u)/com.local.kbdsend.sound"  2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$LA/com.local.kbdsend.plist"
launchctl bootstrap "gui/$(id -u)" "$LA/com.local.kbdsend.sound.plist"
sleep 3

echo
echo "==== 结果 ===="
if grep -q "缺少「辅助功能」权限" "$LOG" 2>/dev/null; then
    cat <<'TIP'
⚠️  还缺「辅助功能」权限，现在去开：

    系统设置 › 隐私与安全性 › 辅助功能  →  勾上 kbdsend
    （如果列表里没有，点下面的「+」，按 ⌘⇧G 粘贴这个路径：）

    然后重新跑一次本脚本，或执行：
      launchctl kickstart -k gui/$(id -u)/com.local.kbdsend

TIP
elif grep -q "就绪" "$LOG" 2>/dev/null; then
    echo "✅ 服务已就绪，目标 $HOST"
    echo "   按 ⌃⌥Space 接管（叮）／再按放回（咚）"
else
    echo "日志里还没看到结果，手动看："
    echo "  tail -20 $LOG"
fi

echo
echo "日志： $LOG"
echo "卸载： ./uninstall-mac.sh"
