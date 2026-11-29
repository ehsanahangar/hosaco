[CmdletBinding()]
param(
    [string]$PythonLauncher = "py",
    [string]$PythonVersion = "3.11"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Venv = Join-Path $Root ".venv"
$VenvPython = Join-Path $Venv "Scripts\python.exe"
$InkcutCommit = "2e1462bf12424063defc7803fcfbc13f5a98ab10"
$InkcutArchive = "https://github.com/inkcut/inkcut/archive/$InkcutCommit.zip"

Write-Host "HOSACO HC-630 / Inkcut setup" -ForegroundColor Cyan
Write-Host "Using Python $PythonVersion x64"

if (-not (Get-Command $PythonLauncher -ErrorAction SilentlyContinue)) {
    throw "Python launcher '$PythonLauncher' was not found. Install Python 3.11 x64 with the Python launcher, then retry."
}

& $PythonLauncher "-$PythonVersion" -c "import platform,sys; assert sys.version_info[:2] == (3,11), sys.version; assert platform.architecture()[0] == '64bit'; print(sys.version)"
if ($LASTEXITCODE -ne 0) { throw "Python $PythonVersion x64 is required." }

if (-not (Test-Path -LiteralPath $VenvPython)) {
    & $PythonLauncher "-$PythonVersion" -m venv $Venv
    if ($LASTEXITCODE -ne 0) { throw "Could not create virtual environment." }
}

& $VenvPython -m pip install --upgrade pip setuptools wheel
if ($LASTEXITCODE -ne 0) { throw "Could not update pip tooling." }

& $VenvPython -m pip install "PyQt5==5.15.11"
if ($LASTEXITCODE -ne 0) { throw "Could not install PyQt5." }

# Install the pinned Inkcut source archive. No Git command-line tool is needed.
& $VenvPython -m pip install $InkcutArchive
if ($LASTEXITCODE -ne 0) { throw "Could not install the pinned Inkcut source archive." }

& $VenvPython -m pip install (Join-Path $Root "inkcut-plugin")
if ($LASTEXITCODE -ne 0) { throw "Could not install the HOSACO HC-630 Inkcut plugin." }

& $VenvPython -m pip check
if ($LASTEXITCODE -ne 0) { throw "Python dependency check failed." }

Write-Host ""
Write-Host "Installation completed." -ForegroundColor Green
Write-Host "Start Inkcut with: .\Start-HOSACO-Inkcut.cmd"
Write-Host "The plotter is not contacted during installation."
