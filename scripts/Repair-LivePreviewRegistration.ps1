$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$uiPath = Join-Path $root 'driver-core/windows-ui/HOSACOUI.cpp'
$canvasPath = Join-Path $root 'driver-core/windows-ui/PdlPreviewCanvas.cpp'

$ui = [IO.File]::ReadAllText($uiPath)
$canvas = [IO.File]::ReadAllText($canvasPath)

if ($ui -notmatch '#include "PdlPreviewCanvas.hpp"') {
    $needle = '#include "resource.h"'
    if (-not $ui.Contains($needle)) { throw 'HOSACOUI include insertion point was not found.' }
    $ui = $ui.Replace($needle, "$needle`r`n#include `"PdlPreviewCanvas.hpp`"")
}

# DllGetClassObject runs after LoadLibrary has returned and before Unidrv can
# create OEM property-sheet pages. Register the resource control here instead
# of from a translation-unit constructor under loader lock.
$signatures = @(
    'STDAPI DllGetClassObject(REFCLSID classId, REFIID interfaceId, void** object) {',
    'HRESULT __stdcall DllGetClassObject(REFCLSID classId, REFIID interfaceId, void** object) {'
)
$signature = $signatures | Where-Object { $ui.Contains($_) } | Select-Object -First 1
if (-not $signature) { throw 'DllGetClassObject insertion point was not found.' }

if ($ui -notmatch 'Preview canvas registration succeeded before OEM property-sheet creation') {
    $registration = @"
$signature
    SetLastError(ERROR_SUCCESS);
    const bool previewRegistered = hosaco::ui::RegisterPdlPreviewCanvas(g_instance);
    const DWORD previewRegistrationError = previewRegistered ? ERROR_SUCCESS : GetLastError();
    TraceOemUi(previewRegistered
        ? L"Preview canvas registration succeeded before OEM property-sheet creation."
        : L"Preview canvas registration failed before OEM property-sheet creation.");
    if (!previewRegistered) {
        wchar_t previewTrace[192]{};
        StringCchPrintfW(previewTrace, ARRAYSIZE(previewTrace),
            L"Preview canvas registration Win32 error=%lu.", previewRegistrationError);
        TraceOemUi(previewTrace);
        return HRESULT_FROM_WIN32(previewRegistrationError != ERROR_SUCCESS
            ? previewRegistrationError : ERROR_CLASS_DOES_NOT_EXIST);
    }
"@
    $ui = $ui.Replace($signature, $registration.TrimEnd())
}

# Remove every known form of static USER32 registration. This operation is
# idempotent and intentionally fails if a stale registrar symbol survives.
$autoPatterns = @(
    '(?s)struct\s+AutomaticRegistrar\s*\{.*?\};\s*(?:const\s+)?AutomaticRegistrar\s+[^;]+;',
    '(?s)struct\s+CanvasClassAutoRegistration\s*\{.*?\};\s*(?:const\s+)?CanvasClassAutoRegistration\s+[^;]+;'
)
foreach ($pattern in $autoPatterns) {
    $canvas = [regex]::Replace($canvas, $pattern, '', 1)
}
if ($canvas -match 'AutomaticRegistrar|CanvasClassAutoRegistration') {
    throw 'Static preview auto-registration remains after repair.'
}

if ($canvas -notmatch 'ERROR_CLASS_ALREADY_EXISTS') {
    throw 'Existing-class ownership validation is absent from PdlPreviewCanvas.cpp.'
}
if ($canvas -notmatch 'existing\.hInstance\s*==\s*instance' -or
    $canvas -notmatch 'existing\.lpfnWndProc\s*==\s*CanvasProc') {
    throw 'Existing preview class ownership is not validated.'
}

[IO.File]::WriteAllText($uiPath, $ui, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($canvasPath, $canvas, [Text.UTF8Encoding]::new($false))

Write-Host 'Preview registration repair applied.'
Select-String -Path $uiPath -Pattern 'Preview canvas registration'
Select-String -Path $canvasPath -Pattern 'ERROR_CLASS_ALREADY_EXISTS'
