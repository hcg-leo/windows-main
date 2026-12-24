@echo off
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup\setup.ps1" %*
