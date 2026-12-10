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

# 動作環境

> ここが最も重要な節です。1 つでも欠けると動作しません。

## macOS 側

| 項目 | 要件 | 補足 |
|---|---|---|
| OS | **macOS 13 以降** | 開発・検証は **macOS 15.7.9** |
| CPU | Intel / Apple Silicon どちらも可 | 検証機は Intel Mac |
| ツール | **Xcode Command Line Tools** | コンパイル時のみ必要：`xcode-select --install` |
| 権限 ① | **アクセシビリティ** | グローバルなキーイベント取得に必須。無いと「切り替わるが入力できない」状態に |
| 権限 ② | **ローカルネットワーク**（macOS 15 以降） | 下記の注意点を参照 |
| ネットワーク | Windows PC に到達できること | **Tailscale 必須** — [ダウンロード](https://tailscale.com/download) |

## Windows 側

| 項目 | 要件 | 補足 |
|---|---|---|
| OS | **Windows 10 / 11** | 検証は Windows 11 |
| PowerShell | **5.1 以降** | OS 標準搭載、**追加インストール不要** |
| 権限 | **管理者 1 回だけ** | スケジュールタスク作成時のみ。以後 UAC は出ません |
| ポート | **UDP 45789 受信** | インストーラがファイアウォール規則を自動追加 |
| 電源 | **スリープ / 休止を無効化** | スリープ中は何も届きません |
| セッション | **デスクトップにログインしていること** | タスクは「ログオン時」に起動。ロック画面では動きません |
| セキュリティソフト | PowerShell と UDP 45789 を許可 | ブロックされることがあります |

## ネットワーク

| 項目 | 要件 |
|---|---|
| 到達性 | 同一 LAN、**または** 同一 Tailscale テールネット |
| ポート | UDP **45789** |
| 遅延 | 実測 平均 2.4ms（最小 1.9 / 最大 5.3）。Wi-Fi で 10〜16ms のスパイクが稀に発生するが入力には影響なし |
| 帯域 | 1 イベント 8 バイト。マウス最速でも約 1KB/s |

## ⚠️ macOS 15 の「ローカルネットワーク」の罠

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

## 導入前チェックリスト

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

# インストール

進め方は 2 通り、**1 つ目がおすすめ**です：

| 方法 | 向いている人 | 手を動かす量 |
|---|---|---|
| **AI エージェントに任せる** | Mac で Claude Code / Codex / Qwen Code などを使っている | ほぼゼロ |
| **手動で入れる** | 1 手ずつ確認したい | 約 10 分 |

---

## 結論から：Mac の AI エージェントに任せる

前提は 1 つだけ：**両方のマシンに Tailscale を入れて同じアカウントでログインしておく**（[ダウンロード](https://tailscale.com/download)）。

以下を丸ごと、Mac で動いている AI エージェントに貼り付けてください：

```text
この Mac に https://github.com/JesseBa1/kbd-relay を導入して、準備を全部終わらせてください：

1. Xcode Command Line Tools が無ければ導入: xcode-select --install
2. リポジトリを clone して mac/ に移動
3. tailscale status を実行し、私の Windows マシンの 100.x.y.z アドレスを見つける
4. ./install-mac.sh <そのアドレス> を実行
5. 「アクセシビリティ」権限が無いと言われたら、どこをクリックすればよいか教えてください。
   私が許可したらもう一度実行してください
6. win/ の 6 ファイルを zip にまとめ、tailscale file cp でその Windows マシンへ送る
   （デバイス名は tailscale status に出ているものを使う）
7. 最後に報告：Mac 側は準備できたか、Windows のどのフォルダに置いたか
```

エージェントが終わったら、Windows 側でやることは 3 つだけ：
**zip を展開 → `install-autostart.bat` をダブルクリック → 「はい」**。
そのあと Mac で `⌃⌥Space` を押せば使えます。

---

## Tailscale を両方のマシンに入れる

公式ダウンロードページ：**https://tailscale.com/download**

| マシン | ダウンロード | 完了の目安 |
|---|---|---|
| **Mac** | macOS 版（`.pkg`） | ダブルクリックして導入 → メニューバーに Tailscale のアイコン → Google / Microsoft / メールでログイン |
| **Windows** | Windows 版（`.exe`） | ダブルクリックして導入 → **同じアカウントでログイン** |

Mac のターミナルで確認します：

```bash
tailscale status
```

Windows のマシン（何かしらのホスト名）が見えていれば OK です。
**その行の先頭にある `100.x.y.z` を控えてください**。次の手順で使います。

> **なぜ必須か**：macOS 15 の「ローカルネットワーク」プライバシー設定は、バックグラウンドの
> プロセスが `192.168.x.x` に到達するのを遮断します。Tailscale の `100.x` アドレスなら影響を受けません。
> 詳しくは「動作環境」の節を参照してください。

---

## Windows 側を入れる

1. リリースページを開く：**https://github.com/JesseBa1/kbd-relay/releases/latest**
2. **`kbd-relay-win.zip`** をダウンロード
3. zip を Windows に渡す（WeChat のファイル転送、USB メモリ、共有フォルダなど何でも可）
4. Windows で **zip を右クリック → すべて展開**
5. 展開したフォルダで **`install-autostart.bat` をダブルクリック**
6. UAC のダイアログで **「はい」**
7. 次の 2 行が出れば成功です：

```
Verified: receiver is listening on udp/45789

Done.
```

Windows 側はこれで完了です。以後はログオン時に自動起動し、UAC もコンソール画面も出ません。

---

## Mac 側を準備する（一度だけ）

### Xcode Command Line Tools を入れる

1. `⌘Space` を押し、**ターミナル** と入力して Enter
2. 次を貼り付けて Enter：

```bash
xcode-select --install
```

3. ダイアログで **インストール** をクリックし、数分待つ
4. 確認（パスが表示されれば OK）：

```bash
xcode-select -p
```

### プロジェクトをダウンロード

**方法 A（おすすめ・クリックだけ）**

1. **https://github.com/JesseBa1/kbd-relay** を開く
2. 緑色の **Code** ボタン → **Download ZIP**
3. ダウンロードした zip をダブルクリックすると「ダウンロード」に展開されます

**方法 B（git を使う場合）**

```bash
git clone https://github.com/JesseBa1/kbd-relay.git
```

### インストーラを実行

1. ターミナルで `mac` フォルダに移動します。**一番簡単な方法**：`cd `（cd のあとに半角スペース）と入力し、
   次に **`mac` フォルダをターミナル画面にドラッグ**するとパスが自動で入ります。Enter
2. 次を貼り付け、`100.x.y.z` を Tailscale の手順で控えたアドレスに置き換えます：

```bash
./install-mac.sh 100.x.y.z
```

3. `Permission denied` が出たら、次を一度実行してから再実行します：

```bash
chmod +x install-mac.sh build.sh run.command toggle-sound.sh uninstall-mac.sh
```

---

## 「アクセシビリティ」権限を付与（無いとキーを取得できません）

1. スクリプトが権限不足を通知します。**システム設定 › プライバシーとセキュリティ › アクセシビリティ** を開く
2. 一覧の **kbdsend** のスイッチをオン（パスワードまたは Touch ID が必要）
3. **一覧に無い場合**：`+` を押し、`⌘⇧G` を押して、スクリプトが表示した `kbdsend` のフルパスを貼り付け、「開く」
4. ターミナルに戻り、**もう一度インストーラを実行**：

```bash
./install-mac.sh 100.x.y.z
```

`✅ 服务已就绪` と出れば完了です。

> ⚠️ **以後 `build.sh` を実行しないでください。** アクセシビリティ権限はバイナリに紐づくため、
> 再ビルドすると無効になり、もう一度チェックが必要になります。

---

## 導入後の確認

```bash
launchctl list | grep kbdsend
```

`com.local.kbdsend` と `com.local.kbdsend.sound` の 2 行が見えれば OK です。
あとは Mac で **`⌃⌥Space`** を押せば Windows を操作できます。


# 使い方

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

# 既知の制限

| 制限 | 補足 |
|---|---|
| Tailscale が必須 | 常駐モードは Tailscale アドレスに依存。そうしないと macOS のローカルネットワーク制限に掛かります |
| クリップボード同期なし | 必要なら Deskflow / Synergy を |
| マウスは相対移動のみ | 画面座標を送らないため、カーソルを任意位置へ「ジャンプ」できません |
| ゲームでは動かない場合あり | アンチチート付きゲームは `SendInput` を無視します。事務作業には影響なし |
| IME の状態は独立 | 中国語入力の切り替えは Windows 側の操作 |
| 単一ユーザーセッションのみ | ロック画面や UAC 昇格ダイアログには入力できません |
| 引き継ぎ中はジェスチャーを無効化 | ピンチ・回転・3 本指スワイプは Mac にも Windows にも送られません |

---

# トラブルシューティング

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

# アンインストール

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

`uninstall-autostart.bat` をダブルクリックし、`%LOCALAPPDATA%\KbdRelay` を削除します。

---

# リポジトリ構成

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

# コントリビューター

| | 貢献 |
|---|---|
| **JesseBa1** | 要件、実機検証（macOS 15.7.9 / Windows 11）、リリース |
| **DeepSeek v4.1** | コード協力 |
| **Qwen Code** | コード協力 |

---

# ライセンス

[MIT](LICENSE)
