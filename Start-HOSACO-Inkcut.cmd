@echo off
setlocal
set "ROOT=%~dp0"
set "INKCUT=%ROOT%.venv\Scripts\inkcut.exe"
if not exist "%INKCUT%" (
  echo HOSACO Inkcut is not installed.
  echo Run Install-HOSACO-Inkcut.ps1 from PowerShell first.
  pause
  exit /b 1
)
"%INKCUT%" %*
endlocal
