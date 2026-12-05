# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47471350464
- OEM plug-in build, signing, static identity checks, Control Center EXE publish and app UI verification passed.
- Real Windows Preferences still displayed HOSACO Paper/Quality, HOSACO Layout and HOSACO Advanced.
- Device Properties still showed only standard tabs. The trace proves Unidrv requested helper interfaces and PublishDriverInterface was called, but IPrintOemUI::DevicePropertySheets was not called.
- GPD feature anchor was installed, but adding it alone did not expose a printer property sheet.
- Driver metadata showed DataFile=HOSACO-HC630-V3.gpd, ConfigFile=unidrvui.dll, and CoreDriverDependencies for Unidrv and XPSDrv.
- Comparing package INFs revealed a specific missing section: generic Unidrv reference INF included `UNIDRV.OEM,UNIDRV_DATA`, while the production XPSDrv INF included only `UNIDRV.OEM` for the Unidrv core driver.

## New experiment
- Before re-cataloging/signing the staged production INF, safely add `UNIDRV_DATA` to the Unidrv CoreDriverSections entry. Microsoft’s CoreDriverSections documentation gives this exact pairing for package-aware Unidrv drivers.
- Preserve XPSDRV.OEM and XPSGPD.OEM under the XPSDrv core GUID.
- Assert the final modified INF line and sign the catalog only after the INF and GPD changes.
- Runtime gate remains unchanged: actual Windows must display HOSACO Device and log DevicePropertySheets; no generic tab-only pass.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.