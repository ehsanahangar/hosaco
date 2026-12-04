# HOSACO Printer Properties — runtime validation checkpoint (2026-12-04)

## Confirmed document UI
- On Windows Server 2022, the actual Printing Preferences window displayed all three custom pages: HOSACO Paper/Quality, HOSACO Layout, HOSACO Advanced.
- Runtime screenshots were captured from the real Windows dialog.
- OEM DLL trace confirms DocumentPropertySheets is called.

## Device Properties gap
- PrintUIEntry /p showed only standard tabs and did not invoke DevicePropertySheets.
- A second attempt using native winspool.drv PrinterProperties(HWND,HANDLE) did not produce a visible device property dialog. The child helper initially used OpenPrinterW with NULL defaults; that requests default PRINTER_ACCESS_USE, which may not grant the access required for device properties.
- Next diagnostic helper now opens the isolated CI queue with PRINTER_ACCESS_ADMINISTER and logs each operation: P/Invoke load, OpenPrinterW result, PrinterProperties result/Win32 error, and ClosePrinter.
- Parent test now reports child exit code and includes helper diagnostic log, rather than waiting blindly 35 seconds.
- Do not infer the DevicePropertySheets callback failure from a helper that did not open the dialog. Determine the native API error first.
- If PrinterProperties opens after admin access, verify HOSACO Device tab and callback trace. If it returns FALSE, capture Win32 error. If it opens but no callback occurs, then investigate Unidrv device-property routing and GPD printer-property features.

## Release gate
- V1.3.1 remains rejected; never request user download/reinstall.
- Before any distribution, require the actual native Printer Properties sheet to display HOSACO Device and the actual Printing Preferences sheet to display Paper/Quality, Layout and Advanced. Capture all four real screenshots and a PASS runtime report.
- No package release if any tab is absent.
- Only an isolated Local Port file-capture queue in CI. No COM9, serial open/write, pen test, physical printing or motion.
- Speed/Force remain disabled. GDI path remains a separate known failure/unknown and is not claimed fixed by UI work.
