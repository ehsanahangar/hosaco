# HOSACO Printer Properties — runtime-validation checkpoint (2026-12-04)

## Status
- V1.3.1 is not an accepted release.
- First real Windows 2022 UI runtime test opened Device Properties. UI Automation observed only General, Sharing, Ports, Advanced, Color Management and Security. HOSACO Device was absent.
- The test stopped at the first failure, so per-document pages have not yet been assessed independently.
- CI installer created and verified the Local Port queue successfully. No COM/serial/physical test occurred.
- Keep release blocked; do not send the user another installer.

## Evidence
- Run 47369610074, commit 003c7fb2b260f0a6a85f25bf0aa4f526a1748877.
- Runtime artifact 15858582269, HOSACO-PrinterProperties-Runtime-Test.
- Get-PrinterDriver confirmed the registered driver points to ConfigFile=unidrvui.dll, DataFile=HOSACO-HC630-V3.gpd, Driver=mxdwdrv.dll and DependentFiles includes HOSACO-HC630-V3.ini and HOSACOUI.dll.
- Driver registry key confirms Version-3 package, InfPath in DriverStore, and DriverVer 1.3.1.0.
- Therefore this is not simply an absent DLL or missing dependent-file registration. The UI plug-in callback/loader path must be instrumented.

## Next diagnostics
- OEM UI DLL now logs DllGetClassObject, GetInfo, DevicePropertySheets and DocumentPropertySheets calls to %ProgramData%\\HOSACO\\HC-630\\Logs\\OEMUI-runtime.log (outside DllMain).
- UI runtime test now opens Device Properties and Document Properties independently even if the first misses tabs. It records standard/available tabs, captures screenshots of each real property sheet, and includes the plugin trace in its report.
- Keep the correction to GetInfo null-buffer size-query: return S_OK and required size, per Microsoft documentation.
- If no plugin trace is produced, investigate Unidrv OEM INI discovery / load sequence and COM class factory.
- If GetInfo trace exists but the relevant callbacks do not, inspect COM interface negotiation and driver UI call path.
- If callbacks are invoked but pages absent, inspect CPSUI page-add parameters and callback state.
- Capture PrintService/Admin and Operational events as supporting evidence.

## Release gate
- Device Properties must contain HOSACO Device.
- Printing Preferences must contain Paper/Quality, Layout and Advanced.
- Four real Windows screenshots and a PASS runtime report are mandatory before packaging.
- If GUI environment does not expose pages, fail packaging.
- Preserve printer queue identity/port/processor/datatype. COM9 blocked. No SerialPort open/write, no pen-test execution, no physical movement.
- Speed/Force stay disabled. Do not claim GDI is fixed by a UI-only pass.
