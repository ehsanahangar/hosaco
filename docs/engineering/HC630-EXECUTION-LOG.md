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
- نتیجه فعلی: Source committed؛ CI pending/unchecked در زمان checkpoint.
- Commit اجرایی: `a91236acea36914fabfbeb60ba153163be3cfee6`.
- محدودیت: decoder هنوز به owner-draw Property Sheet متصل نیست و هیچ capture واقعی GDI/XPS را decode نکرده است.
- ایمنی: هیچ COM، Queue یا دستگاه واقعی فراخوانی نشده است.
- اقدام بعدی: بررسی CI، سپس اتصال output decoder به preview post-install و live Width/Length.
