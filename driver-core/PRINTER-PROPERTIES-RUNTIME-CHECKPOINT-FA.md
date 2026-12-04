# HOSACO Printer Properties — runtime validation checkpoint (2026-12-04)

## Confirmed runtime evidence
- V1.3.1 remains rejected for release; never ask the user to download/reinstall it.
- Windows Server 2022 runner created the isolated Local Port file-capture queue successfully; Add-PrinterDriver fallback registered the signed package after InstallPrinterDriverFromPackage returned ERROR_INVALID_NAME.
- The live Windows Printing Preferences window showed all three custom tabs: HOSACO Paper/Quality, HOSACO Layout, HOSACO Advanced.
- Real screenshots were captured from the visible Windows dialog, not a mockup or Control Center screenshot.
- The live Windows Printer Properties window opened by PrintUIEntry /p showed only General, Sharing, Ports, Advanced, Color Management, Security. HOSACO Device was absent.
- OEM DLL trace proves the DLL is loaded and DocumentPropertySheets is called for document preferences. No DevicePropertySheets event appeared during the PrintUIEntry /p route.
- Therefore the remaining problem is isolated to the device-level properties route / DevicePropertySheets invocation. Document custom pages are not the cause.

## Microsoft API path test
- The next runtime test opens the device-level sheet using the documented native PrinterProperties(HWND, HANDLE) API after OpenPrinterW, rather than using the shell PrintUIEntry /p route.
- This distinguishes a shell route limitation from a missing device-properties callback.
- The native API helper uses only the CI-created local file-capture queue. It performs no print operation and touches no serial or physical device.
- If DevicePropertySheets still is not called, use the OEMUI trace and PrintService events to inspect Unidrv's DrvDevicePropertySheets handoff and configuration.
- If callback is called, record PROPSHEETUI_INFO.Reason, Version, lParamInit, OEMUIPSPARAM.cbSize, pPrinterName, and pfnComPropSheet, then log CPSFUNC_ADD_PROPSHEETPAGE result and page handle.

## Mandatory release gate
- Actual native PrinterProperties window must display HOSACO Device.
- Actual Printing Preferences window must display Paper/Quality, Layout and Advanced.
- Capture four real screenshots and a PASS report.
- If any page is absent, CI must fail and no Setup/distribution ZIP may be built or presented.
- Preserve approved UI design, per-job media sizes, queue identity, port, WinPrint/RAW. Speed/Force remain disabled.
- No COM9, SerialPort.Open/Write, pen test execution, physical printing, or movement command.
- UI pass does not claim GDI path is fixed; GDI remains unverified/failed as documented.