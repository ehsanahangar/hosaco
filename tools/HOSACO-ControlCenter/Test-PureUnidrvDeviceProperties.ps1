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
    # This is a pure Unidrv queue; omit the XPS minidriver include from this isolation clone.
    $gpd = $gpd.Replace('*Include: "MSxpsinc.gpd"', '')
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
"Ashk Ghalam Company"=HOSACODeviceUiDiag,NTamd64.6.2

[HOSACODeviceUiDiag.NTamd64.6.2]
"HOSACO HC-630 Pure Unidrv UI Diagnostic"=HOSACO-HC630-DEVICEUI-DIAG.gpd,HOSACO_HC630_PURE_UNIDRV_UI_DIAG,HOSACO_HC630_PURE_UNIDRV_UI_DIAG_COMPAT
"{D20EA372-DD35-4950-9ED8-A6335AFE79F0}"={D20EA372-DD35-4950-9ED8-A6335AFE79F0},{D20EA372-DD35-4950-9ED8-A6335AFE79F0}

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
    # Confirm the package-aware Unidrv model/install contract before catalog generation.
    $hasGpdInstallSection = $infText.Contains('[HOSACO-HC630-DEVICEUI-DIAG.gpd]')
    $hasUnidrvCore = $infText.Contains('UNIDRV.OEM,UNIDRV_DATA')
    $hasModel = $infText.Contains('HOSACO HC-630 Pure Unidrv UI Diagnostic') -and
        $infText.Contains('HOSACO_HC630_PURE_UNIDRV_UI_DIAG')
    $hasCoreFiles = $infText.Contains('@HOSACO-HC630-V3.ini') -and
        $infText.Contains('@HOSACOUI.dll')
    $unidrvCoreGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $hasPackageAware = $infText.Contains('[PrinterPackageInstallation.amd64]') -and
        $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains("CoreDriverDependencies=$unidrvCoreGuid")
    $hasCoreModel = $infText.Contains('"{D20EA372-DD35-4950-9ED8-A6335AFE79F0}"={D20EA372-DD35-4950-9ED8-A6335AFE79F0},{D20EA372-DD35-4950-9ED8-A6335AFE79F0}')
    Write-Result ("INF check: GPD install section=$hasGpdInstallSection; Unidrv core data=$hasUnidrvCore; exact model=$hasModel; OEM dependency copies=$hasCoreFiles; package-aware=$hasPackageAware; Unidrv core model=$hasCoreModel")
    if (-not $hasGpdInstallSection -or -not $hasUnidrvCore -or -not $hasModel -or -not $hasCoreFiles -or
        -not $hasPackageAware -or -not $hasCoreModel) {
        throw 'Pure Unidrv test INF does not match the Windows package-aware core-driver INF contract.'
    }
    if ($gpd.Contains('*Include: "MSxpsinc.gpd"')) {
        throw 'Pure Unidrv GPD still contains the XPS minidriver include.'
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
    $stageOutput = @(& $pnputil /add-driver $inf /install 2>&1)
    $stageExit = $LASTEXITCODE
    foreach ($line in $stageOutput) { Write-Result ([string]$line) }
    Write-Result ("pnputil exit code: " + $stageExit)
    if ($stageExit -notin @(0,3010)) { throw "pnputil failed to stage pure Unidrv diagnostic INF (exit $stageExit)." }

    # Add-PrinterDriver must consume the published INF in Driver Store, not the
    # temporary build folder. Passing the source INF makes the spooler report
    # IsInfInDriverStore failed / PackageAware=Not package aware (PrintService 215).
    $publishedLine = @($stageOutput | Where-Object {
        ([string]$_).Trim().StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)
    } | Select-Object -First 1)
    if ($publishedLine.Count -eq 0) {
        throw ("pnputil did not report a published oem*.inf name. Output: " + ($stageOutput -join ' | '))
    }
    $publishedName = ([string]$publishedLine[0]).Trim().Substring('Published Name:'.Length).Trim()
    if ($publishedName -notmatch '^oem[0-9]+[.]inf
    Write-Result 'Pure Unidrv driver registration returned successfully.'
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
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $setupEvents = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-PrintService/Admin'; Id=215; StartTime=(Get-Date).AddMinutes(-5) } -ErrorAction SilentlyContinue
    foreach ($event in $setupEvents) {
        Write-Result ('PrintService 215 XML: ' + $event.ToXml())
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
})
    if (-not $publishedMatch.Success) {
        throw ("pnputil did not report a published oem*.inf name. Output: " + ($stageOutput -join ' | '))
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedMatch.Groups[1].Value
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) {
        throw "The published INF is missing from Driver Store: $publishedInf"
    }
    $sourceHash = (Get-FileHash -LiteralPath $inf -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) {
        throw "Published INF hash mismatch. Source=$sourceHash; DriverStore=$publishedHash"
    }
    Write-Result ("Published INF verified by SHA-256: " + $publishedInf)
    Write-Result ("Published INF SHA-256: " + $publishedHash)
    Write-Result 'Registering pure Unidrv driver with the published, package-aware Driver Store INF...'
    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    Write-Result ("Driver package-aware status: " + [string]$driver.IsPackageAware)
    Write-Result ("Driver core dependencies: " + (($driver.CoreDriverDependencies | ForEach-Object { [string]$_ }) -join ', '))
    if ($driver.IsPackageAware -ne $true) {
        throw 'Windows registered the diagnostic driver but did not mark it package-aware.'
    }
    Write-Result 'Pure Unidrv driver registration returned successfully.'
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
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $setupEvents = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-PrintService/Admin'; Id=215; StartTime=(Get-Date).AddMinutes(-5) } -ErrorAction SilentlyContinue
    foreach ($event in $setupEvents) {
        Write-Result ('PrintService 215 XML: ' + $event.ToXml())
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}) {
        throw "Unexpected pnputil published INF name: $publishedName"
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedName
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) {
        throw "The published INF is missing from Driver Store: $publishedInf"
    }
    $sourceHash = (Get-FileHash -LiteralPath $inf -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) {
        throw "Published INF hash mismatch. Source=$sourceHash; DriverStore=$publishedHash"
    }
    Write-Result ("Published INF verified by SHA-256: " + $publishedInf)
    Write-Result ("Published INF SHA-256: " + $publishedHash)
    Write-Result 'Registering pure Unidrv driver with the published, package-aware Driver Store INF...'
    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    Write-Result ("Driver package-aware status: " + [string]$driver.IsPackageAware)
    Write-Result ("Driver core dependencies: " + (($driver.CoreDriverDependencies | ForEach-Object { [string]$_ }) -join ', '))
    if ($driver.IsPackageAware -ne $true) {
        throw 'Windows registered the diagnostic driver but did not mark it package-aware.'
    }

    Write-Result 'Pure Unidrv driver registration returned successfully.'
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
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $setupEvents = Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-PrintService/Admin'; Id=215; StartTime=(Get-Date).AddMinutes(-5) } -ErrorAction SilentlyContinue
    foreach ($event in $setupEvents) {
        Write-Result ('PrintService 215 XML: ' + $event.ToXml())
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
})
    if (-not $publishedMatch.Success) {
        throw ("pnputil did not report a published oem*.inf name. Output: " + ($stageOutput -join ' | '))
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedMatch.Groups[1].Value
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) {
        throw "The published INF is missing from Driver Store: $publishedInf"
    }
    $sourceHash = (Get-FileHash -LiteralPath $inf -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) {
        throw "Published INF hash mismatch. Source=$sourceHash; DriverStore=$publishedHash"
    }
    Write-Result ("Published INF verified by SHA-256: " + $publishedInf)
    Write-Result ("Published INF SHA-256: " + $publishedHash)
    Write-Result 'Registering pure Unidrv driver with the published, package-aware Driver Store INF...'
    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $installedDriver = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    Write-Result ("Driver package-aware status: " + [string]$driver.IsPackageAware)
    Write-Result ("Driver core dependencies: " + (($driver.CoreDriverDependencies | ForEach-Object { [string]$_ }) -join ', '))
    if ($driver.IsPackageAware -ne $true) {
        throw 'Windows registered the diagnostic driver but did not mark it package-aware.'
    }
    Write-Result 'Pure Unidrv driver registration returned successfully.'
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
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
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