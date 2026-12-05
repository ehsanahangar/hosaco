# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47469064432
- Build of the native OEM UI DLL, identity checks, package re-catalog/signing, and self-contained Control Center publish all passed.
- Mandatory runtime gate failed at the Device Properties open step; consequently final screenshots, installation ZIP assembly, and final artifact upload were skipped.
- Runtime evidence artifact 15910917942 confirms OpenPrinterW(PRINTER_ALL_ACCESS) succeeded, a real WinForms owner HWND was created, but PrinterProperties returned FALSE with immediate GetLastError=0.
- OEMUI trace confirms GetInfo and DocumentPropertySheets for the document tabs. DevicePropertySheets was not called.
- The staged baseline Unidrv GPD has InputBin, Resolution, PaperSize and Orientation features only. No feature is explicitly printer-sticky. Microsoft documents that the default FeatureType for standard GPD features is DOC_PROPERTY unless otherwise specified, while PRINTER_PROPERTY features belong on the printer property sheet.

## New GPD-level hypothesis and experiment
- The missing printer-sticky feature likely causes Unidrv's base DrvDevicePropertySheets path to omit the device sheet, so CPSUI never reaches the OEM DevicePropertySheets extension.
- The V1.3.1 build workflow now appends a harmless, single-option HOSACOControllerProfile with FeatureType=PRINTER_PROPERTY to the staged V3 GPD before re-cataloging/signing.
- The single option has no printer command; it only creates a printer-level Device Settings item while the real user-facing controls remain in the HOSACO Device OEM page.
- The GPD is signed after modification. Runtime validation must confirm that PrinterProperties opens, IPrintOemUI::DevicePropertySheets is traced, and the actual HOSACO Device tab appears.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.
