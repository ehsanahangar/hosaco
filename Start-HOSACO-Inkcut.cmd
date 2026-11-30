@echo off
setlocal
set "ROOT=%~dp0"
set "PYTHON=%ROOT%.venv\Scripts\python.exe"
if not exist "%PYTHON%" (
  echo HOSACO Inkcut is not installed.
  echo Run Install-HOSACO-Inkcut.ps1 from PowerShell first.
  pause
  exit /b 1
)
if not defined HOSACO_LANGUAGE set "HOSACO_LANGUAGE=en"
set "QT_API=pyqt5"
set "PYQTGRAPH_QT_LIB=PyQt5"
"%PYTHON%" -m hosaco_inkcut %*
endlocal
