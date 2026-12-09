#!/bin/bash
# 切换提示音：监听 kbdsend 的日志，接管时响一声上行音、放回时响一声下行音。
# 独立于 kbdsend 本体运行，不重编译、不影响辅助功能授权。

LOG="${KBDSEND_LOG:-$HOME/Library/Logs/kbdsend.log}"
AFPLAY=/usr/bin/afplay
TAIL=/usr/bin/tail
UP=/System/Library/Sounds/Ping.aiff     # 接管 → 清脆上挑
DOWN=/System/Library/Sounds/Pop.aiff    # 放回 → 低沉短促

# 日志暂时不存在时等它出现（最多 30 秒）
for _ in $(seq 1 30); do
    [ -f "$LOG" ] && break
    sleep 1
done

exec "$TAIL" -n 0 -F "$LOG" 2>/dev/null | while IFS= read -r line; do
    case "$line" in
        *已接管*) "$AFPLAY" "$UP" 2>/dev/null & ;;
        *已放回*) "$AFPLAY" "$DOWN" 2>/dev/null & ;;
    esac
done
