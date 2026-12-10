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

# Requirements

> This is the most important section. If anything here is missing, it will not work.

## macOS side

| Item | Requirement | Notes |
|---|---|---|
| OS | **macOS 13 or newer** | Developed and verified on **macOS 15.7.9** |
| CPU | Intel or Apple Silicon | Verified on an Intel Mac |
| Toolchain | **Xcode Command Line Tools** | Needed only to compile: `xcode-select --install` |
| Permission ① | **Accessibility** | Required to capture global key events. Without it the toggle works but nothing is typed |
| Permission ② | **Local Network** (macOS 15+) | See the gotcha below |
| Network | Must reach the Windows PC | **Tailscale required** — [download](https://tailscale.com/download) |

## Windows side

| Item | Requirement | Notes |
|---|---|---|
| OS | **Windows 10 / 11** | Verified on Windows 11 |
| PowerShell | **5.1 or newer** | Ships with Windows, **nothing to install** |
| Privileges | **Administrator, once** | Only while creating the scheduled task; no UAC prompts afterwards |
| Port | **UDP 45789 inbound** | The installer adds the firewall rule automatically |
| Power | **Disable sleep / hibernate** | A sleeping PC receives nothing |
| Session | **Must log in to the desktop** | The task triggers at logon; a locked screen is not enough |
| Antivirus | Allow PowerShell and UDP 45789 | Some suites block them |

## Network

| Item | Requirement |
|---|---|
| Reachability | Same LAN, **or** the same Tailscale tailnet |
| Port | UDP **45789** |
| Latency | Measured avg 2.4 ms (min 1.9 / max 5.3); Wi-Fi occasionally spikes to 10–16 ms, harmless for typing |
| Bandwidth | 8 bytes per event — about 1 KB/s at full mouse speed |

## ⚠️ The macOS 15 "Local Network" gotcha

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

## Pre-flight checklist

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

# Installation

Two paths — **the first one is recommended**:

| Path | For | What you do |
|---|---|---|
| **Let an AI agent do it** | You already use Claude Code / Codex / Qwen Code on the Mac | Almost nothing |
| **Manual** | You want to control every step | About 10 minutes |

---

## TL;DR: hand it to an AI agent on the Mac

There is exactly one prerequisite: **both machines have Tailscale installed and signed in to the same account** ([download](https://tailscale.com/download)).

Copy everything below into the AI agent running on your Mac:

```text
Install https://github.com/JesseBa1/kbd-relay on this Mac and finish the whole setup:

1. Install the Xcode Command Line Tools if missing: xcode-select --install
2. Clone the repo locally and cd into mac/
3. Run tailscale status and find the 100.x.y.z address of my Windows machine
4. Run ./install-mac.sh <that address>
5. If it reports a missing Accessibility permission: tell me exactly where to click,
   wait for me to grant it, then run it once more
6. Zip the 6 files in win/ and send them to that Windows machine with tailscale file cp
   (use the device name shown by tailscale status)
7. Report back: is the Mac side ready, and which folder did the files land in on Windows
```

When the agent is done, only three steps remain on Windows:
**extract the zip → double-click `install-autostart.bat` → click Yes**.
Then press `⌃⌥Space` on the Mac and you are running.

---

## Install Tailscale on both machines

Official download page: **https://tailscale.com/download**

| Machine | Download | Done when |
|---|---|---|
| **Mac** | macOS build (`.pkg`) | Double-click, install, the Tailscale icon appears in the menu bar, sign in with Google / Microsoft / email |
| **Windows** | Windows build (`.exe`) | Double-click, install, **sign in with the same account** |

Verify on the Mac:

```bash
tailscale status
```

If the Windows machine shows up (some hostname), you are good.
**Write down the `100.x.y.z` address at the start of that line** — you need it in the next steps.

> **Why it is required**: the macOS 15 "Local Network" privacy switch blocks background processes
> from reaching `192.168.x.x`, while the Tailscale `100.x` address is unaffected.
> See the "Requirements" section for details.

---

## Install the Windows side

1. Open the releases page: **https://github.com/JesseBa1/kbd-relay/releases/latest**
2. Download **`kbd-relay-win.zip`**
3. Copy the zip to the Windows PC (WeChat file transfer, USB drive, shared folder — anything)
4. On Windows **right-click the zip → Extract All**
5. Open the extracted folder and **double-click `install-autostart.bat`**
6. At the UAC prompt click **Yes**
7. Success looks like this:

```
Verified: receiver is listening on udp/45789

Done.
```

That is the whole Windows side: it starts at every logon, no UAC, no console window.

---

## Prepare the Mac (once only)

### Install the Xcode Command Line Tools

1. Press `⌘Space`, type **Terminal**, press Enter
2. Paste this and press Enter:

```bash
xcode-select --install
```

3. Click **Install** in the dialog and wait a few minutes
4. Verify — this should print a path:

```bash
xcode-select -p
```

### Download the project

**Option A (recommended, a few clicks)**

1. Open **https://github.com/JesseBa1/kbd-relay**
2. Click the green **Code** button → **Download ZIP**
3. Double-click the downloaded zip; it extracts into your Downloads folder

**Option B (if you use git)**

```bash
git clone https://github.com/JesseBa1/kbd-relay.git
```

### Run the installer

1. In Terminal, go into the `mac` folder. **Easiest way**: type `cd ` (with a trailing space),
   then **drag the `mac` folder into the Terminal window** — the path fills itself in — press Enter
2. Paste this, replacing `100.x.y.z` with the address from the Tailscale step:

```bash
./install-mac.sh 100.x.y.z
```

3. If you get `Permission denied`, run this once and try again:

```bash
chmod +x install-mac.sh build.sh run.command toggle-sound.sh uninstall-mac.sh
```

---

## Grant the Accessibility permission (without it nothing is captured)

1. The script tells you the permission is missing. Open **System Settings › Privacy & Security › Accessibility**
2. Find **kbdsend** in the list and switch it on (password or Touch ID required)
3. **Not in the list?** Click `+`, press `⌘⇧G`, paste the full path to `kbdsend` printed by the script, click Open
4. Back in Terminal, **run the installer again**:

```bash
./install-mac.sh 100.x.y.z
```

When you see `✅ 服务已就绪` you are done.

> ⚠️ **Do not run `build.sh` afterwards.** The Accessibility grant is bound to the binary;
> rebuilding invalidates it and you have to tick it again.

---

## After installation

```bash
launchctl list | grep kbdsend
```

You should see both `com.local.kbdsend` and `com.local.kbdsend.sound`.
Then press **`⌃⌥Space`** on the Mac to take over Windows.


# Usage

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

# Known limitations

| Limitation | Notes |
|---|---|
| Tailscale required | Background mode depends on the Tailscale address, otherwise macOS Local Network blocks it |
| No clipboard sync | Use Deskflow / Synergy if you need that |
| Relative mouse only | Screen coordinates are not transmitted, so the cursor cannot "jump" to a position |
| Games may not work | Anti-cheat protected games ignore `SendInput`; office work is unaffected |
| IME state is independent | Switching Chinese input methods is up to Windows |
| Single user session only | Lock screen and UAC elevation prompts receive no input |
| Gestures are swallowed in takeover | Pinch, rotate and three-finger swipes reach neither the Mac nor Windows |

---

# Troubleshooting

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

# Uninstall

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

Double-click `uninstall-autostart.bat`, then delete `%LOCALAPPDATA%\KbdRelay`.

---

# Repository layout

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

# Contributors

| | Contribution |
|---|---|
| **JesseBa1** | Requirements, on-device verification (macOS 15.7.9 / Windows 11), release |
| **DeepSeek v4.1** | Code collaboration |
| **Qwen Code** | Code collaboration |

---

# License

[MIT](LICENSE)
