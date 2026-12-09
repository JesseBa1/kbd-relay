# 线协议（8 字节定长 UDP）

低延迟优先：**无握手、无重传、无 ack**，每个事件一个 UDP 包。

```
偏移  长度  类型        含义
0     1     u8          魔数 0x4B ('K')
1     1     u8          类型，见下表
2     2     u16 (LE)    a
4     2     i16 (LE)    b
6     2     i16 (LE)    c
```

| type | 名称 | a | b | c |
|---|---|---|---|---|
| 1 | KEY | PC 扫描码 | bit0=1 表示抬起，bit1=1 表示扩展键(E0) | 0 |
| 2 | MOUSEMOVE | 0 | dx | dy |
| 3 | MOUSEBTN | 1=左 2=右 3=中 | 1=按下 0=抬起 | 0 |
| 4 | WHEEL | 0 | 滚动量（120 的倍数） | 1=横向滚动 |
| 5 | RELEASEALL | 0 | 0 | 0 |
| 6 | PING | 0 | 0 | 0 |
| 7 | PONG | 0 | 0 | 0 |

要点：

- 传的是 **PC Set-1 扫描码**，不是字符。所以 Windows 上的输入法、键盘布局、Shift 状态全部由 Windows 自己决定，中文输入完全正常。
- `RELEASEALL` 用于断开/切换时清除「粘键」。
- PING 每秒一次，Windows 回 PONG；Mac 端 5 秒收不到 PONG 会自动退回本机键盘，避免 WiFi 掉线把键盘锁死。
