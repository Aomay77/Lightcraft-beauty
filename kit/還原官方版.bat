@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install_beauty.ps1" -Restore %*
