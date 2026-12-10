# kbd-relay

**中文** · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Português](README.pt-BR.md)

用一台 **Mac 的键盘和触摸板**，直接操控局域网 / Tailscale 里的 **Windows 电脑**。

Windows 那边不需要装任何软件 —— 只要系统自带的 PowerShell，双击一个 `.bat` 就能跑。

```
┌──────────────── Mac ────────────────┐          ┌──────────── Windows ────────────┐
│  键盘 / 触摸板                       │          │                                 │
│        │                             │          │                                 │
│        ▼  CGEventTap（辅助功能权限）  │          │                                 │
│   kbdsend  ─── 8 字节 UDP ───────────┼─────────▶│  kbdrecv.ps1                    │
│        ▲                             │  :45789  │        │                        │
│        └──── PONG 心跳（每 0.5s）─────┼──────────│        ▼ SendInput（物理扫描码）│
└──────────────────────────────────────┘          └─────────────────────────────────┘
     launchd 常驻                                     计划任务（最高权限、免 UAC）
```

## 特性

- **延迟低**：同网实测往返 **2.4ms**，按键端到端 < 5ms，打字无感
- **Windows 零安装**：不装驱动、不装服务，只跑一个 PowerShell 脚本
- **传扫描码不传字符**：中文 / 日文输入法、键盘布局、大小写全部由 Windows 自己处理
- **两端开机自启**：Mac 用 LaunchAgent，Windows 用计划任务，登录即用
- **会自己兜底**：3 秒收不到回应自动把键盘还给 Mac，不留粘键
- **切换有声音**：接管「叮」，放回「咚」，不用看窗口

---

# 环境要求

> 这一节是这份文档最重要的部分。缺任何一项都跑不通，请逐条对照。

## Mac 端

| 项 | 要求 | 说明 |
|---|---|---|
| 操作系统 | **macOS 13 及以上** | 开发与验证环境：macOS **15.7.9** |
| 芯片 | Intel / Apple Silicon 均可 | 验证机型：Intel Mac |
| 编译工具 | **Xcode Command Line Tools** | 只有编译时需要。`xcode-select --install` 安装 |
| 权限 ① | **辅助功能**（Accessibility） | 抓全局键盘事件必需，缺了会「能切换但打不出字」 |
| 权限 ② | **本地网络**（macOS 15+） | 见下方「必读的坑」 |
| 网络 | 与 Windows 互通 | **必须装 Tailscale** — [官方下载](https://tailscale.com/download) |

## Windows 端

| 项 | 要求 | 说明 |
|---|---|---|
| 操作系统 | **Windows 10 / 11** | 验证环境：Windows 11 |
| PowerShell | **5.1 及以上** | 系统自带，**不需要另外安装** |
| 权限 | **管理员一次** | 只有创建计划任务时用一次，之后每次开机不再弹 UAC |
| 端口 | **UDP 45789 入站** | 安装脚本会自动加防火墙规则 |
| 电源 | **关闭睡眠 / 休眠** | 电脑睡着就收不到包 |
| 登录状态 | **必须登录进桌面** | 计划任务是「登录时」触发，停在锁屏不会启动 |
| 杀毒软件 | 放行 PowerShell 与 UDP 45789 | 某些安全软件会拦 |

## 网络

| 项 | 要求 |
|---|---|
| 连通性 | 同一局域网，**或**同一 Tailscale tailnet（[下载](https://tailscale.com/download)）|
| 端口 | UDP **45789** |
| 延迟 | 同网实测 avg 2.4ms（min 1.9 / max 5.3）；WiFi 偶发 10–16ms 抖动，不影响打字 |
| 带宽 | 每个事件 8 字节，鼠标满速也就 ~1KB/s |

## ⚠️ 必读的坑：macOS 15 的「本地网络」

macOS 15 引入了**本地网络隐私开关**，它有一个很难自己查出来的行为：

> **由 launchd 启动的裸二进制，访问 `192.168.x.x` 会被静默拦截。**

表现是：

- 按 `⌃⌥Space` **有声音**（说明热键被捕获了）
- 但日志每 3 秒出现一次 `◀ 已放回（Windows 无响应）`
- `nettop -P -x -l 1 -p <pid>` 看这个进程：`bytes_in / bytes_out = 0`
  —— **一个包都没发出去**
- 去「隐私与安全性 › 本地网络」里勾选它**也没用**，系统日志会说
  `Failed to find <bundle-id> in LaunchServices` / `Failed to find UUIDs`
  —— 它认不出裸二进制的身份

**本项目的解法：让后台服务连 Tailscale 地址（`100.x.y.z`）。**
utun 接口的流量不被判定为「本地网络」，因此不受该开关限制，延迟实测同样是 3ms 左右。

**所以：两台机器都装 Tailscale、登录同一账号，是默认安装方式的硬性前提。**

> 手动模式（在终端里跑 `./run.command`）通常不受这个限制，因为权限记在终端名下；
> 但为了不踩坑，建议统一用 Tailscale 地址。

## 环境自检清单

装之前先勾一遍：

```
Mac
[ ] 装了 Xcode Command Line Tools（xcode-select -p 有输出）
[ ] 装了 Tailscale 并登录，tailscale status 能看到 Windows 那台
[ ] 记住了 Windows 的 Tailscale IP（100.x.y.z）

Windows
[ ] Windows 10 / 11
[ ] 「电源和睡眠」已设为「从不」
[ ] 知道自己要用管理员点一次 UAC

网络
[ ] Mac 上 ping <Windows 的 100.x 地址> 通
[ ] 端口 45789 没被别的软件占用
```

---

# 安装

两条路，**推荐第一条**：

| 方式 | 适合谁 | 你要动手的部分 |
|---|---|---|
| **让 AI Agent 代劳** | Mac 上已经在用 Claude Code / Codex / Qwen Code 这类工具 | 几乎不用动手 |
| **手动安装** | 想自己控制每一步 | 约 10 分钟 |

---

## 太长不看：交给 Mac 上的 AI Agent

前提只有一条：**两台机器都装好 Tailscale 并登录同一账号**（[下载](https://tailscale.com/download)）。

把下面整段复制给你 Mac 上的 AI Agent：

```text
请在这台 Mac 上安装 https://github.com/JesseBa1/kbd-relay，并完成全部准备工作：

1. 缺 Xcode 命令行工具就先装：xcode-select --install
2. 克隆仓库到本地，进入 mac/ 目录
3. 运行 tailscale status，找到我那台 Windows 机器的 100.x.y.z 地址
4. 执行 ./install-mac.sh <那个地址>
5. 如果提示缺「辅助功能」权限：告诉我具体点哪里，等我授权后重新执行一次
6. 把仓库 win/ 目录里的 6 个文件打成 zip，用 tailscale file cp 发到那台 Windows
   （设备名用 tailscale status 里显示的那个）
7. 最后汇报：Mac 端是否已就绪、文件落在了 Windows 的哪个目录
```

Agent 干完后，你在 Windows 上只剩三步：**解压 → 双击 `install-autostart.bat` → 点「是」**。
然后在 Mac 上按 `⌃⌥Space` 就能开始用。

---

## 装 Tailscale（两台机器）

官方下载页：**https://tailscale.com/download**

| 机器 | 下载 | 装完怎么算好 |
|---|---|---|
| **Mac** | macOS 版（`.pkg`） | 双击安装 → 菜单栏出现 Tailscale 图标 → 用 Google / 微软 / 邮箱登录 |
| **Windows** | Windows 版（`.exe`） | 双击安装 → **登录同一个账号** |

装完在 Mac 的终端里验证：

```bash
tailscale status
```

能看到 Windows 那台（比如 `bai-rog` 之类的主机名）就对了。
**记下那一行最前面的 `100.x.y.z` 地址**，后面「准备 Mac」要用。

> **为什么非要装**：macOS 15 的「本地网络」隐私开关会拦住后台进程访问 `192.168.x.x`，
> 走 Tailscale 的 `100.x` 地址则不受影响。原因详见「环境要求」里的那段说明。

---

## 装 Windows 端

1. 打开发布页：**https://github.com/JesseBa1/kbd-relay/releases/latest**
2. 下载 **`kbd-relay-win.zip`**
3. 把 zip 传到 Windows（微信「文件传输助手」、U 盘、共享文件夹都行）
4. 在 Windows 上**右键 zip → 全部解压缩**
5. 进解压出来的文件夹，**双击 `install-autostart.bat`**
6. 弹「你要允许此应用对你的设备进行更改吗」→ 点 **是**
7. 看到这两行就成功了：

```
Verified: receiver is listening on udp/45789

Done.
```

Windows 端到此结束：以后登录自动启动、不弹 UAC、不弹黑窗口，不用再管。

---

## 准备 Mac（只需一次）

### 装 Xcode 命令行工具

这是编译程序用的，装一次永久有效。

1. 按 `⌘空格`，输入 **终端**，回车打开
2. 粘贴这一行，回车：

```bash
xcode-select --install
```

3. 弹窗点 **安装**，等几分钟
4. 验证：下面这行能打印出路径就是好了

```bash
xcode-select -p
```

### 把项目下载到 Mac

**方式 A（推荐，点几下就行）**

1. 打开 **https://github.com/JesseBa1/kbd-relay**
2. 点绿色的 **Code** 按钮 → **Download ZIP**
3. 双击下载的 zip，会解压到「下载」文件夹

**方式 B（会用 git 的话）**

```bash
git clone https://github.com/JesseBa1/kbd-relay.git
```

### 运行安装脚本

1. 终端里进入 `mac` 目录。**最省事的办法**：先输入 `cd ` （cd 后面带一个空格），
   然后**把 `mac` 文件夹直接拖进终端窗口**，路径会自动补全，回车
2. 粘贴下面这行，把 `100.x.y.z` 换成上面记下的地址：

```bash
./install-mac.sh 100.x.y.z
```

3. 如果报 `Permission denied`，补一条命令再重跑：

```bash
chmod +x install-mac.sh build.sh run.command toggle-sound.sh uninstall-mac.sh
```

---

## 给「辅助功能」权限（不给就抓不到键盘）

1. 脚本会提示缺权限。打开 **系统设置 › 隐私与安全性 › 辅助功能**
2. 在列表里找到 **kbdsend**，把开关打开（需要输密码或按触控 ID）
3. **列表里没有 `kbdsend`？** 点左下角的 `+`，按 `⌘⇧G`，
   粘贴脚本打印出来的 `kbdsend` 完整路径，点「打开」
4. 回到终端，**再跑一次**：

```bash
./install-mac.sh 100.x.y.z
```

看到 `✅ 服务已就绪` 就装完了。

> ⚠️ 装完**不要再运行 `build.sh`**。辅助功能授权是按二进制绑定的，
> 重新编译会让权限失效，得重新勾一次。

---

## 装完之后

在终端里确认两个服务都在：

```bash
launchctl list | grep kbdsend
```

应该看到 `com.local.kbdsend` 和 `com.local.kbdsend.sound` 两行。
然后在 Mac 上按 **`⌃⌥Space`** 就能接管 Windows 了。


# 使用

按 **`⌃⌥Space`** 切换：

| 操作 | 声音 | 结果 |
|---|---|---|
| 按一次 | 清脆 **叮** | 接管：键盘和触摸板都控制 Windows |
| 再按一次 | 低沉 **咚** | 放回：回到 Mac |

另一个判据：**接管时 Mac 上的鼠标指针不动**（事件被拦下来了，这是故意的）。

## 按键映射

| Mac | Windows |
|---|---|
| ⌘ Command | **⊞ Win** |
| ⌥ Option | **Alt** |
| ⌃ Control | Ctrl |
| ⇧ Shift | Shift |
| 触摸板 | 鼠标（单击 / 右键 / 双指滚动）|

想让 ⌘ 变成 Ctrl（这样 `⌘C` 在 Windows 上也是复制）：在
`~/Library/LaunchAgents/com.local.kbdsend.plist` 的 `ProgramArguments` 里加一行
`<string>--cmd-to-ctrl</string>`，然后：

```bash
launchctl bootout   gui/$(id -u)/com.local.kbdsend
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist
```

## 日常命令

```bash
tail -5 ~/Library/Logs/kbdsend.log                                             # 最近状态
launchctl list | grep kbdsend                                                  # 服务是否活着
launchctl bootout   gui/$(id -u)/com.local.kbdsend                             # 临时停
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist # 重新启动
```

---

# 已知限制

| 限制 | 说明 |
|---|---|
| 需要 Tailscale | 后台常驻模式依赖 Tailscale 地址，否则会被 macOS 本地网络权限拦住 |
| 没有剪贴板同步 | 需要的可以用 Deskflow / Synergy |
| 鼠标是相对移动 | 不传屏幕坐标，所以 Windows 光标不能「跳」到指定位置 |
| 游戏可能失效 | 带反作弊的游戏会忽略 `SendInput`，办公场景不受影响 |
| 输入法状态独立 | 中文输入法的切换归 Windows 自己管 |
| 不跨用户会话 | 只管当前登录用户；UAC 提权弹窗、锁屏界面收不到输入 |
| 接管期间手势被拦截 | 双指捏合、旋转、三指滑动既不传给 Mac，也不传给 Windows |

---

# 排错

| 现象 | 原因 / 处理 |
|---|---|
| Windows 日志里没有 `connected` | Mac 的地址填错，或 Windows 没在监听。先在 Mac 上跑 `./kbdsend --selftest` |
| **热键有叮、Windows 打不出字** | 看 Mac 日志是否成对出现「已接管 / 已放回（**Windows 无响应**）」。是 → 本地网络权限问题，确认 plist 里是 `100.x` 地址 |
| 按热键没声音也没反应 | `launchctl list \| grep kbdsend` 看服务在不在；`tail` 日志看是否报「缺少辅助功能权限」 |
| Mac 提示无权抓键盘 | 辅助功能里勾 **kbdsend**（launchd 启动时认的是它，不是「终端」）|
| 没有提示音 | 确认 `com.local.kbdsend.sound` 在 `launchctl list` 里 |
| Windows 重启后不生效 | 任务计划程序里找 `KbdRelay`，看「上次运行结果」 |
| 重新编译后全废 | 正常，TCC 按二进制绑定，重新勾一次授权 |
| 开机后第一下没反应 | 等 Tailscale 连上（菜单栏图标就绪）再按 |

**定位顺序**（按这个走，基本都能自证）：

```bash
# 1. 服务在不在
launchctl list | grep kbdsend

# 2. 进程有没有真的在收发（0 就是被拦了）
nettop -P -x -l 1 -p $(pgrep -f "kbdsend --host" | head -1)

# 3. 系统层面有没有拒绝
log show --last 10m --style compact --info 2>/dev/null | grep -i "kbdsend"

# 4. Windows 端
#    %LOCALAPPDATA%\KbdRelay\kbdrecv.log
```

---

# 卸载

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

双击 `uninstall-autostart.bat`，然后删掉 `%LOCALAPPDATA%\KbdRelay` 文件夹。

---

# 仓库结构

```
kbd-relay/
├── mac/
│   ├── kbdsend.swift          Mac 端：抓键 + 组包 + 发送 + 心跳
│   ├── build.sh               编译（swiftc + 临时签名）
│   ├── install-mac.sh         一键装成登录常驻
│   ├── uninstall-mac.sh       卸载
│   ├── toggle-sound.sh        切换提示音（监听日志）
│   └── run.command            手动前台运行，调试用
├── win/
│   ├── kbdrecv.ps1            接收端：UDP → SendInput
│   ├── install-autostart.bat  一键建计划任务（免 UAC 开机自启）
│   ├── uninstall-autostart.bat
│   ├── launch-hidden.vbs      后台静默启动
│   └── start-receiver.bat     手动前台运行，调试用
└── docs/
    └── protocol.md            8 字节线协议说明
```

## 技术要点

- Mac 端用 `CGEventTap` 在 **session 级**拦截事件，命中热键就切换模式，接管期间返回 `nil` 吞掉事件
- 修饰键用「flags 位变化」判断，比逐键翻转更抗丢事件；切换瞬间已按下的修饰键会放行抬起事件，
  避免本机 Ctrl/Option 卡住
- Windows 端用 `SendInput` + **`KEYEVENTF_SCANCODE`**，只传物理扫描码，`wVk` 留 0
- 事件 tap 被系统超时禁用时会自动重新启用
- Mac 每 0.5s 发 PING，Windows 回 PONG；3 秒无 PONG 自动放回本机

协议细节见 [`docs/protocol.md`](docs/protocol.md)。

---

# Contributors

| | 贡献 |
|---|---|
| **JesseBa1** | 需求、真机验证（macOS 15.7.9 / Windows 11）、发布 |
| **DeepSeek v4.1** | 代码协作 |
| **Qwen Code** | 代码协作 |

---

# License

[MIT](LICENSE)
