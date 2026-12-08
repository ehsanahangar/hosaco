# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-08 18:20 UTC  
مخزن: https://github.com/ehsanahangar/hosaco  
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن

- HEAD مبنای این checkpoint: `82318183bd97db93a7d5f8f3107831ce0814219b` — `test: fix renderer media assertion for relative origin`.
- PR شمارهٔ [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است؛ مبدأ `hc630-standalone-driver-v1` و مقصد `main` است.
- Run [48126405832](https://github.com/ehsanahangar/hosaco/actions/runs/48126405832) برای HEAD مبنا کامل و موفق شد:
  - `Build and test Windows core; package hardware test utility`: SUCCESS
  - `Build and sign XPS printer-driver test package`: SUCCESS
- checkout محلی در اختیار این عامل نیست؛ وضعیت remote و CI از GitHub بررسی شده و clean بودن working tree محلی ادعا نمی‌شود.

## دامنهٔ محصول و اولویت قطعی کاربر

تمرکز اصلی پروژه از این checkpoint، **صفحهٔ Printer Properties پس از نصب درایور** است؛ نه صفحات یا تصاویر مراحل نصب.

بخش هدف باید پس از نصب از مسیر Windows Printer Properties/Printing Preferences در دسترس باشد و قابلیت‌های زیر را ارائه و واقعاً به Job چاپ منتقل کند:

1. تعریف و انتخاب اندازهٔ کاغذ، شامل Width/X و Length/Y؛
2. ساخت، ذخیره، و بازیابی Presetهای کاغذ؛
3. تنظیم فشار قلم؛
4. تنظیم سرعت حرکت/چاپ؛
5. نمایش و Apply صحیح مقادیر در UI فارسی و انگلیسی؛
6. انتقال مقادیر Applyشده به DEVMODE/PrintTicket و سپس renderer/PDL؛
7. نمایش وضعیت پورت/دستگاه فقط در حدی که برای چاپ و عیب‌یابی لازم است.

تصاویر Installer معیار اصلی پذیرش UI نیستند. شواهد تصویری موردنیاز باید از **Printer Properties/Printing Preferences نصب‌شده** و صفحات Paper/Media، Pressure و Speed تولید شوند.

## آخرین نتیجهٔ تأییدشده

Run `48126405832` تست جدید `MediaPipelineTests` را با موفقیت گذراند. تست در مرز renderer بررسی می‌کند که:

- Custom `300 × 400 mm` به `12000 × 16000` واحد کنترلر تبدیل شود؛
- Default `63 × 100 mm` به `2520 × 4000` واحد کنترلر تبدیل شود؛
- X و Y جابه‌جا نشوند؛
- بازگشت مختصات در حالت `CurrentHeadRelative` با خروجی نسبی سازگار باشد.

این نتیجه فقط رفتار renderer را وقتی `PageOptions.mediaWidthMm/mediaLengthMm` مقدار صحیح گرفته باشد ثابت می‌کند. هنوز انتقال end-to-end از Property Sheet تا renderer اثبات نشده است.

## وضعیت مسائل اصلی

| حوزه | وضعیت | شواهد/محدودیت |
|---|---|---|
| Printer Properties و Apply ابعاد | PASS محدود در CI ویندوز | Run `48109824361` مسیر Native UI و `PSN_APPLY` را تأیید کرد؛ انتقال end-to-end هنوز باز است. |
| Renderer custom media | PASS در تست کد | Run `48126405832`، مقادیر 300×400 و 63×100 در مرز renderer را assert کرد. |
| Presetهای کاغذ | باز | ذخیره، انتخاب مجدد و انتقال به Job باید end-to-end آزموده شود. |
| Pressure | باز | باید از Property UI تا DEVMODE/PrintTicket و PDL ردیابی و assert شود. |
| Speed | باز | باید از Property UI تا DEVMODE/PrintTicket و PDL ردیابی و assert شود. |
| X/Y و Orientation | باز در سطح خروجی واقعی | renderer unit test پاس است؛ GDI/XPS capture و دستگاه واقعی باقی است. |
| PrintTicket Merge | باز | شکست تاریخی `0x80004005` هنوز Root Cause اثبات‌شده ندارد. |
| فارسی و RTL | PASS محدود | Fixture ساده موفق بوده؛ Cluster پیچیده و چاپ فیزیکی تأیید نشده‌اند. |
| Duplicate rendering و Origin | باز در سطح سخت‌افزار | بدون HC-630 واقعی تأییدشدنی نیست. |
| COM detection | باز | COM9، USB/PnP identity و Reconnect باید بررسی شوند. |
| Installer | پشتیبان، نه تمرکز UI | فقط برای تولید بستهٔ نصب قابل‌اعتماد، نصب/upgrade و دسترسی به Properties لازم است. تصاویر Installer خروجی مطلوب نیستند. |

## مسیر اجرایی تا بستهٔ قابل نصب

1. **Property-sheet contract:** تمام کنترل‌های Width/X، Length/Y، Preset، Pressure و Speed را به فیلدهای canonical و محدوده‌های معتبرشان نگاشت و مستند کن.
2. **Persistence:** ذخیره/بازیابی و Cancel/Apply را برای هر مقدار و Preset تست کن؛ Cancel نباید DEVMODE را تغییر دهد.
3. **DEVMODE boundary:** بعد از `PSN_APPLY`، DEVMODE عمومی و private را capture و مقادیر دقیق را assert کن.
4. **PrintTicket boundary:** تبدیل DEVMODE↔PrintTicket و حفظ Media/Pressure/Speed را تست کن؛ سپس `0x80004005` را با Ticket حداقلی ایزوله و رفع کن.
5. **GDI/XPS integration:** یک Job واحد از Property Sheet با مقادیر نامتقارن به هر دو مسیر GDI و XPS بفرست و canonical options ورودی renderer را ثبت کن.
6. **PDL assertions:** ابعاد، محور، orientation، pressure، speed، تعداد/ترتیب فرمان‌ها و نبود duplicate emission را روی Artifact متنی/باینری assert کن.
7. **Installed Properties screenshots:** پس از نصب در CI ویندوز، مستقیماً Printer Properties/Printing Preferences را باز و از صفحات Paper/Media، Pressure و Speed در حالت English/Persian و اندازهٔ عادی/فشرده screenshot بگیر.
8. **Port and queue:** COM enumeration، انتخاب دستی، هویت پایدار USB/PnP و Reconnect را بدون تغییر خودکار ناامن Queue تکمیل کن.
9. **Installer/package:** DLL و payload همسان، upgrade، uninstall، Queue creation، SHA256 و بازشدن Property Sheet نصب‌شده را تأیید کن.
10. **Release candidate:** Installer، Control Center در صورت نیاز، Driver package، checksum، راهنمای نصب و Artifactهای Properties را تولید کن.
11. **Hardware acceptance:** اندازهٔ 63×100 و 300×400، X/Y، origin، duplicate lines، pressure، speed، فارسی و reconnect را روی HC-630 واقعی اجرا کن. بدون این مرحله نسخه فقط RC است، نه تأیید سخت‌افزاری نهایی.

## معیار خروجی تصویری

Artifact تصویری بعدی باید حداقل شامل این نماها باشد:

- Printer Properties/Printing Preferences، صفحهٔ اصلی Media/Paper؛
- Width/X و Length/Y با مقادیر Default 63×100؛
- Width/X و Length/Y با Custom 300×400؛
- فهرست Presetها و انتخاب یک Preset ذخیره‌شده؛
- Pressure و Speed با حداقل/میانه/حداکثر معتبر؛
- حالت فارسی و انگلیسی؛
- پنجره در اندازهٔ عادی و حداقل اندازهٔ پشتیبانی‌شده؛
- نمای پس از Apply و بازکردن مجدد Properties برای اثبات persistence.

تصاویر Welcome، License، Progress یا Finish نصب به‌عنوان شواهد رابط هدف پذیرفته نمی‌شوند.

## محدودیت‌های اعلام موفقیت

- Build سبز معادل چاپ صحیح نیست.
- UI Apply معادل انتقال مقدار تا PDL نیست.
- Screenshot معادل عملکرد صحیح نیست و باید با trace و assertion همراه باشد.
- CI بدون دستگاه، سطح D را پوشش نمی‌دهد.
- تا پایان تست سخت‌افزار واقعی، خروجی باید `Release Candidate` نامیده شود.

## اقدام بعدی دقیق

مسیر واقعی Width/Length، Pressure و Speed را از callbackهای Property Sheet تا private DEVMODE پیدا کن؛ یک capture ساختاریافته بعد از `PSN_APPLY` اضافه کن و تست ویندوزی بساز که مقادیر نامتقارن `300×400` به‌علاوهٔ Pressure/Speed غیرپیش‌فرض را بعد از Apply و بازکردن مجدد Properties assert کند. خروجی تصویری این تست باید فقط از Printer Properties باشد.
