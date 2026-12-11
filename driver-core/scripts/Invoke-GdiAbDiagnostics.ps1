[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$SourcePackage,
    [Parameter(Mandatory = $true)][string]$SmokePath,
    [Parameter(Mandatory = $true)][string]$EvidenceDirectory,
    [string]$PackagesDirectory = '.\packages',
    [string]$CertificateThumbprint = $env:CERT_THUMBPRINT,
    [string]$PrintTicketProviderDisabledDll,
    [string]$PrintTicketProviderInterfaceDisabledDll,
    [string]$PrintTicketNoPrivateFeatureDll,
    [string]$PrintTicketNoPageMediaSizeDll,
    [string]$PrintTicketNoMutationDll,
    [string]$PrintTicketNoCapabilityNoMutationDll,
    [string]$PrintTicketNoPrivateNamespaceDll,
    [string]$PrintTicketDefaultSnapshotDll,
    [string]$PrintTicketPageScopeDll,
    [string]$PrintTicketNoPrivatePageScopeDll,
    [switch]$OnlyPrintTicketProviderVariant,
    [switch]$OnlyPrintTicketInterfaceVariant,
    [switch]$OnlyPrintTicketMutationMatrix
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$script:DiagnosticFailed = $false
$script:DiagnosticFailures = [System.Collections.Generic.List[string]]::new()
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
        [bool]$DisableOemUi,[bool]$DisablePrintTicketProvider,[bool]$DisablePrintTicketProviderInterfaceOnly,[bool]$UseLegacyGeometry,
        [string]$PrintTicketProviderDisabledDll,[string]$PrintTicketProviderInterfaceDisabledDll,[string]$CustomOemUiDll,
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

    $gpdText = Replace-OneMatch -Text $gpdText -Pattern '(?im)^\s*\*GPDFileName\s*:\s*"HOSACO-HC630-V3\.gpd"\s*
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
    $newCatName = "HOSACO-HC630-V3-$Tag.cat"

    $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^CatalogFile\s*=\s*HOSACO-HC630-V3\.cat\s*$' -Replacement ('CatalogFile=' + $newCatName) -Description 'INF catalog reference'
    $modelPattern = '(?im)^"' + [regex]::Escape($sourceModelName) + '"=HOSACO_V3_INSTALL,[^\r\n]*
    $gpdReferenceCount = ([regex]::Matches($infText, [regex]::Escape($oldGpdName))).Count
    if ($gpdReferenceCount -ne 3) { throw "INF expected three GPD filename references, found $gpdReferenceCount." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^DriverVer\s*=[^\r\n]*(?=\r?\n|$)' -Replacement 'DriverVer=12/11/2026,1.6.2.0' -Description 'INF DriverVer'

    $oemUiDllName = $null
    if ($DisableOemUi) {
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
 -Replacement ('*GPDFileName: "' + $newGpdName + '"') -Description 'GPD identity'
    $sourceModelMatches = [regex]::Matches($gpdText, '(?im)^\s*\*ModelName\s*:\s*"(?<name>[^"]+)"\s*
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
)
    if ($sourceModelMatches.Count -ne 1) {
        throw "Source GPD expected exactly one model name, found $($sourceModelMatches.Count)."
    }
    $sourceModelName = $sourceModelMatches[0].Groups['name'].Value
    Add-Report ("Source GPD model name: " + $sourceModelName)
    $gpdText = Replace-OneMatch -Text $gpdText -Pattern '(?im)^\s*\*ModelName\s*:\s*"[^"]+"\s*
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
 -Replacement ('*ModelName: "' + $ModelName + '"') -Description 'GPD model name'
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0

    $infText = Replace-OneMatch -Text $infText -Pattern $modelPattern -Replacement ('"' + $ModelName + '"=HOSACO_V3_INSTALL,' + $HardwareId) -Description 'INF model and hardware ID'
    $gpdReferenceCount = ([regex]::Matches($infText, [regex]::Escape($oldGpdName))).Count
    if ($gpdReferenceCount -ne 3) { throw "INF expected three GPD filename references, found $gpdReferenceCount." }
    $infText = $infText.Replace($oldGpdName, $newGpdName)
    $infText = Replace-OneMatch -Text $infText -Pattern '(?im)^DriverVer\s*=[^\r\n]*(?=\r?\n|$)' -Replacement 'DriverVer=12/04/2026,1.2.1.0' -Description 'INF DriverVer'

    $oemUiDllName = $null
    if ($DisableOemUi) {
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
 -Replacement ('*GPDFileName: "' + $newGpdName + '"') -Description 'GPD identity'
    $sourceModelMatches = [regex]::Matches($gpdText, '(?im)^\s*\*ModelName\s*:\s*"(?<name>[^"]+)"\s*
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
)
    if ($sourceModelMatches.Count -ne 1) {
        throw "Source GPD expected exactly one model name, found $($sourceModelMatches.Count)."
    }
    $sourceModelName = $sourceModelMatches[0].Groups['name'].Value
    Add-Report ("Source GPD model name: " + $sourceModelName)
    $gpdText = Replace-OneMatch -Text $gpdText -Pattern '(?im)^\s*\*ModelName\s*:\s*"[^"]+"\s*
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
 -Replacement ('*ModelName: "' + $ModelName + '"') -Description 'GPD model name'
    Remove-Item -LiteralPath $gpdPath -Force
    [System.IO.File]::WriteAllText((Join-Path $destination $newGpdName), $gpdText, [System.Text.Encoding]::ASCII)

    $oldInfName = 'HOSACO-HC630-V3.inf'
    $newInfName = "HOSACO-HC630-V3-$Tag.inf"
    $infPath = Join-Path $destination $oldInfName
    $infText = [System.IO.File]::ReadAllText($infPath)
    $uiDependencyMatches = [regex]::Matches($infText, '(?im)^\s*DependentFiles\s*=[^\r\n]*?\b(?<dll>HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)\s*$')
    if ($uiDependencyMatches.Count -ne 1) {
        throw "INF expected one HOSACOUI DLL in DependentFiles, found $($uiDependencyMatches.Count)."
    }
    $sourceOemUiFileName = $uiDependencyMatches[0].Groups['dll'].Value
    Add-Report ("Source OEM UI DLL basename: " + $sourceOemUiFileName)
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
        $dependentFilesPattern = '(?im)^\s*DependentFiles\s*=\s*HOSACO-HC630-V3\.ini\s*,\s*' +
            [regex]::Escape($sourceOemUiFileName) + '\s*\r?\n?'
        $infText = Replace-OneMatch -Text $infText -Pattern $dependentFilesPattern -Replacement '' -Description 'OEM dependent-files removal'
        $removeOemLines = '(?im)^\s*(?:HOSACO-HC630-V3\.ini(?:=1)?|' +
            [regex]::Escape($sourceOemUiFileName) + '(?:=1)?)\s*\r?\n'
        $oemLineCount = [regex]::Matches($infText, $removeOemLines).Count
        if ($oemLineCount -ne 4) { throw "OEM-Off INF expected four INI/UI file-list entries to remove, found $oemLineCount." }
        $infText = [regex]::Replace($infText, $removeOemLines, '')
        foreach ($fileName in @('HOSACO-HC630-V3.ini', $sourceOemUiFileName)) {
            $filePath = Join-Path $destination $fileName
            if (Test-Path -LiteralPath $filePath) { Remove-Item -LiteralPath $filePath -Force }
        }
        if ($infText -match '(?im)^\s*(?:DependentFiles|HOSACO-HC630-V3\.ini|HOSACOUI(?:-[A-Za-z0-9._-]+)?\.dll)') {
            throw 'OEM-Off INF still references the OEM UI module or INI file.'
        }
    }
    else {
        # Every OEM-on diagnostic clone has a unique basename, preventing the
        # spooler from silently reusing a previously loaded OEM UI module.
        $oemUiDllName = "HOSACOUI-$Tag.dll"
        if ($CustomOemUiDll) {
            if (-not (Test-Path -LiteralPath $CustomOemUiDll -PathType Leaf)) {
                throw ("Custom diagnostic OEM UI DLL does not exist: " + $CustomOemUiDll)
            }
            $sourceOemUi = (Resolve-Path -LiteralPath $CustomOemUiDll).Path
            Add-Report ("  OEM UI flavour: custom isolated PrintTicket mutation diagnostic. DLL=" + $sourceOemUi)
            Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                ForEach-Object { Add-Report ("  OEM UI custom diagnostic SHA256=" + $_.Hash) }
        } elseif ($DisablePrintTicketProvider) {
            if ($DisablePrintTicketProviderInterfaceOnly) {
                if (-not $PrintTicketProviderInterfaceDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
                    throw 'The interface-only diagnostic OEM UI DLL is required for PT-IID-OFF.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID/class factory available; provider IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-IID-OFF SHA256=" + $_.Hash) }
            } else {
                if (-not $PrintTicketProviderDisabledDll -or
                    -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
                    throw 'The PrintTicket-provider-disabled OEM UI DLL is required for the PT-OFF variant.'
                }
                $sourceOemUi = (Resolve-Path -LiteralPath $PrintTicketProviderDisabledDll).Path
                Add-Report ("  OEM UI flavour: provider CLSID and IID withheld. DLL=" + $sourceOemUi)
                Get-FileHash -LiteralPath $sourceOemUi -Algorithm SHA256 |
                    ForEach-Object { Add-Report ("  OEM UI PT-OFF SHA256=" + $_.Hash) }
            }
        } else {
            $sourceOemUi = Join-Path $destination $sourceOemUiFileName
            if (-not (Test-Path -LiteralPath $sourceOemUi)) {
                throw ("OEM-On package is missing its INF-declared baseline OEM UI DLL: " + $sourceOemUiFileName)
            }
        }
        $versionedOemUi = Join-Path $destination $oemUiDllName
        Copy-Item -LiteralPath $sourceOemUi -Destination $versionedOemUi -Force
        $originalUi = Join-Path $destination $sourceOemUiFileName
        if (Test-Path -LiteralPath $originalUi) { Remove-Item -LiteralPath $originalUi -Force }

        $infReferenceCount = ([regex]::Matches($infText, [regex]::Escape($sourceOemUiFileName))).Count
        if ($infReferenceCount -ne 3) {
            throw ("OEM-On INF expected three references to " + $sourceOemUiFileName + ", found $infReferenceCount.")
        }
        $infText = $infText.Replace($sourceOemUiFileName, $oemUiDllName)

        $iniPath = Join-Path $destination 'HOSACO-HC630-V3.ini'
        if (-not (Test-Path -LiteralPath $iniPath)) { throw 'OEM-On package is missing HOSACO-HC630-V3.ini.' }
        $iniText = [System.IO.File]::ReadAllText($iniPath)
        $iniModulePattern = '(?im)^OEMConfigFile1\s*=\s*' + [regex]::Escape($sourceOemUiFileName) + '\s*$'
        $iniText = Replace-OneMatch -Text $iniText -Pattern $iniModulePattern -Replacement ('OEMConfigFile1=' + $oemUiDllName) -Description 'OEM INI module reference'
        [System.IO.File]::WriteAllText($iniPath, $iniText, [System.Text.Encoding]::ASCII)

        if ($infText.Contains($sourceOemUiFileName) -or $iniText.Contains($sourceOemUiFileName)) {
            throw 'OEM-On package still contains a source OEM UI DLL reference.'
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
        OemUiDllName = $oemUiDllName
        PrintTicketProviderEnabled = (-not $DisablePrintTicketProvider)
        PrintTicketProviderClassAvailable = ($DisablePrintTicketProvider -and $DisablePrintTicketProviderInterfaceOnly)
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
        $packageInfo = New-AbPackage -Tag $Variant.Tag -ModelName $Variant.ModelName -HardwareId $Variant.HardwareId -DisableOemUi $Variant.DisableOemUi -DisablePrintTicketProvider $Variant.DisablePrintTicketProvider -DisablePrintTicketProviderInterfaceOnly $Variant.DisablePrintTicketProviderInterfaceOnly -UseLegacyGeometry $Variant.UseLegacyGeometry -PrintTicketProviderDisabledDll $PrintTicketProviderDisabledDll -PrintTicketProviderInterfaceDisabledDll $PrintTicketProviderInterfaceDisabledDll -CustomOemUiDll $Variant.CustomOemUiDll -Inf2CatPath $script:Inf2CatPath -SignToolPath $script:SignToolPath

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
        if ($Variant.DisablePrintTicketProvider) {
            if ($Variant.DisablePrintTicketProviderInterfaceOnly) {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID/class factory available; provider IID returns E_NOINTERFACE.'
            } else {
                Add-Report '  Verified flavour: OEM UI + DEVMODE retained; provider CLSID and provider IID unavailable.'
            }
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

        $runtimeLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
        $ticketXmlDirectory = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs'
        if (Test-Path -LiteralPath $runtimeLog) { Remove-Item -LiteralPath $runtimeLog -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $ticketXmlDirectory) {
            Get-ChildItem -LiteralPath $ticketXmlDirectory -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'PrintTicket-*.xml' -or $_.Name -like 'PrintCapabilities-*.xml' } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }

        if ($Variant.Tag -in @('PT-IID-ON', 'PT-IID-OFF', 'PT-MUT-FULL', 'PT-MUT-NO-PRIVATE', 'PT-MUT-NO-MEDIA', 'PT-MUT-NO-MUTATION', 'PT-MUT-NO-CAPABILITY', 'PT-MUT-NO-PRIVATE-NAMESPACE', 'PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            # Run the same provider-independent API matrix against both isolated
            # queues. The OFF clone still keeps the OEM UI/class factory but
            # deliberately withholds IID_IPrintOemPrintTicketProvider.
            $coreApiEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-Core-API')
            New-Item -ItemType Directory -Force -Path $coreApiEvidence | Out-Null
            $coreApiOutput = @(& $SmokePath '--printticket-core-api-smoke' $queueName $coreApiEvidence 2>&1)
            $coreApiExit = $LASTEXITCODE
            foreach ($line in $coreApiOutput) { Add-Report ("  Core PrintTicket API: " + [string]$line) }
            $coreApiReport = Join-Path $coreApiEvidence 'PrintTicket-Core-API-Smoke.txt'
            if (Test-Path -LiteralPath $coreApiReport) {
                Add-Report ("  Core API report saved: " + $coreApiReport)
                foreach ($line in Get-Content -LiteralPath $coreApiReport) {
                    Add-Report ("    " + [string]$line)
                }
            }
            Add-Report ("  Provider-independent core API smoke exit code=" + $coreApiExit)
            if ($coreApiExit -ne 0) {
                throw ($Variant.Tag + " provider-independent PrintTicket core API smoke failed with exit code " + $coreApiExit + ".")
            }
            Add-Report ("  " + $Variant.Tag + " CORE API SMOKE: PASS (all required HRESULT checks completed).")
        }

        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
            $printTicketEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-API')
            New-Item -ItemType Directory -Force -Path $printTicketEvidence | Out-Null
            $printTicketScope = if ($Variant.Tag -eq 'PT-MUT-SNAPSHOT') { 'Job' } else { 'Page' }
            $printTicketOutput = @(& $SmokePath '--printticket-api-diagnostics' $queueName $printTicketEvidence $printTicketScope 2>&1)
            $printTicketExit = $LASTEXITCODE
            foreach ($line in $printTicketOutput) { Add-Report ("  PrintTicket API: " + [string]$line) }
            $printTicketReport = Join-Path $printTicketEvidence 'PrintTicket-API-Report.txt'
            if (Test-Path -LiteralPath $printTicketReport) {
                Add-Report '  PrintTicket API report contents:'
                foreach ($line in Get-Content -LiteralPath $printTicketReport) { Add-Report ("    " + [string]$line) }
            }
            Add-Report ("  PrintTicket API scope=" + $printTicketScope + "; exit code=" + $printTicketExit)
            if ($printTicketExit -ne 0) {
                throw ($printTicketScope + '-scoped PrintTicket A/B did not pass capability inventory and both MergeAndValidate calls.')
            }
            Add-Report ("  " + $printTicketScope + "-scoped PrintTicket API: PASS (nine scoped definitions and base/private-delta validation).")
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
        $failedProbes = @($probeResults | Where-Object { -not $_.Passed })
        if ($vectorResults.Count -ne 2) {
            throw ($Variant.Tag + " did not execute both required GDI vector PDL probes.")
        }
        if ($probeResults.Count -ne 4) {
            throw ($Variant.Tag + " did not execute all four required GDI default/custom control and vector probes.")
        }
        if ($failedProbes.Count -gt 0) {
            $failureSummary = ($failedProbes | ForEach-Object {
                $_.Probe + " exit=" + $_.ExitCode
            }) -join "; "
            throw ($Variant.Tag + " GDI diagnostic probes failed: " + $failureSummary)
        }
        Add-Report ("  " + $Variant.Tag + " RESULT: ALL FOUR GDI DEFAULT/CUSTOM CONTROL AND VECTOR PROBES PASS.")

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
        $failureMessage = "VARIANT " + $Variant.Tag + " SETUP/EXECUTION FAIL: " + $_.Exception.ToString()
        Add-Report $failureMessage
        $script:DiagnosticFailed = $true
        $script:DiagnosticFailures.Add($failureMessage) | Out-Null
        if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) { throw }
    }
    finally {
        if ($ticketXmlDirectory -and (Test-Path -LiteralPath $ticketXmlDirectory)) {
            $ticketSnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintTicket-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $ticketSnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintTicket XML snapshot saved: " + $snapshotEvidence)
                if ($Variant.Tag -in @('PT-MUT-PAGE-SCOPE', 'PT-MUT-NO-PRIVATE-PAGE-SCOPE', 'PT-MUT-SNAPSHOT')) {
                    Add-Report ("  PrintTicket XML snapshot contents: " + $snapshot.Name)
                    foreach ($line in Get-Content -LiteralPath $snapshot.FullName -Encoding Unicode -ErrorAction SilentlyContinue) {
                        Add-Report ("    " + [string]$line)
                    }
                }
            }
            $capabilitySnapshots = @(Get-ChildItem -LiteralPath $ticketXmlDirectory -Filter 'PrintCapabilities-*.xml' -File -ErrorAction SilentlyContinue)
            foreach ($snapshot in $capabilitySnapshots) {
                $snapshotEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-' + $snapshot.Name)
                Copy-Item -LiteralPath $snapshot.FullName -Destination $snapshotEvidence -Force -ErrorAction SilentlyContinue
                Add-Report ("  PrintCapabilities XML snapshot saved: " + $snapshotEvidence)
            }
            if ($ticketSnapshots.Count -eq 0) {
                Add-Report ("  No PrintTicket XML snapshots captured for variant " + $Variant.Tag + ".")
            }
            if ($capabilitySnapshots.Count -eq 0) {
                Add-Report ("  No PrintCapabilities XML snapshots captured for variant " + $Variant.Tag + ".")
            }
        }
        if ($runtimeLog -and (Test-Path -LiteralPath $runtimeLog)) {
            $traceEvidence = Join-Path $EvidenceDirectory ($Variant.Tag + '-OEMUI-runtime.log')
            Copy-Item -LiteralPath $runtimeLog -Destination $traceEvidence -Force -ErrorAction SilentlyContinue
            try {
                # TraceOemUi writes UTF-16LE without a BOM. Count the provider
                # callbacks in both A/B variants so the enabled path is not a
                # black box when its GDI probe fails.
                $traceText = [System.IO.File]::ReadAllText($runtimeLog, [System.Text.Encoding]::Unicode)
                $providerMethods = @(
                    'GetSupportedVersions',
                    'BindPrinter',
                    'PublishPrintTicketHelperInterface',
                    'QueryDeviceDefaultNamespace',
                    'ConvertPrintTicketToDevMode',
                    'ConvertDevModeToPrintTicket',
                    'CompletePrintCapabilities',
                    'ExpandIntentOptions',
                    'ValidatePrintTicket'
                )
                Add-Report ("  OEM UI runtime trace saved: " + $traceEvidence)
                Add-Report '  OEM UI runtime HRESULT and media trace lines:'
                foreach ($line in ($traceText -split '\r?\n' | Where-Object { $_ -match 'HRESULT|SetPrivateTicketFeature|SetPageMediaSizeTicket|PageMediaSize|PrintTicket namespace' })) {
                    Add-Report ("    " + $line)
                }
                foreach ($method in $providerMethods) {
                    # Count the callback prefix rather than requiring "entered":
                    # PublishPrintTicketHelperInterface logs its helper pointer instead.
                    $needle = "IPrintOemPrintTicketProvider::$method"
                    $count = [regex]::Matches($traceText, [regex]::Escape($needle)).Count
                    Add-Report ("  PrintTicket callback " + $method + "=" + $count)
                }
            } catch {
                Add-Report ("  OEM UI runtime trace analysis warning: " + $_.Exception.Message)
            }
        } else {
            Add-Report ("  OEM UI runtime trace not created for variant " + $Variant.Tag + ".")
        }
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
    # Run a matched provider-interface A/B pair. PT-IID-ON uses the production
    # OEM UI DLL unchanged; PT-IID-OFF retains OEM UI/DEVMODE but returns
    # E_NOINTERFACE only for IID_IPrintOemPrintTicketProvider.
    if ($OnlyPrintTicketMutationMatrix) {
        $requiredDiagnostics = @(
            @{ Name = 'PrintTicketNoPrivateFeatureDll'; Path = $PrintTicketNoPrivateFeatureDll },
            @{ Name = 'PrintTicketNoPageMediaSizeDll'; Path = $PrintTicketNoPageMediaSizeDll },
            @{ Name = 'PrintTicketNoMutationDll'; Path = $PrintTicketNoMutationDll },
            @{ Name = 'PrintTicketNoCapabilityNoMutationDll'; Path = $PrintTicketNoCapabilityNoMutationDll },
            @{ Name = 'PrintTicketNoPrivateNamespaceDll'; Path = $PrintTicketNoPrivateNamespaceDll },
            @{ Name = 'PrintTicketDefaultSnapshotDll'; Path = $PrintTicketDefaultSnapshotDll },
            @{ Name = 'PrintTicketPageScopeDll'; Path = $PrintTicketPageScopeDll },
            @{ Name = 'PrintTicketNoPrivatePageScopeDll'; Path = $PrintTicketNoPrivatePageScopeDll }
        )
        foreach ($diagnostic in $requiredDiagnostics) {
            if (-not $diagnostic.Path -or -not (Test-Path -LiteralPath $diagnostic.Path -PathType Leaf)) {
                throw ("OnlyPrintTicketMutationMatrix requires " + $diagnostic.Name + ".")
            }
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-MUT-FULL'; ModelName = 'HOSACO HC-630 PT Full Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_FULL'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $null
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE'; ModelName = 'HOSACO HC-630 PT No Private Feature Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateFeatureDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MEDIA'; ModelName = 'HOSACO HC-630 PT No PageMediaSize Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_MEDIA'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPageMediaSizeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-MUTATION'; ModelName = 'HOSACO HC-630 PT No Mutation Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NONE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-CAPABILITY'; ModelName = 'HOSACO HC-630 PT No Private Capability Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_CAP'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoCapabilityNoMutationDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-NAMESPACE'; ModelName = 'HOSACO HC-630 PT No Private Namespace Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_NAMESPACE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivateNamespaceDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-SNAPSHOT'; ModelName = 'HOSACO HC-630 PT Default Snapshot Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_SNAPSHOT'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketDefaultSnapshotDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-NO-PRIVATE-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT No Private Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_NO_PRIVATE_PAGE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketNoPrivatePageScopeDll
            },
            [PSCustomObject]@{
                Tag = 'PT-MUT-PAGE-SCOPE'; ModelName = 'HOSACO HC-630 PT Page Scope Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_MUT_PAGE_SCOPE'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
                CustomOemUiDll = $PrintTicketPageScopeDll
            }
        )
    } elseif ($OnlyPrintTicketInterfaceVariant) {
        if (-not $PrintTicketProviderInterfaceDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderInterfaceDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketInterfaceVariant requires the interface-only provider DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-IID-ON'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID On Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_ON_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $false
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            },
            [PSCustomObject]@{
                Tag = 'PT-IID-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket IID Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_IID_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $true; UseLegacyGeometry = $false
            }
        )
    } elseif ($OnlyPrintTicketProviderVariant) {
        if (-not $PrintTicketProviderDisabledDll -or
            -not (Test-Path -LiteralPath $PrintTicketProviderDisabledDll -PathType Leaf)) {
            throw 'OnlyPrintTicketProviderVariant requires a verified provider-disabled OEM UI DLL.'
        }
        $variants = @(
            [PSCustomObject]@{
                Tag = 'PT-OFF'; ModelName = 'HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic'
                HardwareId = 'ROOT\HOSACO_HC630_PT_PROVIDER_OFF_DIAG'
                DisableOemUi = $false; DisablePrintTicketProvider = $true
                DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
            }
        )
    } else {
        $variants = @(
        [PSCustomObject]@{
            Tag = 'OEMOFF'; ModelName = 'HOSACO HC-630 OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'OEMON'; ModelName = 'HOSACO HC-630 OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $false
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMOFF'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI Off Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_OFF_DIAG'; DisableOemUi = $true
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        },
        [PSCustomObject]@{
            Tag = 'LEGACY-OEMON'; ModelName = 'HOSACO HC-630 Legacy CUSTOMSIZE OEM UI On Diagnostic'
            HardwareId = 'ROOT\HOSACO_HC630_LEGACY_CUSTOMSIZE_OEM_UI_ON_DIAG'; DisableOemUi = $false
            DisablePrintTicketProvider = $false; DisablePrintTicketProviderInterfaceOnly = $false; UseLegacyGeometry = $true
        }
        )
    }
    foreach ($variant in $variants) { Invoke-AbVariant -Variant $variant }
}
catch {
    $failureMessage = "TOP-LEVEL DIAGNOSTIC ERROR: " + $_.Exception.ToString()
    Add-Report $failureMessage
    $script:DiagnosticFailed = $true
    $script:DiagnosticFailures.Add($failureMessage) | Out-Null
}
finally {
    Add-Report ("Finished=" + (Get-Date -Format o))
    if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) {
        Add-Report "GDI A/B diagnostic final status: FAIL"
        foreach ($failure in $script:DiagnosticFailures) {
            Add-Report ("  Failure: " + $failure)
        }
    } else {
        Add-Report "GDI A/B diagnostic final status: PASS"
    }
    Get-Content -LiteralPath $ReportPath | Write-Host
}
if ($script:DiagnosticFailed -or $script:DiagnosticFailures.Count -gt 0) { exit 1 }
exit 0
