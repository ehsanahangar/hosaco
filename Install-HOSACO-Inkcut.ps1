[CmdletBinding()]
param(
    # Optional: py, python, or a full path to python.exe.
    # When omitted, the installer discovers Python automatically.
    [string]$PythonLauncher = "",
    [string]$PythonVersion = "3.11",
    [switch]$CheckPythonOnly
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

function Test-PythonCandidate {
    param(
        [Parameter(Mandatory = $true)][string]$Executable,
        [string[]]$Prefix = @()
    )

    # Run the candidate through .NET Process rather than PowerShell's native
    # command pipeline. A failing executable (notably the Microsoft Store
    # app-execution alias) can write to stderr; with ErrorActionPreference=Stop
    # PowerShell may turn that stderr into a terminating NativeCommandError.
    # Capturing both streams here makes a bad candidate a normal False result.
    $probe = "import platform,sys; assert sys.version_info[:2] == (3,11); assert platform.architecture()[0] == '64bit'; print(sys.version)"
    $arguments = @()
    if ($Prefix) { $arguments += $Prefix }
    $arguments += @("-c", $probe)
    $quotedArguments = foreach ($argument in $arguments) {
        '"' + ([string]$argument).Replace('"', '\"') + '"'
    }

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $Executable
    $startInfo.Arguments = $quotedArguments -join " "
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) { return $false }
        $stdout = $process.StandardOutput.ReadToEnd()
        $stderr = $process.StandardError.ReadToEnd()
        $process.WaitForExit()
        if ($process.ExitCode -eq 0) {
            if (-not [string]::IsNullOrWhiteSpace($stdout)) {
                Write-Host "  $($stdout.Trim())"
            }
            return $true
        }
        if (-not [string]::IsNullOrWhiteSpace($stderr)) {
            Write-Host "  Candidate check failed: $($stderr.Trim())" -ForegroundColor DarkGray
        }
        return $false
    } catch {
        Write-Host "  Could not run candidate: $($_.Exception.Message)" -ForegroundColor DarkGray
        return $false
    } finally {
        $process.Dispose()
    }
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

    # The WindowsApps entry is only Microsoft's Store-installation shortcut,
    # not a reliable Python installation path. Ignore it and keep searching.
    if ($resolvedPath -match '\\Microsoft\\WindowsApps\\python(?:3\.11)?\.exe$') {
        Write-Host "Ignoring Microsoft Store Python execution alias: $resolvedPath"
        continue
    }

    # Only py.exe accepts the -3.11 selector. A direct python.exe is checked in place.
    $candidatePrefix = @()
    if ([System.IO.Path]::GetFileName($resolvedPath) -ieq "py.exe") {
        $candidatePrefix = @("-$PythonVersion")
    }

    Write-Host "Checking Python candidate: $resolvedPath"
    if (Test-PythonCandidate -Executable $resolvedPath -Prefix $candidatePrefix) {
        $PythonExecutable = $resolvedPath
        $PythonPrefix = $candidatePrefix
        break
    }
    Write-Host "Skipping candidate: it is not Python $PythonVersion x64."
}

if (-not $PythonExecutable) {
    throw "Python $PythonVersion x64 was not found. The Microsoft Store execution alias was skipped. Install Python 3.11 x64 from python.org, make sure it is installed (not just the WindowsApps alias), or rerun with -PythonLauncher 'C:\Path\To\python.exe'. The separate 'py.exe' launcher is not required."
}

Write-Host "Using Python executable: $PythonExecutable"

if ($CheckPythonOnly) {
    Write-Host "Python discovery check passed." -ForegroundColor Green
    exit 0
}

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
