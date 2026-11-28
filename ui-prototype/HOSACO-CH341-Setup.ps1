# HOSACO HC-630 / CH341 helper for Windows 10/11
# Detects WCH USB serial ports and can launch the official CH341 installer
# when CH341SER.EXE is placed beside this script.
$ErrorActionPreference = 'Stop'
Write-Host 'HOSACO HC-630 - CH341 Port Utility' -ForegroundColor Cyan
Write-Host ''

function Get-Ch341Ports {
    $items = Get-CimInstance Win32_PnPEntity | Where-Object {
        $_.Name -match 'USB-SERIAL CH341|USB-SERIAL CH340|CH341.*\(COM\d+\)|CH340.*\(COM\d+\)'
    }
    foreach ($item in $items) {
        $port = [regex]::Match($item.Name, '\(COM\d+\)').Value.Trim('(', ')')
        [pscustomobject]@{ Name = $item.Name; Port = $port; Status = $item.Status; DeviceID = $item.DeviceID }
    }
}

$ports = @(Get-Ch341Ports)
if ($ports.Count -gt 0) {
    Write-Host 'Detected CH34x serial port(s):' -ForegroundColor Green
    $ports | Format-Table Name, Port, Status -AutoSize
    $selected = $ports | Select-Object -First 1
    $config = [ordered]@{
        Device = 'HOSACO HC-630'
        Connection = 'USB-Serial CH341'
        SelectedPort = $selected.Port
        AutoSelect = $true
        BaudRate = 9600
        DataBits = 8
        Parity = 'None'
        StopBits = 1
        FlowControl = 'XON/XOFF'
    }
    $config | ConvertTo-Json | Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'HOSACO-HC630-connection.json')
    Write-Host "Automatically selected: $($selected.Port)" -ForegroundColor Green
    Write-Host 'Connection settings saved to HOSACO-HC630-connection.json'
} else {
    Write-Warning 'No CH341/CH340 COM port was detected. Connect the plotter and check Device Manager.'
}

$installer = Join-Path $PSScriptRoot 'CH341SER.EXE'
if (Test-Path $installer) {
    Write-Host ''
    $answer = Read-Host 'CH341SER.EXE found. Run the WCH driver installer now? (Y/N)'
    if ($answer -match '^(Y|YES)$') {
        Start-Process -FilePath $installer -Verb RunAs -Wait
    }
} else {
    Write-Host ''
    Write-Host 'To install/update CH341, download CH341SER.EXE from the official WCH page:' -ForegroundColor Yellow
    Write-Host 'https://www.wch-ic.com/downloads/ch341ser_exe.html'
    Write-Host 'Place CH341SER.EXE beside this script and run the script again to launch it.'
}
Write-Host ''
Read-Host 'Press Enter to close'
