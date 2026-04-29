@echo off
setlocal

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-MySQL-Windows.ps1" -Force %*
if errorlevel 1 (
    echo.
    echo MySQL reinstall failed.
    pause
    exit /b 1
)

echo.
echo MySQL reinstall finished.
pause
