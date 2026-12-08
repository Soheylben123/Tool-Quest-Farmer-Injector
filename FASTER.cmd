@echo off
setlocal
cd /d "%~dp0"
title ORBS - Mode rapide
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-Orbs.ps1" -Fast %*
echo.
pause
