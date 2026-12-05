# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47468652918
- Build of the native OEM UI DLL, identity checks, package re-catalog/signing, and self-contained Control Center publish all passed.
- Mandatory runtime gate failed at the Device Properties open step; consequently final screenshots, installation ZIP assembly, and final artifact upload were skipped.
- Runtime evidence artifact 15910388551 confirms OpenPrinterW succeeded but PrinterProperties returned FALSE with immediate GetLastError=0.
- OEMUI-runtime.log confirms DllGetClassObject and IPrintOemUI::GetInfo were called; DocumentPropertySheets was called for the three custom document tabs. DevicePropertySheets was not called in this attempt.
- The previous owner HWND was GetDesktopWindow (HWND 0x10010), which is a desktop window, not an application-owned top-level window.

## Next diagnostic change
- Use PRINTER_ALL_ACCESS (0x000F000C) instead of ADMINISTER-only on OpenPrinterW.
- Create a real WinForms top-level owner HWND on the helper's STA thread and keep it alive throughout the synchronous PrinterProperties call.
- Capture the HWND, visibility, BOOL return, and immediate GetLastError in the helper log.
- Preserve the no-self-copy diagnostic path.
- This is a diagnostic attempt, not a confirmed fix. Do not mark Device Properties fixed unless the live Windows dialog displays HOSACO Device and DevicePropertySheets is logged.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.
