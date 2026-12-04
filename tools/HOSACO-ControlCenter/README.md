# HOSACO HC-630 Control Center 1.5.0

**Windows target:** Windows 10/11 x64  
**Driver:** HOSACO HC-630 Independent V1.2 (production V3 XPSDrv)  
**Developer:** Ehsan Ahangar (احسان آهنگر)  
**Website:** https://ashkghalam.ir

HOSACO Control Center is the independent Windows installation and control application for the HC-630. It does not depend on Inkcut, LibreCAD, or a separate design application. The executable contains the V1.2 driver package and opens in English (LTR) with a Persian (RTL) language switch.

## Approved interface

The application has five primary dashboard sections and an installation-status page:

1. **Overview** — printer and queue status, selected material, media size, Mirror state, port, quick actions and version.
2. **Material & Size** — select a workflow material profile, enter roll width and length in millimetres, register a Windows custom paper form, save the media profile and open the real Windows HOSACO Printer Preferences dialog.
3. **Print Preview** — proportional sheet and printable-boundary reference, media details, Mirror state and direct guidance to the real design-application preview.
4. **Device & Port** — inspect the driver/queue, select the CH341 port, review certificate trust and run the safe Add-only installation/reuse flow.
5. **About** — product version, developer and website.

The sixth page is the installation-status/progress view. The Control Center does not expose a plotter motion-test button.

## Paper size and print preferences

The Control Center registers a Windows custom paper form with a width from **30 to 630 mm** and a feed length from **30 to 4980 mm**. The resulting `HC630_<width>x<length>` form is available in the Windows paper-size list for applications such as FreeHand. Matching forms are reused only when their physical dimensions and imageable margins match; conflicting forms are not overwritten.

For per-job print settings, open **Printer Preferences** from Material & Size. The native HOSACO Printing Preferences page is part of the driver, not a decorative Control Center mock-up. It provides:

- Media width and feed length (mm).
- Safety margin (0–100 mm).
- Horizontal X and feed Y offsets (±1000 mm).
- Artwork rotation (0° or 90° clockwise).
- Placement: Start edge, Center on sheet, or Fit to sheet.
- Material workflow profile.
- Mirror output (default ON).

Windows' normal printer page setup also exposes the driver's Portrait/Landscape orientation feature. The artwork-rotation control in HOSACO preferences is separate from that standard page orientation.

These settings are carried in the OEM private DEVMODE and HOSACO PrintTicket feature. Media dimensions are also carried as PrintTicket PageMediaSize parameters in microns, avoiding the 16-bit DEVMODE size limit for long rolls. The native plug-in converts between PrintTicket and DEVMODE; the XPS filter reads the job settings and the vector converter applies rotation, fitting, centering, margin, offsets, clipping and Mirror before generating HC-630 output.

**Important distinction:** material profile is a workflow label only. It does not issue controller commands to change material. Speed and tool pressure remain disabled until their controller commands, units and safe operating limits are verified.

## Actual artwork preview in FreeHand

The Control Center's Print Preview page is a labelled **schematic media/layout reference**. Its sample vector is not the active artwork in FreeHand and must never be treated as a preview of the user's document.

For the actual artwork and its exact placement:

1. In FreeHand, open **File > Print**.
2. Select **HOSACO HC-630 (Independent V1.2)**.
3. Select **Preview** for this non-PostScript printer — not X-Box or Keyline.
4. Check the paper outline and dotted printable-area boundary.
5. Use the Hand cursor to position the artwork in FreeHand's preview.
6. Select the registered `HC630_...` custom paper form in Paper Size.

FreeHand's preview represents the design-app page and placement. The driver applies Mirror later in the print pipeline; do not apply a second mirror transform unless that is intentional.

## Installation and queue protection

- The executable contains the production V3 XPSDrv package, OEM preferences plug-in, XPS filter, INF/GPD, catalogue and local test certificate.
- The installer reuses a matching existing HOSACO queue without changing its port or WinPrint/RAW settings.
- If the queue is absent, it creates a separate Add-only HOSACO queue.
- If a same-named queue has conflicting driver, port, processor or datatype details, installation stops and reports the conflict.
- Unrelated printer queues and their ports are not removed or rewritten.
- **COM9 is blocked.** Installation performs no plotter movement and sends no controller command.
- Trust of the locally issued driver-signing certificate requires explicit user consent. The package is test-signed with a local self-signed certificate; it is not WHQL-certified or signed by a commercially trusted certificate authority.
- Speed and tool pressure are not offered.

Run the Control Center with administrator rights when installing the driver or registering a Windows paper form. Opening the dashboard or reviewing media settings does not require a physical print.

## Supported scope and known limits

- Windows 10/11 x64 are the current validated targets. Windows 8/8.1 are not validated.
- The production XPS filter currently accepts one rendered FixedPage per job; multi-page XPS jobs are deliberately rejected until page advance/origin behaviour is separately validated.
- Supported vector geometry is converted to the HC-630 PDL. Unsupported XPS constructs fail closed rather than being silently dropped.
- Complex text shaping, non-BMP text, arbitrary raster images and resource-heavy Brush rendering are not claimed as generally supported.
- Actual preview of a FreeHand document is performed in FreeHand, not imported into the Control Center.

## Validation

The native OEM Preferences DLL and its PrintTicket/DEVMODE round-trip verifier built and passed in Windows x64 CI Run #371. The same run reached the Control Center publish step but exposed a C# build error in the dashboard layout; that error has been corrected in the current branch. A dedicated Control Center workflow now builds the self-contained Windows x64 executable, checks the embedded driver package and UI structure, and captures the real running dashboard pages in English and Persian. Its package verifier records each embedded resource and extraction result in `ci-package-verification.txt`, and CI checks process exit codes directly. Do not treat the executable as released until that dedicated Windows workflow passes and publishes its artifacts.

The older diagnostic GDI/queue matrix is not part of the Control Center-only workflow. No physical plotter tests are performed by this workflow.

## Build and UI capture (maintainers)

The dedicated Windows workflow downloads the most recent validated V3 driver package artifact, restores the .NET 8 project and publishes the self-contained single-file application. The executable supports these non-installing validation arguments:

- `--verify-package`
- `--verify-installer-ui`
- `--verify-powershell-error-decoder`
- `--capture-ui-screenshots --screenshots-dir <folder>`

The screenshot capture renders the five dashboard sections and installation-status page from the running WinForms application in both languages. These are real application captures, not generated UI mock-ups. The app writes `ci-screenshot-capture.txt` with each PNG name and byte size; CI uses the process exit code and requires exactly 12 PNGs of at least 10 KB each before packaging.
