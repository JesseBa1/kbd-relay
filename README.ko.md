# kbd-relay

[中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · **한국어** · [Português](README.pt-BR.md)

**Mac의 키보드와 트랙패드**로 같은 LAN 또는 Tailscale 망에 있는 **Windows PC**를 직접 조작합니다.

Windows 쪽에는 아무것도 설치하지 않습니다. 운영체제에 기본 포함된 PowerShell만 있으면 되고, `.bat`을 두 번 클릭하면 실행됩니다.

```
┌──────────────── Mac ────────────────┐          ┌──────────── Windows ────────────┐
│  키보드 / 트랙패드                    │          │                                 │
│        │                            │          │                                 │
│        ▼  CGEventTap（손쉬운 사용 권한）│         │                                 │
│   kbdsend  ─── 8바이트 UDP ─────────┼─────────▶│  kbdrecv.ps1                    │
│        ▲                            │  :45789  │        │                        │
│        └──── PONG 하트비트(0.5초) ───┼──────────│        ▼ SendInput（스캔 코드）   │
└─────────────────────────────────────┘          └─────────────────────────────────┘
     launchd 상주                                    예약 작업（최고 권한）
```

## 특징

- **저지연**: 같은 네트워크에서 왕복 **2.4ms**, 키 입력 종단 지연 5ms 미만
- **Windows 쪽 설치 없음**: 드라이버도 서비스도 필요 없고 PowerShell 스크립트 하나면 됩니다
- **문자가 아닌 물리 스캔 코드 전송**: 입력기(IME), 키보드 배열, 대소문자는 Windows가 처리
- **양쪽 모두 로그인 시 자동 시작**: macOS는 LaunchAgent, Windows는 예약 작업
- **자동 복구**: 3초간 응답이 없으면 키보드를 Mac으로 돌려주고, 키가 눌린 채 남지 않습니다
- **전환 시 소리**: 넘길 때 높은 "핑", 되돌릴 때 낮은 "퐁"

---

# 환경 요구 사항

> 가장 중요한 절입니다. 하나라도 빠지면 동작하지 않습니다.

## macOS 쪽

| 항목 | 요구 사항 | 비고 |
|---|---|---|
| 운영체제 | **macOS 13 이상** | 개발·검증 환경: **macOS 15.7.9** |
| CPU | Intel / Apple Silicon 모두 가능 | 검증 기종: Intel Mac |
| 도구 | **Xcode Command Line Tools** | 컴파일할 때만 필요: `xcode-select --install` |
| 권한 ① | **손쉬운 사용(Accessibility)** | 전역 키 이벤트 캡처에 필수. 없으면 "전환은 되는데 입력이 안 됨" |
| 권한 ② | **로컬 네트워크** (macOS 15 이상) | 아래 주의 사항 참고 |
| 네트워크 | Windows PC에 도달 가능해야 함 | **Tailscale 필수** — [다운로드](https://tailscale.com/download) |

## Windows 쪽

| 항목 | 요구 사항 | 비고 |
|---|---|---|
| 운영체제 | **Windows 10 / 11** | 검증 환경: Windows 11 |
| PowerShell | **5.1 이상** | OS 기본 포함, **추가 설치 불필요** |
| 권한 | **관리자 1회** | 예약 작업을 만들 때만. 이후로는 UAC가 뜨지 않습니다 |
| 포트 | **UDP 45789 인바운드** | 설치 스크립트가 방화벽 규칙을 자동 추가 |
| 전원 | **절전 / 최대 절전 해제** | 절전 상태에서는 아무것도 받지 못합니다 |
| 세션 | **데스크톱에 로그인한 상태여야 함** | 작업은 "로그온 시" 실행. 잠금 화면에서는 동작하지 않습니다 |
| 백신 | PowerShell과 UDP 45789 허용 | 일부 보안 프로그램이 차단합니다 |

## 네트워크

| 항목 | 요구 사항 |
|---|---|
| 도달성 | 같은 LAN, **또는** 같은 Tailscale 테일넷 |
| 포트 | UDP **45789** |
| 지연 | 실측 평균 2.4ms(최소 1.9 / 최대 5.3). Wi-Fi에서 10~16ms 스파이크가 드물게 발생하지만 입력에는 영향 없음 |
| 대역폭 | 이벤트당 8바이트. 마우스 최고 속도에서도 약 1KB/s |

## ⚠️ macOS 15의 "로컬 네트워크" 함정

macOS 15에는 **로컬 네트워크 개인정보 보호 스위치**가 있고, 스스로 원인을 찾기 매우 어려운 동작을 합니다:

> **launchd가 실행한 순수 바이너리는 `192.168.x.x`로 가는 트래픽이 조용히 차단됩니다.**

증상:

- `⌃⌥Space`를 누르면 **소리는 납니다**(핫키 자체는 잡혔다는 뜻)
- 그런데 로그에 3초마다 `◀ 已放回（Windows 无响应）`(="Windows 응답 없음"으로 되돌림)가 찍힙니다
- `nettop -P -x -l 1 -p <pid>`로 보면 `bytes_in / bytes_out = 0`
  — **패킷이 한 개도 나가지 않았습니다**
- "개인정보 보호 및 보안 › 로컬 네트워크"에서 체크해도 **소용없습니다**. 시스템 로그에
  `Failed to find <bundle-id> in LaunchServices` / `Failed to find UUIDs`가 찍히며,
  순수 바이너리의 신원을 확인하지 못하고 있음을 보여줍니다

**이 프로젝트의 우회 방법: 상주 서비스가 Tailscale 주소(`100.x.y.z`)에 접속하도록 합니다.**
utun 인터페이스를 지나는 트래픽은 "로컬 네트워크"로 판정되지 않아 이 스위치의 영향을 받지 않습니다. 지연도 약 3ms로 동일합니다.

**따라서 두 컴퓨터 모두 Tailscale을 설치하고 같은 계정으로 로그인하는 것이
기본(상주) 구성의 필수 전제입니다.**

> 터미널에서 직접 `./run.command`로 실행하면 권한이 터미널에 귀속되므로 보통 문제가 없습니다.
> 그래도 일관되게 Tailscale 주소를 쓰는 것을 권장합니다.

## 설치 전 체크리스트

```
Mac
[ ] Xcode Command Line Tools 설치됨 (xcode-select -p 가 값을 출력)
[ ] Tailscale 설치·로그인됨, tailscale status 에 Windows 가 보임
[ ] Windows 의 Tailscale IP(100.x.y.z) 를 알고 있음

Windows
[ ] Windows 10 / 11
[ ] "전원 및 절전" 을 "안 함" 으로 설정
[ ] 관리자로 UAC 를 한 번 클릭할 준비가 됨

네트워크
[ ] Mac 에서 ping <Windows Tailscale IP> 가 통과
[ ] UDP 45789 를 다른 프로그램이 쓰고 있지 않음
```

---

# 설치

두 가지 방법이 있고, **첫 번째를 권장합니다**:

| 방법 | 이런 분께 | 직접 하는 일 |
|---|---|---|
| **AI 에이전트에게 맡기기** | Mac에서 Claude Code / Codex / Qwen Code 등을 쓰는 분 | 거의 없음 |
| **직접 설치** | 단계별로 확인하고 싶은 분 | 약 10분 |

---

## 한 줄 요약: Mac의 AI 에이전트에게 맡기기

전제는 하나뿐입니다: **두 컴퓨터 모두 Tailscale을 설치하고 같은 계정으로 로그인**해 두세요 ([다운로드](https://tailscale.com/download)).

아래 블록을 통째로 Mac에서 실행 중인 AI 에이전트에게 붙여 넣으세요:

```text
이 Mac에 https://github.com/JesseBa1/kbd-relay 를 설치하고 준비를 모두 끝내 주세요:

1. Xcode Command Line Tools가 없으면 설치: xcode-select --install
2. 저장소를 clone하고 mac/ 로 이동
3. tailscale status 를 실행해 내 Windows 컴퓨터의 100.x.y.z 주소를 찾기
4. ./install-mac.sh <그 주소> 실행
5. "손쉬운 사용" 권한이 없다고 나오면 어디를 클릭해야 하는지 알려 주세요.
   제가 허용하면 다시 한 번 실행해 주세요
6. win/ 의 6개 파일을 zip으로 묶어 tailscale file cp 로 그 Windows 컴퓨터에 보내기
   (장치 이름은 tailscale status 에 나오는 것을 사용)
7. 마지막에 보고: Mac 쪽 준비 완료 여부, Windows의 어느 폴더에 두었는지
```

에이전트가 끝나면 Windows에서 남은 일은 세 가지뿐입니다:
**zip 압축 풀기 → `install-autostart.bat` 더블 클릭 → 예**.
그다음 Mac에서 `⌃⌥Space`를 누르면 바로 쓸 수 있습니다.

---

## 양쪽 컴퓨터에 Tailscale 설치

공식 다운로드 페이지: **https://tailscale.com/download**

| 컴퓨터 | 받을 것 | 완료 기준 |
|---|---|---|
| **Mac** | macOS 버전 (`.pkg`) | 더블 클릭해 설치 → 메뉴 막대에 Tailscale 아이콘 → Google / Microsoft / 이메일로 로그인 |
| **Windows** | Windows 버전 (`.exe`) | 더블 클릭해 설치 → **같은 계정으로 로그인** |

Mac 터미널에서 확인합니다:

```bash
tailscale status
```

Windows 컴퓨터(호스트 이름)가 보이면 정상입니다.
**그 줄 맨 앞의 `100.x.y.z` 주소를 적어 두세요.** 다음 단계에서 씁니다.

> **왜 반드시 필요한가**: macOS 15의 "로컬 네트워크" 개인정보 보호 설정이 백그라운드 프로세스의
> `192.168.x.x` 접근을 차단합니다. Tailscale의 `100.x` 주소는 영향을 받지 않습니다.
> 자세한 내용은 "환경 요구 사항" 절을 참고하세요.

---

## Windows 쪽 설치

1. 릴리스 페이지 열기: **https://github.com/JesseBa1/kbd-relay/releases/latest**
2. **`kbd-relay-win.zip`** 다운로드
3. zip을 Windows로 전송(WeChat 파일 전송, USB, 공유 폴더 무엇이든 가능)
4. Windows에서 **zip 우클릭 → 압축 풀기**
5. 풀린 폴더에서 **`install-autostart.bat` 더블 클릭**
6. UAC 창에서 **예**
7. 아래 두 줄이 나오면 성공입니다:

```
Verified: receiver is listening on udp/45789

Done.
```

Windows 쪽은 이걸로 끝입니다. 이후에는 로그온 시 자동 실행되고, UAC도 콘솔 창도 뜨지 않습니다.

---

## Mac 준비 (한 번만)

### Xcode Command Line Tools 설치

1. `⌘Space`를 누르고 **터미널**을 입력해 Enter
2. 아래를 붙여 넣고 Enter:

```bash
xcode-select --install
```

3. 대화상자에서 **설치**를 클릭하고 몇 분 기다립니다
4. 확인 (경로가 출력되면 정상):

```bash
xcode-select -p
```

### 프로젝트 내려받기

**방법 A (권장, 클릭 몇 번)**

1. **https://github.com/JesseBa1/kbd-relay** 열기
2. 초록색 **Code** 버튼 → **Download ZIP**
3. 받은 zip을 더블 클릭하면 "다운로드" 폴더에 풀립니다

**방법 B (git 사용 시)**

```bash
git clone https://github.com/JesseBa1/kbd-relay.git
```

### 설치 스크립트 실행

1. 터미널에서 `mac` 폴더로 이동합니다. **가장 쉬운 방법**: `cd `(cd 뒤에 공백)을 입력한 뒤
   **`mac` 폴더를 터미널 창으로 끌어다 놓으면** 경로가 자동으로 채워집니다. Enter
2. 아래를 붙여 넣고 `100.x.y.z`를 Tailscale 단계에서 적어 둔 주소로 바꿉니다:

```bash
./install-mac.sh 100.x.y.z
```

3. `Permission denied`가 나오면 한 번 실행한 뒤 다시 시도합니다:

```bash
chmod +x install-mac.sh build.sh run.command toggle-sound.sh uninstall-mac.sh
```

---

## "손쉬운 사용" 권한 부여 (없으면 키를 잡지 못합니다)

1. 스크립트가 권한 부족을 알려 줍니다. **시스템 설정 › 개인정보 보호 및 보안 › 손쉬운 사용**을 엽니다
2. 목록에서 **kbdsend** 스위치를 켭니다 (암호 또는 Touch ID 필요)
3. **목록에 없으면** `+`를 누르고 `⌘⇧G`를 눌러 스크립트가 출력한 `kbdsend` 전체 경로를 붙여 넣고 "열기"
4. 터미널로 돌아와 **설치 스크립트를 한 번 더 실행**:

```bash
./install-mac.sh 100.x.y.z
```

`✅ 服务已就绪`가 보이면 완료입니다.

> ⚠️ **이후에는 `build.sh`를 실행하지 마세요.** 손쉬운 사용 권한은 바이너리에 묶여 있어,
> 다시 빌드하면 무효가 되고 권한을 다시 켜야 합니다.

---

## 설치 후 확인

```bash
launchctl list | grep kbdsend
```

`com.local.kbdsend`와 `com.local.kbdsend.sound` 두 줄이 보이면 정상입니다.
이제 Mac에서 **`⌃⌥Space`**를 누르면 Windows를 조작할 수 있습니다.


# 사용법

**`⌃⌥Space`**를 누릅니다:

| 동작 | 소리 | 결과 |
|---|---|---|
| 한 번 누르기 | 높은 **핑** | 넘김: 키보드와 트랙패드가 Windows를 조작 |
| 다시 누르기 | 낮은 **퐁** | 반환: Mac으로 복귀 |

또 하나의 판단 기준: **넘긴 상태에서는 Mac의 포인터가 움직이지 않습니다**(이벤트를 잡고 있기 때문이며 고장이 아닙니다).

## 키 매핑

| Mac | Windows |
|---|---|
| ⌘ Command | **⊞ Win** |
| ⌥ Option | **Alt** |
| ⌃ Control | Ctrl |
| ⇧ Shift | Shift |
| 트랙패드 | 마우스(클릭 / 우클릭 / 두 손가락 스크롤) |

⌘를 Ctrl로 쓰고 싶다면(Windows에서 `⌘C`로 복사 등)
`~/Library/LaunchAgents/com.local.kbdsend.plist`의 `ProgramArguments`에
`<string>--cmd-to-ctrl</string>`를 추가한 뒤 다음을 실행합니다:

```bash
launchctl bootout   gui/$(id -u)/com.local.kbdsend
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist
```

## 일상 명령

```bash
tail -5 ~/Library/Logs/kbdsend.log                                              # 최근 상태
launchctl list | grep kbdsend                                                   # 살아 있는지
launchctl bootout   gui/$(id -u)/com.local.kbdsend                              # 잠시 중지
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist  # 다시 시작
```

---

# 알려진 제한

| 제한 | 비고 |
|---|---|
| Tailscale 필요 | 상주 모드는 Tailscale 주소에 의존합니다. 아니면 macOS 로컬 네트워크 제한에 걸립니다 |
| 클립보드 동기화 없음 | 필요하면 Deskflow / Synergy 사용 |
| 마우스는 상대 이동만 | 화면 좌표를 보내지 않으므로 커서를 특정 위치로 "점프"할 수 없습니다 |
| 게임에서는 동작하지 않을 수 있음 | 안티치트가 있는 게임은 `SendInput`을 무시합니다. 사무 작업에는 영향 없음 |
| 입력기 상태는 별개 | 중국어 입력기 전환은 Windows 쪽에서 처리 |
| 단일 사용자 세션만 | 잠금 화면, UAC 승격 창에는 입력되지 않습니다 |
| 넘긴 상태에서는 제스처 차단 | 핀치·회전·세 손가락 스와이프는 Mac에도 Windows에도 전달되지 않습니다 |

---

# 문제 해결

| 증상 | 원인 / 대처 |
|---|---|
| Windows 로그에 `connected`가 없음 | Mac의 주소가 틀렸거나 Windows가 수신 대기 중이 아님. Mac에서 `./kbdsend --selftest --host <ip>` |
| **핫키에서 소리는 나는데 입력이 안 됨** | Mac 로그가 `▶ 已接管` / `◀ 已放回（**Windows 无响应**）`를 번갈아 찍는지 확인. 그렇다면 로컬 네트워크 제한이며 plist가 `100.x`인지 확인 |
| 핫키에 아무 반응 없음 | `launchctl list \| grep kbdsend`로 존재 확인. 로그에 `缺少「辅助功能」权限`(손쉬운 사용 권한 없음)이 있는지 확인 |
| 키 캡처 권한을 요구함 | 손쉬운 사용에서 **kbdsend** 체크(launchd 실행 시 "터미널"이 아니라 이 항목) |
| 소리가 나지 않음 | `launchctl list`에 `com.local.kbdsend.sound`가 있는지 확인 |
| Windows 재부팅 후 동작 안 함 | 작업 스케줄러에서 `KbdRelay`를 찾아 "마지막 실행 결과" 확인 |
| 재컴파일 후 전부 안 됨 | 정상 동작. TCC가 바이너리에 묶여 있어 권한을 다시 부여해야 함 |
| 부팅 직후 반응 없음 | Tailscale 연결(메뉴 막대 아이콘 준비)을 기다린 뒤 누르기 |

**진단 순서**:

```bash
# 1. 서비스가 있는지
launchctl list | grep kbdsend

# 2. 실제로 바이트가 오가는지 (0이면 차단된 것)
nettop -P -x -l 1 -p $(pgrep -f "kbdsend --host" | head -1)

# 3. 시스템이 거부했는지
log show --last 10m --style compact --info 2>/dev/null | grep -i "kbdsend"

# 4. Windows 쪽
#    %LOCALAPPDATA%\KbdRelay\kbdrecv.log
```

---

# 제거

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

`uninstall-autostart.bat`을 더블 클릭한 뒤 `%LOCALAPPDATA%\KbdRelay` 폴더를 삭제합니다.

---

# 저장소 구조

```
kbd-relay/
├── mac/
│   ├── kbdsend.swift          키 캡처·패킷화·전송·하트비트
│   ├── build.sh               빌드(swiftc + 임시 서명)
│   ├── install-mac.sh         상주로 한 번에 설치
│   ├── uninstall-mac.sh       제거
│   ├── toggle-sound.sh        전환 효과음(로그 감시)
│   └── run.command            포그라운드 실행(디버그용)
├── win/
│   ├── kbdrecv.ps1            수신: UDP → SendInput
│   ├── install-autostart.bat  예약 작업 생성(부팅 시 UAC 없음)
│   ├── uninstall-autostart.bat
│   ├── launch-hidden.vbs      콘솔 창 없이 시작
│   └── start-receiver.bat     포그라운드 실행(디버그용)
└── docs/
    └── protocol.md            8바이트 와이어 프로토콜
```

## 구현 메모

- Mac은 `CGEventTap`으로 **세션 레벨**에서 이벤트를 잡고, 넘긴 상태에서는 `nil`을 반환해 소비
- 수정 키는 `flags` 비트 변화로 판정(키별 토글보다 누락에 강함). 전환 순간에 눌려 있던 수정 키는
  key-up을 통과시켜 Mac에서 Ctrl/Option이 눌린 채 남지 않게 함
- Windows는 `SendInput` + **`KEYEVENTF_SCANCODE`**, `wVk`는 0으로 둠
- 이벤트 탭이 타임아웃으로 비활성화되면 자동으로 다시 활성화
- Mac이 0.5초마다 PING, Windows가 PONG 응답. 3초간 PONG이 없으면 Mac으로 복귀

와이어 포맷은 [`docs/protocol.md`](docs/protocol.md) 참고.

---

# 기여자

| | 기여 |
|---|---|
| **JesseBa1** | 요구 사항, 실기 검증(macOS 15.7.9 / Windows 11), 릴리스 |
| **DeepSeek v4.1** | 코드 협업 |
| **Qwen Code** | 코드 협업 |

---

# 라이선스

[MIT](LICENSE)
