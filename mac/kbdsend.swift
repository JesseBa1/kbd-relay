// kbdsend — 把本机键盘/触摸板转发到局域网 Windows（PC 扫描码 + UDP）
//
// 用法：
//   ./kbdsend --check                检查辅助功能权限（会弹系统对话框）
//   ./kbdsend --host <ip>            正常启动，⌃⌥Space 切换 接管/放回 本机
//   ./kbdsend --host <ip> --selftest 只发包不抓键，验证 Windows 端是否收到
//
// 设计目标是低延迟：事件回调里只做一次 sendto，无内存分配、无队列、无锁竞争。

import Foundation
import CoreGraphics
import ApplicationServices
import Darwin

// MARK: - 配置

struct Config {
    var host = ""              // 必需，由 --host 指定
    var port: UInt16 = 45789
    var cmdToCtrl = false      // 默认 ⌘ -> ⊞(Win)，⌥ -> Alt；打开后 ⌘ -> Ctrl
    var mouseScale = 1.0
    var scrollStep = 20.0      // 触摸板滚动多少像素算一格滚轮
}

var cfg = Config()

// MARK: - 线协议

let MAGIC: UInt8 = 0x4B

struct Pkt {
    var magic: UInt8 = 0x4B
    var type: UInt8
    var a: UInt16
    var b: Int16
    var c: Int16
}

enum Mt: UInt8 {
    case key = 1
    case move = 2
    case btn = 3
    case wheel = 4
    case releaseAll = 5
    case ping = 6
    case pong = 7
}

// MARK: - 键位表：macOS virtual keycode -> (PC 扫描码, 是否扩展键)

let keyMap: [Int64: (UInt16, Bool)] = [
    0x00: (0x1E, false), // A
    0x01: (0x1F, false), // S
    0x02: (0x20, false), // D
    0x03: (0x21, false), // F
    0x04: (0x23, false), // H
    0x05: (0x22, false), // G
    0x06: (0x2C, false), // Z
    0x07: (0x2D, false), // X
    0x08: (0x2E, false), // C
    0x09: (0x2F, false), // V
    0x0A: (0x56, false), // ISO 段键
    0x0B: (0x30, false), // B
    0x0C: (0x10, false), // Q
    0x0D: (0x11, false), // W
    0x0E: (0x12, false), // E
    0x0F: (0x13, false), // R
    0x10: (0x15, false), // Y
    0x11: (0x14, false), // T
    0x12: (0x02, false), // 1
    0x13: (0x03, false), // 2
    0x14: (0x04, false), // 3
    0x15: (0x05, false), // 4
    0x16: (0x07, false), // 6
    0x17: (0x06, false), // 5
    0x18: (0x0D, false), // =
    0x19: (0x0A, false), // 9
    0x1A: (0x08, false), // 7
    0x1B: (0x0C, false), // -
    0x1C: (0x09, false), // 8
    0x1D: (0x0B, false), // 0
    0x1E: (0x1B, false), // ]
    0x1F: (0x18, false), // O
    0x20: (0x16, false), // U
    0x21: (0x1A, false), // [
    0x22: (0x17, false), // I
    0x23: (0x19, false), // P
    0x24: (0x1C, false), // Return
    0x25: (0x26, false), // L
    0x26: (0x24, false), // J
    0x27: (0x28, false), // '
    0x28: (0x25, false), // K
    0x29: (0x27, false), // ;
    0x2A: (0x2B, false), // backslash
    0x2B: (0x33, false), // ,
    0x2C: (0x35, false), // /
    0x2D: (0x31, false), // N
    0x2E: (0x32, false), // M
    0x2F: (0x34, false), // .
    0x30: (0x0F, false), // Tab
    0x31: (0x39, false), // Space
    0x32: (0x29, false), // `
    0x33: (0x0E, false), // Delete
    0x35: (0x01, false), // Escape
    0x39: (0x3A, false), // CapsLock

    // 数字小键盘
    0x41: (0x53, false), // KP .
    0x43: (0x37, false), // KP *
    0x45: (0x4E, false), // KP +
    0x47: (0x45, false), // KP Clear -> NumLock
    0x4B: (0x35, true),  // KP /
    0x4C: (0x1C, true),  // KP Enter
    0x4E: (0x4A, false), // KP -
    0x52: (0x52, false), // KP 0
    0x53: (0x4F, false), // KP 1
    0x54: (0x50, false), // KP 2
    0x55: (0x51, false), // KP 3
    0x56: (0x4B, false), // KP 4
    0x57: (0x4C, false), // KP 5
    0x58: (0x4D, false), // KP 6
    0x59: (0x47, false), // KP 7
    0x5B: (0x48, false), // KP 8
    0x5C: (0x49, false), // KP 9

    // 功能键
    0x60: (0x3F, false), // F5
    0x61: (0x40, false), // F6
    0x62: (0x41, false), // F7
    0x63: (0x3D, false), // F3
    0x64: (0x42, false), // F8
    0x65: (0x43, false), // F9
    0x67: (0x57, false), // F11
    0x69: (0x64, false), // F13
    0x6A: (0x67, false), // F16
    0x6B: (0x65, false), // F14
    0x6D: (0x44, false), // F10
    0x6F: (0x58, false), // F12
    0x71: (0x66, false), // F15
    0x76: (0x3E, false), // F4
    0x78: (0x3C, false), // F2
    0x7A: (0x3B, false), // F1

    // 编辑/方向键（扩展）
    0x72: (0x52, true),  // Help / Insert
    0x73: (0x47, true),  // Home
    0x74: (0x49, true),  // PageUp
    0x75: (0x53, true),  // ForwardDelete
    0x77: (0x4F, true),  // End
    0x79: (0x51, true),  // PageDown
    0x7B: (0x4B, true),  // Left
    0x7C: (0x4D, true),  // Right
    0x7D: (0x50, true),  // Down
    0x7E: (0x48, true),  // Up
]

// MARK: - 转发器

final class Relay {
    var sock: Int32 = -1
    var target = sockaddr_in()
    var active = false
    var tap: CFMachPort?
    var lastFlags = CGEventFlags()
    // 接管瞬间已经按下的修饰键：它们的抬起事件必须放回 macOS，否则本机会卡住 Ctrl/Option
    var passthroughMods: Set<UInt64> = []
    var lastPong = Date()
    var scrollAcc: Double = 0
    var sentCount: UInt64 = 0

    private let lock = NSLock()

    // 低延迟核心：栈上组包 + 一次 sendto
    @inline(__always)
    func send(_ t: Mt, _ a: UInt16 = 0, _ b: Int16 = 0, _ c: Int16 = 0) {
        var p = Pkt(type: t.rawValue, a: a, b: b, c: c)
        var tgt = target
        withUnsafeBytes(of: &p) { raw in
            withUnsafePointer(to: &tgt) { ap in
                ap.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    _ = sendto(sock, raw.baseAddress, 8, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        sentCount &+= 1
    }

    func setActive(_ on: Bool, reason: String) {
        lock.lock()
        let changed = (active != on)
        active = on
        if on {
            // 记录切换瞬间仍按着的修饰键
            passthroughMods = []
            for bit in [CGEventFlags.maskShift, .maskControl, .maskAlternate, .maskCommand]
            where lastFlags.contains(bit) {
                passthroughMods.insert(bit.rawValue)
            }
        } else {
            passthroughMods = []
        }
        lock.unlock()
        guard changed else { return }
        if !on { send(.releaseAll) }
        fputs(on ? "▶ 已接管：键盘/触摸板 → Windows（按 ⌃⌥Space 放回）\n"
                 : "◀ 已放回：键盘/触摸板 → 本机（\(reason)）\n", stderr)
    }

    func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        // 事件 tap 被系统因超时禁用时必须立刻重开，否则键盘会“失灵”
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return pass
        }

        // 手势事件（双指捏合 / 旋转 / 三指滑动）：type 29
        // 接管期间必须吞掉，否则 macOS 会拿捏合去缩放当前窗口
        if type.rawValue == 29 {
            return active ? nil : pass
        }

        switch type {
        case .keyDown, .keyUp:
            let kc = event.getIntegerValueField(.keyboardEventKeycode)

            // 切换热键：⌃⌥Space
            if kc == 0x31,
               event.flags.contains(.maskControl),
               event.flags.contains(.maskAlternate) {
                if type == .keyDown {
                    setActive(!active, reason: "热键")
                }
                return nil
            }

            guard active else { return pass }
            guard let m = keyMap[kc] else { return nil }   // 未知键吞掉，避免本机重复输入

            var flags: Int16 = (type == .keyUp) ? 1 : 0
            if m.1 { flags |= 2 }
            send(.key, m.0, flags, 0)
            return nil

        case .flagsChanged:
            let f = event.flags
            let changed = f.rawValue ^ lastFlags.rawValue
            lastFlags = f
            guard active else { return pass }

            // 修饰键按“位变化”处理，比逐键翻转更抗丢事件
            let fams: [(CGEventFlags, UInt16, Bool)] = [
                (.maskShift,     0x2A, false),
                (.maskControl,   0x1D, false),
                (.maskAlternate, 0x38, false),
                (.maskCommand,   cfg.cmdToCtrl ? 0x1D : 0x5B, !cfg.cmdToCtrl),
            ]
            var letMacSee = false
            for (bit, code, ext) in fams where (changed & bit.rawValue) != 0 {
                let down = (f.rawValue & bit.rawValue) != 0
                if passthroughMods.contains(bit.rawValue) {
                    // 这个修饰键是本机按下后才进入接管的，松手必须让 macOS 看到
                    if !down { passthroughMods.remove(bit.rawValue) }
                    letMacSee = true
                    continue
                }
                var flags: Int16 = down ? 0 : 1
                if ext { flags |= 2 }
                send(.key, code, flags, 0)
            }
            return letMacSee ? pass : nil

        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            guard active else { return pass }
            let dx = event.getIntegerValueField(.mouseEventDeltaX)
            let dy = event.getIntegerValueField(.mouseEventDeltaY)
            if dx == 0 && dy == 0 { return nil }
            let sx = clamp16(Double(dx) * cfg.mouseScale)
            let sy = clamp16(Double(dy) * cfg.mouseScale)
            send(.move, 0, sx, sy)
            return nil

        case .leftMouseDown:
            guard active else { return pass }; send(.btn, 1, 1); return nil
        case .leftMouseUp:
            guard active else { return pass }; send(.btn, 1, 0); return nil
        case .rightMouseDown:
            guard active else { return pass }; send(.btn, 2, 1); return nil
        case .rightMouseUp:
            guard active else { return pass }; send(.btn, 2, 0); return nil
        case .otherMouseDown:
            guard active else { return pass }; send(.btn, 3, 1); return nil
        case .otherMouseUp:
            guard active else { return pass }; send(.btn, 3, 0); return nil

        case .scrollWheel:
            guard active else { return pass }
            let dy = Double(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1))
            let dx = Double(event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2))
            if dx != 0 {
                let notches = Int16((dx / cfg.scrollStep).rounded())
                if notches != 0 { send(.wheel, 0, clamp16(Double(notches) * 120), 1) }
            }
            scrollAcc += dy
            if abs(scrollAcc) >= cfg.scrollStep {
                let notches = scrollAcc / cfg.scrollStep
                scrollAcc -= notches * cfg.scrollStep
                send(.wheel, 0, clamp16(notches * 120), 0)
            }
            return nil

        default:
            return pass
        }
    }
}

@inline(__always)
func clamp16(_ v: Double) -> Int16 {
    if v > 32000 { return 32000 }
    if v < -32000 { return -32000 }
    return Int16(v.rounded())
}

// MARK: - 全局回调

let relay = Relay()

let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    relay.handle(type: type, event: event)
}

// MARK: - 网络

func resolveTarget(_ host: String, _ port: UInt16) -> sockaddr_in? {
    var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_DGRAM,
                         ai_protocol: IPPROTO_UDP, ai_addrlen: 0,
                         ai_canonname: nil, ai_addr: nil, ai_next: nil)
    var res: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(host, String(port), &hints, &res) == 0, let r = res else { return nil }
    defer { freeaddrinfo(res) }
    return r.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
}

func openSocket(_ target: inout sockaddr_in) -> Int32? {
    let s = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
    guard s >= 0 else { return nil }

    var local = sockaddr_in()
    local.sin_family = sa_family_t(AF_INET)
    local.sin_port = 0
    local.sin_addr.s_addr = INADDR_ANY
    let br = withUnsafePointer(to: &local) { ap in
        ap.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            bind(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    guard br == 0 else { close(s); return nil }

    var tv = timeval(tv_sec: 0, tv_usec: 400_000)
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

    target = resolveTarget(cfg.host, cfg.port) ?? sockaddr_in()
    return s
}

func startReceiver(_ sock: Int32) {
    let th = Thread {
        var buf = [UInt8](repeating: 0, count: 64)
        var from = sockaddr()
        var flen = socklen_t(MemoryLayout<sockaddr>.size)
        while true {
            let n = recvfrom(sock, &buf, buf.count, 0, &from, &flen)
            if n >= 2 && buf[0] == MAGIC && buf[1] == Mt.pong.rawValue {
                relay.lastPong = Date()
            }
        }
    }
    th.name = "kbdrecv"
    th.start()
}

func startWatchdog() {
    let th = Thread {
        while true {
            Thread.sleep(forTimeInterval: 0.5)
            guard relay.active else { relay.lastPong = Date(); continue }
            relay.send(.ping)
            if Date().timeIntervalSince(relay.lastPong) > 3.0 {
                relay.setActive(false, reason: "Windows 无响应")
            }
        }
    }
    th.name = "kbdwatchdog"
    th.start()
}

// MARK: - 权限

func ensureTrusted(prompt: Bool) -> Bool {
    let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
    let opts = [key: prompt] as CFDictionary
    return AXIsProcessTrustedWithOptions(opts)
}

// MARK: - 自检（不抓键，只发一串按键）

func selfTest() -> Never {
    guard let s = openSocket(&relay.target) else {
        fputs("无法创建 socket\n", stderr); exit(1)
    }
    relay.sock = s
    defer { relay.send(.releaseAll); close(s) }

    let text: [(UInt16, Bool)] = [
        (0x23, false), (0x12, false), (0x26, false), (0x26, false), (0x18, false), // h e l l o
        (0x39, false),                                                            // space
        (0x21, false), (0x13, false), (0x18, false), (0x32, false),               // f r o m
        (0x39, false),                                                            // space
        (0x32, false), (0x1E, false), (0x2E, false),                              // m a c
    ]
    for (code, ext) in text {
        var f: Int16 = 0; if ext { f |= 2 }
        relay.send(.key, code, f, 0)
        usleep(20_000)
        relay.send(.key, code, f | 1, 0)
        usleep(20_000)
    }
    fputs("已向 \(cfg.host):\(cfg.port) 发送 2 组按键，共 \(relay.sentCount) 包\n", stderr)
    exit(0)
}

// MARK: - 参数

func parseArgs() {
    var args = Array(CommandLine.arguments.dropFirst())
    var mode = "run"
    while !args.isEmpty {
        let a = args.removeFirst()
        switch a {
        case "--host":      if let v = args.first { cfg.host = v; args.removeFirst() }
        case "--port":      if let v = args.first { cfg.port = UInt16(v) ?? cfg.port; args.removeFirst() }
        case "--cmd-to-ctrl": cfg.cmdToCtrl = true
        case "--mouse-scale": if let v = args.first { cfg.mouseScale = Double(v) ?? 1.0; args.removeFirst() }
        case "--scroll-step": if let v = args.first { cfg.scrollStep = Double(v) ?? 20.0; args.removeFirst() }
        case "--check":     mode = "check"
        case "--selftest":  mode = "selftest"
        case "--help", "-h":
            print("""
            kbdsend — Mac 键盘/触摸板转发到 Windows

              --host <ip>        目标 Windows 地址（必需，IP 或主机名）
              --port <n>         端口（默认 45789）
              --check            检查并申请辅助功能权限
              --selftest         只发测试按键，验证 Windows 端（需配合 --host）
              --cmd-to-ctrl      ⌘ 映射为 Ctrl（默认 ⌘ 映射为 Win 键）
              --mouse-scale <f>  鼠标灵敏度倍率（默认 1.0）

            ⌃⌥Space 在「接管 Windows / 用回本机」之间切换。
            """)
            exit(0)
        default: break
        }
    }

    // 除 --check 外都必须知道目标地址
    if mode != "check" && cfg.host.isEmpty {
        fputs("缺少 --host：请指定 Windows 的地址，例如 --host 100.x.y.z\n", stderr)
        exit(64)
    }

    switch mode {
    case "check":
        let ok = ensureTrusted(prompt: true)
        print(ok ? "✅ 已有辅助功能权限" : "⚠️ 尚未授权：请到 系统设置 › 隐私与安全性 › 辅助功能 勾选「终端」或 kbdsend")
        exit(ok ? 0 : 1)
    case "selftest":
        selfTest()
    default:
        break
    }
}

// MARK: - main

parseArgs()

guard ensureTrusted(prompt: true) else {
    fputs("""
    ⚠️ 缺少「辅助功能」权限，无法抓取键盘。
       请到 系统设置 › 隐私与安全性 › 辅助功能 里勾选运行本程序的「终端」。
       授权后重新运行即可。
    """, stderr)
    exit(2)
}

guard let s = openSocket(&relay.target) else {
    fputs("无法创建 UDP socket\n", stderr); exit(1)
}
relay.sock = s

var mask: CGEventMask = 0
for t in [CGEventType.keyDown, .keyUp, .flagsChanged,
          .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
          .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
          .otherMouseDown, .otherMouseUp, .scrollWheel,
          CGEventType(rawValue: 29)!] {
    mask |= CGEventMask(1) << CGEventMask(t.rawValue)
}

guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                  place: .headInsertEventTap,
                                  options: .defaultTap,
                                  eventsOfInterest: mask,
                                  callback: tapCallback,
                                  userInfo: nil) else {
    fputs("事件 tap 创建失败（通常是缺少辅助功能权限）\n", stderr)
    exit(2)
}
relay.tap = tap

startReceiver(s)
startWatchdog()

signal(SIGINT) { _ in
    relay.send(.releaseAll)
    exit(0)
}

let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

fputs("""
就绪：目标 \(cfg.host):\(cfg.port)
      ⌃⌥Space 切换接管 / 放回本机
      ⌘ → \(cfg.cmdToCtrl ? "Ctrl" : "Win 键")，⌥ → Alt，Ctrl → Ctrl
""", stderr)

CFRunLoopRun()
