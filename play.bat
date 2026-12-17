@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\studio-sync\play.ps1"
if errorlevel 1 pause
