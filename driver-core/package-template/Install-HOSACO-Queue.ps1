[CmdletBinding()]
param(
    [string]$PrinterName = 'HOSACO HC-630',
    [string]$DriverName = 'HOSACO HC-630 Plotter',
    [string]$PortName = 'COM7:'
)
$ErrorActionPreference = 'Stop'
$admin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw 'PowerShell را با Run as Administrator اجرا کنید.' }
$inf = Join-Path $PSScriptRoot 'HOSACO-HC630.inf'
$dll = Join-Path $PSScriptRoot 'amd64\HOSACOFilter.dll'
$cat = Join-Path $PSScriptRoot 'HOSACO-HC630.cat'
foreach ($file in @($inf,$dll,$cat)) { if (-not (Test-Path -LiteralPath $file)) { throw "بسته ناقص است؛ فایل پیدا نشد: $file" } }
$portBase = $PortName.TrimEnd(':')
if ($portBase -notin [System.IO.Ports.SerialPort]::GetPortNames()) { throw "پورت $portBase در ویندوز شناسایی نشده است." }
Write-Host 'Adding signed HOSACO driver package...' -ForegroundColor Cyan
& pnputil.exe /add-driver $inf /install
if ($LASTEXITCODE -ne 0) { throw "pnputil failed with exit code $LASTEXITCODE" }
if (-not (Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue)) {
    Add-PrinterDriver -Name $DriverName
}
if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
    Add-PrinterPort -Name $PortName
}
if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) {
    throw "صفی با نام '$PrinterName' از قبل وجود دارد؛ ابتدا آن را بررسی کنید."
}
Add-Printer -Name $PrinterName -DriverName $DriverName -PortName $PortName
Write-Host "Printer queue created: $PrinterName -> $PortName" -ForegroundColor Green
Write-Host 'اکنون Properties > Ports > Configure Port را باز کنید و 9600 / 8 / None / 1 / XON-XOFF را تنظیم کنید.'
Start-Process rundll32.exe -ArgumentList "printui.dll,PrintUIEntry /p /n `"$PrinterName`""
