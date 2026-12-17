[CmdletBinding()]
param(
    [string]$QueueName = '',
    [string]$DriverName = 'HOSACO HC-630 Independent V1.6.5',
    [ValidateRange(30,630)][int]$MediaWidthMm = 63,
    [ValidateRange(30,4980)][int]$FeedLengthMm = 100,
    [string]$OutputDirectory = ''
)

$ErrorActionPreference = 'Stop'

$os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
$build = 0
if (-not [int]::TryParse([string]$os.BuildNumber, [ref]$build)) {
    throw "Could not read the Windows build number: $($os.BuildNumber)"
}
if ($os.ProductType -ne 1 -or $build -lt 22000 -or $os.Caption -notmatch 'Windows 11') {
    throw ("This acceptance runner requires Windows 11 client. Detected: {0}; build={1}; ProductType={2}." -f
        $os.Caption, $os.BuildNumber, $os.ProductType)
}
if (-not [Environment]::UserInteractive) {
    throw 'Run this test in the signed-in interactive Windows desktop session, not as a service or scheduled task.'
}
$sessionId = [Diagnostics.Process]::GetCurrentProcess().SessionId
if ($sessionId -eq 0) {
    throw 'Session 0 cannot display or automate Printer Properties. Sign in to the Windows 11 desktop and run this script there.'
}
if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw "This Windows 11 check expects an x64 PowerShell process. PROCESSOR_ARCHITECTURE=$env:PROCESSOR_ARCHITECTURE"
}

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $stamp = [DateTime]::Now.ToString('yyyyMMdd-HHmmss')
    $OutputDirectory = Join-Path ([Environment]::GetFolderPath('Desktop')) ("HOSACO-Win11-PrinterProperties-" + $stamp)
}
$OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$launchReport = Join-Path $OutputDirectory 'windows11-launch-report.txt'
$zipPath = $OutputDirectory.TrimEnd('\') + '.zip'

@(
    'HOSACO HC-630 — Windows 11 native Printer Properties acceptance run'
    ('OS: ' + $os.Caption)
    ('Version: ' + $os.Version)
    ('Build: ' + $os.BuildNumber)
    ('Architecture: ' + $env:PROCESSOR_ARCHITECTURE)
    ('Interactive session: ' + $sessionId)
    ('Media: ' + $MediaWidthMm + ' x ' + $FeedLengthMm + ' mm')
    ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
    'Run as the same signed-in Windows user that uses the HOSACO printer queue.'
    'Do not run this UI test as a service, scheduled task, or under a different user account.'
) | Set-Content -LiteralPath $launchReport -Encoding UTF8

$allPrinters = @(Get-Printer -ErrorAction Stop)
$matchingQueues = @($allPrinters | Where-Object {
    [string]::Equals([string]$_.DriverName, $DriverName, [StringComparison]::OrdinalIgnoreCase)
})
if (-not [string]::IsNullOrWhiteSpace($QueueName)) {
    $queue = $matchingQueues | Where-Object {
        [string]::Equals([string]$_.Name, $QueueName, [StringComparison]::OrdinalIgnoreCase)
    } | Select-Object -First 1
    if ($null -eq $queue) {
        $available = ($matchingQueues | ForEach-Object { $_.Name }) -join ' | '
        throw "Queue '$QueueName' using driver '$DriverName' was not found. Matching queues: $available"
    }
} elseif ($matchingQueues.Count -eq 1) {
    $queue = $matchingQueues[0]
} elseif ($matchingQueues.Count -eq 0) {
    throw "No installed printer queue uses driver '$DriverName'. Install the current HOSACO V1.6.5 package first."
} else {
    $available = ($matchingQueues | ForEach-Object { $_.Name }) -join ' | '
    throw "Multiple HOSACO queues were found. Rerun with -QueueName. Matching queues: $available"
}

Add-Content -LiteralPath $launchReport -Value ('Queue: ' + $queue.Name)
Add-Content -LiteralPath $launchReport -Value ('Driver: ' + $queue.DriverName)
Add-Content -LiteralPath $launchReport -Value ('Port: ' + $queue.PortName)

$verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
if (-not (Test-Path -LiteralPath $verifier -PathType Leaf)) {
    throw "Printer Properties runtime verifier is missing: $verifier"
}

$runFailed = $false
try {
    $verifyParameters = @{
        QueueName = $queue.Name
        DriverName = $DriverName
        OutputDirectory = $OutputDirectory
        MediaWidthMm = $MediaWidthMm
        FeedLengthMm = $FeedLengthMm
    }
    & $verifier @verifyParameters

    $runtimeReport = Join-Path $OutputDirectory 'printer-properties-runtime-test.txt'
    if (-not (Test-Path -LiteralPath $runtimeReport -PathType Leaf)) {
        throw 'The runtime verifier did not produce printer-properties-runtime-test.txt.'
    }
    $reportText = Get-Content -LiteralPath $runtimeReport -Raw
    $expectedApply = '[Custom media Apply] PASS: ' + $MediaWidthMm + ' x ' + $FeedLengthMm +
        ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.'
    if (-not $reportText.Contains($expectedApply) -or $reportText -notmatch 'RESULT: PASS') {
        throw 'The Windows 11 runtime report does not prove that the exact media size persisted in spooler DEVMODE.'
    }
    Add-Content -LiteralPath $launchReport -Value 'RESULT: PASS — Windows 11 Printer Properties opened, PSN_APPLY completed, and the saved spooler DEVMODE matched the requested private/public X/Y dimensions.'
} catch {
    $runFailed = $true
    Add-Content -LiteralPath $launchReport -Value ('RESULT: FAIL — ' + $_.Exception.ToString())
} finally {
    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }
    try {
        Compress-Archive -Path (Join-Path $OutputDirectory '*') -DestinationPath $zipPath -CompressionLevel Optimal -Force
    } catch {
        Write-Warning ("Could not create evidence ZIP: " + $_.Exception.Message)
    }
}

Write-Host ("Evidence directory: " + $OutputDirectory)
if (Test-Path -LiteralPath $zipPath) {
    Write-Host ("Evidence ZIP: " + $zipPath)
}
if ($runFailed) {
    # Print a compact, actionable failure summary to the console so the user
    # does not need to upload the evidence ZIP. Keep the full diagnostics in
    # the evidence directory for developers, but surface only decisive lines.
    Write-Host ''
    Write-Host '--- HOSACO Windows 11 failure summary (copy/paste; no ZIP needed) ---' -ForegroundColor Yellow
    if (Test-Path -LiteralPath $launchReport -PathType Leaf) {
        Write-Host '[Launch]'
        Get-Content -LiteralPath $launchReport -Tail 2 | ForEach-Object { Write-Host $_ }
    }

    $runtimeReport = Join-Path $OutputDirectory 'printer-properties-runtime-test.txt'
    if (Test-Path -LiteralPath $runtimeReport -PathType Leaf) {
        Write-Host '[Runtime test]'
        $runtimeLines = @(Get-Content -LiteralPath $runtimeReport)
        $runtimeSignals = @($runtimeLines | Where-Object {
            $_ -match '^(RESULT:|FAILURE:|GENERAL PREFERENCES INTERACTION FAILURE:|\\[Custom media Apply\\]|\\[Custom media readback\\])' -or
            $_ -match 'PSN_APPLY|DEVMODE readback|Exception|failed:|did not|not found|timed out'
        })
        if ($runtimeSignals.Count -gt 0) {
            $runtimeSignals | Select-Object -Last 14 | ForEach-Object { Write-Host $_ }
        } else {
            $runtimeLines | Select-Object -Last 8 | ForEach-Object { Write-Host $_ }
        }
    }

    $failureReport = Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt'
    if (Test-Path -LiteralPath $failureReport -PathType Leaf) {
        Write-Host '[Failure diagnostics]'
        $failureLines = @(Get-Content -LiteralPath $failureReport)
        $failureLines | Select-Object -First 7 | ForEach-Object { Write-Host $_ }
        $failureSignals = @($failureLines | Where-Object {
            $_ -match 'MISSING|not found|failed|Exception|Error|PrintService|OEM UI|window|dialog|queue|driver'
        })
        $failureSignals | Select-Object -Last 8 | ForEach-Object { Write-Host $_ }
    }
    Write-Host '--- End failure summary ---' -ForegroundColor Yellow
    throw "Windows 11 Printer Properties acceptance failed. Copy the summary above; no evidence ZIP upload is required."
}
Write-Host ("PASS: Windows 11 saved {0} x {1} mm DEVMODE was verified for queue '{2}'." -f
    $MediaWidthMm, $FeedLengthMm, $queue.Name) -ForegroundColor Green
