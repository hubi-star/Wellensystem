@echo off
REM Wellensystem - Installer fuer Windows
REM Doppelklick genuegt. Optional: install.bat "D:\Spiele\Titanfall2"  oder  install.bat -Uninstall
chcp 65001 >nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
