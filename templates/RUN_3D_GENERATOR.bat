@echo off
setlocal EnableExtensions

REM Entry point: place this BAT in the project root.
set "PROJECT_ROOT=%~dp0"
set "LAUNCHER=%PROJECT_ROOT%Tools\Windows\launcher.ps1"

if not exist "%LAUNCHER%" (
    echo ERROR: PowerShell launcher was not found:
    echo "%LAUNCHER%"
    echo Check the project structure and try again.
    pause
    exit /b 2
)

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%LAUNCHER%"
set "EXIT_CODE=%ERRORLEVEL%"

if "%EXIT_CODE%"=="0" (
    echo.
    echo Generation completed successfully.
) else (
    echo.
    echo Generation failed. Check the logs folder.
)

pause
exit /b %EXIT_CODE%
