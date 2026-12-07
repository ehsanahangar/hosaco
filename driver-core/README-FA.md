# HOSACO HC-630 — درایور مستقل چاپگر Windows x64

وضعیت محصول جاری: **V1.2 بر پایهٔ V3 XPSDrv**. هدف این پروژه ساخت یک صف چاپگر مستقل ویندوز است تا برنامه‌های طراحی از مسیر عادی Print خروجی برداری ارسال کنند. اجرای Inkcut یا افزونهٔ آن در زمان چاپ لازم نیست و جزو محصول نهایی نیست.

## معماری تولید

1. برنامهٔ طراحی از مسیر استاندارد Windows Print یک Job می‌فرستد.
2. مسیر چاپ Windows، محتوای سند را به XPS می‌رساند.
3. فیلتر بومی HOSACOFilter.dll در مسیر V3 XPSDrv هندسه‌های برداری پشتیبانی‌شده را به فرمان‌های PDL سازگار با HC-630 تبدیل می‌کند.
4. صف Windows دادهٔ RAW را از طریق پورت انتخاب‌شده به مقصد می‌فرستد؛ فیلتر مستقیماً COM را باز نمی‌کند.

قالب‌های موجود در package-template شامل فایل‌های قدیمی V4 برای آزمایش‌های تشخیصی‌اند؛ این‌ها بستهٔ نصب محصول V1.2 نیستند. فایل‌های V3 محصول در CI تولید و داخل Setup مستقل تعبیه می‌شوند.

## اجزای سورس

- src/HosacoProtocol.*: ساخت فرمان‌های دستگاه
- src/XpsGeometry.* و src/XpsJobConverter.*: تبدیل هندسهٔ برداری XPS به PDL
- windows-filter/: فیلتر رندر بومی XPS
- tests/: تست‌های خودکار
- tests/XpsPipelineSmoke/: آزمون عبور Win32 GDI و WPF/XPS به File Port
- tools/HOSACO-ControlCenter/: نصب‌کننده و ابزار کنترل مستقل

## آخرین اعتبارسنجی CI — Run #337

- Commit کد: a284cdee795bd94d98eeb5a3e95a2c1d022a3173
- نتیجهٔ Run #337 در 2026-12-03: **SUCCESS**
- سه تست خودکار ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests: **3/3 PASS**
- بستهٔ V3 تولید و امضا شد؛ GPDCheck و ایجاد صف اصلی V3 XPSDrv موفق بود.
- مسیر چاپ V3 روی Local File Port: Win32 GDI و WPF/XPS هر دو PASS؛ به‌ترتیب 76 و 1309 بایت PDL.
- مسیرهای مستقیم Path.Data/PathGeometry و PathFigure/Segments نیز PASS؛ به‌ترتیب 1284 و 706 بایت PDL.
- Glyphs فقط برای متن سادهٔ BMP/LTR با فونت OpenType تعبیه‌شده PASS؛ PDL برابر 2648 بایت بود.
- نصب‌کنندهٔ V1.2 در صف امن File Output و نصب‌کنندهٔ ایزولهٔ PathClip در صف مستقل File Port موفق شدند.

**تفکیک مهم:** فایل queue-smoke-test.txt در همان Run هنوز HOSACO queue smoke test: FAIL را برای آزمون‌های تشخیصی قدیمی V4 و Unidrv ثبت می‌کند. در همان گزارش، صف تولیدی V3 و عبور GDI/XPS از آن PASS هستند؛ conclusion کلی Workflow به دلیل عبور دروازهٔ V3 برابر SUCCESS شده است. شکست‌های V4/Unidrv را نباید پنهان کرد و نباید با نتیجهٔ مسیر تولیدی V3 یکی دانست.

## قابلیت‌های تأییدشده و محدودیت‌ها

- مسیرهای صریح XPS Path/PathGeometry، PathFigure و segmentهای آزموده‌شده
- Win32 GDI و WPF/XPS از مسیر صف V3
- متن XPS از نوع Glyphs فقط در زیرمجموعهٔ سادهٔ BMP/LTR با OpenType embedded font

پشتیبانی عمومی برای complex shaping، cluster mapping چندکدواحدی، surrogate pair و متن non-BMP، Raster image، Brush/Resource rendering و resource-based Path.Data تأیید نشده است. موارد ناشناخته باید fail-closed بمانند.

## پروتکل سخت‌افزاری ثبت‌شده

- CH341 USB-to-Serial
- 9600 baud، 8 data bits، no parity، 1 stop bit، XON/XOFF
- DTR و RTS خاموش
- مقیاس ثبت‌شده: 40 واحد/mm
- تنها آزمون فیزیکی تأییدشدهٔ قبلی: مربع 40×40 میلی‌متر با قلم

این شواهد به معنی تأیید سرعت/فشار تیغه یا همهٔ فرمان‌های کنترلر نیست.

## سیستم‌عامل، امضا و ایمنی

- نصب‌کنندهٔ V1.2 برای Windows 10/11 x64 در CI ساخته و روی Runner آزمایش شده است.
- Windows 8/8.1 نصب و اعتبارسنجی نشده‌اند.
- امضای بسته با گواهی موقت self-signed CI است؛ WHQL یا امضای تجاری نیست.
- Run #337 فقط از Local File Port استفاده کرد؛ COM باز نشد و هیچ فرمان حرکتی ارسال نشد.
- نصب روی رایانهٔ اصلی کاربر هنوز تأیید نشده است. برای شروع از صف File Output Test استفاده شود.
- آزمون فیزیکی بعدی فقط با تأیید صریح کاربر، قلم نصب‌شده، تیغهٔ خارج‌شده، کاغذ محکم و مسیر حرکت خالی انجام شود.


## آخرین وضعیت CI — Run #365 و اصلاح تشخیص GDI
- Run #365: https://github.com/ehsanahangar/hosaco/actions/runs/47269877694
- SHA: `ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c`؛ Core tests: **3/3 PASS**؛ Job درایور: **FAIL** در Gate نهایی چاپ.
- Build/Sign، OEM UI Build/Verify، نصب‌کننده و GPDCheck موفق شدند؛ نصب File-Port و انتشار Setup نهایی به علت شکست Gate چاپ اجرا/منتشر نشد.
- مسیر WPF/XPS روی صف V3 موفق و PDL معتبر 1445 بایتی تولید شد؛ مسیر Win32 GDI روی صف اصلی V3 FAIL ماند.
- ده فایل ماتریس GDI در Artifact همگی فقط بایت `0x0C` داشتند. این مقدار Form Feed تنها است، نه خروجی هندسه؛ PASS قبلی مثبت کاذب بود و از این پس به‌عنوان پشتیبانی GDI تأییدشده گزارش نمی‌شود.
- ابزار `tests/XpsPipelineSmoke/Program.cs` در Commit `0995866e84b5c75f606aa3d7c3fbf0b363766992` اصلاح شد تا capture فاقد هر بایت غیر Form-Feed را FAIL کند. این اصلاح فقط تست را تغییر می‌دهد، نه GPD/INF یا مسیر تولید را.
- Run #366 با SHA اصلاح‌شده در حال اجراست؛ تا پایان آن نتیجهٔ تازه‌ای تأیید نشده است.
- برای ادامه، ابتدا [چک‌پوینت پروژه](PROJECT-CHECKPOINT-FA.md) را بخوانید؛ گام بعد پس از Run #366 اثبات مسیر GDI با یک صف مرجع واقعاً Graphics-capable و سپس جداسازی GDI-to-XPS از خود فیلتر است.


## Run #366 — نتیجهٔ معتبر GDI smoke
- Run #366، SHA `0995866e84b5c75f606aa3d7c3fbf0b363766992`: Core tests برابر **3/3 PASS**؛ Job درایور در Gate نهایی چاپ **FAIL**.
- اصلاح assertion، ده PASS کاذب Run #365 را رفع کرد: هر ۱۰ فایل ماتریس فقط `0x0C` (Form Feed) داشتند و اکنون FAIL صریح ثبت می‌کنند.
- GDI روی صف اصلی V3 همچنان در OnEndPage با `0x80004005` شکست می‌خورد؛ WPF/XPS با PDL معتبر 1445 بایتی PASS می‌ماند.
- Run #337 مرجع معتبر قبلی است: GDI صف V3 موفق و PDL 76 بایتی تولید کرده بود.
- دو A/B بعدی: حذف فقط OEM UI/PrintTicket از پکیج تشخیصی فعلی؛ و جداگانه برگرداندن فقط CUSTOMSIZE block به نسخهٔ Run337. هیچ تغییر Production تا مشخص شدن علت انجام نشود.
- جزئیات و SHA/Artifactها در [چک‌پوینت پروژه](PROJECT-CHECKPOINT-FA.md) ثبت شده‌اند.
