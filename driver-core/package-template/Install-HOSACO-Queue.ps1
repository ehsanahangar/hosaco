[CmdletBinding()]
param(
    [string]$PrinterName = 'HOSACO HC-630',
    [string]$DriverName = 'HOSACO HC-630 Plotter',
    [string]$PortName = ''
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'PowerShell را با Run as Administrator اجرا کنید.' }

$inf = Join-Path $PSScriptRoot 'HOSACO-HC630.inf'
$dll = Join-Path $PSScriptRoot 'amd64\HOSACOFilter.dll'
$cat = Join-Path $PSScriptRoot 'HOSACO-HC630.cat'
$certificate = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSigning.cer'
foreach ($file in @($inf,$dll,$cat,$certificate)) {
    if (-not (Test-Path -LiteralPath $file)) { throw "بسته ناقص است؛ فایل پیدا نشد: $file" }
}

if ([string]::IsNullOrWhiteSpace($PortName)) {
    $detected = @()
    $devices = Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.PNPDeviceID -like 'USB\VID_4348&PID_5523*' }
    foreach ($device in $devices) {
        if ($device.Name -match '\((COM\d+)\)') { $detected += $Matches[1] }
    }
    $detected = @($detected | Select-Object -Unique)
    if ($detected.Count -eq 1) {
        $PortName = $detected[0] + ':'
    } elseif ($detected.Count -gt 1) {
        Write-Host ("CH341 devices found: " + ($detected -join ', '))
        $PortName = (Read-Host 'پورت متصل به HC-630 را وارد کنید، مانند COM7') + ':'
    } else {
        $ports = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object
        if (-not $ports) { throw 'هیچ پورت COM پیدا نشد. مبدل CH341 را وصل و درایور WCH را نصب کنید.' }
        Write-Host ("Available COM ports: " + ($ports -join ', '))
        $PortName = (Read-Host 'پورت متصل به HC-630 را وارد کنید، مانند COM7') + ':'
    }
}
$portBase = $PortName.TrimEnd(':')
if ($portBase -notmatch '^COM\d+$') { throw "نام پورت نامعتبر است: $PortName" }
if ($portBase -notin [System.IO.Ports.SerialPort]::GetPortNames()) { throw "پورت $portBase در ویندوز شناسایی نشده است." }
if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) {
    throw "صفی با نام '$PrinterName' از قبل وجود دارد؛ ابتدا آن را بررسی کنید."
}

Write-Host ''
Write-Host 'قبل از نصب: تیغه را خارج کنید؛ نصب درایور چاپگر فرمان حرکتی به پلاتر نمی‌فرستد.' -ForegroundColor Yellow
Write-Host "Printer: $PrinterName"
Write-Host "COM port: $PortName"
$approval = Read-Host 'برای نصب درایور آزمایشی و اعتماد به گواهی محلی، INSTALL را تایپ کنید'
if ($approval -cne 'INSTALL') { Write-Host 'Cancelled; no changes made.'; exit 0 }

Write-Host 'Trusting the package-local test certificate...' -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'Install-HOSACO-TestCertificate.ps1')
if (-not $?) { throw 'Test certificate installation failed.' }

Write-Host 'Adding HOSACO x64 driver package...' -ForegroundColor Cyan
& pnputil.exe /add-driver $inf /install
if ($LASTEXITCODE -ne 0) { throw "pnputil failed with exit code $LASTEXITCODE" }

if (-not (Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue)) { Add-PrinterDriver -Name $DriverName }
if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $PortName }
Add-Printer -Name $PrinterName -DriverName $DriverName -PortName $PortName -ErrorAction Stop
$createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
    throw "Printer queue verification failed: expected driver '$DriverName' and port '$PortName'."
}

Write-Host "Printer queue created and verified: $PrinterName -> $PortName" -ForegroundColor Green
Write-Host 'اکنون Properties > Ports > Configure Port را باز و 9600 / 8 / None / 1 / XON-XOFF را تنظیم کنید.'
Write-Host 'ابتدا فقط یک طرح برداری کوچک را با قلم آزمایش کنید. متن و تصاویر رستری هنوز پشتیبانی نمی‌شوند.'
Start-Process -FilePath 'rundll32.exe' -ArgumentList @('printui.dll,PrintUIEntry','/p','/n',$PrinterName)
