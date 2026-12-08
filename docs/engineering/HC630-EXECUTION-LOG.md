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
