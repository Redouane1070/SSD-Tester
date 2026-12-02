@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Test-SSD.ps1" -SelfTest
if errorlevel 1 echo TEST FAILED
pause
