@echo off
setlocal
cd /d "%~dp0"
title ORBS - Installation
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Orbs.ps1" %*
echo.
pause
