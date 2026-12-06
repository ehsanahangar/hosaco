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
5. The current FreeHand custom media dialog explicitly says “Apply to this print job only” and “No permanent Windows Form”. The current Control Center page says its dimensions are defaults and tells the user to enter custom dimensions in Printer Properties for each document. Therefore persistent printer-level paper settings are **not demonstrated** and the current behavior does not meet the requested expectation.
6. Repeated/double line output remains **unresolved**. The latest small PDL sample contains one pen-down segment only; it is not a full FreeHand/HyCAD job capture and cannot prove that duplicate geometry is fixed.
7. Latest compact Control Center screenshots still show tall content areas/scrolling and unused vertical space. UI responsiveness and compactness are not acceptance-tested.

## Do not repeat without fixing the cause

- Do not rerun the V1.3.1 upgrade smoke test just to reconfirm package staging/hash validation; its limited CI success is already recorded.
- Do not rerun the current GDI A/B diagnostic unchanged. Fix and unit-test the INF DriverVer matcher first, then verify the diagnostic really installs both variants and captures their PDL.
- Do not treat successful compilation, package signing, screenshot capture, or a zero exit code from an installer smoke test as evidence of correct rendering or physical plotting.
- Do not regenerate UI screenshots as a substitute for checking actual settings persistence or print output.
- Do not use LibreCAD as the implementation basis. Keep the agreed independent-driver direction based on supplied printer-driver/EasySIGN behavior.

## Required next work — in this order

1. **Settings/data path:** trace every UI field (media width X, feed length Y, units, named preset, rotation/mirror/offset) through UI state -> persistent storage -> printer DEVMODE/PrintTicket -> GPD/filter output. Define whether each value is per-job or queue default. Make named presets survive app restart and the actual print dialog round-trip. Verify the reopened dialog and captured output values, not just the UI.
2. **Rendering / duplicate geometry:** use one known source file exported from FreeHand (and then HyCAD), with a rectangle plus horizontal, vertical, and diagonal lines. Capture the complete spool output before serial transport. Parse/normalize the geometry and count segments; find whether duplication originates in source app, GDI/XPS conversion, or the filter. Fix only the identified stage and add a regression fixture.
3. **Driver pipeline:** first fix the GDI diagnostic harness/parser and queue-creation path. Make the CI gate require real nonempty GDI and XPS PDL captures whose commands and dimensions are validated. Keep the V4 path only if it passes the same gate.
4. **UI:** compact the actual Control Center pages; remove unnecessary nested scrolling and excess blank vertical space; test at multiple window sizes and DPI scales in English and Persian.
5. **Hardware acceptance:** after the file-capture stages pass, test on the user's actual Windows PC and HC-630 through the confirmed serial adapter/port and protocol. CI/file-port evidence is not a substitute for this. No physical plotter command should be sent during diagnostic setup.

## Release gate

Do not call the project complete or issue a release package until all of these are evidenced:
- installation/upgrade on the target Windows PC preserves the intended queue and settings;
- named paper presets persist and reopen correctly;
- dimensions and layout settings appear correctly in the actual spool data;
- FreeHand and HyCAD produce one intended path per source path (no duplicate draw/cut);
- UI is compact and responsive at tested display sizes/DPI;
- one controlled physical HC-630 test completes correctly without repeated lines.

**Current conclusion:** the installer/Control Center exists and some packaging/upgrade checks pass, but printer settings persistence, reliable rendering, duplicate-line elimination, UI quality, and physical plotting are not verified. The current package must not be represented as a finished driver.
