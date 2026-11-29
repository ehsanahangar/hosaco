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
$certificatePath = Join-Path $PSScriptRoot 'HOSACO-HC630-TestSigning.cer'
foreach ($file in @($inf, $dll, $cat, $certificatePath)) {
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
        $PortName = $detected[0]
    } elseif ($detected.Count -gt 1) {
        Write-Host ("CH341 devices found: " + ($detected -join ', '))
        $PortName = Read-Host 'پورت متصل به HC-630 را وارد کنید، مانند COM7'
    } else {
        $ports = [System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object
        if (-not $ports) { throw 'هیچ پورت COM پیدا نشد. مبدل CH341 را وصل و درایور WCH را نصب کنید.' }
        Write-Host ("Available COM ports: " + ($ports -join ', '))
        $PortName = Read-Host 'پورت متصل به HC-630 را وارد کنید، مانند COM7'
    }
}

$portBase = $PortName.TrimEnd(':')
if ($portBase -notmatch '^COM\d+$') { throw "نام پورت نامعتبر است: $PortName" }
if ($portBase -notin [System.IO.Ports.SerialPort]::GetPortNames()) { throw "پورت $portBase در ویندوز شناسایی نشده است." }
$PortName = $portBase + ':'

if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) {
    throw "صفی با نام '$PrinterName' از قبل وجود دارد؛ ابتدا آن را در ویندوز بررسی کنید."
}
$driverQueues = @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.DriverName -eq $DriverName })
if ($driverQueues.Count -gt 0) {
    $names = ($driverQueues | ForEach-Object { $_.Name }) -join ', '
    throw "درایور '$DriverName' هنوز در صف‌های زیر استفاده می‌شود: $names. برای جلوگیری از حذف درایور فعال، نصب متوقف شد."
}

Write-Host ''
Write-Host 'نکته ایمنی: نصب، صف را می‌سازد اما هیچ فرمان حرکتی به پلاتر نمی‌فرستد.' -ForegroundColor Yellow
Write-Host "Printer: $PrinterName"
Write-Host "Driver:  $DriverName"
Write-Host "Port:    $PortName"
Write-Host 'این بسته دارای گواهی خودامضای آزمایشی است؛ برای تست محلی است و WHQL یا تجاری نیست.' -ForegroundColor Yellow
$approval = Read-Host 'برای اعتماد به گواهی آزمایشی، ثبت بسته و ساخت صف، INSTALL را تایپ کنید'
if ($approval -cne 'INSTALL') { Write-Host 'لغو شد؛ تغییری اعمال نشد.'; exit 0 }

$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificatePath)
if ($certificate.HasPrivateKey -or $certificate.Subject -ne $certificate.Issuer) {
    throw 'گواهی بسته معتبر یا self-signed مورد انتظار نیست.'
}
foreach ($storePath in @('Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher')) {
    $trusted = Get-ChildItem -Path $storePath | Where-Object { $_.Thumbprint -eq $certificate.Thumbprint }
    if (-not $trusted) {
        Import-Certificate -FilePath $certificatePath -CertStoreLocation $storePath | Out-Null
    }
}
Write-Host 'گواهی عمومی آزمایشی در مخازن محلی ویندوز ثبت شد.' -ForegroundColor Green

Write-Host 'افزودن بسته به Driver Store...' -ForegroundColor Cyan
& pnputil.exe /add-driver $inf /install
if ($LASTEXITCODE -ne 0) { throw "pnputil با کد $LASTEXITCODE ناموفق بود." }

$existingDriver = Get-PrinterDriver -Name $DriverName -ErrorAction SilentlyContinue
if ($existingDriver) {
    Write-Host 'به‌روزرسانی ثبت قبلی درایور چاپگر...' -ForegroundColor Cyan
    Remove-PrinterDriver -Name $DriverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
}
Add-PrinterDriver -Name $DriverName -InfPath $inf -PrinterEnvironment 'Windows x64' -ErrorAction Stop

$registeredDriver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
if ([System.IO.Path]::GetFileName($registeredDriver.DataFile) -ne 'HOSACO-HC630.gpd') {
    throw "فایل داده ثبت‌شده با بسته مطابقت ندارد: $($registeredDriver.DataFile)"
}

if (-not (Get-PrinterPort -Name $PortName -ErrorAction SilentlyContinue)) {
    Add-PrinterPort -Name $PortName -ErrorAction Stop
}
Write-Host 'در حال ساخت صف چاپگر...' -ForegroundColor Cyan
try {
    Add-Printer -Name $PrinterName -DriverName $DriverName -PortName $PortName -ErrorAction Stop
} catch {
    Write-Host 'ساخت صف انجام نشد. جزئیات خطا:' -ForegroundColor Red
    Write-Host ($_ | Out-String)
    Write-Host 'مشخصات درایور ثبت‌شده:' -ForegroundColor Yellow
    Get-PrinterDriver -Name $DriverName | Format-List Name, PrinterEnvironment, MajorVersion, DriverPath, ConfigFile, DataFile
    throw
}

$createdQueue = Get-Printer -Name $PrinterName -ErrorAction Stop
if ($createdQueue.DriverName -ne $DriverName -or $createdQueue.PortName -ne $PortName) {
    throw "تأیید صف ناموفق بود: Driver='$($createdQueue.DriverName)' Port='$($createdQueue.PortName)'"
}

Write-Host ''
Write-Host "صف چاپگر با موفقیت ساخته و تأیید شد: $PrinterName -> $PortName" -ForegroundColor Green
Write-Host 'نصب هیچ فرمانی به پلاتر ارسال نکرد.'
Write-Host 'قبل از اولین چاپ، تنظیم COM را روی 9600 / 8 / None / 1 / XON-XOFF قرار دهید؛ DTR و RTS خاموش باشند.'
Write-Host 'برای اولین آزمون فقط از قلم استفاده کنید و تیغه را نصب نکنید.'
