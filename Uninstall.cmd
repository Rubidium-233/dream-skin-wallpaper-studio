@echo off
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0Setup.ps1" -Mode Uninstall
set "wallpaper_setup_result=%errorlevel%"
pause
exit /b %wallpaper_setup_result%
