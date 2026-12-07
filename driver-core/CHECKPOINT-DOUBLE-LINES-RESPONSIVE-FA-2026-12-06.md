# چک‌پوینت تشخیص دوباره‌رسم‌شدن خطوط و ریسپانسیو نبودن پنل‌ها — 2026-12-06

## مبنا
- مخزن: `ehsanahangar/hosaco`
- شاخه: `hc630-standalone-driver-v1`
- HEAD بررسی‌شده: `9a540df2a2319c540b497532195cff7afb1ee81d`
- نسخهٔ موفق CI مبنا: V1.3.1.4، Run #60، شناسهٔ `47635060567`، commit `e39d4dd8f65f67f227cbcd83100da48cc4b7c538`.
- این یادداشت فقط یافته‌های مربوط به دو ایراد گزارش‌شده را ثبت می‌کند؛ آزمون‌های موفق قبلی نباید بی‌دلیل تکرار شوند.

## 1) دوباره‌رسم‌شدن خطوط — یافته و محدودیت
- در `driver-core/src/HosacoProtocol.cpp`، `JobBuilder::moveTo` فرمان `PU` (حرکت با قلم بالا) و `lineTo` فرمان `PD` (شروع/ادامهٔ رسم با قلم پایین) را تولید می‌کند. رفتن از یک خط به خط بعدی با `PUx,y;PDx,y` رفتار طبیعی HP-GL است و به‌تنهایی دوباره‌کشی محسوب نمی‌شود.
- در `driver-core/src/XpsJobConverter.cpp`، هر Figure یک‌بار به JobBuilder تحویل می‌شود و نقاط آن به‌ترتیب تبدیل می‌شوند؛ در این مسیر دستور صریحی برای رسم دوبارهٔ یک Figure وجود ندارد.
- در `driver-core/windows-filter/HOSACOFilter.cpp`، هر عنصر مستقل `Path` و هر مجموعهٔ `Glyphs` به `allFigures` افزوده می‌شود. از یک Path واحد دو منبع هندسهٔ `Data` و `PathGeometry` هم‌زمان پذیرفته نمی‌شود؛ اما تشخیص/حذف هندسهٔ یکسان بین دو عنصر Path مستقل، بین Path و Glyphs، یا بین لایه‌های جداگانه انجام نمی‌شود.
- بنابراین فرضیهٔ اصلی برای دوباره‌کشی این است که برنامهٔ مبدأ هندسهٔ یکسان را در چند عنصر مستقل XPS تولید می‌کند و فیلتر هر دو را به‌درستی به‌عنوان دو ورودی جداگانه پردازش می‌کند. این فرضیه برای فایل کاربر هنوز اثبات نشده است.
- `XpsGeometry::appendUnique` فقط نقاط تکراریِ مجاور داخل یک Figure را حذف می‌کند؛ حذف خطوط تکراریِ غیرمجاور یا Figureهای یکسان در سطح صفحه انجام نمی‌شود.
- فایل‌های `Production-GDI-HPGL.prn` و `Production-XPS-PathGeometry.prn` در Evidence مربوط به CI، fixtureهای مصنوعی هستند و تکرار خطوط گزارش‌شدهٔ کاربر را بازتولید نمی‌کنند. در نمونهٔ GDI چهار ضلع مستطیل هرکدام یک‌بار و یک قطر مستقل ثبت شده است.
- قبل از هر deduplication نباید خطوط هم‌مکان را کورکورانه حذف کرد؛ ممکن است بعضی طرح‌ها عمداً چندبار روی یک مسیر عبور کنند. معیار اصلاح باید با فایل واقعی کاربر و regression test مشخص شود.

## 2) پنل‌های غیرریسپانسیو — علت قطعی
- رابط اصلی Control Center در `tools/HOSACO-ControlCenter/MainForm.cs` دارای `ResizeWizardLayout`، مدیریت `SizeChanged`، حالت compact و بازچینی/اسکرول برخی کنترل‌ها است. این آزمون‌ها مربوط به پنجرهٔ اصلی‌اند.
- صفحات Native Windows Printer Properties در `driver-core/windows-ui/HOSACOUI.rc` با ابعاد پایهٔ ثابت 600×370 و مختصات ثابت برای Paper/Quality، Layout و Advanced تعریف شده‌اند.
- در `HOSACOPageProc` برای این سه صفحه handler مربوط به `WM_SIZE` و تابع reflow متناظر وجود ندارد. صفحهٔ Device نیز template ثابت 520×360 دارد و reflow مستقل آن پیاده نشده است.
- فقط پنجرهٔ modal مربوط به Custom Media Size تابع `LayoutCustomMediaDialog`، پیام `WM_SIZE` و حداقل اندازهٔ 570×620 دارد. Run #60 تغییر عرض واقعی همین پنجره را اثبات کرده، نه responsiveness همهٔ صفحات native.
- نتیجه: ادعای ریسپانسیو بودن تمام پنل‌ها از شواهد CI پشتیبانی نمی‌شود. اصلاح لازم: reflow واقعی برای هر سه صفحهٔ Paper/Quality، Layout، Advanced و صفحهٔ Device، با توجه به عرض/ارتفاع client، DPI، زبان RTL/LTR، جلوگیری از هم‌پوشانی preview و کنترل‌ها، و در ابعاد کم استفاده از جابه‌جایی/scroll منطقی.

## ادامهٔ دقیق کار
1. از کاربر فایل خروجی همان Job که دوباره رسم شده دریافت شود (ترجیحاً HP-GL/PRN capture یا XPS ورودی). مسیرها و مختصات دقیق تکراری استخراج شوند و مشخص شود منشأ تکرار در ورودی است یا تبدیل.
2. یک regression fixture از همان فایل ساخته شود. سپس فقط هندسهٔ واقعاً یکسانِ ناخواسته با الگوریتمی که عبورهای عمدی را حفظ کند مدیریت شود؛ تا قبل از این مدرک، dedup عمومی اعمال نشود.
3. صفحات native در یک تغییر جداگانه responsive شوند. تست فقط روی صفحات تغییرکرده و اندازه‌های پنجره/DPI و هر دو زبان اجرا شود؛ موفقیت modal Custom Media Size جایگزین این تست نیست.
4. شناسهٔ Driver و مسیر چاپ تأییدشده تغییر نکند. تغییر UI نباید بی‌دلیل تست‌های سخت‌افزاری یا ماتریس‌های قبلاً پذیرفته‌شده را تکرار کند.


## پیشرفت پیاده‌سازی و آزمون‌ها — 2026-12-06

### پنل‌های Native Windows — اصلاح‌شده و آزمون واقعی PASS
- `driver-core/windows-ui/HOSACOUI.cpp`: توابع `LayoutHOSACOPropertyPage` و `LayoutHOSACODevicePage` اضافه شدند؛ جابه‌جایی/تغییر اندازهٔ کنترل‌های Paper/Quality، Layout، Advanced و Device بر اساس ClientRect، DPI و رویدادهای `WM_SIZE` و `WM_DPICHANGED` انجام می‌شود.
- `driver-core/windows-ui/resource.h` و `HOSACOUI.rc`: برای متن توضیحی Copies در صفحهٔ Advanced شناسهٔ پایدار `IDC_COPIES_NOTE` تعریف و متصل شد.
- `tools/HOSACO-ControlCenter/Verify-PrinterProperties.ps1`: آزمون واقعی HWND اضافه شد. اندازهٔ پنجرهٔ فرزند هر صفحه موقتاً افزایش، حرکت/افزایش عرض کنترل شاخص بررسی و ابعاد اصلی دقیقاً restore می‌شوند.
- Windows workflow Run #66، شناسهٔ `47646819333`، commit `746fa1adeda379c1212a45decc4c49a56cffc954`: **SUCCESS**.
- اعداد ثبت‌شده در آزمون: Device گروه Queue برابر +60px؛ Paper/Quality پیش‌نمایش +116px در X؛ Layout پیش‌نمایش +116px در X؛ Advanced گروه اصلی +120px عرض. در هر چهار مورد کنترل داخل صفحه ماند و restore دقیق موفق بود.
- Screenshotهای واقعی صفحات در artifact شواهد Run #66 ثبت شدند. این آزمون، تغییر اندازهٔ واقعی صفحات Native را ثابت می‌کند، نه فقط تغییر اندازهٔ پنجرهٔ Custom Media Size.

### خطوط تکراری — اصلاح محدود به قطعه‌خط واقعاً یکسان
- `driver-core/src/XpsJobConverter.cpp`: پس از transform، clipping و mirror، قطعه‌خط‌ها به مختصات صحیح دستگاه HC-630 کوانتیزه و با کلید بدون جهت مقایسه می‌شوند. اگر قطعه‌خطی قبلاً با همان دو مختصات فیزیکی صادر شده باشد، تکرار دقیق آن حذف می‌شود؛ قطعه‌های نزدیک/نیمه‌هم‌پوشان حذف نمی‌شوند.
- هنگام حذف قطعهٔ تکراری، مسیر به runهای جدا تقسیم می‌شود تا دو مسیر مستقل با اتصال ناخواسته به هم پیوند نخورند.
- `driver-core/tests/XpsGeometryTests.cpp`: دو regression test افزوده شد: تکرار همان قطعه در جهت معکوس فقط یک‌بار رسم شود؛ و حذف لبهٔ مشترک بدون اتصال ناخواستهٔ دو مسیر انجام شود.
- Windows core run با شناسهٔ `47647256984` روی commit `575ad9a8e5a64508ceb6f80e4f7d69d18e653286`: Build و CTest **SUCCESS**؛ هر سه آزمون (ProtocolTests، XpsGeometryTests و مورد سوم پیکربندی) PASS، صفر شکست.
- Windows full-driver validation برای commit `a1978988f9d73b2f36092cd8407939603bcef182` با run `47647252603` شروع شده است. در زمان این ثبت، job کامل driver هنوز در مرحلهٔ Restore WDK/SDK قرار داشت؛ build/registration/print-file-capture کامل هنوز PASS تلقی نمی‌شود.

### محدودیت و معیار انتشار
- CI از Local File Port استفاده می‌کند و پلاتر واقعی/COM را حرکت نمی‌دهد؛ بنابراین نتیجه، تأیید چاپ فیزیکی روی HC-630 نیست.
- فایل واقعی XPS/PRN همان Job کاربر برای بازتولید اختصاصیِ دوباره‌کشی هنوز در اختیار پروژه نیست. حذف دقیق duplicate segments اکنون با fixture واحد اثبات شده، اما اثبات رفع همان فایل خاص کاربر نیازمند آزمون روی همان سند/خروجی است.
- تا پایان full-driver validation، بررسی artifact خروجی و تطبیق نسخه/هش فایل‌ها، این تغییرات را release نهایی قابل نصب تلقی نکن. موفقیت Run #66 فقط gate رابط Native است و موفقیت CTest فقط gate هستهٔ تبدیل هندسه است.


## نتیجهٔ نهایی اصلاح رابط و تست واقعی Path تکراری — 2026-12-06

### Control Center و صفحات Native — PASS
- آخرین تغییر Material & Size در `tools/HOSACO-ControlCenter/MainForm.cs`: سه اقدام Save Control Center defaults، FreeHand preview guide و Advanced HOSACO Preferences به Footer ثابت `mediaActionsRow` منتقل شدند؛ پنل ورودی‌ها جداگانه اسکرول می‌شود. Footer روی هر اندازهٔ صفحه در پایین group باقی می‌ماند.
- آزمون compact 820×640 اکنون Footer را در هر دو زبان انگلیسی و فارسی، بدون هم‌پوشانی با viewport اسکرول و با هر سه دکمهٔ داخل قاب assert می‌کند.
- Windows UI run #71، شناسهٔ `47648289186`، commit `599600acfe39522dc5d86bc02f626d299318a963`: **SUCCESS**. 16 screenshot واقعی (6 صفحه × 2 زبان + Overview/Material compact × 2 زبان)، آزمون واقعی Printer Properties، Custom Media Size، resize چهار صفحه و upgrade/hash/install validation پاس شدند.
- تصاویر تأییدی: `en-material-size-compact.png` و `fa-material-size-compact.png` در آرشیو `HOSACO-ControlCenter-Screenshots.zip`؛ هر سه دکمه در 820×640 قابل مشاهده‌اند. Footer در دو زبان واقعاً به پایین صفحه Dock شده است.
- اندازه‌گیری Native HWND در UI run #71: Device صفحهٔ 910×675 به 1030×735 resize شد و Group/Probe مقدار +60px تغییر کرد؛ Paper/Quality و Layout از 1050×694 به 1170×754 resize شدند و Preview هر کدام +116px در X حرکت کرد؛ Advanced با همان ابعاد، گروه اصلی +120px عریض شد. در هر چهار مورد کنترل داخل صفحه ماند و exact restore موفق بود.
- Normal installer update و forced ERROR_INVALID_NAME fallback هر دو ExitCode=0 داشتند؛ نصب فایل‌های driver/UI SHA-256 را verify کرد و صف/پورت قبلی را حفظ کرد.

### بستهٔ candidate ساخته‌شده توسط Windows UI run #71
- Artifact نصب‌کننده: `15986384272`؛ نام artifact: `HOSACO-HC630-V1.3.1.4-Clean-Installer`؛ GitHub artifact digest: `sha256:c111ea881ea74d164e923adff6b9ebafdcadac5a5edcb307f7b6a3d953e73226`.
- Customer ZIP داخل artifact دقیقاً 9 فایل دارد؛ ZIP integrity PASS.
- نام: `HOSACO-HC630-V1.3.1.4-Windows-x64.zip`؛ اندازهٔ 68,541,296 bytes؛ SHA-256: `de46e9503f187b2173b7b72772b0394182cb31a6e579469a8277b27bd8275718`.
- INF: `DriverVer=12/06/2026,1.3.1.4`. Setup.exe: 162,936,614 bytes. فایل OEM UI با نام محتوامحور `HOSACOUI-V131-75A7228BC173D490.dll` و HOSACOFilter باینری جدید در پکیج وجود دارند.
- این candidate تست نصب/ارتقا، hash، صفحات Native و UI compact را پاس کرده؛ اما به دلیل شکست مستقل GDI gate در full driver validation نباید بدون ذکر این محدودیت به عنوان Release نهایی کاملاً تأییدشده معرفی شود.

### دوباره‌رسم‌شدن خطوط — PASS در مسیر واقعی XPSDrv
- `driver-core/src/XpsJobConverter.cpp`: dedup قطعه‌خط exact پس از تبدیل به مختصات صحیح دستگاه، دوطرفه/undirected است؛ فقط قطعه‌های کاملاً یکسان حذف و مسیر در نقاط حذف‌شده split می‌شود.
- `driver-core/tests/XpsGeometryTests.cpp`: تست‌های exact reverse duplicate، shared-edge بدون اتصال route و حفظ دو خط فیزیکی متفاوت با فاصلهٔ 1 واحد دستگاه افزوده شدند.
- `driver-core/tests/XpsPipelineSmoke/Program.cs`: CLI `--duplicate-lines-smoke` یک XPS واقعی از دو Path مستقل با دادهٔ یکسان می‌سازد، از طریق صف XPSDrv/File Port چاپ می‌کند و PDL نهایی را می‌سنجد.
- `.github/workflows/build-windows.yml`: این fixture را در صف capture واقعی V3 XPSDrv اجرا می‌کند و PDL را به صورت `XPS-Duplicate-Lines.pdl` به Evidence می‌افزاید.
- Full driver run #410، شناسهٔ `47648529673`، commit `5fd78e6261fe3db5258853430561c4ace692d73d`: در `queue-smoke-test.txt`، **V3 XPSDrv WPF/XPS pipeline: PASS** و **V3 XPSDrv duplicate XPS Path line regression: PASS** ثبت شدند. Artifact ID `15987546554`.
- PDL واقعی fixture با اندازهٔ 42 بایت در `HOSACO-V3-XPSDrv-PDL-Capture/XPS-Duplicate-Lines.pdl` ثبت شد و دقیقاً یک occurrence از `;​PD` (فرمان pen-down) دارد؛ بنابراین دو Path مستقل یکسان در مسیر واقعی فیلتر فقط یک‌بار به plotter فرستاده شدند.
- Windows core run #410، CMake/Build/CTest و package test موفق شد. تست‌ها شامل حفظ خطوط نزدیک ولی متفاوت نیز هستند.

### Gate مستقل GDI که همچنان باز است
- همان full driver run #410 در سطح کلی **FAIL** است چون `V3 XPSDrv Win32 GDI pipeline: FAIL` و `V3 XPSDrv GDI control (HC-630 CUSTOMSIZE / Unidrv): FAIL` هستند؛ WPF/XPS و duplicate Path regression موفق‌اند.
- GDI A/B evidence نشان داد دو variant بدون OEM UI، PDL برداری معتبر برای media پیش‌فرض و CUSTOM300x400 تولید کردند (OEMOFF: 103/96 bytes؛ LEGACY-OEMOFF: 103/97 bytes)، اما کنترل empty GDI StartDoc/CUSTOMSIZE در خود فیلتر با fatal pipeline error `0x80076A06` شکست خورد؛ OEM-ON diagnostic نیز به علت ثبت نشدن HOSACOUI.dll به‌عنوان DependentFile کامل نشد.
- به‌علت این GDI gate، مرحلهٔ کلی standalone installer/file-capture چاپ در full driver workflow skipped شد. بنابراین این run، تست واقعی XPS duplicate path را پاس کرده اما کل GDI/driver matrix را پاس نکرده است.
- CI روی Local File Port اجرا شده و هیچ COM یا پلاتر واقعی را حرکت نمی‌دهد؛ پذیرش فیزیکی روی HC-630 از این run نتیجه‌گیری نمی‌شود.

### وضعیت تحویل
- تغییرات رابط و حذف exact duplicate segments در سورس branch ثبت شده‌اند. Customer ZIP V1.3.1.4 candidate ساخته و normal/forced installer-upgrade tests را پاس کرده است.
- برای انتشار بدون قید، GDI/CUSTOMSIZE pipeline regression باید جداگانه رفع شود. نباید شکست GDI را با PASS شدن XPS duplicate test پنهان کرد و نباید نسخهٔ candidate را به عنوان چاپ فیزیکیِ تأییدشده معرفی کرد.


## ممیزی تکمیلی RTL، مبدأ فعلی هد و GDI — 2026-12-06

### قرارداد مبدأ چاپ — در سورس تأیید شد
- در `driver-core/src/XpsJobConverter.hpp`، مقدار پیش‌فرض `originMode` برابر `CurrentHeadRelative` است.
- در `XpsJobConverter.cpp::buildPageJob`، در حالت عادی و بدون چرخش، X سند به X عرض رول و Y سند به Y طول/Feed تبدیل می‌شود؛ مبدأ مختصات صفحه برابر `margin + offsetX/Y` است. حالت جای‌گذاری 0 از لبهٔ شروع، حالت 1 وسط‌چین، و حالت 2 Fit است. چرخش 90 درجه به‌طور صریح تبدیل هندسی X/Y را عوض می‌کند.
- در `HosacoProtocol.cpp::JobBuilder::begin`، حالت `CurrentHeadRelative` با `PR` و `PU` آغاز می‌شود؛ نه `IN` می‌فرستد و نه `PA0,0`. در پایان نیز `PU;!PG;` دارد و هد را به صفر مطلق برنمی‌گرداند.
- بنابراین در قرارداد فعلی، محل توقف واقعی هد در لحظهٔ شروع Job مبدأ نسبی همان Job است. هر نقطهٔ نخست صفحه، Offset، حاشیه یا محل قرارگیری سند از همان نقطه به‌صورت جابه‌جایی نسبی اعمال می‌شود. این رفتار با تست‌های Protocol و بررسی PDL سازگار است.
- محدودیت: CI از Local File Port استفاده می‌کند و موقعیت فیزیکی هد را نمی‌خواند؛ تأیید حرکت مکانیکی روی HC-630 نیازمند آزمون روی خود دستگاه است. بدون فایل PRN/XPS واقعی مشتری، نمی‌توان منشأ دقیق جهت عمودی متن را قطعی دانست.

### متن فارسی و RTL — یافتهٔ کد
- در `XpsGlyphRenderer.cpp::buildXpsGlyphRun`، اگر `BidiLevel` فرد (RTL) باشد، نبود `Indices` صریح خطای `ERROR_NOT_SUPPORTED` می‌دهد. در صورت وجود Indices، آرایهٔ گلیف با `isRightToLeft=true` به `IDWriteFontFace::GetGlyphRunOutline` داده می‌شود.
- مسیر فعلی، موتور کامل OpenType/Arabic shaping مستقل ندارد؛ شکل‌دهی باید پیش‌تر توسط برنامهٔ مبدأ/XPS producer انجام و شناسه‌ها و نگاشت گلیف در `Indices` ورودی XPS ثبت شده باشد. متن‌هایی که برنامهٔ مبدأ به Path/outline تبدیل کرده باشد از renderer متن عبور نمی‌کنند.
- `IsSideways=true` در parser فعلی پشتیبانی نمی‌شود و به‌جای تبدیل بی‌صدا به متن عمودی باید به‌عنوان ورودی پشتیبانی‌نشده رد شود.
- commit `deda13761290e437a1e031a444d37cecc87bf15f` در `XpsPipelineSmoke/Program.cs` آزمون جدید `--persian-rtl-smoke` را اضافه کرد: WPF یک TextBlock واقعی `fa-IR` با عبارت «سلام دنیا» تولید می‌کند؛ XPS باید BidiLevel فرد و Indices صریح داشته باشد، و PDL نهایی باید از نظر گسترهٔ مختصات افقی باشد (X span بیش از 1.25 برابر Y span).
- commit `e0187e43988f4ca979b03b0d1968b0f443a1e0e9` مرحلهٔ اجرای این آزمون را به workflow نصب‌کننده و Local File Port افزوده و فایل‌های `XPS-Persian-RTL.fixture.xps` و `XPS-Persian-RTL.pdl` را به Evidence می‌سپارد. این commit صرفاً تغییر workflow است و هنوز اجرای CI روی آن در این چک‌پوینت ثبت نشده است.

### PrintTicket / GDI — تشخیص بازتر شده، اصلاح تولیدی هنوز انجام نشده
- در آخرین Windows run قبلی #446، مسیر V3 XPS و رگرسیون حذف Path تکراری PASS بودند، اما Win32 GDI pipeline و V3 Unidrv CUSTOMSIZE fail شدند. V4 queue registration نیز جداگانه با `AddPrinterW 1003 / 0x800703eb` شکست خورد؛ آن را نباید با کارکرد صف اصلی V3 یکی دانست.
- A/B قبلی روی clone ایزولهٔ V3 نشان داد با حفظ OEM UI و DEVMODE ولی منع QueryInterface برای `IPrintOemPrintTicketProvider`، دو GDI vector probe با PDL 70 بایتی PASS می‌شوند. این فقط نشانگر دخالت احتمالی provider است و راه‌حل قابل‌انتشار نیست؛ خاموش‌کردن provider می‌تواند انتقال تنظیمات PrintTicket را از بین ببرد.
- commit `223611066f478bb8ed21671e347629519bb2e62f` اسکریپت تشخیصی را به A/B جفت‌شدهٔ `PT-IID-ON` و `PT-IID-OFF` تغییر داد و لاگ runtime هر دو را همراه شمارش callbackهای provider ذخیره می‌کند. فقط package clone تشخیصی استفاده می‌شود؛ INF/GPD/DLL صف اصلی و سخت‌افزار تغییر نمی‌کنند.
- Windows validation runs `47682920680` و `47683078260` و UI validation run `47683078265` در زمان ثبت این چک‌پوینت هنوز تکمیل نشده بودند؛ هیچ نتیجهٔ نهایی برای A/B جدید یا اجرای RTL از آن‌ها فرض نشود.

### وضعیت بسته و قانون انتشار
- UI validation run #86 (`47662803334`) موفق و candidate نصب‌کنندهٔ V1.3.1.4 در artifact `15993682278` ساخته شده است؛ این فقط PASS نصب/ارتقا، hash و UI است، نه تأیید کامل چاپ.
- Windows driver validation run #446 (`47662803294`) همچنان FAIL است. تا رفع/توضیح GDI gate، بررسی خروجی آزمون RTL، و پذیرش سخت‌افزاری روی دستگاه، V1.3.1.4 نباید Release نهاییِ کاملاً تأییدشده اعلام شود.
- آزمون‌های موفق XPS، dedup خطوط و UI قبلی باید حفظ شوند و در اصلاح بعدی دوباره بی‌دلیل تکرار نشوند؛ فقط آزمون‌هایی که کد/مسیرشان تغییر کرده است اجرا شوند.

### گام بعدی ثبت‌شده
1. اجرای Windows workflow روی commitی که هر سه تغییر اسکریپت A/B، آزمون Persian RTL و مرحلهٔ workflow را در خود دارد.
2. بررسی callbackهای دقیق PrintTicket در لاگ `PT-IID-ON` و تطبیق با لاگ `PT-IID-OFF`؛ سپس اصلاح فقط callback اثبات‌شده، نه خاموش‌کردن کلی provider.
3. بررسی فایل XPS و PDL آزمون فارسی؛ اگر XPS شکل‌دهی‌شدهٔ صحیح دارد ولی PDL عمودی است، اصلاح مسیر renderer/تبدیل. اگر XPS خودش Bidi/Indices صحیح ندارد، منشأ مشکل در تولید XPS برنامهٔ مبدأ است و باید از همان برنامه نمونهٔ واقعی گرفت.
4. آزمون نهایی با موقعیت هد معلوم روی HC-630 و Local File Port جداگانه گزارش شوند؛ نتیجهٔ CI جایگزین حرکت فیزیکی نیست.


## ثبت اصلاح PrintTicket و trigger آزمون کامل — 2026-12-06، 18:15 UTC

### علت اصلی محتمل GDI — قرارداد Namespace در PrintTicket
- A/B جفت‌شده از run `47682920680` و artifact `16001158505`:
  - `PT-IID-ON`: هر چهار GDI probe شکست خورد.
  - `PT-IID-OFF`: با همان OEM UI/DEVMODE و فقط منع QueryInterface برای `IPrintOemPrintTicketProvider`، هر چهار probe موفق شد.
  - در حالت ON، callbackهای `GetSupportedVersions`, `BindPrinter`, `PublishPrintTicketHelperInterface`, `QueryDeviceDefaultNamespace`, `ConvertDevModeToPrintTicket` اجرا می‌شوند. سه callback تبدیل PrintTicket به DEVMODE، قابلیت‌ها و اعتبارسنجی در این GDI run اجرا نشدند.
- در کد قدیمی، `SetPrivateTicketFeature` خودش `xmlns:h` تعریف می‌کرد و prefix ثابت `h` را به‌کار می‌برد؛ درحالی‌که قرارداد `QueryDeviceDefaultNamespace` اقتضا می‌کند namespace/prefix را core driver اضافه کند و provider همان binding موجود را استفاده کند. تابع `CreateElement` هم عناصر دارای QName را بدون namespace URI به MSXML DOM اضافه می‌کرد.
- نتیجهٔ A/B دخالت provider را ثابت می‌کند، نه اینکه صرفاً این دو اشکال علت انحصاری باشند. تغییر جدید باید با HRESULTها و A/B بعدی تأیید شود.

### اصلاح ثبت‌شده در سورس
- commit `e0c541ddc3ba9cc2859afaff2325f6bf486c2cdf`، فایل `driver-core/windows-ui/HOSACOUI.cpp`:
  - حذف تعریف دستی `xmlns:h` و شناسهٔ ثابت `h:HC630Settings`.
  - خواندن prefix موجود از namespace declaration روی Root سند PrintTicket.
  - ساخت element و attribute با namespace URI از طریق `createNode(NODE_ELEMENT/NODE_ATTRIBUTE,...)`.
  - استفاده از prefix واقعی PSK و private namespace در خواندن/نوشتن PageMediaSize و private feature.
  - trace مجزای HRESULT برای `SetPrivateTicketFeature` و `SetPageMediaSizeTicket`.
- این اصلاح در شاخه ثبت شده اما در زمان ثبت این checkpoint هنوز build/PrintTicket A/B پس از اصلاح کامل نشده است. غیرفعال‌کردن provider راه‌حل تولیدی محسوب نمی‌شود.

### اصلاح آزمون RTL
- `Program.cs`، CLI جدید `--persian-rtl-smoke` با TextBlock واقعی WPF و متن «سلام دنیا»، fa-IR و FlowDirection RTL ایجاد شده است.
- آزمون XPS قبل از چاپ وجود Glyphs با BidiLevel فرد، Indices صریح و IsSideways=false را الزام می‌کند؛ PDL خروجی هم باید مختصات افقی داشته باشد.
- اجرای اولیه در commitهای `deda137` و `1f7c331` به علت ابهام سه نوع WPF در C# build شکست خورد. commit `6c94358b74e2f3f43477b37a3cb0ebfeab7f9b47` نوع‌های FontFamily، FlowDirection و Brushes را کاملاً qualify کرد.
- UI workflow برای commit `6c94358` موفق شد، اما چون workflow نسخه‌دار UI از V3 filter baseline استفاده می‌کند و مرحلهٔ smoke قدیمی RTL را اجرا نمی‌کند، این success را PASS آزمون RTL یا فیلتر جدید تلقی نکن.
- مرحلهٔ RTL در `.github/workflows/build-windows.yml` به full V3 installer/file-port test اضافه شده است؛ این workflow باید روی آخرین commit با trigger مستقل اجرا شود.

### نکتهٔ مهم در triggerهای CI
- `.github/workflows/build-windows.yml` عمداً مسیر `driver-core/windows-ui/**` و فایل‌های Control Center را از trigger خودکار مستثنا می‌کند تا matrix قدیمی GDI برای تغییر UI-only بی‌جهت تکرار نشود.
- `build-controlcenter-v131.yml` روی تغییرات `driver-core/windows-ui/**` و `XpsPipelineSmoke/**` اجرا می‌شود؛ اسکریپت آن DLL native را از سورس build می‌کند، بسته را روی صف upgrade می‌کند و GDI/XPS legacy-upgrade smoke را می‌سنجد، اما این کافی نیست تا full V3 driver/GDI matrix تأیید شود.
- بنابراین تغییر checkpoint حاضر، چون مسیرش در paths-ignore نیست، عمداً full driver validation را برای اصلاح PrintTicket و RTL فعال می‌کند.

### آخرین نتیجهٔ قابل اتکا در این لحظه
- UI workflow روی commit `6c94358`: run `47683477436`، SUCCESS.
- Windows x64 روی commitهای قبل از namespace fix، درایور کامل را PASS نکرده است؛ به‌خصوص نتیجهٔ run `47683477434` روی `6c94358` را نباید برای اصلاح جدید استفاده کرد.
- UI workflow برای commit `e0c541d`: run `47684013207` در زمان این ثبت In Progress است.
- commit `e0c541d` تغییر C++ را در trigger build-windows مستثنا می‌کند، پس full driver workflow باید با همین checkpoint push فعال شود.
- هیچ‌یک از اجرای CI با Local File Port موقعیت فیزیکی هد را تأیید نمی‌کند؛ حرکت مکانیکی و محل واقعی مبدأ فقط با تست کنترل‌شده روی HC-630 تأیید می‌شود.

### گام بعدی
1. اجرای full Windows x64 workflow روی commitی که این checkpoint را هم دارد؛ build native OEM UI، XPS/GDI pipeline، A/B PrintTicket و Persian RTL fixture.
2. از گزارش PT-IID-ON، HRESULT هر دو مرحلهٔ namespace-aware را بخوان؛ اگر یکی fail است، همان مرحله اصلاح شود، نه اینکه provider خاموش شود.
3. از artifactها XPS/PDL فارسی، GDI-AB-report و OEMUI-runtime logs استخراج شوند.
4. فقط پس از PASS شدن GDI و RTL، بستهٔ V1.3.1.4 را برای آزمون کنترل‌شدهٔ سخت‌افزاری ارائه کن؛ در حال حاضر Release نهایی تأییدشده نیست.


### اصلاح verifier پس از CI و trigger تکرار آزمون کامل — 2026-12-06، 18:17 UTC
- اجرای UI روی commit `e0c541d`، run `47684013207`، native DLL را با موفقیت کامپایل کرد؛ اما `HosacoVerifyPlugin()` شکست خورد. این مرحله قبل از نصب/چاپ واقعی رخ داد.
- علت مشخص در خود verifier پیدا شد: fixture داخلی PrintTicket فقط namespaceهای psf/psk/xsi/xsd را تعریف می‌کرد و namespace خصوصی را نداشت؛ پس اصلاح جدیدی که به‌درستی prefix اختصاصی core driver را الزامی کرده بود، در verifier قدیمی خطا می‌گرفت.
- commit `0e45c155538e2610bd02f0054804da4ba30c5879`:
  - verifier اکنون `QueryDeviceDefaultNamespace` را صدا می‌زند و URI را دریافت می‌کند.
  - `BindPrinter` را اجرا و `OEMPT_NOSNAPSHOT`، شمار namespace و برابری URI را assert می‌کند.
  - سپس fixture را با prefix متعلق به core driver با نام متفاوت `corePrivate` می‌سازد تا هرگونه hardcode به `h` را کشف کند.
  - memory مربوط به BSTR/namespace array آزاد می‌شود.
- این تغییر هنوز باید روی Windows به‌صورت build و native verifier اجرا شود. پس از آن باید GDI A/B و full XPS/RTL smoke نیز پاس شوند؛ نتیجهٔ verifier به‌تنهایی کافی نیست.
- آخرین checkpoint commit پیش از verifier update: `72f1400758f01defac8680635e9297986edd02ce`. نتیجهٔ full Windows run `47684271216` روی آن در صف بود؛ این run شامل verifier قدیمی است و نباید برای پذیرش اصلاح جدید استفاده شود.
