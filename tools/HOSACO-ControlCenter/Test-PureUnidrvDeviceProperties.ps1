param(
    [Parameter(Mandatory=$true)][string]$SourcePackage,
    [Parameter(Mandatory=$true)][string]$CertificateThumbprint,
    [Parameter(Mandatory=$true)][string]$EvidenceDirectory
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null
$report = Join-Path $EvidenceDirectory 'pure-unidrv-diagnostic.txt'
$package = Join-Path $EvidenceDirectory 'Package'
$driverName = 'HOSACO HC-630 Pure Unidrv UI Diagnostic'
$queueName = 'HOSACO HC-630 (Pure Unidrv Device UI Diagnostic)'
$capture = Join-Path $env:RUNNER_TEMP 'HOSACO-PureUnidrv-DeviceUI-Diagnostic.prn'
$portName = [System.IO.Path]::GetFullPath($capture)
$installedQueue = $false
$installedPort = $false
$installedDriver = $false

function Write-Result([string]$line) {
    Add-Content -LiteralPath $report -Value $line -Encoding UTF8
    Write-Host $line
}

try {
    Set-Content -LiteralPath $report -Value @(
        'HOSACO HC-630 — pure Unidrv device-UI isolation test'
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        ('Source XPSDrv package: ' + $SourcePackage)
        'Purpose: distinguish XPSDrv/MXDC driver-file behavior from the Unidrv native printer DevicePropertySheets path.'
        'No physical device, COM port, or printer movement is used.'
    ) -Encoding UTF8

    if (-not (Test-Path -LiteralPath $SourcePackage -PathType Container)) {
        throw "Source package folder not found: $SourcePackage"
    }
    $sourceGpd = Join-Path $SourcePackage 'HOSACO-HC630-V3.gpd'
    $sourceIni = Join-Path $SourcePackage 'HOSACO-HC630-V3.ini'
    $sourceUi = Join-Path $SourcePackage 'HOSACOUI.dll'
    foreach ($required in @($sourceGpd,$sourceIni,$sourceUi)) {
        if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required pure-Unidrv test input missing: $required" }
    }
    if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) { throw "Diagnostic queue already exists: $queueName" }
    if (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue) { throw "Diagnostic driver already exists: $driverName" }
    if (Test-Path -LiteralPath $package) { Remove-Item -LiteralPath $package -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $package | Out-Null

    $gpdName = 'HOSACO-HC630-DEVICEUI-DIAG.gpd'
    $gpd = Get-Content -LiteralPath $sourceGpd -Raw
    $gpd = $gpd.Replace('*GPDFileName: "HOSACO-HC630-V3.gpd"', '*GPDFileName: "HOSACO-HC630-DEVICEUI-DIAG.gpd"')
    $gpd = $gpd.Replace('*ModelName: "HOSACO HC-630 Independent V1.2"', '*ModelName: "HOSACO HC-630 Pure Unidrv UI Diagnostic"')
    if (-not $gpd.Contains('*Feature: HOSACOControllerProfile') -or
        -not $gpd.Contains('*FeatureType: PRINTER_PROPERTY')) {
        throw 'The source GPD lacks the printer-sticky HOSACO UI activation feature.'
    }
    Set-Content -LiteralPath (Join-Path $package $gpdName) -Value $gpd -Encoding ASCII -NoNewline
    Copy-Item -LiteralPath $sourceIni -Destination $package -Force
    Copy-Item -LiteralPath $sourceUi -Destination $package -Force

    $inf = Join-Path $package 'HOSACO-HC630-DEVICEUI-DIAG.inf'
    $infText = @'
[Version]
Signature="$Windows NT$"
Provider="Ehsan Ahangar"
Class=Printer
ClassGUID={4D36E979-E325-11CE-BFC1-08002BE10318}
CatalogFile=HOSACO-HC630-DEVICEUI-DIAG.cat
DriverVer=12/05/2026,1.3.1.1
PnpLockdown=1

[Manufacturer]
"Ashk Ghalam Company"=HOSACODiag,NTamd64.6.2

[HOSACODiag.NTamd64.6.2]
"HOSACO HC-630 Pure Unidrv UI Diagnostic"=HOSACO-HC630-DEVICEUI-DIAG.gpd,ROOT\HOSACO_HC630_PURE_UNIDRV_UI_DIAG

[HOSACO-HC630-DEVICEUI-DIAG.gpd]
CopyFiles=@HOSACO-HC630-DEVICEUI-DIAG.gpd,@HOSACO-HC630-V3.ini,@HOSACOUI.dll
DataFile=HOSACO-HC630-DEVICEUI-DIAG.gpd
DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll
CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"

[SourceDisksNames.amd64]
1=%DiskName%,,,

[DestinationDirs]
DefaultDestDir=66000

[SourceDisksFiles]
HOSACO-HC630-DEVICEUI-DIAG.gpd=1
HOSACO-HC630-V3.ini=1
HOSACOUI.dll=1

[PrinterPackageInstallation.amd64]
PackageAware=TRUE
CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}

[Strings]
DiskName="HOSACO HC-630 Pure Unidrv Device UI diagnostic package"
'@
    Set-Content -LiteralPath $inf -Value $infText -Encoding ASCII
    # INF identity must mirror Microsoft's package-aware Unidrv minidriver layout:
    # model install section is the GPD filename, while UNIDRV_DATA supplies
    # DriverFile, ConfigFile, and HelpFile. Do not duplicate those core values.
    if ($infText -match '(?im)^DriverFile=|^ConfigFile=|^HelpFile=') {
        throw 'Pure Unidrv test INF must inherit its core driver files from UNIDRV_DATA.'
    }
    if ($infText -notmatch '(?im)^\[HOSACO-HC630-DEVICEUI-DIAG\.gpd\]

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }

    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for pure Unidrv diagnostic INF: $LASTEXITCODE" }
    $catalog = Join-Path $package 'HOSACO-HC630-DEVICEUI-DIAG.cat'
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for pure Unidrv diagnostic catalog: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.cat') -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stage = Start-Process -FilePath $pnputil -ArgumentList ('/add-driver "' + $inf + '" /install') -Wait -PassThru -NoNewWindow
    Write-Result ("pnputil exit code: " + $stage.ExitCode)
    if ($stage.ExitCode -notin @(0,3010)) { throw "pnputil failed to stage pure Unidrv diagnostic INF (exit $($stage.ExitCode))." }

    Add-PrinterDriver -Name $driverName -InfPath $inf -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $driverPath = if ($driver.DriverPath) { $driver.DriverPath } else { $driver.Path }
    if ($driverPath -and ([System.IO.Path]::GetFileName($driverPath) -ine 'unidrv.dll')) {
        throw "Diagnostic driver did not bind to unidrv.dll: $driverPath"
    }
    Write-Result ("Registered diagnostic driver: " + $driver.Name)
    Write-Result ("DriverFile: " + $driverPath)
    Write-Result ("ConfigFile: " + $driver.ConfigFile)
    Write-Result ("DataFile: " + $driver.DataFile)
    Write-Result ("InfPath: " + $driver.InfPath)

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $installedPort = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $installedQueue = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Isolated queue: ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    try {
        & $verifier -QueueName $queueName -OutputDirectory $EvidenceDirectory -DriverName $driverName
        Write-Result 'RESULT: PASS — pure Unidrv displayed all four HOSACO native property pages.'
    } catch {
        Write-Result ('RESULT: FAIL — pure Unidrv UI verification: ' + $_.Exception.Message)
    }

    $trace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $trace) { Copy-Item -LiteralPath $trace -Destination (Join-Path $EvidenceDirectory 'OEMUI-runtime-pure-unidrv.log') -Force }

} catch {
    Write-Result ('RESULT: SETUP FAILED — ' + $_.Exception.ToString())
    $setupEvents = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-PrintService/Admin'; Id=215; StartTime=(Get-Date).AddMinutes(-5) } -ErrorAction SilentlyContinue
    foreach ($event in $setupEvents) {
        Write-Result ('PrintService 215 XML: ' + $event.ToXml())
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}
 -or
        $infText -notmatch '(?im)^CoreDriverSections=.*UNIDRV\.OEM,UNIDRV_DATA') {
        throw 'Pure Unidrv test INF does not match the package-aware Unidrv INF pattern.'
    }
    Copy-Item -LiteralPath $inf -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.inf') -Force
    Copy-Item -LiteralPath (Join-Path $package $gpdName) -Destination (Join-Path $EvidenceDirectory $gpdName) -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }

    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for pure Unidrv diagnostic INF: $LASTEXITCODE" }
    $catalog = Join-Path $package 'HOSACO-HC630-DEVICEUI-DIAG.cat'
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for pure Unidrv diagnostic catalog: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.cat') -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stage = Start-Process -FilePath $pnputil -ArgumentList ('/add-driver "' + $inf + '" /install') -Wait -PassThru -NoNewWindow
    Write-Result ("pnputil exit code: " + $stage.ExitCode)
    if ($stage.ExitCode -notin @(0,3010)) { throw "pnputil failed to stage pure Unidrv diagnostic INF (exit $($stage.ExitCode))." }

    Add-PrinterDriver -Name $driverName -InfPath $inf -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $driverPath = if ($driver.DriverPath) { $driver.DriverPath } else { $driver.Path }
    if ($driverPath -and ([System.IO.Path]::GetFileName($driverPath) -ine 'unidrv.dll')) {
        throw "Diagnostic driver did not bind to unidrv.dll: $driverPath"
    }
    Write-Result ("Registered diagnostic driver: " + $driver.Name)
    Write-Result ("DriverFile: " + $driverPath)
    Write-Result ("ConfigFile: " + $driver.ConfigFile)
    Write-Result ("DataFile: " + $driver.DataFile)
    Write-Result ("InfPath: " + $driver.InfPath)

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $installedPort = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $installedQueue = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Isolated queue: ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    try {
        & $verifier -QueueName $queueName -OutputDirectory $EvidenceDirectory -DriverName $driverName
        Write-Result 'RESULT: PASS — pure Unidrv displayed all four HOSACO native property pages.'
    } catch {
        Write-Result ('RESULT: FAIL — pure Unidrv UI verification: ' + $_.Exception.Message)
    }

    $trace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $trace) { Copy-Item -LiteralPath $trace -Destination (Join-Path $EvidenceDirectory 'OEMUI-runtime-pure-unidrv.log') -Force }

} catch {
    Write-Result ('RESULT: SETUP FAILED — ' + $_.Exception.ToString())
} finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}
 -or
        $infText -notmatch '(?im)^CoreDriverSections=.*UNIDRV\.OEM,UNIDRV_DATA') {
        throw 'Pure Unidrv test INF does not match the package-aware Unidrv INF pattern.'
    }
    Copy-Item -LiteralPath (Join-Path $package $gpdName) -Destination (Join-Path $EvidenceDirectory $gpdName) -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }

    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for pure Unidrv diagnostic INF: $LASTEXITCODE" }
    $catalog = Join-Path $package 'HOSACO-HC630-DEVICEUI-DIAG.cat'
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for pure Unidrv diagnostic catalog: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.cat') -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stage = Start-Process -FilePath $pnputil -ArgumentList ('/add-driver "' + $inf + '" /install') -Wait -PassThru -NoNewWindow
    Write-Result ("pnputil exit code: " + $stage.ExitCode)
    if ($stage.ExitCode -notin @(0,3010)) { throw "pnputil failed to stage pure Unidrv diagnostic INF (exit $($stage.ExitCode))." }

    Add-PrinterDriver -Name $driverName -InfPath $inf -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $driverPath = if ($driver.DriverPath) { $driver.DriverPath } else { $driver.Path }
    if ($driverPath -and ([System.IO.Path]::GetFileName($driverPath) -ine 'unidrv.dll')) {
        throw "Diagnostic driver did not bind to unidrv.dll: $driverPath"
    }
    Write-Result ("Registered diagnostic driver: " + $driver.Name)
    Write-Result ("DriverFile: " + $driverPath)
    Write-Result ("ConfigFile: " + $driver.ConfigFile)
    Write-Result ("DataFile: " + $driver.DataFile)
    Write-Result ("InfPath: " + $driver.InfPath)

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $installedPort = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $installedQueue = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Isolated queue: ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    try {
        & $verifier -QueueName $queueName -OutputDirectory $EvidenceDirectory -DriverName $driverName
        Write-Result 'RESULT: PASS — pure Unidrv displayed all four HOSACO native property pages.'
    } catch {
        Write-Result ('RESULT: FAIL — pure Unidrv UI verification: ' + $_.Exception.Message)
    }

    $trace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $trace) { Copy-Item -LiteralPath $trace -Destination (Join-Path $EvidenceDirectory 'OEMUI-runtime-pure-unidrv.log') -Force }

} catch {
    Write-Result ('RESULT: SETUP FAILED — ' + $_.Exception.ToString())
    $setupEvents = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-PrintService/Admin'; Id=215; StartTime=(Get-Date).AddMinutes(-5) } -ErrorAction SilentlyContinue
    foreach ($event in $setupEvents) {
        Write-Result ('PrintService 215 XML: ' + $event.ToXml())
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}
 -or
        $infText -notmatch '(?im)^CoreDriverSections=.*UNIDRV\.OEM,UNIDRV_DATA') {
        throw 'Pure Unidrv test INF does not match the package-aware Unidrv INF pattern.'
    }
    Copy-Item -LiteralPath $inf -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.inf') -Force
    Copy-Item -LiteralPath (Join-Path $package $gpdName) -Destination (Join-Path $EvidenceDirectory $gpdName) -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }

    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for pure Unidrv diagnostic INF: $LASTEXITCODE" }
    $catalog = Join-Path $package 'HOSACO-HC630-DEVICEUI-DIAG.cat'
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for pure Unidrv diagnostic catalog: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-DEVICEUI-DIAG.cat') -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stage = Start-Process -FilePath $pnputil -ArgumentList ('/add-driver "' + $inf + '" /install') -Wait -PassThru -NoNewWindow
    Write-Result ("pnputil exit code: " + $stage.ExitCode)
    if ($stage.ExitCode -notin @(0,3010)) { throw "pnputil failed to stage pure Unidrv diagnostic INF (exit $($stage.ExitCode))." }

    Add-PrinterDriver -Name $driverName -InfPath $inf -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $driverPath = if ($driver.DriverPath) { $driver.DriverPath } else { $driver.Path }
    if ($driverPath -and ([System.IO.Path]::GetFileName($driverPath) -ine 'unidrv.dll')) {
        throw "Diagnostic driver did not bind to unidrv.dll: $driverPath"
    }
    Write-Result ("Registered diagnostic driver: " + $driver.Name)
    Write-Result ("DriverFile: " + $driverPath)
    Write-Result ("ConfigFile: " + $driver.ConfigFile)
    Write-Result ("DataFile: " + $driver.DataFile)
    Write-Result ("InfPath: " + $driver.InfPath)

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $installedPort = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $installedQueue = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Isolated queue: ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    try {
        & $verifier -QueueName $queueName -OutputDirectory $EvidenceDirectory -DriverName $driverName
        Write-Result 'RESULT: PASS — pure Unidrv displayed all four HOSACO native property pages.'
    } catch {
        Write-Result ('RESULT: FAIL — pure Unidrv UI verification: ' + $_.Exception.Message)
    }

    $trace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $trace) { Copy-Item -LiteralPath $trace -Destination (Join-Path $EvidenceDirectory 'OEMUI-runtime-pure-unidrv.log') -Force }

} catch {
    Write-Result ('RESULT: SETUP FAILED — ' + $_.Exception.ToString())
} finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}
