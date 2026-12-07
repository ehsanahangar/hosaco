[CmdletBinding()]
param(
    [string]$EvidenceDirectory = '.\artifacts\HOSACO-Spooler-Diagnostics'
)

$ErrorActionPreference = 'Stop'
$started = Get-Date
New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null
$reportPath = Join-Path $EvidenceDirectory 'spooler-health-report.txt'
$jsonPath = Join-Path $EvidenceDirectory 'spooler-health-report.json'
$results = [System.Collections.Generic.List[object]]::new()

function Add-Result {
    param([string]$Name,[string]$Status,[string]$Detail)
    $results.Add([PSCustomObject]@{ Name=$Name; Status=$Status; Detail=$Detail; Timestamp=(Get-Date).ToString('o') })
    Write-Host ("[{0}] {1}: {2}" -f $Status,$Name,$Detail)
}

function Get-ExceptionDetail {
    param($Exception)
    $parts = [System.Collections.Generic.List[string]]::new()
    $current = $Exception
    while ($current) {
        $parts.Add(("{0}: {1}" -f $current.GetType().FullName,$current.Message))
        if ($current -is [System.ComponentModel.Win32Exception]) {
            $parts.Add(("Win32Error={0}; NativeErrorCode={1}" -f $current.NativeErrorCode,$current.NativeErrorCode))
        }
        $current = $current.InnerException
    }
    return ($parts -join ' --> ')
}

$spooler = Get-Service -Name Spooler
Add-Result 'Spooler service initial state' $(if($spooler.Status -eq 'Running'){'PASS'}else{'FAIL'}) ("Status={0}; StartType={1}" -f $spooler.Status,$spooler.StartType)
$dependencies = (Get-Service -Name Spooler).ServicesDependedOn | ForEach-Object { "$($_.Name)=$($_.Status)" }
Add-Result 'Spooler dependencies' 'INFO' ($dependencies -join '; ')
try {
    Set-Service -Name Spooler -StartupType Automatic
    Start-Service -Name Spooler
    (Get-Service -Name Spooler).WaitForStatus('Running',[TimeSpan]::FromSeconds(20))
    Add-Result 'Spooler start and readiness' 'PASS' 'Service reached Running state.'
} catch {
    Add-Result 'Spooler start and readiness' 'FAIL' (Get-ExceptionDetail $_.Exception)
}
$spoolsv = Get-Process -Name spoolsv -ErrorAction SilentlyContinue
Add-Result 'spoolsv process' $(if($spoolsv){'PASS'}else{'FAIL'}) $(if($spoolsv){"PID=$($spoolsv.Id -join ',')"}else{'spoolsv.exe is not running.'})

$driverName = 'Generic / Text Only'
try {
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue
    if (-not $driver) {
        Add-PrinterDriver -Name $driverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
        $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    }
    Add-Result 'Inbox baseline printer driver' 'PASS' ("Name={0}; DriverPath={1}; DataFile={2}" -f $driver.Name,$driver.DriverPath,$driver.DataFile)
} catch {
    Add-Result 'Inbox baseline printer driver' 'FAIL' (Get-ExceptionDetail $_.Exception)
}

try {
    $existingQueues = @(Get-Printer -ErrorAction Stop | Select-Object Name,DriverName,PortName,PrintProcessor,Datatype)
    $existingQueues | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $EvidenceDirectory 'printers-before-test.json') -Encoding utf8
    Add-Result 'Existing printer inventory' 'INFO' ("Captured {0} existing queues without modifying them." -f $existingQueues.Count)
} catch {
    Add-Result 'Existing printer inventory' 'WARN' (Get-ExceptionDetail $_.Exception)
}
try {
    $existingPorts = @(Get-PrinterPort -ErrorAction Stop | Select-Object Name,Description,PrinterHostAddress,PortNumber)
    $existingPorts | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $EvidenceDirectory 'printer-ports-before-test.json') -Encoding utf8
    Add-Result 'Existing printer-port inventory' 'INFO' ("Captured {0} existing ports without modifying them." -f $existingPorts.Count)
} catch {
    Add-Result 'Existing printer-port inventory' 'WARN' (Get-ExceptionDetail $_.Exception)
}

$token = [Guid]::NewGuid().ToString('N').Substring(0,10)
$queueName = "HOSACO-SPOOLER-CONTROL-$token"
$nativeQueueName = "HOSACO-SPOOLER-NATIVE-$token"
$portName = Join-Path $env:RUNNER_TEMP ("HOSACO-Spooler-Control-$token.prn")
$portCreated = $false
$cmdletQueueCreated = $false
$nativeQueueCreated = $false

try {
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $portCreated = $true
    Add-Result 'Create isolated Local Port' 'PASS' $portName
} catch {
    Add-Result 'Create isolated Local Port' 'FAIL' (Get-ExceptionDetail $_.Exception)
}

if ($portCreated -and (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue)) {
    try {
        Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
        $cmdletQueueCreated = $true
        $queue = Get-Printer -Name $queueName -ErrorAction Stop
        Add-Result 'PowerShell Add-Printer baseline queue' 'PASS' ("Queue={0}; Driver={1}; Port={2}; Processor={3}; Datatype={4}" -f $queue.Name,$queue.DriverName,$queue.PortName,$queue.PrintProcessor,$queue.Datatype)
    } catch {
        Add-Result 'PowerShell Add-Printer baseline queue' 'FAIL' (Get-ExceptionDetail $_.Exception)
    }
} else {
    Add-Result 'PowerShell Add-Printer baseline queue' 'SKIP' 'Baseline driver or isolated Local Port unavailable.'
}

if ($portCreated -and (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue)) {
    try {
        if (-not ('HOSACOAddPrinterNativeProbe' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.ComponentModel;
public static class HOSACOAddPrinterNativeProbe {
    [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
    private struct PRINTER_INFO_2 {
        public IntPtr pServerName, pPrinterName, pShareName, pPortName, pDriverName;
        public IntPtr pComment, pLocation, pDevMode, pSepFile, pPrintProcessor;
        public IntPtr pDatatype, pParameters, pSecurityDescriptor;
        public UInt32 Attributes, Priority, DefaultPriority, StartTime, UntilTime, Status, cJobs, AveragePPM;
    }
    [DllImport("winspool.drv", EntryPoint="AddPrinterW", CharSet=CharSet.Unicode, SetLastError=true)]
    private static extern IntPtr AddPrinter(string pName, UInt32 Level, ref PRINTER_INFO_2 pPrinter);
    [DllImport("winspool.drv", SetLastError=true)]
    private static extern bool ClosePrinter(IntPtr hPrinter);
    public static int TryAdd(string printerName, string portName, string driverName) {
        IntPtr[] strings = new IntPtr[5];
        try {
            strings[0] = Marshal.StringToHGlobalUni(printerName);
            strings[1] = Marshal.StringToHGlobalUni(portName);
            strings[2] = Marshal.StringToHGlobalUni(driverName);
            strings[3] = Marshal.StringToHGlobalUni("WinPrint");
            strings[4] = Marshal.StringToHGlobalUni("RAW");
            PRINTER_INFO_2 info = new PRINTER_INFO_2();
            info.pPrinterName = strings[0];
            info.pPortName = strings[1];
            info.pDriverName = strings[2];
            info.pPrintProcessor = strings[3];
            info.pDatatype = strings[4];
            info.Attributes = 0x00000040; // PRINTER_ATTRIBUTE_LOCAL
            IntPtr handle = AddPrinter(null, 2, ref info);
            if (handle == IntPtr.Zero) return Marshal.GetLastWin32Error();
            ClosePrinter(handle);
            return 0;
        } finally {
            foreach (IntPtr p in strings) if (p != IntPtr.Zero) Marshal.FreeHGlobal(p);
        }
    }
}
'@
        }
        $nativeError = [HOSACOAddPrinterNativeProbe]::TryAdd($nativeQueueName,$portName,$driverName)
        if ($nativeError -eq 0) {
            $nativeQueueCreated = $true
            $nativeQueue = Get-Printer -Name $nativeQueueName -ErrorAction Stop
            Add-Result 'Native AddPrinterW baseline queue' 'PASS' ("Queue={0}; Driver={1}; Port={2}; Win32Error=0" -f $nativeQueue.Name,$nativeQueue.DriverName,$nativeQueue.PortName)
        } else {
            $nativeException = [ComponentModel.Win32Exception]::new($nativeError)
            Add-Result 'Native AddPrinterW baseline queue' 'FAIL' ("Win32Error={0}; Message={1}" -f $nativeError,$nativeException.Message)
        }
    } catch {
        Add-Result 'Native AddPrinterW baseline queue' 'FAIL' (Get-ExceptionDetail $_.Exception)
    }
} else {
    Add-Result 'Native AddPrinterW baseline queue' 'SKIP' 'Baseline driver or isolated Local Port unavailable.'
}

try {
    $printEvents = Get-WinEvent -FilterHashtable @{LogName='Microsoft-Windows-PrintService/Admin'; StartTime=$started} -MaxEvents 50 -ErrorAction Stop |
        Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message
    $printEvents | Format-List * | Out-File (Join-Path $EvidenceDirectory 'printservice-admin-events.txt') -Encoding utf8
    Add-Result 'PrintService Admin events' 'INFO' ("Captured {0} events." -f @($printEvents).Count)
} catch {
    Add-Result 'PrintService Admin events' 'WARN' (Get-ExceptionDetail $_.Exception)
}
try {
    $systemEvents = Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Service Control Manager'; StartTime=$started} -MaxEvents 50 -ErrorAction Stop |
        Where-Object { $_.Message -match 'Print Spooler|spoolsv' } |
        Select-Object TimeCreated,Id,LevelDisplayName,ProviderName,Message
    $systemEvents | Format-List * | Out-File (Join-Path $EvidenceDirectory 'spooler-system-events.txt') -Encoding utf8
    Add-Result 'Spooler service-control events' 'INFO' ("Captured {0} matching events." -f @($systemEvents).Count)
} catch {
    Add-Result 'Spooler service-control events' 'WARN' (Get-ExceptionDetail $_.Exception)
}

if ($nativeQueueCreated) { try { Remove-Printer -Name $nativeQueueName -ErrorAction Stop; Add-Result 'Cleanup native queue' 'PASS' $nativeQueueName } catch { Add-Result 'Cleanup native queue' 'WARN' (Get-ExceptionDetail $_.Exception) } }
if ($cmdletQueueCreated) { try { Remove-Printer -Name $queueName -ErrorAction Stop; Add-Result 'Cleanup PowerShell queue' 'PASS' $queueName } catch { Add-Result 'Cleanup PowerShell queue' 'WARN' (Get-ExceptionDetail $_.Exception) } }
if ($portCreated) { try { Remove-PrinterPort -Name $portName -ErrorAction Stop; Add-Result 'Cleanup isolated Local Port' 'PASS' $portName } catch { Add-Result 'Cleanup isolated Local Port' 'WARN' (Get-ExceptionDetail $_.Exception) } }
try { if (Test-Path -LiteralPath $portName) { Remove-Item -LiteralPath $portName -Force -ErrorAction SilentlyContinue } } catch {}

$results | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $jsonPath -Encoding utf8
$results | Format-Table -Wrap -AutoSize | Out-String | Set-Content -LiteralPath $reportPath -Encoding utf8
Write-Host ("Spooler diagnostic evidence: {0}" -f (Resolve-Path $EvidenceDirectory).Path)
Write-Host 'Diagnostic is non-gating: it records baseline health and does not weaken the V3/V4 release gates.'
