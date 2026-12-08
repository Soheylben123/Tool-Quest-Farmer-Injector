@echo off
setlocal
cd /d "%~dp0"
title ORBS - Desinstallation
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Orbs.ps1" -Uninstall %*
echo.
pause
