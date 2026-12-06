# HOSACO HC-630 Project Checkpoint — 2026-12-06

**Status: BLOCKED / NOT RELEASE-READY.**  
This checkpoint records verified evidence and prevents repeating tests that already ran. A successful build, signature, installation, or screenshot is not accepted as proof that the printer works.

## Confirmed assets and access

- Repository: ehsanahangar/hosaco, default branch main; source repository is accessible.
- A project-created V1.2 diagnostic/test bundle exists (HOSACO-HC630-Driver-V1.2-Test.zip). Its own build report identifies it as a V4 diagnostic/development template plus generated V3 package; it is **not verified as the original OEM/legacy driver**.
- A V1.3.1 driver/installer package and an upgrade regression record exist.
- Control Center 1.5.0 Run #17 artifact and EN/FA screenshots exist.
- User-side Windows 11 diagnostics (build 26300), current FreeHand printer-properties screenshot, compact UI screenshots, and a small duplicate-lines PDL sample exist in the project evidence/library.
- The V1.2 build report mentions a CH341 USB-serial adapter. This is not evidence of the plotter's main controller IC. No confirmed main-board IC part number/model or authoritative board/datasheet evidence was found in the accessible project records.

## Verified successes — narrow scope only

1. Control Center 1.5.0 Run #17: the self-contained Windows x64 application build, package assembly, and EN/FA UI capture job completed successfully.
2. V1.3.1 upgrade regression on GitHub Actions / Windows Server 2022: driver package staging and fallback registration succeeded; GPD and UI DLL hashes were checked; an existing test queue was reused and its name/port/processor/datatype preserved.
3. The upgrade test used a temporary Local File Port. It did not use COM, issue serial commands, exercise FreeHand/HyCAD, or move the physical HC-630.

## Confirmed failures / blockers

1. Driver CI Run #378 failed its final pipeline gate: neither the V4 path nor the V3 XPSDrv WPF/XPS plus GDI path passed.
2. In that run, queue creation was not completed for the diagnostic queue; Add-Printer returned HRESULT 0x800703eb / Win32 1003 (“Cannot complete this function”). PrintUIEntry did not create the expected queue.
3. The GDI A/B diagnostic script did not actually execute either variant: both stopped at “INF DriverVer expected exactly one match, found 0”. Its step being marked “success” only means the script exited after logging those setup failures; it is not a successful GDI test.
4. User-side Windows logs dated 2026-12-02 show RAW print failures with Win32 error 50 and XPS filter-pipeline failure 0x80070032. The associated file-port PRN capture is 0 bytes. This is a failed print path, not merely an install problem.
5. The current FreeHand custom media dialog explicitly says “Apply to this print job only” and “No permanent Windows Form”. The user has now confirmed that per-job custom paper settings are acceptable; permanent Windows Forms or queue-level paper persistence are **not required**. The remaining requirement is that each job's X width / Y feed length values round-trip correctly through PrintTicket/DEVMODE and appear correctly in the spool data.
6. Repeated/double line output remains **unresolved**. The latest small PDL sample contains one pen-down segment only; it is not a full FreeHand/HyCAD job capture and cannot prove that duplicate geometry is fixed.
7. Latest compact Control Center screenshots still show tall content areas/scrolling and unused vertical space. UI responsiveness and compactness are not acceptance-tested.

## Do not repeat without fixing the cause

- Do not rerun the V1.3.1 upgrade smoke test just to reconfirm package staging/hash validation; its limited CI success is already recorded.
- Do not rerun the current GDI A/B diagnostic unchanged. Fix and unit-test the INF DriverVer matcher first, then verify the diagnostic really installs both variants and captures their PDL.
- Do not treat successful compilation, package signing, screenshot capture, or a zero exit code from an installer smoke test as evidence of correct rendering or physical plotting.
- Do not regenerate UI screenshots as a substitute for checking actual settings persistence or print output.
- Do not use LibreCAD as the implementation basis. Keep the agreed independent-driver direction based on supplied printer-driver/EasySIGN behavior.

## Required next work — in this order

1. **Per-job settings/data path:** trace media width X, feed length Y, units, rotation/mirror/offset through the print dialog -> DEVMODE/PrintTicket -> GPD/filter output. Per-job custom size is accepted; permanent Windows forms and saved queue defaults are not release requirements. Verify the settings in the same print job and its captured output, not merely in a UI screenshot.
2. **Rendering / duplicate geometry:** use one known source file exported from FreeHand (and then HyCAD), with a rectangle plus horizontal, vertical, and diagonal lines. Capture the complete spool output before serial transport. Parse/normalize the geometry and count segments; find whether duplication originates in source app, GDI/XPS conversion, or the filter. Fix only the identified stage and add a regression fixture.
3. **Driver pipeline:** first fix the GDI diagnostic harness/parser and queue-creation path. Make the CI gate require real nonempty GDI and XPS PDL captures whose commands and dimensions are validated. Keep the V4 path only if it passes the same gate.
4. **UI:** compact the actual Control Center pages; remove unnecessary nested scrolling and excess blank vertical space; test at multiple window sizes and DPI scales in English and Persian.
5. **Hardware acceptance:** after the file-capture stages pass, test on the user's actual Windows PC and HC-630 through the confirmed serial adapter/port and protocol. CI/file-port evidence is not a substitute for this. No physical plotter command should be sent during diagnostic setup.

## Release gate

Do not call the project complete or issue a release package until all of these are evidenced:
- installation/upgrade on the target Windows PC preserves the intended queue and settings;
- per-job custom media width X and feed length Y round-trip correctly through the print dialog and appear correctly in captured output;
- dimensions and layout settings appear correctly in the actual spool data;
- FreeHand and HyCAD produce one intended path per source path (no duplicate draw/cut);
- UI is compact and responsive at tested display sizes/DPI;
- one controlled physical HC-630 test completes correctly without repeated lines.

**Current conclusion:** the installer/Control Center exists and some packaging/upgrade checks pass, but printer settings persistence, reliable rendering, duplicate-line elimination, UI quality, and physical plotting are not verified. The current package must not be represented as a finished driver.


## New diagnosis — page axes, rotation and mirror (2026-12-06)

User clarification: for custom paper size, applying dimensions only to the current print job is acceptable. A permanent printer form is not required.

Source-level findings from the exact Control Center 1.5.0 CI source commit (63e9bae2f91ebbdd9ee40490f28d4f0d54372a66):

- The OEM Print Properties UI keeps mediaWidthMm and mediaLengthMm as separate values, writes them to the private PrintTicket feature, and maps the standard PageMediaSize Width/Height to those values.
- The HOSACO Layout rotation control accepts only 0 degrees or 90 degrees clockwise. The converter rotates coordinates only when RotationDegrees=90.
- The MirrorWidth flag is not a rotation. In XpsJobConverter.cpp, the filter mirrors by changing each X coordinate to mediaWidth - X after placement/clipping. This is a horizontal reflection about the roll-width axis; it cannot swap X/Y or make vertical text.
- The native XPS filter reads the job's HOSACO private PrintTicket values and applies the rotation/mirror settings. It also honors XPS Canvas/Path/Glyph RenderTransform matrices, so an arbitrary source transform can be preserved.
- The public Control Center mirror checkbox defaults to ON and writes ProgramData\\HOSACO\\HC-630\\settings.ini. The OEM Print Properties default MirrorWidth is also 1. It can therefore cause a horizontally mirrored glyph/text output, but it does not explain page rotation.
- The current V4 diagnostic GPD (HOSACO-HC630.gpd) declares LANDSCAPE_CC90. The V3 XPSDrv serial diagnostic package GPD declares LANDSCAPE_CC270. Microsoft's GPD orientation documentation states that CC90 rotates text/graphics 90 degrees counterclockwise, while CC270 rotates 270 degrees counterclockwise (90 degrees clockwise). It also states that CC90 requires a printer landscape-mode command for a device that natively supports landscape; for a portrait-only device, CC270 should be used. The existing GPD options do not contain a hardware landscape command.
- Therefore, the observed X/Y swap and vertical orientation are most consistent with an orientation/rotation path (Windows Layout set to Landscape, HOSACO Layout Rotation=90, or the wrong GPD variant), not with MirrorWidth. If the measured angle is truly 45 degrees rather than 90 degrees, the likely source is an arbitrary RenderTransform supplied by the design application; the current HOSACO rotation control does not generate 45 degrees.

Diagnostic procedure before changing production code:
1. Capture the exact installed driver model/version and the GPD actually registered for that queue. Do not infer this from the Control Center version number.
2. In the same test job use a portrait page with Width X=630 mm and Feed Y=1000 mm, Windows Layout=Portrait, HOSACO Layout Rotation=0 degrees, and MirrorWidth=OFF. Use an asymmetric test target with X and Y labels and a non-symmetric arrow.
3. Capture the XPS/PrintTicket and final spool PDL from that exact job. Record the FixedPage Width/Height, standard PageOrientation, HOSACO RotationDegrees, MirrorWidth, and the final coordinate bounds.
4. Repeat with only MirrorWidth=ON. The expected difference is X reflection only; dimensions and direction of the axes must stay unchanged.
5. Repeat with only Windows Layout=Landscape, then only HOSACO Layout Rotation=90. These isolated comparisons determine which stage rotates/swaps the page.
6. If the job still has a true 45-degree transform while Windows Layout is Portrait and HOSACO rotation is zero, inspect the XPS RenderTransform emitted by FreeHand; do not compensate by swapping the paper dimensions.

Microsoft orientation reference: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/specifying-paper-orientation
