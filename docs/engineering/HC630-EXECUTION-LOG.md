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


## 2026-12-22 — Stage 1 PrintTicket/offset regression work

- Run #832 (`51036172873`, source `2e97a72d5ec94e3782f834346010c9abceacfd80`) completed successfully: 5/5 native tests; WDK XPS filter and OEM UI build/sign; PrintTicket API diagnostics; GDI/XPS File-Port tests; embedded-font and Persian RTL Glyphs tests; clean Windows host install; V1.6.6 Control Center upgrade/package pipeline. This is hosted CI evidence, not target Windows 11 or plotter hardware acceptance.
- Runtime evidence confirmed custom media DEVMODE and PrintTicket round-trip at 63x100 mm and 123x4567 mm, including named-form handling for the long roll. GDI diagnostic output was produced, but it did not prove a non-zero Job PrintTicket offset through the XPS filter.
- Fixed partial mutation risk in `HOSACOFilter.cpp`: scoped PrintTicket values are parsed into a candidate PageOptions snapshot and committed only after successful full parsing. Added the reusable atomic overlay helper and malformed/valid overlay unit tests. Run #832 passed all five CTest targets.
- Added `--wpf-printticket-layout-smoke` to `driver-core/tests/XpsPipelineSmoke/Program.cs`. It merges a real Job-scoped private PrintTicket, prints a normal WPF/XPS FixedDocument with that ticket, then asserts exact final PDL coordinates for independent non-zero X and Y offsets.
- Added that end-to-end File-Port assertion to `.github/workflows/build-windows.yml`. Target invocation uses media 40x40 mm and offsets 5,7 mm; expected PDL fragment is `PU200,280;PD800,0;`.
- New validation Run #834 (`51045888834`) targets workflow commit `5aaeeb4518af1602cf9321d03c98e47406bd24d9`. Core build and 5/5 tests passed; native WDK/File-Port job was still in progress at log update time. Stage 1 remains OPEN pending the exact PDL assertion and target Windows 11 verification.
