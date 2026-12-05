[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$SourcePackage,
    [Parameter(Mandatory = $true)][string]$SmokePath,
    [Parameter(Mandatory = $true)][string]$EvidenceDirectory,
    [string]$PackagesDirectory = '.\packages',
    [string]$CertificateThumbprint = $env:CERT_THUMBPRINT
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ReportPath = Join-Path $EvidenceDirectory 'GDI-AB-report.txt'
New-Item -ItemType Directory -Force -Path $EvidenceDirectory | Out-Null
Set-Content -LiteralPath $ReportPath -Value "HOSACO V3 XPSDrv GDI A/B diagnostics" -Encoding UTF8

function Add-Report {
    param([Parameter(Mandatory = $true)][string]$Text)
    Add-Content -LiteralPath $ReportPath -Value $Text -Encoding UTF8
}

function Replace-OneMatch {
    param([string]$Text,[string]$Pattern,[string]$Replacement,[string]$Description)
    $count = [regex]::Matches($Text, $Pattern).Count
    if ($count -ne 1) { throw "$Description expected exactly one match, found $count." }
    return [regex]::Replace($Text, $Pattern, $Replacement, 1)
}

function New-AbPackage {
    param(
        [string]$Tag,[string]$ModelName,[string]$HardwareId,
        [bool]$DisableOemUi,[bool]$UseLegacyGeometry,
        [string]$Inf2CatPath,[string]$SignToolPath
    )
    $destination = Join-Path (Join-Path $PWD 'artifacts') ("HOSACO-V3-XPSDrv-AB-" + $Tag)
    if (Test-Path -LiteralPath $destination) { Remove-Item -LiteralPath $destination -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $destination | Out-Null
    Get-ChildItem -LiteralPath $SourcePackage -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $destination -Recurse -Force
    }

    $oldGpdName = 'HOSACO-HC630-V3.gpd'
    $newGpdName = "HOSACO-HC630-V3-$Tag.gpd"
    $gpdPath = Join-Path $destination $oldGpdName
    if (-not (Test-Path -LiteralPath $gpdPath)) { throw "Source GPD is missing: $gpdPath" }
    $gpdText = [System.IO.File]::ReadAllText($gpdPath)

    if ($UseLegacyGeometry) {
        $legacyReplacements = @(
            @{ Pattern = '(?im)^\s*\*MaxSize\s*:\s*PAIR\(29764,\s*235276\)\s*$'; Value = '*MaxSize: PAIR(28819, 235276)'; Label = 'CUSTOMSIZE MaxSize' },
            @{ Pattern = '(?im)^\s*\*CustPrintableOriginX\s*:\s*%d\{0\}\s*$'; Value = '*CustPrintableOriginX: %d{473}'; Label = 'CUSTOMSIZE printable origin X' },
            @{ Pattern = '(?im)^\s*\*CustPrintableOriginY\s*:\s*%d\{0\}\s*$'; Value = '*CustPrintableOriginY: %d{473}'; Label = 'CUSTOMSIZE printable origin Y' },
            @{ Pattern = '(?im)^\s*\*CustPrintableSizeX\s*:\s*%d\{PhysPaperWidth\}\s*$'; Value = '*CustPrintableSizeX: %d{PhysPaperWidth-946}'; Label = 'CUSTOMSIZE printable size X' },
            @{ Pattern = '(?im)^\s*\*CustPrintableSizeY\s*:\s*%d\{PhysPaperLength\}\s*$'; Value = '*CustPrintableSizeY: %d{PhysPaperLength-946}'; Label = 'CUSTOMSIZE printable size Y' }
        )
        foreach ($replacement in $legacyReplacements) {
            $gpdText = Replace-OneMatch -Text $gpdText -Pattern $replacement.Pattern -Replacement $replacement.Value -Description $replacement.Label
        }
    }

    $gpdText = Replace-OneMatch -Text $gpdText -Pattern '(?im)^\s*\*GPDFileName\s*:\s*"HOSACO-HC630-V3\.gpd"\s*$' -Replacement ('*GPDFileName: "' + $newGpdName + '"') -Description 'GPD identity'
    $gpdText = Replace-OneMatch -Text $gpdText -Pattern '(?im)^\s*\*ModelName\s*:\s*"HOSACO HC-630 Independent V1\.2"\s*$' -Replacement ('*ModelName: "' + $ModelName + '"') -Description 'GPD model name'
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $newCatName = "HOSACO-HC630-V3-$Tag.cat"

    $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^CatalogFile\s*=\s*HOSACO-HC630-V3\.cat\s*$' -Replacement ('CatalogFile=' + $newCatName) -Description 'INF catalog reference'
    $modelPattern = '(?im)^"HOSACO HC-630 Independent V1\.2"=HOSACO_V3_INSTALL,ROOT\\HOSACO_HC630_INDEPENDENT_V1_2\s*$'
    $infText = Replace-OneMatch -Text $infText -Pattern $modelPattern -Replacement ('"' + $ModelName + '"=HOSACO_V3_INSTALL,' + $HardwareId) -Description 'INF model and hardware ID'
    $gpdReferenceCount = ([regex]::Matches($infText, [regex]::Escape($oldGpdName))).Count
    if ($gpdReferenceCount -ne 3) { throw "INF expected three GPD filename references, found $gpdReferenceCount." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^DriverVer\s*=[^\r\n]*(?=\r?\n|$)' -Replacement 'DriverVer=12/04/2026,1.2.1.0' -Description 'INF DriverVer'

    $oemUiDllName = $null
    if ($DisableOemUi) {
        $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*HOSACOUI\.dll\s*\r?\n?' -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|HOSACOUI\.dll(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini','HOSACOUI.dll')) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Use a unique OEM module filename for every diagnostic clone. The
        # spooler can retain a loaded OEM UI DLL by basename during upgrades;
        # this isolates the current build instead of silently reusing an old
        # HOSACOUI.dll loaded by a previous queue.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        $sourceOemUi = Join-Path $destination 'HOSACOUI.dll'
        $versionedOemUi = Join-Path $destination $oemUiDllName
        if (-not (Test-Path -LiteralPath $sourceOemUi)) { throw 'OEM-On package is missing the baseline HOSACOUI.dll.' }
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        Remove-Item -LiteralPath $sourceOemUi -Force

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape('HOSACOUI.dll'))).Count
        if ($infReferenceCount -ne 3) { throw "OEM-On INF expected three HOSACOUI.dll references, found $infReferenceCount." }
        $infText = $infText.Replace('HOSACOUI.dll', $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniText = Replace-OneMatch -Text $iniText -Pattern '(?im)^OEMConfigFile1\s*=\s*HOSACOUI\.dll\s*

    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $destination $newInfName
    [System.IO.File]::WriteAllText($infPath, $infText, [System.Text.Encoding]::ASCII)
    $oldCat = Join-Path $destination 'HOSACO-HC630-V3.cat'
    if (Test-Path -LiteralPath $oldCat) { Remove-Item -LiteralPath $oldCat -Force }

    & $Inf2CatPath "/driver:$destination" '/os:10_25H2_X64'
    if ($LASTEXITCODE -ne 0) { throw "$Tag Inf2Cat failed with exit code $LASTEXITCODE." }
    $catPath = Join-Path $destination $newCatName
    if (-not (Test-Path -LiteralPath $catPath)) { throw "$Tag catalog was not created: $catPath" }
    & $SignToolPath sign /fd SHA256 /sha1 $CertificateThumbprint $catPath
    if ($LASTEXITCODE -ne 0) { throw "$Tag catalog signing failed with exit code $LASTEXITCODE." }

    Add-Report ("PACKAGE " + $Tag + ":")
    Get-ChildItem -LiteralPath $destination -File -Recurse | Get-FileHash -Algorithm SHA256 |
        ForEach-Object { Add-Report ("  " + $_.Hash + "  " + $_.Path) }

    return [PSCustomObject]@{
        Tag = $Tag; Directory = $destination; InfPath = $infPath; GpdName = $newGpdName
        ModelName = $ModelName; HardwareId = $HardwareId; OemUiEnabled = (-not $DisableOemUi)
        OemUiDllName = $oemUiDllName
        LegacyGeometry = $UseLegacyGeometry
    }
}

function Invoke-AbProbe {
    param([string]$Tag,[string]$Label,[string[]]$Arguments,[string]$CapturePath)
    if (Test-Path -LiteralPath $CapturePath) { Remove-Item -LiteralPath $CapturePath -Force }
    Add-Report ("PROBE " + $Tag + " / " + $Label)
    $output = @(& $SmokePath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    foreach ($line in $output) { Add-Report ("  " + [string]$line) }
    Add-Report ("  ExitCode=" + $exitCode)
    if (Test-Path -LiteralPath $CapturePath) {
        $bytes = [System.IO.File]::ReadAllBytes($CapturePath)
        $previewCount = [Math]::Min(48, $bytes.Length)
        $hexPreview = if ($previewCount -gt 0) { [Convert]::ToHexString($bytes[0..($previewCount - 1)]) } else { '' }
        $evidencePath = Join-Path $EvidenceDirectory ($Tag + '-' + $Label + '.prn')
        Copy-Item -LiteralPath $CapturePath -Destination $evidencePath -Force
        Add-Report ("  CaptureBytes=" + $bytes.Length + "; SHA256=" + (Get-FileHash -LiteralPath $CapturePath -Algorithm SHA256).Hash + "; Hex=" + $hexPreview + "; Saved=" + $evidencePath)
    } else {
        Add-Report '  Capture file not created.'
    }
    return [PSCustomObject]@{ Tag = $Tag; Probe = $Label; ExitCode = $exitCode; Passed = ($exitCode -eq 0) }
}

function Invoke-AbIsolatedVectorProbe {
    param(
        [string]$VariantTag,
        [string]$DriverName,
        [string]$BaseQueueName,
        [string]$Label,
        [int]$WidthHundredthsInch = 0,
        [int]$HeightHundredthsInch = 0
    )

    # A Local File Port may keep its capture file open after a completed GDI
    # job. Give every vector probe its own queue and unique port path so the
    # next probe never deletes or truncates a file still owned by the spooler.
    $safeLabel = $Label -replace '[^A-Za-z0-9-]', '-'
    $probeQueue = $BaseQueueName + '-' + $safeLabel
    $probePort = Join-Path $env:RUNNER_TEMP ("HOSACO-GDI-AB-" + $VariantTag + '-' + $safeLabel + '.prn')
    $portCreated = $false
    $printerCreated = $false

    try {
        if (Get-Printer -Name $probeQueue -ErrorAction SilentlyContinue) {
            throw "A stale isolated GDI probe queue already exists: $probeQueue"
        }
        if (Get-PrinterPort -Name $probePort -ErrorAction SilentlyContinue) {
            throw "A stale isolated GDI probe port already exists: $probePort"
        }

        Add-PrinterPort -Name $probePort -ErrorAction Stop
        $portCreated = $true
        Add-Printer -Name $probeQueue -DriverName $DriverName -PortName $probePort -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
        $printerCreated = $true

        $queue = Get-Printer -Name $probeQueue -ErrorAction Stop
        if ($queue.DriverName -ne $DriverName -or
            [System.IO.Path]::GetFullPath([string]$queue.PortName) -ine [System.IO.Path]::GetFullPath($probePort) -or
            $queue.PrintProcessor -ne 'WinPrint' -or
            $queue.Datatype -ne 'RAW') {
            throw "Isolated vector probe queue configuration was not preserved: $probeQueue"
        }

        $arguments = @('--gdi-pdl-smoke', $probeQueue, $probePort)
        if ($WidthHundredthsInch -gt 0 -and $HeightHundredthsInch -gt 0) {
            $arguments += @([string]$WidthHundredthsInch, [string]$HeightHundredthsInch)
        }

        return Invoke-AbProbe -Tag $VariantTag -Label $Label -Arguments $arguments -CapturePath $probePort
    }
    catch {
        Add-Report ("PROBE " + $VariantTag + " / " + $Label + " SETUP FAIL: " + $_.Exception.ToString())
        return [PSCustomObject]@{ Tag = $VariantTag; Probe = $Label; ExitCode = 1; Passed = $false }
    }
    finally {
        if ($printerCreated) { try { Remove-Printer -Name $probeQueue -ErrorAction SilentlyContinue } catch {} }
        if ($portCreated) { try { Remove-PrinterPort -Name $probePort -ErrorAction SilentlyContinue } catch {} }
        try { Remove-Item -LiteralPath $probePort -Force -ErrorAction SilentlyContinue } catch {}
    }
}

function Invoke-AbVariant {
    param([Parameter(Mandatory = $true)]$Variant)
    $publishedInf = $null
    $driverRegistered = $false
    $printerCreated = $false
    $portCreated = $false
    $queueName = 'HOSACO-CI-GDI-AB-' + $Variant.Tag
    $capturePath = Join-Path $env:RUNNER_TEMP ('HOSACO-GDI-AB-' + $Variant.Tag + '.prn')
    $startedAt = Get-Date
    try {
        Add-Report ([Environment]::NewLine + "===== BEGIN VARIANT " + $Variant.Tag + " =====")
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -UseLegacyGeometry $Variant.UseLegacyGeometry -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

        $stageOutput = @(& pnputil.exe /add-driver $packageInfo.InfPath 2>&1)
        $stageExit = $LASTEXITCODE
        foreach ($line in $stageOutput) { Add-Report ("  PnPUtil: " + [string]$line) }
        if ($stageExit -ne 0) { throw "$($Variant.Tag) pnputil staging failed with exit code $stageExit." }
        foreach ($line in $stageOutput) {
            if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') { $publishedInf = $Matches[1]; break }
        }
        if (-not $publishedInf) { throw "$($Variant.Tag) staging output did not contain a published oemXX.inf." }

        $storeInf = Join-Path (Join-Path $env:windir 'INF') $publishedInf
        if (-not (Test-Path -LiteralPath $storeInf)) { throw "Published INF not found in Driver Store: $storeInf" }

        Add-PrinterDriver -Name $packageInfo.ModelName -InfPath $storeInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
        $driverRegistered = $true
        $driver = Get-PrinterDriver -Name $packageInfo.ModelName -ErrorAction Stop
        Add-Report '  Registered driver details:'
        Add-Report ($driver | Format-List Name,PrinterEnvironment,MajorVersion,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String)
        if ($driver.MajorVersion -ne 3) { throw "$($Variant.Tag) registered driver is not V3." }
        if ([System.IO.Path]::GetFileName([string]$driver.DataFile) -ne $packageInfo.GpdName) {
            throw "$($Variant.Tag) registered DataFile did not resolve to $($packageInfo.GpdName): $($driver.DataFile)"
        }
        $dependentNames = @($driver.DependentFiles | ForEach-Object { [System.IO.Path]::GetFileName([string]$_) })
        if ($Variant.DisableOemUi) {
            $unexpectedOemDll = @($dependentNames | Where-Object { $_ -like 'HOSACOUI*.dll' })
            if ($unexpectedOemDll.Count -gt 0 -or ($dependentNames -contains 'HOSACO-HC630-V3.ini')) {
                throw 'OEM-Off queue still exposes the OEM UI DLL or OEM INI as a dependent file.'
            }
        }
        if (-not $Variant.DisableOemUi -and -not ($dependentNames -contains $packageInfo.OemUiDllName)) {
            throw ("OEM-On diagnostic did not register its unique OEM DLL dependency: " + $packageInfo.OemUiDllName)
        }

        if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) { throw "A stale diagnostic queue already exists: $queueName" }
        if (Get-PrinterPort -Name $capturePath -ErrorAction SilentlyContinue) { throw "A stale diagnostic File Port already exists: $capturePath" }
        Add-PrinterPort -Name $capturePath -ErrorAction Stop
        $portCreated = $true
        Add-Printer -Name $queueName -DriverName $packageInfo.ModelName -PortName $capturePath -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
        $printerCreated = $true
        $queue = Get-Printer -Name $queueName -ErrorAction Stop
        Add-Report '  Registered queue details:'
        Add-Report ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype,Shared,Published | Out-String)
        if ($queue.DriverName -ne $packageInfo.ModelName -or
            [System.IO.Path]::GetFullPath([string]$queue.PortName) -ine [System.IO.Path]::GetFullPath($capturePath) -or
            $queue.PrintProcessor -ne 'WinPrint' -or $queue.Datatype -ne 'RAW') {
            throw "$($Variant.Tag) queue identity, port, processor or datatype verification failed."
        }

        $probeResults = @()
        $probeResults += Invoke-AbProbe -Tag $Variant.Tag -Label 'GDI-Empty-Default' -Arguments @('--gdi-control-only',$queueName) -CapturePath $capturePath
        $probeResults += Invoke-AbProbe -Tag $Variant.Tag -Label 'GDI-Empty-CUSTOM300X400' -Arguments @('--gdi-custom-control',$queueName,'300','400') -CapturePath $capturePath
        $probeResults += Invoke-AbIsolatedVectorProbe -VariantTag $Variant.Tag -DriverName $packageInfo.ModelName -BaseQueueName $queueName -Label 'GDI-Vector-PDL-Default'
        $probeResults += Invoke-AbIsolatedVectorProbe -VariantTag $Variant.Tag -DriverName $packageInfo.ModelName -BaseQueueName $queueName -Label 'GDI-Vector-PDL-CUSTOM300X400' -WidthHundredthsInch 300 -HeightHundredthsInch 400

        Add-Report '  Probe summary:'
        foreach ($result in $probeResults) {
            $resultText = if ($result.Passed) { 'PASS' } else { 'FAIL' }
            Add-Report ("    " + $result.Probe + "=" + $resultText + " (exit " + $result.ExitCode + ")")
        }
        $vectorResults = @($probeResults | Where-Object { $_.Probe -like 'GDI-Vector-PDL-*' })
        if ($vectorResults.Count -eq 2 -and @($vectorResults | Where-Object { -not $_.Passed }).Count -eq 0) {
            Add-Report ("  " + $Variant.Tag + " RESULT: BOTH GDI VECTOR PDL PROBES PASS.")
        } else {
            Add-Report ("  " + $Variant.Tag + " RESULT: GDI VECTOR PDL NOT RESTORED.")
        }

        foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
            try {
                $events = Get-WinEvent -FilterHashtable @{ LogName = $logName; StartTime = $startedAt } -ErrorAction SilentlyContinue |
                    Where-Object { $_.Id -in @(307,842,824) }
                if ($events) {
                    Add-Report ("  PrintService events from " + $logName + ":")
                    foreach ($event in $events) {
                        $message = (($event.Message -replace '\r?\n',' ') -replace '\s+',' ')
                        Add-Report ("    Time=" + $event.TimeCreated + "; EventId=" + $event.Id + "; Message=" + $message)
                    }
                } else {
                    Add-Report ("  No 307/842/824 events returned from " + $logName + ".")
                }
            } catch {
                Add-Report ("  Event query warning for " + $logName + ": " + $_.Exception.Message)
            }
        }
        Add-Report ("===== END VARIANT " + $Variant.Tag + " =====")
    }
    catch {
        Add-Report ("VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString())
    }
    finally {
        if ($printerCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
        if ($portCreated) { try { Remove-PrinterPort -Name $capturePath -ErrorAction SilentlyContinue } catch {} }
        try { Remove-Item -LiteralPath $capturePath -Force -ErrorAction SilentlyContinue } catch {}
        if ($driverRegistered) { try { Remove-PrinterDriver -Name $Variant.ModelName -PrinterEnvironment 'Windows x64' -ErrorAction SilentlyContinue } catch {} }
        if ($publishedInf) {
            try {
                $deleteOutput = @(& pnputil.exe /delete-driver $publishedInf /uninstall /force 2>&1)
                Add-Report ("  Driver Store cleanup: " + ($deleteOutput -join ' '))
            } catch {}
        }
    }
}

try {
    Add-Report ("Date=" + (Get-Date -Format o))
    Add-Report ("SourcePackage=" + (Resolve-Path -LiteralPath $SourcePackage -ErrorAction Stop).Path)
    Add-Report ("SmokePath=" + (Resolve-Path -LiteralPath $SmokePath -ErrorAction Stop).Path)
    Add-Report 'Scope: isolated V3 XPSDrv clones; main production package/GPD/INF and physical queues are not modified.'
    if (-not $CertificateThumbprint) { throw 'CI signing certificate thumbprint was not supplied.' }
    if (-not (Test-Path -LiteralPath $SourcePackage -PathType Container)) { throw "V3 source package directory does not exist: $SourcePackage" }
    if (-not (Test-Path -LiteralPath $SmokePath -PathType Leaf)) { throw "Smoke utility does not exist: $SmokePath" }

    $inf2cat = Get-ChildItem -LiteralPath $PackagesDirectory -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signTool = Get-ChildItem -LiteralPath $PackagesDirectory -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat) { throw 'WDK Inf2Cat.exe was not found.' }
    if (-not $signTool) { throw 'Windows x64 signtool.exe was not found.' }
    $script:Inf2CatPath = $inf2cat.FullName
    $script:SignToolPath = $signTool.FullName

    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try { wevtutil.exe sl $logName /e:true 2>$null | Out-Null } catch {}
    }

    # Full 2x2 matrix: isolate OEM UI presence from legacy CUSTOMSIZE
    # geometry independently. Each variant has a unique model and hardware ID.
    $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false; UseLegacyGeometry = $true
        }
    )
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    Add-Report ("TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString())
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    Get-Content -LiteralPath $ReportPath | Write-Host
}
exit 0
 -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains('HOSACOUI.dll') -or $iniText.Contains('HOSACOUI.dll')) {
            throw 'OEM-On package still contains a legacy HOSACOUI.dll reference.'
        }
        if (-not $iniText.Contains('OEMConfigFile1=' + $oemUiDllName)) {
            throw 'OEM-On INI is not aligned with the unique versioned OEM DLL name.'
        }
    }

    Remove-Item -LiteralPath $infPath -Force
    $infPath = Join-Path $destination $newInfName
    [System.IO.File]::WriteAllText($infPath, $infText, [System.Text.Encoding]::ASCII)
    $oldCat = Join-Path $destination 'HOSACO-HC630-V3.cat'
    if (Test-Path -LiteralPath $oldCat) { Remove-Item -LiteralPath $oldCat -Force }

    & $Inf2CatPath "/driver:$destination" '/os:10_25H2_X64'
    if ($LASTEXITCODE -ne 0) { throw "$Tag Inf2Cat failed with exit code $LASTEXITCODE." }
    $catPath = Join-Path $destination $newCatName
    if (-not (Test-Path -LiteralPath $catPath)) { throw "$Tag catalog was not created: $catPath" }
    & $SignToolPath sign /fd SHA256 /sha1 $CertificateThumbprint $catPath
    if ($LASTEXITCODE -ne 0) { throw "$Tag catalog signing failed with exit code $LASTEXITCODE." }

    Add-Report ("PACKAGE " + $Tag + ":")
    Get-ChildItem -LiteralPath $destination -File -Recurse | Get-FileHash -Algorithm SHA256 |
        ForEach-Object { Add-Report ("  " + $_.Hash + "  " + $_.Path) }

    return [PSCustomObject]@{
        Tag = $Tag; Directory = $destination; InfPath = $infPath; GpdName = $newGpdName
        ModelName = $ModelName; HardwareId = $HardwareId; OemUiEnabled = (-not $DisableOemUi)
        LegacyGeometry = $UseLegacyGeometry
    }
}

function Invoke-AbProbe {
    param([string]$Tag,[string]$Label,[string[]]$Arguments,[string]$CapturePath)
    if (Test-Path -LiteralPath $CapturePath) { Remove-Item -LiteralPath $CapturePath -Force }
    Add-Report ("PROBE " + $Tag + " / " + $Label)
    $output = @(& $SmokePath @Arguments 2>&1)
    $exitCode = $LASTEXITCODE
    foreach ($line in $output) { Add-Report ("  " + [string]$line) }
    Add-Report ("  ExitCode=" + $exitCode)
    if (Test-Path -LiteralPath $CapturePath) {
        $bytes = [System.IO.File]::ReadAllBytes($CapturePath)
        $previewCount = [Math]::Min(48, $bytes.Length)
        $hexPreview = if ($previewCount -gt 0) { [Convert]::ToHexString($bytes[0..($previewCount - 1)]) } else { '' }
        $evidencePath = Join-Path $EvidenceDirectory ($Tag + '-' + $Label + '.prn')
        Copy-Item -LiteralPath $CapturePath -Destination $evidencePath -Force
        Add-Report ("  CaptureBytes=" + $bytes.Length + "; SHA256=" + (Get-FileHash -LiteralPath $CapturePath -Algorithm SHA256).Hash + "; Hex=" + $hexPreview + "; Saved=" + $evidencePath)
    } else {
        Add-Report '  Capture file not created.'
    }
    return [PSCustomObject]@{ Tag = $Tag; Probe = $Label; ExitCode = $exitCode; Passed = ($exitCode -eq 0) }
}

function Invoke-AbIsolatedVectorProbe {
    param(
        [string]$VariantTag,
        [string]$DriverName,
        [string]$BaseQueueName,
        [string]$Label,
        [int]$WidthHundredthsInch = 0,
        [int]$HeightHundredthsInch = 0
    )

    # A Local File Port may keep its capture file open after a completed GDI
    # job. Give every vector probe its own queue and unique port path so the
    # next probe never deletes or truncates a file still owned by the spooler.
    $safeLabel = $Label -replace '[^A-Za-z0-9-]', '-'
    $probeQueue = $BaseQueueName + '-' + $safeLabel
    $probePort = Join-Path $env:RUNNER_TEMP ("HOSACO-GDI-AB-" + $VariantTag + '-' + $safeLabel + '.prn')
    $portCreated = $false
    $printerCreated = $false

    try {
        if (Get-Printer -Name $probeQueue -ErrorAction SilentlyContinue) {
            throw "A stale isolated GDI probe queue already exists: $probeQueue"
        }
        if (Get-PrinterPort -Name $probePort -ErrorAction SilentlyContinue) {
            throw "A stale isolated GDI probe port already exists: $probePort"
        }

        Add-PrinterPort -Name $probePort -ErrorAction Stop
        $portCreated = $true
        Add-Printer -Name $probeQueue -DriverName $DriverName -PortName $probePort -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
        $printerCreated = $true

        $queue = Get-Printer -Name $probeQueue -ErrorAction Stop
        if ($queue.DriverName -ne $DriverName -or
            [System.IO.Path]::GetFullPath([string]$queue.PortName) -ine [System.IO.Path]::GetFullPath($probePort) -or
            $queue.PrintProcessor -ne 'WinPrint' -or
            $queue.Datatype -ne 'RAW') {
            throw "Isolated vector probe queue configuration was not preserved: $probeQueue"
        }

        $arguments = @('--gdi-pdl-smoke', $probeQueue, $probePort)
        if ($WidthHundredthsInch -gt 0 -and $HeightHundredthsInch -gt 0) {
            $arguments += @([string]$WidthHundredthsInch, [string]$HeightHundredthsInch)
        }

        return Invoke-AbProbe -Tag $VariantTag -Label $Label -Arguments $arguments -CapturePath $probePort
    }
    catch {
        Add-Report ("PROBE " + $VariantTag + " / " + $Label + " SETUP FAIL: " + $_.Exception.ToString())
        return [PSCustomObject]@{ Tag = $VariantTag; Probe = $Label; ExitCode = 1; Passed = $false }
    }
    finally {
        if ($printerCreated) { try { Remove-Printer -Name $probeQueue -ErrorAction SilentlyContinue } catch {} }
        if ($portCreated) { try { Remove-PrinterPort -Name $probePort -ErrorAction SilentlyContinue } catch {} }
        try { Remove-Item -LiteralPath $probePort -Force -ErrorAction SilentlyContinue } catch {}
    }
}

function Invoke-AbVariant {
    param([Parameter(Mandatory = $true)]$Variant)
    $publishedInf = $null
    $driverRegistered = $false
    $printerCreated = $false
    $portCreated = $false
    $queueName = 'HOSACO-CI-GDI-AB-' + $Variant.Tag
    $capturePath = Join-Path $env:RUNNER_TEMP ('HOSACO-GDI-AB-' + $Variant.Tag + '.prn')
    $startedAt = Get-Date
    try {
        Add-Report ([Environment]::NewLine + "===== BEGIN VARIANT " + $Variant.Tag + " =====")
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -UseLegacyGeometry $Variant.UseLegacyGeometry -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

        $stageOutput = @(& pnputil.exe /add-driver $packageInfo.InfPath 2>&1)
        $stageExit = $LASTEXITCODE
        foreach ($line in $stageOutput) { Add-Report ("  PnPUtil: " + [string]$line) }
        if ($stageExit -ne 0) { throw "$($Variant.Tag) pnputil staging failed with exit code $stageExit." }
        foreach ($line in $stageOutput) {
            if ([string]$line -match 'Published Name:\s*(oem\d+\.inf)') { $publishedInf = $Matches[1]; break }
        }
        if (-not $publishedInf) { throw "$($Variant.Tag) staging output did not contain a published oemXX.inf." }

        $storeInf = Join-Path (Join-Path $env:windir 'INF') $publishedInf
        if (-not (Test-Path -LiteralPath $storeInf)) { throw "Published INF not found in Driver Store: $storeInf" }

        Add-PrinterDriver -Name $packageInfo.ModelName -InfPath $storeInf -PrinterEnvironment 'Windows x64' -ErrorAction Stop
        $driverRegistered = $true
        $driver = Get-PrinterDriver -Name $packageInfo.ModelName -ErrorAction Stop
        Add-Report '  Registered driver details:'
        Add-Report ($driver | Format-List Name,PrinterEnvironment,MajorVersion,DriverPath,ConfigFile,DataFile,InfPath,IsPackageAware,DependentFiles | Out-String)
        if ($driver.MajorVersion -ne 3) { throw "$($Variant.Tag) registered driver is not V3." }
        if ([System.IO.Path]::GetFileName([string]$driver.DataFile) -ne $packageInfo.GpdName) {
            throw "$($Variant.Tag) registered DataFile did not resolve to $($packageInfo.GpdName): $($driver.DataFile)"
        }
        $dependentNames = @($driver.DependentFiles | ForEach-Object { [System.IO.Path]::GetFileName([string]$_) })
        if ($Variant.DisableOemUi -and ($dependentNames -contains 'HOSACOUI.dll' -or $dependentNames -contains 'HOSACO-HC630-V3.ini')) {
            throw 'OEM-Off queue still exposes the OEM UI DLL or OEM INI as a dependent file.'
        }
        if (-not $Variant.DisableOemUi -and -not ($dependentNames -contains 'HOSACOUI.dll')) {
            throw 'OEM-On legacy-GPD control did not register HOSACOUI.dll as a dependent file.'
        }

        if (Get-Printer -Name $queueName -ErrorAction SilentlyContinue) { throw "A stale diagnostic queue already exists: $queueName" }
        if (Get-PrinterPort -Name $capturePath -ErrorAction SilentlyContinue) { throw "A stale diagnostic File Port already exists: $capturePath" }
        Add-PrinterPort -Name $capturePath -ErrorAction Stop
        $portCreated = $true
        Add-Printer -Name $queueName -DriverName $packageInfo.ModelName -PortName $capturePath -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop
        $printerCreated = $true
        $queue = Get-Printer -Name $queueName -ErrorAction Stop
        Add-Report '  Registered queue details:'
        Add-Report ($queue | Format-List Name,DriverName,PortName,PrintProcessor,Datatype,Shared,Published | Out-String)
        if ($queue.DriverName -ne $packageInfo.ModelName -or
            [System.IO.Path]::GetFullPath([string]$queue.PortName) -ine [System.IO.Path]::GetFullPath($capturePath) -or
            $queue.PrintProcessor -ne 'WinPrint' -or $queue.Datatype -ne 'RAW') {
            throw "$($Variant.Tag) queue identity, port, processor or datatype verification failed."
        }

        $probeResults = @()
        $probeResults += Invoke-AbProbe -Tag $Variant.Tag -Label 'GDI-Empty-Default' -Arguments @('--gdi-control-only',$queueName) -CapturePath $capturePath
        $probeResults += Invoke-AbProbe -Tag $Variant.Tag -Label 'GDI-Empty-CUSTOM300X400' -Arguments @('--gdi-custom-control',$queueName,'300','400') -CapturePath $capturePath
        $probeResults += Invoke-AbIsolatedVectorProbe -VariantTag $Variant.Tag -DriverName $packageInfo.ModelName -BaseQueueName $queueName -Label 'GDI-Vector-PDL-Default'
        $probeResults += Invoke-AbIsolatedVectorProbe -VariantTag $Variant.Tag -DriverName $packageInfo.ModelName -BaseQueueName $queueName -Label 'GDI-Vector-PDL-CUSTOM300X400' -WidthHundredthsInch 300 -HeightHundredthsInch 400

        Add-Report '  Probe summary:'
        foreach ($result in $probeResults) {
            $resultText = if ($result.Passed) { 'PASS' } else { 'FAIL' }
            Add-Report ("    " + $result.Probe + "=" + $resultText + " (exit " + $result.ExitCode + ")")
        }
        $vectorResults = @($probeResults | Where-Object { $_.Probe -like 'GDI-Vector-PDL-*' })
        if ($vectorResults.Count -eq 2 -and @($vectorResults | Where-Object { -not $_.Passed }).Count -eq 0) {
            Add-Report ("  " + $Variant.Tag + " RESULT: BOTH GDI VECTOR PDL PROBES PASS.")
        } else {
            Add-Report ("  " + $Variant.Tag + " RESULT: GDI VECTOR PDL NOT RESTORED.")
        }

        foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
            try {
                $events = Get-WinEvent -FilterHashtable @{ LogName = $logName; StartTime = $startedAt } -ErrorAction SilentlyContinue |
                    Where-Object { $_.Id -in @(307,842,824) }
                if ($events) {
                    Add-Report ("  PrintService events from " + $logName + ":")
                    foreach ($event in $events) {
                        $message = (($event.Message -replace '\r?\n',' ') -replace '\s+',' ')
                        Add-Report ("    Time=" + $event.TimeCreated + "; EventId=" + $event.Id + "; Message=" + $message)
                    }
                } else {
                    Add-Report ("  No 307/842/824 events returned from " + $logName + ".")
                }
            } catch {
                Add-Report ("  Event query warning for " + $logName + ": " + $_.Exception.Message)
            }
        }
        Add-Report ("===== END VARIANT " + $Variant.Tag + " =====")
    }
    catch {
        Add-Report ("VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString())
    }
    finally {
        if ($printerCreated) { try { Remove-Printer -Name $queueName -ErrorAction SilentlyContinue } catch {} }
        if ($portCreated) { try { Remove-PrinterPort -Name $capturePath -ErrorAction SilentlyContinue } catch {} }
        try { Remove-Item -LiteralPath $capturePath -Force -ErrorAction SilentlyContinue } catch {}
        if ($driverRegistered) { try { Remove-PrinterDriver -Name $Variant.ModelName -PrinterEnvironment 'Windows x64' -ErrorAction SilentlyContinue } catch {} }
        if ($publishedInf) {
            try {
                $deleteOutput = @(& pnputil.exe /delete-driver $publishedInf /uninstall /force 2>&1)
                Add-Report ("  Driver Store cleanup: " + ($deleteOutput -join ' '))
            } catch {}
        }
    }
}

try {
    Add-Report ("Date=" + (Get-Date -Format o))
    Add-Report ("SourcePackage=" + (Resolve-Path -LiteralPath $SourcePackage -ErrorAction Stop).Path)
    Add-Report ("SmokePath=" + (Resolve-Path -LiteralPath $SmokePath -ErrorAction Stop).Path)
    Add-Report 'Scope: isolated V3 XPSDrv clones; main production package/GPD/INF and physical queues are not modified.'
    if (-not $CertificateThumbprint) { throw 'CI signing certificate thumbprint was not supplied.' }
    if (-not (Test-Path -LiteralPath $SourcePackage -PathType Container)) { throw "V3 source package directory does not exist: $SourcePackage" }
    if (-not (Test-Path -LiteralPath $SmokePath -PathType Leaf)) { throw "Smoke utility does not exist: $SmokePath" }

    $inf2cat = Get-ChildItem -LiteralPath $PackagesDirectory -Filter 'Inf2Cat.exe' -File -Recurse |
        Sort-Object FullName -Descending | Select-Object -First 1
    $signTool = Get-ChildItem -LiteralPath $PackagesDirectory -Filter 'signtool.exe' -File -Recurse |
        Where-Object { $_.FullName -like '*\x64\signtool.exe' } |
        Sort-Object FullName -Descending | Select-Object -First 1
    if (-not $inf2cat) { throw 'WDK Inf2Cat.exe was not found.' }
    if (-not $signTool) { throw 'Windows x64 signtool.exe was not found.' }
    $script:Inf2CatPath = $inf2cat.FullName
    $script:SignToolPath = $signTool.FullName

    foreach ($logName in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) {
        try { wevtutil.exe sl $logName /e:true 2>$null | Out-Null } catch {}
    }

    # Full 2x2 matrix: isolate OEM UI presence from legacy CUSTOMSIZE
    # geometry independently. Each variant has a unique model and hardware ID.
    $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false; UseLegacyGeometry = $true
        }
    )
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    Add-Report ("TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString())
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    Get-Content -LiteralPath $ReportPath | Write-Host
}
exit 0
