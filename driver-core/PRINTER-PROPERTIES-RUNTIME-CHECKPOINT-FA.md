# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47470039856
- Native OEM UI DLL compiled; static identity checks passed; signed package was re-cataloged; self-contained Control Center EXE published.
- Package registration and isolated Local Port queue setup passed in this run.
- Actual Printing Preferences window displayed and captured all three custom pages: Paper/Quality, Layout, Advanced.
- Device test still failed: OpenPrinterW(PRINTER_ALL_ACCESS) and WinForms owner HWND creation succeeded, but winspool.drv!PrinterProperties returned FALSE with immediate GetLastError=0.
- OEMUI trace confirms DocumentPropertySheets for the three document tabs; DevicePropertySheets was not called.
- The installed driver metadata and UI DLL were present. The failure shows the native PrinterProperties API launcher is not a reliable UI automation entry point on this Windows Server 2022 runner.

## Current release-gate change
- Launch printer-level Device Properties through the same documented shell route used by Windows: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".
- Before opening the window, verify the installed DataFile GPD (not merely source GPD) contains the signed HOSACOControllerProfile with FeatureType=PRINTER_PROPERTY.
- Wait for the real printer Properties window, inspect all tabs with UI Automation, capture HOSACO Device screenshot, and require OEMUI-runtime.log to contain IPrintOemUI::DevicePropertySheets.
- Do not accept a generic Windows properties sheet without the HOSACO Device page. Do not treat the API BOOL failure as evidence the GPD hypothesis failed until the real UI route is tested.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.
