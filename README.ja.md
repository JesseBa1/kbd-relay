# kbd-relay

[中文](README.md) · [English](README.en.md) · **日本語** · [한국어](README.ko.md) · [Português](README.pt-BR.md)

**Mac のキーボードとトラックパッド**で、同じ LAN または Tailscale 上にある **Windows PC** を直接操作します。

Windows 側にインストールするものはありません。標準搭載の PowerShell だけで動き、`.bat` をダブルクリックすれば起動します。

```
┌──────────────── Mac ────────────────┐          ┌──────────── Windows ────────────┐
│  キーボード / トラックパッド          │          │                                 │
│        │                            │          │                                 │
│        ▼  CGEventTap（アクセシビリティ）│        │                                 │
│   kbdsend  ─── 8 バイト UDP ────────┼─────────▶│  kbdrecv.ps1                    │
│        ▲                            │  :45789  │        │                        │
│        └──── PONG ハートビート(0.5s)─┼──────────│        ▼ SendInput（スキャンコード）│
└─────────────────────────────────────┘          └─────────────────────────────────┘
     launchd 常駐                                    スケジュールタスク（最高権限）
```

## 特長

- **低遅延**：同一ネットワークで往復 **2.4ms**、キー入力のエンドツーエンドで 5ms 未満
- **Windows 側はゼロインストール**：ドライバもサービスも不要、PowerShell スクリプトだけ
- **文字ではなく物理スキャンコードを送信**：IME・キーボード配列・大文字小文字は Windows 側が処理
- **両側ともログイン時に自動起動**：macOS は LaunchAgent、Windows はスケジュールタスク
- **自動フォールバック**：3 秒応答がなければキーボードを Mac に戻し、キーが押しっぱなしにならない
- **切り替え時に効果音**：引き継ぎで高い「ピン」、戻すと低い「ポン」

---

# 1. 動作環境

> ここが最も重要な節です。1 つでも欠けると動作しません。

## 1.1 macOS 側

| 項目 | 要件 | 補足 |
|---|---|---|
| OS | **macOS 13 以降** | 開発・検証は **macOS 15.7.9** |
| CPU | Intel / Apple Silicon どちらも可 | 検証機は Intel Mac |
| ツール | **Xcode Command Line Tools** | コンパイル時のみ必要：`xcode-select --install` |
| 権限 ① | **アクセシビリティ** | グローバルなキーイベント取得に必須。無いと「切り替わるが入力できない」状態に |
| 権限 ② | **ローカルネットワーク**（macOS 15 以降） | 下記の注意点を参照 |
| ネットワーク | Windows PC に到達できること | **Tailscale を強く推奨** |

## 1.2 Windows 側

| 項目 | 要件 | 補足 |
|---|---|---|
| OS | **Windows 10 / 11** | 検証は Windows 11 |
| PowerShell | **5.1 以降** | OS 標準搭載、**追加インストール不要** |
| 権限 | **管理者 1 回だけ** | スケジュールタスク作成時のみ。以後 UAC は出ません |
| ポート | **UDP 45789 受信** | インストーラがファイアウォール規則を自動追加 |
| 電源 | **スリープ / 休止を無効化** | スリープ中は何も届きません |
| セッション | **デスクトップにログインしていること** | タスクは「ログオン時」に起動。ロック画面では動きません |
| セキュリティソフト | PowerShell と UDP 45789 を許可 | ブロックされることがあります |

## 1.3 ネットワーク

| 項目 | 要件 |
|---|---|
| 到達性 | 同一 LAN、**または** 同一 Tailscale テールネット |
| ポート | UDP **45789** |
| 遅延 | 実測 平均 2.4ms（最小 1.9 / 最大 5.3）。Wi-Fi で 10〜16ms のスパイクが稀に発生するが入力には影響なし |
| 帯域 | 1 イベント 8 バイト。マウス最速でも約 1KB/s |

## 1.4 ⚠️ macOS 15 の「ローカルネットワーク」の罠

macOS 15 には**ローカルネットワークのプライバシー設定**があり、自力では特定しづらい挙動をします：

> **launchd から起動された裸のバイナリは、`192.168.x.x` 宛の通信が無言でブロックされます。**

症状：

- `⌃⌥Space` を押すと**音は鳴る**（ホットキー自体は取得できている）
- しかしログに 3 秒ごとに `◀ 已放回（Windows 无响应）`（＝「Windows 応答なし」で戻した）が出る
- `nettop -P -x -l 1 -p <pid>` で見ると `bytes_in / bytes_out = 0`
  —— **1 パケットも送信されていない**
- 「プライバシーとセキュリティ › ローカルネットワーク」でチェックを入れても**効きません**。
  システムログには `Failed to find <bundle-id> in LaunchServices` / `Failed to find UUIDs` と出て、
  裸のバイナリの身元を特定できていないことが分かります

**本プロジェクトの回避策：常駐サービスは Tailscale のアドレス（`100.x.y.z`）に接続する。**
utun インターフェース経由の通信は「ローカルネットワーク」と判定されないため、この設定の影響を受けません。遅延も約 3ms と同じです。

**したがって、両方のマシンに Tailscale を入れて同じアカウントでログインすることが、
既定（常駐）構成の必須前提です。**

> ターミナルから手動で `./run.command` を実行する場合は、権限がターミナルに紐づくため通常は問題ありません。
> ただし統一して Tailscale アドレスを使うことをおすすめします。

## 1.5 導入前チェックリスト

```
Mac
[ ] Xcode Command Line Tools 導入済み（xcode-select -p が値を返す）
[ ] Tailscale 導入・ログイン済み、tailscale status に Windows が出る
[ ] Windows の Tailscale IP（100.x.y.z）を控えている

Windows
[ ] Windows 10 / 11
[ ] 「電源とスリープ」を「なし」に設定済み
[ ] 管理者として UAC を 1 回クリックする準備ができている

ネットワーク
[ ] Mac から ping <Windows の Tailscale IP> が通る
[ ] UDP 45789 が他のソフトに使われていない
```

---

# 2. インストール

## ステップ 1 — Windows（先に、約 2 分）

1. `win/` の次のファイルを同じフォルダに置きます：
   `kbdrecv.ps1`、`install-autostart.bat`、`uninstall-autostart.bat`、
   `launch-hidden.vbs`、`start-receiver.bat`
2. **`install-autostart.bat` をダブルクリック**
3. UAC のダイアログで **「はい」**
4. 次の 2 行が出れば成功です：

```
Verified: receiver is listening on udp/45789

Done.
```

プログラムを `%LOCALAPPDATA%\KbdRelay\` にコピーし、UDP 45789 のファイアウォール規則を追加し、
「ログオン時 / 最高権限」のスケジュールタスクを作成して 1 回起動します。

ログ：`%LOCALAPPDATA%\KbdRelay\kbdrecv.log`

## ステップ 2 — Mac（約 2 分）

```bash
cd mac
./install-mac.sh 100.x.y.z        # Windows の Tailscale アドレス
```

スクリプトがコンパイルし、LaunchAgent を 2 つ登録し、足りない権限を案内します。

初回は **システム設定 › プライバシーとセキュリティ › アクセシビリティ** で **kbdsend** にチェックを入れ
（一覧に無ければ `+` を押し、`⌘⇧G` で `kbdsend` のフルパスを貼り付け）、もう一度スクリプトを実行します。

`✅ 服务已就绪` と出れば完了です。

> ⚠️ **以後は再コンパイルしないでください。** TCC の許可はバイナリに紐づくため、
> 再ビルドすると無効になり、もう一度チェックが必要になります。

---

# 3. 使い方

**`⌃⌥Space`** を押します：

| 操作 | 音 | 結果 |
|---|---|---|
| 1 回押す | 高音の**ピン** | 引き継ぎ：キーボードとトラックパッドが Windows を操作 |
| もう 1 回 | 低音の**ポン** | 返却：Mac に戻る |

もう 1 つの目安：**引き継ぎ中は Mac のポインタが動きません**（イベントを握っているためで、故障ではありません）。

## キー割り当て

| Mac | Windows |
|---|---|
| ⌘ Command | **⊞ Win** |
| ⌥ Option | **Alt** |
| ⌃ Control | Ctrl |
| ⇧ Shift | Shift |
| トラックパッド | マウス（クリック / 右クリック / 2 本指スクロール） |

⌘ を Ctrl として使いたい場合（Windows で `⌘C` をコピーにしたい等）は、
`~/Library/LaunchAgents/com.local.kbdsend.plist` の `ProgramArguments` に
`<string>--cmd-to-ctrl</string>` を追加し、次を実行します：

```bash
launchctl bootout   gui/$(id -u)/com.local.kbdsend
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist
```

## 日常のコマンド

```bash
tail -5 ~/Library/Logs/kbdsend.log                                              # 直近の状態
launchctl list | grep kbdsend                                                   # 動作しているか
launchctl bootout   gui/$(id -u)/com.local.kbdsend                              # 一時停止
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist  # 再開
```

---

# 4. 既知の制限

| 制限 | 補足 |
|---|---|
| Tailscale が必須 | 常駐モードは Tailscale アドレスに依存。そうしないと macOS のローカルネットワーク制限に掛かります |
| クリップボード同期なし | 必要なら Deskflow / Synergy を |
| マウスは相対移動のみ | 画面座標を送らないため、カーソルを任意位置へ「ジャンプ」できません |
| ゲームでは動かない場合あり | アンチチート付きゲームは `SendInput` を無視します。事務作業には影響なし |
| IME の状態は独立 | 中国語入力の切り替えは Windows 側の操作 |
| 単一ユーザーセッションのみ | ロック画面や UAC 昇格ダイアログには入力できません |

---

# 5. トラブルシューティング

| 症状 | 原因 / 対処 |
|---|---|
| Windows のログに `connected` が無い | Mac 側のアドレス誤り、または Windows が待ち受けていない。Mac で `./kbdsend --selftest --host <ip>` |
| **ホットキーで音は鳴るが入力できない** | Mac のログが `▶ 已接管` / `◀ 已放回（**Windows 无响应**）` を交互に出していないか確認。出ていればローカルネットワーク制限。plist が `100.x` になっているか確認 |
| ホットキーで何も起きない | `launchctl list \| grep kbdsend` で存在確認。ログに `缺少「辅助功能」权限`（アクセシビリティ権限不足）が出ていないか確認 |
| キー取得の権限を求められる | アクセシビリティで **kbdsend** にチェック（launchd 起動時は「ターミナル」ではなくこの項目）|
| 音が鳴らない | `launchctl list` に `com.local.kbdsend.sound` があるか確認 |
| Windows 再起動後に動かない | タスクスケジューラで `KbdRelay` を探し「前回の実行結果」を確認 |
| 再コンパイル後に全部動かない | 仕様どおり。TCC はバイナリに紐づくため、権限を再設定 |
| 起動直後に反応しない | Tailscale の接続完了（メニューバーのアイコン）を待ってから押す |

**切り分けの順序**：

```bash
# 1. サービスはあるか
launchctl list | grep kbdsend

# 2. 実際にバイトが流れているか（0 なら遮断されている）
nettop -P -x -l 1 -p $(pgrep -f "kbdsend --host" | head -1)

# 3. システムが拒否していないか
log show --last 10m --style compact --info 2>/dev/null | grep -i "kbdsend"

# 4. Windows 側
#    %LOCALAPPDATA%\KbdRelay\kbdrecv.log
```

---

# 6. アンインストール

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

`uninstall-autostart.bat` をダブルクリックし、`%LOCALAPPDATA%\KbdRelay` を削除します。

---

# 7. リポジトリ構成

```
kbd-relay/
├── mac/
│   ├── kbdsend.swift          キー取得・パケット化・送信・ハートビート
│   ├── build.sh               ビルド（swiftc + アドホック署名）
│   ├── install-mac.sh         常駐として一括インストール
│   ├── uninstall-mac.sh       アンインストール
│   ├── toggle-sound.sh        切り替え効果音（ログを監視）
│   └── run.command            フォアグラウンド実行（デバッグ用）
├── win/
│   ├── kbdrecv.ps1            受信側：UDP → SendInput
│   ├── install-autostart.bat  スケジュールタスク作成（起動時 UAC なし）
│   ├── uninstall-autostart.bat
│   ├── launch-hidden.vbs      コンソール非表示で起動
│   └── start-receiver.bat     フォアグラウンド実行（デバッグ用）
└── docs/
    └── protocol.md            8 バイトのワイヤプロトコル
```

## 実装メモ

- Mac 側は `CGEventTap` で**セッションレベル**にイベントを取得し、引き継ぎ中は `nil` を返して消費
- 修飾キーは `flags` のビット変化で判定（キーごとの反転より取りこぼしに強い）。切り替え瞬間に
  押されていた修飾キーは key-up を通過させ、Mac 側で Ctrl/Option が押しっぱなしにならないようにしている
- Windows 側は `SendInput` + **`KEYEVENTF_SCANCODE`**、`wVk` は 0 のまま
- イベントタップがタイムアウトで無効化されたら自動で再有効化
- Mac が 0.5 秒ごとに PING、Windows が PONG を返す。3 秒 PONG が無ければ Mac に戻す

ワイヤフォーマットは [`docs/protocol.md`](docs/protocol.md) を参照。

---

# 8. コントリビューター

| | 貢献 |
|---|---|
| **JesseBa1** | 要件、実機検証（macOS 15.7.9 / Windows 11）、リリース |
| **DeepSeek v4.1** | コード協力 |
| **Qwen Code** | コード協力 |

---

# 9. ライセンス

[MIT](LICENSE)
