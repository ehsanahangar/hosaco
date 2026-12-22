$ErrorActionPreference = 'Stop'
$root = (Get-Location).Path

# Prevent an installer source/package identity mismatch. The Control Center
# must use the same queue, driver and package-cache generation as the V1.6.6
# signed INF/GPD that this script stages and embeds.
$mainFormSource = Join-Path $root 'tools\HOSACO-ControlCenter\MainForm.cs'
if (-not (Test-Path -LiteralPath $mainFormSource -PathType Leaf)) {
  throw "Control Center source is missing: $mainFormSource"
}
$mainFormText = Get-Content -LiteralPath $mainFormSource -Raw
$nativeUiSource = Join-Path $root 'driver-core\windows-ui\HOSACOUI.cpp'
if (-not (Test-Path -LiteralPath $nativeUiSource -PathType Leaf)) {
  throw "Native OEM UI source is missing: $nativeUiSource"
}
$nativeUiText = Get-Content -LiteralPath $nativeUiSource -Raw
if (-not $nativeUiText.Contains('kLongRollFormVersion[] = L"V166"')) {
  throw 'Native OEM UI long-roll Windows form identity is not versioned as V166.'
}
$pipelineSmokeSource = Join-Path $root 'driver-core\tests\XpsPipelineSmoke\Program.cs'
$printerPropertiesVerifier = Join-Path $root 'tools\HOSACO-ControlCenter\Verify-PrinterProperties.ps1'
$windows11RuntimeHelper = Join-Path $root 'tools\HOSACO-ControlCenter\Run-PrinterProperties-Windows11.ps1'
$livePreviewHelper = Join-Path $root 'tools\HOSACO-ControlCenter\Verify-LivePreviewCanvas.ps1'
foreach ($sourcePath in @($pipelineSmokeSource, $printerPropertiesVerifier, $windows11RuntimeHelper, $livePreviewHelper)) {
  if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
    throw "Long-roll/preview validation source is missing: $sourcePath"
  }
}
$pipelineSmokeText = Get-Content -LiteralPath $pipelineSmokeSource -Raw
$printerPropertiesText = Get-Content -LiteralPath $printerPropertiesVerifier -Raw
$windows11RuntimeText = Get-Content -LiteralPath $windows11RuntimeHelper -Raw
$livePreviewText = Get-Content -LiteralPath $livePreviewHelper -Raw
if (-not $pipelineSmokeText.Contains('HC630_{widthMm}x{heightMm}_V166') -or
    $pipelineSmokeText.Contains('HC630_{widthMm}x{heightMm}_V164') -or
    $pipelineSmokeText.Contains('HC630_{widthMm}x{heightMm}_V162')) {
  throw 'Native GDI smoke tool long-roll form identity does not match V1.6.6.'
}
if (-not $printerPropertiesText.Contains('HC630_{0}x{1}_{2}') -or
    $printerPropertiesText.Contains('HC630_{0}x{1}_V164') -or
    $printerPropertiesText.Contains('HC630_{0}x{1}_V163') -or
    $printerPropertiesText.Contains('HC630_{0}x{1}_V162')) {
  throw 'Windows Printer Properties verifier must derive its long-roll form suffix from the V1.6.6 driver identity.'
}
if (-not $printerPropertiesText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.6'") -or
    -not $windows11RuntimeText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.6'") -or
    $printerPropertiesText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.4'") -or
    $windows11RuntimeText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.4'") -or
    $printerPropertiesText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.3'") -or
    $windows11RuntimeText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.3'") -or
    $printerPropertiesText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.2'") -or
    $windows11RuntimeText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.2'")) {
  throw 'Windows Printer Properties runtime helpers do not consistently target V1.6.6.'
}
if (-not $livePreviewText.Contains("QueueName = 'HOSACO HC-630 (Preview Evidence V1.6.6)'") -or
    -not $livePreviewText.Contains("DriverName = 'HOSACO HC-630 Independent V1.6.6'") -or
    $livePreviewText.Contains("HOSACO HC-630 Independent V1.6.4") -or
    $livePreviewText.Contains("HOSACO HC-630 Independent V1.6.2")) {
  throw 'Live Preview runtime helper still targets a stale V1.6.2 queue/driver identity.'
}
$requiredMainFormMarkers = @(
  'HOSACO HC-630 (Independent V1.6.6)',
  'HOSACO HC-630 (File Output Test V1.6.6)',
  'HOSACO HC-630 Independent V1.6.6',
  '1.6.6-independent-v1.6.6',
  'HOSACOUI-V166.dll'
)
foreach ($marker in $requiredMainFormMarkers) {
  if (-not $mainFormText.Contains($marker)) {
    throw "Control Center source identity mismatch: required V1.6.6 marker is missing: $marker"
  }
}
if ($mainFormText.Contains('HOSACO HC-630 Independent V1.6.4') -or
    $mainFormText.Contains('1.6.4-independent-v1.6.4') -or
    $mainFormText.Contains('HOSACO HC-630 Independent V1.6.3') -or
    $mainFormText.Contains('1.6.3-independent-v1.6.3') -or
    $mainFormText.Contains('HOSACO HC-630 Independent V1.6.2') -or
    $mainFormText.Contains('1.6.2-independent-v1.6.2')) {
  throw 'Control Center still contains a stale V1.6.2/V1.6.3 queue/driver/package-cache identity while building V1.6.6.'
}
Write-Host 'PASS: Control Center queue/driver/package-cache identity matches the V1.6.6 driver package.'

# Parse every PowerShell tool that is included in or required by the release.
# Catch syntax errors before staging the driver or assembling the installer.
$powerShellReleaseScripts = @(
  (Join-Path $root 'tools\HOSACO-ControlCenter\Verify-PrinterProperties.ps1'),
  (Join-Path $root 'tools\HOSACO-ControlCenter\New-FreeHandCaptureQueue.ps1'),
  (Join-Path $root 'tools\HOSACO-ControlCenter\Collect-PrintDiagnostics.ps1'),
  (Join-Path $root 'tools\HOSACO-ControlCenter\Run-PrinterProperties-Windows11.ps1'),
  (Join-Path $root 'tools\HOSACO-ControlCenter\Verify-LivePreviewCanvas.ps1')
)
foreach ($scriptPath in $powerShellReleaseScripts) {
  if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
    throw "Required PowerShell release tool is missing: $scriptPath"
  }
  $parserTokens = $null
  $parserErrors = $null
  [System.Management.Automation.Language.Parser]::ParseFile(
    $scriptPath,
    [ref]$parserTokens,
    [ref]$parserErrors
  ) | Out-Null
  if ($parserErrors.Count -gt 0) {
    $parseDetails = $parserErrors | ForEach-Object { $_.ToString() }
    throw ("PowerShell syntax errors in " + [IO.Path]::GetFileName($scriptPath) + ":`n" + ($parseDetails -join "`n"))
  }
  Write-Host ("PASS: PowerShell parser validation: " + [IO.Path]::GetFileName($scriptPath))
}
$pkg = Join-Path $root 'artifacts\HOSACO-V3-XPSDrv-Serial'
$baselineRoot = Join-Path $root 'artifacts\driver-baseline'
$baselineInf = Get-ChildItem $baselineRoot -Filter 'HOSACO-HC630-V3.inf' -File -Recurse |
  Where-Object { $_.Directory.Name -eq 'HOSACO-V3-XPSDrv-Serial' } | Select-Object -First 1
if (-not $baselineInf) { throw 'Baseline V3 XPSDrv package is missing.' }
Copy-Item $baselineInf.Directory.FullName $pkg -Recurse -Force
$required = @('HOSACO-HC630-V3.inf','HOSACO-HC630-V3.gpd','HOSACO-HC630-pipelineconfig.xml','HOSACO-HC630-V3.ini','amd64\HOSACOFilter.dll')
foreach ($n in $required) { if (-not (Test-Path (Join-Path $pkg $n))) { throw "Baseline package missing $n" } }
$baselineUiFiles = @(Get-ChildItem -LiteralPath $pkg -File | Where-Object {
  $_.Name -match '^HOSACOUI(?:-V166-[A-F0-9]{16})?\.dll$'
})
if ($baselineUiFiles.Count -ne 1) {
  throw "Expected exactly one baseline OEM UI DLL (fixed legacy or V1.6.6 content-versioned); found $($baselineUiFiles.Count)."
}
$baselineUiFileName = $baselineUiFiles[0].Name

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vs = & $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -property installationPath
if (-not $vs) { throw 'Visual Studio/MSBuild not found.' }
$msbuild = Join-Path $vs.Trim() 'MSBuild\Current\Bin\MSBuild.exe'
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=HOSACO HC-630 V1.6.6 CI Test Signing' -CertStoreLocation 'Cert:\CurrentUser\My' -HashAlgorithm SHA256 -NotAfter (Get-Date).AddYears(1)
$certPath = Join-Path $pkg 'HOSACO-HC630-TestSigning.cer'
Export-Certificate -Cert $cert -FilePath $certPath -Force | Out-Null
$env:CERT_THUMBPRINT = $cert.Thumbprint

& $msbuild '.\driver-core\windows-ui\HOSACOUI.sln' /m /t:Build /p:Configuration=Release /p:Platform=x64 /v:minimal
if ($LASTEXITCODE -ne 0) { throw "HOSACOUI x64 build failed: $LASTEXITCODE" }
$ui = '.\driver-core\windows-ui\bin\Release\HOSACOUI.dll'
if (-not (Test-Path $ui)) { throw 'Native HOSACOUI.dll build output missing.' }
$env:PATH = (Split-Path (Resolve-Path $ui).Path) + ';' + $env:PATH
Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class HOSACOUIProbe {
  [DllImport("HOSACOUI.dll", CallingConvention=CallingConvention.StdCall)]
  public static extern int HosacoVerifyPlugin();
}
'@
if ([HOSACOUIProbe]::HosacoVerifyPlugin() -ne 0) { throw 'Native UI resource/DEVMODE/PrintTicket verification failed.' }

# Derive the OEM UI filename from its complete content hash. Windows Spooler
# may retain an older DLL with the same basename in x64\3 during upgrades.
# A changed binary therefore always receives a new dependency filename.
$uiHash = (Get-FileHash $ui -Algorithm SHA256).Hash.ToUpperInvariant()
$uiFileName = "HOSACOUI-V166-$($uiHash.Substring(0,16)).dll"
Copy-Item $ui (Join-Path $pkg $uiFileName) -Force
if ((Get-FileHash (Join-Path $pkg $uiFileName) -Algorithm SHA256).Hash -ne $uiHash) {
  throw "Copied content-versioned OEM UI DLL hash mismatch: $uiFileName"
}
$inf = Join-Path $pkg 'HOSACO-HC630-V3.inf'
$infText = Get-Content $inf -Raw
$legacyDriverName = 'HOSACO HC-630 Independent V1.2'
$currentDriverName = 'HOSACO HC-630 Independent V1.6.6'

# The driver artifact downloaded by this same workflow may already carry the
# V1.6.6 model identity. Accept exactly one known identity and normalize it;
# keep $legacyDriverName unchanged below because the upgrade regression still
# installs the separate historical V1.2 package under that old identity.
$legacyInfModelRow = '"' + $legacyDriverName + '"=HOSACO_V3_INSTALL'
$currentInfModelRow = '"' + $currentDriverName + '"=HOSACO_V3_INSTALL'
$hasLegacyInfModel = $infText.Contains($legacyInfModelRow)
$hasCurrentInfModel = $infText.Contains($currentInfModelRow)
if ($hasLegacyInfModel -eq $hasCurrentInfModel) {
  throw 'Baseline INF must declare exactly one supported V1.2 or V1.6.6 model identity.'
}
if ($hasLegacyInfModel) { $infText = $infText.Replace($legacyDriverName,$currentDriverName) }
if (-not $infText.Contains($currentInfModelRow) -or $infText.Contains($legacyInfModelRow)) {
  throw "INF model identity was not normalized to $currentDriverName."
}

# Replace the OEM UI dependency regardless of whether the source package used
# the old fixed basename or the current content-versioned filename.
if (-not $infText.Contains($baselineUiFileName)) {
  throw "Baseline INF does not reference its detected OEM UI file: $baselineUiFileName"
}
$infText = $infText.Replace($baselineUiFileName,$uiFileName)
if (-not $infText.Contains($uiFileName) -or
    ($baselineUiFileName -ne $uiFileName -and $infText.Contains($baselineUiFileName))) {
  throw "INF does not consistently reference the build-unique OEM UI file: $uiFileName"
}
[IO.File]::WriteAllText($inf,$infText,[Text.Encoding]::ASCII)
if ($baselineUiFileName -ne $uiFileName) {
  Remove-Item (Join-Path $pkg $baselineUiFileName) -Force
}


# Unidrv discovers the OEM UI plug-in by the filename in this .ini file.
# Renaming only the INF dependency leaves the OEMConfigFile1 entry stale and
# prevents the DevicePropertySheets callback from being loaded.
$ini = Join-Path $pkg 'HOSACO-HC630-V3.ini'
$iniText = Get-Content -LiteralPath $ini -Raw
$baselineUiIniReference = 'OEMConfigFile1=' + $baselineUiFileName
if (-not $iniText.Contains($baselineUiIniReference)) {
  throw "Baseline OEM INI does not reference its detected OEM UI file: $baselineUiFileName"
}
$iniText = $iniText.Replace($baselineUiIniReference,'OEMConfigFile1=' + $uiFileName)
[IO.File]::WriteAllText($ini,$iniText,[Text.Encoding]::ASCII)
if (-not (Get-Content -LiteralPath $ini -Raw).Contains('OEMConfigFile1=' + $uiFileName)) {
  throw "Build-unique OEMConfigFile1 reference is missing from HOSACO-HC630-V3.ini: $uiFileName"
}
if ($baselineUiFileName -ne $uiFileName -and
    (Get-Content -LiteralPath $ini -Raw).Contains($baselineUiIniReference)) {
  throw 'Legacy OEMConfigFile1 reference remains in HOSACO-HC630-V3.ini.'
}

$gpd = Join-Path $pkg 'HOSACO-HC630-V3.gpd'
$gpdText = Get-Content $gpd -Raw
$legacyGpdModel = '*ModelName: "' + $legacyDriverName + '"'
$currentGpdModel = '*ModelName: "' + $currentDriverName + '"'
$hasLegacyGpdModel = $gpdText.Contains($legacyGpdModel)
$hasCurrentGpdModel = $gpdText.Contains($currentGpdModel)
if ($hasLegacyGpdModel -eq $hasCurrentGpdModel) {
  throw 'Baseline GPD must declare exactly one supported V1.2 or V1.6.6 model identity.'
}
if ($hasLegacyGpdModel) { $gpdText = $gpdText.Replace($legacyDriverName,$currentDriverName) }
if (-not $gpdText.Contains($currentGpdModel) -or $gpdText.Contains($legacyGpdModel)) {
  throw "GPD model identity was not normalized to $currentDriverName."
}
$pattern = '(?im)^\s*\*Include:\s*"MSxpsinc\.gpd"\s*(?:\r?\n|$)'
$count = [regex]::Matches($gpdText,$pattern).Count
if ($count -ne 1) { throw "Expected one MSxpsinc.gpd include, found $count." }
$gpdText = [regex]::Replace($gpdText,$pattern,'',1)
if (-not $gpdText.Contains('*Feature: HOSACOControllerProfile')) {
  $gpdText += @'

*% HOSACO HC-630 device-sticky anchor
*% Single static option; no hardware command is emitted.
*Feature: HOSACOControllerProfile
{
    *Name: "HOSACO controller"
    *FeatureType: PRINTER_PROPERTY
    *DefaultOption: HC630
    *Option: HC630
    {
        *Name: "HC-630 plotter"
        *Command: CmdSelect
        {
            *Order: DOC_SETUP.1
            *Cmd: ""
        }
    }
}
'@
}
[IO.File]::WriteAllText($gpd,$gpdText,[Text.Encoding]::ASCII)
$gpdcheck = Get-ChildItem '.\packages' -Filter 'gpdcheck.exe' -File -Recurse | Sort-Object FullName -Descending | Select-Object -First 1
if (-not $gpdcheck) { throw 'WDK GPDCheck.exe not found.' }
Push-Location $pkg
try { & $gpdcheck.FullName -x 'HOSACO-HC630-V3.gpd'; if ($LASTEXITCODE -ne 0) { throw "GPDCheck rejected production GPD: $LASTEXITCODE" } } finally { Pop-Location }

$infText = Get-Content $inf -Raw
$infText = $infText.Replace('UNIDRV.OEM",','UNIDRV.OEM,UNIDRV_DATA",')
if (-not $infText.Contains('UNIDRV.OEM,UNIDRV_DATA')) { throw 'INF missing UNIDRV_DATA core section.' }
$sect = [regex]::Match($infText,'(?ms)^\[HOSACO_V3_INSTALL\]\r?\n(?<body>.*?)(?=^\[|\z)')
if (-not $sect.Success) { throw 'INF missing HOSACO_V3_INSTALL.' }
$body = [regex]::Replace($sect.Groups['body'].Value,'(?im)^\s*Include=.*(?:\r?\n|$)','')
$body = [regex]::Replace($body,'(?im)^\s*Needs=.*(?:\r?\n|$)','')
$body = $body.TrimEnd() + [Environment]::NewLine + 'Include=NTPRINT.INF' + [Environment]::NewLine + 'Needs=UNIDRV.OEM,XPSGPD.OEM,XPSDRV.OEM' + [Environment]::NewLine
$newSection = "[HOSACO_V3_INSTALL]`r`n" + $body
$infText = $infText.Substring(0,$sect.Index) + $newSection + $infText.Substring($sect.Index+$sect.Length)
$dv = [regex]::Matches($infText,'(?im)^DriverVer=[^\r\n]*')
if ($dv.Count -ne 1) { throw "Expected one DriverVer, found $($dv.Count)." }
$infText = [regex]::Replace($infText,'(?im)^DriverVer=[^\r\n]*','DriverVer=12/18/2026,1.6.6.0')
[IO.File]::WriteAllText($inf,$infText,[Text.Encoding]::ASCII)
Get-ChildItem $pkg -Filter '*.cat' -File | Remove-Item -Force
$inf2cat = Get-ChildItem '.\packages' -Filter 'Inf2Cat.exe' -File -Recurse | Sort-Object FullName -Descending | Select-Object -First 1
$signtool = Get-ChildItem '.\packages' -Filter 'signtool.exe' -File -Recurse | Where-Object { $_.FullName -like '*\x64\signtool.exe' } | Sort-Object FullName -Descending | Select-Object -First 1
if (-not $inf2cat -or -not $signtool) { throw 'Inf2Cat.exe / x64 signtool.exe missing.' }
$targets = '10_25H2_X64,10_GE_X64,10_NI_X64,10_CO_X64,10_VB_X64,10_19H1_X64,10_RS5_X64,10_RS4_X64,10_RS3_X64,10_RS2_X64,10_AU_X64,10_X64'
& $inf2cat.FullName "/driver:$pkg" "/os:$targets"
if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed: $LASTEXITCODE" }
$cat = Join-Path $pkg 'HOSACO-HC630-V3.cat'
& $signtool.FullName sign /fd SHA256 /sha1 $env:CERT_THUMBPRINT $cat
if ($LASTEXITCODE -ne 0) { throw "Catalog signing failed: $LASTEXITCODE" }
Write-Host "PASS: signed versioned package; $uiFileName SHA256=$((Get-FileHash (Join-Path $pkg $uiFileName)).Hash)"

dotnet restore '.\tools\HOSACO-ControlCenter\HOSACO.ControlCenter.csproj'
if ($LASTEXITCODE -ne 0) { throw 'Control Center restore failed.' }
dotnet publish '.\tools\HOSACO-ControlCenter\HOSACO.ControlCenter.csproj' -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:DebugType=None -p:DebugSymbols=false "-p:HosacoUiPackageFile=$uiFileName" -o '.\artifacts\HOSACO-ControlCenter'
if ($LASTEXITCODE -ne 0) { throw 'Control Center publish failed.' }
$exe = (Resolve-Path '.\artifacts\HOSACO-ControlCenter\HOSACO-ControlCenter.exe').Path
$exeVersion = (Get-Item -LiteralPath $exe).VersionInfo
if ($exeVersion.FileVersion -ne '1.6.7.0' -or $exeVersion.ProductVersion -notlike '1.6.7*') {
  throw "Expected Control Center 1.6.7.0, got FileVersion=$($exeVersion.FileVersion); ProductVersion=$($exeVersion.ProductVersion)."
}
Write-Host "PASS: release executable version verified: FileVersion=$($exeVersion.FileVersion); ProductVersion=$($exeVersion.ProductVersion)"
foreach ($arg in @('--verify-package','--verify-installer-ui','--verify-powershell-error-decoder')) {
  $p = Start-Process $exe -ArgumentList $arg -Wait -PassThru
  if ($arg -eq '--verify-installer-ui') {
    $uiReport = Join-Path (Split-Path -Parent $exe) 'ci-ui-verification.txt'
    if (Test-Path -LiteralPath $uiReport) {
      Write-Host '--- Windows UI verification report ---'
      Get-Content -LiteralPath $uiReport -Raw | Write-Host
      Write-Host '--- End Windows UI verification report ---'
      Copy-Item -LiteralPath $uiReport -Destination (Join-Path $root 'artifacts\ci-ui-verification.txt') -Force
    } else {
      Write-Host 'Windows UI verification report was not created.'
    }
  }
  if ($p.ExitCode -ne 0) { throw "$arg failed: $($p.ExitCode)" }
}

# Recreate the exact pre-hotfix package installed by the user's failed update.
# This previous V1.3.1.1 artifact contains the reported stale DLL byte-for-byte.
$previousArtifactPackageDir = Join-Path $root 'artifacts\previous-v131\HOSACO-V3-XPSDrv-Serial'
if (-not (Test-Path -LiteralPath $previousArtifactPackageDir -PathType Container)) {
  throw "Exact previous V1.3.1.1 package artifact folder is missing: $previousArtifactPackageDir"
}
$previousPackageDir = Join-Path $env:RUNNER_TEMP 'HOSACO-HC630-V131-Previous'
if (Test-Path -LiteralPath $previousPackageDir) {
  Remove-Item -LiteralPath $previousPackageDir -Recurse -Force
}
Copy-Item $previousArtifactPackageDir $previousPackageDir -Recurse -Force
$previousInf = Join-Path $previousPackageDir 'HOSACO-HC630-V3.inf'
$previousIni = Join-Path $previousPackageDir 'HOSACO-HC630-V3.ini'
$previousLegacyUi = Join-Path $previousPackageDir 'HOSACOUI-V131.dll'
$previousCertPath = Join-Path $previousPackageDir 'HOSACO-HC630-TestSigning.cer'
foreach ($requiredPrevious in @($previousInf,$previousIni,$previousLegacyUi,$previousCertPath,(Join-Path $previousPackageDir 'HOSACO-HC630-V3.cat'))) {
  if (-not (Test-Path -LiteralPath $requiredPrevious -PathType Leaf)) {
    throw "Exact previous V1.3.1.1 package file is missing: $requiredPrevious"
  }
}
$reportedOldUiHash = '983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F'
$previousPackageUiHash = (Get-FileHash $previousLegacyUi -Algorithm SHA256).Hash
if ($previousPackageUiHash -ne $reportedOldUiHash) {
  throw "Previous-package UI DLL does not match the user's reported stale bytes. Expected=$reportedOldUiHash Actual=$previousPackageUiHash"
}
$previousInfText = Get-Content -LiteralPath $previousInf -Raw
if (-not $previousInfText.Contains('DriverVer=12/05/2026,1.3.1.1') -or
    -not $previousInfText.Contains('HOSACOUI-V131.dll') -or
    $previousInfText.Contains('HOSACOUI.dll')) {
  throw 'Downloaded previous V1.3.1.1 INF is not the fixed-name package expected by the regression test.'
}
$previousIniText = Get-Content -LiteralPath $previousIni -Raw
if (-not $previousIniText.Contains('OEMConfigFile1=HOSACOUI-V131.dll')) {
  throw 'Downloaded previous V1.3.1.1 OEM INI does not reference HOSACOUI-V131.dll.'
}
Import-Certificate $previousCertPath -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
Import-Certificate $previousCertPath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
Import-Certificate $certPath -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
Import-Certificate $certPath -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
& pnputil.exe /add-driver $previousInf
if ($LASTEXITCODE -ne 0) { throw 'Could not stage the exact previous HOSACO V1.3.1.1 package.' }
$previousInfHash = (Get-FileHash $previousInf).Hash
$published = Get-ChildItem (Join-Path $env:windir 'INF') -Filter 'oem*.inf' -File |
  Where-Object { (Get-FileHash $_.FullName).Hash -eq $previousInfHash } | Select-Object -First 1
if (-not $published) { throw 'Could not resolve published V1.3.1.1 OEM INF.' }
Add-PrinterDriver -Name 'HOSACO HC-630 Independent V1.2' -InfPath $published.FullName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
$previousDriver = Get-PrinterDriver -Name 'HOSACO HC-630 Independent V1.2' -PrinterEnvironment 'Windows x64'
$legacyStaleUiPaths = @($previousDriver.DependentFiles | Where-Object {
  [IO.Path]::GetFileName([string]$_) -ieq 'HOSACOUI-V131.dll'
})
if ($legacyStaleUiPaths.Count -ne 1 -or -not (Test-Path -LiteralPath $legacyStaleUiPaths[0] -PathType Leaf)) {
  throw 'Previous V1.3.1.1 driver did not register the expected fixed-name HOSACOUI-V131.dll.'
}
$legacyStaleUiPath = [string]$legacyStaleUiPaths[0]
$legacyStaleUiHash = (Get-FileHash $legacyStaleUiPath -Algorithm SHA256).Hash
if ($legacyStaleUiHash -ne $reportedOldUiHash) {
  throw "Spooler did not load the exact old OEM UI bytes. Expected=$reportedOldUiHash Actual=$legacyStaleUiHash Path=$legacyStaleUiPath"
}
Write-Host "Previous V1.3.1.1 package installed with exact user-reported stale DLL: $legacyStaleUiPath SHA256=$legacyStaleUiHash"
$capture = Join-Path $env:RUNNER_TEMP 'HOSACO-V166-LocalPort.prn'
$port = [IO.Path]::GetFullPath($capture)
Add-PrinterPort -Name $port -ErrorAction Stop

# Keep a simulated V1.2 installation beside the new version. The V1.6.6
# installer must not repoint or overwrite this legacy queue.
$legacyQueue = 'HOSACO HC-630 (Independent V1.2)'
if (Get-Printer -Name $legacyQueue -ErrorAction SilentlyContinue) { throw 'Legacy isolation-test queue unexpectedly exists.' }
Add-Printer -Name $legacyQueue -DriverName 'HOSACO HC-630 Independent V1.2' -PortName $port -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop

# The current product queue is created with the prior package under the NEW
# driver identity so CI can prove in-place refresh of V1.6.6 without reusing V1.2.
$upgradeDriver = 'HOSACO HC-630 Independent V1.6.6'

# Register the NEW V1.6.6 INF under its own model identity. The previous INF
# is retained only for the legacy V1.2 queue regression. Resolve the current
# package by exact content hash so the old package can never be registered as
# the new model identity.
& pnputil.exe /add-driver $inf
if ($LASTEXITCODE -ne 0) { throw "Could not stage current V1.6.6 driver package: $LASTEXITCODE" }
$currentInfHash = (Get-FileHash $inf -Algorithm SHA256).Hash
$currentPublished = Get-ChildItem (Join-Path $env:windir 'INF') -Filter 'oem*.inf' -File |
  Where-Object { (Get-FileHash $_.FullName).Hash -eq $currentInfHash } | Select-Object -First 1
if (-not $currentPublished) { throw 'Could not resolve the current V1.6.6 published OEM INF by SHA-256.' }
Add-PrinterDriver -Name $upgradeDriver -InfPath $currentPublished.FullName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
$queue = 'HOSACO HC-630 (File Output Test V1.6.6)'
if (Get-Printer -Name $queue -ErrorAction SilentlyContinue) { throw 'V1.6.6 test queue unexpectedly exists.' }
Add-Printer -Name $queue -DriverName $upgradeDriver -PortName $port -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
$ciLog = Join-Path (Split-Path $exe) 'ci-install-test.log'
$normal = Start-Process $exe -ArgumentList @('--ci-file-install-test','--capture-file',$capture) -Wait -PassThru
if ($normal.ExitCode -ne 0) { throw "Normal installer update failed: $($normal.ExitCode)" }
Copy-Item $ciLog '.\artifacts\ci-install-test-normal.log' -Force
Remove-Printer -Name $queue -Confirm:$false -ErrorAction Stop
Restart-Service Spooler -Force
(Get-Service Spooler).WaitForStatus('Running',[TimeSpan]::FromSeconds(30))
Remove-PrinterDriver -Name $upgradeDriver -PrinterEnvironment 'Windows x64' -ErrorAction Stop
Add-PrinterDriver -Name $upgradeDriver -InfPath $currentPublished.FullName -PrinterEnvironment 'Windows x64' -ErrorAction Stop
Add-Printer -Name $queue -DriverName $upgradeDriver -PortName $port -PrintProcessor WinPrint -Datatype RAW -ErrorAction Stop
if (Test-Path $capture) { Remove-Item $capture -Force }
$forced = Start-Process $exe -ArgumentList @('--ci-file-install-test','--ci-force-package-fallback','--capture-file',$capture) -Wait -PassThru
if ($forced.ExitCode -ne 0) { throw "Forced ERROR_INVALID_NAME update failed: $($forced.ExitCode)" }
Copy-Item $ciLog '.\artifacts\ci-install-test-forced-fallback.log' -Force
$log = Get-Content $ciLog -Raw
foreach ($s in @('Add-PrinterDriver fallback mode: UPDATE_EXISTING','Add-PrinterDriver fallback registered and verified')) { if (-not $log.Contains($s)) { throw "Fallback log missing proof: $s" } }
$drv = Get-PrinterDriver -Name $upgradeDriver -PrinterEnvironment 'Windows x64'
$uiPackageFiles = @(Get-ChildItem -LiteralPath $pkg -Filter 'HOSACOUI-V166-*.dll' -File)
if ($uiPackageFiles.Count -ne 1) { throw "Expected one content-versioned OEM UI DLL in package; found $($uiPackageFiles.Count)." }
$uiPackageFile = $uiPackageFiles[0]
$uiPath = @($drv.DependentFiles | Where-Object { [IO.Path]::GetFileName([string]$_) -ieq $uiPackageFile.Name })
if ($uiPath.Count -ne 1) { throw "Build-unique UI dependency $($uiPackageFile.Name) was not registered." }
$expected = (Get-FileHash $uiPackageFile.FullName).Hash
$actual = (Get-FileHash $uiPath[0]).Hash
if ($actual -ne $expected) { throw "Installed $($uiPackageFile.Name) is stale. Expected=$expected Actual=$actual Path=$($uiPath[0])" }
$legacyStaleAfterHash = (Get-FileHash $legacyStaleUiPath -Algorithm SHA256).Hash
if ($legacyStaleAfterHash -ne $legacyStaleUiHash) {
  throw "The legacy same-basename spool DLL was unexpectedly modified. Before=$legacyStaleUiHash After=$legacyStaleAfterHash"
}
$queueInfo = Get-Printer -Name $queue
$legacyQueueInfo = Get-Printer -Name $legacyQueue -ErrorAction Stop
if ($legacyQueueInfo.DriverName -ne 'HOSACO HC-630 Independent V1.2' -or $legacyQueueInfo.PortName -ne $port) {
  throw 'Installing V1.6.6 changed the simulated V1.2 legacy queue.'
}
if ($queueInfo.DriverName -ne $upgradeDriver -or $queueInfo.PortName -ne $port -or $queueInfo.PrintProcessor -ne 'WinPrint' -or $queueInfo.Datatype -ne 'RAW') { throw 'Existing RAW queue was not preserved.' }
Write-Host "PASS: existing queue updated and installed $($uiPackageFile.Name) hash verified: $actual"

# Exercise the exact selected-COM queue update path with a real Windows queue.
# No job is submitted to the COM port; the queue is returned to the file port.
$productionQueue = 'HOSACO HC-630 (Independent V1.6.6)'
if (Get-Printer -Name $productionQueue -ErrorAction SilentlyContinue) { throw "Selected-port test queue unexpectedly exists: $productionQueue" }
$ciComPorts = @([System.IO.Ports.SerialPort]::GetPortNames() | ForEach-Object { $_.Trim().ToUpperInvariant() } | Where-Object { $_ -match '^COM[1-9][0-9]*$' } | Sort-Object)
if ($ciComPorts.Count -eq 0) { throw 'Windows CI runner exposes no COM port for the selected-port queue test.' }
$selectedCiCom = $ciComPorts[0]
Add-Printer -Name $productionQueue -DriverName $upgradeDriver -PortName $port -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
$selectedPortTest = Start-Process $exe -ArgumentList @('--ci-selected-port-test','--port',$selectedCiCom) -Wait -PassThru
$ciComLog = Join-Path (Split-Path $exe) 'ci-install-test.log'
Copy-Item -LiteralPath $ciComLog -Destination '.\artifacts\ci-com-port-update.log' -Force
if ($selectedPortTest.ExitCode -ne 0) { throw "Selected COM queue update failed: $selectedCiCom (exit $($selectedPortTest.ExitCode))." }
$queueAfterComUpdate = Get-Printer -Name $productionQueue -ErrorAction Stop
$expectedComPort = $selectedCiCom + ':'
if ($queueAfterComUpdate.PortName -ine $expectedComPort -or
    $queueAfterComUpdate.PrintProcessor -ne 'WinPrint' -or
    $queueAfterComUpdate.Datatype -ne 'NT EMF 1.008') {
  throw "Selected COM was not applied while preserving queue settings. Expected=$expectedComPort Actual=$($queueAfterComUpdate.PortName)."
}
$comLogText = Get-Content -LiteralPath $ciComLog -Raw
if (-not $comLogText.Contains('explicitly selected port was applied and verified', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Installer did not report the explicit selected-port update path.'
}
Set-Printer -Name $productionQueue -PortName $port -ErrorAction Stop
$queueAfterRestore = Get-Printer -Name $productionQueue -ErrorAction Stop
if ($queueAfterRestore.PortName -ine $port -or $queueAfterRestore.PrintProcessor -ne 'WinPrint' -or $queueAfterRestore.Datatype -ne 'NT EMF 1.008') {
  throw 'Selected-port test did not restore the queue to its local file port.'
}
Remove-Printer -Name $productionQueue -Confirm:$false -ErrorAction Stop
Write-Host "PASS: selected COM $selectedCiCom was applied to the HOSACO queue, verified, and restored to Local File Port without sending a job."

$runtime = '.\artifacts\PrinterPropertiesRuntime'
New-Item -ItemType Directory -Force -Path $runtime | Out-Null
& '.\tools\HOSACO-ControlCenter\Verify-PrinterProperties.ps1' -QueueName $queue -DriverName $upgradeDriver -OutputDirectory $runtime
if ($LASTEXITCODE -ne 0) { throw 'Real Windows Printer Properties/Printing Preferences verification failed.' }

dotnet publish '.\driver-core\tests\XpsPipelineSmoke\XpsPipelineSmoke.csproj' -c Release -r win-x64 --self-contained true -o '.\artifacts\HOSACO-XpsPipelineSmoke'
if ($LASTEXITCODE -ne 0) { throw 'GDI/XPS smoke utility publish failed.' }
$smoke = (Resolve-Path '.\artifacts\HOSACO-XpsPipelineSmoke\HOSACO-XpsPipelineSmoke.exe').Path
$gdiQueue = 'HOSACO HC-630 (GDI File Output Test V1.6.6)'
Add-Printer -Name $gdiQueue -DriverName $queueInfo.DriverName -PortName $port -PrintProcessor WinPrint -Datatype 'NT EMF 1.008' -ErrorAction Stop
# The queue above uses the current V1.6.6 driver package downloaded from this
# workflow run, including its current XPS filter. The historical V1.3.1.1
# package is installed on a separate V1.2 queue only; it is not the GDI test queue.
# Therefore this queue must satisfy the current-head relative PDL contract.
& $smoke --gdi-native-pdl-smoke $gdiQueue $capture
if ($LASTEXITCODE -ne 0) { throw 'Native GDI/HP-GL smoke failed.' }
Copy-Item $capture (Join-Path $runtime 'Production-GDI-HPGL.prn') -Force
Remove-Printer -Name $gdiQueue -ErrorAction SilentlyContinue
if (Test-Path $capture) { Remove-Item $capture -Force }
# This queue was created from the current V1.6.6 package produced by this exact
# workflow run; its XPS filter must satisfy the current-head relative PDL contract.
& $smoke --pathgeometry-property-smoke $queue $capture
if ($LASTEXITCODE -ne 0) { throw 'Production XPS PathGeometry smoke failed.' }
Copy-Item $capture (Join-Path $runtime 'Production-XPS-PathGeometry.prn') -Force

@(
 'PASS: signed package was registered and existing Local Port RAW queue preserved.'
 'PASS: ERROR_INVALID_NAME fallback updated existing HOSACO driver.'
 "PASS: installed HOSACOUI-V166-*.dll SHA256=$actual"
 'PASS: all four native HOSACO Printer Properties pages were opened and captured.'
 'PASS: isolated Local Port file capture only; no COM opened; no serial data sent; no physical plotter used.'
 'GDI: native GDI/HP-GL payload captured in CI; this does not assert resolution of prior FreeHand-specific Form Feed-only behaviour.'
 'XPS: PathGeometry payload captured through the production XPS pipeline.'
) | Set-Content '.\artifacts\installer-api-smoke.txt' -Encoding UTF8

$shots = Join-Path $PWD 'artifacts\HOSACO-ControlCenter-Screenshots'
New-Item -ItemType Directory -Force -Path $shots | Out-Null
$shot = Start-Process $exe -ArgumentList @('--capture-ui-screenshots','--screenshots-dir',$shots) -Wait -PassThru
if ($shot.ExitCode -ne 0) { throw 'Control Center UI screenshot capture failed.' }
$images = @(Get-ChildItem $shots -Filter '*.png' -File)
if ($images.Count -ne 16 -or ($images | Where-Object Length -lt 10000)) { throw "Expected 16 valid English/Persian and compact UI images; found $($images.Count)." }
Compress-Archive -Path (Join-Path $shots '*') -DestinationPath '.\artifacts\HOSACO-ControlCenter-Screenshots.zip' -Force

$dist = '.\artifacts\HOSACO-HC630-V1.6.7-Windows-x64'
if (Test-Path -LiteralPath $dist) { Remove-Item -LiteralPath $dist -Recurse -Force }
New-Item -ItemType Directory -Force -Path $dist | Out-Null
Copy-Item $exe (Join-Path $dist 'HOSACO-HC630-V1.6.7-Setup.exe') -Force

# Ship the same safe, offline capture helpers used by CI so the target Windows
# 11 machine can produce genuine FreeHand and Illustrator SPL/SHD evidence.
$captureTools = Join-Path $dist 'Capture-Tools'
New-Item -ItemType Directory -Force -Path $captureTools | Out-Null
foreach ($captureTool in @(
  'New-FreeHandCaptureQueue.ps1',
  'Collect-PrintDiagnostics.ps1',
  'Run-PrinterProperties-Windows11.ps1',
  'Verify-PrinterProperties.ps1',
  'FREEHAND-CAPTURE-FA.md'
)) {
  $sourceTool = Join-Path $root (Join-Path 'tools\HOSACO-ControlCenter' $captureTool)
  if (-not (Test-Path -LiteralPath $sourceTool -PathType Leaf)) {
    throw "Capture tool missing from release source: $sourceTool"
  }
  Copy-Item -LiteralPath $sourceTool -Destination (Join-Path $captureTools $captureTool) -Force
}

@(
  'HOSACO HC-630 Control Center 1.6.7 — Windows x64'
  'Driver/OEM preferences package: V1.6.6 / 1.6.6.0'
  ''
  'VISIBLE CHANGES'
  '- Material & Size now presents media width X and feed length Y in a dedicated two-column workspace.'
  '- HOSACO Custom Media Size is resizable and presents X and Y in separate side-by-side panels.'
  '- Applying custom media now marks the Windows property page as changed; the main printer-properties Apply/OK commits the pending X/Y dimensions.'
  '- Print Preview can load HOSACO-generated PLT/HPGL/PRN files and draw pen-down and pen-up paths; unsupported commands are called out as a partial preview.'
  '- The production printer queue uses WinPrint / NT EMF 1.008 for GDI applications such as FreeHand. The hidden offline File Output Test queue remains RAW for diagnostics only.'
  ''
  'PRINTER QUEUE IDENTITY'
  'The combined installer is Control Center 1.6.7 and includes the unchanged HOSACO HC-630 Independent V1.6.6 driver package. It creates a distinct queue named HOSACO HC-630 (Independent V1.6.6) and does not replace the previous V1.2 queue or silently reuse its old settings.'
  'After installation, select the new V1.6.6 driver queue in FreeHand or the application print dialog before printing. Control Center itself is version 1.6.7.'
  ''
  'PREVIEW SCOPE'
  'The Control Center can open supplied HOSACO PLT/HPGL/PRN files. For a captured print job, the matching PRN.preview-metadata.json sidecar carries the retained Windows job DEVMODE media dimensions, offsets, rotation and mirror settings; the preview uses that job media size and shows the captured offsets. The PDL coordinates already contain the driver transforms. This is a preview of submitted driver output, not a live preview of an unsent CAD document.'
  ''
  'APPLYING CUSTOM DIMENSIONS TO A PRINT JOB'
  '1. Open Windows Printer Properties for the HOSACO HC-630 queue.'
  '2. Select HOSACO Paper/Quality and open Custom Size.'
  '3. Enter Media Width X and Feed Length Y (mm), then click Apply or OK in the custom-size dialog.'
  '4. Click Apply or OK in the main Windows printer-properties window. The CI regression test verifies this PSN_APPLY path.'
  ''
  'CONTROL CENTER DEFAULTS AND SAVED PRESETS'
  'Values on the Control Center Material & Size page are reusable defaults. They do not replace the per-document Custom Size action above.'
  'Named custom-media presets are saved in the current Windows user profile.'
  ''
  'REAL APPLICATION CAPTURE TOOLS'
  'Capture-Tools\\New-FreeHandCaptureQueue.ps1 creates a temporary WinPrint / NT EMF 1.008 queue for FreeHand or Illustrator and preserves the raw Windows spool input where available.'
  'Run PowerShell as Administrator: Set-ExecutionPolicy -Scope Process Bypass -Force'
  'FreeHand capture: .\\Capture-Tools\\New-FreeHandCaptureQueue.ps1 -Action Setup -ApplicationName FreeHand'
  'Illustrator capture: .\\Capture-Tools\\New-FreeHandCaptureQueue.ps1 -Action Setup -ApplicationName Illustrator'
  'After printing once to the named temporary Capture queue, run -Action Check with the Session JSON path shown by Setup. The helper does not use or change the physical COM port.'
  'The ZIP should contain PRN (if rendered), its .preview-metadata.json sidecar when one unambiguous retained job exposes valid OEM DEVMODE data, Raw-Spool SPL/SHD, PrintService-Diagnostics.txt, HOSACO-Logs and the Session JSON. CI capture gates require a valid job metadata sidecar for synthetic GDI jobs. Print content may be confidential; inspect files before sharing.'
  ''
  'WINDOWS 11 CUSTOM MEDIA ACCEPTANCE'
  'Run PowerShell as Administrator in the signed-in Windows 11 desktop session. The acceptance helper opens Printer Properties, applies the requested X/Y, and reads back the saved DEVMODE; it does not submit a print job or send data to COM.'
  '.\\Capture-Tools\\Run-PrinterProperties-Windows11.ps1 -QueueName "HOSACO HC-630 (Independent V1.6.6)" -MediaWidthMm 63 -FeedLengthMm 100'
  '.\\Capture-Tools\\Run-PrinterProperties-Windows11.ps1 -QueueName "HOSACO HC-630 (Independent V1.6.6)" -MediaWidthMm 123 -FeedLengthMm 4567'
  'Each run creates an evidence folder and ZIP on the Desktop. Review windows11-launch-report.txt and printer-properties-runtime-test.txt for RESULT: PASS.'
  ''
  'SECURITY AND TEST SCOPE'
  'The package uses a locally issued self-signed test-signing certificate. It is not Microsoft WHQL or a commercially trusted publisher signature.'
  'Windows CI validates software printing via temporary Local File Ports. No physical HC-630 or COM9 device was opened or sent commands during CI.'
  'Physical output, COM-port communication, and calibration must still be checked on the target HC-630 before production use.'
) | Set-Content -LiteralPath (Join-Path $dist 'INSTALL-INFO.txt') -Encoding UTF8

# The executable already embeds all eight package resources. Keep a matching
# external DriverPackage folder for manual inspection / alternative deployment.
# It must be copied from this exact build so its certificate matches the EXE.
$releaseDriver = Join-Path $dist 'DriverPackage'
Copy-Item $pkg $releaseDriver -Recurse -Force
$gpdDiagnostic = Join-Path $releaseDriver 'gpdparse.log'
if (Test-Path -LiteralPath $gpdDiagnostic) { Remove-Item -LiteralPath $gpdDiagnostic -Force }

$requiredReleaseFiles = @(
  'HOSACO-HC630-V3.inf',
  'HOSACO-HC630-V3.cat',
  'HOSACO-HC630-V3.gpd',
  'HOSACO-HC630-pipelineconfig.xml',
  'HOSACO-HC630-V3.ini',
  $uiFileName,
  'HOSACO-HC630-TestSigning.cer',
  'amd64\HOSACOFilter.dll'
)
foreach ($relative in $requiredReleaseFiles) {
  if (-not (Test-Path -LiteralPath (Join-Path $releaseDriver $relative) -PathType Leaf)) {
    throw "Required release driver file missing: $relative"
  }
}
$actualReleaseFiles = @(Get-ChildItem -LiteralPath $releaseDriver -File -Recurse)
if ($actualReleaseFiles.Count -ne $requiredReleaseFiles.Count) {
  throw "Release DriverPackage contains unexpected files: expected $($requiredReleaseFiles.Count), found $($actualReleaseFiles.Count)."
}

# Check that the loose certificate and the embedded resource are identical.
$releaseCertHash = (Get-FileHash (Join-Path $releaseDriver 'HOSACO-HC630-TestSigning.cer') -Algorithm SHA256).Hash
$embeddedCertHash = (Get-FileHash $certPath -Algorithm SHA256).Hash
if ($releaseCertHash -ne $embeddedCertHash) {
  throw "Release certificate mismatch: external=$releaseCertHash embedded=$embeddedCertHash"
}

$requiredCaptureTools = @(
  'Capture-Tools\New-FreeHandCaptureQueue.ps1',
  'Capture-Tools\Collect-PrintDiagnostics.ps1',
  'Capture-Tools\Run-PrinterProperties-Windows11.ps1',
  'Capture-Tools\Verify-PrinterProperties.ps1',
  'Capture-Tools\FREEHAND-CAPTURE-FA.md'
)
foreach ($relative in $requiredCaptureTools) {
  if (-not (Test-Path -LiteralPath (Join-Path $dist $relative) -PathType Leaf)) {
    throw "Required real-application capture tool missing from release: $relative"
  }
}
foreach ($scriptName in @(
  'New-FreeHandCaptureQueue.ps1',
  'Collect-PrintDiagnostics.ps1',
  'Run-PrinterProperties-Windows11.ps1',
  'Verify-PrinterProperties.ps1'
)) {
  $scriptPath = Join-Path $captureTools $scriptName
  $tokens = $null
  $errors = $null
  [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors) | Out-Null
  if ($errors.Count -gt 0) {
    throw "Packaged capture script failed its final parser check: $scriptName"
  }
}

Compress-Archive -Path (Join-Path $dist '*') -DestinationPath '.\artifacts\HOSACO-HC630-V1.6.7-Windows-x64.zip' -Force
Get-FileHash '.\artifacts\HOSACO-HC630-V1.6.7-Windows-x64.zip' -Algorithm SHA256
Remove-Printer -Name $queue -ErrorAction SilentlyContinue
Remove-Printer -Name $legacyQueue -ErrorAction SilentlyContinue
Remove-PrinterPort -Name $port -ErrorAction SilentlyContinue
