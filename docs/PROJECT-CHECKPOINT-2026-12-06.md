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

**Current conclusion:** the installer/Control Center exists and some packaging/upgrade checks pass, but reliable rendering, duplicate-line elimination, full job-origin behavior, UI quality, and broad physical plotting acceptance are not verified. A limited 40 x 40 mm pen-square protocol test is documented as physically completed; it does not validate long-width jobs, FreeHand/HyCAD text orientation, manual-jog origin, or repeat-pass behavior. The current package must not be represented as a finished driver.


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


## New hardware-behavior diagnosis — axes, origin and repeat traversal (2026-12-06)

User's clarified acceptance behavior:
- Custom width/length is per-job; permanent Windows paper forms are not required.
- X is roll width. Y is feed direction/length. A 500 mm X width must remain the horizontal width axis; a 1000 mm Y feed length must remain vertical on the design page.
- Persian text baseline should follow X (right-to-left along the width), not be rotated to run down Y.
- The job origin should be the actual head/pen position at the start of the job after the operator has positioned/stopped it using the plotter's physical controls. The driver must not add hidden page margins or silently substitute another origin.
- A full 500 mm preliminary traverse/return followed by a second drawn image is observed. A move with the pen up must be distinguished from a second pen-down rendering pass.

### Confirmed source-level causes / risks

1. **The current origin contract contradicts the user's requirement.** In `driver-core/src/HosacoProtocol.cpp`, `JobBuilder::begin()` starts every job with `IN;PA0,0`; `JobBuilder::end()` appends `PU0,0;!PG;`. Thus the current PDL explicitly initializes the controller, uses absolute plotter coordinates, and commands a pen-up return to absolute (0,0) at job end. It does not preserve the operator's current manually parked head position as a local job origin. No current-position query or explicit per-job origin capture is implemented.
2. **HP-GL semantics support this diagnosis, but HC-630-specific behavior must still be physically confirmed.** HP documentation defines `IN` as initialization and `PA` as absolute plotting; `PR` is relative plotting from the current pen position. One HP-GL/2 reference explicitly says IN moves the pen from the anchor point to the HP-GL origin. This supports why current code may move away from a manual park point. Do not silently replace commands until the HC-630 protocol is tested with a pen.
3. **The current native filter emits one PDL stream once for one XPS page.** It accumulates FixedPage output in `wholeJob`, refuses jobs unless exactly one page is present, and calls `WriteAll(writer_, wholeJob)` once. Therefore multi-page iteration is not an explanation for the reported duplicate image in this source version. A duplicate may already exist in the source XPS geometry, may be introduced by a second job submission, or may be caused by controller interpretation of the end-of-job protocol. No complete successful PRN/serial capture of the user's repeated 500 mm job is currently available to distinguish these causes.
4. **The pen-up return is real and should not be confused with duplicate drawing.** The `PU0,0` in `JobBuilder::end()` explicitly commands travel back to absolute zero after the vector geometry. It can explain a return traversal, but it cannot alone prove why a second pen-down drawing is observed.
5. **The orientation pipeline differs between V3 and V4.** The diagnostic V4 GPD in `driver-core/package-template/HOSACO-HC630.gpd` declares `LANDSCAPE_CC90`, unsuitable for a portrait-only plotter unless it supports a real landscape coordinate mode and has the corresponding hardware command. The archived V3 serial package was inspected: its inherited Generic/Text Only TTY Orientation is `LANDSCAPE_CC270`, which is the Microsoft-recommended mapping for a portrait-only device. A Windows diagnostic dated 2026-11-29 records a V4 `HOSACO HC-630 Plotter` registration, while a 2026-12-02 log records a distinct V3 Clip-Test queue. The active FreeHand queue remains to be confirmed.
6. **Mirror is not an axis rotation.** `MirrorWidth` reflects X only. The current UI and OEM DEVMODE default it to enabled, and a missing settings.ini also defaults the filter to mirrored output. This can reverse left/right text but cannot rotate it to run along Y. It must be OFF during orientation diagnosis.
7. **The source margin defaults are zero, but job transforms can still shift/crop output.** `PageOptions` defaults margin and offsets to zero; filter default settings also set margin 0; the custom GPD block sets printable origin and cursor origin to (0,0) and printable size to the requested media width/length. The `MaxPrintableWidth: 1` value is valid for Microsoft's relative CUSTOMSIZE method and is required by the parser; it is not itself evidence of a 1-unit printable width. Nonzero HOSACO Layout margin/offset, a Windows/Unidrv orientation or printable-area transform, or a RenderTransform in the app-generated XPS can still move the art. Capture the actual job PrintTicket and FixedPage bounds before adjusting margins by guesswork.

### Required diagnostic and implementation sequence

1. Identify the exact installed queue, driver model, INF, and registered GPD path/hash on the PC. Inspect that GPD's Orientation feature. Do not infer the active GPD from the Control Center version.
2. Make an asymmetric one-page fixture with labeled X and Y axes, an arrow, a Persian text line converted to outlines, and a 500 x 1000 mm media ticket. Capture the original XPS/PrintTicket and final spool PDL to file before connecting to COM. Record FixedPage Width/Height, standard PageOrientation, HOSACO RotationDegrees, MirrorWidth, MarginMm, OffsetXmm, OffsetYmm, placement mode, RenderTransform matrices, and PDL coordinate bounds.
3. For the portrait-only roll coordinate system, explicitly define the correct Windows GPD Orientation mapping (do not blindly inherit Generic/Text Only orientation and do not use CC90 without a hardware landscape command). Ensure the normal portrait job preserves X=width and Y=feed length. Keep HOSACO rotation at 0 for this baseline.
4. Establish origin semantics as a product decision: current physical head position at the beginning of each job is local (0,0), unless the owner explicitly selects fixed device origin. A candidate relative-coordinate implementation may use `PR` deltas and omit `IN`/absolute return, but must be tested on hardware with a pen and safe travel area before release. Never send an unvalidated test to the blade.
5. Separate the reported first traverse, return, and second drawing by instrumenting the full PDL: count `IN`, `PA`, `PR`, `PU`, `PD`, and `!PG`; identify pen-up versus pen-down movement; compare the exact vector geometry sequence for duplicates. Then capture serial bytes or an equivalent safe device-side trace. If PDL has one pen-down geometry set but the device draws twice, investigate the end marker/controller protocol. If PDL contains two sets, trace XPS/PrintTicket/source app before changing controller commands.
6. After file-only evidence shows one correct geometry set and correct coordinate bounds, perform one controlled physical pen test at a small size first, then the 500 mm width test. Verify that manually jogging/parking the head defines the expected start point and that the job does not return to a stale absolute zero.

References:
- Microsoft GPD orientation: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/specifying-paper-orientation
- Microsoft CUSTOMSIZE printable-origin rules: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/supporting-user-defined-paper-sizes
- HP-GL/2 command semantics: https://www.hp.com/ctg/Manual/bpl13211.pdf


### Orientation correction after direct archive inspection (2026-12-06)

The V3 production serial GPD was inspected in the archived HOSACO V1.2 diagnostic bundle. The built V3 file contains `LANDSCAPE_CC270`, not CC90; its original inbox `TTY.GPD` and the generated `HOSACO-HC630-V3.gpd` both use this setting. That is the appropriate Unidrv mapping for portrait-only hardware, according to Microsoft. The V4 diagnostic template in the same archive uses `LANDSCAPE_CC90`. A user PC report from 2026-11-29 registered a V4 driver model named HOSACO HC-630 Plotter with DataFile HOSACO-HC630.gpd; the V3 Clip-Test queue observed on 2026-12-02 is a separate queue. This makes the exact active queue / DataFile / orientation value a required fact before further orientation changes; do not claim the V3 production orientation is defective.

## Implementation checkpoint — current-head origin / normal X/Y output (2026-12-06)

Active implementation branch: hc630-standalone-driver-v1
Latest source commit when recorded: ab82efbc27611b3f3e7cc9dc029dd3bbab7a34bb

### Source changes made

- Added OriginMode::CurrentHeadRelative to JobBuilder; XPS PageOptions defaults to this mode. Relative jobs begin with PR;PU, emit subsequent pen-up / pen-down movements as deltas from the page's (0,0), and finish with PU;!PG. They do not send IN, PA0,0, or the old PU0,0 absolute return. The operator's current physical head position is therefore treated as the local page origin.
- Kept the standalone square protocol utility on the old absolute sequence. This preserves the only documented 40×40 mm physical-square test command; the new relative sequence has not yet been sent to the actual HC-630.
- Updated XPS geometry test expectations for relative output, including offsets, center/fit, 90° rotation, X-mirror, duplicate/reversed vector segments, shared edges, and nearby distinct lines. Protocol test additionally asserts the relative sequence does not contain IN or the final absolute-zero return.
- Changed fresh defaults for Control Center / OEM UI / filter to MirrorWidth=0. Mirror remains a user option and any explicit saved MirrorWidth=1 is still honored; old user settings are not silently overwritten.
- Changed the V4 diagnostic GPD and its minimal diagnostic fixture to LANDSCAPE_CC270; the build now asserts CC270 and rejects CC90 for this portrait-coordinate plotter. V3 production GPD is generated from Generic / Text Only TTY and is separately asserted to retain inherited CC270.
- Corrected the OEM UI round-trip assertion that still expected the old default mirror value 1; it now verifies the intended default value 0.

### Windows CI evidence

- Run #47656192199 was triggered before the mirror round-trip assertion was updated. Core job passed. The driver/package job built and signed the filter but failed the OEM UI verification with 0x80004005 because HosacoVerifyPlugin() still asserted settings.mirrorWidth != 1. All later packaging steps were skipped. This was an outdated test expectation, not a native UI compilation error.
- The assertion was corrected in commit 8dc1bfa1e3b4dc8e53095a84a121c1dbfa161ea6.
- Run #47656623168 (source commit ab82efbc27611b3f3e7cc9dc029dd3bbab7a34bb) started. Its Windows core/build/test job passed, including ProtocolTests and XpsGeometryTests plus assembly/upload of the small hardware pen-test package. Its driver/package job was still in WDK/SDK restore when this checkpoint was written; no driver installer/package result is claimed yet.
- Run #47656515343 is the separate V1.3.1.4 responsive UI/media preset upgrade validation, started on the same branch. It passed .NET setup, WDK/SDK restore, and downloads of previous signed packages; Windows native package build/upgrade validation was still running. Do not conflate this UI workflow with physical plotter validation.

### Remaining functional caveats / next gates

1. **Physical origin test required.** The HP-GL relative-mode implementation is unit-tested, not HC-630 hardware-tested. Before a blade/knife is installed, fit a pen, secure paper, jog the head to a known safe corner, and run a very small 20×20 mm axis cross/square. Verify the first move is relative to that parked point, no unexpected home/zero return occurs, and no movement crosses the safe area. Do not use the 500 mm traverse test until that small test passes.
2. **!PG is intentionally retained.** It is present in the only previously confirmed physical square sequence and in the recorded Inkcut COM8 finish sequence. Its exact HC-630 effect in the new relative mode is not separately verified; do not remove or assume it is harmless without a device test.
3. **50 cm double traverse is not yet isolated.** Current source sends one assembled PDL stream once for one XPS FixedPage and has duplicate/reversed-edge suppression tests. Relative mode removes the explicit initialization and absolute-zero return that could cause large blank traversals. However without a complete current-job XPS/PRN/serial trace, it is not proven whether the additional traverse comes from !PG, the app's XPS page geometry/PrintTicket, a duplicate print submission, or controller behavior.
4. **Persian RTL is not fully supported by the current Glyphs path.** Filter currently rejects non-zero XPS BidiLevel; the DirectWrite glyph builder only supports a strict BMP one-code-unit/one-glyph LTR subset and does not perform Arabic/Persian shaping. If FreeHand serializes Persian text as XPS Glyphs with BidiLevel, this remains unsupported and must fail closed. If the application outlines text to Path geometry, its geometry and any XPS RenderTransform must be checked instead. Do not claim general Persian text support until a FreeHand-generated XPS fixture is tested and an RTL-safe implementation is validated.
5. **Current queue / driver model must be confirmed.** Prior machine diagnostics identify both a V4 registration and a separate V3 Clip-Test queue. Verify the actual queue's DriverName, MajorVersion, and registered DataFile GPD before attributing the vertical output to V4 CC90 or V3 CC270.
6. **No install/release claim.** The current code changes are in an active development branch. No new release installer, no successful full driver workflow, and no physical HC-630 relative-origin test had been verified at checkpoint time.

Relevant current implementation sources:
- driver-core/src/HosacoProtocol.hpp / .cpp
- driver-core/src/XpsJobConverter.hpp / .cpp
- driver-core/tests/ProtocolTests.cpp
- driver-core/tests/XpsGeometryTests.cpp
- driver-core/windows-ui/HOSACOUI.cpp
- driver-core/windows-filter/HOSACOFilter.cpp
- tools/HOSACO-ControlCenter/MainForm.cs
- .github/workflows/build-windows.yml


## Follow-up validation checkpoint — latest source HEAD (2026-12-06 14:04 UTC)

Latest development source HEAD: 4ce8ddd43245cde31a7b217dcba912940bffe1f6
Active branch: hc630-standalone-driver-v1

### Confirmed on the latest source HEAD
- The Windows x64 core build succeeded.
- CTest passed all three suites: ProtocolTests, XpsGeometryTests, XpsDirectWriteFontTests (3/3).
- The test package containing the HC-630 pen-test utility assembled and uploaded successfully (artifact from run #47658355886; do not mistake it for a releasable installer or physical test result).
- The core source now explicitly validates relative-origin protocol, blank-page no-op behavior, and DirectWrite's RTL flag for pre-shaped Glyph runs. RTL/cluster software tests pass, but FreeHand-generated Persian XPS and physical Persian printing remain untested.

### Latest available full driver workflow result before this HEAD
Run #47657757606 (source commit 652fa43e97bf2a361be528150d41a83c418b9549):
- Filter DLL compile, CAT signing, OEM UI build/verification, WPF XPS smoke utility build, V3 installer build and GPD validation all passed.
- Native V3 WPF/XPS path passed and emitted 1,092 bytes of HC-630 PDL.
- Native duplicate-XPS-Path regression passed: two independent identical XPS paths produced exactly one HP-GL pen-down command (31-byte PDL capture).
- Main V3 queue GDI path failed in the StandardPrintController test; GDI control and GDI vector tests reported failures in that queue. However isolated OEM-UI-OFF and legacy-CUSTOMSIZE/OEM-UI-OFF V3 diagnostic clones each passed both default-media and 300x400 CUSTOMSIZE GDI vector PDL probes. Each output was 70–72 bytes with relative-mode HP-GL markers. This narrows the GDI issue to queue/GPD/OEM-UI configuration rather than proof that all V3 GDI rendering is broken.
- OEM-UI-ON A/B clone validation did not complete because the expected HOSACOUI.dll dependency was not present in the generated driver dependent-file list; this is a build/test packaging dependency issue to fix, not evidence that the plug-in itself failed to compile.
- Overall workflow failed its mandatory combined V3/V4 print-path gate. V4 did not pass either.
- That complete run preceded the later blank-page, RTL cluster, and relative-PDL smoke-harness fixes; it is not the final result for current HEAD.

### Current in-flight validation
Run #47658355886 targets current HEAD 4ce8ddd43245cde31a7b217dcba912940bffe1f6:
- Core job passed all three test suites and uploaded the hardware pen-test utility.
- Driver/package job passed WDK/SDK restore, filter build/sign, native OEM UI verification, and .NET 8 setup; the WPF/XPS smoke build was running at checkpoint time. No full driver test or install result is claimed yet.

### Next actions
1. Complete run #47658355886 and inspect its exact PDL capture, WPF/GDI results and package status.
2. Keep the known passing XPS + duplicate-path result as a regression gate.
3. Isolate why the production V3 main queue and OEM-UI-ON GDI path differ from the OEM-UI-OFF isolated clone; do not weaken the test by accepting a blank/form-feed-only file.
4. Confirm the generated PDL starts with CR/LF + PR + PU and does not send IN, PA0,0 or an absolute PU0,0 page-end return.
5. Before any release, run a small pen-only 20x20 mm origin/axis test on the actual HC-630. Relative mode has not yet been hardware-verified. Do not send a large traverse or knife job until that passes.
6. Confirm FreeHand's own XPS output for Persian text (Glyphs Indices, BidiLevel, clusters or outlined Path geometry). Current DirectWrite RTL support is limited to already-shaped explicit XPS Indices; no auto Arabic/Persian shaping is claimed.

## GDI pipeline findings — Windows run 47658355886 (2026-12-06)

Source commit tested: 4ce8ddd43245cde31a7b217dcba912940bffe1f6. The WDK-built native filter and OEM preferences plugin compiled, the signed V3 package and standalone installer were assembled, and the primary V3 queue registered. Final V3 gate still failed.

Observed:
- WPF/XPS path: PASS; produced a 1,092-byte HC-630 PDL.
- Duplicate-XPS-path regression: PASS; fixture contained two identical Path elements and the resulting PDL contained exactly one HP-GL pen-down segment.
- Main production V3 queue GDI (default and custom 300x400): FAIL. The generic .NET PrintDocument path throws Win32Exception 0x80004005 at StandardPrintController.OnEndPage (The operation completed successfully). This is distinct from the Core software geometry tests.
- Main production V3 queue's empty GDI StartDoc control and custom-size empty control also fail at OnEndPage. The generic inbox GDI StartDoc control passes; the HC-630 custom Unidrv paper-size queue's empty control fails earlier with invalid handle.
- Isolated V3 OEM-UI-OFF clone: empty default/custom-size controls PASS without output; visible GDI vector jobs PASS for default and custom size, producing 70-byte HP-GL PDL.
- Isolated legacy-CUSTOMSIZE + OEM-UI-OFF clone: same visible GDI vector probes PASS (70/72-byte PDL).
- OEM-UI-ON variants did not reach print tests in this run because the A/B script incorrectly required a legacy HOSACOUI.dll name in addition to the unique DLL filename it had deliberately staged. This was an invalid harness assertion, not a product test result.

Interpretation:
- Generic GDI-to-HC-630 vector output is achievable in the V3 filter pipeline. The OEM-UI-OFF isolated queue passes both default and custom-size vector tests.
- The production queue's GDI failure is not caused by the generic PrintDocument fixture alone; identical vector probe passes in the OEM-UI-OFF clone.
- OEM UI remains a leading but unproven cause until the OEM-UI-ON A/B clone actually runs. Do not remove the production OEM UI based on this evidence alone.
- The blank-page no-op code works in the OEM-UI-OFF test variant. It does not repair the main production queue by itself; that queue still reports OnEndPage failure.
- The 70-byte output is a controlled synthetic rectangle/diagonal, not the user's FreeHand/HyCAD print and not a physical plotter test.

A/B harness correction:
- Commit cb6e96bf1819b7d1c4a6d0db5d4e2e44e94388cc removed the contradictory legacy DLL-name assertion. OEM-ON now checks the unique renamed OEM DLL actually listed in the driver package dependencies. The next full V3 workflow must be allowed to complete before drawing conclusions.

### Latest branch/CI state at checkpoint update

- Active development branch HEAD: cb6e96bf1819b7d1c4a6d0db5d4e2e44e94388cc.
- Core Windows x64 job for run 47658608382 passed (ProtocolTests, XpsGeometryTests, XpsDirectWriteFontTests).
- Driver package job 146110924499 in run 47658608382 had completed filter build/signing, OEM UI plugin verification, WPF XPS smoke utility build, V3 GPD and installer build; it was still executing the INF/queue isolation sequence before the final GDI A/B and final pipeline gates.
- Separate UI/upgrade job in run 47658608521 was still running. No fresh customer release package is claimed.
- No COM port was opened and no serial bytes were sent in these CI runs. No physical HC-630 relative-origin, RTL or 500 mm traverse test has been done.

### Durable known output from A/B run 47658355886

Artifact HOSACO-GDI-Vector-Diagnostics.zip (artifact ID 15991621871) contains:
- OEMOFF default and CUSTOM300X400 vector PDL: 70 bytes each, identical SHA256 95FECF27663B4CE7B7D599D876CC0B39F8BB3CF0BC2E74775D8B2F81982DACFE.
- LEGACY-OEMOFF default PDL: 70 bytes; CUSTOM300X400 PDL: 72 bytes.
- Empty CUSTOM300X400 page: 0 bytes (expected, no plotter commands).
- OEMON A/B was blocked by the false DLL-name assertion; no OEMON print result exists in this run.

## OEM UI / GDI root-cause A/B and API correction (2026-12-06)

### Confirmed A/B result — run 47658608382, job 146110924499

- Isolated V3 OEM-UI-OFF: empty GDI controls pass; default-size and 300x400 CUSTOMSIZE GDI vector jobs both pass and produce 70-byte HP-GL PDL.
- Isolated V3 OEM-UI-ON: empty GDI controls fail at StandardPrintController.OnEndPage with 0x80004005; both default-size and CUSTOMSIZE vector jobs fail at the same stage and no PDL capture file is produced.
- Repeating with legacy CUSTOMSIZE geometry gives the same split: OEM-UI-OFF passes both vector probes; OEM-UI-ON fails both.
- This establishes that the OEM UI plug-in path itself causes the GDI failure under this Windows CI configuration. It is not a custom media size or vector-geometry-only defect. OEM-ON does not restore GDI even with legacy CUSTOMSIZE.
- Main V3 production queue's default/custom GDI path fails identically; WPF/XPS still passes and duplicate-XPS-Path regression still produces exactly one PD segment.
- OEM-UI-OFF PDL for the controlled GDI rectangle/diagonal fixture is 70 bytes, SHA256 95FECF27663B4CE7B7D599D876CC0B39F8BB3CF0BC2E74775D8B2F81982DACFE. This is a synthetic CI test, not a FreeHand or physical device result.

### Exact OEM UI API contract violation found and corrected

- In driver-core/windows-ui/HOSACOUI.cpp, HosacoPlugin::DeviceCapabilities previously returned E_NOTIMPL unconditionally.
- Microsoft's IPrintOemUI::DeviceCapabilities documentation explicitly says that when the plug-in does not customize a capability, it must copy the incoming dwOld value into dwResult and return S_OK. Returning E_NOTIMPL is not the documented pass-through behavior. Reference: https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/prcomoem/nf-prcomoem-iprintoemui-devicecapabilities.
- Commit 34037428e71e05a5e691cc8442d05c1685883d2e changes DeviceCapabilities to validate dwResult, copy dwOld unchanged, and return S_OK. HosacoVerifyPlugin now exercises a sentinel-value pass-through and null-output-pointer E_POINTER case.
- The exact A/B must be rerun on this commit before saying the API correction fixed GDI. A code-level API-contract correction is not a runtime pass.

### Latest Windows workflow state at checkpoint time

- Active source branch HEAD: 5f3168d449fa221a7990b35f2db67553ea6ecb27. It includes the DeviceCapabilities pass-through implementation and a 500 mm X-axis single-segment relative-origin protocol test.
- Run 47659703323 is the full driver/filter/GDI matrix for this latest source; core Windows x64 job 146114181990 passed. Driver package job 146114394771 was restoring WDK/SDK packages and had not yet run the OEM UI/GDI A/B at checkpoint time.
- Run 47659606885 tests the native OEM UI and versioned UI upgrade using source commit 34037428e71e05a5e691cc8442d05c1685883d2e; its Windows job 146113914906 had built through setup and was still running the native UI/upgrade test step.
- Run 47659317889 (earlier commit c3127d6f093626673525224a116f53f2eb474ce5, before the DeviceCapabilities fix) completed core tests successfully but failed the main V3 GDI gate. Its OEMON/OEMOFF matrix reproduced the same A/B split. Do not treat it as a test of the new DeviceCapabilities fix.

### Next no-repeat test

1. Inspect run 47659606885 UI upgrade job first: the plugin self-test and UI-only GDI regression now exercise the DeviceCapabilities correction with the previous filter package.
2. Inspect run 47659703323 full V3 package job: OEMON/OEMOFF A/B and main V3 default/custom GDI must be rerun on the same updated plugin code. If OEMON now passes, record that before progressing to installation artifact review. If it still fails, isolate IPrintOemPrintTicketProvider callbacks separately from IPrintOemUI, keeping the GDI-off clone as control.
3. Do not rerun the previous OEMOFF/legacy CUSTOMSIZE tests unless source or harness changes. Their outcome is already established above.


## OEM UI DeviceCapabilities correction — Windows evidence (2026-12-06)

Latest implementation branch at this update: `hc630-standalone-driver-v1`, source HEAD `0d35b2bdd6d6ec19823e90a453f0d63a80224b77`.

### New runtime evidence

- Run `47659606885` (source `34037428e71e05a5e691cc8442d05c1685883d2e`) installed the exact previous V1.3.1.1 driver package and reproduced its stale OEM UI DLL hash before upgrading.
- The upgraded versioned OEM UI module `HOSACOUI-V131-EE23939447A42D5E.dll` was installed and its SHA-256 verified as `EE23939447A42D5E1EAEF044B81825DAD25DCF1899572E406A2E573460951535`.
- The existing Windows queue was updated/reused and all native Printer Properties / Printing Preferences pages appeared. The real Windows UI test reported resize/reflow PASS for the native Device, Paper/Quality, Layout, and Advanced pages. The custom paper dialog's actual HWND also resized/restored; it retained width X and feed length Y separately, and the save/delete controls passed. This is native Windows printer-settings UI evidence, not proof that the main Control Center window is responsive.
- Its native GDI File-Port test now passed and captured a 137-byte legacy-absolute HP-GL payload using the new OEM UI plug-in. This is the first positive GDI runtime evidence after the `IPrintOemUI::DeviceCapabilities` pass-through correction (commit `34037428...`). It suggests the documented API pass-through correction resolved the earlier OEM-ON GDI failure with the previous filter package; it does not yet prove the current relative-origin production filter queue passes.
- The same workflow subsequently failed its XPS PathGeometry smoke because that stage still invoked the strict current-head-relative verifier against the deliberately reused previous V1.3.1.1 filter. The new filter's relative PDL contract must not be retroactively required from this old filter fixture.

### Harness correction already committed

- Added `--pathgeometry-property-smoke-legacy` to the XPS smoke utility and changed the UI-only upgrade script to use that switch with its old baseline filter. The ordinary `--pathgeometry-property-smoke` remains strict and continues to require the current relative-origin contract for current-driver tests.
- Commit `0d35b2bdd6d6ec19823e90a453f0d63a80224b77` contains that harness correction.
- The old UI-upgrade workflow has been restarted on this correction as run `47660004144`; its result is not yet available.

### Current full-driver gate

- Run `47659703323` tests the DeviceCapabilities correction on the new current source (commit `5f3168d449fa221a7990b35f2db67553ea6ecb27`). Its core build and all three native test suites passed.
- Its signed filter/OEM UI/package build and diagnostic package preparation passed. It is currently in the isolated V3 GDI A/B stage; no OEM-ON result or final combined pipeline result is yet recorded.
- Do not repeat the OEM-OFF or legacy-CUSTOMSIZE control tests from the previous source; their 70–72 byte PDL outputs and hashes are already recorded above. The next decisive observation is OEM-ON GDI for the DeviceCapabilities-corrected plugin, followed by main V3 queue GDI and XPS.

### Known implementation cleanup

- Control Center fresh Mirror default is OFF, but one install-success status string still claimed it is ON. Commit after this checkpoint should correct the text; do not infer actual state from that stale status string.
- CI upgrade evidence used a temporary Local File Port only. No COM port was opened and no serial bytes were sent. No physical HC-630 test was performed.


## Follow-up CI results — UI upgrade passes; production OEM-ON GDI remains blocked (2026-12-06)

Current development branch HEAD at the time of this update: `0d35b2bdd6d6ec19823e90a453f0d63a80224b77`. This HEAD adds only the UI-upgrade smoke contract correction; it does not change the production filter or OEM UI implementation from the tested driver build.

### UI upgrade / native settings workflow — PASS

Run `47660004144` on current branch HEAD `0d35b2b...` completed successfully.

- The exact previous V1.3.1.1 package with the stale `HOSACOUI-V131.dll` was installed first; its old hash was verified.
- Upgrade reused the existing queue and verified the versioned replacement OEM UI DLL hash `AB5D312161198C92D4EC8D5C0DAD4CEB5D79D3BA20DC7607A5E51C9BA3F3178E`.
- All native Windows Printer Properties / Printing Preferences pages appeared.
- The actual native Windows reflow/resize checks passed for the Device, Paper/Quality, Layout and Advanced pages. The custom paper modal also passed its HWND resize/restore and width-X-before-feed-length-Y checks.
- Native Win32 GDI vector test produced 137 bytes and passed against the previous V1.3.1.1 absolute-coordinate filter.
- Direct XPS Path.Data/PathGeometry smoke produced 1,416 bytes of HC-630 PDL and passed against that same previous filter.
- The workflow's earlier false failure was fixed by adding a legacy-contract switch exclusively to the UI-upgrade test. The strict current-head relative-origin test remains unchanged for current production-driver workflows.
- A clean V1.3.1.4 installer artifact was produced by this UI workflow. Do not distribute it as a complete HC-630 driver release: its test basis includes the previous filter package and it does not pass the full production driver gate.

### Full current-filter validation — FAIL / not release-ready

Run `47659703323` tests source commit `5f3168d449fa221a7990b35f2db67553ea6ecb27`, which contains the OEM UI `DeviceCapabilities` correction.

- Core build and all three test suites passed; native filter, OEM UI, driver package, GPD validation and V3 installer build completed.
- The production V3 queue: WPF/XPS output PASS; duplicate XPS Path regression PASS; GDI control/vector path FAIL. The overall mandatory V3 combined WPF/XPS + GDI gate failed. V4 still did not create the intended HOSACO queue.
- Controlled OEM-UI A/B: OEMOFF default and CUSTOM300X400 vector probes both PASS (70-byte HP-GL PDL each); legacy-CUSTOMSIZE OEMOFF also PASS (70/72 bytes). OEMON fails GDI even on the empty-page control at StandardPrintController.OnEndPage; default and custom vector probes likewise fail and create no PDL. Legacy-CUSTOMSIZE OEMON also fails. Thus the failure is reproduced with both modern and legacy CUSTOMSIZE declarations and is strongly associated with OEM UI being enabled in this V3 package.
- The source-level `IPrintOemUI::DeviceCapabilities` pass-through correction was necessary to satisfy the documented API contract, but the OEMON A/B result proves it is not sufficient to resolve the production V3 GDI failure.
- The positive GDI result in the UI-only upgrade workflow does not contradict the failing OEMON A/B: that UI workflow used the previous filter package and a different existing queue/upgrade configuration. It does not substitute for the controlled OEMON clone on the current production V3 package.

### Next targeted investigation

1. Do not rerun OEMOFF or legacy-OEMOFF controls unchanged; they have clear passing captures and hashes.
2. Instrument the OEM UI plug-in's `DevMode` and `IPrintOemPrintTicketProvider` callbacks (entry, mode, pointers/buffer sizes, and HRESULT) and preserve per-variant logs in the GDI A/B artifact. Current trace captures `GetInfo`, `PublishDriverInterface`, and property-sheet entry only; it does not identify whether the DEVMODE or PrintTicket provider path causes the OEMON EndPage failure.
3. Build one controlled diagnostic clone with the PrintTicket provider interface withheld but the OEM UI pages/DEVMODE path retained. Compare against normal OEMON and OEMOFF. This isolates provider callbacks without removing the whole UI module as a production workaround.
4. Only when OEMON GDI passes on the current V3 package should the full combined gate be rerun and considered eligible to proceed to target-PC installation review.

No COM port or serial commands were used in these workflows. No physical HC-630 test was performed.


## Diagnostic implementation — isolate OEM UI/DEVMODE from PrintTicket provider (2026-12-06)

Current source branch: `hc630-standalone-driver-v1`  
Current implementation commit: `370f2fd8f68770261def3d92b06426800cd11633`  
Active validation run: `47661406644` — https://github.com/ehsanahangar/hosaco/actions/runs/47661406644

### New isolation design committed

- The production OEM UI build remains the normal flavour and continues to expose both `IPrintOemUI` and `IPrintOemPrintTicketProvider`.
- A separate MSBuild flavour, selected by `HosacoDisablePrintTicketProvider=true`, writes to `bin/NoPrintTicketProvider` and defines `HOSACO_DISABLE_PRINTTICKET_PROVIDER`. It must not overwrite the normal package DLL.
- The diagnostic-only binary still exposes the OEM UI and retains `DevMode(OEMDM_SIZE/DEFAULT/CONVERT/MERGE)`. It returns `E_NOINTERFACE` for `IID_IPrintOemPrintTicketProvider` and `CLASS_E_CLASSNOTAVAILABLE` for `CLSID_OEMPTPROVIDER`.
- Its exported `HosacoVerifyPlugin` self-test explicitly checks the UI resources, `DeviceCapabilities`, provider-unavailability contract and DEVMODE size/default/convert/merge round-trips.
- Added runtime tracing for OEM UI `DevMode` mode, buffer size, input/output pointers and HRESULT; provider callback entry traces cover BindPrinter, GetSupportedVersions, namespace lookup, PrintTicket/DEVMODE conversion, capability completion, validation, and provider helper publication.
- The GDI A/B script accepts the isolated DLL as an external input and has a focused `-OnlyPrintTicketProviderVariant` mode. This creates only the PT-OFF clone and runs the same empty-page and vector GDI probes for default/custom media. OEMOFF/OEMON/legacy controls are not rerun by this focused run.
- Per-variant `OEMUI-runtime.log` is copied into the GDI diagnostic evidence folder after the focused PT-OFF run.
- The diagnostic DLL and SHA256 record are uploaded with the GDI evidence. It is not embedded in or substituted for the production package.

### CI trigger and workflow correction

- First implementation commit `6dea71281a5114787de2ec2e4f5578eb8320dc87` triggered a zero-job workflow because the UI build step accidentally left an extra name-only .NET step in the YAML. No build/test ran on that attempt.
- The duplicate step was removed in `446155809808a3f7ecb45fde2c8f08a92ab6459e`. Since `.github/workflows/build-windows.yml` is intentionally listed in the workflow's `paths-ignore`, that YAML-only fix did not trigger a new driver workflow by itself.
- Added a diagnostic source/script comment and explicit DevMode HRESULT trace in `370f2fd8f68770261def3d92b06426800cd11633` so the non-ignored `driver-core/scripts/` change triggers the Windows validation workflow.
- Run `47661406644` is the current valid run. Core build completed successfully and its three test suites passed; the driver-package job was restoring WDK/SDK packages at the last status check. OEM UI normal build, PT-OFF build/self-test and GDI capture have not yet been reported by this run.

### Do not repeat

- Do not rerun the previous OEMOFF or OEMON control matrix unchanged. Those results are recorded in the previous checkpoint section.
- The next decisive result is the focused PT-OFF queue registration, OEM UI/DEVMODE self-test, and GDI default/custom capture. Compare it to the already-recorded OEMOFF pass and OEMON failure on the same production V3/GPD source.
- If PT-OFF still fails, examine the saved runtime callback trace. If it passes, the provider interface/class activation is strongly implicated; it is still not sufficient by itself to decide a production design change until the per-job width/length PrintTicket path and UI settings are revalidated.

No COM port is opened and no serial output is sent by this diagnostic run. No physical HC-630 test is involved.


## Focused PT-OFF GDI result — OEM UI and DEVMODE retained (2026-12-06)

Windows Actions run: `47661406644`  
Source commit: `370f2fd8f68770261def3d92b06426800cd11633`  
Evidence artifact: `HOSACO-GDI-Vector-Diagnostics.zip`, artifact ID `15993525609`  
OEM UI PT-OFF binary SHA256: `E30C72027F2F6E75E6B94D861E127B6E9244FAEA67EBB6F227CBC2B89C9D3ABA`

### Focused PT-OFF result — PASS

- The diagnostic V3 XPSDrv package registered successfully as `HOSACO HC-630 OEM UI On PrintTicket Provider Off Diagnostic`, with its own local File Port and the exact PT-OFF OEM UI DLL listed as a dependent file.
- The package retained the production GPD, XPS filter, pipeline config, OEM UI class, property pages and private OEM DEVMODE; the PrintTicket provider CLSID and `IPrintOemPrintTicketProvider` interface were intentionally unavailable in this flavour.
- GDI empty-page control: PASS.
- GDI empty CUSTOM300X400 control: PASS; zero-byte capture was expected for an empty page.
- GDI vector PDL, default media: PASS, 70 bytes.
- GDI vector PDL, CUSTOM300X400: PASS, 70 bytes.
- Both visible-vector captures have identical SHA256 `95FECF27663B4CE7B7D599D876CC0B39F8BB3CF0BC2E74775D8B2F81982DACFE` and the same HP-GL payload. The test only establishes a valid non-empty PDL capture, not a physical plot or real-world geometry correctness.
- PrintService Operational events 307 and 842 confirm the two vector jobs were processed successfully by the Microsoft XPS print processor with Win32 error 0.
- The runtime OEM UI trace was decoded from UTF-16LE:
  - 1,572 lines log `IPrintOemUI::DevMode`; all observed DevMode callback HRESULT values are `0x00000000`.
  - `GetInfo` and `PublishDriverInterface` callbacks were observed.
  - No `IPrintOemPrintTicketProvider` callback was present.
  - The provider CLSID was denied 24 times by the diagnostic build, confirming the class-activation path was actively blocked during the successful print run.
- This is strong evidence that the earlier OEMON GDI failure is associated with the PrintTicket-provider class/interface path, not with the OEM UI pages or private DEVMODE by themselves.

### Important limitation — next narrower isolation

The just-completed PT-OFF test withheld **both** the PrintTicket provider CLSID and its interface. It therefore does not yet distinguish:
1. failure when Unidrv activates/resolves the `CLSID_OEMPTPROVIDER` class, from
2. failure later when Unidrv obtains/uses `IID_IPrintOemPrintTicketProvider` and calls provider methods.

Do not remove the provider permanently from production on this single A/B. The provider currently carries per-job PrintTicket conversion for media X/Y, layout, rotation and mirror settings. Disabling it outright could regress an accepted requirement.

### Next test committed to the plan

Build one more isolated flavour where:
- `CLSID_OEMPTPROVIDER` remains available and returns the normal class factory;
- the class factory is allowed to instantiate the plug-in, but `QueryInterface(IID_IPrintOemPrintTicketProvider)` deliberately returns `E_NOINTERFACE`;
- `IPrintOemUI` and all OEM DEVMODE operations remain unchanged;
- the same default/custom empty-page and vector GDI probes run through a separate V3 diagnostic queue;
- callback traces and PDL hashes are saved.

This will separate provider class registration/activation from provider interface availability. A pass would implicate the provider IID/interface contract; a failure while the PT-OFF class-blocked variant passes would implicate class activation or discovery. No production behaviour changes until per-job custom media and PrintTicket roundtrip are revalidated.

No COM port or physical HC-630 command was used in run 47661406644. The main release gate remains failed; no installer release is approved.


## Second PrintTicket isolation variant committed (2026-12-06)

New source commit: `8780e0206fe1c0b6a2290de2bb964fd275e7a92e`  
New main driver CI run: `47662434579`  
Focused diagnostic target: distinguish provider CLSID/class activation from provider IID availability.

The prior PT-OFF evidence is confirmed:
- The PT-OFF queue registered with the same production V3 GPD and XPS filter, OEM UI enabled, private DEVMODE retained, and provider CLSID + IID blocked.
- Empty-page default and CUSTOM300X400 controls passed.
- Vector default and CUSTOM300X400 jobs both passed with 70 bytes and identical SHA256 `95FECF27663B4CE7B7D599D876CC0B39F8BB3CF0BC2E74775D8B2F81982DACFE`.
- Runtime trace contained 1,572 DevMode entries, all logged HRESULT values `0x00000000`; 24 provider CLSID denial entries; no PrintTicket provider callback entries. The OEM UI GetInfo and PublishDriverInterface calls were observed.
- Artifact `HOSACO-GDI-Vector-Diagnostics.zip`, ID `15993525609`, has been inspected directly. The two 70-byte vector PDL files are byte-identical; this does not prove physical geometry correctness.

### New diagnostic variant: PT-IID-OFF

- Normal production OEM UI remains untouched.
- The existing PT-OFF macro remains for the prior class-blocked case.
- New macro `HOSACO_DISABLE_PRINTTICKET_INTERFACE_ONLY` rejects `IID_IPrintOemPrintTicketProvider` from `QueryInterface` but deliberately leaves `CLSID_OEMPTPROVIDER` registered and its class factory available.
- The new native self-test checks both sides:
  - class factory lookup for `CLSID_OEMPTPROVIDER` must succeed;
  - factory CreateInstance for `IID_IPrintOemPrintTicketProvider` must return `E_NOINTERFACE` with a null output pointer;
  - OEM UI and private DEVMODE size/convert/merge tests must still pass.
- A separate build output folder `NoPrintTicketInterfaceOnly` prevents overwriting the regular or previous PT-OFF diagnostic DLL.
- The GDI script has a focused `-OnlyPrintTicketInterfaceVariant` mode and will create only the `PT-IID-OFF` clone. It uses the same default/custom empty controls and default/custom vector captures. No OEMOFF/OEMON control repeats are scheduled.
- Runtime callback logs and the interface-only DLL/hash will be uploaded as evidence.

### Current state

- Source commit `8780e0206fe1c0b6a2290de2bb964fd275e7a92e` has been pushed.
- Main driver Windows CI run `47662434579` has started; core job `146122770374` was in x64 configuration at checkpoint time.
- UI/upgrade workflow `47662434609` also started because the shared OEM UI source changed; its outcome is separate from the driver/PT-IID diagnostic.
- No PT-IID-OFF build/self-test or GDI capture result is available yet.
- Production remains blocked; no release installer has been approved. No physical HC-630 or COM test was performed.


## PT-IID-OFF first CI attempt and workflow scope correction (2026-12-06)

- Test source commit `8780e0206fe1c0b6a2290de2bb964fd275e7a92e` compiled the standard OEM UI and the broad PT-OFF DLL; the broad PT-OFF self-test passed and its SHA256 was `0DB1A75DB5FFB3E81336FE25F6EFBA8AB1A79181595F6C57979CFB814F36A0F4`.
- Its next build command for the IID-only DLL was accidentally placed in the following PowerShell verification step, where `$msbuild` and `$solution` had not been initialized. It failed before building the IID-only binary; no PT-IID-OFF GDI queue was created and no conclusion about provider IID behaviour was made.
- The focused A/B script still ran because its workflow step is deliberately `continue-on-error`; it logged a missing source package after earlier build steps were skipped. That empty diagnostic attempt is not a print result.
- Corrected workflow commit: `25fd70ecffa77ec6b4dbb67b79bf60ad7b2d5a54`. The IID-only build now occurs inside the original PowerShell process where `$msbuild` and `$solution` are initialized; the IID-only self-test remains a separate step.
- Added a source/script comment change so the driver workflow reruns despite `.github/workflows/build-windows.yml` being in `paths-ignore`.
- Corrected validation run `47662803294` is queued; its result is not yet available.

Do not repeat or count this failed attempt as an IID-only test. The next valid result must show:
1. the PT-IID-OFF DLL built and its self-test passed (CLSID/class factory S_OK, CreateInstance(IID provider) E_NOINTERFACE, OEM UI/DEVMODE round-trip PASS);
2. the PT-IID-OFF queue registration and unique OEM DLL dependency passed;
3. empty default/custom GDI controls passed;
4. default/custom vector PDL captures and trace evidence were saved.

No hardware or COM port was touched in the failed attempt.


## PT-IID-OFF corrected CI build/self-test status (2026-12-06 14:50 UTC)

Corrected validation run `47662803294`, source commit `25fd70ecffa77ec6b4dbb67b79bf60ad7b2d5a54`, is active.

Verified in the Windows runner:
- WDK/SDK restore, Visual Studio location and temporary test certificate succeeded.
- Native XPS filter build/CAT/sign succeeded.
- Normal OEM UI plugin built and its full DEVMODE/PrintTicket self-test passed.
- Broad PT-OFF DLL built and its self-test passed.
- Narrow PT-IID-OFF DLL built and its self-test passed. Its internal test confirmed the provider class factory remains obtainable for `CLSID_OEMPTPROVIDER`, but creating the object for `IID_IPrintOemPrintTicketProvider` returns `E_NOINTERFACE` with no interface pointer; OEM UI/DEVMODE round-trip remained functional.
- WPF/XPS smoke utility, signed driver test bundle, V4 diagnostics, production V3 package, baseline V3 packages, GPD syntax validation, standalone V3 installer and isolated PathClip package all built successfully.

The job has entered `Smoke-test native driver registration and queue creation`. This is a package-build/self-test success only; the focused PT-IID-OFF queue registration/GDI captures have not completed yet. No physical plotter or COM port was used.


## PT-IID-OFF GDI isolation — second narrower test passes (2026-12-06)

Windows Actions run: `47662803294`  
Source: `25fd70ecffa77ec6b4dbb67b79bf60ad7b2d5a54`  
Run URL: https://github.com/ehsanahangar/hosaco/actions/runs/47662803294  
Evidence artifact: `HOSACO-GDI-Vector-Diagnostics.zip`, artifact ID `15992708189`  
PT-IID-OFF OEM UI DLL SHA256: `7FD601EBBFBA711C39478AEBA940C3D356896D21A86DDB2C078C6DE3D9F52545`

### Focused queue — PASS

- The diagnostic V3 package registered successfully, using the exact same current V3 GPD and `HOSACOFilter.dll`, with OEM UI pages and private DEVMODE retained.
- The diagnostic kept `CLSID_OEMPTPROVIDER` / its class factory available and made only `QueryInterface(IID_IPrintOemPrintTicketProvider)` return `E_NOINTERFACE`.
- The OEM UI / DEVMODE / provider-class-factory self-test passed before queue registration.
- The unique OEM UI DLL was verified in the queue's dependent-file list; queue name `HOSACO-CI-GDI-AB-PT-IID-OFF`, print processor `winprint` RAW, dedicated Local File Port.
- GDI empty default control PASS.
- GDI empty CUSTOM300X400 control PASS (zero bytes is expected for an empty page).
- GDI vector default media PASS: 70-byte HP-GL payload.
- GDI vector CUSTOM300X400 PASS: 70-byte HP-GL payload.
- Default and custom PDL files are byte-identical; SHA256 `95FECF27663B4CE7B7D599D876CC0B39F8BB3CF0BC2E74775D8B2F81982DACFE`. This is a pipeline-validity smoke, not a physical plotting/geometry acceptance test.
- PrintService Operational events 307 and 842 confirm the two vector jobs were processed successfully with Win32 error 0.
- Runtime trace is UTF-16LE and has 3,248 lines:
  - 302 calls logged as `DllGetClassObject invoked`;
  - 270 `QueryInterface(IPrintOemUI) returned S_OK`;
  - 24 `QueryInterface(IPrintOemPrintTicketProvider) denied: diagnostic build`;
  - 786 `DevMode` entries, all with HRESULT `0x00000000`;
  - zero provider callback entries. The provider interface was not exposed, so provider methods were not invoked.
- This is the second strong A/B result: the broad PT-OFF flavour (provider CLSID + IID blocked) and the narrow PT-IID-OFF flavour (provider CLSID available, IID blocked) both restore GDI. Therefore simply registering/activating the provider class factory is not sufficient to trigger the failure. The failure is associated with exposing/obtaining/using the `IPrintOemPrintTicketProvider` interface or with one of its methods/callbacks.

### Overall driver run remains failed

- Core build/tests passed and the OEM UI + both diagnostic DLL builds/self-tests passed.
- Normal V3 production queue GDI still fails at `StandardPrintController.OnEndPage`; normal V3 WPF/XPS path passes and duplicate-XPS-Path regression still produces exactly one pen-down segment.
- V4 HOSACO queue creation still fails on the Windows runner: native AddPrinterW error 1003 (`0x800703EB`, "Cannot complete this function") and PrintUIEntry did not create the expected queue. This is a separate registration/queue blocker; V4 path was skipped.
- The workflow's combined release gate remains red. The PT-IID-OFF pass is diagnostic evidence only and does not approve any production package.
- No COM port or physical HC-630 was used.

### Next targeted diagnostic

Do **not** disable PrintTicket in production. It contains the per-job conversion path required for paper width X, feed length Y and layout settings.

Build one instrumented OEMON diagnostic variant with the provider interface fully enabled, while recording:
- `DllGetClassObject` CLSID and requested IID / HRESULT;
- `IClassFactory::CreateInstance` requested IID and HRESULT;
- each PrintTicket provider callback entry **and exit HRESULT** (GetSupportedVersions, BindPrinter, QueryDeviceDefaultNamespace, PublishPrintTicketHelperInterface, ConvertPrintTicketToDevMode, ConvertDevModeToPrintTicket, CompletePrintCapabilities, ExpandIntentOptions, ValidatePrintTicket);
- relevant parameters such as schema version, namespace count, PrintTicket/private-DEVMODE sizes, and returned pointers (no sensitive job content).

Run only this instrumented OEMON case on an isolated V3 queue (do not repeat OEMOFF, OEMON legacy-CUSTOMSIZE or PT-IID-OFF controls). It should identify which provider callback is reached and whether any method returns a failure before GDI `EndPage`. Then correct the failing callback while preserving per-job PrintTicket behaviour and re-run the focused OEMON GDI test plus width/length PrintTicket roundtrip.

No release installer is approved until the normal provider-enabled production queue and complete WPF/XPS+GDI gate pass, V4/queue installation issue is handled or V3 standalone path accepted, and physical HC-630 tests are performed.
