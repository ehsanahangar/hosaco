# HC-630 Printer Properties — نقشهٔ پیش‌نمایش، دیکودر و ادیتور داخلی

## هدف

این سند دامنهٔ جدید محصول را برای بخش **Printer Properties / Printing Preferences پس از نصب** ثبت می‌کند. تمرکز روی Installer نیست. تمام تغییرات ابعاد، فشار، سرعت، پیش‌نمایش و ارسال چاپ باید در صفحهٔ چاپ پس از نصب و مسیر Job واقعی انجام شود.

هدف نهایی این است که کاربر فایل طراحی‌شده در نرم‌افزاری مانند FreeHand/Corel/برنامه‌های گرافیکی را از مسیر چاپ به HOSACO HC-630 بفرستد، سپس در Properties یک پیش‌نمایش نهایی و قابل اعتماد ببیند که صفحه، ابعاد، خطوط خروجی، محور X/Y، فشار، سرعت و وضعیت ارسال را نشان می‌دهد. ارسال نهایی فقط پس از تأیید کاربر از همان صفحه انجام شود.

## نیازمندی‌های ثبت‌شده

1. پنجره‌های Printer Properties و Printing Preferences باید Responsive باشند.
2. ارتفاع پنجره‌ها باید Auto-detect/Auto-fit باشد و در اندازه‌های کوچک و بزرگ بدون فضای خالی غیرضروری کار کند.
3. تغییرات ابعاد صفحه باید در لحظه در پروژه و پیش‌نمایش ثبت و منعکس شود.
4. پیش‌نمایش نهایی باید ابعاد صفحه را نشان دهد و با Width/X و Length/Y هماهنگ باشد.
5. یک Decoder داخلی باید فایل/Job ارسالی را به خروجی خطوط قابل نمایش تبدیل کند.
6. Debugger داخلی باید خروجی کامل خطوط، مسیرها و فرمان‌های تولیدشده را روی صفحهٔ تعریف‌شده نمایش دهد.
7. کاربر باید بتواند پیش‌نمایش نهایی را تأیید کند و از همانجا ارسال را انجام دهد.
8. UI باید شبیه یک ادیتور داخلی سبک عمل کند، نه فقط فرم تنظیمات.
9. Speed و Pressure فقط پس از شناخت محدودهٔ امن پروتکل واقعی HC-630 فعال عملیاتی شوند.
10. هیچ فرمان فیزیکی خطرناک، Home، Reset یا ارسال به COM واقعی بدون تأیید کاربر و قرارداد سخت‌افزاری مستند اضافه نشود.

## تفکیک دامنه

| بخش | داخل دامنه | خارج از دامنه فعلی |
|---|---|---|
| Installer | نصب درایور، Queue، DLL و بازشدن Properties | تصاویر و UX مراحل نصب به‌عنوان معیار اصلی |
| Printer Properties | Paper، Preset، Pressure، Speed، Preview، Decoder، Send | فرم‌های نمایشی بدون انتقال به Job |
| Preview | نمایش صفحه، خطوط، ابعاد، X/Y، scale، origin، bounding box | تصویر تزئینی بدون تطابق با PDL |
| Decoder | تبدیل مسیر چاپ/PDL/Job capture به خطوط قابل بررسی | حدس‌زدن هندسه از UI بدون دادهٔ واقعی |
| Editor | zoom، pan، inspect، انتخاب/نمایش segmentها، summary | ویرایش کامل CAD در نسخه اول |
| Send | ارسال کنترل‌شده از Job تأییدشده | ارسال مستقیم سخت‌افزاری بدون تست ایمنی |

## معماری پیشنهادی

### لایه 1: Responsive Property Sheet Shell

- حداقل اندازهٔ پنجره تعریف شود.
- صفحات Paper، Preset، Pressure، Speed و Preview در layout واحد و قابل تغییر اندازه قرار گیرند.
- ارتفاع و عرض براساس اندازهٔ صفحهٔ Windows و DPI محاسبه شود.
- کنترل‌ها در حالت کم‌ارتفاع به layout فشرده تغییر کنند.
- زبان فارسی/انگلیسی بدون بریدگی متن پشتیبانی شود.

### لایه 2: Canonical Job Settings

یک مدل واحد برای تنظیمات چاپ ایجاد و همهٔ UIها به آن وصل شوند:

```text
PageWidthMm
PageLengthMm
Orientation
OriginMode
PressureLevel
SpeedLevel
PresetName
Language
PreviewScale
SendMode
```

این مدل باید به DEVMODE، PrintTicket، Renderer و Preview یکسان منتقل شود. هیچ صفحه‌ای نباید مقدار مستقل و جداگانه نگه دارد که باعث fallback یا اختلاف شود.

### لایه 3: Live Page Preview

- با تغییر Width/Length، canvas پیش‌نمایش همان لحظه تغییر اندازه دهد.
- X به‌عنوان عرض و Y به‌عنوان طول/feed نمایش داده شود.
- اندازهٔ صفحه به میلی‌متر روی preview نوشته شود.
- Default 63×100 و Custom 300×400 به‌وضوح قابل تشخیص باشند.
- Bounding box طرح نسبت به صفحه نشان داده شود.
- اگر محتوا خارج از صفحه است، warning نمایش داده شود.

### لایه 4: Internal Decoder

Decoder باید از دادهٔ واقعی Job یا Artifact تولیدی استفاده کند، نه حدس UI. ورودی‌های قابل پشتیبانی مرحله‌ای:

1. PDL capture تولیدشده توسط renderer؛
2. XPS FixedPage برای مسیر XPS؛
3. GDI capture/commands در صورت وجود ابزار تست؛
4. Debug trace داخلی renderer.

خروجی Decoder:

```text
Segments[]
Commands[]
BoundingBoxMm
PageWidthMm
PageLengthMm
UnitScale
Origin
Orientation
PressureEvents[]
SpeedEvents[]
Warnings[]
```

### لایه 5: Debug Overlay

روی preview، لایه‌های قابل روشن/خاموش شدن اضافه شود:

- خطوط واقعی خروجی؛
- شماره segmentها؛
- جهت حرکت؛
- نقاط pen up / pen down؛
- bounding box؛
- origin؛
- هشدار duplicate segment؛
- scale و تبدیل mm→controller units؛
- pressure/speed change markers.

### لایه 6: Confirmed Send

ارسال از همان پنجره فقط وقتی مجاز است که:

1. preview با تنظیمات فعلی ساخته شده باشد؛
2. Decoder خطای بحرانی نداشته باشد؛
3. ابعاد صفحه و bounding box تأیید شده باشند؛
4. port/queue مشخص باشد؛
5. کاربر دکمهٔ تأیید ارسال را بزند؛
6. در حالت سخت‌افزار واقعی، مسیر ایمنی ارسال فعال باشد.

در CI و محیط بدون دستگاه، ارسال باید به Local File Port یا artifact capture محدود بماند.

## Gateهای پذیرش

### Gate A: Responsive UI

- پنجره‌های Properties و Preferences در اندازهٔ عادی و حداقل اندازه قابل استفاده باشند.
- فیلدهای Width/Length، Pressure، Speed، Preset و Preview دیده شوند.
- فارسی و انگلیسی بدون بریدگی جدی متن نمایش داده شوند.

### Gate B: Live Dimension Update

- تغییر Width/Length بلافاصله preview را تغییر دهد.
- Apply مقدار را در private/public DEVMODE ثبت کند.
- بازکردن مجدد Properties همان مقدار را نشان دهد.

### Gate C: Decoder Evidence

- برای فایل/Job نمونه، Decoder تعداد خطوط، bounding box و ابعاد صفحه را گزارش کند.
- خروجی visual با PDL/trace همان اجرا تطبیق داشته باشد.
- تفاوت 63×100 و 300×400 در preview و artifact روشن باشد.

### Gate D: Debugger Overlay

- جهت خطوط، pen up/down و duplicate احتمالی قابل مشاهده باشد.
- اگر محتوای طرح خارج از صفحه است warning نمایش داده شود.
- اگر محور X/Y swap شده باشد تست باید fail شود.

### Gate E: Controlled Send

- ارسال از preview فقط پس از تأیید فعال شود.
- در CI خروجی به فایل capture شود.
- روی HC-630 واقعی فقط با تأیید سخت‌افزاری و لاگ ایمنی انجام شود.

## مراحل اجرا

1. **UI inventory:** شناسایی فایل‌ها، dialogها، resourceها و callbackهای Property Sheet موجود.
2. **Responsive shell:** تبدیل پنجره‌ها به layout قابل resize و auto-height.
3. **Canonical settings:** یکی‌کردن مدل Width/Length/Pressure/Speed/Preset.
4. **Live preview canvas:** افزودن canvas اولیه با صفحه و ابعاد.
5. **Renderer trace contract:** ثبت ساختاریافتهٔ PageOptions و command stream برای preview.
6. **PDL decoder v1:** parsing فرمان‌های تولیدی موجود و تبدیل به segmentها.
7. **Debug overlay:** نمایش segmentها، bounding box، origin و warnings.
8. **Persistence tests:** Apply، Cancel، reopen و preset selection.
9. **CI screenshots:** artifactهای واقعی از Properties/Preview، نه Installer.
10. **File-port send:** ارسال کنترل‌شده به Local File Port و decode خروجی.
11. **Hardware-safe send:** بعد از تأیید پروتکل و دستگاه واقعی.

## محدودیت نسخه اول

- ادیتور داخلی در نسخه اول CAD کامل نیست؛ preview/debug/inspect و ارسال تأییدشده هدف اصلی است.
- ویرایش هندسی پیشرفته مثل Boolean، node editing و shape authoring به نسخه بعدی موکول می‌شود.
- Speed/Pressure تا نبود قرارداد سخت‌افزاری قطعی می‌توانند UI/trace داشته باشند، اما نباید فرمان خطرناک به دستگاه واقعی ارسال کنند.
- بدون تست HC-630 واقعی، خروجی نهایی فقط Release Candidate است.

## خروجی تصویری موردنیاز

Artifact بعدی باید فقط از Printer Properties/Printing Preferences باشد و شامل این نماها شود:

1. صفحه Paper با preview و Default 63×100؛
2. صفحه Paper با preview و Custom 300×400؛
3. تغییر لحظه‌ای ابعاد با canvas update؛
4. Preset انتخاب‌شده و بازکردن مجدد پس از Apply؛
5. Pressure/Speed در UI با وضعیت امن/غیرفعال یا فعال‌شده با قرارداد؛
6. Preview Debugger با خطوط، bounding box و ابعاد صفحه؛
7. نمای فارسی؛
8. نمای فشرده/کوچک responsive؛
9. خروجی decoded از یک capture واقعی؛
10. صفحه تأیید ارسال به Local File Port یا مسیر سخت‌افزاری مجاز.

## اقدام بعدی دقیق

ابتدا فایل‌ها و callbackهای Property Sheet را پیدا کن و کمترین تغییر لازم را برای ثبت مدل canonical و preview shell طراحی کن. اولین commit اجرایی نباید ارسال فیزیکی یا فرمان سخت‌افزاری جدید اضافه کند؛ فقط باید layout responsive، live dimension state و trace قابل تست را آماده کند.
