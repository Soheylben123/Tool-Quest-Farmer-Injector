@echo off
setlocal
cd /d "%~dp0"
title ORBS - Popup lent
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Orbs.ps1" -NoSlowmode %*
echo.
pause
