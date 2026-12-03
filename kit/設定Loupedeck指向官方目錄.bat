@echo off
chcp 950 >nul
setlocal
if not exist "%~dp0official_lightcraft.ps1" goto missing_helper
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0official_lightcraft.ps1" -Action Configure -KitRoot "%~dp0."
set "RC=%ERRORLEVEL%"
goto end
:missing_helper
echo 找不到 official_lightcraft.ps1，請完整解壓套件後再執行。
set "RC=1"
goto end
:end
echo.
pause
exit /b %RC%
