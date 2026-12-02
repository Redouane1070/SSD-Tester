@echo off
setlocal
cd /d "%~dp0"
echo Installing smartmontools using Windows Package Manager...
where winget.exe >nul 2>nul
if errorlevel 1 (
  echo winget not found. Install smartmontools manually from https://www.smartmontools.org/
  pause
  exit /b 1
)
winget install --id smartmontools.smartmontools --exact --source winget --accept-package-agreements --accept-source-agreements
echo If installation failed, use the official manual installer.
echo Running synthetic diagnostic tests (no drives accessed)...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-SSD.ps1" -SelfTest
if errorlevel 1 (
  echo Synthetic tests failed. Do not rely on the tester.
  pause
  exit /b 1
)
echo Setup finished. Disconnect adapter, run START.bat, then test a known SSD.
pause
