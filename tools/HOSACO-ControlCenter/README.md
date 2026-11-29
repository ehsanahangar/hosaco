# HOSACO HC-630 Control Center

Windows x64 self-contained graphical test utility. English is the default interface language; Persian can be selected from the language button.

- Checks the native x64 driver package, including the filter DLL.
- With explicit consent, trusts the CI-generated self-signed test certificate and stages the INF in the Windows Driver Store.
- Detects COM ports and can send the known 40 x 40 mm pen test after three safety checks and a final confirmation.

## Limitations
- Printer queue creation is disabled until the Windows 11 V4 Add-Printer failure is resolved.
- The native XPS filter supports vector Path content only. Text/Glyphs, raster images, brush resources and resource-referenced path data are unsupported.
- This utility does not modify the standard Windows Print dialog. The planned printer-properties UI will default to English and offer Persian as an optional language.
- The certificate is self-signed for local testing only; it is not WHQL or a commercial driver signature.
- Automated CI tests do not replace physical HC-630 and CorelDRAW, Illustrator and AutoCAD acceptance testing.

## Hardware safety
Remove the cutting blade and install a pen. Secure paper and clear the head travel area. Confirm the plotter is online. The test draws a 40 x 40 mm square from a 25 x 25 mm origin using 9600 baud, 8 data bits, no parity, one stop bit and XON/XOFF. Never run with a blade installed.