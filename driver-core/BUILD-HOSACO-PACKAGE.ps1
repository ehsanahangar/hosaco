[CmdletBinding()]
param(
    [ValidateSet('Debug','Release')]
    [string]$Configuration = 'Release',
    [string]$Inf2CatOs = '10_25H2_X64',
    [string]$SignThumbprint = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = $PSScriptRoot
$solution = Join-Path $root 'windows-filter\HOSACOFilter.sln'
$package = Join-Path $root 'package-template'
$filterDll = Join-Path $root "windows-filter\bin\$Configuration\HOSACOFilter.dll"
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
if (-not (Test-Path $vswhere)) { throw 'Visual Studio Installer / vswhere.exe پیدا نشد.' }
$vs = & $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -property installationPath
if (-not $vs) { throw 'Visual Studio 2022 با MSBuild نصب نیست.' }
$msbuild = Join-Path $vs 'MSBuild\Current\Bin\MSBuild.exe'
if (-not (Test-Path $msbuild)) { throw 'MSBuild.exe پیدا نشد.' }

Write-Host 'Building HOSACO XPS filter (x64)...' -ForegroundColor Cyan
& $msbuild $solution /m /t:Build "/p:Configuration=$Configuration" /p:Platform=x64 /v:minimal
if ($LASTEXITCODE -ne 0) { throw "MSBuild failed: $LASTEXITCODE" }
if (-not (Test-Path $filterDll)) { throw "Filter DLL not produced: $filterDll" }

$amd64 = Join-Path $package 'amd64'
New-Item -ItemType Directory -Force -Path $amd64 | Out-Null
Copy-Item -LiteralPath $filterDll -Destination (Join-Path $amd64 'HOSACOFilter.dll') -Force

function Find-WindowsKitTool {
    param(
        [Parameter(Mandatory)][string]$Name,
        [switch]$X64
    )

    $roots = [System.Collections.Generic.List[string]]::new()
    $registryKeys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Kits\Installed Roots'
    )

    foreach ($keyPath in $registryKeys) {
        $key = Get-ItemProperty -Path $keyPath -ErrorAction SilentlyContinue
        if ($null -eq $key) { continue }
        foreach ($propertyName in @('WdkBinRootVersioned', 'WdkBinRoot')) {
            $property = $key.PSObject.Properties[$propertyName]
            $value = if ($property) { $property.Value } else { $null }
            if ($value -and (Test-Path -LiteralPath $value)) { $roots.Add($value) }
        }
        $kitsRootProperty = $key.PSObject.Properties['KitsRoot10']
        $kitsRoot = if ($kitsRootProperty) { $kitsRootProperty.Value } else { $null }
        if ($kitsRoot -and (Test-Path -LiteralPath $kitsRoot)) { $roots.Add((Join-Path $kitsRoot 'bin')) }
    }

    foreach ($candidate in @(
        (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'),
        (Join-Path $env:ProgramFiles 'Windows Kits\10\bin')
    )) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { $roots.Add($candidate) }
    }
    # CI restores official WDK/SDK NuGet packages into the repository-level packages folder.
    $repoPackages = Join-Path (Split-Path $PSScriptRoot -Parent) 'packages'
    if (Test-Path -LiteralPath $repoPackages) { $roots.Add($repoPackages) }

    $fromPath = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($fromPath) {
        $path = if ($fromPath.Source) { $fromPath.Source } else { $fromPath.Path }
        if ($path -and (Test-Path -LiteralPath $path)) {
            if (-not $X64 -or $path -match '\\x64\\signtool\.exe$') {
                return (Get-Item -LiteralPath $path)
            }
        }
    }

    foreach ($rootPath in ($roots | Select-Object -Unique)) {
        $matches = Get-ChildItem -LiteralPath $rootPath -Filter $Name -File -Recurse -ErrorAction SilentlyContinue
        if ($X64) { $matches = $matches | Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } }
        $found = $matches | Sort-Object FullName -Descending | Select-Object -First 1
        if ($found) { return $found }
    }
    return $null
}

$inf2cat = Find-WindowsKitTool -Name 'Inf2Cat.exe'
if (-not $inf2cat) { throw 'Inf2Cat.exe پیدا نشد؛ مسیرهای ثبت‌شده WDK و Windows Kits بررسی شدند.' }
Write-Host 'Generating driver catalog...' -ForegroundColor Cyan
& $inf2cat.FullName "/driver:$package" "/os:$Inf2CatOs"
if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed: $LASTEXITCODE" }

$cat = Join-Path $package 'HOSACO-HC630.cat'
if ($SignThumbprint) {
    $signtool = Find-WindowsKitTool -Name 'signtool.exe' -X64
    if (-not $signtool) { throw 'signtool.exe پیدا نشد.' }
    & $signtool.FullName sign /fd SHA256 /sha1 $SignThumbprint $cat
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed: $LASTEXITCODE" }
} else {
    Write-Warning 'CAT ساخته شد ولی امضا نشده است؛ Windows 11 بسته بدون امضای مورد اعتماد را نصب نمی‌کند.'
}

Write-Host "Build complete. Package folder: $package" -ForegroundColor Green
Write-Host 'بعد از امضای کاتالوگ، Install-HOSACO-Queue.ps1 را با Run as Administrator اجرا کنید.'
