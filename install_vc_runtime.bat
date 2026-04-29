@echo off
setlocal

set "VC_REDIST=%~dp0vc_redist.x64.exe"

if not exist "%VC_REDIST%" (
    echo vc_redist.x64.exe not found in this folder.
    echo Run install_mysql.bat as administrator to download and install it automatically.
    pause
    exit /b 1
)

"%VC_REDIST%" /install /quiet /norestart
set "EXIT_CODE=%ERRORLEVEL%"
if not "%EXIT_CODE%"=="0" if not "%EXIT_CODE%"=="3010" (
    echo.
    echo VC++ runtime installation failed. Exit code: %EXIT_CODE%
    pause
    exit /b 1
)

echo.
echo VC++ runtime installation finished.
echo If MySQL still reports missing runtime DLLs, restart Windows and run install_mysql.bat -Force.
pause
