#!/bin/bash
# 编译 kbdsend。只需编译一次——重新编译会让 macOS 认为这是新程序，辅助功能授权要重新给。
set -euo pipefail
cd "$(dirname "$0")"

echo "==> 编译 kbdsend"
swiftc -O -o kbdsend kbdsend.swift
codesign --force --sign - --identifier com.local.kbdsend kbdsend 2>/dev/null || true

echo "==> 完成：$(pwd)/kbdsend"
echo
echo "下一步："
echo "  1) ./kbdsend --check           # 申请「辅助功能」权限"
echo "  2) 在 Windows 上双击 start-receiver.bat"
echo "  3) ./kbdsend --selftest        # 先在记事本里看到 hello from mac 就说明通了"
