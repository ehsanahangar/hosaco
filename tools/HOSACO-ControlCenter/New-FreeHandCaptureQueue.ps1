[CmdletBinding()]
param(
    [ValidateSet('Setup', 'Check', 'Cleanup', 'RemovePort')]
    [string]$Action = 'Setup',
    [string]$SourceQueueName = 'HOSACO HC-630 (Independent V1.6.6)',
    [string]$OutputDirectory = '',
    [string]$SessionFile = '',
    [string]$PortName = '',
    [switch]$AllowBusyPortRetention,
    [ValidateSet('FreeHand', 'Illustrator')]
    [string]$ApplicationName = 'FreeHand'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Read-HosacoCapturedJobMetadata {
    param(
        [Parameter(Mandatory = $true)][string]$PrinterName,
        [Parameter(Mandatory = $true)][int]$JobId
    )

    $readerSource = @'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
internal struct HosacoSystemTime
{
    public ushort Year, Month, DayOfWeek, Day;
    public ushort Hour, Minute, Second, Milliseconds;
}

[StructLayout(LayoutKind.Sequential)]
internal struct HosacoJobInfo2
{
    public uint JobId;
    public IntPtr PrinterName;
    public IntPtr MachineName;
    public IntPtr UserName;
    public IntPtr DocumentName;
    public IntPtr NotifyName;
    public IntPtr DataType;
    public IntPtr PrintProcessor;
    public IntPtr Parameters;
    public IntPtr DriverName;
    public IntPtr DevMode;
    public IntPtr StatusText;
    public IntPtr SecurityDescriptor;
    public uint Status;
    public uint Priority;
    public uint Position;
    public uint StartTime;
    public uint UntilTime;
    public uint TotalPages;
    public uint Size;
    public HosacoSystemTime Submitted;
    public uint Time;
    public uint PagesPrinted;
}

public sealed class HosacoCapturedJobMetadata
{
    public int JobId { get; set; }
    public string DocumentName { get; set; }
    public bool DevmodeAvailable { get; set; }
    public bool PrivateDevmodeValid { get; set; }
    public bool OffsetsAvailable { get; set; }
    public double MediaWidthMm { get; set; }
    public double MediaLengthMm { get; set; }
    public int OffsetXmm { get; set; }
    public int OffsetYmm { get; set; }
    public int MarginMm { get; set; }
    public int RotationDegrees { get; set; }
    public int PlacementMode { get; set; }
    public int MaterialProfile { get; set; }
    public bool MirrorWidth { get; set; }
    public string MediaSource { get; set; }
    public string FormName { get; set; }
    public int DevmodeSize { get; set; }
    public int DriverExtraBytes { get; set; }
    public int DevmodeFields { get; set; }
}

public static class HosacoCapturedJobMetadataReader
{
    private const uint HosacoSignature = 0x41434F48; // H O C A signature used by the HC-630 OEM DEVMODE.
    private const uint HosacoVersion = 1;
    // OEM_DMEXTRAHEADER contains dwSize, dwSignature and dwVersion (12 bytes).
    // HOSACO_PRIVATE_DEVMODE then stores nine DWORD/LONG values (36 bytes).
    private const int MinimumPrivateSize = 48;
    private const int MinimumWidthMm = 30;
    private const int MaximumWidthMm = 630;
    private const int MinimumLengthMm = 30;
    private const int MaximumLengthMm = 4980;
    private const int DmPaperWidth = 0x00000008;
    private const int DmPaperLength = 0x00000004;

    [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool OpenPrinter(string printerName, out IntPtr printer, IntPtr defaults);

    [DllImport("winspool.drv", EntryPoint = "GetJobW", SetLastError = true)]
    private static extern bool GetJob(IntPtr printer, uint jobId, uint level, IntPtr buffer, uint bufferBytes, out uint needed);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    private static extern bool ClosePrinter(IntPtr printer);

    private static string ReadString(IntPtr pointer)
    {
        return pointer == IntPtr.Zero ? String.Empty : (Marshal.PtrToStringUni(pointer) ?? String.Empty);
    }

    public static HosacoCapturedJobMetadata Read(string printerName, int jobId)
    {
        if (String.IsNullOrWhiteSpace(printerName) || jobId <= 0)
            throw new ArgumentException("A capture queue name and positive spool job ID are required.");

        long expectedDevModeOffset = IntPtr.Size == 8 ? 80L : 40L;
        long actualDevModeOffset = Marshal.OffsetOf(typeof(HosacoJobInfo2), "DevMode").ToInt64();
        if (actualDevModeOffset != expectedDevModeOffset)
            throw new InvalidOperationException(
                "JOB_INFO_2 ABI layout mismatch: expected pDevMode at " +
                expectedDevModeOffset + ", got " + actualDevModeOffset + ".");

        IntPtr printer;
        if (!OpenPrinter(printerName, out printer, IntPtr.Zero))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "OpenPrinterW failed for the capture queue.");

        IntPtr buffer = IntPtr.Zero;
        try
        {
            uint needed;
            GetJob(printer, (uint)jobId, 2, IntPtr.Zero, 0, out needed);
            int firstError = Marshal.GetLastWin32Error();
            if (needed == 0)
                throw new Win32Exception(firstError, "GetJobW did not return a JOB_INFO_2 buffer size.");

            buffer = Marshal.AllocHGlobal(checked((int)needed));
            if (!GetJob(printer, (uint)jobId, 2, buffer, needed, out needed))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "GetJobW could not read the retained print job.");

            HosacoJobInfo2 info = (HosacoJobInfo2)Marshal.PtrToStructure(buffer, typeof(HosacoJobInfo2));
            if (info.JobId != (uint)jobId)
                throw new InvalidOperationException("GetJobW returned a different job ID than the requested capture.");
            var result = new HosacoCapturedJobMetadata
            {
                JobId = jobId,
                DocumentName = ReadString(info.DocumentName),
                DevmodeAvailable = info.DevMode != IntPtr.Zero,
                PrivateDevmodeValid = false,
                OffsetsAvailable = false,
                MediaWidthMm = 0,
                MediaLengthMm = 0,
                OffsetXmm = 0,
                OffsetYmm = 0,
                MarginMm = 0,
                RotationDegrees = 0,
                PlacementMode = 0,
                MaterialProfile = 0,
                MirrorWidth = false,
                MediaSource = "unavailable",
                FormName = String.Empty,
                DevmodeSize = 0,
                DriverExtraBytes = 0,
                DevmodeFields = 0
            };

            if (info.DevMode == IntPtr.Zero)
                return result;

            long bufferStart = buffer.ToInt64();
            long bufferEnd = checked(bufferStart + (long)needed);
            long devModeStart = info.DevMode.ToInt64();
            if (devModeStart < bufferStart || devModeStart > bufferEnd - 220)
                throw new InvalidDataException("JOB_INFO_2 pDevMode does not point inside the returned GetJobW buffer.");

            // DEVMODEW fixed layout: dmSize at byte 68, dmDriverExtra at 70,
            // dmFields at 72, dmOrientation at 76, paper length/width at 80/82,
            // and the fixed dmFormName WCHAR[32] at byte 102.
            int dmSize = (ushort)Marshal.ReadInt16(info.DevMode, 68);
            int driverExtra = (ushort)Marshal.ReadInt16(info.DevMode, 70);
            int fields = Marshal.ReadInt32(info.DevMode, 72);
            if (dmSize < 220 || checked(devModeStart + (long)dmSize + (long)driverExtra) > bufferEnd)
                throw new InvalidDataException(
                    "The captured job DEVMODE size exceeds the GetJobW buffer. dmSize=" +
                    dmSize + "; dmDriverExtra=" + driverExtra + ".");
            result.DevmodeSize = dmSize;
            result.DriverExtraBytes = driverExtra;
            result.DevmodeFields = fields;
            result.FormName = (Marshal.PtrToStringUni(IntPtr.Add(info.DevMode, 102), 32) ?? String.Empty).TrimEnd('\0');

            bool privateValid = false;
            if (dmSize >= 220 && driverExtra >= MinimumPrivateSize)
            {
                // Unidrv may place its own private bytes before the OEM plug-in
                // DEVMODE payload. Locate the unique, aligned HOSACO block by its
                // size/signature/version rather than assuming it starts at offset 0.
                IntPtr extra = IntPtr.Add(info.DevMode, dmSize);
                int candidateCount = 0;
                uint mediaWidth = 0, mediaLength = 0, margin = 0, rotation = 0;
                int offsetX = 0, offsetY = 0;
                uint placement = 0, profile = 0, mirror = 0;

                for (int candidateOffset = 0;
                     candidateOffset <= driverExtra - MinimumPrivateSize;
                     candidateOffset += 4)
                {
                    IntPtr candidate = IntPtr.Add(extra, candidateOffset);
                    int privateSize = Marshal.ReadInt32(candidate, 0);
                    if (privateSize < MinimumPrivateSize ||
                        privateSize > driverExtra - candidateOffset)
                        continue;

                    uint signature = unchecked((uint)Marshal.ReadInt32(candidate, 4));
                    uint version = unchecked((uint)Marshal.ReadInt32(candidate, 8));
                    if (signature != HosacoSignature || version != HosacoVersion)
                        continue;

                    uint widthValue = unchecked((uint)Marshal.ReadInt32(candidate, 12));
                    uint lengthValue = unchecked((uint)Marshal.ReadInt32(candidate, 16));
                    uint marginValue = unchecked((uint)Marshal.ReadInt32(candidate, 20));
                    int offsetXValue = Marshal.ReadInt32(candidate, 24);
                    int offsetYValue = Marshal.ReadInt32(candidate, 28);
                    uint rotationValue = unchecked((uint)Marshal.ReadInt32(candidate, 32));
                    uint placementValue = unchecked((uint)Marshal.ReadInt32(candidate, 36));
                    uint profileValue = unchecked((uint)Marshal.ReadInt32(candidate, 40));
                    uint mirrorValue = unchecked((uint)Marshal.ReadInt32(candidate, 44));

                    bool valuesValid =
                        widthValue >= MinimumWidthMm && widthValue <= MaximumWidthMm &&
                        lengthValue >= MinimumLengthMm && lengthValue <= MaximumLengthMm &&
                        marginValue <= 100 &&
                        (rotationValue == 0 || rotationValue == 90) &&
                        placementValue <= 2 && profileValue <= 4 && mirrorValue <= 1 &&
                        offsetXValue >= -1000 && offsetXValue <= 1000 &&
                        offsetYValue >= -1000 && offsetYValue <= 1000;

                    if (!valuesValid) continue;

                    candidateCount++;
                    mediaWidth = widthValue;
                    mediaLength = lengthValue;
                    margin = marginValue;
                    offsetX = offsetXValue;
                    offsetY = offsetYValue;
                    rotation = rotationValue;
                    placement = placementValue;
                    profile = profileValue;
                    mirror = mirrorValue;
                }

                if (candidateCount == 1)
                {
                    result.MediaWidthMm = mediaWidth;
                    result.MediaLengthMm = mediaLength;
                    result.MarginMm = checked((int)margin);
                    result.OffsetXmm = offsetX;
                    result.OffsetYmm = offsetY;
                    result.RotationDegrees = (int)rotation;
                    result.PlacementMode = (int)placement;
                    result.MaterialProfile = (int)profile;
                    result.MirrorWidth = mirror != 0;
                    result.PrivateDevmodeValid = true;
                    result.OffsetsAvailable = true;
                    result.MediaSource = "HOSACO_PRIVATE_DEVMODE";
                    privateValid = true;
                }
                else if (candidateCount > 1)
                {
                    throw new InvalidDataException("The captured DEVMODE contains multiple valid HOSACO private blocks; refusing an ambiguous preview.");
                }
            }

            if (!privateValid)
            {
                short paperWidth = Marshal.ReadInt16(info.DevMode, 82);
                short paperLength = Marshal.ReadInt16(info.DevMode, 80);
                if ((fields & DmPaperWidth) != 0 && (fields & DmPaperLength) != 0 &&
                    paperWidth > 0 && paperLength > 0)
                {
                    result.MediaWidthMm = paperWidth / 10.0;
                    result.MediaLengthMm = paperLength / 10.0;
                    result.MediaSource = "PUBLIC_DEVMODE";
                }
            }

            if (result.MediaWidthMm < MinimumWidthMm || result.MediaWidthMm > MaximumWidthMm ||
                result.MediaLengthMm < MinimumLengthMm || result.MediaLengthMm > MaximumLengthMm)
                throw new InvalidOperationException(
                    "The captured job DEVMODE did not expose valid HC-630 media dimensions. " +
                    "dmSize=" + dmSize + "; dmDriverExtra=" + driverExtra + "; dmFields=0x" + fields.ToString("X8") +
                    "; form='" + result.FormName + "'.");

            return result;
        }
        finally
        {
            if (buffer != IntPtr.Zero) Marshal.FreeHGlobal(buffer);
            ClosePrinter(printer);
        }
    }
}
'@

    if (-not ('HosacoCapturedJobMetadataReader' -as [type])) {
        Add-Type -TypeDefinition $readerSource -Language CSharp -ErrorAction Stop
    }
    return [HosacoCapturedJobMetadataReader]::Read($PrinterName, $JobId)
}

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run PowerShell as Administrator. This script creates or removes only a temporary Local File Port and capture queue.'
    }
}

function Get-LocalSpoolDirectory {
    $registryPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Printers'
    $configured = $null
    try {
        $configured = (Get-ItemProperty -LiteralPath $registryPath -Name DefaultSpoolDirectory -ErrorAction Stop).DefaultSpoolDirectory
    } catch {}
    if ([string]::IsNullOrWhiteSpace([string]$configured)) {
        $configured = Join-Path $env:windir 'System32\spool\PRINTERS'
    }
    $fullPath = [IO.Path]::GetFullPath([string]$configured)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Container)) {
        throw "Windows print spool directory does not exist: $fullPath"
    }
    return $fullPath
}

function Save-PrintServiceSnapshot {
    param(
        [Parameter(Mandatory = $true)][string]$Directory,
        [Parameter(Mandatory = $true)][datetime]$StartTime,
        [Parameter(Mandatory = $true)][string]$CaptureQueueName
    )

    $reportPath = Join-Path $Directory 'PrintService-Diagnostics.txt'
    $report = [System.Collections.Generic.List[string]]::new()
    $report.Add('HOSACO application print-capture diagnostics')
    $report.Add(('Capture queue: ' + $CaptureQueueName))
    $report.Add(('Events since: ' + $StartTime.ToString('o')))
    $report.Add('')

    try {
        $queue = Get-Printer -Name $CaptureQueueName -ErrorAction Stop
        $report.Add('--- Capture queue configuration ---')
        $report.Add(($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype,KeepPrintedJobs,PrinterStatus,WorkOffline | Out-String))
        $report.Add('--- Retained jobs ---')
        $retainedJobs = @(Get-PrintJob -PrinterName $CaptureQueueName -ErrorAction SilentlyContinue)
        if ($retainedJobs.Count -gt 0) {
            $report.Add(($retainedJobs | Format-List ID,DocumentName,JobStatus,Size,SubmittedTime,DataType | Out-String))
        } else {
            $report.Add('No retained print jobs were visible on the capture queue.')
        }
    } catch {
        $report.Add(('Could not query the capture queue: ' + $_.Exception.Message))
    }

    foreach ($logName in @('Microsoft-Windows-PrintService/Admin', 'Microsoft-Windows-PrintService/Operational')) {
        $report.Add(('--- ' + $logName + ' ---'))
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName = $logName; StartTime = $StartTime } -MaxEvents 250 -ErrorAction Stop)
            if ($events.Count -eq 0) {
                $report.Add('No events were recorded in this interval.')
                continue
            }
            $report.Add((($events | Sort-Object TimeCreated | Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message | Format-List | Out-String)))
        } catch {
            $report.Add(('Event query unavailable: ' + $_.Exception.Message))
        }
    }

    $hosacoLogDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
    $copiedLogs = @()
    if (Test-Path -LiteralPath $hosacoLogDirectory -PathType Container) {
        $logDestination = Join-Path $Directory 'HOSACO-Logs'
        New-Item -ItemType Directory -Force -Path $logDestination | Out-Null
        foreach ($log in Get-ChildItem -LiteralPath $hosacoLogDirectory -File -ErrorAction SilentlyContinue) {
            if ($log.LastWriteTime -ge $StartTime.ToLocalTime().AddMinutes(-2)) {
                Copy-Item -LiteralPath $log.FullName -Destination $logDestination -Force
                $copiedLogs += $log.Name
            }
        }
    }
    $report.Add(('HOSACO log files copied: ' + ($copiedLogs -join ', ')))
    $report | Set-Content -LiteralPath $reportPath -Encoding UTF8
    Write-Host ('PrintService diagnostics: ' + $reportPath)
}

function Remove-TemporaryLocalFilePort {
    param([Parameter(Mandatory = $true)][string]$PortName)

    $usersOfPort = @(Get-Printer -ErrorAction Stop | Where-Object {
        [string]::Equals([string]$_.PortName, $PortName, [StringComparison]::OrdinalIgnoreCase)
    })
    if ($usersOfPort.Count -gt 0) {
        Write-Warning ("Local File Port is still assigned to another queue and was left unchanged: " + $PortName)
        return $false
    }

    $printManagementError = $null
    for ($attempt = 1; $attempt -le 4; $attempt++) {
        try {
            Remove-PrinterPort -Name $PortName -ErrorAction Stop
            Start-Sleep -Milliseconds 250
            if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
                Write-Host ("Removed the temporary Local File Port using PrintManagement: " + $PortName)
                return $true
            }
            $printManagementError = 'Remove-PrinterPort returned success, but the port is still registered.'
        }
        catch {
            $printManagementError = $_.Exception.Message
            if ($attempt -lt 4) { Start-Sleep -Milliseconds 500 }
        }
    }
    Write-Warning ("PrintManagement could not remove the temporary Local File Port after retries; trying the Windows spooler Xcv interface: " + $printManagementError)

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
    $xcvError = $null
    $xcvRemoved = $false
    for ($attempt = 1; $attempt -le 8; $attempt++) {
        try {
            [HosacoLocalPortCleanup]::DeletePort($PortName)
            $xcvRemoved = $true
            break
        }
        catch {
            $xcvError = $_.Exception.Message
            if ($attempt -lt 8) { Start-Sleep -Milliseconds 750 }
        }
    }

    $stillPresent = Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue
    if ($stillPresent -or -not $xcvRemoved) {
        # Keep the captured EMF/PDL evidence and do not make successful queue
        # cleanup fail merely because the Local Port monitor still holds an
        # internal reference. Never force-delete a port that Windows reports
        # as busy. The operator can rerun -Action RemovePort after the spooler
        # releases it; hosted CI runners are discarded after each run.
        Write-Warning ("The temporary Local File Port remains registered because Windows still reports it as in use: " + $PortName + "; " + $xcvError + ". The queue and retained jobs have already been removed. Rerun -Action RemovePort when the port is no longer busy.")
        return $false
    }
    Write-Host ("Removed the temporary Local File Port through the Windows spooler Xcv interface: " + $PortName)
    return $true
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
    foreach ($required in @('CaptureQueueName', 'SourceQueueName', 'DriverName', 'PortName', 'OutputFile', 'PrintProcessor', 'Datatype')) {
        if (-not $value.PSObject.Properties[$required] -or [string]::IsNullOrWhiteSpace([string]$value.$required)) {
            throw "Capture session file is missing '$required'."
        }
    }
    $sessionApplication = 'FreeHand'
    if ($value.PSObject.Properties['ApplicationName'] -and
        -not [string]::IsNullOrWhiteSpace([string]$value.ApplicationName)) {
        $sessionApplication = [string]$value.ApplicationName
    }
    if ($sessionApplication -notin @('FreeHand', 'Illustrator')) {
        throw "Unsupported application name in capture session: $sessionApplication"
    }
    if (-not $value.PSObject.Properties['ApplicationName']) {
        $value | Add-Member -NotePropertyName ApplicationName -NotePropertyValue $sessionApplication
    }
    $expectedQueuePrefix = "HOSACO HC-630 ($sessionApplication Capture "
    if (-not ([string]$value.CaptureQueueName).StartsWith($expectedQueuePrefix, [StringComparison]::Ordinal)) {
        throw "The session file does not identify a queue created for $sessionApplication."
    }
    if (-not ([string]$value.SourceQueueName).StartsWith('HOSACO HC-630 (', [StringComparison]::Ordinal) -or
        -not ([string]$value.DriverName).StartsWith('HOSACO HC-630 Independent ', [StringComparison]::Ordinal) -or
        -not [string]::Equals([string]$value.PrintProcessor, 'WinPrint', [StringComparison]::OrdinalIgnoreCase) -or
        -not [string]::Equals([string]$value.Datatype, 'NT EMF 1.008', [StringComparison]::OrdinalIgnoreCase) -or
        -not ($value.PSObject.Properties['KeepPrintedJobs'] -and [bool]$value.KeepPrintedJobs)) {
        throw 'The session does not describe a retained HOSACO V3 WinPrint / NT EMF 1.008 capture queue.'
    }

    $sessionDirectory = [IO.Path]::GetFullPath((Split-Path -Parent $fullPath))
    $directoryPrefix = $sessionDirectory.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) +
        [IO.Path]::DirectorySeparatorChar
    $fullOutput = [IO.Path]::GetFullPath([string]$value.OutputFile)
    $fullPort = [IO.Path]::GetFullPath([string]$value.PortName)
    if (-not [IO.Path]::IsPathFullyQualified([string]$value.OutputFile) -or
        -not [string]::Equals($fullPort, $fullOutput, [StringComparison]::OrdinalIgnoreCase) -or
        -not $fullOutput.StartsWith($directoryPrefix, [StringComparison]::OrdinalIgnoreCase) -or
        -not [string]::Equals([IO.Path]::GetExtension($fullOutput), '.prn', [StringComparison]::OrdinalIgnoreCase) -or
        -not [string]::Equals([IO.Path]::GetFileName($fullOutput), ($sessionApplication + '-Job.prn'), [StringComparison]::OrdinalIgnoreCase)) {
        throw 'The saved Local File Port does not point to this session folder''s expected .PRN output; refusing to operate on it.'
    }
    return $value
}

Assert-Administrator

if ($Action -eq 'RemovePort') {
    if ([string]::IsNullOrWhiteSpace($PortName) -or -not [IO.Path]::IsPathFullyQualified($PortName)) {
        throw 'Specify -PortName as the full path of the temporary Local File Port created by this test.'
    }
    if (-not [string]::Equals([IO.Path]::GetExtension($PortName), '.prn', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Only a .PRN Local File Port created by this capture workflow may be removed.'
    }
    $removed = Remove-TemporaryLocalFilePort -PortName ([IO.Path]::GetFullPath($PortName))
    if (-not $removed -and -not $AllowBusyPortRetention) {
        throw "The temporary Local File Port is still registered or used by another queue: $PortName. The capture session was left intact; retry Cleanup after Windows releases the port."
    }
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
        $OutputDirectory = Join-Path $desktop ("HOSACO-$ApplicationName-Capture-" + $stamp)
    }
    $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

    $captureFile = Join-Path $OutputDirectory ($ApplicationName + '-Job.prn')
    $sessionPath = Join-Path $OutputDirectory ($ApplicationName + '-Capture-Session.json')
    $captureQueueName = "HOSACO HC-630 ($ApplicationName Capture $stamp)"
    $spoolDirectory = Get-LocalSpoolDirectory
    $spoolFilesBefore = @(
        Get-ChildItem -LiteralPath $spoolDirectory -File -ErrorAction Stop |
            Where-Object { $_.Extension -in @('.SPL', '.SHD') } |
            Select-Object -ExpandProperty Name
    )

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
            KeepPrintedJobs = $true
            ErrorAction = 'Stop'
        }
        Add-Printer @addPrinterArgs
        $queueCreated = $true
        Set-Printer -Name $captureQueueName -KeepPrintedJobs $true -ErrorAction Stop

        $captureQueue = Get-Printer -Name $captureQueueName -ErrorAction Stop
        if ($captureQueue.DriverName -ne $source.DriverName -or
            [IO.Path]::GetFullPath([string]$captureQueue.PortName) -ine [IO.Path]::GetFullPath($captureFile) -or
            $captureQueue.PrintProcessor -ne 'WinPrint' -or
            $captureQueue.Datatype -ne 'NT EMF 1.008' -or
            $captureQueue.KeepPrintedJobs -ne $true) {
            throw ("Capture queue verification failed: " + ($captureQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype,KeepPrintedJobs | Out-String))
        }

        $session = [ordered]@{
            FormatVersion = 3
            ApplicationName = $ApplicationName
            CreatedLocal = (Get-Date).ToString('o')
            CreatedUtc = (Get-Date).ToUniversalTime().ToString('o')
            SourceQueueName = $source.Name
            SourcePortName = $source.PortName
            CaptureQueueName = $captureQueue.Name
            DriverName = $captureQueue.DriverName
            PortName = [IO.Path]::GetFullPath($captureFile)
            OutputFile = [IO.Path]::GetFullPath($captureFile)
            PrintProcessor = $captureQueue.PrintProcessor
            Datatype = $captureQueue.Datatype
            KeepPrintedJobs = [bool]$captureQueue.KeepPrintedJobs
            SpoolDirectory = $spoolDirectory
            SpoolFilesBefore = @($spoolFilesBefore)
            RawSpoolFiles = @()
            RawSpoolJobs = @()
        }
        $session | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $sessionPath -Encoding UTF8

        Write-Host ''
        Write-Host ("PASS: a separate $ApplicationName capture queue was created.") -ForegroundColor Green
        Write-Host ("Source queue:  " + $source.Name)
        Write-Host ("Capture queue: " + $captureQueue.Name)
        Write-Host ("Driver:        " + $captureQueue.DriverName)
        Write-Host 'Queue mode:    WinPrint / NT EMF 1.008 (queue configuration)'
        Write-Host 'KeepPrintedJobs: enabled (raw Windows .SPL/.SHD spool files will be copied before cleanup)'
        Write-Host ("Output file:   " + $captureFile)
        Write-Host ("Session file:  " + $sessionPath)
        Write-Host ''
        Write-Host ("In $ApplicationName, open File > Print and select the Capture queue above.")
        Write-Host 'Open Properties and set the required HOSACO width X and feed length Y for this job.'
        if ($ApplicationName -eq 'FreeHand') {
            Write-Host 'Print the test drawing ONCE: square, circle and one diagonal line.'
        } else {
            Write-Host 'Print one small vector test page ONCE. If no job appears, still run Check to collect PrintService diagnostics.'
        }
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
    $keepJobsSetting = $sessionData.PSObject.Properties['KeepPrintedJobs']
    if ($keepJobsSetting -and [bool]$keepJobsSetting.Value -and $queue.KeepPrintedJobs -ne $true) {
        throw 'The capture queue no longer retains printed jobs; raw Windows spool-file capture cannot be trusted.'
    }

    $sessionStart = if ($sessionData.PSObject.Properties['CreatedLocal']) {
        ([datetime]::Parse([string]$sessionData.CreatedLocal)).ToLocalTime()
    } else { (Get-Date).AddHours(-1) }
    Save-PrintServiceSnapshot -Directory (Split-Path -Parent $SessionFile) -StartTime $sessionStart -CaptureQueueName ([string]$sessionData.CaptureQueueName)

    $finalOutput = Get-Item -LiteralPath ([string]$sessionData.OutputFile) -ErrorAction SilentlyContinue
    if ($null -eq $finalOutput -or $finalOutput.Length -le 0) {
        # Even when the final PDL is missing or empty, preserve a raw Windows spool job if
        # the application reached WinPrint before the downstream render failed.
        $noOutputJobs = @(Get-PrintJob -PrinterName ([string]$sessionData.CaptureQueueName) -ErrorAction SilentlyContinue)
        $noOutputSpoolDirectory = if (-not [string]::IsNullOrWhiteSpace([string]$sessionData.SpoolDirectory)) {
            [IO.Path]::GetFullPath([string]$sessionData.SpoolDirectory)
        } else { Get-LocalSpoolDirectory }
        $noOutputRawDirectory = Join-Path (Split-Path -Parent $SessionFile) 'Raw-Spool'
        New-Item -ItemType Directory -Force -Path $noOutputRawDirectory | Out-Null
        $noOutputCopies = @()
        foreach ($job in $noOutputJobs) {
            $jobId = 0
            if (-not [int]::TryParse([string]$job.ID, [ref]$jobId)) { continue }
            $baseId = $jobId.ToString('D5', [Globalization.CultureInfo]::InvariantCulture)
            $expectedSpoolNames = @(
                ($baseId + '.SPL'), ($baseId + '.SHD'),
                ('FP' + $baseId + '.SPL'), ('FP' + $baseId + '.SHD')
            )
            foreach ($expectedName in $expectedSpoolNames) {
                $sourceSpool = Join-Path $noOutputSpoolDirectory $expectedName
                if (Test-Path -LiteralPath $sourceSpool -PathType Leaf) {
                    $prefix = if ($expectedName.StartsWith('FP', [StringComparison]::OrdinalIgnoreCase)) { 'Job-' + $baseId + '-FP' } else { 'Job-' + $baseId }
                    $extension = [IO.Path]::GetExtension($expectedName).ToUpperInvariant()
                    $destinationSpool = Join-Path $noOutputRawDirectory ($prefix + $extension)
                    Copy-Item -LiteralPath $sourceSpool -Destination $destinationSpool -Force
                    $noOutputCopies += [pscustomobject]@{
                        JobId = $jobId
                        SourceName = $expectedName
                        FileName = [IO.Path]::GetFileName($destinationSpool)
                        Bytes = (Get-Item -LiteralPath $destinationSpool).Length
                        SHA256 = (Get-FileHash -LiteralPath $destinationSpool -Algorithm SHA256).Hash
                    }
                }
            }
        }
        if ($noOutputCopies.Count -eq 0 -and
            $sessionData.PSObject.Properties['SpoolFilesBefore'] -and
            $sessionData.PSObject.Properties['CreatedUtc']) {
            # A failed/completed spool job may disappear from Get-PrintJob before
            # Check runs. With this dedicated temporary queue, preserve a raw
            # input when exactly one new SPL appeared after this session's Setup,
            # even when Windows no longer exposes a readable job ID.
            $beforeNames = @($sessionData.SpoolFilesBefore)
            $createdUtc = ([datetime]::Parse([string]$sessionData.CreatedUtc)).ToUniversalTime()
            $newSplFiles = @(Get-ChildItem -LiteralPath $noOutputSpoolDirectory -Filter '*.SPL' -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notin $beforeNames -and $_.LastWriteTimeUtc -ge $createdUtc })
            if ($newSplFiles.Count -eq 1) {
                $sourceSpl = $newSplFiles[0]
                $jobId = 0
                $hasJobId = $noOutputJobs.Count -eq 1 -and
                    [int]::TryParse([string]$noOutputJobs[0].ID, [ref]$jobId)
                $isFpName = $sourceSpl.Name.StartsWith('FP', [StringComparison]::OrdinalIgnoreCase)
                if ($hasJobId) {
                    $prefix = if ($isFpName) { 'Job-' + $jobId.ToString('D5') + '-FP' } else { 'Job-' + $jobId.ToString('D5') }
                } else {
                    $prefix = 'Unmapped-' + [IO.Path]::GetFileNameWithoutExtension($sourceSpl.Name)
                }
                $jobIdValue = if ($hasJobId) { $jobId } else { $null }
                $destinationSpl = Join-Path $noOutputRawDirectory ($prefix + '.SPL')
                Copy-Item -LiteralPath $sourceSpl.FullName -Destination $destinationSpl -Force
                $noOutputCopies += [pscustomobject]@{
                    JobId = $jobIdValue
                    SourceName = $sourceSpl.Name
                    FileName = [IO.Path]::GetFileName($destinationSpl)
                    Bytes = (Get-Item -LiteralPath $destinationSpl).Length
                    SHA256 = (Get-FileHash -LiteralPath $destinationSpl -Algorithm SHA256).Hash
                }
                $relatedShdName = [IO.Path]::ChangeExtension($sourceSpl.Name, '.SHD')
                $relatedShd = Join-Path $noOutputSpoolDirectory $relatedShdName
                if (Test-Path -LiteralPath $relatedShd -PathType Leaf) {
                    $destinationShd = Join-Path $noOutputRawDirectory ($prefix + '.SHD')
                    Copy-Item -LiteralPath $relatedShd -Destination $destinationShd -Force
                    $noOutputCopies += [pscustomobject]@{
                        JobId = $jobIdValue
                        SourceName = $relatedShdName
                        FileName = [IO.Path]::GetFileName($destinationShd)
                        Bytes = (Get-Item -LiteralPath $destinationShd).Length
                        SHA256 = (Get-FileHash -LiteralPath $destinationShd -Algorithm SHA256).Hash
                    }
                }
            } elseif ($newSplFiles.Count -gt 1) {
                Write-Warning ("Found $($newSplFiles.Count) new SPL files since Capture Setup; refusing to copy an ambiguous global spool delta.")
            }
        }
        if ($noOutputCopies.Count -gt 0) {
            $noOutputCopies | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $noOutputRawDirectory 'Raw-Spool-Manifest.json') -Encoding UTF8
            Write-Host ('Raw spool files preserved despite missing final output: ' + $noOutputCopies.Count)
        }
        if ($null -ne $finalOutput) {
            Write-Warning 'The final Local File Port output exists but is empty. Raw spool and PrintService evidence were collected.'
        } else {
            Write-Warning ("No final PRN exists for $($sessionData.ApplicationName). If the app did not create a queue job, the saved PrintService report helps distinguish application/driver enumeration failure from a spooler failure.")
        }
        Write-Host ("Expected output: " + $sessionData.OutputFile)
        Write-Host ("Diagnostics: " + (Join-Path (Split-Path -Parent $SessionFile) 'PrintService-Diagnostics.txt'))
        Write-Host ("Raw spool directory: " + $noOutputRawDirectory)
        return
    }

    $item = Get-Item -LiteralPath ([string]$sessionData.OutputFile)
    if ($item.Length -le 0) {
        throw 'The captured print file exists but is empty. Inspect the Windows PrintService and HOSACO logs before retrying.'
    }
    $hash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    Write-Host ("PASS: a non-empty $($sessionData.ApplicationName) print job was captured.") -ForegroundColor Green
    Write-Host ("File:   " + $item.FullName)
    Write-Host ("Bytes:  " + $item.Length)
    Write-Host ("SHA256: " + $hash)
    Write-Host ("Queue:  " + $sessionData.CaptureQueueName)

    $rawSpoolDirectory = Join-Path (Split-Path -Parent $SessionFile) 'Raw-Spool'
    New-Item -ItemType Directory -Force -Path $rawSpoolDirectory | Out-Null
    $rawSpoolCopies = @()
    $rawSpoolJobs = @()
    $spoolDirectory = if (-not [string]::IsNullOrWhiteSpace([string]$sessionData.SpoolDirectory)) {
        [IO.Path]::GetFullPath([string]$sessionData.SpoolDirectory)
    } else {
        Get-LocalSpoolDirectory
    }

    $jobs = @(Get-PrintJob -PrinterName ([string]$sessionData.CaptureQueueName) -ErrorAction SilentlyContinue)
    foreach ($job in $jobs) {
        $jobId = 0
        if (-not [int]::TryParse([string]$job.ID, [ref]$jobId)) {
            Write-Warning ("Could not read numeric Windows spool job ID for retained capture job: " + $job.DocumentName)
            continue
        }
        $previewMetadata = $null
        $previewMetadataError = ''
        try {
            $previewMetadata = Read-HosacoCapturedJobMetadata -PrinterName ([string]$sessionData.CaptureQueueName) -JobId $jobId
        } catch {
            $previewMetadataError = $_.Exception.Message
            Write-Warning ("Could not read the retained job DEVMODE for preview metadata (job " + $jobId + "): " + $previewMetadataError)
        }
        $rawSpoolJobs += [pscustomobject]@{
            JobId = $jobId
            DocumentName = [string]$job.DocumentName
            JobStatus = [string]$job.JobStatus
            Size = [long]$job.Size
            SubmittedTime = [string]$job.SubmittedTime
            DataType = [string]$job.DataType
            PreviewMetadata = $previewMetadata
            PreviewMetadataError = $previewMetadataError
        }

        $baseId = $jobId.ToString('D5', [Globalization.CultureInfo]::InvariantCulture)
        $expectedNames = @(
            ($baseId + '.SPL'), ($baseId + '.SHD'),
            ('FP' + $baseId + '.SPL'), ('FP' + $baseId + '.SHD')
        )
        foreach ($expectedName in $expectedNames) {
            $sourceFile = Join-Path $spoolDirectory $expectedName
            if (Test-Path -LiteralPath $sourceFile -PathType Leaf) {
                $prefix = if ($expectedName.StartsWith('FP', [StringComparison]::OrdinalIgnoreCase)) { 'Job-' + $baseId + '-FP' } else { 'Job-' + $baseId }
                $extension = [IO.Path]::GetExtension($expectedName).ToUpperInvariant()
                $destination = Join-Path $rawSpoolDirectory ($prefix + $extension)
                Copy-Item -LiteralPath $sourceFile -Destination $destination -Force
                $rawSpoolCopies += [pscustomobject]@{
                    JobId = $jobId
                    SourceName = $expectedName
                    FileName = [IO.Path]::GetFileName($destination)
                    Bytes = (Get-Item -LiteralPath $destination).Length
                    SHA256 = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
                }
            }
        }
    }

    $metadataJobs = @($rawSpoolJobs | Where-Object { $null -ne $_.PreviewMetadata })
    if ($jobs.Count -eq 1 -and $metadataJobs.Count -eq 1 -and
        $metadataJobs[0].PreviewMetadata.MediaWidthMm -ge 30 -and
        $metadataJobs[0].PreviewMetadata.MediaLengthMm -ge 30) {
        $previewMetadataPath = [string]$sessionData.OutputFile + '.preview-metadata.json'
        $metadataJobs[0].PreviewMetadata |
            ConvertTo-Json -Depth 4 |
            Set-Content -LiteralPath $previewMetadataPath -Encoding UTF8
        $sessionData | Add-Member -NotePropertyName PreviewMetadataFile -NotePropertyValue $previewMetadataPath -Force
        $sessionData | Add-Member -NotePropertyName PreviewMetadata -NotePropertyValue $metadataJobs[0].PreviewMetadata -Force
        Write-Host ("PASS: captured job media metadata: " +
            $metadataJobs[0].PreviewMetadata.MediaWidthMm + " x " +
            $metadataJobs[0].PreviewMetadata.MediaLengthMm + " mm; source=" +
            $metadataJobs[0].PreviewMetadata.MediaSource +
            "; offsets=" + $metadataJobs[0].PreviewMetadata.OffsetXmm + "," +
            $metadataJobs[0].PreviewMetadata.OffsetYmm)
        Write-Host ("Preview metadata: " + $previewMetadataPath)
    } elseif ($metadataJobs.Count -gt 1) {
        Write-Warning ("Found " + $metadataJobs.Count + " retained print jobs with DEVMODE metadata; refusing to associate multiple jobs with one PRN preview.")
    } else {
        Write-Warning 'The retained print job did not expose one unambiguous HC-630 DEVMODE media record; the Control Center will fall back to the current X/Y reference for preview scaling.'
    }

    $hasSpoolSnapshot = $null -ne $sessionData.PSObject.Properties['SpoolFilesBefore']
    $createdUtcProperty = $sessionData.PSObject.Properties['CreatedUtc']
    if ($rawSpoolCopies.Count -eq 0 -and $hasSpoolSnapshot -and $createdUtcProperty) {
        # A completed WinPrint job can disappear from Get-PrintJob before Check
        # runs, even when the Local File Port successfully rendered the final
        # PDL. Preserve a raw input only when exactly one new SPL exists since
        # this dedicated Capture queue was set up; refuse ambiguous global deltas.
        $before = @($sessionData.SpoolFilesBefore)
        $createdUtc = ([datetime]::Parse([string]$createdUtcProperty.Value)).ToUniversalTime()
        $newSpl = @(Get-ChildItem -LiteralPath $spoolDirectory -Filter '*.SPL' -File -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -notin $before -and $_.LastWriteTimeUtc -ge $createdUtc
            })
        if ($newSpl.Count -eq 1) {
            $jobId = 0
            $hasJobId = $jobs.Count -eq 1 -and
                [int]::TryParse([string]$jobs[0].ID, [ref]$jobId)
            $isFpName = $newSpl[0].Name.StartsWith('FP', [StringComparison]::OrdinalIgnoreCase)
            if ($hasJobId) {
                $prefix = if ($isFpName) { 'Job-' + $jobId.ToString('D5') + '-FP' } else { 'Job-' + $jobId.ToString('D5') }
            } else {
                $prefix = 'Unmapped-' + [IO.Path]::GetFileNameWithoutExtension($newSpl[0].Name)
            }
            $jobIdValue = if ($hasJobId) { $jobId } else { $null }
            $destination = Join-Path $rawSpoolDirectory ($prefix + '.SPL')
            Copy-Item -LiteralPath $newSpl[0].FullName -Destination $destination -Force
            $rawSpoolCopies += [pscustomobject]@{
                JobId = $jobIdValue
                SourceName = $newSpl[0].Name
                FileName = [IO.Path]::GetFileName($destination)
                Bytes = (Get-Item -LiteralPath $destination).Length
                SHA256 = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
            }
            $relatedShdName = [IO.Path]::ChangeExtension($newSpl[0].Name, '.SHD')
            $relatedShd = Join-Path $spoolDirectory $relatedShdName
            if (Test-Path -LiteralPath $relatedShd -PathType Leaf) {
                $destinationShd = Join-Path $rawSpoolDirectory ($prefix + '.SHD')
                Copy-Item -LiteralPath $relatedShd -Destination $destinationShd -Force
                $rawSpoolCopies += [pscustomobject]@{
                    JobId = $jobIdValue
                    SourceName = $relatedShdName
                    FileName = [IO.Path]::GetFileName($destinationShd)
                    Bytes = (Get-Item -LiteralPath $destinationShd).Length
                    SHA256 = (Get-FileHash -LiteralPath $destinationShd -Algorithm SHA256).Hash
                }
            }
        } elseif ($newSpl.Count -gt 1) {
            Write-Warning ("Found $($newSpl.Count) new SPL files since Capture Setup; refusing to copy an ambiguous global spool delta.")
        }
    }

    $sessionData | Add-Member -NotePropertyName RawSpoolFiles -NotePropertyValue @($rawSpoolCopies) -Force
    $sessionData | Add-Member -NotePropertyName RawSpoolJobs -NotePropertyValue @($rawSpoolJobs) -Force
    $sessionData | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $SessionFile -Encoding UTF8

    if ($rawSpoolCopies.Count -gt 0) {
        Write-Host ("PASS: raw Windows spool file(s) retained and copied: " + $rawSpoolCopies.Count) -ForegroundColor Green
        if ($rawSpoolJobs.Count -gt 1) {
            Write-Warning ("This session contains $($rawSpoolJobs.Count) captured print jobs. The single PRN output path may represent only the last render; use each Raw-Spool job and its SHD metadata when correlating multiple submissions.")
        }
        foreach ($copy in $rawSpoolCopies) {
            Write-Host ("Raw spool: " + $copy.FileName + "; bytes=" + $copy.Bytes + "; SHA256=" + $copy.SHA256)
        }
        Write-Host ("Raw spool directory: " + $rawSpoolDirectory)
    } else {
        Write-Warning 'The final HP-GL .prn is available, but no raw .SPL/.SHD file could be safely mapped from the capture spool snapshot.'
        if ($jobs.Count -gt 0) { $jobs | Format-List ID,DocumentName,JobStatus,Size,SubmittedTime,DataType | Out-String | Write-Host }
    }

    Write-Host ("Upload $($sessionData.ApplicationName)-Job.prn, Raw-Spool/Job-*.SPL, Raw-Spool/Job-*.SHD, PrintService-Diagnostics.txt, HOSACO-Logs (if present), and the HOSACO diagnostic ZIP for analysis.")
    return
}

if ($Action -eq 'Cleanup') {
    $queue = Get-Printer -Name ([string]$sessionData.CaptureQueueName) -ErrorAction SilentlyContinue
    if ($queue) {
        if ($queue.DriverName -ne [string]$sessionData.DriverName -or
            [IO.Path]::GetFullPath([string]$queue.PortName) -ine [IO.Path]::GetFullPath([string]$sessionData.PortName)) {
            throw 'The queue name now points to different driver/port settings; refusing to remove it.'
        }

        # The Check action has already copied raw .SPL/.SHD files and event logs. Delete the
        # temporary queue as one spooler operation; an earlier CI experiment
        # showed that manually Remove-PrintJob'ing a retained job first can
        # leave the Local Port monitor reporting the port as busy.
        Remove-Printer -Name ([string]$sessionData.CaptureQueueName) -ErrorAction Stop
        Write-Host ("Removed capture queue: " + $sessionData.CaptureQueueName)
        Start-Sleep -Milliseconds 500
    }

    $port = Get-PrinterPort -Name ([string]$sessionData.PortName) -ErrorAction SilentlyContinue
    if ($port) {
        $portRemoved = Remove-TemporaryLocalFilePort -PortName ([string]$sessionData.PortName)
        if (-not $portRemoved -and -not $AllowBusyPortRetention) {
            throw ("The capture queue was removed, but its Local File Port is still registered or busy: " +
                [string]$sessionData.PortName + ". The session metadata and captured evidence were preserved; retry Cleanup when Windows releases the port.")
        }
        if (-not $portRemoved) {
            Write-Warning 'CI-only mode: the runner still holds the unused Local File Port; the ephemeral runner will discard it.'
        }
    }

    Write-Host ("Capture file and session metadata were preserved in: " + (Split-Path -Parent $SessionFile))
    return
}
