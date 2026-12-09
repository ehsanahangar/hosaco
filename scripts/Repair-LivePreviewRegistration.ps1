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

# DllGetClassObject is invoked by COM after LoadLibrary has returned, so it is
# outside loader lock and precedes creation of OEM property-sheet pages.
$signature = 'STDAPI DllGetClassObject(REFCLSID classId, REFIID interfaceId, void** object) {'
if (-not $ui.Contains($signature)) {
    $signature = 'HRESULT __stdcall DllGetClassObject(REFCLSID classId, REFIID interfaceId, void** object) {'
}
if (-not $ui.Contains($signature)) { throw 'DllGetClassObject insertion point was not found.' }
if ($ui -notmatch 'Preview canvas registration (succeeded|failed)') {
    $registration = @"
$signature
    const bool previewRegistered = hosaco::ui::RegisterPdlPreviewCanvas(g_instance);
    TraceOemUi(previewRegistered
        ? L"Preview canvas registration succeeded before OEM property-sheet creation."
        : L"Preview canvas registration failed before OEM property-sheet creation.");
    if (!previewRegistered) return HRESULT_FROM_WIN32(GetLastError() ? GetLastError() : ERROR_CLASS_DOES_NOT_EXIST);
"@
    $ui = $ui.Replace($signature, $registration.TrimEnd())
}

# Remove the translation-unit static auto-registration object. Registration
# must not call USER32 from a global constructor while the DLL loader lock is held.
$autoPattern = '(?s)namespace\s*\{\s*struct\s+CanvasClassAutoRegistration\s*\{.*?\};\s*CanvasClassAutoRegistration\s+[^;]+;\s*\}\s*//\s*namespace'
if ($canvas -match $autoPattern) {
    $canvas = [regex]::Replace($canvas, $autoPattern, '', 1)
}
$autoPattern2 = '(?s)struct\s+CanvasClassAutoRegistration\s*\{.*?\};\s*(?:const\s+)?CanvasClassAutoRegistration\s+[^;]+;'
if ($canvas -match $autoPattern2) {
    $canvas = [regex]::Replace($canvas, $autoPattern2, '', 1)
}
if ($canvas -match 'CanvasClassAutoRegistration') { throw 'Static preview auto-registration remains after repair.' }

# Treat an already registered class as success even when it was registered by
# another plugin instance in the same host process.
$old = 'return RegisterClassExW(&windowClass) != 0;'
$new = @"
const ATOM atom = RegisterClassExW(&windowClass);
    if (atom != 0) return true;
    const DWORD error = GetLastError();
    if (error == ERROR_CLASS_ALREADY_EXISTS) {
        WNDCLASSEXW processClass{sizeof(processClass)};
        return GetClassInfoExW(nullptr, kPdlPreviewCanvasClass, &processClass) != FALSE;
    }
    return false;
"@.TrimEnd()
if ($canvas.Contains($old)) { $canvas = $canvas.Replace($old, $new) }
elseif ($canvas -notmatch 'ERROR_CLASS_ALREADY_EXISTS') { throw 'RegisterClassExW return statement was not found.' }

[IO.File]::WriteAllText($uiPath, $ui, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($canvasPath, $canvas, [Text.UTF8Encoding]::new($false))

Write-Host 'Preview registration repair applied.'
Select-String -Path $uiPath -Pattern 'Preview canvas registration'
Select-String -Path $canvasPath -Pattern 'ERROR_CLASS_ALREADY_EXISTS'
