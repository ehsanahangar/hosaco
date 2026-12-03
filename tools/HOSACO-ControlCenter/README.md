# HOSACO HC-630 Control Center

**Developer:** Ehsan Ahangar  
**Website:** [https://ashkghalam.ir](https://ashkghalam.ir)

The Control Center starts in English (Latin script). Use the **فارسی** button in the header to switch the interface to Persian; the language toggle is available in both languages.

Windows x64 self-contained installer and safety/control utility, version **1.1.0**. The installer embeds the generated **V3 XPSDrv** package produced by the Windows CI workflow; it does not depend on LibreCAD, HYCAD, Inkcut, or another design application.

## Installation behavior

- Extracts and validates the embedded V3 package (INF, GPD, CAT, pipeline configuration, test certificate and x64 XPS filter).
- With explicit user consent, adds the CI self-signed test certificate to the local trust stores and stages the signed INF in the Windows Driver Store.
- Creates a separate queue named **HOSACO HC-630 (Independent V1.1)** using **HOSACO HC-630 Independent V1.1** and **WinPrint/RAW**.
- The file-output safety queue is named **HOSACO HC-630 (File Output Test V1.1)**.
- Uses Add-only behavior: refuses to modify an existing queue, refuses to silently replace a registered driver with the same identity, and does not run `Set-Printer`.
- Never changes the port of an existing queue. Port selection/configuration is explicit and applies only to the new independent queue.
- The previous V1 queue/driver is not deleted or rewritten by this versioned installer. Both versions can remain installed until the user chooses otherwise.
- COM9 is filtered from the UI and rejected by the port validator.

## Page setup and output orientation

The production V1.1 V3 XPSDrv GPD exposes standard Windows paper-size and orientation settings, including the HC-630 custom roll-size option. The current production output is **Normal (unmirrored)**.

The optional Windows Print Schema feature `PageMirrorImage` is **not exposed** in the production GPD. CI isolation tests showed that adding this GPD feature prevents the production queue from being created. The XPS filter retains the PrintTicket parsing and geometry code for future work, but this is not an available user setting in the current package. Do not promise or select Mirror mode until a compatible GPD/PrintTicket implementation passes queue-creation and file-port print validation.

The Control Center's Page Setup button opens the driver's actual Windows Printing Preferences; paper size and Portrait/Landscape are real driver settings. A preview of the actual design remains available in the originating design application's Print Preview. The Control Center does not own the design document and does not claim to preview an arbitrary open FreeHand, HYCAD or EasySIGN document.

## Hardware controls not exposed yet

Media profiles, cutting speed and blade pressure are intentionally not exposed as active controls yet. Source inspection of the supplied HOSACO Inkcut 0.2.9 plugin confirms that `commands.py` emits only initialization (`IN;PA0,0`), absolute pen-up/pen-down coordinate moves (`PU`/`PD`) and job termination (`PU0,0;!PG`); it defines no speed, force, pressure or media-selection command. The supplied legacy GPDs (Test-Bundle 0.3.1 and Driver Run231) expose only Orientation, InputBin, Resolution and PaperSize, with no MediaType/speed/force feature. Generic Inkcut labels such as Speed and Force, or Material model values, do not prove that the HC-630 controller receives those settings. Therefore no decorative or guessed controls are shown. Re-enable this work only after a controller/legacy-driver command reference and safe ranges are verified.

## Validation and acceptance

- GitHub Actions Run **#332** completed successfully on 2026-12-03 for Windows x64. The three automated core tests passed: `ProtocolTests`, `XpsGeometryTests` and `XpsDirectWriteFontTests` (3/3).
- The production V1.1 V3 XPSDrv queue was registered and exercised through an isolated Local File Port. Win32 GDI produced 76 bytes of HC-630 PDL; ordinary WPF/XPS produced 1310 bytes. Additional XPS path tests produced 1283 bytes for a Path.Data/PathGeometry property-element fixture and 706 bytes for PathFigure/segment collections.
- An embedded OpenType-font XPS Glyphs fixture for simple BMP left-to-right text produced 2648 bytes of vector PDL, including 9 pen-down contours and 250 coordinate pairs. This validates only that tested subset; it does not establish support for complex shaping, multi-code-unit clusters, surrogate pairs/non-BMP text or every font.
- Raster images, Brush/Resource rendering, resource-based Path.Data, and other untested XPS constructs remain unsupported or unvalidated; the filter should continue to fail closed rather than silently produce incomplete cutting output.
- The previous package was reported as working from FreeHand, HYCAD and similar design applications. That user acceptance is recorded for the specific applications and ordinary vector jobs tested then. CI validation of the Windows Print path does not prove every application/content type, EasySIGN's separate native Plotting workflow, or physical movement of the HC-630.
- EasySIGN lists HOSACO HC 630 (HPGL) and HOSACO HC 630 DMPL in its supported-device documentation. Its Windows Print route uses the Windows printer driver, while its separate Plotting route uses the selected plotter profile and port. The V1.1 Windows printer queue targets Windows Print; it does not replace or validate EasySIGN's built-in direct Plotting profile.
- CI validated Windows 10/11 x64. Windows 8/8.1 installation is not claimed.
- The certificate is self-signed for engineering validation; it is not WHQL or a commercially trusted publisher signature. Windows may require explicit trust of the test certificate.
- Run #332 used Local File Ports only. No COM port was opened and no movement command was sent to a physical plotter.

## Hardware safety

CI and setup verification use isolated file-output/NUL ports and must never send a hardware movement command. The Control Center retains safe file-output as its initial mode. Never run a physical test with a blade installed. A future physical validation requires a pen installed, blade removed, secured paper, a clear head travel area and explicit user approval.


## User-reported FreeHand acceptance and final package requirements — 2026-12-03

The user reports that the earlier driver printed accurately from FreeHand. The output was mirrored, which matches the expected workflow, but Mirror must become a selectable setting and be **ON by default**. The user also reports that paper/material size could not be selected/defined and there was no print preview. These are open product requirements, not reasons to repeat the accepted FreeHand accuracy test.

The final standalone installer must expose usable standard/custom sheet sizing, width/length in millimetres, selectable Mirror with mirrored default, and a meaningful pre-print preview. Material profiles and Speed/Pressure may be exposed only where actual controller behavior and safe command ranges are documented. Do not add decorative or guessed controls. V1.1 is not yet the final package: it lacks Mirror UI and real document preview; the prior GPD PageMirrorImage feature broke queue creation. Keep Add-only installation, preserve existing queues/ports, and do not repeat broad/side tests. Only required packaging/build checks should be run; CI must never open COM or command physical movement.
