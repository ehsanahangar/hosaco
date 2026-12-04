# HOSACO HC-630 — Plotter Control Center 1.5.0

**Driver:** HOSACO HC-630 Independent V1.2  
**Developer:** Ehsan Ahangar  
**Website:** https://ashkghalam.ir

The Windows x64 Control Center opens in English (Latin) by default and includes a Persian language toggle. Its approved dashboard has five sections: Overview, Material & Size, Print Preview, Device & Port, and About. The driver package remains the independent V1.2 V3 XPSDrv package embedded in the executable.

## Approved dashboard and print workflow

- **Overview:** printer queue status, selected material, registered sheet size, mirror mode, device port, quick actions and release/safety information.
- **Material & Size:** editable width and length in millimetres, material workflow profile, mirror setting, custom Windows paper-form registration, and a direct link to native Printer Preferences.
- **Print Preview:** a labelled schematic sample of the configured sheet. It is not represented as a capture of the user's FreeHand artwork. The page links to FreeHand's real print preview and artwork-placement guide.
- **Device & Port:** printer queue inspection, CH341 serial-port selection, driver package inspection, explicit certificate consent and add-only installation/reuse.
- **About:** version, developer and website information.

## Paper size and actual print preview

The Control Center can register a custom Windows paper form using width and length in whole millimetres: width 30–630 mm and length 30–4980 mm. The resulting `HC630_widthxlength` form appears in the Windows Paper Size list for applications such as FreeHand. Matching existing forms are reused only when physical dimensions and printable margins match exactly; forms with differing values are not overwritten.

For direct job settings, open **Printer Preferences** from Material & Size. The native HOSACO preferences expose media width/length, margin and offsets, rotation, placement mode (start edge / center / fit to sheet), material profile and mirror output. These settings are passed through the driver's DEVMODE/PrintTicket provider.

FreeHand remains the application that previews the actual design. In FreeHand for Windows, open **File > Print**, select HOSACO HC-630, and use **Preview** for this non-PostScript printer. Choose Preview (not X-Box or Keyline). The gray outline represents the paper; the dotted rectangle represents the printable area. Drag artwork with the Hand cursor to position it for that print session. Choose any registered `HC630_...` form from FreeHand's Paper Size list. The Control Center preview is only a sheet/layout reference and never pretends to show the active FreeHand document.

The driver applies Mirror to final output. FreeHand preview is used for page size and artwork placement and may not depict the driver's post-preview mirror transform. Do not apply a second mirror/emulsion transform unless intentionally required.

## Installation and safety

- The main interface is for the hardware queue **HOSACO HC-630 (Independent V1.2)**. The offline File Output queue is reserved for engineering/CI and is not the normal/default queue exposed by the released Control Center.
- Existing matching HOSACO queues are reused without changing their port or WinPrint/RAW settings.
- When no matching HOSACO queue exists, Setup creates a separate Add-only queue. It never removes or rewrites unrelated printer queues, changes an existing printer port, or changes the existing WinPrint/RAW settings.
- If an existing same-named queue uses a different driver, port, print processor or datatype, Setup stops and explains the conflict rather than silently modifying it.
- COM9 is blocked by the application.
- The owner explicitly approves trust of the locally issued driver-signing certificate before driver installation. This certificate is self-signed; it is not Microsoft WHQL or a commercially trusted publisher signature.
- Speed and blade pressure remain unavailable until the HC-630 controller commands, units and safe operating ranges are documented.

## Errors and diagnostics

PowerShell and Windows printer-management failures are shown as short, localized messages. Full technical details are recorded in:

`%ProgramData%\HOSACO\HC-630\Logs\ControlCenter.log`



**Driver:** HOSACO HC-630 Independent V1.2  
**Developer:** Ehsan Ahangar  
**Website:** https://ashkghalam.ir

The released Windows x64 installer opens in English (Latin) and includes a Persian language toggle. It uses a guided six-screen wizard: welcome and package check, printer connection, paper/print settings, final review, live installation progress, and completion. The V1.2 production driver package remains embedded in the installer. Legacy V4 template material is diagnostic/development input only. No LibreCAD, HYCAD, Inkcut or separate design application is required at runtime.

## Released interface and installation

- The installer is a step-by-step wizard, not a single long Control Center page. Its four user decision steps are Welcome, Printer Connection, Paper and Print Settings, and Review and Install; installation progress and completion each have their own screen.
- The wizard shows the selected COM port, detected HOSACO queue, driver identity, local certificate notice, and a final summary before installation.
- The progress screen displays the Windows driver-staging/queue-creation status and diagnostic log. The completion screen confirms the outcome and provides a shortcut to Printer Properties.
- The Review page invokes the same production install routine directly; the hidden legacy button is not required for navigation.
- Responsive layout uses the full available window width in both English and Persian. Persian text is right-aligned without mirroring the complete form.
- Startup checks the embedded INF, GPD, CAT, pipeline configuration, local signing certificate and x64 XPS filter.
- The owner explicitly approves trust of the locally issued driver-signing certificate on the Welcome screen before driver installation. This certificate is self-signed; it is not Microsoft WHQL or a commercially trusted publisher signature.
- The main interface is for the hardware queue **HOSACO HC-630 (Independent V1.2)**. The offline File Output queue is reserved for automated CI and is not the normal/default queue exposed by the released Control Center.
- The Control Center reads the existing HOSACO queue and displays its driver and port. When the queue already matches the V1.2 driver, the selected port and WinPrint/RAW configuration, Setup reuses it without changing the queue or port.
- When no matching HOSACO queue exists, Setup creates a separate Add-only queue. It never removes or rewrites unrelated printer queues, changes an existing printer port, or changes the existing WinPrint/RAW settings.
- When an existing same-named queue uses a different driver, port, print processor or datatype, Setup stops and explains the conflict rather than silently modifying it.
- Repeating Setup against an already matching queue is an expected supported operation. CI runs Setup twice against the same temporary queue and verifies the second pass reuses the queue unchanged.
- COM9 is blocked by the application.

## Errors and diagnostics

PowerShell and Windows printer-management failures are shown as short, localized messages. Full technical details are recorded in:

`%ProgramData%\HOSACO\HC-630\Logs\ControlCenter.log`

The application no longer renders a raw multi-line PowerShell command or stack dump in the main window.

## Page setup, custom media and Mirror

Mirror output is enabled by default and can be switched on/off in Control Center. The setting is stored under ProgramData and read by the native XPS filter for each print job.

The Control Center can register a custom Windows paper form using width and length in whole millimetres: width 30–610 mm and length 30–4980 mm. The resulting `HC630_widthxlength` form appears in the Windows Paper Size list for applications such as FreeHand. Matching existing forms are reused only when physical dimensions and printable margins match exactly; forms with differing values are not overwritten.

Material profiles are workflow labels only. They do not issue commands to change material, speed, force or pressure. Speed and blade pressure remain unavailable until the HC-630 controller commands, units and safe operating ranges are documented.

## FreeHand preview and artwork placement

FreeHand remains the application that previews the actual design. In FreeHand for Windows, open **File > Print**, select HOSACO HC-630, and use **Preview** for this non-PostScript printer. Choose Preview (not X-Box or Keyline). The gray outline represents the paper; the dotted rectangle represents the printable area. Drag artwork with the Hand cursor to position it for that print session. Choose any registered `HC630_...` form from FreeHand's Paper Size list.

The driver applies Mirror to final output. FreeHand preview is used for page size and artwork placement and may not depict the driver's post-preview mirror transform. Do not apply a second mirror/emulsion transform unless intentionally required. Control Center provides the procedure; it does not pretend to display an actual FreeHand document preview.

## User hardware acceptance

The owner has confirmed a real HC-630 print, including correct head movement and drawing, for the hardware setup and jobs personally tested. This is the project's practical hardware acceptance. The released Control Center therefore does not expose a repeat motion-test button.

## Software validation

Production V3 XPSDrv GDI and WPF/XPS paths, the native installer and vector file-capture paths are validated in Windows 10/11 x64 CI. The CI itself uses Local File Ports only and never opens a COM port or moves a physical plotter.

The Setup Wizard / Control Center 1.3.0 release build and reinstall regression completed in [GitHub Actions Run #343](https://github.com/ehsanahangar/hosaco/actions/runs/47171502551), with both required Windows x64 jobs successful:
- ProtocolTests, XpsGeometryTests and XpsDirectWriteFontTests: 3/3 passed.
- Production V3 XPSDrv GDI and WPF/XPS pipelines: passed.
- Setup installed the CI file-capture queue and was then run again against the same queue and port. The second pass reused the existing queue without changing it: **PASS**.
- The second-pass queue check confirmed DriverName, PortName, PrintProcessor=WinPrint and Datatype=RAW were preserved.
- GDI PDL: 76 bytes; WPF/XPS PDL: 1309 bytes.
- XPS Path.Data/PathGeometry: 1284 bytes; PathFigure/Segments: 706 bytes.
- Simple BMP/LTR embedded-font Glyphs: passed (2648-byte PDL).

Some diagnostic V4 and V3 Unidrv/custom-GPD queue cases remain failed in the diagnostic smoke matrix. Those are not the production V3 XPSDrv path; the CI report retains the failures separately rather than representing all diagnostics as passed. The overall diagnostic queue-smoke file still reports FAIL even though the production V3 pipelines pass.

## Supported scope and limits

- Windows 10/11 x64 are validated targets. Windows 8/8.1 are not validated.
- The driver certificate is locally trusted/self-signed and not WHQL or commercially signed.
- XPS Glyphs are validated only for simple BMP/LTR text with embedded OpenType fonts. Complex shaping, multi-code-unit clusters and non-BMP text are not validated.
- Raster images, Brush/Resource rendering and resource-based Path.Data are not validated; unsupported XPS content must fail closed.
- EasySIGN's native Plotting workflow is separate from Windows Print and is not validated by these tests.
- COM9 remains blocked.


## Installer UI validation — 1.3.0

- Windows CI launches the built executable with `--verify-installer-ui` and verifies the six wizard screens, the initial Welcome page, the four-step progress indicator, and that the internal File Output option is not visible in the production UI.
- The UI verification does not install a driver, open a COM port, or send a command to the plotter.
- The installation operation remains the same production V3 XPSDrv installer flow; the UI change does not alter the V1.2 driver package identity or the existing-queue preservation rules.


## Release build and installer validation — Run #345

- Windows x64 CI: [Run #345](https://github.com/ehsanahangar/hosaco/actions/runs/47195365941) completed successfully, both required jobs passed.
- Native core automated tests: 3/3 passed.
- The production setup executable passed embedded-package verification and the new six-screen installer UI structure check.
- The installer file-port install smoke test passed. Repeating Setup against the same temporary HOSACO queue passed and preserved port, PrintProcessor and Datatype.
- Production V3 XPSDrv combined GDI and WPF/XPS pipeline passed. GDI produced 76-byte PDL; WPF/XPS produced 1309 bytes. Path.Data/PathGeometry (1284 bytes), PathFigure segments (706 bytes) and simple BMP/LTR embedded-font Glyphs (2648 bytes) passed.
- The diagnostic queue-smoke report still includes failed V4 / Unidrv / custom-GPD diagnostic cases; the production V3 XPSDrv pipelines passed independently and are not conflated with those diagnostics.
- Release artifact: `HOSACO-HC630-Setup-Windows-x64`, artifact ID `15770368418`, ZIP SHA-256 `04e6fb401f590d96f8b16ce0fec9ce4847029b5bbc0c4a04876f11dd60103b69`. Setup EXE SHA-256 `147f9922d3384dd9e3468bffc584313eafae083e4c25eceb75eb938db124ca15`.


## Error reporting patch — 1.3.1

- Fixed the PowerShell redirected-error issue where Windows PowerShell 5.1 could serialize the error stream as "#< CLIXML", causing the installer log to retain the wrapper marker instead of the actual cause.
- The PowerShell wrapper now writes a stable HOSACO_ERROR record to standard output and keeps the native process exit code.
- The error sanitizer extracts the explicit message first and parses PowerShell CLIXML as a fallback using a DTD-prohibited XML reader.
- Installation exceptions now identify the phase that failed: certificate trust, Driver Store staging, published INF resolution, printer-driver/queue registration, or media/settings registration.
- CI runs --verify-powershell-error-decoder against both a CLIXML fixture and the new plain-text error record. The test does not install a driver, open a COM port, or modify printer queues.
- The print driver remains Independent V1.2 / production V3 XPSDrv; only the installer/Control Center is version 1.3.1.


## Setup 1.3.1 release validation — Run #346

- Workflow [Run #346](https://github.com/ehsanahangar/hosaco/actions/runs/47252748617) completed successfully; both Windows x64 jobs passed.
- Native core tests passed 3/3.
- The installer passed embedded-package verification, six-page wizard verification, and the new PowerShell CLIXML/plain-text error-decoder verification.
- The primary V3 XPSDrv installer smoke test and file-port GDI/WPF-XPS print tests passed. Repeating Setup against an existing matching queue passed and preserved its port, PrintProcessor and Datatype.
- Production combined GDI and WPF/XPS pipeline passed. Diagnostic V4/Unidrv queue creation failures remain in queue-smoke-test.txt and are separate from the passing production V3 XPSDrv path.
- Artifact `HOSACO-HC630-Setup-Windows-x64` ID `15803297239`; ZIP SHA-256 `e9e43c11938d9978f6643a1498088e7c2e226629d53d5f6c553e0cb26cf6e557`; Setup EXE SHA-256 `e9d3581f6f70ac4bb1d46b4da700be063d633d134097e58448e950fff154057b`.
