param(
    [Parameter(Mandatory = $true)]
    [string]$BaselinePackageDirectory,
    [Parameter(Mandatory = $true)]
    [string]$UpdatedPackageDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$driverName = 'HOSACO HC-630 Independent V1.2'
$environment = 'Windows x64'
$queueName = 'HOSACO CI Upgrade Verification'
$portName = 'NUL:'
$createdPort = $false
$queueCreated = $false

function Get-FileSha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Expected file is missing: $Path" }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Import-TestPackageCertificate([string]$PackageDirectory) {
    $certPath = Join-Path $PackageDirectory 'HOSACO-HC630-TestSigning.cer'
    if (-not (Test-Path -LiteralPath $certPath -PathType Leaf)) { throw "Test certificate missing: $certPath" }
    Import-Certificate -FilePath $certPath -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
    Import-Certificate -FilePath $certPath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
}

function Stage-DriverPackage([string]$InfPath) {
    $output = (& "$env:WINDIR\System32\pnputil.exe" /add-driver $InfPath 2>&1 | Out-String)
    $exitCode = $LASTEXITCODE
    Write-Host $output
    if ($exitCode -ne 0) { throw "pnputil failed to stage '$InfPath' (exit $exitCode)." }
    $match = [regex]::Match($output, '(?im)^\s*Published Name\s*:\s*(oem\d+\.inf)\s*$')
    if (-not $match.Success) { throw "pnputil succeeded but no published oem INF was identified for '$InfPath'." }
    $publishedPath = Join-Path "$env:WINDIR\INF" $match.Groups[1].Value
    if (-not (Test-Path -LiteralPath $publishedPath -PathType Leaf)) { throw "Published INF path missing: $publishedPath" }
    return $publishedPath
}

function Get-RegisteredDriver {
    return Get-PrinterDriver -Name $driverName -PrinterEnvironment $environment -ErrorAction Stop
}

function Assert-RegisteredHashes([string]$Label, [string]$PackageDirectory) {
    $registered = Get-RegisteredDriver
    $expectedGpd = Get-FileSha256 (Join-Path $PackageDirectory 'HOSACO-HC630-V3.gpd')
    $expectedUi = Get-FileSha256 (Join-Path $PackageDirectory 'HOSACOUI.dll')
    $dataFile = [string]$registered.DataFile
    $actualGpd = Get-FileSha256 $dataFile
    if ($actualGpd -ne $expectedGpd) { throw "${Label}: registered GPD is stale. Expected=$expectedGpd Actual=$actualGpd Path=$dataFile" }
    $uiPaths = @($registered.DependentFiles | Where-Object { [System.IO.Path]::GetFileName([string]$_) -ieq 'HOSACOUI.dll' })
    if ($uiPaths.Count -ne 1) { throw "${Label}: expected one registered HOSACOUI.dll path; found $($uiPaths.Count)." }
    $actualUi = Get-FileSha256 ([string]$uiPaths[0])
    if ($actualUi -ne $expectedUi) { throw "${Label}: registered HOSACOUI.dll is stale. Expected=$expectedUi Actual=$actualUi Path=$($uiPaths[0])" }
    Write-Host "$Label PASS: GPD=$actualGpd; HOSACOUI.dll=$actualUi"
}

try {
    $baselineDir = (Resolve-Path -LiteralPath $BaselinePackageDirectory).Path
    $updatedDir = (Resolve-Path -LiteralPath $UpdatedPackageDirectory).Path
    $baselineInf = Join-Path $baselineDir 'HOSACO-HC630-V3.inf'
    $updatedInf = Join-Path $updatedDir 'HOSACO-HC630-V3.inf'
    if (-not (Test-Path -LiteralPath $baselineInf -PathType Leaf)) { throw "Baseline INF missing: $baselineInf" }
    if (-not (Test-Path -LiteralPath $updatedInf -PathType Leaf)) { throw "Updated INF missing: $updatedInf" }

    $service = Get-Service -Name Spooler
    if ($service.Status -ne 'Running') {
        Start-Service -Name Spooler
        (Get-Service -Name Spooler).WaitForStatus('Running', [TimeSpan]::FromSeconds(30))
    }

    Import-TestPackageCertificate $baselineDir
    Import-TestPackageCertificate $updatedDir
    if (Get-PrinterDriver -Name $driverName -PrinterEnvironment $environment -ErrorAction SilentlyContinue) {
        throw 'A HOSACO driver is already registered on this runner; clean-runner test isolation failed.'
    }

    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class HosacoInstallPackageApi {
    [DllImport("winspool.drv", EntryPoint = "InstallPrinterDriverFromPackageW",
        CharSet = CharSet.Unicode, ExactSpelling = true)]
    public static extern int Install(string server, string infPath, string driverName,
        string environment, uint flags);
}
'@

    Write-Host 'STEP 1: stage and register baseline package (driver absent).'
    $baselinePublishedInf = Stage-DriverPackage $baselineInf
    $baselineHr = [HosacoInstallPackageApi]::Install($null, $baselinePublishedInf, $driverName, $environment, [uint32]1)
    if ($baselineHr -ne 0) { throw ('Baseline package registration failed: HRESULT 0x{0:X8}; INF={1}' -f $baselineHr, $baselinePublishedInf) }
    Assert-RegisteredHashes 'NEW DRIVER REGISTRATION' $baselineDir

    if (-not (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) {
        Add-PrinterPort -Name $portName -ErrorAction Stop
        $createdPort = $true
    }
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
    $queueCreated = $true
    $queueBefore = Get-Printer -Name $queueName -ErrorAction Stop

    Write-Host 'STEP 2: stage updated package while the old driver and queue remain registered.'
    $updatedPublishedInf = Stage-DriverPackage $updatedInf

    Write-Host 'STEP 3: exercise Add-PrinterDriver fallback with the old driver already registered.'
    Add-PrinterDriver -Name $driverName -InfPath $updatedPublishedInf -PrinterEnvironment $environment -ErrorAction Stop
    Assert-RegisteredHashes 'EXISTING DRIVER UPDATE FALLBACK' $updatedDir

    $queueAfter = Get-Printer -Name $queueName -ErrorAction Stop
    foreach ($property in @('Name', 'DriverName', 'PortName', 'PrintProcessor', 'Datatype')) {
        if ([string]$queueAfter.$property -cne [string]$queueBefore.$property) {
            throw "Queue preservation failed for '$property'. Before='$($queueBefore.$property)' After='$($queueAfter.$property)'"
        }
    }

    Write-Host 'QUEUE PRESERVATION PASS: name, driver, port, processor and datatype are unchanged.'
    Write-Host "Baseline INF: $baselinePublishedInf"
    Write-Host "Updated INF: $updatedPublishedInf"
    Write-Host 'PASS: existing-driver refresh path and installed-file hashes.'
}
finally {
    if ($queueCreated -and (Get-Printer -Name $queueName -ErrorAction SilentlyContinue)) {
        Remove-Printer -Name $queueName -Confirm:$false -ErrorAction SilentlyContinue
    }
    if ($createdPort -and (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) {
        Remove-PrinterPort -Name $portName -Confirm:$false -ErrorAction SilentlyContinue
    }
}
