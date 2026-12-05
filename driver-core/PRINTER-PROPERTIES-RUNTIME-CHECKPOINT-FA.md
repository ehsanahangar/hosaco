# HOSACO Printer Properties — runtime validation checkpoint (2026-12-05)

## Latest real Windows runtime result — run 47470919663
- Native OEM UI DLL, signed package, and self-contained Control Center EXE all built successfully.
- Real Windows Preferences still showed all three custom pages; actual Device Properties showed only standard Windows tabs. HOSACO Device remained missing.
- Crucial new trace: Unidrv now calls GetInfo mode 5 and PublishDriverInterface after mode 5 was implemented. Therefore the helper-interface request fix is confirmed; it is not the final Device-page fix.
- The GPD printer-sticky feature exists in the installed GPD but it still has no CmdSelect command. WDK GPDCheck was not run against the patched GPD in this release workflow.

## Current experiment
- Add a valid empty CmdSelect command to the single-option HOSACOControllerProfile, following the GPD no-op pattern already used for CustomSize and Orientation. This emits no device-specific byte sequence.
- Require WDK GPDCheck to parse the actual staged/modified production GPD before catalog signing.
- Preserve the Unidrv helper interface request and real PrintUIEntry /p device UI route.
- Correct the native verifier so a failing helper-interface GetInfo assertion cannot be overwritten by the later DevMode test call.
- Next runtime evidence must show IPrintOemUI::DevicePropertySheets reason=0 and the actual HOSACO Device tab; compile and static checks alone do not satisfy the gate.

## Release gate and safety
- Require four real Windows screenshots: HOSACO Device, Paper/Quality, Layout, Advanced.
- Require successful installation-package registration and isolated Local Port file-output queue.
- No final ZIP/Setup publication if any runtime gate fails.
- No COM9, SerialPort.Open/Write, pen test, physical print, or motion command.
- Speed/Force remain disabled. GDI issue remains separate and unresolved.