@echo off
setlocal

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-MySQL-Windows.ps1" %*
if errorlevel 1 (
    echo.
    echo MySQL installation failed.
    pause
    exit /b 1
)

echo.
echo MySQL installation finished.
pause
