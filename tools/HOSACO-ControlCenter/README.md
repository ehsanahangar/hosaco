# HOSACO HC-630 Control Center

Windows x64 self-contained installer and safety/control utility, version **0.6.0**. The current installer embeds the generated **V3 XPSDrv** package from the CI build; it no longer embeds the legacy V4 template in `driver-core/package-template`.

## Current installation behavior

- Extracts and validates the embedded V3 package (INF, GPD, CAT, pipeline configuration, test certificate and x64 XPS filter).
- With the user's explicit consent, adds the CI self-signed test certificate to the local trust stores and stages the signed INF in the Windows Driver Store.
- Creates a separate queue named **HOSACO HC-630 (Standalone)** using **HOSACO HC-630 XPSDrv V3** and **WinPrint/RAW**.
- Uses Add-only behavior: it refuses to change a queue with that name, refuses to replace an already registered driver with that name, and does not run `Set-Printer`.
- Does not automatically change any existing queue's port. Port configuration is manual and applies only to the standalone queue.
- COM9 is filtered from the UI and rejected by the port validator.

## Current validation status

The CI V3/XPSDrv pipeline has passed on isolated NUL/File ports: default-size and explicit 300×400 GDI jobs, WPF/XPS output and vector PDL capture. Setup 0.6.0 has also passed embedded-package extraction/verification.

The follow-on CI test that runs the actual Setup against a temporary **NUL:** port is being validated separately. A previous attempt did not capture the GUI process exit code correctly and is not considered an installation result. Check the latest GitHub Actions run before treating installation as fully verified.

The overall diagnostic smoke report may still show FAIL because separate V4 and Unidrv diagnostic queues have independent failures. That status must not be confused with the main V3/XPSDrv pipeline result.

## Limitations

- The current catalog validation targets Windows 10/11 x64. Windows 8/8.1 installation is not claimed for Setup 0.6.0.
- The XPS filter currently handles vector Path content only. Text/Glyphs, raster images, brush/resources and resource-referenced path data are not supported.
- The CI certificate is self-signed for testing. It is not WHQL and is not a commercial publisher certificate.
- CorelDRAW, Illustrator and AutoCAD acceptance testing, plus a final physical HC-630 pen-only test, remain outstanding.

## Hardware safety

The installer and CI test do not send plotter movement commands. Never run a physical test with a blade installed. Any future hardware test must use a pen, secured paper, clear head travel and explicit user approval.
