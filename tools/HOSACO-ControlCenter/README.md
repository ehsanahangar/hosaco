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

## Page setup and mirror setting

The driver's generated Unidrv GPD now exposes the standard Windows Print Schema feature **PageMirrorImage**:

- **Normal (None)** is the GPD default.
- **Mirror (MirrorImageWidth)** is optional and must be explicitly selected in Windows Printing Preferences.
- The XPS filter reads the PrintTicket at FixedDocumentSequence, FixedDocument and FixedPage scope. A page-level setting takes precedence over document and sequence settings.
- The converter applies the requested horizontal reflection to the vector geometry only when Mirror is selected. Unit tests cover the default normal path and the optional mirrored path.
- The existing Unidrv paper-size feature retains standard Windows sizes and the HC-630 custom roll-size option. The standard Orientation feature supplies Portrait/Landscape. The Control Center's Page Setup button opens the driver's actual Windows Printing Preferences; these are not decorative controls.
- A preview of the actual design remains available in the originating design application's Print Preview. The Control Center is an installer/settings utility and does not own the design document, so it does not claim to preview an arbitrary open FreeHand/HYCAD document.

## Hardware controls not exposed yet

Media profiles, cutting speed and blade pressure are intentionally not exposed as active controls yet. Source inspection of the supplied HOSACO Inkcut 0.2.9 plugin confirms that `commands.py` emits only initialization (`IN;PA0,0`), absolute pen-up/pen-down coordinate moves (`PU`/`PD`) and job termination (`PU0,0;!PG`); it defines no speed, force, pressure or media-selection command. The supplied legacy GPDs (Test-Bundle 0.3.1 and Driver Run231) expose only Orientation, InputBin, Resolution and PaperSize, with no MediaType/speed/force feature. Generic Inkcut labels such as Speed and Force, or Material model values, do not prove that the HC-630 controller receives those settings. Therefore no decorative or guessed controls are shown. Re-enable this work only after a controller/legacy-driver command reference and safe ranges are verified.

## Validation and acceptance

- User acceptance: the installed previous package was reported as working from FreeHand, HYCAD and similar design programs. This is recorded as final acceptance for the applications and ordinary vector jobs the user tested. Do not repeat that broad compatibility test without a concrete regression caused by a new change.
- The V1.1 change adds automated geometry coverage for Normal/None and MirrorImageWidth and exposes the setting through the generated GPD and PrintTicket path. It still requires the current GitHub Actions build to pass before V1.1 is considered a distributable installer.
- A separate CI limitation remains for embedded XPS Glyphs/font content. That CI result is not the same test as the user's successful FreeHand/HYCAD vector-job acceptance and is not silently described as passed.
- CI targets Windows 10/11 x64. Windows 8/8.1 installation is not claimed.
- The certificate is self-signed for engineering validation; it is not WHQL or a commercially trusted publisher signature.

## Hardware safety

CI and setup verification use isolated file-output/NUL ports and must never send a hardware movement command. The Control Center retains safe file-output as its initial mode. Never run a physical test with a blade installed. A future physical validation requires a pen installed, blade removed, secured paper, a clear head travel area and explicit user approval.
