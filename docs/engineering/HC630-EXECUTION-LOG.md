# HOSACO HC-630 — تاریخچه اجرای مهندسی

این فایل افزایشی است. وضعیت جاری در `HC630-STATE.md` نگهداری می‌شود.

## 2026-12-09 00:26 UTC — PDL Preview Decoder v1

- موضوع: اولین بخش اجرایی نقشه Preview/Decoder برای Printer Properties.
- Root cause/delivery gap: preview موجود در `HOSACOUI` فقط شماتیک بود و قرارداد داده‌ای قابل تست برای نمایش خروجی واقعی `JobBuilder` نداشت.
- فایل‌های تغییرکرده:
  - `driver-core/src/HosacoPdlDecoder.hpp`
  - `driver-core/src/HosacoPdlDecoder.cpp`
  - `driver-core/tests/PdlDecoderTests.cpp`
  - `driver-core/CMakeLists.txt`
  - `docs/engineering/HC630-STATE.md`
  - `docs/engineering/HC630-EXECUTION-LOG.md`
- تغییر فنی:
  - parser امن برای `IN/PA/PR/PU/PD/!PG` اضافه شد.
  - خروجی segment، pen state، bounding box میلی‌متری، relative mode، completion و warning تعریف شد.
  - unknown/malformed data بدون اجرای transport فقط warning می‌دهد.
  - تست نامتقارن 300×400 برای جلوگیری از swap X/Y و تست malformed/unknown/missing terminator اضافه شد.
- تست اجراشده: اجرای محلی در دسترس نبود؛ CTest ویندوز از workflow مخزن باید نتیجه نهایی را بدهد.
- نتیجه در زمان ثبت: Source committed؛ CI در انتظار بود.
- Commit اجرایی: `a91236acea36914fabfbeb60ba153163be3cfee6`.
- محدودیت: decoder در این checkpoint هنوز به owner-draw Property Sheet متصل نبود و capture واقعی GDI/XPS را decode نکرده بود.
- ایمنی: هیچ COM، Queue یا دستگاه واقعی فراخوانی نشد.

## 2026-12-08 22:26 UTC — Live Preview integration checkpoint

- موضوع: ثبت وضعیت اتصال Preview واقعی به صفحات post-install Printer Properties برای ادامه در مراجعه بعدی.
- Root cause مشاهده‌شده: screenshotهای قبلی UI قدیمی را نشان می‌دادند؛ وجود resource یا موفقیت build ثابت نمی‌کرد DLL جدید و window class مربوط به Preview واقعاً توسط Property Sheet host بارگذاری شده است.
- Commitهای مرتبط:
  - `025436c9d3912bc59f6342b1987252b0f7dbffa1` — افزودن decoded PDL preview canvas.
  - `ccf6010ba2b35ab677e6593a1b09b52df73a85f1` — اصلاح build مربوط به Windows min/max macros.
  - `a5d1f195d55df6126c3b5beb4ea17732b7cde4a7` — اتصال live preview به Printer Properties.
  - `a92256e4bf0e7bd402d94dd4daaa27fe503aafb6` — الزام تست به حضور canvas در Properties نصب‌شده.
  - `be6bc4a53bad6e426b6c30c80ba58b38e8a284f9` — expose کردن preview canvas class به Property Sheet host.
- فایل آخرین اصلاح: `driver-core/windows-ui/PdlPreviewCanvas.cpp`.
- تست‌ها در زمان checkpoint:
  - Run `48176029722`, Job `147866153500`, Windows Core: SUCCESS.
  - Run `48176029722`, Job `147866501414`, XPS driver package: IN_PROGRESS.
  - Run `48176029569`, Job `147866152671`, Native Printer UI: IN_PROGRESS.
- تصمیم پذیرش: تصاویر قبلی مردودند. مرحله فقط با screenshot جدیدی پذیرفته می‌شود که Canvas واقعی، ابعاد زنده و هندسه decodeشده را نمایش دهد و CI در نبود Canvas شکست بخورد.
- محدودیت: هیچ ادعایی درباره چاپ واقعی، Pressure/Speed، PrintTicket Merge، COM یا دستگاه HC-630 مطرح نیست.
- اقدام دقیق بعدی: ابتدا نتیجه دو Run بالا بررسی شود؛ در صورت PASS، Artifact جدید Properties بازبینی و حضور بصری Canvas تأیید شود؛ در صورت FAIL، فقط علت load/register/host از لاگ همان Run اصلاح شود.


## 2026-12-22 — Baseline Recovery completed

- Accepted ordinary vector-print behavior was traced to the Independent V1 package built from source commit `d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd`, Run #294 (`47052371093`).
- GitHub artifact `15694250238` was downloaded again. ZIP SHA-256 matched `66893510d6dbc6987ba8ba98f0c231d2cabaf6594e20571190edada0ec5577c6`; archive integrity passed; extracted Setup EXE hash matched `3e306f267326a2e7020ef84f46e41832dbbdbbe3bb4c927e299febb9767a6369`.
- Run #294 passed Win32 GDI (76-byte PDL), WPF/XPS (1310-byte PDL), direct Path.Data/PathGeometry (1283 bytes), and PathFigure segments (706 bytes). It failed only the separately exercised embedded-font Glyphs case with an empty capture and PrintService Event 824 / `0x8007000D`; this limitation is preserved in the baseline record.
- Historical user acceptance follows the Independent V1 delivery entry in `driver-core/PROJECT-CHECKPOINT-FA.md`: the user installed the package and reported ordinary use in FreeHand/HYCAD as successful, with print accuracy accepted.
- Current development HEAD at recovery was `3491ff0241358e8f585cf3dfd821d449d974eedf`, 904 commits ahead of the accepted source commit. V1.6.5 CI was synthetic-only for FreeHand; V1.6.6 was later reported by the user as producing no visible change, so neither replaces the accepted baseline.
- Evidence and use constraints are recorded in `driver-core/CHECKPOINT-BASELINE-RECOVERY-FA-2026-12-22.md`.
- Status: Stage 0 COMPLETE. No production source code, driver settings, queue, COM port or physical device was changed.
- Next action: Stage 1 — trace custom media X/Y and Offset X/Y from Windows Properties through DEVMODE/PrintTicket to final PDL, then add/assert exact translation and round-trip tests.


## 2026-12-22 — Windows GDI/EMF Offset, filled Clip and clean install gates

- Source commit: `3482b591dbb70aaf58559a80b477dd762f871abc`.
- Windows validation Run #851: [51051697222](https://github.com/ehsanahangar/hosaco/actions/runs/51051697222).
- Core Windows build and CTest completed successfully (5/5). XPS filter and native OEM UI built/signed; provider-isolation checks completed; PrintTicket API, XPS, filled Clip, GDI A/B and clean-install jobs completed without a failed step.
- Job-scoped WPF/XPS PrintTicket + non-zero Offset (5,7) mm produced exact Local File Port PDL `PU200,280;PD800,0;`.
- Filled-only WPF/XPS Path.Clip produced exact PDL `PU1200,2000;PD1600,0;`; clipping caps survived and centerline recovery remained exact.
- New native GDI/EMF Job Offset probe ran only on the `PT-IID-ON` A/B variant in a dedicated `WinPrint / NT EMF 1.008` Local File Port queue. The private DEVMODE offsets were verified through `DocumentProperties` and `PTConvertDevModeToPrintTicket`, then a real HDC StartDoc/StartPage/EndDoc line job passed the final PDL assertion. The captured artifact `PT-IID-ON-GDI-Offset-X5-Y7.prn` contains exactly `PU1216,1296;PD1016,0;` (media 100x100 mm; Offset 5,7 mm; 1-inch line). This verifies the synthetic NT EMF/GDI route, not an actual FreeHand process.
- The same GDI evidence confirms the wider vector fixture: square, ellipse, Bezier/PolyDraw curves, WidenPath/FillPath centerline normalization; 430 unique pen-down segments and 13 continuous curved contours, with no repeated physical segments.
- Windows clean-host installer job passed on the hosted Windows Server 2022 runner: registration, new queue, Local File Port and GDI/XPS output capture. This does not certify the user's Windows 11 desktop installation.
- Artifacts from Run #851:
  - `HOSACO-GDI-Vector-Diagnostics`: artifact `17543918950`, SHA-256 `1168385cfcc433e157aaac9ba21e8108c6167df98e3813a3fdb7093c801e830c`.
  - `HOSACO-PrintTicket-API-Diagnostics`: artifact `17543079372`, SHA-256 `2d2469a0b6c4332f5be8a508fe5015f01d72c57d339dc4759752e5b2647e3399`.
  - `HOSACO-HC630-Clean-Standalone-Install-Evidence`: artifact `17545405073`, SHA-256 `9192b05a08c4afdfa950a77d053b085e91e8c8b60817c2abbeb96902414cd09c`.
  - `HOSACO-HC630-Setup-Windows-x64`: artifact `17542664935`, SHA-256 `7a9ad52abd394cc4bdf74d21942131529eb69ff0d979a71e8ae1d54fb47b419c`.
- Run #851 Control Center upgrade/package job (same source commit) remained in progress at log update time. Its result is still required before closing the same-commit packaging gate. The generated V1.6.6 identity is CI validation only and is not being presented as a fix; the user previously reported no visible improvement from V1.6.6.
- Stages 1–3 CI gates are now marked PASS in the execution TODO. Remaining: Control Center same-commit upgrade/package result; truthful artwork-preview scope; target Windows 11 installation and actual FreeHand/Illustrator acceptance. Hardware/COM remains untouched.


## 2026-12-22 — Preview scope audit

- Inspected `driver-core/windows-ui/PdlPreviewCanvas.cpp` and the Control Center preview flow in `tools/HOSACO-ControlCenter/MainForm.cs`.
- The native Printer Properties canvas draws schematic media boundaries/printable area; it is not a renderer of the active CAD document.
- Control Center can load an existing PLT/HPGL/PRN file and decode the actual pen-up/pen-down plot paths, reporting invalid/unsupported commands as partial preview. It does not capture the current unsent FreeHand/HyCAD document.
- Current UI and installer documentation explicitly tell users to use the source CAD application's own Print Preview before submitting. The file preview is useful only after a HOSACO plot-data file exists.
- Stage 4 remains OPEN. No synthetic artwork was substituted for a live document preview and no claim of current-document preview is made.


## 2026-12-22 — Safe FreeHand Capture Preview added to Control Center

- Added a file-only FreeHand capture workflow in `tools/HOSACO-ControlCenter/MainForm.cs`.
- The Control Center locates the packaged `Capture-Tools/New-FreeHandCaptureQueue.ps1`, requests Windows elevation only when the user presses the explicit action, and creates a separate `WinPrint / NT EMF 1.008` queue backed by a Local File Port.
- The session is persisted under the user's LocalAppData HOSACO PreviewCaptures directory and is restored when Control Center reopens.
- A Refresh action calls the capture helper's Check operation and loads the exact rendered PRN through the existing HP-GL/plot-data decoder. A Cleanup action removes the temporary printer queue and Local File Port but preserves the captured PRN plus raw SPL/SHD evidence.
- Session validation rejects a session unless it identifies the configured HOSACO source queue, expected driver, WinPrint/NT EMF 1.008, KeepPrintedJobs and a local .PRN file under the session directory. This path does not open COM or contact the physical plotter.
- UI wording expressly distinguishes a post-submit driver-output preview from an unsent live CAD document preview; sheet scaling uses the current Control Center X/Y reference and asks the user to verify it matches the submitted job.
- Windows build / package verification is pending on the new commit. Actual FreeHand/HyCAD user-PC capture remains a separate Windows 11 acceptance step.
