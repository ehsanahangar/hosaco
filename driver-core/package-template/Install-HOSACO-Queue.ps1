# Windows PowerShell 5.1 compatible installer. Keep this file ASCII-only (UTF-8 without BOM is read as ANSI by Windows PowerShell 5.1).
[CmdletBinding()]
param(
    [string]$PrinterName = 'HOSACO HC-630',
    [string]$DriverName = 'HOSACO HC-630 Plotter',
    [string]$PortName = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'Run PowerShell as Administrator.' }

$inf = Join-Path $PSScriptRoot 'HOSACO-HC630.inf'
$dll = Join-Path $PSScriptRoot 'amd64\HOSACOFilter.dll'
$cat = Join-Path $PSScriptRoot 'HOSACO-HC630.cat'
$certificatePath = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSigning.cer'
foreach ($file in @($inf, $dll, $cat, $certificatePath)) {
    if (-not (Test-Path -LiteralPath $file)) { throw "Package is incomplete. Missing file: $file" }
}

if ([string]::IsNullOrWhiteSpace($PortName)) {
    $detected = @()
    $devices = Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.PNPDeviceID -like 'USB\VID_4348&PID_5523*' }
    foreach ($device in $devices) {
        if ($device.Name -match '\((COM\d+)\)' -and $Matches[1] -ine 'COM9') { $detected += $Matches[1] }
    }
    $detected = @($detected | Select-Object -Unique)
    if ($detected.Count -eq 1) {
        $PortName = $detected[0]
    } elseif ($detected.Count -gt 1) {
        Write-Host ("CH341 devices found: " + ($detected -join ', '))
        $PortName = Read-Host 'Enter the COM port connected to the HC-630 (for example COM7)'
    } else {
        $ports = [System.IO.Ports.SerialPort]::GetPortNames() | Where-Object { $_ -ine 'COM9' } | Sort-Object
        if (-not $ports) { throw 'No COM port found. Connect the CH341 adapter and install the WCH driver.' }
        Write-Host ("Available COM ports: " + ($ports -join ', '))
        $PortName = Read-Host 'Enter the COM port connected to the HC-630 (for example COM7)'
    }
}

$portBase = $PortName.TrimEnd(':')
if ($portBase -ieq 'COM9') { throw 'COM9 is reserved and blocked by the HOSACO installer.' }
if ($portBase -notmatch '^COM\d+
if ($portBase -notin [System.IO.Ports.SerialPort]::GetPortNames()) { throw "Port $portBase is not present in Windows." }
$PortName = $portBase + ':'

if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) {
    throw "A printer queue named '$PrinterName' already exists. Inspect it before running the installer again."
}
$driverQueues = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.DriverName -eq $DriverName })
if ($driverQueues.Count -gt 0) {
    $names = ($driverQueues | ForEach-Object { $_.Name }) -join ', '
    throw "Driver '$DriverName' is in use by these queues: $names. Installation stopped to protect existing queues."
}

Write-Host ''
Write-Host 'Safety: installation creates a Windows printer queue but sends no movement command to the plotter.' -ForegroundColor Yellow
Write-Host "Printer: $PrinterName"
Write-Host "Driver:  $DriverName"
Write-Host "Port:    $PortName"
Write-Host 'This package uses a self-signed test certificate. It is for local testing only, not WHQL or commercial release.' -ForegroundColor Yellow
$approval = Read-Host 'Type INSTALL to trust the test certificate, stage the package, and create the printer queue'
if ($approval -cne 'INSTALL') { Write-Host 'Cancelled. No changes were made.'; exit 0 }

$certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certificatePath)
if ($certificate.HasPrivateKey -or $certificate.Subject -ne $certificate.Issuer) {
    throw 'The package certificate is not the expected public self-signed test certificate.'
}
foreach ($storePath in @('Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher')) {
    $trusted = Get-ChildItem -Path $storePath | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint }
    if (-not $trusted) {
        Import-Certificate -FilePath $certificatePath -CertStoreLocation $storePath | Out-Null
    }
}
Write-Host 'Public test certificate is present in the local Windows trust stores.' -ForegroundColor Green

Write-Host 'Staging the driver package...' -ForegroundColor Cyan

# PnPUtil's /add-driver syntax was introduced in Windows 10 version 1607.
# Windows 8 and 8.1 require the legacy -a syntax. We only stage the package;
# the CH341 USB-serial adapter is not itself the HC-630 printer PnP device.
$pnputilHelp = @(& pnputil.exe /? 2>&1 | ForEach-Object { [string]$_ })
$pnputilSupportsModernSyntax = (($pnputilHelp -join [Environment]::NewLine) -match '(?i)/add-driver')
if ($pnputilSupportsModernSyntax) {
    $pnputilOutput = @(& pnputil.exe /add-driver $inf 2>&1)
} else {
    $pnputilOutput = @(& pnputil.exe -a $inf 2>&1)
}
$pnputilExitCode = $LASTEXITCODE
$pnputilOutput | ForEach-Object { Write-Host $_ }
if ($pnputilExitCode -ne 0) { throw "pnputil failed with exit code $pnputilExitCode." }

# Add-PrinterDriver requires the INF path inside the Driver Store, not the
# original extracted package directory. Prefer pnputil's published-name
# output; older Windows versions may omit it, so fall back to an exact SHA-256
# match against the OEM INF copies in %windir%\INF.
$publishedInf = $null
foreach ($line in $pnputilOutput) {
    if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') {
        $publishedInf = $Matches[1]
        break
    }
}
if (-not $publishedInf) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $sourceHash = [BitConverter]::ToString(
            $sha.ComputeHash([System.IO.File]::ReadAllBytes($inf))
        ).Replace('-', '')
        $infDirectory = Join-Path $env:windir 'INF'
        foreach ($candidate in (Get-ChildItem -LiteralPath $infDirectory -Filter 'oem*.inf' -ErrorAction Stop)) {
            $candidateHash = [BitConverter]::ToString(
                $sha.ComputeHash([System.IO.File]::ReadAllBytes($candidate.FullName))
            ).Replace('-', '')
            if ($candidateHash -eq $sourceHash) {
                $publishedInf = $candidate.Name
                break
            }
        }
    } finally {
        $sha.Dispose()
    }
}
if (-not $publishedInf) {
    throw 'pnputil staged the package but its published oemXX.inf could not be identified safely.'
}
$driverStoreInf = Join-Path (Join-Path $env:windir 'INF') $publishedInf
if (-not (Test-Path -LiteralPath $driverStoreInf)) {
    throw "The published driver INF was not found in the Driver Store: $driverStoreInf"
}
Write-Host "Published driver INF: $driverStoreInf" -ForegroundColor Green

$existingDriver = Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue
if ($existingDriver) {
    Write-Host 'Replacing the previous spooler registration for this test driver...' -ForegroundColor Cyan
    Remove-PrinterDriver -Name $DriverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
}
Add-PrinterDriver -Name $DriverName -InfPath $driverStoreInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop

$registeredDriver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
if ([System.IO.Path]::GetFileName($registeredDriver.DataFile) -ne 'HOSACO-HC630.gpd') {
    throw "The registered driver is using an unexpected data file: $($registeredDriver.DataFile)"
}

if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
    Add-PrinterPort -Name $PortName -ErrorAction Stop
}
Write-Host 'Creating the Windows printer queue...' -ForegroundColor Cyan
$queueCreationFailures = @()
try {
    Add-Printer -Name $PrinterName -DriverName $DriverName -PortName $PortName -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
} catch {
    $queueCreationFailures += "Add-Printer: " + $_.Exception.ToString()
}

$createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue

if (-not $createdQueue) {
    try {
        # Create a real HOSACO queue through the native spooler API.
        if (-not ('HOSACOInstallerNativePrinter' -as [type])) {
            $nativeSource = @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct HOSACOInstallerPrinterInfo2 {
    [MarshalAs(UnmanagedType.LPWStr)] public string pServerName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPrinterName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pShareName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPortName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pDriverName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pComment;
    [MarshalAs(UnmanagedType.LPWStr)] public string pLocation;
    public IntPtr pDevMode;
    [MarshalAs(UnmanagedType.LPWStr)] public string pSepFile;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPrintProcessor;
    [MarshalAs(UnmanagedType.LPWStr)] public string pDatatype;
    [MarshalAs(UnmanagedType.LPWStr)] public string pParameters;
    public IntPtr pSecurityDescriptor;
    public uint Attributes;
    public uint Priority;
    public uint DefaultPriority;
    public uint StartTime;
    public uint UntilTime;
    public uint Status;
    public uint cJobs;
    public uint AveragePPM;
}

public static class HOSACOInstallerNativePrinter {
    [DllImport("winspool.drv", EntryPoint = "AddPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr AddPrinter(string serverName, uint level, ref HOSACOInstallerPrinterInfo2 info);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ClosePrinter(IntPtr printer);
}
'@
            Add-Type -TypeDefinition $nativeSource
        }

        $nativeInfo = New-Object HOSACOInstallerPrinterInfo2
        $nativeInfo.pPrinterName = $PrinterName
        $nativeInfo.pPortName = $PortName
        $nativeInfo.pDriverName = $DriverName
        $nativeInfo.pPrintProcessor = 'WinPrint'
        $nativeInfo.pDatatype = $null
        $nativeInfo.Attributes = 0x40
        $nativeHandle = [HOSACOInstallerNativePrinter]::AddPrinter($null, 2, [ref]$nativeInfo)
        if ($nativeHandle -eq [IntPtr]::Zero) {
            $nativeError = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
            $nativeMessage = (New-Object ComponentModel.Win32Exception($nativeError)).Message
            throw "AddPrinterW failed: $nativeError ($nativeMessage)"
        }

        [HOSACOInstallerNativePrinter]::ClosePrinter($nativeHandle) | Out-Null
        Start-Sleep -Milliseconds 500
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
        if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
            throw "AddPrinterW verification mismatch: driver='$($createdQueue.DriverName)', port='$($createdQueue.PortName)'."
        }
        Write-Host 'Queue created directly with the HOSACO driver through Win32 AddPrinterW.' -ForegroundColor Green
    } catch {
        $queueCreationFailures += "AddPrinterW direct queue creation: " + $_.Exception.ToString()
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
    }
}

if (-not $createdQueue) {
    try {
        # PrintUIEntry is a second direct installation path using the HOSACO INF.
        $printUiArgs = @(
            'printui.dll,PrintUIEntry',
            '/if',
            '/b', $PrinterName,
            '/f', $inf,
            '/m', $DriverName,
            '/r', $PortName,
            '/u',
            '/q'
        )
        & rundll32.exe @printUiArgs
        $printUiExit = $LASTEXITCODE
        Start-Sleep -Seconds 2
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
        if (-not $createdQueue -or $createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
            throw "PrintUIEntry did not create the expected HOSACO queue (rundll32 exit code: $printUiExit)."
        }
        Write-Host 'Queue created directly from the HOSACO INF through PrintUIEntry.' -ForegroundColor Green
    } catch {
        $queueCreationFailures += "PrintUIEntry direct queue creation: " + $_.Exception.ToString()
    }
}

if (-not $createdQueue) {
    Write-Host 'Printer queue creation failed. Error details:' -ForegroundColor Red
    Write-Host ($queueCreationFailures -join [Environment]::NewLine)
    Write-Host 'Registered driver details:' -ForegroundColor Yellow
    Get-PrinterDriver -Name $DriverName | Format-List Name, PrinterEnvironment, MajorVersion, DriverPath, ConfigFile, DataFile, InfPath, IsPackageAware, DependentFiles
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            Get-WinEvent -LogName $logName -MaxEvents 20 -ErrorAction Stop |
                Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message |
                Format-List | Out-String | Write-Host
        } catch {}
    }
    throw "Printer queue creation failed using Add-Printer and AddPrinterW. $($queueCreationFailures -join ' | ')"
}

$createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
    throw "Queue verification failed. Driver='$($createdQueue.DriverName)' Port='$($createdQueue.PortName)'"
}

Write-Host ''
Write-Host "Printer queue created and verified: $PrinterName -> $PortName" -ForegroundColor Green
Write-Host 'No movement command was sent to the plotter.'
Write-Host 'The COM port can be changed later in Printer Properties > Ports > Configure Port.'
Write-Host 'Configure 9600 / 8 / None / 1 / XON-XOFF and keep DTR and RTS disabled.'
Write-Host 'For the first hardware test, install a pen and remove the cutting blade.'
) { throw "Invalid port name: $PortName" }
if ($portBase -notin [System.IO.Ports.SerialPort]::GetPortNames()) { throw "Port $portBase is not present in Windows." }
$PortName = $portBase + ':'

if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) {
    throw "A printer queue named '$PrinterName' already exists. Inspect it before running the installer again."
}
$driverQueues = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.DriverName -eq $DriverName })
if ($driverQueues.Count -gt 0) {
    $names = ($driverQueues | ForEach-Object { $_.Name }) -join ', '
    throw "Driver '$DriverName' is in use by these queues: $names. Installation stopped to protect existing queues."
}

Write-Host ''
Write-Host 'Safety: installation creates a Windows printer queue but sends no movement command to the plotter.' -ForegroundColor Yellow
Write-Host "Printer: $PrinterName"
Write-Host "Driver:  $DriverName"
Write-Host "Port:    $PortName"
Write-Host 'This package uses a self-signed test certificate. It is for local testing only, not WHQL or commercial release.' -ForegroundColor Yellow
$approval = Read-Host 'Type INSTALL to trust the test certificate, stage the package, and create the printer queue'
if ($approval -cne 'INSTALL') { Write-Host 'Cancelled. No changes were made.'; exit 0 }

$certificate = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($certificatePath)
if ($certificate.HasPrivateKey -or $certificate.Subject -ne $certificate.Issuer) {
    throw 'The package certificate is not the expected public self-signed test certificate.'
}
foreach ($storePath in @('Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher')) {
    $trusted = Get-ChildItem -Path $storePath | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint }
    if (-not $trusted) {
        Import-Certificate -FilePath $certificatePath -CertStoreLocation $storePath | Out-Null
    }
}
Write-Host 'Public test certificate is present in the local Windows trust stores.' -ForegroundColor Green

Write-Host 'Staging the driver package...' -ForegroundColor Cyan

# PnPUtil's /add-driver syntax was introduced in Windows 10 version 1607.
# Windows 8 and 8.1 require the legacy -a syntax. We only stage the package;
# the CH341 USB-serial adapter is not itself the HC-630 printer PnP device.
$pnputilHelp = @(& pnputil.exe /? 2>&1 | ForEach-Object { [string]$_ })
$pnputilSupportsModernSyntax = (($pnputilHelp -join [Environment]::NewLine) -match '(?i)/add-driver')
if ($pnputilSupportsModernSyntax) {
    $pnputilOutput = @(& pnputil.exe /add-driver $inf 2>&1)
} else {
    $pnputilOutput = @(& pnputil.exe -a $inf 2>&1)
}
$pnputilExitCode = $LASTEXITCODE
$pnputilOutput | ForEach-Object { Write-Host $_ }
if ($pnputilExitCode -ne 0) { throw "pnputil failed with exit code $pnputilExitCode." }

# Add-PrinterDriver requires the INF path inside the Driver Store, not the
# original extracted package directory. Prefer pnputil's published-name
# output; older Windows versions may omit it, so fall back to an exact SHA-256
# match against the OEM INF copies in %windir%\INF.
$publishedInf = $null
foreach ($line in $pnputilOutput) {
    if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') {
        $publishedInf = $Matches[1]
        break
    }
}
if (-not $publishedInf) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $sourceHash = [BitConverter]::ToString(
            $sha.ComputeHash([System.IO.File]::ReadAllBytes($inf))
        ).Replace('-', '')
        $infDirectory = Join-Path $env:windir 'INF'
        foreach ($candidate in (Get-ChildItem -LiteralPath $infDirectory -Filter 'oem*.inf' -ErrorAction Stop)) {
            $candidateHash = [BitConverter]::ToString(
                $sha.ComputeHash([System.IO.File]::ReadAllBytes($candidate.FullName))
            ).Replace('-', '')
            if ($candidateHash -eq $sourceHash) {
                $publishedInf = $candidate.Name
                break
            }
        }
    } finally {
        $sha.Dispose()
    }
}
if (-not $publishedInf) {
    throw 'pnputil staged the package but its published oemXX.inf could not be identified safely.'
}
$driverStoreInf = Join-Path (Join-Path $env:windir 'INF') $publishedInf
if (-not (Test-Path -LiteralPath $driverStoreInf)) {
    throw "The published driver INF was not found in the Driver Store: $driverStoreInf"
}
Write-Host "Published driver INF: $driverStoreInf" -ForegroundColor Green

$existingDriver = Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue
if ($existingDriver) {
    Write-Host 'Replacing the previous spooler registration for this test driver...' -ForegroundColor Cyan
    Remove-PrinterDriver -Name $DriverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
}
Add-PrinterDriver -Name $DriverName -InfPath $driverStoreInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop

$registeredDriver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
if ([System.IO.Path]::GetFileName($registeredDriver.DataFile) -ne 'HOSACO-HC630.gpd') {
    throw "The registered driver is using an unexpected data file: $($registeredDriver.DataFile)"
}

if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
    Add-PrinterPort -Name $PortName -ErrorAction Stop
}
Write-Host 'Creating the Windows printer queue...' -ForegroundColor Cyan
$queueCreationFailures = @()
try {
    Add-Printer -Name $PrinterName -DriverName $DriverName -PortName $PortName -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
} catch {
    $queueCreationFailures += "Add-Printer: " + $_.Exception.ToString()
}

$createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue

if (-not $createdQueue) {
    try {
        # Create a real HOSACO queue through the native spooler API.
        if (-not ('HOSACOInstallerNativePrinter' -as [type])) {
            $nativeSource = @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
public struct HOSACOInstallerPrinterInfo2 {
    [MarshalAs(UnmanagedType.LPWStr)] public string pServerName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPrinterName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pShareName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPortName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pDriverName;
    [MarshalAs(UnmanagedType.LPWStr)] public string pComment;
    [MarshalAs(UnmanagedType.LPWStr)] public string pLocation;
    public IntPtr pDevMode;
    [MarshalAs(UnmanagedType.LPWStr)] public string pSepFile;
    [MarshalAs(UnmanagedType.LPWStr)] public string pPrintProcessor;
    [MarshalAs(UnmanagedType.LPWStr)] public string pDatatype;
    [MarshalAs(UnmanagedType.LPWStr)] public string pParameters;
    public IntPtr pSecurityDescriptor;
    public uint Attributes;
    public uint Priority;
    public uint DefaultPriority;
    public uint StartTime;
    public uint UntilTime;
    public uint Status;
    public uint cJobs;
    public uint AveragePPM;
}

public static class HOSACOInstallerNativePrinter {
    [DllImport("winspool.drv", EntryPoint = "AddPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern IntPtr AddPrinter(string serverName, uint level, ref HOSACOInstallerPrinterInfo2 info);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ClosePrinter(IntPtr printer);
}
'@
            Add-Type -TypeDefinition $nativeSource
        }

        $nativeInfo = New-Object HOSACOInstallerPrinterInfo2
        $nativeInfo.pPrinterName = $PrinterName
        $nativeInfo.pPortName = $PortName
        $nativeInfo.pDriverName = $DriverName
        $nativeInfo.pPrintProcessor = 'WinPrint'
        $nativeInfo.pDatatype = $null
        $nativeInfo.Attributes = 0x40
        $nativeHandle = [HOSACOInstallerNativePrinter]::AddPrinter($null, 2, [ref]$nativeInfo)
        if ($nativeHandle -eq [IntPtr]::Zero) {
            $nativeError = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
            $nativeMessage = (New-Object ComponentModel.Win32Exception($nativeError)).Message
            throw "AddPrinterW failed: $nativeError ($nativeMessage)"
        }

        [HOSACOInstallerNativePrinter]::ClosePrinter($nativeHandle) | Out-Null
        Start-Sleep -Milliseconds 500
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
        if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
            throw "AddPrinterW verification mismatch: driver='$($createdQueue.DriverName)', port='$($createdQueue.PortName)'."
        }
        Write-Host 'Queue created directly with the HOSACO driver through Win32 AddPrinterW.' -ForegroundColor Green
    } catch {
        $queueCreationFailures += "AddPrinterW direct queue creation: " + $_.Exception.ToString()
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
    }
}

if (-not $createdQueue) {
    try {
        # PrintUIEntry is a second direct installation path using the HOSACO INF.
        $printUiArgs = @(
            'printui.dll,PrintUIEntry',
            '/if',
            '/b', $PrinterName,
            '/f', $inf,
            '/m', $DriverName,
            '/r', $PortName,
            '/u',
            '/q'
        )
        & rundll32.exe @printUiArgs
        $printUiExit = $LASTEXITCODE
        Start-Sleep -Seconds 2
        $createdQueue = Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue
        if (-not $createdQueue -or $createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
            throw "PrintUIEntry did not create the expected HOSACO queue (rundll32 exit code: $printUiExit)."
        }
        Write-Host 'Queue created directly from the HOSACO INF through PrintUIEntry.' -ForegroundColor Green
    } catch {
        $queueCreationFailures += "PrintUIEntry direct queue creation: " + $_.Exception.ToString()
    }
}

if (-not $createdQueue) {
    Write-Host 'Printer queue creation failed. Error details:' -ForegroundColor Red
    Write-Host ($queueCreationFailures -join [Environment]::NewLine)
    Write-Host 'Registered driver details:' -ForegroundColor Yellow
    Get-PrinterDriver -Name $DriverName | Format-List Name, PrinterEnvironment, MajorVersion, DriverPath, ConfigFile, DataFile, InfPath, IsPackageAware, DependentFiles
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            Get-WinEvent -LogName $logName -MaxEvents 20 -ErrorAction Stop |
                Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message |
                Format-List | Out-String | Write-Host
        } catch {}
    }
    throw "Printer queue creation failed using Add-Printer and AddPrinterW. $($queueCreationFailures -join ' | ')"
}

$createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
    throw "Queue verification failed. Driver='$($createdQueue.DriverName)' Port='$($createdQueue.PortName)'"
}

Write-Host ''
Write-Host "Printer queue created and verified: $PrinterName -> $PortName" -ForegroundColor Green
Write-Host 'No movement command was sent to the plotter.'
Write-Host 'The COM port can be changed later in Printer Properties > Ports > Configure Port.'
Write-Host 'Configure 9600 / 8 / None / 1 / XON-XOFF and keep DTR and RTS disabled.'
Write-Host 'For the first hardware test, install a pen and remove the cutting blade.'
