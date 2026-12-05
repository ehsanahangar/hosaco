# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47470452742
- Build of OEM UI DLL, signed package, and self-contained Control Center EXE passed.
- Real Windows Device Properties window opened but contained only standard tabs; HOSACO Device was missing.
- Real Windows Printing Preferences contained all three custom pages and standard Layout/Paper/Quality.
- OEM UI trace shows Unidrv calls GetInfo with mode 5 (OEMGI_GETREQUESTEDHELPERINTERFACES), but the plug-in returned E_NOTIMPL because mode 5 was not implemented. DevicePropertySheets and PublishDriverInterface were never called.
- The previous PRINTER_PROPERTY feature in staged GPD was installed and validated, but did not make Unidrv dispatch DevicePropertySheets by itself.

## New evidence-led change
- Implement OEMGI_GETREQUESTEDHELPERINTERFACES and return OEMPUBLISH_IPRINTCOREHELPER as Microsoft specifies.
- Log PublishDriverInterface receipt and reject a null pointer.
- Extend HosacoVerifyPlugin so the returned helper-interface flag is exercised and verified.
- Keep the installed GPD feature anchor and the native PrintUIEntry /p route while validating whether Unidrv now publishes helper interfaces and dispatches DevicePropertySheets.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.