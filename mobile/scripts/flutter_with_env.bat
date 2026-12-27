@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0flutter_with_env.ps1" %*
exit /b %ERRORLEVEL%
