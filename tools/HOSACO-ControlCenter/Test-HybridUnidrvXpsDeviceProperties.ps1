param(
    [Parameter(Mandatory=$true)][string]$SourcePackage,
    [Parameter(Mandatory=$true)][string]$CertificateThumbprint,
    [Parameter(Mandatory=$true)][string]$EvidenceDirectory,
    [Parameter(Mandatory=$true)][string]$SmokePath,
    [ValidateSet('KeepAll','StandardMapping','XpsCoreOnly','MsxpsOnly','NoXpsGlue')][string]$Variant = 'KeepAll'
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null
$variantTag = $Variant.ToLowerInvariant()
$report = Join-Path $EvidenceDirectory ("unidrv-ui-" + $variantTag + "-diagnostic.txt")
$package = Join-Path $EvidenceDirectory ("Package-" + $variantTag)
$driverName = "HOSACO HC-630 $Variant Unidrv UI Diagnostic"
$queueName = "HOSACO HC-630 ($Variant Unidrv UI Diagnostic)"
$gdiQueueName = "HOSACO HC-630 ($Variant Unidrv GDI Diagnostic)"
$capture = Join-Path $env:RUNNER_TEMP ("HOSACO-" + $Variant + "-Unidrv-UI-Diagnostic.prn")
$portName = [System.IO.Path]::GetFullPath($capture)
$publishedInf = $null
$driverRegistered = $false
$queueCreated = $false
$gdiQueueCreated = $false
$portCreated = $false
$uiPassed = $false
$gdiPassed = $false
$xpsPassed = $false

function Write-Result([string]$line) {
    Add-Content -LiteralPath $report -Value $line -Encoding UTF8
    Write-Host $line
}

try {
    Set-Content -LiteralPath $report -Value @(
        ('HOSACO HC-630 — Unidrv Device UI compatibility variant: ' + $Variant)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        ('Source XPSDrv package: ' + $SourcePackage)
        'All variants keep the HOSACO XPS filter DLL, pipeline configuration, INI and OEM UI DLL in the package.'
        'The variant selectively removes only the XPS core dependency and/or MSxpsinc GPD include to isolate the missing DevicePropertySheets callback.'
        'All print jobs target a temporary local file port. No physical device, COM port, or plotter movement is used.'
    ) -Encoding UTF8

    foreach ($required in @(
        (Join-Path $SourcePackage 'HOSACO-HC630-V3.inf'),
        (Join-Path $SourcePackage 'HOSACO-HC630-V3.gpd'),
        (Join-Path $SourcePackage 'HOSACO-HC630-V3.ini'),
        (Join-Path $SourcePackage 'HOSACO-HC630-pipelineconfig.xml'),
        (Join-Path $SourcePackage 'amd64\HOSACOFilter.dll'),
        (Join-Path $SourcePackage 'HOSACOUI.dll')
    )) {
        if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
            throw "Required hybrid package input missing: $required"
        }
    }
    if (-not (Test-Path -LiteralPath $SmokePath -PathType Leaf)) {
        throw "Print pipeline smoke utility missing: $SmokePath"
    }
    if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) { throw "Diagnostic queue already exists: $queueName" }
    if (Get-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue) { throw "Diagnostic driver already exists: $driverName" }
    if (Test-Path -LiteralPath $package) { Remove-Item -LiteralPath $package -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $package | Out-Null
    Get-ChildItem -LiteralPath $SourcePackage -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $package -Recurse -Force
    }

    $oldGpdName = 'HOSACO-HC630-V3.gpd'
    $newGpdName = "HOSACO-HC630-$variantTag.gpd"
    $newInfName = "HOSACO-HC630-$variantTag.inf"
    $newCatName = "HOSACO-HC630-$variantTag.cat"
    $modelName = "HOSACO HC-630 $Variant Unidrv UI Diagnostic"
    $oldInfName = 'HOSACO-HC630-V3.inf'
    $gpdPath = Join-Path $package $oldGpdName
    $gpd = Get-Content -LiteralPath $gpdPath -Raw
    if (-not $gpd.Contains('*Feature: HOSACOControllerProfile') -or
        -not $gpd.Contains('*FeatureType: PRINTER_PROPERTY')) {
        throw 'Source GPD lacks the printer-sticky HOSACO controller activation feature.'
    }
    $gpd = $gpd.Replace('*GPDFileName: "HOSACO-HC630-V3.gpd"', ('*GPDFileName: "' + $newGpdName + '"'))
    $gpd = $gpd.Replace('*ModelName: "HOSACO HC-630 Independent V1.2"', ('*ModelName: "' + $modelName + '"'))
    $removeMsxpsInclude = $Variant -in @('XpsCoreOnly','NoXpsGlue')
    if ($removeMsxpsInclude) {
        $gpd = [regex]::Replace($gpd, '(?im)^\s*\*Include:\s*"MSxpsinc\.gpd"\s*(?:\r?\n|$)', '')
    }
    $hasMsxpsInclude = $gpd -match '(?im)^\s*\*Include:\s*"MSxpsinc\.gpd"'
    if ($hasMsxpsInclude -eq $removeMsxpsInclude) { throw "MSxpsinc include state does not match variant $Variant." }
    Remove-Item -LiteralPath $gpdPath -Force
    Set-Content -LiteralPath (Join-Path $package $newGpdName) -Value $gpd -Encoding ASCII -NoNewline

    $infPath = Join-Path $package $oldInfName
    $infText = Get-Content -LiteralPath $infPath -Raw
    # StandardMapping uses the documented Unidrv model syntax: map the model
    # directly to the GPD-named install section instead of a generic ROOT... section.
    $modelInfMapping = if ($Variant -eq 'StandardMapping') {
        '"' + $modelName + '"=' + $newGpdName + ',HOSACO_HC630_STANDARD_XPS_UI,HOSACO_HC630_STANDARD_XPS_UI_COMPAT'
    } else {
        '"' + $modelName + '"=HOSACO_V3_INSTALL,ROOTHOSACO_HC630_UNIDRV_' + $variantTag.ToUpperInvariant()
    }
    foreach ($replacement in @(
        @{ Pattern='(?im)^CatalogFile\s*=\s*HOSACO-HC630-V3\.cat\s*$'; Value=('CatalogFile=' + $newCatName); Description='catalog reference' },
        @{ Pattern='(?im)^"HOSACO HC-630 Independent V1\.2"=HOSACO_V3_INSTALL,ROOT\\HOSACO_HC630_INDEPENDENT_V1_2\s*
        @{ Pattern='(?im)^DriverFile\s*=\s*mxdwdrv\.dll\s*$'; Value='DriverFile=unidrv.dll'; Description='Unidrv driver-file binding' },
        @{ Pattern='(?im)^DataFile\s*=\s*HOSACO-HC630-V3\.gpd\s*$'; Value=('DataFile=' + $newGpdName); Description='GPD data file reference' }
    )) {
        $matches = [regex]::Matches($infText, $replacement.Pattern)
        if ($matches.Count -ne 1) { throw "$($replacement.Description) expected exactly one INF match, found $($matches.Count)." }
        $infText = [regex]::Replace($infText, $replacement.Pattern, $replacement.Value, 1)
    }
    $gpdReferences = [regex]::Matches($infText, [regex]::Escape($oldGpdName)).Count
    # DataFile is already renamed above, leaving the two source references in
    # the copy-file and source-disk sections to be renamed here.
    if ($gpdReferences -ne 2) { throw "Expected two remaining source GPD references in INF copy lists, found $gpdReferences." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    if ($Variant -eq 'StandardMapping') {
        $legacyInstallHeader = '[HOSACO_V3_INSTALL]'
        $standardInstallHeader = '[' + $newGpdName + ']'
        $headerMatches = [regex]::Matches($infText, '(?im)^\[HOSACO_V3_INSTALL\]\s*
    $unidrvGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $xpsGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    $coreSectionsLine = if ($removeXpsCore) {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"'
    } else {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"'
    }
    $coreDependenciesLine = if ($removeXpsCore) {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    } else {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}, {D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    }
    foreach ($entry in @(
        @{ Pattern='(?im)^CoreDriverSections\s*=.*$'; Value=$coreSectionsLine; Name='CoreDriverSections' },
        @{ Pattern='(?im)^CoreDriverDependencies\s*=.*$'; Value=$coreDependenciesLine; Name='CoreDriverDependencies' }
    )) {
        $found = [regex]::Matches($infText, $entry.Pattern)
        if ($found.Count -ne 1) { throw "Expected one $($entry.Name) line, found $($found.Count)." }
        $infText = $infText.Remove($found[0].Index, $found[0].Length).Insert($found[0].Index, $entry.Value)
    }
    $driverFile = [regex]::Match($infText, '(?im)^DriverFile\s*=\s*([^\r\n]+)').Groups[1].Value.Trim()
    $packageAware = $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains($unidrvGuid) -and
        ($removeXpsCore -or $infText.Contains($xpsGuid))

    $xpsFilterIncluded = $infText.Contains('HOSACOFilter.dll') -and $infText.Contains('HOSACO-HC630-pipelineconfig.xml')
    $oemUiIncluded = $infText.Contains('HOSACOUI.dll') -and $infText.Contains('DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll')
    if ($driverFile -ine 'unidrv.dll' -or -not $packageAware -or -not $xpsFilterIncluded -or -not $oemUiIncluded) {
        throw "INF contract failed: Variant=$Variant; DriverFile=$driverFile; packageAware=$packageAware; XPSCoreRemoved=$removeXpsCore; MSxpsInclude=$hasMsxpsInclude; xpsFilter=$xpsFilterIncluded; OEMUI=$oemUiIncluded."
    }
    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $package $newInfName
    Set-Content -LiteralPath $infPath -Value $infText -Encoding ASCII -NoNewline
    Write-Result "INF/GPD variant: $Variant; DriverFile=$driverFile; package-aware=$packageAware; XPS core removed=$removeXpsCore; MSxpsinc included=$hasMsxpsInclude; HOSACOFilter pipeline included=$xpsFilterIncluded; OEM UI dependency included=$oemUiIncluded."
    Copy-Item -LiteralPath $infPath -Destination $EvidenceDirectory -Force
    Copy-Item -LiteralPath (Join-Path $package $newGpdName) -Destination $EvidenceDirectory -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }
    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for hybrid package: $LASTEXITCODE" }
    $catalog = Join-Path $package $newCatName
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for hybrid package: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination $EvidenceDirectory -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stageOutput = @(& $pnputil /add-driver $infPath /install 2>&1)
    $stageExit = $LASTEXITCODE
    foreach ($line in $stageOutput) { Write-Result ('PnPUtil: ' + [string]$line) }
    if ($stageExit -notin @(0,3010)) { throw "pnputil staging failed with exit code $stageExit." }
    $publishedName = $null
    foreach ($line in $stageOutput) {
        $trim = ([string]$line).Trim()
        if ($trim.StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)) {
            $publishedName = $trim.Substring('Published Name:'.Length).Trim()
            break
        }
    }
    if (-not $publishedName -or $publishedName -notmatch '^oem[0-9]+[.]inf$') {
        throw 'PnPUtil did not return a valid published oem*.inf name.'
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedName
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) { throw "Published INF missing: $publishedInf" }
    $sourceHash = (Get-FileHash -LiteralPath $infPath -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) { throw 'Published hybrid INF hash does not match the staged source INF.' }
    Write-Result "Published INF verified: $publishedInf; SHA256=$publishedHash"

    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $driverRegistered = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $actualDriverPath = if ($driver.DriverPath) { [string]$driver.DriverPath } else { [string]$driver.Path }
    $actualDriverFile = [System.IO.Path]::GetFileName($actualDriverPath)
    Write-Result ('Registered driver details: ' + ($driver | Format-List Name,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String))
    if ($actualDriverFile -ine 'unidrv.dll') {
        throw "Hybrid registration did not bind to UNIDRV.DLL; actual DriverPath=$($driver.DriverPath)"
    }
    if (-not $driver.IsPackageAware) { throw 'Hybrid driver registration did not preserve package-aware status.' }

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $portCreated = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $queueCreated = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Diagnostic XPS queue (RAW): ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    # GDI PrintDocument needs the Windows EMF datatype. Sending EMF to the
    # RAW diagnostic queue caused StandardPrintController StartDoc to fail
    # with ERROR_INVALID_HANDLE before the driver's GDI renderer was entered.
    if (Get-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue) {
        throw "GDI diagnostic queue already exists: $gdiQueueName"
    }
    Add-Printer -Name $gdiQueueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
    $gdiQueueCreated = $true
    $gdiQueue = Get-Printer -Name $gdiQueueName -ErrorAction Stop
    Write-Result ('Diagnostic GDI queue (EMF): ' + ($gdiQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))
    if ($gdiQueue.Datatype -notlike 'NT EMF*') {
        throw "GDI diagnostic queue did not retain an EMF datatype: $($gdiQueue.Datatype)"
    }

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    $uiEvidence = Join-Path $EvidenceDirectory 'Native-Windows-UI'
    New-Item -ItemType Directory -Force -Path $uiEvidence | Out-Null
    & $verifier -QueueName $queueName -OutputDirectory $uiEvidence -DriverName $driverName
    $uiPassed = $true
    Write-Result "RESULT: PASS — $Variant displayed all four native HOSACO property pages."

    $gdiCapture = Join-Path $EvidenceDirectory 'Hybrid-GDI.prn'
    try {
        & $SmokePath --gdi-pdl-smoke $gdiQueueName $portName
        if ($LASTEXITCODE -ne 0) { throw "GDI PDL smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination $gdiCapture -Force
            Write-Result ("GDI PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $gdiPassed = $true
        Write-Result 'GDI vector PDL test: PASS.'
    } catch {
        Write-Result ('GDI vector PDL test: FAIL — ' + $_.Exception.Message)
    }

    try {
        if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
        & $SmokePath --pathgeometry-property-smoke $queueName $portName
        if ($LASTEXITCODE -ne 0) { throw "XPS PathGeometry smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination (Join-Path $EvidenceDirectory 'Hybrid-XPS.prn') -Force
            Write-Result ("XPS PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $xpsPassed = $true
        Write-Result 'XPS filter-pipeline test: PASS.'
    } catch {
        Write-Result ('XPS filter-pipeline test: FAIL — ' + $_.Exception.Message)
    }

    if ($uiPassed -and $gdiPassed -and $xpsPassed) {
        Write-Result "RESULT: PASS — $Variant displayed all four native pages; GDI HP-GL PDL and XPS PathGeometry PDL both passed."
    } else {
        Write-Result "RESULT: PARTIAL — Variant=$Variant; UI=$uiPassed; GDI_HPGL_PDL=$gdiPassed; XPS_PathGeometry_PDL=$xpsPassed."
    }
} catch {
    Write-Result ('RESULT: FAIL — ' + $_.Exception.ToString())
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $start = (Get-Date).AddMinutes(-10)
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName=$logName; StartTime=$start } -ErrorAction Stop |
                Sort-Object TimeCreated -Descending | Select-Object -First 40)
            foreach ($event in $events) {
                Write-Result ("EVENT [$logName] id=$($event.Id) time=$($event.TimeCreated.ToString('o')) message=$($event.Message)")
                if ($event.Id -in @(215,348,808)) { Write-Result ("EVENT XML: " + $event.ToXml()) }
            }
        } catch { Write-Result ("Event query for $($logName): " + $_.Exception.Message) }
    }
} finally {
    if ($gdiQueueCreated) { try { Remove-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue } catch {} }
    if ($queueCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($portCreated) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
    if ($driverRegistered) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    if ($publishedInf) {
        try { & "$env:WINDIR\System32\pnputil.exe" /delete-driver ([System.IO.Path]::GetFileName($publishedInf)) /uninstall /force | Out-String | ForEach-Object { Write-Result ([string]$_) } } catch {}
    }
}
; Value=$modelInfMapping; Description='model and unique hardware ID' },
        @{ Pattern='(?im)^DriverFile\s*=\s*mxdwdrv\.dll\s*$'; Value='DriverFile=unidrv.dll'; Description='Unidrv driver-file binding' },
        @{ Pattern='(?im)^DataFile\s*=\s*HOSACO-HC630-V3\.gpd\s*$'; Value=('DataFile=' + $newGpdName); Description='GPD data file reference' }
    )) {
        $matches = [regex]::Matches($infText, $replacement.Pattern)
        if ($matches.Count -ne 1) { throw "$($replacement.Description) expected exactly one INF match, found $($matches.Count)." }
        $infText = [regex]::Replace($infText, $replacement.Pattern, $replacement.Value, 1)
    }
    $gpdReferences = [regex]::Matches($infText, [regex]::Escape($oldGpdName)).Count
    # DataFile is already renamed above, leaving the two source references in
    # the copy-file and source-disk sections to be renamed here.
    if ($gpdReferences -ne 2) { throw "Expected two remaining source GPD references in INF copy lists, found $gpdReferences." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    $removeXpsCore = $Variant -in @('MsxpsOnly','NoXpsGlue')
    $unidrvGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $xpsGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    $coreSectionsLine = if ($removeXpsCore) {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"'
    } else {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"'
    }
    $coreDependenciesLine = if ($removeXpsCore) {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    } else {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}, {D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    }
    foreach ($entry in @(
        @{ Pattern='(?im)^CoreDriverSections\s*=.*$'; Value=$coreSectionsLine; Name='CoreDriverSections' },
        @{ Pattern='(?im)^CoreDriverDependencies\s*=.*$'; Value=$coreDependenciesLine; Name='CoreDriverDependencies' }
    )) {
        $found = [regex]::Matches($infText, $entry.Pattern)
        if ($found.Count -ne 1) { throw "Expected one $($entry.Name) line, found $($found.Count)." }
        $infText = $infText.Remove($found[0].Index, $found[0].Length).Insert($found[0].Index, $entry.Value)
    }
    $driverFile = [regex]::Match($infText, '(?im)^DriverFile\s*=\s*([^\r\n]+)').Groups[1].Value.Trim()
    $packageAware = $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains($unidrvGuid) -and
        ($removeXpsCore -or $infText.Contains($xpsGuid))

    $xpsFilterIncluded = $infText.Contains('HOSACOFilter.dll') -and $infText.Contains('HOSACO-HC630-pipelineconfig.xml')
    $oemUiIncluded = $infText.Contains('HOSACOUI.dll') -and $infText.Contains('DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll')
    if ($driverFile -ine 'unidrv.dll' -or -not $packageAware -or -not $xpsFilterIncluded -or -not $oemUiIncluded) {
        throw "INF contract failed: Variant=$Variant; DriverFile=$driverFile; packageAware=$packageAware; XPSCoreRemoved=$removeXpsCore; MSxpsInclude=$hasMsxpsInclude; xpsFilter=$xpsFilterIncluded; OEMUI=$oemUiIncluded."
    }
    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $package $newInfName
    Set-Content -LiteralPath $infPath -Value $infText -Encoding ASCII -NoNewline
    Write-Result "INF/GPD variant: $Variant; DriverFile=$driverFile; package-aware=$packageAware; XPS core removed=$removeXpsCore; MSxpsinc included=$hasMsxpsInclude; HOSACOFilter pipeline included=$xpsFilterIncluded; OEM UI dependency included=$oemUiIncluded."
    Copy-Item -LiteralPath $infPath -Destination $EvidenceDirectory -Force
    Copy-Item -LiteralPath (Join-Path $package $newGpdName) -Destination $EvidenceDirectory -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }
    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for hybrid package: $LASTEXITCODE" }
    $catalog = Join-Path $package $newCatName
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for hybrid package: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination $EvidenceDirectory -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stageOutput = @(& $pnputil /add-driver $infPath /install 2>&1)
    $stageExit = $LASTEXITCODE
    foreach ($line in $stageOutput) { Write-Result ('PnPUtil: ' + [string]$line) }
    if ($stageExit -notin @(0,3010)) { throw "pnputil staging failed with exit code $stageExit." }
    $publishedName = $null
    foreach ($line in $stageOutput) {
        $trim = ([string]$line).Trim()
        if ($trim.StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)) {
            $publishedName = $trim.Substring('Published Name:'.Length).Trim()
            break
        }
    }
    if (-not $publishedName -or $publishedName -notmatch '^oem[0-9]+[.]inf$') {
        throw 'PnPUtil did not return a valid published oem*.inf name.'
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedName
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) { throw "Published INF missing: $publishedInf" }
    $sourceHash = (Get-FileHash -LiteralPath $infPath -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) { throw 'Published hybrid INF hash does not match the staged source INF.' }
    Write-Result "Published INF verified: $publishedInf; SHA256=$publishedHash"

    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $driverRegistered = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $actualDriverPath = if ($driver.DriverPath) { [string]$driver.DriverPath } else { [string]$driver.Path }
    $actualDriverFile = [System.IO.Path]::GetFileName($actualDriverPath)
    Write-Result ('Registered driver details: ' + ($driver | Format-List Name,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String))
    if ($actualDriverFile -ine 'unidrv.dll') {
        throw "Hybrid registration did not bind to UNIDRV.DLL; actual DriverPath=$($driver.DriverPath)"
    }
    if (-not $driver.IsPackageAware) { throw 'Hybrid driver registration did not preserve package-aware status.' }

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $portCreated = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $queueCreated = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Diagnostic XPS queue (RAW): ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    # GDI PrintDocument needs the Windows EMF datatype. Sending EMF to the
    # RAW diagnostic queue caused StandardPrintController StartDoc to fail
    # with ERROR_INVALID_HANDLE before the driver's GDI renderer was entered.
    if (Get-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue) {
        throw "GDI diagnostic queue already exists: $gdiQueueName"
    }
    Add-Printer -Name $gdiQueueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
    $gdiQueueCreated = $true
    $gdiQueue = Get-Printer -Name $gdiQueueName -ErrorAction Stop
    Write-Result ('Diagnostic GDI queue (EMF): ' + ($gdiQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))
    if ($gdiQueue.Datatype -notlike 'NT EMF*') {
        throw "GDI diagnostic queue did not retain an EMF datatype: $($gdiQueue.Datatype)"
    }

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    $uiEvidence = Join-Path $EvidenceDirectory 'Native-Windows-UI'
    New-Item -ItemType Directory -Force -Path $uiEvidence | Out-Null
    & $verifier -QueueName $queueName -OutputDirectory $uiEvidence -DriverName $driverName
    $uiPassed = $true
    Write-Result "RESULT: PASS — $Variant displayed all four native HOSACO property pages."

    $gdiCapture = Join-Path $EvidenceDirectory 'Hybrid-GDI.prn'
    try {
        & $SmokePath --gdi-pdl-smoke $gdiQueueName $portName
        if ($LASTEXITCODE -ne 0) { throw "GDI PDL smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination $gdiCapture -Force
            Write-Result ("GDI PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $gdiPassed = $true
        Write-Result 'GDI vector PDL test: PASS.'
    } catch {
        Write-Result ('GDI vector PDL test: FAIL — ' + $_.Exception.Message)
    }

    try {
        if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
        & $SmokePath --pathgeometry-property-smoke $queueName $portName
        if ($LASTEXITCODE -ne 0) { throw "XPS PathGeometry smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination (Join-Path $EvidenceDirectory 'Hybrid-XPS.prn') -Force
            Write-Result ("XPS PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $xpsPassed = $true
        Write-Result 'XPS filter-pipeline test: PASS.'
    } catch {
        Write-Result ('XPS filter-pipeline test: FAIL — ' + $_.Exception.Message)
    }

    if ($uiPassed -and $gdiPassed -and $xpsPassed) {
        Write-Result "RESULT: PASS — $Variant displayed all four native pages; GDI HP-GL PDL and XPS PathGeometry PDL both passed."
    } else {
        Write-Result "RESULT: PARTIAL — Variant=$Variant; UI=$uiPassed; GDI_HPGL_PDL=$gdiPassed; XPS_PathGeometry_PDL=$xpsPassed."
    }
} catch {
    Write-Result ('RESULT: FAIL — ' + $_.Exception.ToString())
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $start = (Get-Date).AddMinutes(-10)
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName=$logName; StartTime=$start } -ErrorAction Stop |
                Sort-Object TimeCreated -Descending | Select-Object -First 40)
            foreach ($event in $events) {
                Write-Result ("EVENT [$logName] id=$($event.Id) time=$($event.TimeCreated.ToString('o')) message=$($event.Message)")
                if ($event.Id -in @(215,348,808)) { Write-Result ("EVENT XML: " + $event.ToXml()) }
            }
        } catch { Write-Result ("Event query for $($logName): " + $_.Exception.Message) }
    }
} finally {
    if ($gdiQueueCreated) { try { Remove-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue } catch {} }
    if ($queueCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($portCreated) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
    if ($driverRegistered) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    if ($publishedInf) {
        try { & "$env:WINDIR\System32\pnputil.exe" /delete-driver ([System.IO.Path]::GetFileName($publishedInf)) /uninstall /force | Out-String | ForEach-Object { Write-Result ([string]$_) } } catch {}
    }
}
)
        if ($headerMatches.Count -ne 1) {
            throw "Standard Unidrv mapping expected exactly one HOSACO_V3_INSTALL section, found $($headerMatches.Count)."
        }
        $infText = $infText.Remove($headerMatches[0].Index, $headerMatches[0].Length).Insert($headerMatches[0].Index, $standardInstallHeader)
        if (-not $infText.Contains($standardInstallHeader) -or $infText.Contains($legacyInstallHeader)) {
            throw 'Standard Unidrv model-to-GPD install-section mapping was not applied.'
        }
    }
    $removeXpsCore = $Variant -in @('MsxpsOnly','NoXpsGlue')
    $unidrvGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $xpsGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    $coreSectionsLine = if ($removeXpsCore) {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"'
    } else {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"'
    }
    $coreDependenciesLine = if ($removeXpsCore) {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    } else {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}, {D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    }
    foreach ($entry in @(
        @{ Pattern='(?im)^CoreDriverSections\s*=.*$'; Value=$coreSectionsLine; Name='CoreDriverSections' },
        @{ Pattern='(?im)^CoreDriverDependencies\s*=.*$'; Value=$coreDependenciesLine; Name='CoreDriverDependencies' }
    )) {
        $found = [regex]::Matches($infText, $entry.Pattern)
        if ($found.Count -ne 1) { throw "Expected one $($entry.Name) line, found $($found.Count)." }
        $infText = $infText.Remove($found[0].Index, $found[0].Length).Insert($found[0].Index, $entry.Value)
    }
    $driverFile = [regex]::Match($infText, '(?im)^DriverFile\s*=\s*([^\r\n]+)').Groups[1].Value.Trim()
    $packageAware = $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains($unidrvGuid) -and
        ($removeXpsCore -or $infText.Contains($xpsGuid))

    $xpsFilterIncluded = $infText.Contains('HOSACOFilter.dll') -and $infText.Contains('HOSACO-HC630-pipelineconfig.xml')
    $oemUiIncluded = $infText.Contains('HOSACOUI.dll') -and $infText.Contains('DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll')
    if ($driverFile -ine 'unidrv.dll' -or -not $packageAware -or -not $xpsFilterIncluded -or -not $oemUiIncluded) {
        throw "INF contract failed: Variant=$Variant; DriverFile=$driverFile; packageAware=$packageAware; XPSCoreRemoved=$removeXpsCore; MSxpsInclude=$hasMsxpsInclude; xpsFilter=$xpsFilterIncluded; OEMUI=$oemUiIncluded."
    }
    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $package $newInfName
    Set-Content -LiteralPath $infPath -Value $infText -Encoding ASCII -NoNewline
    Write-Result "INF/GPD variant: $Variant; DriverFile=$driverFile; package-aware=$packageAware; XPS core removed=$removeXpsCore; MSxpsinc included=$hasMsxpsInclude; HOSACOFilter pipeline included=$xpsFilterIncluded; OEM UI dependency included=$oemUiIncluded."
    Copy-Item -LiteralPath $infPath -Destination $EvidenceDirectory -Force
    Copy-Item -LiteralPath (Join-Path $package $newGpdName) -Destination $EvidenceDirectory -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }
    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for hybrid package: $LASTEXITCODE" }
    $catalog = Join-Path $package $newCatName
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for hybrid package: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination $EvidenceDirectory -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stageOutput = @(& $pnputil /add-driver $infPath /install 2>&1)
    $stageExit = $LASTEXITCODE
    foreach ($line in $stageOutput) { Write-Result ('PnPUtil: ' + [string]$line) }
    if ($stageExit -notin @(0,3010)) { throw "pnputil staging failed with exit code $stageExit." }
    $publishedName = $null
    foreach ($line in $stageOutput) {
        $trim = ([string]$line).Trim()
        if ($trim.StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)) {
            $publishedName = $trim.Substring('Published Name:'.Length).Trim()
            break
        }
    }
    if (-not $publishedName -or $publishedName -notmatch '^oem[0-9]+[.]inf$') {
        throw 'PnPUtil did not return a valid published oem*.inf name.'
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedName
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) { throw "Published INF missing: $publishedInf" }
    $sourceHash = (Get-FileHash -LiteralPath $infPath -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) { throw 'Published hybrid INF hash does not match the staged source INF.' }
    Write-Result "Published INF verified: $publishedInf; SHA256=$publishedHash"

    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $driverRegistered = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $actualDriverPath = if ($driver.DriverPath) { [string]$driver.DriverPath } else { [string]$driver.Path }
    $actualDriverFile = [System.IO.Path]::GetFileName($actualDriverPath)
    Write-Result ('Registered driver details: ' + ($driver | Format-List Name,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String))
    if ($actualDriverFile -ine 'unidrv.dll') {
        throw "Hybrid registration did not bind to UNIDRV.DLL; actual DriverPath=$($driver.DriverPath)"
    }
    if (-not $driver.IsPackageAware) { throw 'Hybrid driver registration did not preserve package-aware status.' }

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $portCreated = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $queueCreated = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Diagnostic XPS queue (RAW): ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    # GDI PrintDocument needs the Windows EMF datatype. Sending EMF to the
    # RAW diagnostic queue caused StandardPrintController StartDoc to fail
    # with ERROR_INVALID_HANDLE before the driver's GDI renderer was entered.
    if (Get-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue) {
        throw "GDI diagnostic queue already exists: $gdiQueueName"
    }
    Add-Printer -Name $gdiQueueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
    $gdiQueueCreated = $true
    $gdiQueue = Get-Printer -Name $gdiQueueName -ErrorAction Stop
    Write-Result ('Diagnostic GDI queue (EMF): ' + ($gdiQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))
    if ($gdiQueue.Datatype -notlike 'NT EMF*') {
        throw "GDI diagnostic queue did not retain an EMF datatype: $($gdiQueue.Datatype)"
    }

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    $uiEvidence = Join-Path $EvidenceDirectory 'Native-Windows-UI'
    New-Item -ItemType Directory -Force -Path $uiEvidence | Out-Null
    & $verifier -QueueName $queueName -OutputDirectory $uiEvidence -DriverName $driverName
    $uiPassed = $true
    Write-Result "RESULT: PASS — $Variant displayed all four native HOSACO property pages."

    $gdiCapture = Join-Path $EvidenceDirectory 'Hybrid-GDI.prn'
    try {
        & $SmokePath --gdi-pdl-smoke $gdiQueueName $portName
        if ($LASTEXITCODE -ne 0) { throw "GDI PDL smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination $gdiCapture -Force
            Write-Result ("GDI PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $gdiPassed = $true
        Write-Result 'GDI vector PDL test: PASS.'
    } catch {
        Write-Result ('GDI vector PDL test: FAIL — ' + $_.Exception.Message)
    }

    try {
        if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
        & $SmokePath --pathgeometry-property-smoke $queueName $portName
        if ($LASTEXITCODE -ne 0) { throw "XPS PathGeometry smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination (Join-Path $EvidenceDirectory 'Hybrid-XPS.prn') -Force
            Write-Result ("XPS PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $xpsPassed = $true
        Write-Result 'XPS filter-pipeline test: PASS.'
    } catch {
        Write-Result ('XPS filter-pipeline test: FAIL — ' + $_.Exception.Message)
    }

    if ($uiPassed -and $gdiPassed -and $xpsPassed) {
        Write-Result "RESULT: PASS — $Variant displayed all four native pages; GDI HP-GL PDL and XPS PathGeometry PDL both passed."
    } else {
        Write-Result "RESULT: PARTIAL — Variant=$Variant; UI=$uiPassed; GDI_HPGL_PDL=$gdiPassed; XPS_PathGeometry_PDL=$xpsPassed."
    }
} catch {
    Write-Result ('RESULT: FAIL — ' + $_.Exception.ToString())
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $start = (Get-Date).AddMinutes(-10)
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName=$logName; StartTime=$start } -ErrorAction Stop |
                Sort-Object TimeCreated -Descending | Select-Object -First 40)
            foreach ($event in $events) {
                Write-Result ("EVENT [$logName] id=$($event.Id) time=$($event.TimeCreated.ToString('o')) message=$($event.Message)")
                if ($event.Id -in @(215,348,808)) { Write-Result ("EVENT XML: " + $event.ToXml()) }
            }
        } catch { Write-Result ("Event query for $($logName): " + $_.Exception.Message) }
    }
} finally {
    if ($gdiQueueCreated) { try { Remove-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue } catch {} }
    if ($queueCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($portCreated) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
    if ($driverRegistered) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    if ($publishedInf) {
        try { & "$env:WINDIR\System32\pnputil.exe" /delete-driver ([System.IO.Path]::GetFileName($publishedInf)) /uninstall /force | Out-String | ForEach-Object { Write-Result ([string]$_) } } catch {}
    }
}
; Value=$modelInfMapping; Description='model and unique hardware ID' },
        @{ Pattern='(?im)^DriverFile\s*=\s*mxdwdrv\.dll\s*$'; Value='DriverFile=unidrv.dll'; Description='Unidrv driver-file binding' },
        @{ Pattern='(?im)^DataFile\s*=\s*HOSACO-HC630-V3\.gpd\s*$'; Value=('DataFile=' + $newGpdName); Description='GPD data file reference' }
    )) {
        $matches = [regex]::Matches($infText, $replacement.Pattern)
        if ($matches.Count -ne 1) { throw "$($replacement.Description) expected exactly one INF match, found $($matches.Count)." }
        $infText = [regex]::Replace($infText, $replacement.Pattern, $replacement.Value, 1)
    }
    $gpdReferences = [regex]::Matches($infText, [regex]::Escape($oldGpdName)).Count
    # DataFile is already renamed above, leaving the two source references in
    # the copy-file and source-disk sections to be renamed here.
    if ($gpdReferences -ne 2) { throw "Expected two remaining source GPD references in INF copy lists, found $gpdReferences." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    $removeXpsCore = $Variant -in @('MsxpsOnly','NoXpsGlue')
    $unidrvGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    $xpsGuid = '{D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    $coreSectionsLine = if ($removeXpsCore) {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA"'
    } else {
        'CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"'
    }
    $coreDependenciesLine = if ($removeXpsCore) {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}'
    } else {
        'CoreDriverDependencies={D20EA372-DD35-4950-9ED8-A6335AFE79F0}, {D20EA372-DD35-4950-9ED8-A6335AFE79F5}'
    }
    foreach ($entry in @(
        @{ Pattern='(?im)^CoreDriverSections\s*=.*$'; Value=$coreSectionsLine; Name='CoreDriverSections' },
        @{ Pattern='(?im)^CoreDriverDependencies\s*=.*$'; Value=$coreDependenciesLine; Name='CoreDriverDependencies' }
    )) {
        $found = [regex]::Matches($infText, $entry.Pattern)
        if ($found.Count -ne 1) { throw "Expected one $($entry.Name) line, found $($found.Count)." }
        $infText = $infText.Remove($found[0].Index, $found[0].Length).Insert($found[0].Index, $entry.Value)
    }
    $driverFile = [regex]::Match($infText, '(?im)^DriverFile\s*=\s*([^\r\n]+)').Groups[1].Value.Trim()
    $packageAware = $infText.Contains('PackageAware=TRUE') -and
        $infText.Contains($unidrvGuid) -and
        ($removeXpsCore -or $infText.Contains($xpsGuid))

    $xpsFilterIncluded = $infText.Contains('HOSACOFilter.dll') -and $infText.Contains('HOSACO-HC630-pipelineconfig.xml')
    $oemUiIncluded = $infText.Contains('HOSACOUI.dll') -and $infText.Contains('DependentFiles=HOSACO-HC630-V3.ini,HOSACOUI.dll')
    if ($driverFile -ine 'unidrv.dll' -or -not $packageAware -or -not $xpsFilterIncluded -or -not $oemUiIncluded) {
        throw "INF contract failed: Variant=$Variant; DriverFile=$driverFile; packageAware=$packageAware; XPSCoreRemoved=$removeXpsCore; MSxpsInclude=$hasMsxpsInclude; xpsFilter=$xpsFilterIncluded; OEMUI=$oemUiIncluded."
    }
    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $package $newInfName
    Set-Content -LiteralPath $infPath -Value $infText -Encoding ASCII -NoNewline
    Write-Result "INF/GPD variant: $Variant; DriverFile=$driverFile; package-aware=$packageAware; XPS core removed=$removeXpsCore; MSxpsinc included=$hasMsxpsInclude; HOSACOFilter pipeline included=$xpsFilterIncluded; OEM UI dependency included=$oemUiIncluded."
    Copy-Item -LiteralPath $infPath -Destination $EvidenceDirectory -Force
    Copy-Item -LiteralPath (Join-Path $package $newGpdName) -Destination $EvidenceDirectory -Force

    $inf2cat = Get-ChildItem -LiteralPath '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signtool = Get-ChildItem -LiteralPath '.\packages' -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat -or -not $signtool) { throw 'WDK Inf2Cat.exe or x64 signtool.exe is unavailable.' }
    $targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
    & $inf2cat.FullName "/driver:$package" "/os:$targets"
    if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for hybrid package: $LASTEXITCODE" }
    $catalog = Join-Path $package $newCatName
    & $signtool.FullName sign /fd SHA256 /sha1 $CertificateThumbprint $catalog
    if ($LASTEXITCODE -ne 0) { throw "SignTool failed for hybrid package: $LASTEXITCODE" }
    Copy-Item -LiteralPath $catalog -Destination $EvidenceDirectory -Force

    $certificate = Join-Path $SourcePackage 'HOSACO-HC630-TestSigning.cer'
    if (Test-Path -LiteralPath $certificate) {
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\Root' -ErrorAction Stop | Out-Null
        Import-Certificate -FilePath $certificate -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' -ErrorAction Stop | Out-Null
    }

    $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
    $stageOutput = @(& $pnputil /add-driver $infPath /install 2>&1)
    $stageExit = $LASTEXITCODE
    foreach ($line in $stageOutput) { Write-Result ('PnPUtil: ' + [string]$line) }
    if ($stageExit -notin @(0,3010)) { throw "pnputil staging failed with exit code $stageExit." }
    $publishedName = $null
    foreach ($line in $stageOutput) {
        $trim = ([string]$line).Trim()
        if ($trim.StartsWith('Published Name:', [StringComparison]::OrdinalIgnoreCase)) {
            $publishedName = $trim.Substring('Published Name:'.Length).Trim()
            break
        }
    }
    if (-not $publishedName -or $publishedName -notmatch '^oem[0-9]+[.]inf$') {
        throw 'PnPUtil did not return a valid published oem*.inf name.'
    }
    $publishedInf = Join-Path (Join-Path $env:WINDIR 'INF') $publishedName
    if (-not (Test-Path -LiteralPath $publishedInf -PathType Leaf)) { throw "Published INF missing: $publishedInf" }
    $sourceHash = (Get-FileHash -LiteralPath $infPath -Algorithm SHA256).Hash
    $publishedHash = (Get-FileHash -LiteralPath $publishedInf -Algorithm SHA256).Hash
    if ($sourceHash -ne $publishedHash) { throw 'Published hybrid INF hash does not match the staged source INF.' }
    Write-Result "Published INF verified: $publishedInf; SHA256=$publishedHash"

    Add-PrinterDriver -Name $driverName -InfPath $publishedInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
    $driverRegistered = $true
    $driver = Get-PrinterDriver -Name $driverName -ErrorAction Stop
    $actualDriverPath = if ($driver.DriverPath) { [string]$driver.DriverPath } else { [string]$driver.Path }
    $actualDriverFile = [System.IO.Path]::GetFileName($actualDriverPath)
    Write-Result ('Registered driver details: ' + ($driver | Format-List Name,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String))
    if ($actualDriverFile -ine 'unidrv.dll') {
        throw "Hybrid registration did not bind to UNIDRV.DLL; actual DriverPath=$($driver.DriverPath)"
    }
    if (-not $driver.IsPackageAware) { throw 'Hybrid driver registration did not preserve package-aware status.' }

    if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
    Add-PrinterPort -Name $portName -ErrorAction Stop
    $portCreated = $true
    Add-Printer -Name $queueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
    $queueCreated = $true
    $queue = Get-Printer -Name $queueName -ErrorAction Stop
    Write-Result ('Diagnostic XPS queue (RAW): ' + ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))

    # GDI PrintDocument needs the Windows EMF datatype. Sending EMF to the
    # RAW diagnostic queue caused StandardPrintController StartDoc to fail
    # with ERROR_INVALID_HANDLE before the driver's GDI renderer was entered.
    if (Get-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue) {
        throw "GDI diagnostic queue already exists: $gdiQueueName"
    }
    Add-Printer -Name $gdiQueueName -DriverName $driverName -PortName $portName -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
    $gdiQueueCreated = $true
    $gdiQueue = Get-Printer -Name $gdiQueueName -ErrorAction Stop
    Write-Result ('Diagnostic GDI queue (EMF): ' + ($gdiQueue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String))
    if ($gdiQueue.Datatype -notlike 'NT EMF*') {
        throw "GDI diagnostic queue did not retain an EMF datatype: $($gdiQueue.Datatype)"
    }

    $verifier = Join-Path $PSScriptRoot 'Verify-PrinterProperties.ps1'
    $uiEvidence = Join-Path $EvidenceDirectory 'Native-Windows-UI'
    New-Item -ItemType Directory -Force -Path $uiEvidence | Out-Null
    & $verifier -QueueName $queueName -OutputDirectory $uiEvidence -DriverName $driverName
    $uiPassed = $true
    Write-Result "RESULT: PASS — $Variant displayed all four native HOSACO property pages."

    $gdiCapture = Join-Path $EvidenceDirectory 'Hybrid-GDI.prn'
    try {
        & $SmokePath --gdi-pdl-smoke $gdiQueueName $portName
        if ($LASTEXITCODE -ne 0) { throw "GDI PDL smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination $gdiCapture -Force
            Write-Result ("GDI PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $gdiPassed = $true
        Write-Result 'GDI vector PDL test: PASS.'
    } catch {
        Write-Result ('GDI vector PDL test: FAIL — ' + $_.Exception.Message)
    }

    try {
        if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force }
        & $SmokePath --pathgeometry-property-smoke $queueName $portName
        if ($LASTEXITCODE -ne 0) { throw "XPS PathGeometry smoke exited $LASTEXITCODE." }
        if (Test-Path -LiteralPath $capture) {
            Copy-Item -LiteralPath $capture -Destination (Join-Path $EvidenceDirectory 'Hybrid-XPS.prn') -Force
            Write-Result ("XPS PDL capture bytes=" + (Get-Item -LiteralPath $capture).Length)
        }
        $xpsPassed = $true
        Write-Result 'XPS filter-pipeline test: PASS.'
    } catch {
        Write-Result ('XPS filter-pipeline test: FAIL — ' + $_.Exception.Message)
    }

    if ($uiPassed -and $gdiPassed -and $xpsPassed) {
        Write-Result "RESULT: PASS — $Variant displayed all four native pages; GDI HP-GL PDL and XPS PathGeometry PDL both passed."
    } else {
        Write-Result "RESULT: PARTIAL — Variant=$Variant; UI=$uiPassed; GDI_HPGL_PDL=$gdiPassed; XPS_PathGeometry_PDL=$xpsPassed."
    }
} catch {
    Write-Result ('RESULT: FAIL — ' + $_.Exception.ToString())
    Write-Result ('Failure record: ' + ($_ | Format-List * -Force | Out-String))
    $start = (Get-Date).AddMinutes(-10)
    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try {
            $events = @(Get-WinEvent -FilterHashtable @{ LogName=$logName; StartTime=$start } -ErrorAction Stop |
                Sort-Object TimeCreated -Descending | Select-Object -First 40)
            foreach ($event in $events) {
                Write-Result ("EVENT [$logName] id=$($event.Id) time=$($event.TimeCreated.ToString('o')) message=$($event.Message)")
                if ($event.Id -in @(215,348,808)) { Write-Result ("EVENT XML: " + $event.ToXml()) }
            }
        } catch { Write-Result ("Event query for $($logName): " + $_.Exception.Message) }
    }
} finally {
    if ($gdiQueueCreated) { try { Remove-Printer -Name $gdiQueueName -ErrorAction SilentlyContinue } catch {} }
    if ($queueCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
    if ($portCreated) { try { Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue } catch {} }
    try { if (Test-Path -LiteralPath $capture) { Remove-Item -LiteralPath $capture -Force } } catch {}
    if ($driverRegistered) { try { Remove-PrinterDriver -Name $driverName -ErrorAction SilentlyContinue } catch {} }
    if ($publishedInf) {
        try { & "$env:WINDIR\System32\pnputil.exe" /delete-driver ([System.IO.Path]::GetFileName($publishedInf)) /uninstall /force | Out-String | ForEach-Object { Write-Result ([string]$_) } } catch {}
    }
}
