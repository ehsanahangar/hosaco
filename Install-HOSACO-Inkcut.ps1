[CmdletBinding()]
param(
    # Optional: py, python, or a full path to python.exe.
    # When omitted, the installer discovers Python automatically.
    [string]$PythonLauncher = "",
    [string]$PythonVersion = "3.11"
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Venv = Join-Path $Root ".venv"
$VenvPython = Join-Path $Venv "Scripts\python.exe"
$InkcutCommit = "2e1462bf12424063defc7803fcfbc13f5a98ab10"
$InkcutArchive = "https://github.com/inkcut/inkcut/archive/$InkcutCommit.zip"

Write-Host "HOSACO HC-630 / Inkcut setup" -ForegroundColor Cyan
Write-Host "Required Python: $PythonVersion x64"

# Find a Python executable. The Python Launcher (py.exe) is optional.
$candidates = @()
if (-not [string]::IsNullOrWhiteSpace($PythonLauncher)) {
    $candidates += $PythonLauncher
} else {
    $candidates += @("py", "python", "python3.11")
    $candidates += @(
        (Join-Path $env:LocalAppData "Programs\Python\Python311\python.exe"),
        (Join-Path $env:ProgramFiles "Python311\python.exe"),
        "C:\Python311\python.exe"
    )
}

$PythonExecutable = $null
$PythonPrefix = @()
foreach ($candidate in $candidates) {
    if ([string]::IsNullOrWhiteSpace($candidate)) { continue }

    $resolvedPath = $null
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
        $resolvedPath = (Resolve-Path -LiteralPath $candidate).Path
    } else {
        $resolved = Get-Command $candidate -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($resolved) { $resolvedPath = $resolved.Source }
    }
    if (-not $resolvedPath) { continue }

    # Only py.exe accepts the -3.11 selector. A direct python.exe is checked in place.
    $candidatePrefix = @()
    if ([System.IO.Path]::GetFileName($resolvedPath) -ieq "py.exe") {
        $candidatePrefix = @("-$PythonVersion")
    }

    Write-Host "Checking Python candidate: $resolvedPath"
    & $resolvedPath @candidatePrefix -c "import platform,sys; assert sys.version_info[:2] == (3,11); assert platform.architecture()[0] == '64bit'; print(sys.version)" 2>$null
    if ($LASTEXITCODE -eq 0) {
        $PythonExecutable = $resolvedPath
        $PythonPrefix = $candidatePrefix
        break
    }
    Write-Host "Skipping candidate: it is not Python $PythonVersion x64."
}

if (-not $PythonExecutable) {
    throw "Python $PythonVersion x64 was not found. Install it from python.org, or rerun with -PythonLauncher 'C:\Path\To\python.exe'. The separate 'py.exe' launcher is not required."
}

Write-Host "Using Python executable: $PythonExecutable"

if (-not (Test-Path -LiteralPath $VenvPython)) {
    & $PythonExecutable @PythonPrefix -m venv $Venv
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
