#!/bin/bash
# 双击这个文件即可启动（会打开终端窗口）
cd "$(dirname "$0")"

HOST="${1:-${KBDSEND_HOST:-}}"
if [ -z "$HOST" ]; then
    printf "Windows 的地址（Tailscale IP 或局域网 IP）: "
    read -r HOST
fi
if [ -z "$HOST" ]; then
    echo "没有地址，退出。"
    read -r _
    exit 1
fi

if [ ! -x ./kbdsend ]; then
    echo "还没编译，正在编译..."
    ./build.sh || { echo; echo "编译失败，按回车关闭"; read; exit 1; }
fi

echo
echo "目标 Windows: $HOST"
echo "按 ⌃⌥Space 开始/停止接管。关闭此窗口即退出。"
echo

./kbdsend --host "$HOST"
echo
echo "已退出。按回车关闭窗口。"
read
