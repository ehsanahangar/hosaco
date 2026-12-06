# HOSACO HC-630 V1.3.1.4 — Control Center 1.3.1.4

**Windows target:** Windows 10/11 x64  
**Driver:** HOSACO HC-630 Independent V1.2 (production V3 XPSDrv)  
**Developer:** Ehsan Ahangar (احسان آهنگر)  
**Website:** https://ashkghalam.ir

HOSACO Control Center is the independent Windows installation and control application for the HC-630. It does not depend on Inkcut, LibreCAD, or a separate design application. The V1.3.1.4 executable embeds the updated V3 package and native OEM UI, and opens in English (LTR) with a Persian (RTL) language switch. The dashboard collapses its sidebar for compact windows and the custom-media dialog is resizable. The spooler model/queue identity is intentionally retained as Independent V1.2 for safe in-place upgrade.

## Approved interface

The application has five primary dashboard sections and an installation-status page:

1. **Overview** — printer and queue status, selected material, media size, Mirror state, port, quick actions and version.
2. **Material & Size** — select a workflow material profile, set optional defaults, save named paper presets, load/delete them, and open the real Windows HOSACO per-document printer properties.
3. **Print Preview** — proportional sheet and printable-boundary reference, media details, Mirror state and direct guidance to the real design-application preview.
4. **Device & Port** — inspect the driver/queue, select the CH341 port, review certificate trust and run the safe Add-only installation/reuse flow.
5. **About** — product version, developer and website.

The sixth page is the installation-status/progress view. The Control Center does not expose a plotter motion-test button and does not open or write to a serial port to test hardware.

## V1.3.1 installer API hotfix

The installer stages the signed INF with PnPUtil, then calls `UploadPrinterDriverPackageW` to place the signed package in the print spooler's driver store and obtain its exact destination INF path. It tries `InstallPrinterDriverFromPackageW` with that returned path. On Windows' observed `ERROR_INVALID_NAME` (Win32 123) response, it uses the Windows `Add-PrinterDriver` cmdlet with the same signed Driver Store INF, then verifies that the requested driver is registered before creating or reusing the queue. Other errors remain fatal. Windows CI exercises this full route with a temporary Local Port queue and verifies driver registration and queue configuration. No COM port or physical plotter is involved.

## Paper size and print preferences

The Windows GPD continues to supply its supported standard media-size choices in the standard Windows paper-size control. The HOSACO **Paper/Quality** OEM page adds the custom roll-size action without inventing additional standard forms. Custom paper dimensions are defined after installation in the real Windows **Printer Properties / Document Properties** pages supplied by the HOSACO OEM driver plug-in. The **HOSACO Paper/Quality** page accepts paper width (30–630 mm) and feed length (30–4980 mm) in millimetres. These dimensions are attached to the current document's DEVMODE/PrintTicket and apply to that print job; the driver does **not** create a permanent Windows paper form and does not require the user to register a Windows Form or have administrator rights just to set a document size.

The Control Center's **Material & Size** dashboard can save optional workflow defaults (material label, width/length defaults and Mirror default). This is separate from the actual per-document dimensions. Saving this profile does not create a Windows form and does not replace setting the dimensions in the print dialog.

The Control Center also supports **named paper presets** shared with the native HOSACO **Custom Media Size** dialog. A preset stores its name and two separate DWORD millimetre values in the current user's registry at `HKCU\\Software\\HOSACO\\HC-630\\MediaPresets`: **Width X** first, then **Feed Length Y**. Up to 32 presets can be saved, selected, overwritten by name or deleted. Both interfaces read the same binary format, so a preset saved in one is available in the other. The values remain per Windows user and selecting a preset only fills the current document's custom-size fields; no permanent Windows paper form is created.

The axis order is explicit and vertical in both English and Persian: **1 — Media width X (across the roll)**, then **2 — Feed length Y (direction of feed)**. The layout keeps these as separate rows so right-to-left alignment cannot exchange the two fields. The Control Center sidebar collapses to a compact numbered navigation rail on narrower windows, and the native Custom Media Size dialog can be resized.

The native HOSACO OEM property pages are implemented in the V3 driver plug-in. The V1.3.1 design adds a separate Custom Media Size dialog and a Device Properties page. The Device page displays product version **V1.3.1**, reads only Windows queue metadata, and does not query whether the physical plotter is online. Native plugin compilation, resource checks and PrintTicket round-trip are CI-verifiable; exact rendering/loading in an installed Windows Printer Properties sheet and from FreeHand still require a real Windows target check and must not be inferred from resource verification alone. The pages provide:

- **HOSACO Paper/Quality** — custom document width and feed length (mm), material workflow profile, Mirror output, and a proportional media preview. A note explicitly says the dimensions apply only to the current document and are not added to permanent Windows Forms.
- **HOSACO Layout** — safety margin (0–100 mm), horizontal X and feed Y offsets (±1000 mm), artwork rotation (0° or 90° clockwise), and placement (Start edge, Center on sheet, or Fit to sheet).
- **HOSACO Advanced** — speed and tool pressure remain disabled until the HC-630 command dialect, units and safe operating limits are verified.

The Windows-standard **Layout** and **Paper/Quality** tabs remain available for the standard printer options. The HOSACO pages extend those capabilities for the HC-630.

**Portrait/Landscape** is the standard Windows printer Layout/Orientation feature exposed by the V3 GPD. It is separate from the HOSACO OEM artwork-rotation control. The Control Center's Print Preview summary does not guess this Windows setting from the aspect ratio of the roll; use Windows Layout/Orientation for the actual page orientation.

These settings are carried in the OEM private DEVMODE and HOSACO PrintTicket feature. Media dimensions are also carried as PrintTicket PageMediaSize parameters in microns, avoiding the 16-bit DEVMODE size limit for long rolls. The native plug-in converts between PrintTicket and DEVMODE; the XPS filter reads the job settings and the vector converter applies rotation, fitting, centering, margin, offsets, clipping and Mirror before generating HC-630 output.

**Important distinction:** material profile is a workflow label only. It does not issue controller commands to change material. Speed and tool pressure remain disabled until their controller commands, units and safe operating limits are verified.

## Actual artwork preview in FreeHand

The Control Center's Print Preview page is a labelled **schematic media/layout reference**. Its sample vector is not the active artwork in FreeHand and must never be treated as a preview of the user's document.

For the actual artwork and its exact placement:

1. In FreeHand, open **File > Print**.
2. Select **HOSACO HC-630 (Independent V1.2)**.
3. Open **Properties** and select **HOSACO Paper/Quality**.
4. Enter the custom paper width and feed length for this document. The values apply to this job and are not registered as permanent Windows paper forms.
5. Return to the FreeHand print dialog and select **Preview** for this non-PostScript printer — not X-Box or Keyline.
6. Check the paper outline and dotted printable-area boundary, then use the Hand cursor to position the artwork in FreeHand's preview.

FreeHand's preview represents the design-app page and placement. The driver applies Mirror later in the print pipeline; do not apply a second mirror transform unless that is intentional.

## Installation and queue protection

- The executable contains the production V3 XPSDrv package, OEM preferences plug-in, XPS filter, INF/GPD, catalogue and local test certificate.
- The installer reuses a matching existing HOSACO queue without changing its port or WinPrint/RAW settings.
- The installer stages the signed V1.3.1 package and calls `InstallPrinterDriverFromPackageW` from `winspool.drv` to install or update the package with the existing driver model identity. A matching existing HOSACO queue retains its queue name, port, processor and datatype; a same-name queue conflict still stops before queue changes. Unrelated queues and ports are not rewritten.
- If the queue is absent, it creates a separate Add-only HOSACO queue.
- If a same-named queue has conflicting driver, port, processor or datatype details, installation stops and reports the conflict.
- Unrelated printer queues and their ports are not removed or rewritten.
- **All COM numbers are selectable.** The list always includes COM1 through COM256 and adds every additional COM name reported by Windows. Any positive `COM<number>` may also be typed manually, even when PnP enumeration is temporarily missing it; this configures a queue port but does not prove a device is attached. Auto-detect remains separate: it uses only Windows-enumerated ports, first checks the existing HOSACO queue assignment, then known USB-to-serial adapter metadata, and never guesses among ambiguous devices. It reads metadata only and does not open a serial port or send controller commands. Installation performs no plotter movement.
- Trust of the locally issued driver-signing certificate requires explicit user consent. The package is test-signed with a local self-signed certificate; it is not WHQL-certified or signed by a commercially trusted certificate authority.
- Speed and tool pressure are not offered.

Run the Control Center with administrator rights when installing the driver or accepting its local test certificate. Setting a document's custom paper dimensions is performed later from the HOSACO Properties page and does not require creating a system-wide paper form.

## Device Properties distinction

The proposed `HOSACO Device` page is a new V1.3 device-level property sheet, separate from the three per-job Document Properties tabs. It reports model, queue name, installed driver, product version, queue port, developer and website using locally available metadata. It explicitly does not report online/offline state because no validated controller status query is performed. Standard Windows tabs remain Windows-owned. The `Printing Preferences...` action opens the per-job HOSACO document settings.

## Supported scope and known limits

- Windows 10/11 x64 are the current validated targets. Windows 8/8.1 are not validated.
- The production XPS filter currently accepts one rendered FixedPage per job; multi-page XPS jobs are deliberately rejected until page advance/origin behaviour is separately validated.
- Supported vector geometry is converted to the HC-630 PDL. Unsupported XPS constructs fail closed rather than being silently dropped.
- Complex text shaping, non-BMP text, arbitrary raster images and resource-heavy Brush rendering are not claimed as generally supported.
- Actual preview of a FreeHand document is performed in FreeHand, not imported into the Control Center.

## Validation

**Previous Control Center release build: 4 December 2026 — Run #17 (V1.2 package base).** Source commit: `63e9bae2f91ebbdd9ee40490f28d4f0d54372a66`. The self-contained Windows x64 executable was published (162,813,734 bytes), the embedded-package verifier passed, installer/dashboard UI verification and the PowerShell error decoder passed, and the running application generated 12 real screenshots (six Control Center pages × English/Persian). Artifact: `HOSACO-HC630-ControlCenter-Windows-x64`, ID `15822634904`, expires 3 January 2027.

[Open Control Center Run #17](https://github.com/ehsanahangar/hosaco/actions/runs/47299931470). SHA-256 of the EXE: `13ede12b3705b35177f6f7e08c1fe4a96fcf7e31ea85eceb672a87d82bcde7eb`. SHA-256 of the distribution ZIP: `dd724a8d7669b5c6a14ca94a1dba2ca0272ec0fa5f7e860aab5c82c5fa7a7a26`. SHA-256 of the 12-image screenshot ZIP: `f84a9e610315f3f6e448cf52b69582de388d80f3e3cde8881708999f117165f5`.

**Previous native driver UI and package build: Run #378 (V1.2 package base).** Source commit: `e2b629efc8cef30899ce0a6b844e4151cbc655b3`. The Windows build compiled the native `HOSACOUI.dll`, verified the three Paper/Quality, Layout and Advanced dialog resources, passed the OEM private DEVMODE/PrintTicket round-trip test using the maximum 4980 mm feed length, built and signed the V3 XPSDrv package and passed GPD validation. The driver package artifact was uploaded as `HOSACO-HC630-Driver-x64-Test`, ID `15823517065`, and was used by Control Center Run #17.

**Important CI limitation:** Run #378 did **not** pass its overall pipeline gate. The V3 WPF/XPS path passed, but the V3 Win32 GDI path failed: the Local File Port contained only a Form Feed byte (0x0C), with no graphics payload; some diagnostic queue creation attempts also failed. Therefore the current run is evidence of successful native UI compilation, resource checks, PrintTicket round-trip, V3 package assembly and WPF/XPS output only. It is not evidence that the full GDI print path, all application paths, or the user's PC have passed. The file-port installation/print test step was skipped after that gate. No physical plotter or COM port was used.

A separate Persian installation guide is supplied as `HOSACO-Install-Guide-FA.txt`. It explains entering temporary width/feed length from FreeHand's Properties > HOSACO Paper/Quality and clarifies that no permanent Windows Form is created.

The package uses a locally self-signed driver certificate; it is not WHQL-certified or commercially signed. Successful build, PrintTicket round-trip and screenshots do not prove physical device movement or acceptance testing.

## Build and UI capture (maintainers)

The dedicated Windows workflow downloads the most recent validated V3 driver package artifact, restores the .NET 8 project and publishes the self-contained single-file application. The executable supports these non-installing validation arguments:

- `--verify-package`
- `--verify-installer-ui`
- `--verify-powershell-error-decoder`
- `--capture-ui-screenshots --screenshots-dir <folder>`

The screenshot capture renders the five dashboard sections and installation-status page from the running WinForms application in both languages, plus compact 820×640 captures of Overview and Material & Size in both languages. These are real application captures, not generated UI mock-ups. The app writes `ci-screenshot-capture.txt` with each PNG name and byte size; CI requires exactly 16 PNGs of at least 10 KB each before packaging.


## December 6, 2026 hotfix notes — COM selector and OEM UI package identity

- The Device & Port COM selector is editable. Port discovery combines `.NET SerialPort.GetPortNames()`, `HKLM\HARDWARE\DEVICEMAP\SERIALCOMM`, `Win32_SerialPort`, and COM labels from Plug-and-Play device names. A typed COM value is still accepted for installation only when Windows reports it through one of these sources.
- CI verifies the Device & Port selector is visible and enabled when that page is selected, accepts manual COM entry text, enumerates synthetic COM1/COM9/COM14/COM27 labels and excludes LPT1, and checks all COM ports reported by its Windows runner. These checks do not open serial ports or send device commands.
- The OEM UI DLL filename is now derived from its SHA-256 content hash (for example `HOSACOUI-V131-<hash>.dll`). The INF, OEM INI, installer resource extraction and installed dependent-file hash verification use the same unique filename. This prevents a different DLL build from colliding with an old fixed-basename file left in `System32\spool\DRIVERS\x64\3`.
- Windows CI seeds an old `HOSACOUI-V131.dll` into the spooler driver directory and verifies that the new build-specific DLL is installed and hash-matched while the old same-basename file remains unchanged.

## Verified Windows hotfix V1.3.1.2 — 6 December 2026

The previous V1.3.1.1 package was inspected after an end-user upgrade reported a stale `HOSACOUI-V131.dll`. Its actual installed-file SHA-256 (`983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F`) was traced to the earlier V1.3.1 package artifact. The new installer changes the driver version to **1.3.1.2** and uses a SHA-256-derived OEM UI filename, `HOSACOUI-V131-778709F2A5DA0926.dll`, referenced consistently by INF, OEM INI, installer resources and hash verification.

Windows CI run **47622249158** passed with the exact previous package installed first. It registered the old fixed-name DLL with the reported hash, then upgraded the same queue and verified that the new unique DLL was the registered dependent file with SHA-256 `778709F2A5DA0926E302E4A5238977DE1945916002B723ED833821A42DB43591`. The legacy same-name file remained unchanged. Normal installation and the forced `ERROR_INVALID_NAME` fallback both preserved the existing queue and its port/settings.

The Device & Port COM selector is now editable, shows `Refresh ports` and `Auto-detect`, and gathers COM names from SerialPort, the Windows SERIALCOMM registry map and WMI/PnP. CI verified that the selector is visible/enabled/editable and that the name policy accepts COM1, COM9, COM27 and rejects LPT1. The Windows runner had no physical COM device attached, so actual hardware COM detection still requires the user's PC; no serial port was opened or written.

**Customer package:** `HOSACO-HC630-V1.3.1.2-Windows-x64.zip`, SHA-256 `c7fd5080b6427497cde0bfb077f1d8789ab7dd457acb888bce496e54eb4237bb`. The archive was independently opened and validated; it contains the x64 Setup and eight DriverPackage files. CI artifact IDs: clean installer `15975534506`, evidence `15975963338`.

The test-signing certificate remains self-signed and is not WHQL or Microsoft-trusted commercial signing. The user's PC installation, physical HC-630 connection/printing, and FreeHand/HyCAD acceptance remain unverified.


## V1.3.1.3 COM selection hotfix — 6 December 2026

The Device & Port selector now always contains COM1–COM256 and includes any additional COM names Windows reports. A manually entered positive `COM<number>` name is accepted by the wizard even if the current PnP/serial enumeration APIs do not report it. The installer can assign that port to the HOSACO queue; successful assignment is not proof the adapter or plotter is connected. Auto-detect uses only the actual Windows-enumerated COM list and existing HOSACO queue metadata, so the synthetic selector range cannot cause a false automatic choice.

The driver INF version is `1.3.1.3`. No serial port is opened or written during detection or installation, and no movement command is sent. Actual adapter presence and printing remain subject to verification on the target PC.


## V1.3.1.4 responsive settings and saved paper presets — 6 December 2026

- The Control Center now supports compact layouts: the 224 px sidebar collapses to a 64 px numbered rail below the wide-layout threshold, and content panels, preset controls and dimension fields reflow/resize. The minimum main window is 760×620.
- Width X and Feed Length Y are separate stacked rows in Material & Size and in Custom Media Size, with consistent axis numbering and orientation in both English and Persian.
- Named presets are stored per Windows user under `HKCU\\Software\\HOSACO\\HC-630\\MediaPresets`, as two DWORD millimetre values in the order width then feed length. Control Center and the native OEM dialog share the same registry values; each supports selecting, saving/updating and deleting up to 32 presets.
- Custom Media Size is resizable with a 570×620 minimum tracking size and retains the distinction between a reusable saved preset and the dimensions applied to the current print job.
- New Windows CI assertions cover 820×640 compact Control Center layout, width/feed order in both languages, asymmetric 123×4567 mm registry round-trip in managed and native code, and UI Automation of the actual Custom Media Size dialog (preset fields/buttons and axis order). The dialog's resizability is proven independently through its Win32 WS_THICKFRAME style and a real SetWindowPos/GetWindowRect expand-and-restore cycle; UIA CanResize alone is informational. Screenshots are expanded to 16, including four compact captures.
- **Validation status:** Windows run #60 (`47635060567`) passed on 6 December 2026. The 16-image English/Persian screenshot bundle, native Custom Media Size UI, Win32 resize/restore, shared registry storage, old-package upgrade test, Printer Properties pages and GDI/XPS file-output smoke tests were inspected. Customer ZIP: `HOSACO-HC630-V1.3.1.4-Windows-x64.zip`; SHA-256 `f4c1f3dc18f811b1b756ec74d2948ab3c8e61d3ca8904e192a1fd61e72b5e9ea`. The package is self-signed, not WHQL; actual installation and physical HC-630/FreeHand/HyCAD printing on the owner's PC remain unverified.


## Verified Windows release V1.3.1.4 — 6 December 2026

- **Windows CI:** Run `47635060567` (#60), commit `e39d4dd8f65f67f227cbcd83100da48cc4b7c538`, conclusion SUCCESS. The PowerShell parser preflight, native OEM DLL build, WinForms build, upgrade test, property-sheet automation, GDI/XPS smoke tests, screenshot capture and package assembly/upload all completed successfully.
- **Responsive Control Center:** 12 standard screenshots (six pages in English/Persian) plus four compact 820×640 screenshots (Overview and Material & Size in both languages) were produced; screenshot report confirms exactly 16 PNGs.
- **Native custom media dialog:** real Windows UI Automation verified the Saved paper presets selector, preset name, Save/Delete buttons, Width X before Feed Length Y. Win32 window-style check showed `WS_THICKFRAME=True`; `SetWindowPos` resized width 891→987 px and restoration to original dimensions succeeded. UIA `CanResize=False` was treated as non-authoritative because the Win32 HWND resize test passed.
- **Dialog lifecycle:** Custom Media Size opened via the actual Paper/Quality button, entered `WM_INITDIALOG`, closed, and its HWND was destroyed before subsequent tests. The Device page's Printing Preferences button and separate Open Print Queue button were both exercised. Document Properties displayed the three HOSACO tabs.
- **Upgrade regression:** Windows CI first installed the previous V1.3.1.1 package with the exact reported legacy DLL SHA-256 `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F`; it upgraded the existing HOSACO queue and verified the build-specific DLL SHA-256 `CADA236691849254C212E93151A3AEA5B039D49BA74D5A0F103FF81643346A07`. Normal and forced `ERROR_INVALID_NAME` fallback installation tests both passed and preserved queue/port settings.
- **Print pipeline smoke tests:** native Win32 GDI vector produced 152-byte HC-630 PDL; XPS PathGeometry produced 1416-byte HC-630 PDL. These are isolated Local File Port captures only.
- **Customer ZIP:** `HOSACO-HC630-V1.3.1.4-Windows-x64.zip`, 68,540,567 bytes, SHA-256 `f4c1f3dc18f811b1b756ec74d2948ab3c8e61d3ca8904e192a1fd61e72b5e9ea`. Archive integrity verified; it contains 9 entries (x64 Setup plus 8 DriverPackage files). INF says `DriverVer=12/06/2026,1.3.1.4`; Setup executable is PE32+ x64, 162,928,422 bytes, SHA-256 `243763269c070be3d98a99a3aa806b8f88730c03b87011808b7f6aefe0592c48`.
- **GitHub artifacts:** clean installer artifact ID `15981448479`, outer artifact size 68,338,266 bytes, SHA-256 `de237f06d592f9a4b0e08e1510dfcb5f2f5fef0316e8928b190fe4e7d2185723`; CI evidence artifact ID `15981219498`, size 897,539 bytes, SHA-256 `3f4ebb373e0123e57e785aace2e5bb78343f3a56a973a92dd8e3d5db53bed14b`.
- **Limitations:** code-signing certificate is local/self-signed (not WHQL/Microsoft-trusted commercial signing). Windows runner had no physical HC-630; no COM/serial port was opened or written; no cutter movement was requested. Real installation and physical output on the user's PC, plus application-specific acceptance with FreeHand/HyCAD, remain unverified.
