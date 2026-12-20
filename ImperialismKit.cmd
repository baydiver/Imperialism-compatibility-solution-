@echo off
rem Imperialism-Kit starten (Windows PowerShell 5.1 ist in Windows 10/11 enthalten)
setlocal
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0ImperialismKit.ps1" %*
if errorlevel 1 pause
endlocal
