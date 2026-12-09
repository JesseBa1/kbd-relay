@echo off
setlocal
title KbdRelay - remove autostart

net session >nul 2>&1
if errorlevel 1 (
    echo Requesting administrator privileges...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

echo.
echo  Removing KbdRelay autostart
echo.

schtasks /delete /tn "KbdRelay" /f >nul 2>&1

for /f "tokens=4" %%p in ('netstat -ano ^| findstr /i "UDP" ^| findstr ":45789"') do taskkill /f /pid %%p >nul 2>&1

echo  Removed scheduled task and stopped the receiver.
echo.
echo  The folder %LOCALAPPDATA%\KbdRelay was kept for its log.
echo  Delete it as well if you want a full cleanup.
echo.
pause
