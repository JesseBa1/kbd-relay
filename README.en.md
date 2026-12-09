# kbd-relay

[中文](README.md) · **English** · [日本語](README.ja.md) · [한국어](README.ko.md) · [Português](README.pt-BR.md)

Use your **Mac's keyboard and trackpad** to drive a **Windows PC** on the same LAN or Tailscale network.

Nothing gets installed on Windows — only PowerShell, which ships with the OS. One double-click on a `.bat` and it runs.

```
┌──────────────── Mac ────────────────┐          ┌──────────── Windows ────────────┐
│  keyboard / trackpad                │          │                                 │
│        │                            │          │                                 │
│        ▼  CGEventTap (Accessibility)│          │                                 │
│   kbdsend  ─── 8-byte UDP ──────────┼─────────▶│  kbdrecv.ps1                    │
│        ▲                            │  :45789  │        │                        │
│        └──── PONG heartbeat (0.5s) ─┼──────────│        ▼ SendInput (scancodes)  │
└─────────────────────────────────────┘          └─────────────────────────────────┘
     launchd agent                                    scheduled task (highest privileges)
```

## Features

- **Low latency**: measured round trip **2.4 ms** on a local network; end-to-end key latency under 5 ms
- **Zero install on Windows**: no driver, no service — just a PowerShell script
- **Physical scancodes, not characters**: IMEs, keyboard layouts and capitalisation are handled by Windows itself
- **Both sides auto-start at login**: LaunchAgent on macOS, scheduled task on Windows
- **Self-healing**: if the link drops for 3 seconds the keyboard returns to the Mac, with no stuck keys
- **Audible feedback**: a high "ping" when taking over, a low "pop" when handing back

---

# 1. Requirements

> This is the most important section. If anything here is missing, it will not work.

## 1.1 macOS side

| Item | Requirement | Notes |
|---|---|---|
| OS | **macOS 13 or newer** | Developed and verified on **macOS 15.7.9** |
| CPU | Intel or Apple Silicon | Verified on an Intel Mac |
| Toolchain | **Xcode Command Line Tools** | Needed only to compile: `xcode-select --install` |
| Permission ① | **Accessibility** | Required to capture global key events. Without it the toggle works but nothing is typed |
| Permission ② | **Local Network** (macOS 15+) | See the gotcha below |
| Network | Must reach the Windows PC | **Tailscale strongly recommended** |

## 1.2 Windows side

| Item | Requirement | Notes |
|---|---|---|
| OS | **Windows 10 / 11** | Verified on Windows 11 |
| PowerShell | **5.1 or newer** | Ships with Windows, **nothing to install** |
| Privileges | **Administrator, once** | Only while creating the scheduled task; no UAC prompts afterwards |
| Port | **UDP 45789 inbound** | The installer adds the firewall rule automatically |
| Power | **Disable sleep / hibernate** | A sleeping PC receives nothing |
| Session | **Must log in to the desktop** | The task triggers at logon; a locked screen is not enough |
| Antivirus | Allow PowerShell and UDP 45789 | Some suites block them |

## 1.3 Network

| Item | Requirement |
|---|---|
| Reachability | Same LAN, **or** the same Tailscale tailnet |
| Port | UDP **45789** |
| Latency | Measured avg 2.4 ms (min 1.9 / max 5.3); Wi-Fi occasionally spikes to 10–16 ms, harmless for typing |
| Bandwidth | 8 bytes per event — about 1 KB/s at full mouse speed |

## 1.4 ⚠️ The macOS 15 "Local Network" gotcha

macOS 15 introduced a **Local Network privacy switch** with a behaviour that is very hard to diagnose on your own:

> **A bare binary launched by launchd has its traffic to `192.168.x.x` silently blocked.**

Symptoms:

- Pressing `⌃⌥Space` **does beep** (so the hotkey is captured)
- But the log shows `◀ 已放回（Windows 无响应）` every 3 seconds
- `nettop -P -x -l 1 -p <pid>` reports `bytes_in / bytes_out = 0`
  — **not a single packet left the machine**
- Ticking the app under *Privacy & Security › Local Network* **does not help**; the system log says
  `Failed to find <bundle-id> in LaunchServices` / `Failed to find UUIDs`
  — it cannot resolve the identity of a bare binary

**This project's workaround: point the background service at the Tailscale address (`100.x.y.z`).**
Traffic over the utun interface is not classified as "local network", so the switch does not apply.
Latency is about the same (~3 ms).

**Therefore: installing Tailscale on both machines and signing in to the same account is a hard
prerequisite for the default (background) setup.**

> Running manually in a terminal (`./run.command`) usually avoids this, because the permission is
> attributed to the terminal. Using the Tailscale address everywhere is still recommended.

## 1.5 Pre-flight checklist

```
Mac
[ ] Xcode Command Line Tools installed (xcode-select -p prints a path)
[ ] Tailscale installed and signed in; tailscale status lists the Windows PC
[ ] You know the Windows PC's Tailscale IP (100.x.y.z)

Windows
[ ] Windows 10 / 11
[ ] Power & sleep set to "Never"
[ ] You are ready to click one UAC prompt as administrator

Network
[ ] ping <Windows Tailscale IP> works from the Mac
[ ] UDP 45789 is not taken by another program
```

---

# 2. Installation

## Step 1 — Windows (do this first, ~2 minutes)

1. Put these files from `win/` in one folder:
   `kbdrecv.ps1`, `install-autostart.bat`, `uninstall-autostart.bat`,
   `launch-hidden.vbs`, `start-receiver.bat`
2. **Double-click `install-autostart.bat`**
3. At the UAC prompt click **Yes**
4. Success looks like:

```
Verified: receiver is listening on udp/45789

Done.
```

It copies the program to `%LOCALAPPDATA%\KbdRelay\`, adds a UDP 45789 firewall rule, creates a
"at logon / highest privileges" scheduled task, and starts it once.

Log: `%LOCALAPPDATA%\KbdRelay\kbdrecv.log`

## Step 2 — Mac (~2 minutes)

```bash
cd mac
./install-mac.sh 100.x.y.z        # the Windows PC's Tailscale address
```

The script compiles, installs two LaunchAgents, and tells you what is still missing.

On the first run, open **System Settings › Privacy & Security › Accessibility** and tick **kbdsend**
(if it is not listed, click `+` and press `⌘⇧G` to paste the full path to `kbdsend`), then run the
script again.

When you see `✅ 服务已就绪`, you are done.

> ⚠️ **Never recompile afterwards.** The TCC grant is bound to the binary; rebuilding invalidates it
> and you have to tick the permission again.

---

# 3. Usage

Press **`⌃⌥Space`**:

| Action | Sound | Result |
|---|---|---|
| Press once | high **ping** | Takeover: keyboard and trackpad drive Windows |
| Press again | low **pop** | Hand back: input returns to the Mac |

Another tell: **while in takeover the Mac's pointer does not move** (events are swallowed — that is
intentional).

## Key mapping

| Mac | Windows |
|---|---|
| ⌘ Command | **⊞ Win** |
| ⌥ Option | **Alt** |
| ⌃ Control | Ctrl |
| ⇧ Shift | Shift |
| Trackpad | Mouse (click / right-click / two-finger scroll) |

To make ⌘ act as Ctrl (so `⌘C` copies on Windows), add `<string>--cmd-to-ctrl</string>` to
`ProgramArguments` in `~/Library/LaunchAgents/com.local.kbdsend.plist`, then:

```bash
launchctl bootout   gui/$(id -u)/com.local.kbdsend
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist
```

## Everyday commands

```bash
tail -5 ~/Library/Logs/kbdsend.log                                              # recent state changes
launchctl list | grep kbdsend                                                   # is it alive?
launchctl bootout   gui/$(id -u)/com.local.kbdsend                              # stop temporarily
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist  # start again
```

---

# 4. Known limitations

| Limitation | Notes |
|---|---|
| Tailscale required | Background mode depends on the Tailscale address, otherwise macOS Local Network blocks it |
| No clipboard sync | Use Deskflow / Synergy if you need that |
| Relative mouse only | Screen coordinates are not transmitted, so the cursor cannot "jump" to a position |
| Games may not work | Anti-cheat protected games ignore `SendInput`; office work is unaffected |
| IME state is independent | Switching Chinese input methods is up to Windows |
| Single user session only | Lock screen and UAC elevation prompts receive no input |

---

# 5. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| No `connected` line in the Windows log | Wrong address on the Mac, or Windows is not listening. Try `./kbdsend --selftest --host <ip>` on the Mac |
| **Hotkey beeps but nothing is typed** | Check whether the Mac log alternates `▶ 已接管` / `◀ 已放回（**Windows 无响应**）`. If so it is the Local Network issue — make sure the plist uses a `100.x` address |
| Hotkey does nothing at all | `launchctl list \| grep kbdsend`; `tail` the log for `缺少「辅助功能」权限` |
| macOS says it cannot capture keys | Tick **kbdsend** under Accessibility (when launched by launchd that is the entry, not "Terminal") |
| No sound | Confirm `com.local.kbdsend.sound` appears in `launchctl list` |
| Not working after a Windows reboot | Open Task Scheduler, find `KbdRelay`, check "Last Run Result" |
| Everything broke after a recompile | Expected — TCC is bound to the binary; grant Accessibility again |
| Nothing right after boot | Wait until Tailscale is connected (menu bar icon ready), then press |

**Diagnostic order** (each step proves something):

```bash
# 1. is the service there
launchctl list | grep kbdsend

# 2. does the process actually move bytes (0 means it is blocked)
nettop -P -x -l 1 -p $(pgrep -f "kbdsend --host" | head -1)

# 3. did the system refuse anything
log show --last 10m --style compact --info 2>/dev/null | grep -i "kbdsend"

# 4. Windows side
#    %LOCALAPPDATA%\KbdRelay\kbdrecv.log
```

---

# 6. Uninstall

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

Double-click `uninstall-autostart.bat`, then delete `%LOCALAPPDATA%\KbdRelay`.

---

# 7. Repository layout

```
kbd-relay/
├── mac/
│   ├── kbdsend.swift          capture, packetise, send, heartbeat
│   ├── build.sh               compile (swiftc + ad-hoc signing)
│   ├── install-mac.sh         one-shot install as login agent
│   ├── uninstall-mac.sh       remove everything
│   ├── toggle-sound.sh        switch sounds (tails the log)
│   └── run.command            run in foreground, for debugging
├── win/
│   ├── kbdrecv.ps1            receiver: UDP → SendInput
│   ├── install-autostart.bat  create the scheduled task (no UAC on boot)
│   ├── uninstall-autostart.bat
│   ├── launch-hidden.vbs      start with no console window
│   └── start-receiver.bat     run in foreground, for debugging
└── docs/
    └── protocol.md            8-byte wire protocol
```

## Implementation notes

- The Mac taps events at **session level** with `CGEventTap`; while in takeover it returns `nil` to
  swallow them
- Modifier keys are derived from `flags` bit changes (more resilient than toggling per key); modifiers
  already held at the moment of switching are allowed to pass their key-up through, so the Mac does
  not get stuck with Ctrl/Option down
- Windows injects with `SendInput` + **`KEYEVENTF_SCANCODE`**, leaving `wVk` at 0
- The event tap re-enables itself if the system disables it for a timeout
- The Mac sends PING every 0.5 s and Windows answers PONG; 3 s without a PONG hands control back

See [`docs/protocol.md`](docs/protocol.md) for the wire format.

---

# 8. Contributors

| | Contribution |
|---|---|
| **JesseBa1** | Requirements, on-device verification (macOS 15.7.9 / Windows 11), release |
| **DeepSeek v4.1** | Code collaboration |
| **Qwen Code** | Code collaboration |

---

# 9. License

[MIT](LICENSE)
