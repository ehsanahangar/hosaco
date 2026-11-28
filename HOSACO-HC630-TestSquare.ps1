param(
    [string]$PortName = 'COM7',
    [switch]$Send
)

$ErrorActionPreference = 'Stop'
$baudRate = 9600
$command = "`r`n;IN;PA0,0;PU1000,1000;PD2600,1000,2600,2600,1000,2600,1000,1000;PU0,0;!PG;"
$logPath = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSquare.log'

Write-Host 'HOSACO HC-630 - 40 x 40 mm pen test' -ForegroundColor Cyan
Write-Host "Port: $PortName | 9600, 8, N, 1 | XON/XOFF"
Write-Host 'Command preview:'
Write-Host $command

if (-not $Send) {
    Write-Host ''
    Write-Host 'Preview only. No data was sent.' -ForegroundColor Yellow
    Write-Host 'To send, run: .\HOSACO-HC630-TestSquare.ps1 -Send'
    exit 0
}

$availablePorts = [System.IO.Ports.SerialPort]::GetPortNames()
if ($availablePorts -notcontains $PortName) {
    throw "Port $PortName was not found. Available ports: $($availablePorts -join ', ')"
}

Write-Host ''
Write-Host 'Before sending: plotter must be ONLINE, pen installed, blade removed, paper secured, and travel area clear.' -ForegroundColor Yellow
$approval = Read-Host 'Type SEND to transmit the 40 x 40 mm test'
if ($approval -cne 'SEND') {
    Write-Host 'Cancelled. No data was sent.' -ForegroundColor Yellow
    exit 0
}

$serial = New-Object System.IO.Ports.SerialPort
$serial.PortName = $PortName
$serial.BaudRate = $baudRate
$serial.DataBits = 8
$serial.Parity = [System.IO.Ports.Parity]::None
$serial.StopBits = [System.IO.Ports.StopBits]::One
$serial.Handshake = [System.IO.Ports.Handshake]::XOnXOff
$serial.DtrEnable = $false
$serial.RtsEnable = $false
$serial.ReadTimeout = 1000
$serial.WriteTimeout = 5000

$sent = $false
$reply = ''
try {
    $serial.Open()
    Start-Sleep -Milliseconds 300
    $serial.Write($command)
    $sent = $true
    Start-Sleep -Milliseconds 1200
    $reply = $serial.ReadExisting()
    Write-Host 'Command transmitted.' -ForegroundColor Green
    if ([string]::IsNullOrEmpty($reply)) {
        Write-Host 'No serial response received (the driver protocol may be write-only).'
    } else {
        Write-Host ('Device response: ' + ($reply -replace "[^\x20-\x7E\r\n\t]", '.'))
    }
}
catch {
    Write-Host ('ERROR: ' + $_.Exception.Message) -ForegroundColor Red
}
finally {
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
    @(
        'Timestamp: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        'Port: ' + $PortName
        'Baud: 9600, Data: 8, Parity: None, Stop: 1, Flow: XON/XOFF'
        'Sent: ' + $sent
        'Command: ' + $command
        'Reply: ' + $reply
    ) | Set-Content -Path $logPath -Encoding UTF8
    Write-Host ('Log: ' + $logPath)
}
