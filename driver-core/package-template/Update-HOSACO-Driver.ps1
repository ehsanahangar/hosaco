# HOSACO HC-630 in-place V4 driver updater.
# Windows PowerShell 5.1 compatible. Does not remove or recreate the printer queue.
[CmdletBinding()]
param(
    [string]$PrinterName = 'HOSACO HC-630',
    [string]$DriverName = 'HOSACO HC-630 Plotter'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-InfDriverVersion {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Driver INF not found: $Path"
    }
    $matches = @(Select-String -LiteralPath $Path -Pattern '^\s*DriverVer\s*=')
    if ($matches.Count -ne 1) { throw "Expected one DriverVer entry in $Path" }
    $m = [regex]::Match($matches[0].Line, '^\s*DriverVer\s*=\s*[^,]+,\s*(\d+(?:\.\d+){1,3})\s*$')
    if (-not $m.Success) { throw "Could not parse DriverVer from $($Path): $($matches[0].Line)" }
    return [Version]$m.Groups[1].Value
}

function Get-PrinterDriverId {
    param([Parameter(Mandatory)][string]$Path)
    $text = Get-Content -LiteralPath $Path -Raw
    $m = [regex]::Match($text, '(?im)^\s*"HOSACO HC-630 Plotter"\s*=\s*[^,]+,\s*(\{[0-9A-F-]+\})')
    if (-not $m.Success) { throw "HOSACO PrinterDriverID not found in $Path" }
    return $m.Groups[1].Value.ToUpperInvariant()
}

function Get-InstalledPublishedInf {
    param([Parameter(Mandatory)][string]$SourceInf)
    $sourceHash = (Get-FileHash -LiteralPath $SourceInf -Algorithm SHA256).Hash
    $infDir = Join-Path $env:windir 'INF'
    foreach ($candidate in (Get-ChildItem -LiteralPath $infDir -Filter 'oem*.inf' -File -ErrorAction Stop)) {
        if ((Get-FileHash -LiteralPath $candidate.FullName -Algorithm SHA256).Hash -eq $sourceHash) {
            return $candidate.Name
        }
    }
    return $null
}

function Get-DriverFilterPath {
    param($Driver)
    $paths = @($Driver.DependentFiles | Where-Object {
        [System.IO.Path]::GetFileName([string]$_) -ieq 'HOSACOFilter.dll'
    })
    if ($paths.Count -eq 0) { return $null }
    return [string]$paths[0]
}

$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $admin) { throw 'Run PowerShell as Administrator.' }
if ($PSVersionTable.PSVersion.Major -ne 5) {
    Write-Warning 'This updater is designed for Windows PowerShell 5.1; continuing only if the required print cmdlets are available.'
}

$packageRoot = $PSScriptRoot
$newInf = Join-Path $packageRoot 'HOSACO-HC630.inf'
$newCat = Join-Path $packageRoot 'HOSACO-HC630.cat'
$newCer = Join-Path $packageRoot 'HOSACO-HC630-TestSigning.cer'
$newFilter = Join-Path $packageRoot 'amd64\HOSACOFilter.dll'
foreach ($required in @(
    $newInf, $newCat, $newCer, $newFilter,
    (Join-Path $packageRoot 'HOSACO-HC630.gpd'),
    (Join-Path $packageRoot 'HOSACO-HC630-pipelineconfig.xml'),
    (Join-Path $packageRoot 'HOSACO-HC630-manifest.ini')
)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
        throw "Incomplete HOSACO package. Missing: $required"
    }
}

$queue = Get-Printer -Name $PrinterName -ErrorAction Stop
if ($queue.DriverName -ne $DriverName) {
    throw "Queue '$PrinterName' uses unexpected driver '$($queue.DriverName)'. No changes made."
}
if ($queue.PortName -notmatch '^COM\d+:?$') {
    throw "Queue is not attached to a COM port (current port: '$($queue.PortName)'). No changes made."
}
if ($queue.Datatype -ne 'RAW' -or $queue.PrintProcessor -ine 'winprint') {
    throw "Unexpected queue pipeline (processor='$($queue.PrintProcessor)', datatype='$($queue.Datatype)'). No changes made."
}
$pendingJobs = @(Get-PrintJob -PrinterName $PrinterName -ErrorAction SilentlyContinue)
if ($pendingJobs.Count -gt 0) {
    throw "The queue has $($pendingJobs.Count) pending job(s). Clear/finish them before updating."
}

$oldDriver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
$oldInf = [string]$oldDriver.InfPath
if (-not (Test-Path -LiteralPath $oldInf -PathType Leaf)) {
    throw "Could not locate the currently installed driver's INF: $oldInf"
}
$oldVersion = Get-InfDriverVersion -Path $oldInf
$newVersion = Get-InfDriverVersion -Path $newInf
if ($newVersion -le $oldVersion) {
    throw "Package version $newVersion is not newer than the installed version $oldVersion."
}
$oldDriverId = Get-PrinterDriverId -Path $oldInf
$newDriverId = Get-PrinterDriverId -Path $newInf
if ($oldDriverId -ne $newDriverId) {
    throw "PrinterDriverID mismatch (installed=$oldDriverId, package=$newDriverId). In-place update stopped."
}

$certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($newCer)
if ($certificate.HasPrivateKey -or $certificate.Subject -ne $certificate.Issuer) {
    throw 'The package certificate is not the expected public self-signed test certificate.'
}
$catSignature = Get-AuthenticodeSignature -FilePath $newCat
if (-not $catSignature.SignerCertificate -or
    $catSignature.SignerCertificate.Thumbprint -ne $certificate.Thumbprint) {
    throw 'The package catalog signer does not match the included test certificate.'
}

$rootStore = 'Cert:\LocalMachine\Root'
$publisherStore = 'Cert:\LocalMachine\TrustedPublisher'
$hadRootCertificate = [bool](Get-ChildItem -Path $rootStore | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint })
$hadPublisherCertificate = [bool](Get-ChildItem -Path $publisherStore | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint })

Write-Host ''
Write-Host 'HOSACO HC-630 in-place driver update' -ForegroundColor Cyan
Write-Host "Queue:           $($queue.Name)"
Write-Host "Driver:          $DriverName"
Write-Host "Current version: $oldVersion"
Write-Host "Package version: $newVersion"
Write-Host "Port preserved:  $($queue.PortName)"
Write-Host "Datatype:        $($queue.Datatype)"
Write-Host 'Method: stage signed package, then use the Windows printer-package upgrade API.'
Write-Host 'The updater will NOT remove, rename, or recreate the queue; it sends no plotter commands.'
Write-Host 'A backup of the existing DriverStore package and queue settings will be saved first.' -ForegroundColor Yellow
$approval = Read-Host "Type UPGRADE-HOSACO-$newVersion to continue"
if ($approval -cne "UPGRADE-HOSACO-$newVersion") {
    Write-Host 'Cancelled. No changes were made.'
    exit 0
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$backupRoot = Join-Path $env:ProgramData ("HOSACO\HC630\DriverBackups\" + $oldVersion + "-to-" + $newVersion + "-" + $stamp)
$backupOldPackage = Join-Path $backupRoot 'previous-driver-store-package'
New-Item -ItemType Directory -Force -Path $backupOldPackage | Out-Null
Get-ChildItem -LiteralPath (Split-Path -Parent $oldInf) -Force |
    Copy-Item -Destination $backupOldPackage -Recurse -Force

$queueSnapshot = [ordered]@{
    Name = $queue.Name
    DriverName = $queue.DriverName
    PortName = $queue.PortName
    PrintProcessor = $queue.PrintProcessor
    Datatype = $queue.Datatype
    Shared = $queue.Shared
    Published = $queue.Published
    InstalledInf = $oldInf
    InstalledDriverVersion = [string]$oldVersion
}
$queueSnapshot | ConvertTo-Json -Depth 4 |
    Set-Content -LiteralPath (Join-Path $backupRoot 'queue-before-update.json') -Encoding UTF8

$certificateAddedToRoot = $false
$certificateAddedToPublisher = $false
$packageStaged = $false
$updateAttempted = $false
$rollbackSucceeded = $false

try {
    if (-not $hadRootCertificate) {
        Import-Certificate -FilePath $newCer -CertStoreLocation $rootStore | Out-Null
        $certificateAddedToRoot = $true
    }
    if (-not $hadPublisherCertificate) {
        Import-Certificate -FilePath $newCer -CertStoreLocation $publisherStore | Out-Null
        $certificateAddedToPublisher = $true
    }

    $catSignature = Get-AuthenticodeSignature -FilePath $newCat
    if ($catSignature.Status -ne 'Valid' -or
        $catSignature.SignerCertificate.Thumbprint -ne $certificate.Thumbprint) {
        throw "Catalog signature is not trusted/valid after importing the package certificate (status=$($catSignature.Status))."
    }

    Write-Host 'Staging the new signed package in Driver Store (no /install flag)...' -ForegroundColor Cyan
    $pnpOutput = @(& pnputil.exe /add-driver $newInf 2>&1)
    $pnpExitCode = $LASTEXITCODE
    $pnpOutput | ForEach-Object { Write-Host $_ }
    if ($pnpExitCode -ne 0) { throw "PnPUtil staging failed with exit code $pnpExitCode." }

    $publishedInf = $null
    foreach ($line in $pnpOutput) {
        if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') {
            $publishedInf = $Matches[1]
            break
        }
    }
    if (-not $publishedInf) { $publishedInf = Get-InstalledPublishedInf -SourceInf $newInf }
    if (-not $publishedInf) {
        throw 'The package was staged, but the published OEM INF could not be identified safely.'
    }
    $newStoreInf = Join-Path (Join-Path $env:windir 'INF') $publishedInf
    if (-not (Test-Path -LiteralPath $newStoreInf -PathType Leaf)) {
        throw "Published INF not found in Driver Store: $newStoreInf"
    }
    if ((Get-FileHash -LiteralPath $newStoreInf -Algorithm SHA256).Hash -ne
        (Get-FileHash -LiteralPath $newInf -Algorithm SHA256).Hash) {
        throw 'Published INF does not match the supplied package INF.'
    }
    if ((Get-InfDriverVersion -Path $newStoreInf) -ne $newVersion) {
        throw 'DriverStore INF version mismatch.'
    }
    $packageStaged = $true

    if (-not ('HOSACOPrinterPackageUpgradeApi' -as [type])) {
        $nativeSource = @'
using System;
using System.Runtime.InteropServices;

public static class HOSACOPrinterPackageUpgradeApi {
    [DllImport("winspool.drv",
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

    Write-Host 'Applying the package to the existing printer-driver registration...' -ForegroundColor Cyan
    $updateAttempted = $true
    $hr = [HOSACOPrinterPackageUpgradeApi]::InstallPrinterDriverFromPackage(
        $null, $newStoreInf, $DriverName, 'Windows x64', 0
    )
    if ($hr -ne 0) {
        throw ('InstallPrinterDriverFromPackage failed: HRESULT 0x{0:X8}' -f ($hr -band 0xffffffffL))
    }

    $driverAfter = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
    $versionAfter = Get-InfDriverVersion -Path $driverAfter.InfPath
    if ($versionAfter -ne $newVersion) {
        throw "Driver registration still reports version $versionAfter; expected $newVersion."
    }
    $filterAfter = Get-DriverFilterPath -Driver $driverAfter
    if (-not $filterAfter -or -not (Test-Path -LiteralPath $filterAfter)) {
        throw 'The updated registration does not expose an existing HOSACOFilter.dll.'
    }
    $sourceFilterHash = (Get-FileHash -LiteralPath $newFilter -Algorithm SHA256).Hash
    $installedFilterHash = (Get-FileHash -LiteralPath $filterAfter -Algorithm SHA256).Hash
    if ($installedFilterHash -ne $sourceFilterHash) {
        throw 'The installed HOSACOFilter.dll does not match the new package binary.'
    }

    $queueAfter = Get-Printer -Name $PrinterName -ErrorAction Stop
    if ($queueAfter.Name -ne $queueSnapshot.Name -or
        $queueAfter.DriverName -ne $queueSnapshot.DriverName -or
        $queueAfter.PortName -ne $queueSnapshot.PortName -or
        $queueAfter.PrintProcessor -ine $queueSnapshot.PrintProcessor -or
        $queueAfter.Datatype -ne $queueSnapshot.Datatype) {
        throw 'Queue verification failed: one or more queue properties changed unexpectedly.'
    }

    Write-Host ''
    Write-Host 'HOSACO driver updated and verified.' -ForegroundColor Green
    Write-Host "Installed version: $versionAfter"
    Write-Host "Queue: $($queueAfter.Name)"
    Write-Host "Port: $($queueAfter.PortName)"
    Write-Host "Datatype: $($queueAfter.Datatype)"
    Write-Host "Filter: $filterAfter"
    Write-Host "Backup: $backupRoot"
    Write-Host 'No plotter command was sent.'
} catch {
    $originalError = $_.Exception.Message
    Write-Host "Update failed: $originalError" -ForegroundColor Red

    if ($updateAttempted) {
        Write-Host 'Attempting to restore the original driver package without changing the queue...' -ForegroundColor Yellow
        try {
            if (-not ('HOSACOPrinterPackageUpgradeApi' -as [type])) {
                throw 'The Windows printer-package API is not available for rollback.'
            }
            $rollbackHr = [HOSACOPrinterPackageUpgradeApi]::InstallPrinterDriverFromPackage(
                $null, $oldInf, $DriverName, 'Windows x64', 1
            )
            if ($rollbackHr -ne 0) {
                throw ('Rollback API failed: HRESULT 0x{0:X8}' -f ($rollbackHr -band 0xffffffffL))
            }
            $driverRestored = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
            $restoredVersion = Get-InfDriverVersion -Path $driverRestored.InfPath
            if ($restoredVersion -ne $oldVersion) {
                throw "Rollback verification reports $restoredVersion, expected $oldVersion."
            }
            $queueRestored = Get-Printer -Name $PrinterName -ErrorAction Stop
            if ($queueRestored.PortName -ne $queueSnapshot.PortName -or
                $queueRestored.Datatype -ne $queueSnapshot.Datatype -or
                $queueRestored.DriverName -ne $queueSnapshot.DriverName) {
                throw 'Rollback completed but queue properties do not match the saved snapshot.'
            }
            $rollbackSucceeded = $true
            Write-Host "Original driver version $restoredVersion restored. Queue and COM port remain assigned." -ForegroundColor Green
        } catch {
            Write-Host ("CRITICAL: automatic rollback could not be verified: " + $_.Exception.Message) -ForegroundColor Red
            Write-Host "Original INF: $oldInf"
            Write-Host "Backup: $backupRoot"
        }
    }

    if (-not $updateAttempted -or $rollbackSucceeded) {
        if ($certificateAddedToPublisher) {
            Get-ChildItem -Path $publisherStore | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint } |
                Remove-Item -ErrorAction SilentlyContinue
        }
        if ($certificateAddedToRoot) {
            Get-ChildItem -Path $rootStore | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint } |
                Remove-Item -ErrorAction SilentlyContinue
        }
    }

    throw
}
