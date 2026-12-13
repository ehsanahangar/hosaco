[CmdletBinding()]
param(
    [ValidateSet('Setup', 'Check', 'Cleanup', 'RemovePort')]
    [string]$Action = 'Setup',
    [string]$SourceQueueName = 'HOSACO HC-630 (Independent V1.6.2)',
    [string]$OutputDirectory = '',
    [string]$SessionFile = '',
    [string]$PortName = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run PowerShell as Administrator. This script creates or removes only a temporary Local File Port and capture queue.'
    }
}

function Remove-TemporaryLocalFilePort {
    param([Parameter(Mandatory = $true)][string]$PortName)

    $usersOfPort = @(Get-Printer -ErrorAction Stop | Where-Object {
        [string]::Equals([string]$_.PortName, $PortName, [StringComparison]::OrdinalIgnoreCase)
    })
    if ($usersOfPort.Count -gt 0) {
        Write-Warning ("Local File Port is still assigned to another queue and was left unchanged: " + $PortName)
        return
    }

    try {
        Remove-PrinterPort -Name $PortName -ErrorAction Stop
        Write-Host ("Removed the temporary Local File Port using PrintManagement: " + $PortName)
        return
    }
    catch {
        Write-Warning ("PrintManagement could not remove the temporary Local File Port; retrying through the Windows spooler Xcv interface: " + $_.Exception.Message)
    }

    $xcvSource = @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

public static class HosacoLocalPortCleanup
{
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct PRINTER_DEFAULTS
    {
        public IntPtr pDatatype;
        public IntPtr pDevMode;
        public uint DesiredAccess;
    }

    [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool OpenPrinter(string name, out IntPtr printer, ref PRINTER_DEFAULTS defaults);

    [DllImport("winspool.drv", EntryPoint = "XcvDataW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool XcvData(
        IntPtr xcv,
        string command,
        byte[] inputData,
        uint inputLength,
        IntPtr outputData,
        uint outputLength,
        out uint bytesNeeded,
        out uint monitorStatus);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    private static extern bool ClosePrinter(IntPtr printer);

    public static void DeletePort(string portName)
    {
        var defaults = new PRINTER_DEFAULTS { DesiredAccess = 0x00000001 }; // SERVER_ACCESS_ADMINISTER
        IntPtr xcv = IntPtr.Zero;
        if (!OpenPrinter(",XcvPort " + portName, out xcv, ref defaults))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "OpenPrinter(XcvPort) failed.");

        try
        {
            var input = Encoding.Unicode.GetBytes(portName + "\0");
            uint bytesNeeded;
            uint monitorStatus;
            if (!XcvData(xcv, "DeletePort", input, (uint)input.Length,
                         IntPtr.Zero, 0, out bytesNeeded, out monitorStatus))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "XcvData(DeletePort) transport failed.");
            if (monitorStatus != 0)
                throw new Win32Exception((int)monitorStatus, "The Local Port monitor rejected DeletePort.");
        }
        finally
        {
            ClosePrinter(xcv);
        }
    }
}
'@

    if (-not ('HosacoLocalPortCleanup' -as [type])) {
        Add-Type -TypeDefinition $xcvSource -Language CSharp
    }
    [HosacoLocalPortCleanup]::DeletePort($PortName)

    $stillPresent = Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue
    if ($stillPresent) {
        throw ("The Windows spooler accepted DeletePort but the port remains registered: " + $PortName)
    }
    Write-Host ("Removed the temporary Local File Port through the Windows spooler Xcv interface: " + $PortName)
}

function Read-CaptureSession {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'Specify -SessionFile using the path printed by the Setup action.'
    }
    $fullPath = [IO.Path]::GetFullPath($Path)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw "Capture session file was not found: $fullPath"
    }
    $value = Get-Content -LiteralPath $fullPath -Raw | ConvertFrom-Json
    foreach ($required in @('CaptureQueueName', 'DriverName', 'PortName', 'OutputFile', 'PrintProcessor', 'Datatype')) {
        if (-not $value.PSObject.Properties[$required] -or [string]::IsNullOrWhiteSpace([string]$value.$required)) {
            throw "Capture session file is missing '$required'."
        }
    }
    if (-not ([string]$value.CaptureQueueName).StartsWith('HOSACO HC-630 (FreeHand Capture ', [StringComparison]::Ordinal)) {
        throw 'The session file does not identify a queue created by this FreeHand capture tool.'
    }
    if ([IO.Path]::GetFullPath([string]$value.PortName) -ine [IO.Path]::GetFullPath([string]$value.OutputFile)) {
        throw 'The session Local Port and output file do not match; refusing to operate on this session.'
    }
    return $value
}

Assert-Administrator

if ($Action -eq 'RemovePort') {
    if ([string]::IsNullOrWhiteSpace($PortName) -or -not [IO.Path]::IsPathFullyQualified($PortName)) {
        throw 'Specify -PortName as the full path of the temporary Local File Port created by this test.'
    }
    Remove-TemporaryLocalFilePort -PortName ([IO.Path]::GetFullPath($PortName))
    return
}

if ($Action -eq 'Setup') {
    $source = Get-Printer -Name $SourceQueueName -ErrorAction Stop
    if ($source.PrintProcessor -ne 'WinPrint' -or $source.Datatype -ne 'NT EMF 1.008') {
        throw ("The source HOSACO queue must use WinPrint / NT EMF 1.008 so this capture preserves the native GDI path. Current: Processor='{0}', Datatype='{1}'. No queue or port was changed." -f $source.PrintProcessor, $source.Datatype)
    }

    $driver = Get-PrinterDriver -Name $source.DriverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    if ($driver.MajorVersion -ne 3) {
        throw "The source queue is not using the expected V3 driver. MajorVersion=$($driver.MajorVersion)."
    }

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
        $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::Desktop)
        $OutputDirectory = Join-Path $desktop ("HOSACO-FreeHand-Capture-" + $stamp)
    }
    $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

    $captureFile = Join-Path $OutputDirectory 'FreeHand-Job.prn'
    $sessionPath = Join-Path $OutputDirectory 'FreeHand-Capture-Session.json'
    $captureQueueName = "HOSACO HC-630 (FreeHand Capture $stamp)"

    if (Test-Path -LiteralPath $captureFile) {
        throw "Capture file already exists; refusing to overwrite it: $captureFile"
    }
    if (Test-Path -LiteralPath $sessionPath) {
        throw "Capture session already exists; choose a new output directory: $sessionPath"
    }
    if (Get-Printer -Name $captureQueueName -ErrorAction SilentlyContinue) {
        throw "Capture queue already exists: $captureQueueName"
    }
    if (Get-PrinterPort -Name $captureFile -ErrorAction SilentlyContinue) {
        throw "A printer port already uses this output path: $captureFile"
    }

    $portCreated = $false
    $queueCreated = $false
    try {
        Add-PrinterPort -Name $captureFile -ErrorAction Stop
        $portCreated = $true

        $addPrinterArgs = @{
            Name = $captureQueueName
            DriverName = $source.DriverName
            PortName = $captureFile
            PrintProcessor = 'WinPrint'
            Datatype = 'NT EMF 1.008'
            ErrorAction = 'Stop'
        }
        Add-Printer @addPrinterArgs
        $queueCreated = $true

        $captureQueue = Get-Printer -Name $captureQueueName -ErrorAction Stop
        if ($captureQueue.DriverName -ne $source.DriverName -or
            [IO.Path]::GetFullPath([string]$captureQueue.PortName) -ine [IO.Path]::GetFullPath($captureFile) -or
            $captureQueue.PrintProcessor -ne 'WinPrint' -or
            $captureQueue.Datatype -ne 'NT EMF 1.008') {
            throw ("Capture queue verification failed: " + ($captureQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))
        }

        $session = [ordered]@{
            FormatVersion = 1
            CreatedLocal = (Get-Date).ToString('o')
            SourceQueueName = $source.Name
            SourcePortName = $source.PortName
            CaptureQueueName = $captureQueue.Name
            DriverName = $captureQueue.DriverName
            PortName = [IO.Path]::GetFullPath($captureFile)
            OutputFile = [IO.Path]::GetFullPath($captureFile)
            PrintProcessor = $captureQueue.PrintProcessor
            Datatype = $captureQueue.Datatype
        }
        $session | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $sessionPath -Encoding UTF8

        Write-Host ''
        Write-Host 'PASS: a separate FreeHand capture queue was created.' -ForegroundColor Green
        Write-Host ("Source queue:  " + $source.Name)
        Write-Host ("Capture queue: " + $captureQueue.Name)
        Write-Host ("Driver:        " + $captureQueue.DriverName)
        Write-Host 'Spool type:    WinPrint / NT EMF 1.008'
        Write-Host ("Output file:   " + $captureFile)
        Write-Host ("Session file:  " + $sessionPath)
        Write-Host ''
        Write-Host 'In FreeHand, open File > Print and select the Capture queue above.'
        Write-Host 'Open Properties and set the required HOSACO width X and feed length Y for this job.'
        Write-Host 'Print the test drawing ONCE. Use a page containing a square, a circle and one diagonal line.'
        Write-Host 'This queue writes to a local file; it does not use the COM port and cannot move the plotter.'
        Write-Host 'After printing, run this same script with -Action Check and the Session file path.'
    }
    catch {
        if ($queueCreated) {
            try { Remove-Printer -Name $captureQueueName -ErrorAction SilentlyContinue } catch {}
        }
        if ($portCreated) {
            try { Remove-PrinterPort -Name $captureFile -ErrorAction SilentlyContinue } catch {}
        }
        throw
    }
    return
}

$sessionData = Read-CaptureSession -Path $SessionFile

if ($Action -eq 'Check') {
    $queue = Get-Printer -Name ([string]$sessionData.CaptureQueueName) -ErrorAction SilentlyContinue
    if (-not $queue) {
        throw 'The capture queue no longer exists. Do not recreate it before checking the session file.'
    }
    if ($queue.DriverName -ne [string]$sessionData.DriverName -or
        [IO.Path]::GetFullPath([string]$queue.PortName) -ine [IO.Path]::GetFullPath([string]$sessionData.PortName) -or
        $queue.PrintProcessor -ne 'WinPrint' -or
        $queue.Datatype -ne 'NT EMF 1.008') {
        throw 'The capture queue settings no longer match the saved session; refusing to read an unrelated output file.'
    }

    if (-not (Test-Path -LiteralPath ([string]$sessionData.OutputFile) -PathType Leaf)) {
        Write-Warning 'No captured print file exists yet. Print one job from FreeHand to the Capture queue, then run Check again.'
        Write-Host ("Expected output: " + $sessionData.OutputFile)
        return
    }

    $item = Get-Item -LiteralPath ([string]$sessionData.OutputFile)
    if ($item.Length -le 0) {
        throw 'The captured print file exists but is empty. Inspect the Windows PrintService and HOSACO logs before retrying.'
    }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    Write-Host 'PASS: a non-empty FreeHand print job was captured.' -ForegroundColor Green
    Write-Host ("File:   " + $item.FullName)
    Write-Host ("Bytes:  " + $item.Length)
    Write-Host ("SHA256: " + $hash)
    Write-Host ("Queue:  " + $sessionData.CaptureQueueName)
    Write-Host 'Upload this .prn file and the HOSACO diagnostic ZIP for analysis.'
    return
}

if ($Action -eq 'Cleanup') {
    $queue = Get-Printer -Name ([string]$sessionData.CaptureQueueName) -ErrorAction SilentlyContinue
    if ($queue) {
        if ($queue.DriverName -ne [string]$sessionData.DriverName -or
            [IO.Path]::GetFullPath([string]$queue.PortName) -ine [IO.Path]::GetFullPath([string]$sessionData.PortName)) {
            throw 'The queue name now points to different driver/port settings; refusing to remove it.'
        }
        Remove-Printer -Name ([string]$sessionData.CaptureQueueName) -ErrorAction Stop
        Write-Host ("Removed capture queue: " + $sessionData.CaptureQueueName)
    }

    $port = Get-PrinterPort -Name ([string]$sessionData.PortName) -ErrorAction SilentlyContinue
    if ($port) {
        Remove-TemporaryLocalFilePort -PortName ([string]$sessionData.PortName)
    }

    Write-Host ("Capture file and session metadata were preserved in: " + (Split-Path -Parent $SessionFile))
    return
}
