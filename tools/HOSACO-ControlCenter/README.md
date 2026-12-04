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

The Control Center's **Material & Size** dashboard directly edits the material workflow label, roll width/length, and the saved Mirror default, and registers the corresponding Windows custom paper form. It deliberately does not pretend that every per-job driver option is an editable dashboard field. For the complete set of job settings, open the real **Printer Preferences** page from Material & Size or Print Preview.

The native HOSACO Printing Preferences page is part of the driver, not a decorative mock-up. It provides:

- Media width and feed length (mm).
- Safety margin (0–100 mm).
- Horizontal X and feed Y offsets (±1000 mm).
- Artwork rotation (0° or 90° clockwise).
- Placement: Start edge, Center on sheet, or Fit to sheet.
- Material workflow profile.
- Mirror output (default ON).

**Portrait/Landscape** is the standard Windows printer Layout/Orientation feature exposed by the V3 GPD. It is separate from the HOSACO OEM artwork-rotation control. The Control Center's Print Preview summary does not guess this Windows setting from the aspect ratio of the roll; use Windows Layout/Orientation for the actual page orientation.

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

**Latest successful Windows x64 build: 4 December 2026 — Control Center workflow Run #13.** Source commit: `352c896e328de9035b10eb686406c15a56124eb6`. The self-contained single-file x64 executable was built successfully (162,817,830 bytes). The package verifier confirmed all eight embedded driver resources exist and extract correctly; the dashboard smoke test confirmed all six pages and five navigation items; the PowerShell error decoder passed; and the running application generated 12 real PNG captures (six pages × English/Persian). The latest pass also includes the shortened, clearer Print Preview summary labels. The workflow assembled and uploaded the executable, distribution ZIP and screenshot ZIP as artifact `HOSACO-HC630-ControlCenter-Windows-x64`.

[Open successful Windows build and download its artifact](https://github.com/ehsanahangar/hosaco/actions/runs/47285494632). Artifact ID: `15817996435`; GitHub Actions retains it through 3 January 2027. SHA-256 of the EXE: `387b562294d20dbf4905639f646a3bd5ec79adcea37a46a2ac8cecdcf7ec5881`. SHA-256 of the distribution ZIP: `b9b6f4309832d7e19dc2d6843f3d140a751c3f2d783ba5857a3fc6f422279dd2`. SHA-256 of the 12-image screenshot ZIP: `33d490cae67bfab6a6653be313fd276959b7c820bd9e064efabf264203551c81`.

A separate Persian installation guide is supplied as `HOSACO-Install-Guide-FA.txt` with the release handoff.

The Control Center-only workflow does not run the older diagnostic GDI/queue matrix and does not perform physical plotter tests. A successful build, PrintTicket source/CI validation and dashboard screenshots are not evidence of physical device movement or acceptance testing. The package uses the locally self-signed driver certificate; it is not WHQL-certified or commercially signed.

## Build and UI capture (maintainers)

The dedicated Windows workflow downloads the most recent validated V3 driver package artifact, restores the .NET 8 project and publishes the self-contained single-file application. The executable supports these non-installing validation arguments:

- `--verify-package`
- `--verify-installer-ui`
- `--verify-powershell-error-decoder`
- `--capture-ui-screenshots --screenshots-dir <folder>`

The screenshot capture renders the five dashboard sections and installation-status page from the running WinForms application in both languages. These are real application captures, not generated UI mock-ups. The app writes `ci-screenshot-capture.txt` with each PNG name and byte size; CI uses the process exit code and requires exactly 12 PNGs of at least 10 KB each before packaging.
