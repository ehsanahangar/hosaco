[CmdletBinding()]
param(
    [string]$PackagePath = '.\driver-core\package-template',
    [Parameter(Mandatory)][string]$CertificateThumbprint
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-PublishedInf {
    param([string]$SourceInf,[object[]]$PnpOutput)
    foreach ($line in $PnpOutput) {
        if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') { return $Matches[1] }
    }
    $hash = (Get-FileHash -LiteralPath $SourceInf -Algorithm SHA256).Hash
    foreach ($candidate in (Get-ChildItem -LiteralPath (Join-Path $env:windir 'INF') -Filter 'oem*.inf' -File)) {
        if ((Get-FileHash -LiteralPath $candidate.FullName -Algorithm SHA256).Hash -eq $hash) {
            return $candidate.Name
        }
    }
    return $null
}

function Get-InfVersion {
    param([string]$InfPath)
    $line = Select-String -LiteralPath $InfPath -Pattern '^\s*DriverVer\s*=' | Select-Object -First 1
    if (-not $line) { throw "DriverVer missing from $InfPath" }
    $m = [regex]::Match($line.Line,'^\s*DriverVer\s*=\s*[^,]+,\s*(\d+(?:\.\d+){1,3})\s*$')
    if (-not $m.Success) { throw "Invalid DriverVer in $InfPath" }
    return [Version]$m.Groups[1].Value
}

# Use the documented V4 package registration API for both baseline installation and update.
# Microsoft documents InstallPrinterDriverFromPackageW in Spoolss.dll.
if (-not ('HOSACOPrinterPackageApi' -as [type])) {
    $nativeSource = @'
using System;
using System.Runtime.InteropServices;

public static class HOSACOPrinterPackageApi {
    [DllImport("Spoolss.dll",
        EntryPoint = "InstallPrinterDriverFromPackageW",
        CharSet = CharSet.Unicode,
        ExactSpelling = true,
        PreserveSig = true)]
    public static extern int InstallPrinterDriverFromPackage(
        string serverName,
        string infPath,
        string driverName,
        string environment,
        uint flags);
}
'@
    Add-Type -TypeDefinition $nativeSource -ErrorAction Stop
}

function Install-HOSACOPrinterPackage {
    param(
        [Parameter(Mandatory)][string]$InfPath,
        [Parameter(Mandatory)][string]$DriverName,
        [uint32]$Flags = 0
    )
    $hr = [HOSACOPrinterPackageApi]::InstallPrinterDriverFromPackage(
        $null, $InfPath, $DriverName, 'Windows x64', $Flags
    )
    if ($hr -ne 0) {
        throw ('InstallPrinterDriverFromPackage failed for {0}: HRESULT 0x{1:X8}' -f
            $InfPath, ($hr -band 0xffffffffL))
    }
}

$package = (Resolve-Path -LiteralPath $PackagePath).Path
$newInf = Join-Path $package 'HOSACO-HC630.inf'
$newFilter = Join-Path $package 'amd64\HOSACOFilter.dll'
$certPath = Join-Path $package 'HOSACO-HC630-TestSigning.cer'
$driverName = 'HOSACO HC-630 Plotter'
$queueName = 'HOSACO-CI-INPLACE-UPDATE'
$portName = 'HOSACO-CI-INPLACE:'
$oldDir = Join-Path $PWD 'artifacts\HOSACO-InPlace-Update-Smoke\old-0.5.2.0'
$oldPublishedInf = $null
$newPublishedInf = $null
$createdPort = $false
$failure = $null
$report = Join-Path $PWD 'artifacts\in-place-update-smoke.txt'
New-Item -ItemType Directory -Force -Path (Split-Path $report -Parent) | Out-Null

try {
    foreach ($file in @($newInf,$newFilter,$certPath)) {
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Required package file missing: $file" }
    }
    if (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue) {
        throw 'The baseline driver is already installed before this isolated test.'
    }
    if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) {
        throw 'The in-place update test queue already exists.'
    }

    # Inf2Cat is architecture-neutral in this WDK package and may live under x86;
    # the repository workflow itself resolves it without an x64 path restriction.
    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -match '\\x64\\signtool\.exe$' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat or x64 SignTool not found.' }

    $certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certPath)
    if ($certificate.Thumbprint -ne $CertificateThumbprint) { throw 'Package certificate thumbprint mismatch.' }
    foreach ($store in @('Cert:\LocalMachine\Root','Cert:\LocalMachine\TrustedPublisher')) {
        if (-not (Get-ChildItem -Path $store | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint })) {
            Import-Certificate -FilePath $certPath -CertStoreLocation $store | Out-Null
        }
    }

    New-Item -ItemType Directory -Force -Path $oldDir | Out-Null
    Copy-Item -Path (Join-Path $package '*') -Destination $oldDir -Recurse -Force
    $oldInf = Join-Path $oldDir 'HOSACO-HC630.inf'
    $oldInfText = Get-Content -LiteralPath $oldInf -Raw
    $oldInfText = [regex]::Replace($oldInfText,'(?im)^\s*DriverVer\s*=.*$','DriverVer=11/30/2026,0.5.2.0')
    Set-Content -LiteralPath $oldInf -Value $oldInfText -Encoding ASCII
    Remove-Item -LiteralPath (Join-Path $oldDir 'HOSACO-HC630.cat') -Force -ErrorAction SilentlyContinue

    & $inf2cat.FullName "/driver:$oldDir" '/os:10_25H2_X64'
    if ($LASTEXITCODE -ne 0) { throw "Old package Inf2Cat failed: $LASTEXITCODE" }
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint (Join-Path $oldDir 'HOSACO-HC630.cat')
    if ($LASTEXITCODE -ne 0) { throw "Old package catalog signing failed: $LASTEXITCODE" }

    $oldStage = @(& pnputil.exe /add-driver $oldInf 2>&1)
    $oldStageExit = $LASTEXITCODE
    $oldStage | ForEach-Object { Write-Host $_ }
    if ($oldStageExit -ne 0) { throw "Baseline package staging failed: $oldStageExit" }
    $oldPublishedInf = Get-PublishedInf -SourceInf $oldInf -PnpOutput $oldStage
    if (-not $oldPublishedInf) { throw 'Could not identify the staged 0.5.2.0 package.' }
    $oldStoreInf = Join-Path (Join-Path $env:windir 'INF') $oldPublishedInf

    # Register the baseline package through the supported PrintManagement cmdlet.
    # This avoids hard-coding a private DLL export name in the test harness.
    Install-HOSACOPrinterPackage -InfPath $oldStoreInf -DriverName $driverName -Flags 0
    $oldRegistered = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $oldVersion = Get-InfVersion -InfPath $oldRegistered.InfPath
    if ($oldVersion -ne [Version]'0.5.2.0') { throw "Baseline driver version mismatch: $oldVersion" }

    Add-PrinterPort -Name $portName -ErrorAction Stop
    $createdPort = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
    $queueBefore = Get-Printer -Name $queueName -ErrorAction Stop

    $newStage = @(& pnputil.exe /add-driver $newInf 2>&1)
    $newStageExit = $LASTEXITCODE
    $newStage | ForEach-Object { Write-Host $_ }
    if ($newStageExit -ne 0) { throw "New package staging failed: $newStageExit" }
    $newPublishedInf = Get-PublishedInf -SourceInf $newInf -PnpOutput $newStage
    if (-not $newPublishedInf) { throw 'Could not identify the staged 0.5.3.0 package.' }
    $newStoreInf = Join-Path (Join-Path $env:windir 'INF') $newPublishedInf

    # Update the existing driver registration in place. The CI assertion below
    # verifies the new INF/filter and that the existing queue properties are unchanged.
    Install-HOSACOPrinterPackage -InfPath $newStoreInf -DriverName $driverName -Flags 0

    $updatedDriver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $updatedVersion = Get-InfVersion -InfPath $updatedDriver.InfPath
    if ($updatedVersion -ne [Version]'0.5.3.0') {
        throw "Updated driver registration reports $updatedVersion, expected 0.5.3.0."
    }
    $filterPath = @($updatedDriver.DependentFiles | Where-Object {
        [System.IO.Path]::GetFileName([string]$_) -ieq 'HOSACOFilter.dll'
    }) | Select-Object -First 1
    if (-not $filterPath -or -not (Test-Path -LiteralPath $filterPath)) {
        throw 'Updated HOSACOFilter.dll was not found.'
    }
    if ((Get-FileHash -LiteralPath $filterPath -Algorithm SHA256).Hash -ne
        (Get-FileHash -LiteralPath $newFilter -Algorithm SHA256).Hash) {
        throw 'Updated HOSACOFilter.dll hash mismatch.'
    }

    $queueAfter = Get-Printer -Name $queueName -ErrorAction Stop
    if ($queueAfter.Name -ne $queueBefore.Name -or
        $queueAfter.DriverName -ne $queueBefore.DriverName -or
        $queueAfter.PortName -ne $queueBefore.PortName -or
        $queueAfter.Datatype -ne $queueBefore.Datatype -or
        $queueAfter.PrintProcessor -ne $queueBefore.PrintProcessor) {
        throw 'Existing queue properties changed during the in-place upgrade.'
    }

    @(
        'In-place driver update: PASS'
        'Before: 0.5.2.0'
        ('After: ' + $updatedVersion)
        ('Queue retained: ' + $queueAfter.Name)
        ('Port retained: ' + $queueAfter.PortName)
        ('Datatype retained: ' + $queueAfter.Datatype)
        ('Filter hash verified: ' + $filterPath)
        'No plotter motion or print job was sent.'
    ) | Set-Content -LiteralPath $report -Encoding UTF8
    Write-Host 'PASS: the existing queue was retained during the in-place driver upgrade.' -ForegroundColor Green
} catch {
    $failure = $_.Exception.ToString()
    @('In-place driver update: FAIL',$failure) | Set-Content -LiteralPath $report -Encoding UTF8
    Write-Host $failure -ForegroundColor Red
} finally {
    try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {}
    try { Remove-PrinterDriver -Name $driverName -PrinterEnvironment 'Windows x64' -ErrorAction SilentlyContinue } catch {}
    if ($oldPublishedInf) { try { pnputil.exe /delete-driver $oldPublishedInf /uninstall | Out-Null } catch {} }
    if ($newPublishedInf) { try { pnputil.exe /delete-driver $newPublishedInf /uninstall | Out-Null } catch {} }
    if ($createdPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
}

if ($failure) { throw 'In-place driver upgrade test failed. Inspect artifacts\in-place-update-smoke.txt.' }
