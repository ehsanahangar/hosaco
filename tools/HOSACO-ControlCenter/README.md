# HOSACO HC-630 Control Center

**Developer:** Ehsan Ahangar  
**Website:** [https://ashkghalam.ir](https://ashkghalam.ir)

The Control Center starts in English (Latin script). Use the **فارسی** button in the header to switch the interface to Persian.

Windows x64 self-contained installer and safety/control utility, version **1.2.0**. It embeds the generated **V3 XPSDrv** package. The legacy V4 template is diagnostic material only. The product does not depend on LibreCAD, HYCAD, Inkcut, or another design application at runtime.

## Installation behavior

- Extracts and validates the embedded V3 package (INF, GPD, CAT, pipeline configuration, test certificate and x64 XPS filter).
- With explicit user consent, adds the CI self-signed test certificate to the local trust stores and stages the signed INF in the Windows Driver Store.
- Creates a separate queue named **HOSACO HC-630 (Independent V1.2)** using **HOSACO HC-630 Independent V1.2** and **WinPrint/RAW**.
- The safe file-output queue is named **HOSACO HC-630 (File Output Test V1.2)**.
- Uses Add-only behavior: refuses to modify an existing queue, refuses to silently replace a registered driver with the same identity, and does not run Set-Printer.
- Never changes the port of an existing queue. Port selection/configuration is explicit and applies only to the new independent queue.
- The previous V1 queue/driver is not deleted or rewritten by this versioned installer.
- COM9 is filtered from the UI and rejected by the port validator.

## Page setup, custom media and mirror output

The V1.2 Control Center exposes a **Mirror output** setting, enabled by default. It writes the selection to the shared HOSACO settings file in ProgramData. The XPS filter reads this setting when each job starts; an explicit PrintTicket PageMirrorImage value, when supplied by a compatible application/driver path, takes precedence. The standard GPD PageMirrorImage feature is still not added because it prevented queue creation in the earlier isolation attempt.

Standard paper options remain available through the Windows printer driver. The Control Center can register a custom Windows paper form using the chosen width/length in millimetres (30–610 mm wide, 30–4980 mm long). Select the resulting HC630_widthxlength form in FreeHand's Paper Size list. Custom forms are registered against installed HOSACO V1.2 queues. A second queue may reuse a form only when Windows reports exactly matching physical dimensions and printable margins; a mismatched existing form is never overwritten.

Material profiles are stored as named workflow labels. They do not send material-selection, speed, force or pressure commands to the HC-630. Those controls remain unavailable until the controller command set and safe ranges are documented.

## FreeHand preview and placement

**FreeHand remains the print preview and layout tool.** On Windows, select File > Print, choose HOSACO HC-630, and click Preview for this non-PostScript printer. Choose Preview (rather than X-Box or Keyline). The gray outline is the selected paper and the dotted rectangle is the printable area. Drag the artwork with FreeHand's Hand cursor to reposition it for that print session. The driver applies Mirror to final output; FreeHand preview is used for page size and placement and may not depict the driver's post-preview mirror transform. Do not enable a second mirror/emulsion transform unless it is intentionally required.

## Hardware controls not exposed

Speed and blade pressure are intentionally not exposed. Inspection of the supplied protocol and legacy driver references has not established controller commands, units and safe ranges for those controls. Material names remain workflow labels, not device commands.

## Validation — Run #337

- GitHub Actions Run **#337** completed with **SUCCESS** on 2026-12-03 for Windows x64: [Run #337](https://github.com/ehsanahangar/hosaco/actions/runs/47148427352).
- Commit tested: a284cdee795bd94d98eeb5a3e95a2c1d022a3173.
- Core CTest: ProtocolTests, XpsGeometryTests, and XpsDirectWriteFontTests passed (3/3).
- Production V3 XPSDrv queue registration and Local File Port printing passed. Win32 GDI generated 76 bytes; WPF/XPS generated 1309 bytes. Path.Data/PathGeometry generated 1284 bytes; PathFigure/Segments generated 706 bytes; simple embedded BMP/LTR Glyphs generated 2648 bytes.
- The standalone V1.2 File Output installer test passed. A second, isolated PathClip Test installer and its GDI/WPF File Port print test also passed (76 and 1309 bytes). This exercised reuse of an already registered custom Windows form after exact-dimension validation.
- CI used Local File Ports only. No COM port was opened and no movement command was sent to a physical plotter.

**Do not read the Workflow conclusion as “all diagnostics passed.”** The artifact's queue-smoke-test.txt still says HOSACO queue smoke test: FAIL because the legacy HOSACO V4 queue-creation attempt and several diagnostic V3 Unidrv/custom-GPD queue cases remain failed. In the same report, the production V3 XPSDrv queue and combined GDI/XPS print pipeline are explicitly **PASS**; the workflow's success gate uses that production V3 result. The failed diagnostics are retained and are not represented as a product-path pass.

## Remaining limits

- CI validates Windows 10/11 x64; Windows 8/8.1 are not validated.
- The signing certificate is self-signed for engineering validation; it is not WHQL or a commercially trusted publisher signature.
- XPS Glyphs are validated only for simple BMP/LTR text with embedded OpenType fonts. Complex shaping, multi-code-unit clusters and non-BMP text are unvalidated.
- Raster images, Brush/Resource rendering and resource-based Path.Data are unvalidated; unsupported XPS content must fail closed.
- EasySIGN's native Plotting workflow is separate from Windows Print and is not validated by these tests.
- The user-reported FreeHand print acceptance applies to the previously tested package. The V1.2 installer has not yet been installed on the user's PC, and no new physical HC-630 movement has been tested.

## Safe use

Start with **HOSACO HC-630 (File Output Test V1.2)**. For hardware setup, create/use only the separate **HOSACO HC-630 (Independent V1.2)** queue, then configure the selected CH341 COM port with 9600 baud, 8 data bits, no parity, 1 stop bit and XON/XOFF. Keep DTR/RTS disabled where available. Never use COM9. Any physical motion test requires explicit user approval, a pen installed, blade removed, secured paper and a clear head-travel area.
