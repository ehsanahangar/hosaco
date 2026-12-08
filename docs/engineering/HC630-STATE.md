# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-08 22:26 UTC  
مخزن: https://github.com/ehsanahangar/hosaco  
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن

- HEAD پیش از این checkpoint: `be6bc4a53bad6e426b6c30c80ba58b38e8a284f9` — `fix: expose preview canvas class to property sheet host`.
- PR شماره [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است؛ مبدأ `hc630-standalone-driver-v1` و مقصد `main` است.
- آخرین Runهای فعال روی این HEAD:
  - Run `48176029722`: Windows Core موفق؛ XPS driver package در حال اجرا در زمان checkpoint.
  - Run `48176029569`: Native Printer UI / screenshot capture در حال اجرا در زمان checkpoint.
- checkout محلی در اختیار این عامل نیست؛ clean بودن working tree محلی ادعا نمی‌شود.

## دامنه قطعی محصول

تمرکز توسعه روی **Printer Properties / Printing Preferences پس از نصب** است، نه صفحات Installer. تصاویر نصب معیار پذیرش UI نیستند.

صفحات هدف باید این موارد را پوشش دهند:

- Width/X و Length/Y با تغییر زنده
- اندازه پیش‌فرض 63×100 و اندازه سفارشی 300×400 میلی‌متر
- Presetهای کاغذ و persistence پس از Apply/Reopen
- Pressure و Speed فقط پس از تأیید پروتکل و محدوده امن دستگاه
- Preview داخلی مبتنی بر PDL decodeشده
- page bounds، bounding box، pen-up/pen-down، out-of-bounds و duplicate warnings
- چیدمان responsive و auto-height در DPI و اندازه پنجره مختلف
- فارسی و انگلیسی
- ارسال از Preview فقط پس از تأیید کاربر؛ در CI فقط Local File Port

## وضعیت پیاده‌سازی Preview

کارهای ثبت‌شده روی شاخه:

- `a91236a`: decoder امن PDL برای `IN/PA/PR/PU/PD/!PG` و تست‌های هندسی.
- `025436c`: canvas نمایش PDL decodeشده برای Printer Properties.
- `ccf6010`: اصلاح build با غیرفعال‌کردن macroهای min/max ویندوز.
- `a5d1f19`: اتصال live decoded preview به Printer Properties.
- `a92256e`: الزام تست به حضور canvas واقعی در Properties نصب‌شده.
- `be6bc4a`: در دسترس قراردادن window class مربوط به preview برای host صفحه Properties.

تصاویر قبلی که تغییری نسبت به UI قدیمی نشان نمی‌دادند مردود هستند و نباید به‌عنوان نتیجه نهایی استفاده شوند. پذیرش این مرحله فقط وقتی ممکن است که capture جدید حضور واقعی Preview، ابعاد زنده و هندسه decodeشده را نشان دهد و تست در نبود آن fail شود.

## وضعیت مسائل اصلی

| حوزه | وضعیت | شواهد/محدودیت |
|---|---|---|
| Windows Core | PASS روی HEAD پیش از checkpoint | Run `48176029722`، Job `147866153500` |
| XPS Driver Package | در حال اجرا | Run `48176029722`، Job `147866501414` |
| Native Properties capture | در حال اجرا | Run `48176029569`، Job `147866152671` |
| Live decoded Preview | پیاده‌سازی و تست حضور افزوده شده؛ تأیید تصویری جدید در انتظار | تصاویر قدیمی مردودند |
| Custom media در renderer | PASS محدود در تست | تبدیل 300×400 و 63×100 قبلاً assert شده؛ end-to-end هنوز باز است |
| Responsive/Auto-height | باز | باید در capture واقعی Properties اثبات شود |
| Preset persistence | PASS محدود | مسیر کامل Job هنوز نیازمند assertion است |
| Pressure / Speed | عمداً غیرفعال | قرارداد پروتکل دستگاه تأیید نشده است |
| PrintTicket Merge | باز | خطای تاریخی `0x80004005` حل‌شده اعلام نشده است |
| COM/Queue/Reconnect | باز | تست سخت‌افزار واقعی انجام نشده است |
| Release executable | متوقف | فقط پس از تأیید تصاویر Properties و تست‌های لازم ساخته شود |

## معیار ادامه

1. نتیجه قطعی Runهای `48176029722` و `48176029569` را بخوان.
2. اگر Native UI شکست خورد، لاگ همان مرحله را مبنا قرار بده و فقط خطای load/register/host مربوط به Preview را اصلاح کن.
3. اگر CI سبز شد، Artifact جدید Properties را بررسی کن؛ وجود متن یا resource به‌تنهایی کافی نیست و خود canvas باید در screenshot دیده شود.
4. برای screenshotهای نهایی حضور موارد زیر را اجباری کن: Preview، ابعاد صفحه، خطوط decodeشده، bounding box و حداقل یک نشانگر وضعیت.
5. سپس responsive/auto-height و live Width/Length را در حالت فارسی/انگلیسی و پنجره عادی/فشرده تست کن.
6. بعد از تأیید تصاویر توسط کاربر، Release Candidate اجرایی ساخته شود.
7. Final فقط پس از تست واقعی HC-630 قابل اعلام است.

## محدودیت‌های اعلام موفقیت

- Build سبز معادل چاپ صحیح نیست.
- UI Apply معادل انتقال مقدار تا PDL نیست.
- Screenshot بدون assertion حضور Canvas قابل قبول نیست.
- Preview و File Port جای تست سخت‌افزار را نمی‌گیرند.
- هیچ Home، Reset یا فرمان Pressure/Speed بدون قرارداد معتبر دستگاه اضافه نشود.
