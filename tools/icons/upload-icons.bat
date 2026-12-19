@echo off
rem Double-click: uploads assets\icons\*.png to Roblox and writes src\shared\IconAssets.luau
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0upload-icons.ps1" %*
pause
