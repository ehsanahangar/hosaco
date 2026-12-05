# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Verified state
- V1.3.1 still is not an accepted/releasable package. Do not send the user a download or request install.
- Actual Windows Server 2022 Printing Preferences dialog displayed and captured all three custom pages: Paper/Quality, Layout, Advanced.
- OEM UI call trace confirms DLL load, class factory, GetInfo, and DocumentPropertySheets callbacks.
- Actual Device Properties page remains unverified. A prior native PrinterProperties call with a valid OpenPrinterW handle returned FALSE while GetLastError remained 0; therefore no conclusion can be drawn about whether DevicePropertySheets itself is broken.
- The previous diagnostic harness also had a self-copy bug when it attempted to Copy-Item its log into the same output directory. That line is removed.

## Current Device Properties diagnostic
- OpenPrinterW uses PRINTER_ACCESS_ADMINISTER and was confirmed successful.
- Next attempt supplies a valid desktop owner HWND from GetDesktopWindow to PrinterProperties instead of HWND=NULL.
- The helper logs the HWND, hPrinter, BOOLEAN result, and immediate GetLastError before any other API calls.
- Parent UI test observes the modal dialog, checks HOSACO Device, captures its real screenshot, and reads the helper log directly without self-copying.
- If PrinterProperties still returns FALSE, compare with PrintUIEntry /p and use PrintService events. Do not claim DevicePropertySheets is called unless OEMUI trace contains it.

## Release gate
- Printer Properties must display HOSACO Device in the real Windows dialog.
- Printing Preferences must display HOSACO Paper/Quality, HOSACO Layout, HOSACO Advanced.
- Four real Windows screenshots and PASS report required before ZIP/Setup publication.
- No package if any test fails or if GUI cannot be opened.
- Use only isolated CI Local Port file capture. No COM9, SerialPort.Open/Write, pen test, physical print, or motion.
- Keep speed/force disabled; GDI issue remains separate and unresolved.