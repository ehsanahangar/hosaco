# چک‌لیست اجرایی و تایملاین HOSACO HC-630

آخرین به‌روزرسانی: ۲۲ دسامبر ۲۰۲۶  
مخزن: `ehsanahangar/hosaco`  
شاخهٔ کاری فعلی: `hc630-standalone-driver-v1`  
آخرین commit کد/آزمون Preview واقعی: `7f0f3f19ea066f2f5b57c920f33addbdcd1aa6f1`  
آخرین commit اصلاح خواندن پایدار GDI Capture: `b84ea8ef5e75960a52de6da2b458adc1c76017f8`  
آخرین commit آزمون پورت مشترک: `c2140193b7422db98e7572c95e3833b397d9155e`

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

<badge color="success">دروازهٔ CI تکمیل شد — Run #851</badge>

- [x] زنجیرهٔ Properties → DEVMODE → PrintTicket → XPS/GDI → Filter → PDL ردیابی شد.
- [x] X=عرض رول و Y=طول تغذیه مستقل‌اند؛ طول‌های بیش از محدودهٔ SHORT با فرم نام‌دار versioned منتقل می‌شوند.
- [x] round-trip واقعی Windows برای 63×100 و 123×4567 mm موفق شد؛ PrintCapabilities و اعتبارسنجی DEVMODE سقف‌های مجاز 630×4980 mm را اعلام/اعمال می‌کنند.
- [ ] round-trip دقیقِ خودِ 630×4980 mm از DEVMODE به Job PrintTicket و مختصات نهایی PDL هنوز جداگانه اجرا و اثبات نشده است.
- [x] overlay سطح Document/Page اتمیک شد؛ ticket ناقص نمی‌تواند بخشی از تنظیمات Job را تغییر دهد. تست معتبر/نامعتبر در CTest اجرا شد.
- [x] Job PrintTicket واقعی از MergeAndValidate و WPF/XPS به فیلتر بومی و Local File Port رفت؛ Offset (5,7) mm دقیقاً به `PU200,280;PD800,0;` تبدیل شد.
- [x] GDI بومی در صف WinPrint/NT EMF 1.008 نیز Offset (5,7) mm را از private DEVMODE و Job PrintTicket به PDL رساند؛ فایل `PT-IID-ON-GDI-Offset-X5-Y7.prn` دقیقاً `PU1216,1296;PD1016,0;` داشت.
- [ ] پذیرش همان تنظیمات در نصب واقعی Windows 11 کاربر هنوز باقی است و به مرحلهٔ پذیرش نهایی منتقل می‌شود.

**دروازهٔ عبور:** round-trip ابعاد و Offset در XPS و GDI/EMF با assert عددی. **دروازهٔ CI عبور شد.**

### مرحلهٔ ۲ — اصلاح مستقل هندسه و Clip

<badge color="success">دروازهٔ CI تکمیل شد — Run #851</badge>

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

<badge color="warning">Preview امنِ Job واقعی پیاده‌سازی شد؛ CI و پذیرش Windows 11 در حال بررسی</badge>

- [x] `PdlPreviewCanvas.cpp` فقط مرز رسانه و printable area را شماتیک نشان می‌دهد؛ به‌عنوان artwork preview معرفی نمی‌شود.
- [x] Control Center فایل واقعی PLT/HPGL/PRN را decode و مسیرهای Pen-up/Pen-down را ترسیم می‌کند.
- [x] صف امن FreeHand در Control Center اضافه شد: با ابزار موجود `Capture-Tools/New-FreeHandCaptureQueue.ps1` یک صف موقت `WinPrint / NT EMF 1.008` و Local File Port ساخته می‌شود.
- [x] session صف در `%LocalAppData%\HOSACO\HC-630\PreviewCaptures` نگهداری و پس از بازکردن دوبارهٔ Control Center بازیابی می‌شود.
- [x] دکمهٔ Refresh، Job چاپ‌شده را از spooler بررسی می‌کند و همان PRN تولیدشده توسط درایور را به decoder فعلی می‌دهد؛ Cleanup صف/پورت را حذف می‌کند ولی PRN و SPL/SHD را نگه می‌دارد.
- [x] وضعیت UI به‌صراحت می‌گوید این پیش‌نمایش خروجی واقعیِ Job ارسال‌شده به صف فایل‌محور است؛ سند بازِ ارسال‌نشدهٔ CAD را نشان نمی‌دهد.
- [x] اعتبارسنجی Session فقط صف HOSACO V3 با WinPrint/NT EMF و فایل `.PRN` داخل پوشهٔ همان Session را می‌پذیرد؛ نام/مسیر پورت باید با فایل خروجی یکی باشد.
- [x] پاک‌سازی در Control Center دیگر حذف پورت Busy را موفق اعلام نمی‌کند و Session را حفظ می‌کند؛ CI روی Runner دورریختنی گزینهٔ جداگانهٔ `-AllowBusyPortRetention` دارد. حذف اجباری پورت ممنوع است.
- [x] Run #855 روی commit `53addad3`: build/upgrade Control Center، بسته‌بندی `Capture-Tools`، اجرای Setup/Check/Cleanup صف WinPrint/NT EMF 1.008، تولید PDL مصنوعی GDI و حفظ فایل خام SPL برای صف FreeHand-compatible و Illustrator-compatible موفق شد؛ خود برنامه‌های FreeHand/Illustrator در Runner اجرا نشدند.
- [x] ابزار GDI A/B در commit `b84ea8ef` خواندن Capture را با اشتراک فایل، retry محدود، تشخیص تغییر اندازه و هشِ بایت‌های پایدار انجام می‌دهد؛ فایل‌های vector capture در Run #861 واقعاً ۳۳۴۰ بایت و قابل‌خواندن بودند. شکست همان Run ناشی از آن شد که تابع مشترک `Invoke-AbProbe` فایل صفر‌بایتیِ placeholder یک probe کنترلیِ بدون چاپ (`GDI-Empty-CUSTOM300X400`) را نیز مانند PDL اجباری می‌خواند. commit `62892dc1` capture غیرتهی را فقط برای probeهای واقعی Vector/Offset اجباری کرد؛ probe کنترلی دیگر خروجی صفر‌بایتی را به‌عنوان PDL تفسیر نمی‌کند. اجرای مجدد CI هنوز لازم است.
- [x] آزمون پورت مشترک در Run #859 (صف دوم روی همان Local Port، رد RemovePort/Cleanup و حفظ Session) موفق شد؛ لاگ صریح PASS ثبت کرد و cleanup یا پورت آزادشده را حذف کرد یا Busy بودن آن را بدون حذف اجباری به‌درستی به تعویق انداخت.
- [x] اجرای اولیهٔ اعتبارسنجی مستقیم PDL در Run #860 به مرحلهٔ build و capture صف رسید، اما دروازهٔ job شکست خورد: فرمان با کد خروج موفق بازگشت ولی فایل گزارش `plot-preview-file-verification.txt` در مسیر مورد انتظار ایجاد نشد. علت به وابستگی فرمان به چرخهٔ شروع فرم WinForms محدود شد؛ commit `1c853098` در `Program.Main` این حالت را پیش از راه‌اندازی UI به مسیر مستقل CLI هدایت کرد. نتیجهٔ اجرای نسخهٔ اصلاح‌شده هنوز منتظر CI است.
- [ ] چاپ واقعی از خود FreeHand/HyCAD روی Windows 11 کاربر به صف امن و تطبیق preview با ابعاد واقعی Job باقی است؛ CI فقط GDI مصنوعی را به صف‌های سازگار فرستاده و خود برنامه‌های CAD را اجرا نمی‌کند.
- [ ] آخرین نتایج را نباید با موفقیت کلی Preview/GDI اشتباه گرفت: Run #859 کامل PASS شد، اما Run #860 در کنترل گزارش Preview و Run #861 در کنترل capture کنترلی شکست خوردند؛ اصلاحات `1c853098` و `62892dc1` برای تکرار در CI ثبت شدند.
- [ ] Preview فایل PDL هنوز از X/Y مرجع فعلی Control Center برای قاب صفحه استفاده می‌کند؛ MediaWidth/Length و Offset واقعی Job از PrintTicket/SPL به مدل Preview منتقل نشده و باید به‌صورت مستقل متصل/تأیید شود.
- [ ] پس از تأیید Job واقعی، Preview باید با PDL همان Job و مختصات Offset/Clip مقایسه شود.

**دروازهٔ عبور:** preview از PDL واقعی همان Job تغذیه شود؛ حد و مرز Preview شماتیک/فایل capture/سند CAD روشن و بدون ادعای نادرست بماند. **پیاده‌سازی اولیه انجام شد؛ CI و پذیرش واقعی هنوز باز است.**

### مرحلهٔ ۵ — نسخه و Installer

- [ ] فقط پس از عبور مراحل ۰ تا ۴، version/build identity جدید تعیین شود.
- [ ] Driver و Control Center از یک commit و version واحد ساخته شوند.
- [ ] نصب تمیز، ارتقا، حذف/نصب مجدد، ثبت صف و Local File Port روی Windows 11 آزمایش شود.
- [ ] SHA-256 بسته و artifactهای متناظر در گزارش ثبت شوند.
- [ ] هیچ installer قبلی به‌عنوان نسخهٔ اصلاح‌شده معرفی نشود مگر تست‌های پذیرش همان نسخه پاس شده باشند.

**دروازهٔ عبور:** installer بازتولیدپذیر با SHA مشخص، نصب/ارتقای موفق و smoke test کامل.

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
