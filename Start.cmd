@echo off
rem Works from a double-click, cmd or any PowerShell. Arguments go to TWSamsung_5GSA.ps1.
setlocal
rem PowerShell 7 module paths break Windows PowerShell 5.1 when inherited through cmd.
set "PSModulePath="
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\Start.ps1" %*
set "TWSA_EXIT=%ERRORLEVEL%"
if "%~1"=="" if not "%TWSA_EXIT%"=="0" pause
exit /b %TWSA_EXIT%
