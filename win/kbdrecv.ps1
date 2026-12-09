# kbdrecv.ps1 - receive keystrokes from the Mac and inject them into Windows.
#
# Manual:   double-click start-receiver.bat
# Autostart: run install-autostart.bat once (creates a scheduled task)
#
# Log: %LOCALAPPDATA%\KbdRelay\kbdrecv.log
#
# Protocol: 8-byte UDP packets, little endian
#   [0]=0x4B  [1]=type  [2..3]=u16 a  [4..5]=i16 b  [6..7]=i16 c
#   type 1 KEY   a=scancode  b bit0=up bit1=extended
#   type 2 MOVE  b=dx c=dy
#   type 3 BTN   a=1/2/3  b=1 down 0 up
#   type 4 WHEEL b=delta(120 steps)  c=1 horizontal
#   type 5 RELEASE_ALL
#   type 6 PING  -> reply type 7 PONG

param(
    [int]$Port = 45789
)

$ErrorActionPreference = 'Stop'

# --- logging ----------------------------------------------------------------
$LogDir = Join-Path $env:LOCALAPPDATA 'KbdRelay'
if (-not (Test-Path $LogDir)) { New-Item -ItemType Directory -Path $LogDir -Force | Out-Null }
$LogFile = Join-Path $LogDir 'kbdrecv.log'

function Log([string]$msg) {
    $line = "{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    try { Add-Content -Path $LogFile -Value $line -Encoding UTF8 } catch { }
}

try {
    if ((Test-Path $LogFile) -and ((Get-Item $LogFile).Length -gt 1MB)) {
        Move-Item -Force $LogFile "$LogFile.old"
    }
} catch { }

Log "=== start (pid $PID) ==="

# --- self elevate -----------------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Log "not elevated -> relaunching with RunAs"
    Start-Process powershell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`""
    exit
}

Write-Host ""
Write-Host "  KbdRelay receiver" -ForegroundColor Cyan
Write-Host "  UDP port : $Port"

# --- firewall ---------------------------------------------------------------
try {
    $ruleName = "KbdRelay UDP $Port"
    if (-not (Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Protocol UDP -LocalPort $Port -Action Allow | Out-Null
        Write-Host "  firewall : rule added" -ForegroundColor DarkGray
        Log "firewall rule added for udp/$Port"
    }
} catch {
    Log "firewall rule failed: $($_.Exception.Message)"
    Write-Host "  firewall : could not add rule (continuing)" -ForegroundColor DarkYellow
}

# --- input injection --------------------------------------------------------
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class KbdIn
{
    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT {
        public int dx; public int dy; public uint mouseData;
        public uint dwFlags; public uint time; public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT {
        public ushort wVk; public ushort wScan; public uint dwFlags;
        public uint time; public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }

    [StructLayout(LayoutKind.Explicit)]
    public struct INPUTUNION {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT { public uint type; public INPUTUNION u; }

    [DllImport("user32.dll", SetLastError = true)]
    static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    const uint INPUT_MOUSE = 0;
    const uint INPUT_KEYBOARD = 1;
    const uint KEYEVENTF_EXTENDEDKEY = 0x0001;
    const uint KEYEVENTF_KEYUP = 0x0002;
    const uint KEYEVENTF_SCANCODE = 0x0008;
    const uint MOUSEEVENTF_MOVE = 0x0001;
    const uint MOUSEEVENTF_LEFTDOWN = 0x0002;
    const uint MOUSEEVENTF_LEFTUP = 0x0004;
    const uint MOUSEEVENTF_RIGHTDOWN = 0x0008;
    const uint MOUSEEVENTF_RIGHTUP = 0x0010;
    const uint MOUSEEVENTF_MIDDLEDOWN = 0x0020;
    const uint MOUSEEVENTF_MIDDLEUP = 0x0040;
    const uint MOUSEEVENTF_WHEEL = 0x0800;
    const uint MOUSEEVENTF_HWHEEL = 0x1000;

    static INPUT[] buf = new INPUT[1];
    static int cbSize = Marshal.SizeOf(typeof(INPUT));

    static void Fire() { SendInput(1, buf, cbSize); }

    public static void Key(ushort scan, bool up, bool ext) {
        uint f = KEYEVENTF_SCANCODE;
        if (up) f |= KEYEVENTF_KEYUP;
        if (ext) f |= KEYEVENTF_EXTENDEDKEY;
        buf[0].u = default(INPUTUNION);
        buf[0].type = INPUT_KEYBOARD;
        buf[0].u.ki.wVk = 0;
        buf[0].u.ki.wScan = scan;
        buf[0].u.ki.dwFlags = f;
        Fire();
    }

    public static void Move(int dx, int dy) {
        if (dx == 0 && dy == 0) return;
        buf[0].u = default(INPUTUNION);
        buf[0].type = INPUT_MOUSE;
        buf[0].u.mi.dx = dx;
        buf[0].u.mi.dy = dy;
        buf[0].u.mi.dwFlags = MOUSEEVENTF_MOVE;
        Fire();
    }

    public static void Button(int b, bool down) {
        uint f;
        if (b == 1) f = down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP;
        else if (b == 2) f = down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP;
        else f = down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP;
        buf[0].u = default(INPUTUNION);
        buf[0].type = INPUT_MOUSE;
        buf[0].u.mi.dwFlags = f;
        Fire();
    }

    public static void Wheel(int delta, bool horizontal) {
        buf[0].u = default(INPUTUNION);
        buf[0].type = INPUT_MOUSE;
        buf[0].u.mi.mouseData = unchecked((uint)delta);
        buf[0].u.mi.dwFlags = horizontal ? MOUSEEVENTF_HWHEEL : MOUSEEVENTF_WHEEL;
        Fire();
    }

    static readonly ushort[] mods = { 0x1D, 0x2A, 0x36, 0x38, 0x5B, 0x5C };
    public static void ReleaseAll() {
        foreach (ushort s in mods) {
            bool ext = (s == 0x5B || s == 0x5C);
            Key(s, true, ext);
        }
    }
}
'@

# --- main loop --------------------------------------------------------------
$ipList = (Get-NetIPAddress -AddressFamily IPv4 |
           Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
           Select-Object -ExpandProperty IPAddress) -join ', '
Write-Host "  This PC  : $ipList"
Write-Host "  Log      : $LogFile"
Write-Host "  Waiting for the Mac...  (Ctrl+C to stop)" -ForegroundColor DarkGray
Write-Host ""
Log "local ip: $ipList"

$udp = $null

while ($true) {
    try {
        $udp = New-Object System.Net.Sockets.UdpClient
        $udp.Client.SetSocketOption([System.Net.Sockets.SocketOptionLevel]::Socket,
                                    [System.Net.Sockets.SocketOptionName]::ReuseAddress, $true)
        $udp.Client.Bind((New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, $Port)))
        $udp.Client.ReceiveTimeout = 1000

        Log "listening on udp/$Port (elevated)"
        Write-Host "  listening on udp/$Port" -ForegroundColor Green

        $lastSeen = [DateTime]::Now
        $released = $true
        $peer = $null
        $ep = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)

        while ($true) {
            try {
                $data = $udp.Receive([ref]$ep)
            } catch [System.Net.Sockets.SocketException] {
                if ($_.Exception.SocketErrorCode -eq [System.Net.Sockets.SocketError]::TimedOut) {
                    if (-not $released -and ([DateTime]::Now - $lastSeen).TotalSeconds -gt 3) {
                        [KbdIn]::ReleaseAll()
                        $released = $true
                        Log "no data for 3s -> keys released"
                    }
                    continue
                }
                throw
            }

            if ($data.Length -ne 8 -or $data[0] -ne 0x4B) { continue }

            $lastSeen = [DateTime]::Now
            $released = $false

            $type = $data[1]
            $a = [BitConverter]::ToUInt16($data, 2)
            $b = [BitConverter]::ToInt16($data, 4)
            $c = [BitConverter]::ToInt16($data, 6)

            switch ($type) {
                1 { [KbdIn]::Key($a, (($b -band 1) -ne 0), (($b -band 2) -ne 0)) }
                2 { [KbdIn]::Move($b, $c) }
                3 { [KbdIn]::Button($a, ($b -ne 0)) }
                4 { [KbdIn]::Wheel($b, ($c -ne 0)) }
                5 { [KbdIn]::ReleaseAll() }
                6 { $udp.Send([byte[]]@(0x4B, 7, 0, 0, 0, 0, 0, 0), 8, $ep) | Out-Null }
            }

            if ($null -eq $peer -or $peer.Address.ToString() -ne $ep.Address.ToString()) {
                $peer = $ep
                Log "connected: $($ep.Address)"
                Write-Host "  connected: $($ep.Address)" -ForegroundColor Green
            }
        }
    }
    catch [System.Net.Sockets.SocketException] {
        if ($_.Exception.SocketErrorCode -eq [System.Net.Sockets.SocketError]::AddressAlreadyInUse) {
            Log "FATAL: port $Port already in use (another KbdRelay instance is running) -> exiting"
            Write-Host "  Another instance is already running. This window will close." -ForegroundColor Yellow
            exit 0
        }
        Log "ERROR: $($_.Exception.Message)"
        Write-Host "  ERROR: $($_.Exception.Message)" -ForegroundColor Red
    }
    catch {
        Log "ERROR: $($_.Exception.Message)"
        Write-Host "  ERROR: $($_.Exception.Message)" -ForegroundColor Red
    }
    finally {
        if ($udp) { try { $udp.Dispose() } catch { } }
        $udp = $null
    }

    Log "restarting in 3s"
    Start-Sleep -Seconds 3
}
