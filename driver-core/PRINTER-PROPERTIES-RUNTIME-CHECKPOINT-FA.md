# HOSACO Printer Properties — runtime-validation checkpoint (2026-12-04)

## Current status
- V1.3.1 package is **not accepted as a release**. The published CI evidence verified build resources and installer/queue registration, not the visible native Windows Printer Properties UI.
- The 12 previously captured images show only the WinForms Control Center. They do not prove that the OEM UI tabs appear in Windows.
- Do not ask the user to reinstall or download another candidate until a runtime test opens both Windows dialogs and captures all required HOSACO pages.

## Specific source defect found
- In `driver-core/windows-ui/HOSACOUI.cpp`, `IPrintOemUI::GetInfo` previously returned `HRESULT_FROM_WIN32(ERROR_INSUFFICIENT_BUFFER)` whenever `pBuffer == nullptr`.
- Microsoft documents that a null buffer is a size-query: the plugin must set `pcbNeeded` and return `S_OK`.
- Corrected implementation now returns `S_OK` for a null-buffer size query, `E_FAIL` for a provided undersized buffer, and `E_NOTIMPL` for unsupported modes.
- `HosacoVerifyPlugin` now tests signature and version size-query calls as well as the populated-buffer calls.
- This is a credible loading defect and must be checked by the Windows GUI test; do not describe it as the confirmed root cause until the actual windows show the pages.

## Required Windows release gate
1. Install the signed package on the Windows 2022 runner and create only the isolated Local Port file-capture queue.
2. Open actual printer-level Properties using `PrintUIEntry /p`. The UI Automation test must find `HOSACO Device`.
3. Open actual per-document Printing Preferences using `PrintUIEntry /e`. It must find `HOSACO Paper/Quality`, `HOSACO Layout`, and `HOSACO Advanced`.
4. Select each required tab and capture a screenshot of the live Windows window. Require exactly four non-empty screenshots and a PASS report.
5. Upload diagnostics and screenshots even when the UI test fails. If any tab is absent or no interactive desktop is available, fail the release build and do not package or provide a Setup.
6. Include the four proof screenshots and runtime report inside the distribution package only after the GUI gate passes.

## Safety and non-regression
- Use only the temporary Local Port PRN queue. No COM port, COM9, SerialPort open/write, physical plotter, pen test, or motion command.
- Preserve the approved four UI page designs and all existing print configuration behavior. Keep speed/pressure disabled.
- Keep V3 WPF/XPS and GDI regression status explicit; a passing UI test does not resolve the previously reported GDI Form Feed-only issue.
- Do not claim user-PC or FreeHand runtime compatibility from a CI runner test. State exactly which Windows environment was exercised.
