param(
    [Parameter(Mandatory=$true)][string]$SourcePackage,
    [Parameter(Mandatory=$true)][string]$CertificateThumbprint,
    [Parameter(Mandatory=$true)][string]$EvidenceDirectory
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null
$report = Join-Path $EvidenceDirectory 'unidrv-xps-payload-diagnostic.txt'
$package = Join-Path $EvidenceDirectory 'Package'
$driverName = 'HOSACO HC-630 Unidrv UI with XPS payload'
$queueName = 'HOSACO HC-630 (Unidrv UI with XPS payload)'
$capture = Join-Path $env:RUNNER_TEMP 'HOSACO-Unidrv-XpsPayload-DeviceUI-Diagnostic.prn'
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
        'HOSACO HC-630 — Unidrv plus XPS payload device-UI isolation test'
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
    $sourcePipeline = Join-Path $SourcePackage 'HOSACO-HC630-pipelineconfig.xml'
    $sourceFilter = Join-Path $SourcePackage 'amd64\HOSACOFilter.dll'
    foreach ($required in @($sourceGpd,$sourceIni,$sourceUi,$sourcePipeline,$sourceFilter)) {
        if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required Unidrv-XpsPayload test input missing: $required" }
    }
    if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) { throw "Diagnostic queue already exists: $queueName" }
    if (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue) { throw "Diagnostic driver already exists: $driverName" }
    if (Test-Path -LiteralPath $package) { Remove-Item -LiteralPath $package -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $package | Out-Null

    $gpdName = 'HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd'
    $gpd = Get-Content -LiteralPath $sourceGpd -Raw
    $gpd = $gpd.Replace('*GPDFileName: "HOSACO-HC630-V3.gpd"', '*GPDFileName: "HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd"')
    $gpd = $gpd.Replace('*ModelName: "HOSACO HC-630 Independent V1.2"', '*ModelName: "HOSACO HC-630 Unidrv UI with XPS payload"')
    # This is a Unidrv plus XPS payload queue; omit the XPS minidriver include from this isolation clone.
    $gpd = $gpd.Replace('*Include: "MSxpsinc.gpd"', '')
    if (-not $gpd.Contains('*Feature: HOSACOControllerProfile') -or
        -not $gpd.Contains('*FeatureType: PRINTER_PROPERTY')) {
        throw 'The source GPD lacks the printer-sticky HOSACO UI activation feature.'
    }
    Set-Content -LiteralPath (Join-Path $package $gpdName) -Value $gpd -Encoding ASCII -NoNewline
    Copy-Item -LiteralPath $sourceIni -Destination $package -Force
    Copy-Item -LiteralPath $sourceUi -Destination $package -Force
    Copy-Item -LiteralPath $sourcePipeline -Destination $package -Force
    $filterSourceDir = Join-Path $package 'amd64'
    New-Item -ItemType Directory -Force -Path $filterSourceDir | Out-Null
    Copy-Item -LiteralPath $sourceFilter -Destination $filterSourceDir -Force

    $inf = Join-Path $package 'HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.inf'
    $infText = @'
[Version]
Signature="$Windows NT$"
Provider="Ehsan Ahangar"
Class=Printer
ClassGUID={4D36E979-E325-11CE-BFC1-08002BE10318}
CatalogFile=HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.cat
DriverVer=12/05/2026,1.3.1.1
PnpLockdown=1

[Manufacturer]
"Ashk Ghalam Company"=HOSACODeviceUiDiag,NTamd64.6.2

[HOSACODeviceUiDiag.NTamd64.6.2]
"HOSACO HC-630 Unidrv UI with XPS payload"=HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd,HOSACO_HC630_UNIDRV_XPS_PAYLOAD_DIAG,HOSACO_HC630_UNIDRV_XPS_PAYLOAD_DIAG_COMPAT
; Microsoft documents the inbox Unidrv core GUID as a model entry as well as a package dependency.
; The inbox Unidrv core is supplied by NTPRINT.INF; do not register it as a vendor printer model.

[HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd]
CopyFiles=@HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd,@HOSACO-HC630-V3.ini,@HOSACOUI.dll,@HOSACO-HC630-pipelineconfig.xml,@HOSACOFilter.dll
DataFile=HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd
DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll
CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"

[SourceDisksNames.amd64]
1=%DiskName%,,,
2=%DiskName%,,,amd64

[DestinationDirs]
DefaultDestDir=66000

[SourceDisksFiles]
HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd=1
HOSACO-HC630-V3.ini=1
HOSACOUI.dll=1
HOSACO-HC630-pipelineconfig.xml=1
HOSACOFilter.dll=2

[PrinterPackageInstallation.amd64]
PackageAware=TRUE
CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}

[Strings]
DiskName="HOSACO HC-630 Unidrv plus XPS payload Device UI diagnostic package"
'@
    Set-Content -LiteralPath $inf -Value $infText -Encoding ASCII
    # Confirm the package-aware Unidrv model/install contract before catalog generation.
    $hasGpdInstallSection = $infText.Contains('[HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.gpd]')
    $hasUnidrvCore = $infText.Contains('UNIDRV.OEM,UNIDRV_DATA')
    $hasModel = $infText.Contains('HOSACO HC-630 Unidrv UI with XPS payload') -and
        $infText.Contains('HOSACO_HC630_UNIDRV_XPS_PAYLOAD_DIAG')
    $hasCoreFiles = $infText.Contains('@HOSACO-HC630-V3.ini') -and
        $infText.Contains('@HOSACOUI.dll') -and
        $infText.Contains('@HOSACO-HC630-pipelineconfig.xml') -and
        $infText.Contains('@HOSACOFilter.dll')
    $unidrvCoreGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $hasPackageAware = $infText.Contains('[PrinterPackageInstallation.amd64]') -and
        $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains("CoreDriverDependencies=$unidrvCoreGuid")
    $hasNoOrphanCoreModel = -not $infText.Contains('"{D20EA372-DD35-4950-9ED8-A6335AFE79F0}"={D20EA372-DD35-4950-9ED8-A6335AFE79F0},{D20EA372-DD35-4950-9ED8-A6335AFE79F0}')
    Write-Result ("INF check: GPD install section=$hasGpdInstallSection; Unidrv core data=$hasUnidrvCore; exact model=$hasModel; OEM dependency copies=$hasCoreFiles; package-aware=$hasPackageAware; no orphan inbox core model=$hasNoOrphanCoreModel")
    if (-not $hasGpdInstallSection -or -not $hasUnidrvCore -or -not $hasModel -or -not $hasCoreFiles -or
        -not $hasPackageAware -or -not $hasNoOrphanCoreModel) {
        throw 'Unidrv plus XPS payload test INF must consume the Microsoft inbox core without registering it as a vendor model.'
    }
    if ($gpd.Contains('*Include: "MSxpsinc.gpd"')) {
        throw 'Unidrv plus XPS payload GPD still contains the XPS minidriver include.'
    }
    Copy-Item -LiteralPath $inf -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.inf') -Force
    Copy-Item -LiteralPath (Join-Path $package $gpdName) -Destination (Join-Path $EvidenceDirectory $gpdName) -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }

    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for Unidrv plus XPS payload diagnostic INF: $LASTEXITCODE" }
    $catalog = Join-Path $package 'HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.cat'
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for Unidrv plus XPS payload diagnostic catalog: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination (Join-Path $EvidenceDirectory 'HOSACO-HC630-UNIDRV-XPS-PAYLOAD-DIAG.cat') -Force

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
    if ($stageExit -notin @(0,3010)) { throw "pnputil failed to stage Unidrv plus XPS payload diagnostic INF (exit $stageExit)." }

    # Register only from the published Driver Store INF. The previous source-path
    # Add-PrinterDriver call caused PrintService 215: IsInfInDriverStore failed.
    $publishedLine = $null
    foreach ($line in $stageOutput) {
        $trimmedLine = ([string]$line).Trim()
        if ($trimmedLine.StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)) {
            $publishedLine = $trimmedLine
            break
        }
    }
    if (-not $publishedLine) {
        throw ("pnputil did not report a published oem*.inf name. Output: " + ($stageOutput -join ' | '))
    }
    $publishedName = $publishedLine.Substring('Published Name:'.Length).Trim()
    if ($publishedName.Length -lt 8 -or -not $publishedName.StartsWith('oem', [StringComparison]::OrdinalIgnoreCase) -or -not $publishedName.EndsWith('.inf', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Unexpected pnputil published INF name: $publishedName"
    }
    $publishedNumber = 0
    if (-not [int]::TryParse($publishedName.Substring(3, $publishedName.Length - 7), [ref]$publishedNumber)) {
        throw "Unexpected pnputil published INF number: $publishedName"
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
    $diagnosticStart = Get-Date
    Write-Result 'Registering Unidrv plus XPS payload driver with the published, package-aware Driver Store INF...'
    try {
        Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
        $installedDriver = $true
        Write-Result 'Add-PrinterDriver with explicit published INF: PASS'
    } catch {
        $explicitInfError = $_
        Write-Result ('Add-PrinterDriver with explicit published INF failed: ' + $_.Exception.ToString())
        # The package is already staged under the published oem*.inf name.
        # This second supported cmdlet form lets Windows select it by driver name.
        try {
            Add-PrinterDriver -Name $driverName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
            $installedDriver = $true
            Write-Result 'Add-PrinterDriver by staged driver name (without InfPath): PASS'
        } catch {
            Write-Result ('Add-PrinterDriver by staged driver name also failed: ' + $_.Exception.ToString())
            throw $explicitInfError
        }
    }
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    Write-Result ('Registered driver details: ' + ($driver | Format-List * | Out-String))
    if ($driver.PSObject.Properties.Name -contains 'CoreDriverDependencies') {
        Write-Result ("Driver core dependencies: " + (($driver.CoreDriverDependencies | ForEach-Object { [string]$_ }) -join ', '))
    }
    if ($driver.PSObject.Properties.Name -contains 'IsPackageAware' -and $driver.IsPackageAware -ne $true) {
        throw 'Windows registered the diagnostic driver but did not mark it package-aware.'
    }
    Write-Result 'Unidrv plus XPS payload driver registration returned successfully.'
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
        Write-Result 'RESULT: PASS — Unidrv install mapping with XPS filter/pipeline files carried as payload displayed all four HOSACO native property pages.'
    } catch {
        Write-Result ('RESULT: FAIL — Unidrv plus XPS payload UI verification: ' + $_.Exception.Message)
    }

    $trace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $trace) { Copy-Item -LiteralPath $trace -Destination (Join-Path $EvidenceDirectory 'OEMUI-runtime-pure-unidrv.log') -Force }

} catch {
    Write-Result ('RESULT: SETUP FAILED — ' + $_.Exception.ToString())
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    if (-not $diagnosticStart) { $diagnosticStart = (Get-Date).AddMinutes(-10) }

    # Capture the actual spooler/code-integrity reason for any blocked driver.
    foreach ($logName in @(
        'Microsoft-Windows-PrintService/Admin',
        'Microsoft-Windows-CodeIntegrity/Operational',
        'Microsoft-Windows-AppLocker/EXE and DLL'
    )) {
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName=$logName; StartTime=$diagnosticStart } -ErrorAction Stop |
                Sort-Object TimeCreated -Descending | Select-Object -First 60)
            Write-Result ("Diagnostic event log: $logName; events=$($events.Count)")
            foreach ($event in $events) {
                Write-Result ("EVENT [$logName] id=$($event.Id) level=$($event.LevelDisplayName) time=$($event.TimeCreated.ToString('o')) provider=$($event.ProviderName) message=$($event.Message)")
                if ($event.Id -in @(215,808,3077,3089)) {
                    Write-Result ("EVENT XML [$logName] id=$($event.Id): " + $event.ToXml())
                }
            }
        } catch {
            Write-Result ("Could not read diagnostic event log $logName : " + $_.Exception.Message)
        }
    }

    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        Write-Result ("OS: $($os.Caption); Version=$($os.Version); Build=$($os.BuildNumber); ProductType=$($os.ProductType)")
    } catch { Write-Result ('OS details unavailable: ' + $_.Exception.Message) }

    $spoolDriverDir = Join-Path $env:WINDIR 'System32\spool\drivers\x64\3'
    foreach ($dllName in @('PS5UI.DLL','PSCRIPT5.DLL','UNIDRV.DLL','UNIDRVUI.DLL','UNIRES.DLL')) {
        $dllPath = Join-Path $spoolDriverDir $dllName
        if (Test-Path -LiteralPath $dllPath) {
            $item = Get-Item -LiteralPath $dllPath
            $hash = (Get-FileHash -LiteralPath $dllPath -Algorithm SHA256).Hash
            Write-Result ("Inbox print DLL: $dllName; FileVersion=$($item.VersionInfo.FileVersion); ProductVersion=$($item.VersionInfo.ProductVersion); SHA256=$hash")
        } else {
            Write-Result ("Inbox print DLL missing: $dllPath")
        }
    }

    $setupApiLog = Join-Path $env:WINDIR 'INF\setupapi.dev.log'
    if (Test-Path -LiteralPath $setupApiLog) {
        Write-Result '--- Tail of setupapi.dev.log ---'
        Get-Content -LiteralPath $setupApiLog -Tail 300 | ForEach-Object { Write-Result ([string]$_) }
    }
 } finally {
    if ($installedQueue) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($installedPort) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    if ($installedDriver) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
}