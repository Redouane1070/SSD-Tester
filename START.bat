@echo off
setlocal
set "SSD_TESTER_SCRIPT=%~dp0Test-SSD.ps1"
powershell.exe -NoProfile -Command "Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList ('-NoProfile -NoExit -ExecutionPolicy Bypass -File ' + [char]34 + $env:SSD_TESTER_SCRIPT + [char]34)"
if errorlevel 1 pause
