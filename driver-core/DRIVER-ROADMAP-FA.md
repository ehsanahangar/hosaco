# نقشهٔ تکمیل درایور مستقل HOSACO HC-630

## وضعیت مراحل

1. **پروتکل پایه و ایمنی — تأیید محدود:** مربع ۴۰×۴۰ میلی‌متر با قلم به‌صورت فیزیکی رسم شده و مقیاس ۴۰ واحد/mm تأیید شده است. این شواهد فقط همان فرمان و آزمون را پوشش می‌دهند.
2. **هستهٔ بومی — PASS در CI:** ساخت PDL و تبدیل هندسهٔ XPS در C++ انجام شده است. سه تست Protocol، Geometry و DirectWriteFont در Run #337 موفق بوده‌اند.
3. **بستهٔ Windows — V1.2 / V3 XPSDrv:** نصب‌کنندهٔ مستقل self-contained با شناسهٔ V1.2 ساخته شده و V3 XPSDrv اصلی در CI ثبت و آزمایش شده است. V4 و Unidrvهای جایگزین صرفاً ابزار تشخیصی‌اند و شکست آن‌ها نباید با مسیر محصول V3 مخلوط شود.
4. **صف و مسیر چاپ — PASS محدود در CI:** صف اصلی V3 با WinPrint/RAW ساخته شده و Win32 GDI و WPF/XPS از Local File Port به PDL تبدیل شده‌اند. آزمون نصب‌کنندهٔ File Output و آزمون مستقل PathClip در Run #337 موفق‌اند.
5. **اندازه و تنظیمات V1.2 — پیاده‌سازی شده؛ تأیید کاربر-PC لازم:** Mirror به‌صورت پیش‌فرض روشن و قابل خاموش‌کردن است. فرم سفارشی Windows با عرض/طول میلی‌متر ثبت می‌شود؛ در صورت وجود فرم هم‌نام، ابعاد فیزیکی و Printable Area باید دقیقاً تطبیق داده شوند و فرم متفاوت بازنویسی نمی‌شود.
6. **پیش‌نمایش — در FreeHand:** پیش‌نمایش طرح و جابه‌جایی آن در خود FreeHand است؛ Control Center راهنمای مراحل را نشان می‌دهد. Mirror در Filter پس از مرحلهٔ Preview اعمال می‌شود و ممکن است جهت آینه‌ای در Preview نمایش داده نشود.
7. **پوشش XPS — جزئی:** Path/PathGeometry، PathFigure/Segments و Glyphs محدود ساده BMP/LTR آزموده شده‌اند. Complex shaping، متن non-BMP، Raster، Brush/Resource و resource-based Path.Data هنوز تأیید نشده‌اند.
8. **نرم‌افزارهای طراحی — پذیرش محدود:** کاربر دقت چاپ نسخهٔ قبلی را در FreeHand پذیرفته است. این پذیرش به تمام نسخه‌ها، انواع سند یا EasySIGN Plotting تعمیم داده نمی‌شود. مسیر مستقیم EasySIGN Plotting از Windows Print مجزاست.
9. **تست نصب روی PC و سخت‌افزار — باقی‌مانده:** V1.2 هنوز روی رایانهٔ اصلی کاربر نصب نشده است. تست فیزیکی HC-630 فقط با تأیید صریح کاربر، قلم نصب‌شده، تیغهٔ خارج‌شده، کاغذ ثابت و محدودهٔ حرکت خالی انجام می‌شود.

## شواهد Run #337

- Run: [47148427352](https://github.com/ehsanahangar/hosaco/actions/runs/47148427352) — conclusion: **SUCCESS**
- SHA کد: a284cdee795bd94d98eeb5a3e95a2c1d022a3173
- CTest: 3/3 PASS
- V3 GDI: 76 bytes PDL؛ WPF/XPS: 1309 bytes؛ Path.Data: 1284 bytes؛ PathFigure: 706 bytes؛ Glyphs ساده: 2648 bytes.
- نصب File Output و نصب صف جداگانهٔ PathClip: PASS؛ هر دو فقط Local File Port داشتند.
- فایل queue-smoke-test.txt هنوز FAIL تشخیصی برای ساخت صف HOSACO V4 و بعضی صف‌های Unidrv ثبت می‌کند. در همان فایل، V3 تولیدی و مسیر GDI/XPS ترکیبی PASS هستند. این تمایز باید حفظ شود.
- Artifacts: Setup ZIP 15748523543; Driver evidence ZIP 15747278691; PathClip Setup ZIP 15746898955.

## معیار تحویل

- نصب مستقل Add-only و نمایش صف V1.2 در Windows 10/11 x64
- PaperSize استاندارد و سفارشی در FreeHand؛ Mirror انتخابی با پیش‌فرض روشن
- تبدیل Jobهای برداری پشتیبانی‌شده به PDL HC-630
- رد ایمن انواع محتوای XPS پشتیبانی‌نشده
- تفکیک آزمون File Port از تست فیزیکی
- امضای تجاری/WHQL، Windows 8/8.1، سازگاری همهٔ برنامه‌ها و EasySIGN Plotting در این Build اثبات نشده‌اند.

## گام بعدی

ابتدا بستهٔ V1.2 در حالت **File Output Test** روی رایانهٔ کاربر نصب و بررسی شود؛ مخصوصاً نمایش فرم سفارشی در FreeHand و چیدمان/Preview. آزمون دقت قبلی FreeHand برای اطمینان‌گیری تکرار نشود. بعد از مرور کاربر و فقط با تأیید صریح، دربارهٔ صف COM و آزمون فیزیکی قلم تصمیم گرفته شود.
