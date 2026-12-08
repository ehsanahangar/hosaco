# HC-630 Printer Properties — برنامهٔ تحویل تا نسخهٔ اجرایی

## هدف

تحویل بستهٔ نصب HOSACO HC-630 که پس از نصب، صفحهٔ استاندارد Windows Printer Properties/Printing Preferences را با تنظیمات عملیاتی کاغذ، ابعاد، Preset، فشار و سرعت ارائه کند و این مقادیر را تا خروجی چاپ حفظ کند.

تمرکز این برنامه Property Sheet نصب‌شده است. رابط و تصاویر Installer فقط برای اثبات نصب/upgrade بررسی می‌شوند و جزو خروجی UX اصلی نیستند.

## قرارداد قابلیت‌ها

| قابلیت | ورودی UI | مسیر داده | معیار پذیرش |
|---|---|---|---|
| عرض کاغذ | Width / X، میلی‌متر | UI → private/public DEVMODE → PrintTicket → PageOptions → PDL | مقدار 63 و 300 بدون swap یا fallback حفظ شود. |
| طول کاغذ | Length / Y، میلی‌متر | UI → private/public DEVMODE → PrintTicket → PageOptions → PDL | مقدار 100 و 400 بدون swap یا fallback حفظ شود. |
| Preset کاغذ | نام و Width/Length | persistence → UI selection → Job settings | بعد از بستن و بازکردن Properties باقی بماند و Job همان مقادیر را بگیرد. |
| فشار | مقدار معتبر دستگاه | UI → private DEVMODE/PrintTicket → renderer command | مقدار غیرپیش‌فرض در Artifact PDL قابل تشخیص باشد. |
| سرعت | مقدار معتبر دستگاه | UI → private DEVMODE/PrintTicket → renderer command | مقدار غیرپیش‌فرض در Artifact PDL قابل تشخیص باشد. |
| Apply/Cancel | دکمه‌های Property Sheet | CPSUI callbacks | Apply ذخیره کند؛ Cancel هیچ تغییر پایداری ایجاد نکند. |

## مراحل اجرا و Gateها

### مرحله 1: ممیزی Property Sheet

- فایل‌ها، callbackها و resourceهای صفحات Paper/Media، Pressure و Speed شناسایی شوند.
- محدوده، واحد، مقدار پیش‌فرض و کلید persistence هر کنترل ثبت شود.
- کنترل‌های Installer از کنترل‌های Printer Properties تفکیک شوند.

**Gate:** جدول نگاشت control ID → canonical field → DEVMODE/PrintTicket field کامل باشد.

### مرحله 2: Apply و Persistence

- سناریوهای Default 63×100 و Custom 300×400 اجرا شوند.
- Pressure و Speed غیرپیش‌فرض انتخاب شوند.
- Apply، بازکردن مجدد، Cancel و Reset آزموده شوند.
- Preset ایجاد، ذخیره، انتخاب، و حذف شود.

**Gate:** trace ساختاریافته نشان دهد مقادیر پس از بازکردن مجدد بدون تغییر باقی مانده‌اند و Cancel مقدار قبلی را حفظ کرده است.

### مرحله 3: DEVMODE و PrintTicket

- snapshot قبل/بعد `PSN_APPLY` ثبت شود.
- public DEVMODE media و private fields برای pressure/speed assert شوند.
- round-tripهای DEVMODE→PrintTicket→DEVMODE آزموده شوند.
- `PTMergeAndValidatePrintTicket` با Delta خالی، Media-only و vendor-only جداگانه تست شود.

**Gate:** 300×400، pressure و speed بعد از round-trip حفظ شوند؛ Merge لازم بدون `0x80004005` انجام شود یا مسیر جایگزین سازگار با شواهد کامل داشته باشد.

### مرحله 4: مسیر واقعی GDI و XPS

- یک Job با تنظیمات یکسان از مسیر GDI اجرا شود.
- یک Job با تنظیمات یکسان از مسیر XPS اجرا شود.
- ورودی canonical renderer برای هر دو ثبت شود.

**Gate:** هر دو مسیر Width=300، Length=400 و مقادیر pressure/speed یکسان به renderer تحویل دهند.

### مرحله 5: PDL و هندسه

- تبدیل mm به واحد کنترلر assert شود.
- محور X=Width و Y=Length باقی بماند.
- Portrait/Landscape و transformهای تکراری بررسی شوند.
- ترتیب فرمان‌ها، pressure، speed و duplicate emission کنترل شوند.

**Gate:** Artifact PDL تفاوت Default و Custom را از نظر مقادیر واقعی فرمان نشان دهد، نه فقط اندازه یا checksum فایل.

### مرحله 6: شواهد تصویری Property Sheet

پس از نصب بسته در CI ویندوز، تصاویر زیر تولید شوند:

1. Media/Paper انگلیسی، 63×100؛
2. Media/Paper انگلیسی، 300×400؛
3. Media/Paper فارسی، 63×100؛
4. Media/Paper فارسی، 300×400؛
5. Preset list و preset انتخاب‌شده؛
6. Pressure/Speed با مقدار غیرپیش‌فرض؛
7. نمای فشرده در حداقل اندازه؛
8. بازکردن مجدد Properties پس از Apply.

**Gate:** PNGها معتبر باشند، صفحهٔ نصب نباشند، عنوان Printer Properties/Printing Preferences و کنترل‌های موردنظر دیده شوند، و همراه trace همان اجرا منتشر شوند.

### مرحله 7: Queue، Port و Reconnect

- COM9 و همهٔ Serial portهای مناسب enumerate شوند.
- هویت USB/PnP پایدار از شماره COM جدا شود.
- انتخاب دستی حفظ شود.
- Queue فقط با تأیید هویت دستگاه تغییر پورت دهد.

**Gate:** اتصال مجدد با تغییر COM قابل تشخیص باشد و Queue اشتباه به دستگاه دیگری متصل نشود.

### مرحله 8: بستهٔ اجرایی Release Candidate

- Driver package، UI DLL و Installer از یک build ساخته شوند.
- SHA256 payload و فایل نصب‌شده برابر باشد.
- نصب تمیز، upgrade و uninstall تست شود.
- پس از نصب، Property Sheet واقعی باز و مرحله 6 اجرا شود.

**Gate:** Artifact شامل Installer، Driver package، SHA256SUMS، تصاویر Properties، traceها، PDL captures و راهنمای نصب باشد.

### مرحله 9: پذیرش سخت‌افزار

روی HC-630 واقعی:

- 63×100 و 300×400؛
- X/Y و orientation؛
- origin فعلی هد؛
- عدم خطوط تکراری؛
- pressure و speed حداقل/میانه/حداکثر؛
- فارسی و RTL؛
- reconnect و COM change.

**Gate:** نتایج ثبت‌شده و قابل تکرار باشند. تا پیش از این Gate، بسته RC است.

## خروجی نهایی مورد انتظار

- Installer اجرایی هماهنگ با Driver package؛
- Printer Properties فارسی/انگلیسی با Paper/Preset/Pressure/Speed؛
- SHA256 همه فایل‌ها؛
- گزارش تست سطوح A تا D؛
- تصاویر فقط از Property Sheet هدف، به‌علاوهٔ trace متناظر؛
- راهنمای نصب، upgrade، uninstall و تست دستگاه.
