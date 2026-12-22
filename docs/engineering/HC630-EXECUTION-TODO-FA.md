# چک‌لیست اجرایی و تایملاین HOSACO HC-630

آخرین به‌روزرسانی: ۲۲ دسامبر ۲۰۲۶  
مخزن: `ehsanahangar/hosaco`  
شاخهٔ کاری فعلی: `fix/preview-cli-synchronous-winexe-20261222`  
آخرین commit کد/آزمون رندر تصویری Preview: `16c7a754b5d515d4d15a9658d73a7904779981fd`  
آخرین commit اجرای کامل موفق CI قبلی: `2cbed4d684ed738429d732d095699f7f7e37b6cb`  
آخرین commit اصلاحات workflow و تولید شواهد: `538e5d81cee799ad6b859afcef8fdb2b24b9d7a8`

این فایل فهرست کار زندهٔ پروژه است. فقط پس از اجرای واقعی معیارهای پذیرش هر مرحله، چک‌باکس همان مرحله تیک می‌خورد. موفقیت Build یا CI به‌تنهایی معادل موفقیت چاپ واقعی نیست.

## مرحلهٔ پیش‌نیاز — خلوت‌سازی مخزن

- [x] فهرست کامل فایل‌های شاخهٔ کاری و ساختار پوشه‌ها بررسی شد.
- [x] وابستگی فایل‌های مشکوک با workflowها، سورس و مسیر نصب مقایسه شد.
- [x] ۱۳ فایل/ابزار منسوخ یا بدون مصرف اجرایی حذف شد:
  - prompt قدیمی شروع چت و راهنمای یک‌بارهٔ CI؛
  - workflow خالی در مسیر اشتباه `github/workflows`؛
  - prototype قدیمی HTML/CH341 که COM7 را hard-code می‌کرد؛
  - XPS Bridge واسط که مسیر مستقیم COM و ارسال فیزیکی داشت و جای خود را به درایور مستقل داده است؛
  - سه workflow یک‌بارهٔ repair/recovery و اسکریپت تعمیر Preview که فقط توسط همان workflow فراخوانی می‌شد.
- [x] سورس اصلی `driver-core`، تست‌ها، package template، workflowهای اصلی build، مستندات checkpoint و قراردادهای تأییدشده حفظ شدند.
- [ ] شاخهٔ قدیمی `hosaco-standalone-driver-v0.5` به‌عنوان شاخهٔ کاندید حذف مشخص شد؛ مقایسه نشان می‌دهد هیچ commit اختصاصی جلوتر از شاخهٔ فعلی ندارد. حذف remote ref هنوز انجام نشده است، چون اتصال GitHub در این محیط عملیات حذف شاخه را ارائه نمی‌کند.
- [x] شاخه‌های دارای تاریخچهٔ اختصاصی، PR باز یا دادهٔ checkpoint حذف نشدند.

### وضعیت شاخه‌های راه‌دور

| شاخه | تصمیم فعلی | دلیل |
|---|---|---|
| `main` | حفظ | شاخهٔ پیش‌فرض و مقصد PR باز شمارهٔ ۱ |
| `hc630-standalone-driver-v1` | حفظ / کاری | شاخهٔ توسعه و سرآغاز PR شمارهٔ ۱ |
| `fix/hc630-filled-outline-clipping` | حفظ | PR شمارهٔ ۲ باز و اصلاح مستقل Clip |
| `hc630-printqueue-fa-v1` | حفظ موقت | ۱۹۱ commit اختصاصی و تغییرات تاریخی در مسیر چاپ/Inkcut |
| `hc630-printticket-provider-fix` | حفظ موقت | ۸ commit اختصاصی برای تشخیص Provider |
| `hc630-pt-no-public-devmode-diag` | حفظ موقت | ۳ commit تشخیصی اختصاصی |
| `checkpoint/2026-12-06-audit` | حفظ | checkpoint مستقل |
| `project-checkpoints` | حفظ | checkpoint مستقل |
| `inkcut-hc630-v1` | حفظ موقت | ۳۸ commit اختصاصی؛ فقط مرجع تاریخی پروتکل، نه runtime محصول |
| `hosaco-standalone-driver-v0.5` | کاندید حذف | شاخهٔ قدیمی بدون commit اختصاصی نسبت به شاخهٔ توسعه |

نام شاخهٔ محلی قدیمی `ehsanahangar2012-lgtm-hc630-custom-media-geometry-f3c` در فهرست فعلی شاخه‌های GitHub دیده نشد؛ وضعیت checkout محلی از این اتصال قابل مشاهده نیست و دربارهٔ آن ادعایی نمی‌شود.

## تایملاین توسعه

### مرحلهٔ ۰ — بازیابی مبنای صحیح (Baseline Recovery)

<badge color="success">تکمیل شد — ۲۲ دسامبر ۲۰۲۶</badge>

- [x] آخرین commit و installer دارای سابقهٔ پذیرش کاربر برای چاپ برداری عادی FreeHand بازیابی شد: source commit `d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd`؛ Independent V1؛ Run #294.
- [x] تفاوت baseline با HEAD ثبت شد: HEAD بازیابی‌شده `3491ff0241358e8f585cf3dfd821d449d974eedf`، تعداد ۹۰۴ commit جلوتر از baseline؛ بدون commit عقب‌تر.
- [x] نقطهٔ بازگشت immutable ثبت شد: artifact `15694250238`، ZIP SHA-256 `66893510d6dbc6987ba8ba98f0c231d2cabaf6594e20571190edada0ec5577c6`؛ Setup EXE SHA-256 `3e306f267326a2e7020ef84f46e41832dbbdbbe3bb4c927e299febb9767a6369`. فایل دوباره از GitHub دریافت و hash و سلامت ZIP آن تأیید شد.
- [x] قرارداد رفتاری و صفحات Properties تأییدشده برای حفظ در مراحل بعد ثبت شد؛ هیچ‌یک از کدهای چاپ یا تنظیمات فعلی در مرحلهٔ بازیابی تغییر نکردند.
- [x] محدودیت‌های baseline ثبت شد: GDI و مسیرهای برداری XPS PASS؛ embedded-font Glyphs در Run #294 با Event 824 / `0x8007000D` شکست خورده بود. این baseline تأیید متن/Raster/Brush یا نصب فعلی روی PC نیست.

جزئیات کامل و شواهد: [چک‌پوینت بازیابی baseline](../../driver-core/CHECKPOINT-BASELINE-RECOVERY-FA-2026-12-22.md).

**دروازهٔ عبور:** commit و installer مبنا مشخص باشند و مسیر بازیابی مستند شده باشد. **عبور شد؛ مرحلهٔ صفر بسته شد.**

### مرحلهٔ ۱ — ابعاد رسانه، PrintTicket و Offset X/Y

<badge color="success">دروازهٔ CI تکمیل شد — Run #872</badge>

- [x] زنجیرهٔ Properties → DEVMODE → PrintTicket → XPS/GDI → Filter → PDL ردیابی شد.
- [x] X=عرض رول و Y=طول تغذیه مستقل‌اند؛ طول‌های بیش از محدودهٔ SHORT با فرم نام‌دار versioned منتقل می‌شوند.
- [x] round-trip واقعی Windows برای 63×100 و 123×4567 mm موفق شد؛ PrintCapabilities و اعتبارسنجی DEVMODE سقف‌های مجاز 630×4980 mm را اعلام/اعمال می‌کنند.
- [ ] round-trip دقیقِ خودِ 630×4980 mm از DEVMODE به Job PrintTicket و مختصات نهایی PDL هنوز جداگانه اجرا و اثبات نشده است؛ تست اندازه‌های 63×100 و 123×4567 و سقف‌های اعلام‌شده، جایگزین assert کامل در اندازهٔ حداکثر نیست.
- [x] overlay سطح Document/Page اتمیک شد؛ ticket ناقص نمی‌تواند بخشی از تنظیمات Job را تغییر دهد. تست معتبر/نامعتبر در CTest اجرا شد.
- [x] Job PrintTicket واقعی از MergeAndValidate و WPF/XPS به فیلتر بومی و Local File Port رفت؛ Offset (5,7) mm دقیقاً به `PU200,280;PD800,0;` تبدیل شد.
- [x] GDI بومی در صف WinPrint/NT EMF 1.008 نیز Offset (5,7) mm را از private DEVMODE و Job PrintTicket به PDL رساند؛ فایل `PT-IID-ON-GDI-Offset-X5-Y7.prn` دقیقاً `PU1216,1296;PD1016,0;` داشت.
- [ ] پذیرش همان تنظیمات در نصب واقعی Windows 11 کاربر هنوز باقی است و به مرحلهٔ پذیرش نهایی منتقل می‌شود.

**دروازهٔ عبور:** round-trip ابعاد و Offset در XPS و GDI/EMF با assert عددی. **دروازهٔ CI عبور شد.**

### مرحلهٔ ۲ — اصلاح مستقل هندسه و Clip

<badge color="success">دروازهٔ CI تکمیل شد — Run #872</badge>

- [x] fixture واقعی FreeHand حفظ شد؛ انتظار ۷۲ segment (دایره ۶۴، مربع ۴، قطرها ۴) در CTest عبور کرد.
- [x] Clip برای polygonهای محدب/مقعر، implicit close، zero-area و self-intersection تست شد.
- [x] Clip کاملاً داخل بازوی L مقعر یک component بسته با مساحت مورد انتظار ساخت؛ Clip داخل دهانهٔ U خالی ماند.
- [x] classifier محدب‌بودن تقویت شد؛ pentagram با گردش ۴π دیگر به‌اشتباه polygon محدب محسوب نمی‌شود.
- [x] fallback برای self-intersection و zero-area محدود به مرز Clip باقی می‌ماند.
- [x] WPF/XPS واقعی از صف Windows با filled-only `Path.Clip` چاپ شد؛ PDL دقیقاً `PU1200,2000;PD1600,0;` بود و دو cap مرزی حفظ شدند.
- [x] PathClip Test installer و File-Port smoke در Run #851 موفق شدند.
- [ ] رفتار همان هندسه روی Windows 11 رایانهٔ کاربر هنوز باید تأیید شود.
- [ ] PR شمارهٔ ۲ همچنان Draft و جدا نگه داشته می‌شود؛ patchهای لازم به شاخهٔ توسعه منتقل شده‌اند.

**دروازهٔ عبور:** fixtureهای واقعی و synthetic با segment count و مختصات مورد انتظار. **دروازهٔ CI عبور شد.**

### مرحلهٔ ۳ — مسیر چاپ ویندوز (GDI و XPS)

<badge color="success">دروازهٔ CI تکمیل شد — Run #851</badge>

- [x] مسیر GDI و XPS جداگانه روی Windows x64 و Local File Port آزمایش شد.
- [x] GDI native با `WinPrint / NT EMF 1.008` به PDL برداری رسید؛ fixture شامل مربع، ellipse، Bezier/PolyDraw و WidenPath/FillPath بود و ۴۳۰ segment فیزیکی بدون تکرار تولید کرد.
- [x] GDI Job Offset غیرصفر با assert PDL موفق شد؛ XPS Job Offset نیز جداگانه موفق بود.
- [x] مسیر WinPrint/EMF با فایل‌های SPL/SHD موقت بررسی شد؛ ورودی CI synthetic بود و خود FreeHand در Runner اجرا نشد.
- [x] صف‌ها، PrintTicket Provider، native Filter، datatype و Local File Port با variantهای A/B بررسی شدند.
- [x] نصب تمیز درایور و چاپ GDI/XPS روی Runner ویندوز موفق شد.
- [x] COM و دستگاه فیزیکی در CI استفاده نشدند.
- [ ] اجرای خود FreeHand/Illustrator روی Windows 11 کاربر و پذیرش خروجی نهایی باقی است.

**دروازهٔ عبور:** GDI و XPS هر دو capture معتبر و قابل‌تطبیق با fixture تولید کنند. **دروازهٔ CI عبور شد.**

### مرحلهٔ ۴ — Preview و تطبیق با خروجی

<badge color="warning">پیاده‌سازی Preview مبتنی بر Job انجام شد؛ آزمون نهایی DEVMODE و پذیرش Windows 11 باز است</badge>

- [x] `PdlPreviewCanvas.cpp` فقط مرز رسانه و printable area را شماتیک نشان می‌دهد؛ به‌عنوان artwork preview معرفی نمی‌شود.
- [x] Control Center فایل واقعی PLT/HPGL/PRN را decode و مسیرهای Pen-up/Pen-down را ترسیم می‌کند.
- [x] صف امن FreeHand و Illustrator در Control Center با `WinPrint / NT EMF 1.008` و Local File Port برای capture خروجی Job ایجاد می‌شود.
- [x] session صف در `%LocalAppData%\HOSACO\HC-630\PreviewCaptures` نگهداری و پس از بازکردن دوبارهٔ Control Center بازیابی می‌شود.
- [x] Refresh، Job چاپ‌شده را از spooler بررسی می‌کند و PRN تولیدشده توسط درایور را به decoder می‌دهد؛ Cleanup صف/پورت موقت را حذف می‌کند و PRN/SPL/SHD را نگه می‌دارد.
- [x] اجرای مستقل CLI برای بررسی PRN در برنامهٔ WinExe با `Start-Process -Wait -PassThru` و بررسی ExitCode واقعی اجرا می‌شود؛ هر دو مسیر synthetic FreeHand و Illustrator در Run #867 موفق شدند.
- [x] Capture helper اکنون تلاش می‌کند `JOB_INFO_2.pDevMode` همان Job نگهداری‌شده را با `GetJobW` بخواند و ابعاد رسانه، Offset X/Y، دوران و Mirror را از بلوک خصوصی OEM_DEVMODE با امضا/نسخهٔ HC-630 استخراج کند.
- [x] ساختار C# مربوط به `JOB_INFO_2` با ترتیب فیلدهای Windows اصلاح و محل `pDevMode` با assertion زمان اجرا کنترل شد؛ ساختار اشتباه قبلی باعث دسترسی به حافظهٔ نامعتبر شده بود.
- [x] Control Center فایل کنار PRN با پسوند `.preview-metadata.json` را می‌خواند؛ قاب صفحه را از ابعاد همان Job می‌سازد و Offset واقعی همان Job را نشان می‌دهد. آفست/Clip دوباره روی PDL اعمال نمی‌شود، چون مختصات خروجی رندرشده از قبل حاصل transform درایور است.
- [x] برای PRNهای captureشدهٔ FreeHand/Illustrator، CI وجود فرادادهٔ معتبر OEM_DEVMODE و حدود ابعاد/Offset را اجباری می‌کند؛ نبودن sidecar دیگر به‌صورت خاموش با X/Y عمومی جایگزین نمی‌شود.
- [x] Run #866 پوشهٔ شواهد را پیش از Copy-Item ایجاد کرد؛ Run #872 اجرای هم‌زمان و بررسی ExitCode واقعی Preview CLI را PASS کرد و PRNهای synthetic FreeHand/Illustrator را decode نمود.
- [x] علت شکست Run #868 و #869 ثبت شد: ترتیب فیلدهای `JOB_INFO_2` ناقص بود و `pDevMode` به آدرس نامعتبر اشاره می‌کرد؛ اصلاح ABI در commitهای بعدی انجام شد.
- [x] Run #872 ساخت sidecar از DEVMODE همان Job، ثبت رسانهٔ 630×1000 mm در capture synthetic، محدودیت/اعتبارسنجی metadata، ساخت 1.6.7 و نصب/ارتقای همان commit را end-to-end با موفقیت اجرا کرد.
- [ ] آزمون جدید رندر PNG از PRN واقعیِ captureشده با همان تابع `DrawPagePreview` به CI افزوده شد؛ Run #873/#874 باید پیکسل‌های واقعی مسیر را ثابت کند و تصویر خروجی بازبینی شود.
- [ ] چاپ واقعی از خود FreeHand/Illustrator/HyCAD روی Windows 11 کاربر و تطبیق طرح ارسالی با Preview هنوز انجام نشده است؛ CI فقط ورودی synthetic را به صف‌های سازگار فرستاده و خود برنامه‌های CAD را اجرا نمی‌کند.
- [ ] سند CAD باز و ارسال‌نشده به‌عنوان live preview در Control Center نمایش داده نمی‌شود؛ پیش‌نمایش CAD پیش از ارسال در خود FreeHand/HyCAD است. Control Center پیش‌نمایش خروجی واقعیِ Job ارسال‌شده را نشان می‌دهد.

**دروازهٔ عبور:** preview فایل captureشده از media/offset همان Job تغذیه شود، هندسهٔ PRN با صفحهٔ همان Job قابل‌مقایسه باشد و مرز Preview شماتیک/خروجی ارسالی/CAD باز شفاف بماند. **پیاده‌سازی انجام شده؛ آزمون نهایی CI و پذیرش Windows 11 باز است.**

### مرحلهٔ ۵ — نسخه و Installer

<badge color="success">بستهٔ 1.6.7 ساخته و سلامت آن تأیید شد — Run #872</badge>

- [x] نسخهٔ برنامهٔ Control Center به `1.6.7` ارتقا یافت تا build اصلاح‌شده با بسته‌های قبلی تداخل نکند.
- [x] درایور مستقل و شناسهٔ صف عمداً `V1.6.6` باقی ماند؛ تغییر جدید در این مرحله مربوط به Control Center و ابزار capture/Preview است و هویت درایور بی‌دلیل عوض نشد.
- [x] نام ZIP و Setup به `HOSACO-HC630-V1.6.7-Windows-x64.zip` و `HOSACO-HC630-V1.6.7-Setup.exe` تغییر داده شد.
- [x] Build script نسخهٔ فایل اجرایی را دقیقاً `1.6.7.0` کنترل می‌کند و در صورت mismatch، ساخت را متوقف می‌کند.
- [x] CI شمارهٔ 872 هر چهار job را با موفقیت گذراند: build/test هسته، build/sign درایور، نصب تمیز روی Runner Windows Server 2022 x64 و build/upgrade Control Center 1.6.7 با درایور V1.6.6.
- [x] artifact نهایی `HOSACO-HC630-ControlCenter-1.6.7-Clean-Installer` دریافت شد؛ ZIP محصول `HOSACO-HC630-V1.6.7-Windows-x64.zip` سلامت کامل دارد.
- [x] SHA-256 محصول ZIP: `113aa0d6af5ccd619295f39969ac663932df4cdb4b1157176c875eb0e0210fbd`.
- [x] SHA-256 فایل Setup داخل ZIP: `80287abba7a8f9c5359aa26280321389d7ff5b448f998c62bef09edc36a5c9be`؛ فایل اجرایی `1.6.7.0` است.
- [x] hashها در فایل `HOSACO-HC630-V1.6.7-SHA256.txt` و گزارش Run #872 ثبت شدند.
- [ ] نصب تمیز/ارتقا روی دسکتاپ Windows 11 کاربر و ثبت صف مستقل 1.6.6 تأیید شود.

**دروازهٔ عبور:** بستهٔ تولیدی، integrity، install و upgrade در CI تأیید شد؛ مرحلهٔ ۵ تا پذیرش محلی Windows 11 به‌طور کامل بسته نمی‌شود.

### مرحلهٔ ۶ — پذیرش Windows 11 و دستگاه واقعی

- [ ] نصب روی رایانهٔ Windows 11 کاربر و صحت نمایش ابعاد/Properties تأیید شود.
- [ ] چاپ آزمایشی به File Port بررسی شود.
- [ ] آزمون فیزیکی HC-630 فقط با اجازهٔ صریح جداگانهٔ کاربر و پروتکل ایمنی انجام شود.
- [ ] نتیجهٔ سخت‌افزاری از CI و File Port جداگانه ثبت شود.

**دروازهٔ عبور:** رفتار واقعی دستگاه با فایل تست، ابعاد، مبدأ، offset، دایره، مربع و خطوط مورب تأیید شود.

## قراردادهای ثابت در کل مسیر

- رفتار چاپ FreeHand که قبلاً پذیرفته شده، baseline رفتاری است.
- X عرض رول و Y طول تغذیه است؛ Speed و Force غیرفعال می‌مانند.
- شروع Job نسبت به موقعیت واقعی فعلی head است؛ reset به `PA0,0` یا حرکت خودکار به machine zero مجاز نیست.
- COM9 و هر پورت/دستگاه واقعی در CI ممنوع است؛ تست فیزیکی بدون مجوز صریح انجام نمی‌شود.
- فایل‌ها و تنظیمات تاریخی تأییدشده حذف یا بازنویسی نمی‌شوند.
- هیچ commitی به `main` و هیچ merge یا release بدون مجوز صریح انجام نمی‌شود.

## ثبت پیشرفت

پس از هر مرحله، همین فایل با commit کوچک به‌روزرسانی می‌شود؛ فقط پس از عبور از دروازهٔ همان مرحله، چک‌باکس آن مرحله تیک خواهد خورد.
