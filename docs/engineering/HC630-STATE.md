# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-09 00:26 UTC  
مخزن: https://github.com/ehsanahangar/hosaco  
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن

- HEAD اجرایی جدید: `a91236acea36914fabfbeb60ba153163be3cfee6` — `feat: add safe HC630 PDL preview decoder`.
- PR شمارهٔ [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است؛ مبدأ `hc630-standalone-driver-v1` و مقصد `main` است.
- checkout محلی در اختیار این عامل نیست؛ وضعیت remote از GitHub بررسی شده و clean بودن working tree محلی ادعا نمی‌شود.
- CI مربوط به commit جدید باید نتیجه قطعی build/test ویندوز را ارائه کند؛ تا آن زمان decoder در سطح source implementation است، نه PASS ویندوز.

## دامنهٔ محصول و اولویت قطعی کاربر

تمرکز اصلی پروژه **Printer Properties / Printing Preferences پس از نصب** است. Installer فقط برای نصب بسته و دسترسی به صفحات Properties لازم است؛ تصاویر Installer معیار UI نیستند.

بخش هدف باید Width/X، Length/Y، Preset، Pressure، Speed، preview، decoder و ارسال تأییدشده را در مسیر واقعی Job پوشش دهد. فرمان سخت‌افزاری جدید، Home، Reset یا ارسال خودکار به COM بدون قرارداد پروتکل و تأیید سخت‌افزاری ممنوع است.

## آخرین تغییر اجرایی

Decoder امن نسخه اول اضافه شد:

- `driver-core/src/HosacoPdlDecoder.hpp`
- `driver-core/src/HosacoPdlDecoder.cpp`
- `driver-core/tests/PdlDecoderTests.cpp`
- `driver-core/CMakeLists.txt`

Decoder زیرمجموعه هندسی تولیدشده توسط `JobBuilder` را بدون ارسال به دستگاه می‌خواند:

- `IN`
- `PA`
- `PR`
- `PU`
- `PD`
- `!PG`

خروجی شامل segmentها، وضعیت pen-up/pen-down، bounding box میلی‌متری، حالت relative، پایان Job و warnings است. فرمان ناشناخته یا مختصات خراب fail-open نمی‌شود؛ warning تولید و نادیده گرفته می‌شود. هیچ مسیر transport یا COM در این تغییر فراخوانی نشده است.

تست جدید سناریوی نامتقارن 300×400 میلی‌متر را decode می‌کند تا swap محور X/Y آشکار شود و malformed input، فرمان ناشناخته و نبود terminator را بررسی می‌کند.

## وضعیت مسائل اصلی

| حوزه | وضعیت | شواهد/محدودیت |
|---|---|---|
| Printer Properties و Apply ابعاد | PASS محدود در CI ویندوز | Run `48109824361` مسیر Native UI و `PSN_APPLY` را تأیید کرد؛ انتقال end-to-end هنوز باز است. |
| Renderer custom media | PASS در تست قبلی | Run `48126405832`، مقادیر 300×400 و 63×100 در مرز renderer را assert کرد. |
| PDL decoder v1 | پیاده‌سازی‌شده، CI در انتظار | Commit `a91236a`؛ parsing هندسه و warnings اضافه شد. |
| Post-install Properties screenshots | PASS محدود | Run `48149743105` Artifact جداگانه تولید کرد؛ تصاویر Installer معیار نیستند. |
| Responsive/Auto-height Properties | باز | Resourceهای فعلی بیشتر صفحات CPSUI ثابت‌اند؛ custom-size resize دارد ولی shell اصلی هنوز responsive کامل نیست. |
| Live preview ابعاد | باز | owner-draw preview فعلی شماتیک است؛ باید به مدل canonical و decoder واقعی وصل شود. |
| Debug overlay / internal editor | باز | داده segment/bounds اکنون در core موجود است؛ UI overlay هنوز پیاده نشده است. |
| Presetهای کاغذ | PASS محدود در storage | Registry persistence و تست داخلی موجود است؛ انتقال end-to-end Job هنوز باز است. |
| Pressure / Speed | باز و ایمن غیرفعال | UI فعلی disabled است؛ تا قرارداد پروتکل فعال نشود. |
| PrintTicket Merge | باز | شکست تاریخی `0x80004005` هنوز Root Cause اثبات‌شده ندارد. |
| COM detection و سخت‌افزار | باز | هیچ ارسال فیزیکی در decoder انجام نشده است. |

## مسیر اجرایی تا بستهٔ قابل نصب

1. نتیجه CI commit decoder را بررسی و هر خطای build/test را رفع کن.
2. مدل canonical preview را بین Property Sheet و decoder تعریف کن.
3. owner-draw preview را از شماتیک به نمایش page bounds، decoded segments و bounding box ارتقا بده.
4. Width/Length را در لحظه به preview وصل و trace قابل assertion تولید کن.
5. responsive/auto-height را برای صفحات post-install در DPI و ابعاد کوچک پیاده و screenshot بگیر.
6. Apply/Cancel/Reopen و Preset را end-to-end تا DEVMODE تست کن.
7. DEVMODE↔PrintTicket و خطای merge را ایزوله و رفع کن.
8. Job واقعی GDI/XPS را به Local File Port بفرست و خروجی را با همان decoder نمایش بده.
9. overlay جهت segment، pen-up/down، out-of-bounds و duplicate warning را اضافه کن.
10. ارسال از preview فقط پس از تأیید و در CI فقط به File Port باشد.
11. تصاویر واقعی Printer Properties/Preview در فارسی/انگلیسی و اندازه عادی/فشرده منتشر شود.
12. بعد از تأیید تصاویر، RC اجرایی ساخته شود؛ Final فقط بعد از تست HC-630 واقعی.

## محدودیت‌های اعلام موفقیت

- Build سبز معادل چاپ صحیح نیست.
- UI Apply معادل انتقال مقدار تا PDL نیست.
- Decoder بدون capture واقعی فقط قرارداد parsing را ثابت می‌کند.
- Screenshot معادل عملکرد صحیح نیست و باید با trace/assertion همراه باشد.
- CI بدون دستگاه، سطح D را پوشش نمی‌دهد.

## اقدام بعدی دقیق

نتیجه GitHub Actions برای `a91236acea36914fabfbeb60ba153163be3cfee6` را بررسی کن. پس از PASS، decoder را به owner-draw preview صفحه Paper/Layout وصل کن، بدون افزودن ارسال فیزیکی؛ preview باید page 63×100 یا 300×400، bounding box و pen-up/pen-down segmentها را از داده واقعی decoder نمایش دهد.
