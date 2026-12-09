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

# DllGetClassObject runs after LoadLibrary has returned and before the spooler
# host can create OEM property-sheet pages. HOSACOUI.def exports this entry
# point under the internal name HosacoDllGetClassObject, so locate that
# function by name regardless of declaration style and register the preview
# class at the top of its body, outside the loader lock.
$signatureMatch = [regex]::Match($ui, '(?m)^[^\r\n]*\bHosacoDllGetClassObject\s*\([^;{]*\)\s*\{')
if (-not $signatureMatch.Success) {
    throw 'HosacoDllGetClassObject insertion point was not found.'
}

if ($ui -notmatch 'Preview canvas registration succeeded before OEM property-sheet creation') {
    # DllGetClassObject is shared by the UI plugin and the spooler-side
    # IPrintOemPrintTicketProvider, so registration is best-effort here.
    $signature = $signatureMatch.Value.TrimEnd()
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
        // Non-fatal by design: failing DllGetClassObject here would also
        // break the spooler-side PrintTicket provider activation.
    }
"@
    $insertAt = $signatureMatch.Index
    $ui = $ui.Substring(0, $insertAt) + $registration.TrimEnd() + $ui.Substring($insertAt + $signatureMatch.Length)
}

# Downgrade any earlier fatal registration failure to a traced, non-fatal
# one. DllGetClassObject also activates the spooler-side
# IPrintOemPrintTicketProvider, where a usable window station is not
# guaranteed; a fatal HRESULT there would break PrintTicket merge in the
# print pipeline (priority 6 regression risk).
$newline = if ($ui.Contains("`r`n")) { "`r`n" } else { "`n" }
$fatalPattern = 'return HRESULT_FROM_WIN32\(previewRegistrationError != ERROR_SUCCESS\r?\n[ \t]*\? previewRegistrationError : ERROR_CLASS_DOES_NOT_EXIST\);'
$nonFatalLines = @(
    '// Non-fatal by design: DllGetClassObject also activates the',
    '        // spooler-side IPrintOemPrintTicketProvider, where a usable window',
    '        // station is not guaranteed. Failing activation here would break',
    '        // PrintTicket merge in the print pipeline; the preview page',
    '        // simply fails to create when the class is unavailable.'
)
$nonFatalReplacement = $nonFatalLines -join $newline
if ($ui -match $fatalPattern) {
    $ui = [regex]::Replace($ui, $fatalPattern, $nonFatalReplacement, 1)
}
if ($ui -match 'HRESULT_FROM_WIN32\(previewRegistrationError') {
    throw 'Fatal preview registration failure remains in HOSACOUI.cpp.'
}
if ($ui -notmatch 'Non-fatal by design') {
    throw 'Non-fatal preview registration rationale is absent from HOSACOUI.cpp.'
}

# The project file already defines UNICODE, _UNICODE and WIN32_LEAN_AND_MEAN.
# Removing the duplicated in-source defines clears the C4005 redefinition
# warnings. NOMINMAX is not defined by the project and must stay in source.
$ui = [regex]::Replace($ui, '(?m)^#define (UNICODE|_UNICODE|WIN32_LEAN_AND_MEAN)\r?\n', '', 3)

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
Select-String -Path $uiPath -Pattern 'Non-fatal by design'
Select-String -Path $canvasPath -Pattern 'ERROR_CLASS_ALREADY_EXISTS'
