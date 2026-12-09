@echo off
setlocal
title KbdRelay - install autostart

net session >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

set "SRC=%~dp0"
set "DST=%LOCALAPPDATA%\KbdRelay"

echo.
echo  Installing KbdRelay autostart
echo   from : %SRC%
echo   to   : %DST%
echo.

if not exist "%DST%" mkdir "%DST%"
copy /y "%SRC%kbdrecv.ps1"       "%DST%\" >nul
copy /y "%SRC%launch-hidden.vbs" "%DST%\" >nul

rem stop a manually started instance so the port is free
for /f "tokens=4" %%p in ('netstat -ano ^| findstr /i "UDP" ^| findstr ":45789"') do taskkill /f /pid %%p >nul 2>&1

schtasks /create /tn "KbdRelay" /tr "wscript.exe \"%DST%\launch-hidden.vbs\"" /sc onlogon /rl highest /f >nul 2>&1
if errorlevel 1 (
    schtasks /create /tn "KbdRelay" /tr "%DST%\launch-hidden.vbs" /sc onlogon /rl highest /f
)
if errorlevel 1 (
    echo.
    echo  FAILED: could not create the scheduled task.
    echo  Please run this file as administrator and try again.
    echo.
    pause
    exit /b 1
)

schtasks /run /tn "KbdRelay" >nul 2>&1
ping -n 6 127.0.0.1 >nul

netstat -ano | findstr /i "UDP" | findstr ":45789" >nul 2>&1
if errorlevel 1 (
    echo.
    echo  WARNING: receiver is NOT listening on udp/45789.
    echo  Check the log: %DST%\kbdrecv.log
    echo.
) else (
    echo.
    echo  Verified: receiver is listening on udp/45789
    echo.
)

echo  Done.
echo    - starts automatically at every logon
echo    - runs with highest privileges, no UAC prompt
echo    - log: %DST%\kbdrecv.log
echo.
echo  Uninstall with uninstall-autostart.bat
echo.
pause
