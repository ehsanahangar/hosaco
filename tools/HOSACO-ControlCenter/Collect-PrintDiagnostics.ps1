[CmdletBinding()]
param(
    [string]$QueueName = 'HOSACO HC-630 (Independent V1.6.2)',
    [ValidateRange(1,168)][int]$HoursBack = 24,
    [string]$OutputDirectory = ''
)

$ErrorActionPreference = 'Stop'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::Desktop)
    $OutputDirectory = Join-Path $desktop ("HOSACO-PrintDiagnostics-" + $stamp)
}
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
$zipPath = $OutputDirectory.TrimEnd('\') + '.zip'
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

$reportPath = Join-Path $OutputDirectory 'print-diagnostics.txt'
$lines = New-Object 'System.Collections.Generic.List[string]'
$since = (Get-Date).AddHours(-$HoursBack)
$programData = [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonApplicationData)
$hosacoLogDirectory = Join-Path $programData 'HOSACO\HC-630\Logs'

function Add-Section {
    param([string]$Title)
    $lines.Add('')
    $lines.Add(('=' * 78))
    $lines.Add($Title)
    $lines.Add(('=' * 78))
}
function Add-FormattedObject {
    param([object]$Value)
    if ($null -eq $Value) {
        $lines.Add('(not available)')
        return
    }
    $rendered = $Value | Format-List * | Out-String -Width 300
    foreach ($line in ($rendered -split '\r?\n')) { $lines.Add($line) }
}

try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { $isAdmin = $false }

$os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
$spooler = Get-Service -Name Spooler -ErrorAction SilentlyContinue
$allPrinters = @(Get-Printer -ErrorAction SilentlyContinue)
$queue = $allPrinters | Where-Object {
    [string]::Equals([string]$_.Name, $QueueName, [StringComparison]::OrdinalIgnoreCase)
} | Select-Object -First 1
if ($null -eq $queue) {
    $queue = $allPrinters | Where-Object {
        $_.Name -like '*HOSACO*' -or $_.DriverName -like '*HOSACO*'
    } | Select-Object -First 1
}

$lines.Add('HOSACO HC-630 print diagnostics')
$lines.Add(('Created local: ' + (Get-Date).ToString('o')))
$lines.Add(('Created UTC: ' + [DateTime]::UtcNow.ToString('o')))
$lines.Add(('Events since: ' + $since.ToString('o')))
$lines.Add(('Requested queue: ' + $QueueName))
$lines.Add(('Actual queue: ' + $(if ($queue) { $queue.Name } else { '(not found)' })))
$lines.Add(('Current user: ' + $identity.Name))
$lines.Add(('Administrator: ' + $isAdmin))
$lines.Add('No print job is submitted and no printer/COM-port setting is changed by this script.')

Add-Section 'Windows and Print Spooler'
Add-FormattedObject $os
Add-FormattedObject $spooler

Add-Section 'HOSACO and related printer queues'
$relatedQueues = @($allPrinters | Where-Object {
    $_.Name -like '*HOSACO*' -or $_.DriverName -like '*HOSACO*'
})
if ($relatedQueues.Count -eq 0) {
    $lines.Add('No HOSACO queue was found.')
} else {
    foreach ($item in $relatedQueues) {
        $lines.Add('--- Queue ---')
        Add-FormattedObject $item
    }
}

if ($queue) {
    Add-Section 'Selected queue driver'
    try {
        Add-FormattedObject (Get-PrinterDriver -Name $queue.DriverName -ErrorAction Stop)
    } catch { $lines.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }

    Add-Section 'Selected queue port'
    try {
        Add-FormattedObject (Get-PrinterPort -Name $queue.PortName -ErrorAction Stop)
    } catch { $lines.Add('Get-PrinterPort failed: ' + $_.Exception.Message) }

    Add-Section 'Current jobs in selected queue'
    try {
        $jobs = @(Get-PrintJob -PrinterName $queue.Name -ErrorAction Stop)
        if ($jobs.Count -eq 0) { $lines.Add('No jobs are currently pending in this queue.') }
        foreach ($job in $jobs) { Add-FormattedObject $job }
    } catch { $lines.Add('Get-PrintJob failed: ' + $_.Exception.Message) }
} else {
    Add-Section 'Selected queue details'
    $lines.Add('No HOSACO queue was available for detailed driver/port/job inspection.')
}

Add-Section 'USB-to-serial / COM devices'
try {
    $serial = @(Get-CimInstance Win32_SerialPort -ErrorAction Stop |
        Select-Object DeviceID, Name, PNPDeviceID, Status)
    if ($serial.Count -eq 0) { $lines.Add('Win32_SerialPort returned no devices.') }
    foreach ($device in $serial) { Add-FormattedObject $device }
} catch { $lines.Add('Win32_SerialPort query failed: ' + $_.Exception.Message) }
try {
    $pnp = @(Get-CimInstance Win32_PnPEntity -ErrorAction Stop |
        Where-Object { $_.Name -match '\(COM\d+\)' } |
        Select-Object Name, PNPDeviceID, Status)
    if ($pnp.Count -eq 0) { $lines.Add('No PnP device name containing a COM port was found.') }
    foreach ($device in $pnp) { Add-FormattedObject $device }
} catch { $lines.Add('PnP COM-device query failed: ' + $_.Exception.Message) }

Add-Section 'Windows PrintService events'
$eventCount = 0
foreach ($logName in @(
    'Microsoft-Windows-PrintService/Admin',
    'Microsoft-Windows-PrintService/Operational'
)) {
    $lines.Add(('--- ' + $logName + ' ---'))
    try {
        $events = @(Get-WinEvent -FilterHashtable @{
            LogName = $logName
            StartTime = $since
        } -MaxEvents 300 -ErrorAction Stop)
        if ($events.Count -eq 0) { $lines.Add('No events in the selected time range.') }
        foreach ($event in $events) {
            $eventCount++
            $message = ([string]$event.Message -replace '[\r\n]+', ' ').Trim()
            if ($message.Length -gt 3000) { $message = $message.Substring(0,3000) + ' …(truncated)' }
            $lines.Add(('[{0:o}] ID={1} Level={2} Provider={3}' -f
                $event.TimeCreated, $event.Id, $event.LevelDisplayName, $event.ProviderName))
            $lines.Add($message)
        }
    } catch {
        $lines.Add('Event log unavailable or disabled: ' + $_.Exception.Message)
    }
}
$lines.Add(('Total PrintService events collected: ' + $eventCount))

Add-Section 'HOSACO diagnostic logs'
$lines.Add('Log directory: ' + $hosacoLogDirectory)
if (Test-Path -LiteralPath $hosacoLogDirectory -PathType Container) {
    $logFiles = @(Get-ChildItem -LiteralPath $hosacoLogDirectory -File -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -match '^(XPSFilter|OEMUI-runtime|ControlCenter)\.log$' -or
            $_.Name -like 'PrintTicket-*.xml' -or
            $_.Name -like 'PrintCapabilities-*.xml'
        } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 60)

    if ($logFiles.Count -eq 0) {
        $lines.Add('No XPS filter, OEM UI, Control Center or PrintTicket diagnostic files were found.')
    }
    $copyDirectory = Join-Path $OutputDirectory 'HOSACO-Logs'
    New-Item -ItemType Directory -Force -Path $copyDirectory | Out-Null
    foreach ($file in $logFiles) {
        $lines.Add(('{0} | {1} bytes | {2:o}' -f $file.Name, $file.Length, $file.LastWriteTime))
        if ($file.Length -le 8MB) {
            try {
                Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $copyDirectory $file.Name) -Force
            } catch {
                $lines.Add('Copy failed for ' + $file.Name + ': ' + $_.Exception.Message)
            }
        } else {
            $lines.Add('Not copied because it exceeds the 8 MiB per-file limit.')
        }
    }
} else {
    $lines.Add('HOSACO log directory does not exist.')
}

Add-Section 'Print-service event log configuration'
foreach ($logName in @(
    'Microsoft-Windows-PrintService/Admin',
    'Microsoft-Windows-PrintService/Operational'
)) {
    try {
        $config = & wevtutil.exe gl $logName 2>&1
        $lines.Add(('--- ' + $logName + ' ---'))
        foreach ($entry in $config) { $lines.Add([string]$entry) }
    } catch { $lines.Add('wevtutil query failed for ' + $logName + ': ' + $_.Exception.Message) }
}

$lines | Set-Content -LiteralPath $reportPath -Encoding UTF8
Compress-Archive -Path (Join-Path $OutputDirectory '*') -DestinationPath $zipPath -CompressionLevel Optimal -Force

Write-Host ('Diagnostics directory: ' + $OutputDirectory)
Write-Host ('Diagnostics ZIP: ' + $zipPath)
Write-Host ('PrintService events collected: ' + $eventCount)
if (-not $isAdmin) {
    Write-Warning 'Some driver and event details may be missing. Rerun PowerShell as Administrator for a complete capture.'
}
Write-Host 'No print job was submitted and no printer or COM settings were changed.'
