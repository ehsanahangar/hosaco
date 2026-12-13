# چک‌پوینت تکمیلی — اصلاح ثبت کلاس پیش‌نمایش بومی در OEM UI — 2026-12-10

**HEAD فعلی هنگام ثبت:** `10b6caae083525e9cd7bd119b2b1924dbc8ba447`  
**شاخه:** `hc630-standalone-driver-v1`

## نتیجهٔ قطعی آزمون ۲×۲ در Run #402
- OEM UI خاموش + هندسهٔ فعلی: هر دو آزمون برداری پیش‌فرض و 300×400 موفق؛ HP-GL معتبر تولید شد.
- OEM UI خاموش + هندسهٔ قدیمی CUSTOMSIZE: هر دو آزمون برداری موفق؛ HP-GL معتبر تولید شد.
- OEM UI روشن + نام قدیمی `HOSACOUI.dll`: هر دو آزمون شکست خوردند.
- OEM UI روشن + هندسهٔ قدیمی + نام قدیمی DLL: هر دو آزمون شکست خوردند.
- نتیجه: در این harness، شکست با فعال بودن OEM UI همبستگی دارد؛ هندسهٔ قدیمی GPD به‌تنهایی علت شکست GDI نیست. این نتیجه با آزمون انتشار V1.3.1 که از `HOSACOUI-V131.dll` استفاده می‌کند و GDI/XPS را PASS کرده، تناقض ندارد.

## علت confound آزمون قبلی
آزمون OEM-On فایل را با basename عمومی `HOSACOUI.dll` نصب می‌کرد. Windows Spooler می‌تواند ماژول OEM بارگذاری‌شده را با همین نام نگه دارد؛ در نتیجه harness قبلی تضمین نمی‌کرد DLL تازهٔ همان variant بارگذاری شود. این نتیجه به‌تنهایی اثبات خرابی کد OEM UI نیست.

## اصلاح harness و قاعدهٔ آزمون مجدد
- اسکریپت `driver-core/scripts/Invoke-GdiAbDiagnostics.ps1` از نسخهٔ سالم و تک‌نسخه‌ای بازسازی شد؛ تعداد توابع و نقاط خروجی بررسی شد تا تکرار ناخواستهٔ کل اسکریپت رخ ندهد.
- برای هر variant با OEM UI روشن، DLL به نام یکتای `HOSACOUI-<TAG>.dll` کپی می‌شود و هر سه ارجاع INF و مقدار `OEMConfigFile1` در INI به همان نام تغییر می‌کنند.
- assertion وابستگی درایور اکنون نام یکتای همان variant را کنترل می‌کند. variantهای OEM-Off باید هیچ DLL با الگوی `HOSACOUI*.dll` و هیچ INI وابسته‌ای نداشته باشند.
- هر آزمون برداری Local File Port جداگانه دارد؛ دیگر دو job از فایل‌پورت مشترک استفاده نمی‌کنند.
- regex مربوط به `DriverVer` برای پایان خط Windows CRLF اصلاح شده است.
- چهار variant در ماتریس ۲×۲ حفظ شده‌اند: OEMOFF، OEMON، LEGACY-OEMOFF، LEGACY-OEMON.

## اجرای اعتبارسنجی اصلاح‌شده
- commit harness: `4f4ed88ae6d61b5790ee41648d873a9b4aa55b31`.
- Windows core run #404: `47566404723` — در حال اجرا هنگام ثبت این چک‌پوینت.
- V1.3.1 release validation run #12: `47566404646` — در حال اجرا هنگام ثبت این چک‌پوینت.
- نتایج این دو اجرا باید پس از پایان به همین چک‌پوینت افزوده شوند. اجرای قبلی #402 با شکست ماتریس OEM-On را نباید به‌عنوان نتیجهٔ نسخه‌دار جدید تلقی کرد.

## نسخهٔ قابل نصب V1.3.1 که پیش‌تر PASS شده
- dedicated Windows release run #10: `47565440618`, commit `bc8e997c15a70736ad668a988a769943bccbaa58`, SUCCESS.
- artifact: `HOSACO-HC630-V1.3.1-Versioned-UI-Windows-x64`, ID `15952325639`.
- artifact SHA-256: `638ec3b942a45b9c0ecdc2e995388f54e92285a7bb704266818a0efa3a43fe31`.
- Windows CI در این run فایل `HOSACOUI-V131.dll` را پس از ارتقای صف قدیمی با SHA-256 برابر با فایل بسته نصب کرد؛ چهار صفحهٔ Device، Paper/Quality، Layout و Advanced ظاهر شدند؛ GDI به HP-GL PDL و XPS PathGeometry به PDL تبدیل شدند.
- EXE مستقیم همان artifact: SHA-256 `2ce5c8fcc82e5ad99a9565f5579b39411629f2f3de64f516efcf879da00cbd76`.
- این مدرک CI است، نه نصب روی رایانهٔ کاربر یا چاپ فیزیکی. گواهی امضای بسته self-signed موقت CI است، WHQL/commercial-trusted نیست.

## عدم تکرار
1. آزمون به‌روزرسانی با `ERROR_INVALID_NAME` و حفظ صف، آزمون چهار صفحهٔ Windows و آزمون اصلی GDI/XPS در اجرای dedicated V1.3.1 مجدداً لازم نیست مگر کد installer/driver یا package mapping تغییر کند.
2. برای GDI A/B فقط ماتریس اصلاح‌شده با نام DLL یکتا را اجرا و نتایج را ثبت کن؛ ماتریس قدیمی با basename `HOSACOUI.dll` تکرار نشود.
3. هیچ آزمونی COM9 یا COM دیگری را باز/نویسی نمی‌کند؛ هیچ فرمان حرکتی یا چاپ فیزیکی انجام نمی‌شود.

---

# وضعیت نهایی تأییدشدهٔ HOSACO HC-630 V1.3.1 — 2026-12-05

<Badge>این نسخه build و آزمون CI را با موفقیت گذرانده است؛ نصب روی رایانهٔ کاربر و چاپ فیزیکی هنوز تأیید نشده‌اند.</Badge>

**آخرین CI:** Run #112 — `47485459857` — `SUCCESS`  
**لینک:** https://github.com/ehsanahangar/hosaco/actions/runs/47485459857  
**Build commit:** `6e484a80d5fcbf5a15bf53c3d97ead172a2b36c8`  
**Checkpoint commit قبل از این ثبت:** `3fb77709ef38b3ddd209076e05c0adaced77780e`  
**Branch:** `hc630-standalone-driver-v1`

## نتیجهٔ مسیر نصب/به‌روزرسانی با درایور قدیمی
- Windows CI ابتدا signed baseline قدیمی را با همان مدل spooler driver ثبت کرد و یک صف RAW موجود را ساخت.
- در اجرای دوم، با flag صرفاً CI و محدود به GitHub Actions، هر دو فراخوانی InstallPrinterDriverFromPackage عمداً HRESULT معادل `ERROR_INVALID_NAME (0x8007007B)` دریافت کردند تا fallback واقعی برنامه اجرا شود.
- log اثبات کرد fallback در حالت `UPDATE_EXISTING` اجرا شده است؛ `Add-PrinterDriver` واقعاً فراخوانی شد و برنامه پس از آن فایل‌های ثبت‌شده را خواند و SHA-256 آن‌ها را با بستهٔ جدید تطبیق داد.
- assertion مستقل workflow نیز موفق شد: SHA-256 فایل DataFile/GPD نصب‌شده دقیقاً با GPD بستهٔ جدید برابر بود و SHA-256 فایل وابستهٔ HOSACOUI.dll هم با همان DLL بستهٔ جدید برابر شد.
- صف موجود از نظر Name، DriverName، PortName، PrintProcessor و Datatype بدون تغییر باقی ماند.
- Run #112 کل workflow را با SUCCESS تمام کرد؛ مرحلهٔ نصب و به‌روزرسانی fallback، مرحلهٔ runtime property sheets، تست خروجی GDI/XPS، screenshotها، ساخت آرشیو و Upload artifact همگی PASS شدند.

## خروجی‌های نهایی Run #112
- Artifact نصب کامل: `HOSACO-HC630-V1.3.1-Windows-x64`، ID `15918487006`، اندازه `137,197,924` bytes، digest `sha256:14b6f215acb951089b259ff512b6bdc68fc42d1c3b50d3d6be794bedd4d67f3b`.
- Artifact شواهد Runtime: `HOSACO-PrinterProperties-Runtime-Test`، ID `15918735341`، اندازه `95,174` bytes، digest `sha256:b334d89a3f307333e4f54b3c421e363af03218f72c33ae03624709e4a8b597b2`.
- SHA-256 فایل Setup داخل ZIP: `4f79ebbe8fcbe90553a5022a6430228fc256cdc0173854e38f45d523e24b2d14`.
- SHA-256 فایل DriverPackage/HOSACOUI.dll: `7da8844dd76669667f11a1b3b1b11a29b0f85dd1a87082629655e803e2ff074a`.
- digest آرشیو و hash فایل‌های Setup/DLL بعد از دانلود مستقل محاسبه و با digest/manifest GitHub داخل بسته مطابقت داده شدند.
- آرشیو شامل Setup، DriverPackage شامل INF/GPD/CAT/HOSACOUI.dll/filter DLL، README، راهنمای فارسی، Build Report، INSTALL-API-TEST و screenshotها/شواهد Runtime است.

## شواهد اجرایی جدید
- Windows Server 2022 CI (build `10.0.20348.0`) پنجرهٔ واقعی Printer Properties و Printing Preferences را باز کرد؛ تب HOSACO Device و سه صفحهٔ Paper/Quality، Layout و Advanced با UI Automation/تصاویر ثبت و verify شدند.
- GDI native Win32 smoke جدید در Run #112، روی Local File Port فایل 152 بایتی با فرمان‌های HP-GL تولید کرد؛ XPS PathGeometry هم PDL تولید کرد. این نتیجه از شکست تاریخی Run #378 با Form Feed-only تازه‌تر است، ولی تنها test capture در runner است و به‌تنهایی چاپ فیزیکی یا اجرای تمام برنامه‌های هدف روی رایانهٔ کاربر را ثابت نمی‌کند.
- این run هیچ COM port، COM9، serial write، command حرکت یا پلاتر فیزیکی را به کار نبرد.

## محدودیت‌ها و اقدام نصب روی سیستم کاربر
1. **User PC install/update NOT YET RUN:** آزمون upgrade روی Windows CI disposable runner انجام شد، نه روی دستگاه Windows کاربر. قبل از نصب روی دستگاه کاربر، صف/پورت/metadata موجود باید حفظ شوند و log نصب بررسی شود.
2. **Signature trust:** بسته به گواهی self-signed موقت CI امضا شده است؛ WHQL یا امضای تجاری Microsoft-trusted نیست. راهنمای فارسی بسته هشدار داده است که برای نصب باید برنامه با Administrator اجرا شود و trust prompt گواهی با آگاهی بررسی شود. این موضوع را پنهان یا بی‌اهمیت جلوه نده.
3. **Physical printer / FreeHand / HyCAD:** چاپ فیزیکی، اتصال به HC-630، رفتار روی FreeHand و HyCAD و جای‌گذاری artwork در سخت‌افزار هنوز تأیید نشده‌اند. preview صفحه فقط شماتیک است؛ preview واقعی باید در خود نرم‌افزار طراحی دیده شود.
4. **COM9 remains locked:** پورت سریال باز/نوشته نشده؛ تست حرکت و Pen/Tool همچنان ممنوع است.
5. Speed و Tool Pressure همچنان غیرفعال‌اند.
6. اندازه‌های Custom 30–630 mm × 30–4980 mm per-job-only هستند؛ این اعداد حدود نرم‌افزاری‌اند، نه تضمین ظرفیت فیزیکی.
7. Print settings per-job و Windows Device Properties از هم جدا باقی می‌مانند؛ Windows Forms دائمی برای Custom Size ساخته نمی‌شود.

## قاعدهٔ ادامه
- از این پس تست‌های upgrade/fallback Run #112 را تکرار نکن مگر کد installer/driver تغییر کند یا log خطای تازه نشان دهد.
- سه صفحهٔ واقعی Paper/Quality، Layout، Advanced و صفحهٔ HOSACO Device روی Windows CI در Run #112 تأیید شده‌اند؛ تست مجدد UI فقط با تغییر UI یا ایراد گزارش‌شده.
- نخستین آزمون جدید فقط پس از نصب آگاهانهٔ کاربر روی رایانهٔ خودش می‌تواند تأیید محیط واقعی تلقی شود؛ در آن آزمون queue name/port/processor/datatype و Driver DataFile/DependentFiles را بدون دستکاری یا حذف صف بررسی کن.
- هرگز صرف `SUCCESS` در UI یا Driver Store staging را جایگزین hash verification فایل‌های فعال نکن.

---

# آخرین وضعیت پروژه — HOSACO HC-630 V1.3.1 Hotfix

**وضعیت:** اصلاح خطای نصب ثبت شده و در انتظار Windows CI برای ساخت بستهٔ جایگزین V1.3.1. بستهٔ قدیمی V1.3 نباید دوباره برای نصب اجرا شود.  
**خطای گزارش‌شده:** EntryPointNotFoundException برای InstallPrinterDriverFromPackageW در spoolss.dll.  
**اصلاح سورس:** P/Invoke اکنون winspool.drv را هدف می‌گیرد و workflow جدید با GetProcAddress وجود export را روی Windows runner بررسی می‌کند.  
**نسخهٔ بسته:** 1.3.1-independent-v1.3.1؛ **DriverVer:** 1.3.1.0  
**محافظت صف:** نام، پورت، processor و datatype صف موجود HOSACO باید حفظ شوند؛ هیچ صف یا پورت غیرمرتبطی تغییر نمی‌کند.  
**مبنای فنی:** بستهٔ V1.3 قبلی پیش از خطا با pnputil به Driver Store مرحله‌بندی می‌شد؛ خطا هنگام بارگذاری API رخ داده و قبل از ایجاد/تغییر صف بوده است. هیچ فرمان سریال یا حرکتی به پلاتر ارسال نمی‌شود.

---

# آخرین وضعیت پروژه — HOSACO HC-630 V1.3

**آخرین commit:** `163f2c94fb6e1fb909979feae65c3e0b0ada0102`  
**Windows CI Run #18:** SUCCESS — [مشاهدهٔ Run](https://github.com/ehsanahangar/hosaco/actions/runs/47314995360)  
**Artifact:** `HOSACO-HC630-V1.3-Windows-x64` — ID `15831570140`  
**فایل نصب:** `HOSACO-HC630-V1.3-Setup.exe` — SHA-256: `47ebf2ca0fb343e5eec41386e6b4b2532ee60bb92a48960304936910469f2dc1`  
**آرشیو کامل:** `HOSACO-HC630-V1.3-Installer-Package.zip` — SHA-256: `9747483f37e46c997b33d9ddfee4207642163307ad34de82220a1097a34c65fb`

Native UI x64 build، پنج منبع dialog، PrintTicket/private DEVMODE verify تا 4980 mm، package verification، self-contained EXE publish، installer UI/error-decoder verification و screenshot capture برنامه PASS شده‌اند. با این حال، live Windows Printer Properties/FreeHand، DevicePropertySheets روی دستگاه کاربر و چاپ GDI/فیزیکی هنوز UNVERIFIED/NOT RUN هستند. GDI Run #378 هنوز FAIL تاریخی با Form Feed-only دارد؛ XPS/WPF در همان Run PASS بوده است. گواهی CI self-signed است، WHQL نیست. شرح کامل در انتهای همین checkpoint با عنوان «ثبت نهایی مرحلهٔ تولید HOSACO HC-630 V1.3 — 2026-12-04» ثبت شده است.

---

# دروازهٔ نسخهٔ جدید HOSACO HC-630 — طراحی UI و تأیید کاربر پیش از تولید
تاریخ ثبت: 2026-12-04
شاخهٔ مبنا: `hc630-standalone-driver-v1`
مبنای سورس: `9fa5b1ab3dd6361ee83627caa424c2717c34a420`
وضعیت: **مرحلهٔ طراحی و پیش‌نمایش؛ هنوز نسخهٔ نصب/دانلود جدید مجاز نیست.**

## وضعیت تصویرهای پیش‌نمایش V1.3 — برای بازبینی کاربر
- شش ماکاپ با وضوح 1600×1000 تولید و در گفتگوی 2026-12-04 ارائه شدند؛ همهٔ تصاویر عمداً برچسب `DESIGN PREVIEW — NOT INSTALLED / NOT A LIVE DRIVER SCREEN` دارند.
- فایل‌های این نوبت: `HOSACO-V1.3-Preview-01-Paper-Quality.png`، `HOSACO-V1.3-Preview-02-Custom-Size.png`، `HOSACO-V1.3-Preview-03-Layout.png`، `HOSACO-V1.3-Preview-04-Advanced.png`، `HOSACO-V1.3-Preview-05-Windows-Installed-Path.png`، `HOSACO-V1.3-Preview-06-Device-Properties.png` و contact sheet با نام `HOSACO-V1.3-UI-Preview-Contact-Sheet.png`.
- این ماکاپ‌ها شواهد پیاده‌سازی نیستند و هنوز به‌عنوان UI واقعی سورس/درایور معرفی نمی‌شوند. تب پیشنهادی `HOSACO Device` نیز قابلیت جدید و نیازمند پیاده‌سازی و آزمون است؛ در نسخهٔ مبنا وجود آن اثبات نشده است.
- **تأیید کاربر هنوز دریافت نشده است.** تا زمان تأیید صریح یا اعمال اصلاحات در طرح، هیچ installer، driver package، Release یا artifact دانلودی جدید ساخته/ارائه نشود.
- پرامپت چت جدید در ریشهٔ مخزن ذخیره شده است: `PROMPT-HOSACO-HC630-V1.3-NEW-CHAT-FA.md`.


## تصمیم اجرایی جدید و قطعی کاربر
1. نسخهٔ جدید درایور مستقل HC-630 با قابلیت‌های Properties کامل‌تر، از مبنای همین شاخه ساخته می‌شود؛ نسخهٔ کاری هدف `HOSACO HC-630 V1.3` است. این شماره تا زمان نهایی‌سازی package identity قابل تغییر فنی است، اما نام‌گذاری باید در تمام خروجی‌ها یکسان باشد.
2. **اول طراحی رابط کاربردی و نمایش تصویر آن؛ بعد تأیید صریح کاربر؛ سپس پیاده‌سازی نهایی، آزمون، بسته‌بندی و لینک دانلود.** این ترتیب یک دروازهٔ اجباری است و قابل دور زدن نیست.
3. تا قبل از تأیید تصویرها، فقط می‌توان مستندات، معماری، طرح UI و تصاویر نمونه/ماکاپ را آماده کرد. ساخت یا ارائهٔ بستهٔ نصب جدید، artifact دانلودی، انتشار Release یا اعلام «نسخه آماده نصب است» ممنوع است.
4. پیش‌نمایش‌ها باید صریحاً با عنوان «طرح پیشنهادی / Preview — هنوز نصب‌شده و عملیاتی نیست» مشخص شوند. ماکاپ نباید به‌جای تصویر واقعی از Windows/FreeHand یا اثبات عملکرد درایور معرفی شود.
5. کاربر پس از دیدن تصویرها می‌تواند تغییر بخواهد. فقط پس از تأیید صریح طرح نهایی، وارد پیاده‌سازی رابط و تولید نسخه شو.

## هدف طراحی رابط نهایی
رابط باید از نظر جای‌گذاری و منطق استفاده به درایورهای تجاری HP نزدیک باشد، نه اینکه صرفاً سه تب خالی یا یک درخت Advanced با گزینهٔ Letter نشان دهد. الگوی مرجع HP، Paper/Quality → Paper Size → Custom است. با این حال، سیاست ذخیره‌سازی HOSACO با HP فرق دارد: **اندازهٔ سفارشی به‌صورت پیش‌فرض فقط برای همان سند/Job است و نباید Windows Form دائمی بسازد.**

### A) پنجرهٔ Printing Preferences / Document Properties — صفحهٔ Paper/Quality
این صفحه، صفحهٔ اصلی و آغازین باشد و کاربر در نگاه اول تنظیم اندازه را پیدا کند:
- فیلد واضح `Paper Size` یا `Media Size` همراه فهرست گزینه‌های استانداردی که واقعاً در GPD/درایور تعریف و پشتیبانی شده‌اند؛ هیچ اندازهٔ خیالی اضافه نشود.
- دکمهٔ واضح `Custom Size…` کنار فهرست یا بلافاصله زیر آن؛ این دکمه باید یک پنجرهٔ واقعی Custom Media Size باز کند، نه یک کنترل تزئینی.
- در پنجرهٔ Custom، ورودی‌های عددی `Media Width (X)` و `Feed Length (Y)`، واحد `Millimeters / Inches`، نمایش بازهٔ مجاز، اعتبارسنجی و دکمه‌های Apply/OK و Cancel وجود داشته باشد.
- گزینه/پیام روشن `Apply to this print job only`؛ تعریف سفارشی نباید به Windows Print Server Forms، Print Server Properties، فرم دائمی یا لیست سراسری Paper Sizes اضافه شود.
- مقادیر معتبر فعلی سورس/GPD: عرض 30 تا 630 mm و طول 30 تا 4980 mm. این صرفاً محدودهٔ نرم‌افزاری فعلی است و تا آزمون مستقل نباید به‌عنوان ظرفیت فیزیکی تضمین‌شدهٔ دستگاه تبلیغ شود.
- Material Profile/Media Type فقط با گزینه‌هایی نشان داده شود که واقعاً در کد و مدل DEVMODE/PrintTicket پشتیبانی می‌شوند. Paper Source/Tray نباید جعل شود؛ اگر HC-630 منبع/سینی انتخابی ندارد، آن کنترل نمایش داده نشود.
- کاربر باید پس از ورود اندازه، ابعاد نهایی را واضح ببیند و تنظیم به همان سند/Job متصل باشد.

### B) صفحهٔ Layout
- Orientation در صورت پشتیبانی واقعی مسیر چاپ.
- Rotation، Mirror، Placement، Safety Margin، Offset X و Offset Y.
- پیش‌نمایش کوچک صفحه/مدیا و محدودهٔ قابل چاپ صرفاً شماتیک است و باید برچسب Schematic داشته باشد؛ تصویر واقعی طرح از FreeHand یا HyCAD جعل نشود.
- هر کنترل باید به DEVMODE/PrintTicket و سپس هندسهٔ واقعی مسیر رندر/فیلتر متصل باشد؛ اگر چیزی هنوز پیاده‌سازی نشده، در UI فعال نمایش داده نشود.

### C) صفحهٔ Advanced
- Copies و گزینه‌های استانداردی که درایور واقعاً عبور می‌دهد.
- گزینه‌های اختصاصی فقط در صورت داشتن رفتار تعریف‌شده.
- Speed و Tool Pressure تا زمانی که فرمان، واحد، بازه و رفتار ایمن آن‌ها با شواهد مستقل اثبات نشده **غیرفعال** بمانند؛ این مرحله مجوز فعال‌سازی یا تست فیزیکی آن‌ها نیست.

### D) تنظیمات سراسری پرینتر پس از نصب — Device Properties
Document Properties و Device Properties دو سطح متفاوت Windows هستند و نباید با یکدیگر اشتباه شوند:
- در Print/Printing Preferences برنامه، تنظیمات همان سند/Job (سه صفحهٔ Paper/Quality، Layout، Advanced) نمایش داده شود.
- از پنجرهٔ Properties پرینتر در Windows/Printers & scanners، در صورت نیاز یک صفحهٔ واقعی `HOSACO Device` یا `HOSACO About/Status` برای هویت مدل، نسخهٔ درایور و اطلاعات صف/پورت در دسترس ایجاد شود؛ فقط اطلاعات قابل‌خواندن از سیستم نمایش یابد. وضعیت آنلاین دستگاه را بدون query معتبر ادعا نکن.
- تب‌های استاندارد Windows مانند General، Sharing، Ports، Advanced، Color Management و Security متعلق به خود Windows هستند و نباید با تب‌های سندی HOSACO جابه‌جا یا مخدوش شوند.
- دکمهٔ `Printing Preferences` از Properties باید پنجرهٔ واقعی سه صفحهٔ سندی را باز کند.
- نصب باید میان دو مسیر Device Properties و Document Properties تمایز روشن داشته باشد.

## قاعدهٔ نمایش طرح به کاربر
پیش از ساخت installer/artifact جدید، این تصویرها را ارائه و برای اصلاح در دسترس قرار بده:
1. Paper/Quality در حالت عادی، با Paper Size و دکمهٔ Custom Size کاملاً قابل مشاهده.
2. پنجرهٔ بازشدهٔ Custom Media Size با Width، Feed Length، واحدها، حدود و هشدار «فقط همین Job».
3. Layout با تمام گزینه‌های اصلی و پیش‌نمایش شماتیک مدیا.
4. Advanced با Copies و Speed/Pressure قفل‌شده و توضیح دلیل غیرفعال‌بودن.
5. نمای مسیر پس از نصب در Windows: محل پیدا کردن HOSACO HC-630، باز کردن Printer Properties و ورود به Printing Preferences؛ اگر تب Device-level HOSACO نیز طراحی شد، تصویر آن جداگانه.
تصویرها باید English default و دارای کلید/گزینهٔ زبان فارسی باشند. در صورت نمایش ماکاپ فارسی، راست‌چین بودن و نمایش صحیح اعداد/واحدها بررسی شود.
پس از نمایش این تصاویر، متوقف شو و فقط اصلاحات/تأیید کاربر را دریافت کن؛ بستهٔ نصب را هنوز نساز.

## الزامات فنی غیرقابل مذاکره
- اندازهٔ سفارشی باید از UI به private/public DEVMODE، PrintTicket، GPD و مسیر چاپ منتقل شود. فقط نمایش کادر عددی کافی نیست.
- برای طول‌های بیش از ظرفیت dmPaperLength عمومی، مقدار نباید truncate یا silently clamp شود؛ PrintTicket microns و مسیر کامل داده باید حفظ و آزمون شود.
- نگاشت PrintTicket `CustomMediaSize` و GPD `CUSTOMSIZE` و مقادیر Min/Max باید سازگار بمانند.
- تبدیل واحد mm/inch، range validation سمت UI/provider/filter و round-trip DEVMODE/PrintTicket هم‌راستا باشند.
- Custom Size در پنجرهٔ Document Properties باید per-job باشد. از `AddForm`، Windows Forms، Print Server Properties و ساخت فرم دائمی در Installer/queue creation استفاده نکن.
- اگر انتخاب استانداردهای کاغذ فعلی از GPD/PrintTicket کافی نیست، آن‌ها را پیش از نمایش UI اصلاح کن؛ اما هیچ standard size ناسازگار با مدیای رول را صرفاً برای شبیه شدن به HP اضافه نکن.
- ظاهر واقعی UI باید در Windows x64 از property-sheet resource/plugin ساخته شود؛ تصویر ماکاپ به‌جای UI اجرایی پذیرفته نیست.
- دربارهٔ قابلیت‌هایی که فقط در سورس یا CI هستند، عبارت «تأییدشده در سیستم واقعی» به کار نبر.

## قیود ثابت پروژه
- درایور مستقل Windows برای HOSACO HC-630؛ بدون Inkcut و بدون افزونهٔ Inkcut؛ LibreCAD ممنوع.
- مسیر چاپ عادی Windows برای FreeHand، HyCAD و برنامه‌های سازگار؛ وابستگی به برنامهٔ واسط ممنوع.
- زبان پیش‌فرض English و گزینهٔ فارسی؛ توسعه‌دهنده Ehsan Ahangar؛ وب‌سایت https://ashkghalam.ir.
- نصب‌کننده فقط driver و queue امن HOSACO را نصب/ایجاد یا reuse کند؛ صف یا پورت غیرمرتبط را حذف، بازنویسی یا پیکربندی نکند.
- اگر صف همنام با مشخصات متعارض وجود دارد، overwrite نکند؛ تعارض را گزارش دهد و متوقف شود.
- COM9 قفل است: بدون اجازهٔ صریح کاربر باز نشود. هیچ فرمان حرکت، Pen/Tool test یا چاپ فیزیکی بدون اجازهٔ صریح ارسال نشود.
- Speed و Tool Pressure تا اثبات پروتکل و حدود امن disabled بمانند.
- Preview واقعی artwork باید در Preview خود FreeHand/HyCAD دیده شود. پیش‌نمایش Control Center فقط شماتیک media/layout است.

## وضعیت فنی به ارث‌رسیده؛ آن را دقیق حفظ کن
- شاخهٔ کار: `hc630-standalone-driver-v1`، HEAD مبنا `9fa5b1ab3dd6361ee83627caa424c2717c34a420`.
- آخرین UI Native مبنا: build در GitHub Actions Run #378؛ HOSACOUI.dll، منابع سه صفحه، بررسی منابع Dialog و round-trip PrintTicket/private DEVMODE تا 4980mm build/verification شدند.
- Run #378 در نتیجهٔ کلی FAIL بود: WPF/XPS PASS؛ مسیر Win32 GDI در File Port فقط Form Feed byte برابر 0x0C تولید کرد و payload گرافیکی معتبر نداشت. علت نهایی هنوز اثبات نشده؛ آن را PASS نکن و آزمون‌های تشخیصی قدیمی را بدون فرضیهٔ مشخص تکرار نکن.
- آخرین Control Center Run #17 با نتیجهٔ SUCCESS ساخته شد، اما artifact آن شامل تصاویر Control Center است، نه تصویر تأییدشدهٔ پنجرهٔ واقعی Windows Printer Properties.
- صفحه‌های سه‌گانه‌ای که در سورس وجود دارند، هنوز از نظر ظاهر و حضور واقعی پس از نصب روی Windows/FreeHand توسط کاربر تأیید نشده‌اند.
- DevicePropertySheets سراسری در نسخهٔ مبنا اثبات نشده است؛ آن را feature جدید بدان، نه قابلیت موجود.
- وضعیت فعلی چاپ GDI، وجود Device Properties واقعی، و عملکرد نهایی Custom Size در FreeHand/HyCAD را به‌عنوان مورد باز گزارش کن.

## برنامهٔ اجرای مرحله‌ای پس از تأیید طراحی
1. سورس واقعی GPD، OEMUI/PrintTicket Provider، INF، installer و Control Center را بخوان و با تصاویر تأییدشده تطبیق بده.
2. Paper/Quality و پنجرهٔ Custom را کامل کن؛ تنظیمات واقعی و per-job؛ بدون Windows Form.
3. Layout و Advanced را تکمیل کن؛ هر کنترل به مدل داده و مسیر چاپ متصل، گزینهٔ نامعتبر disabled/hidden.
4. DevicePropertySheets و مسیر دسترسی پس از نصب را اگر در طراحی تأیید شده است پیاده‌سازی کن.
5. آزمون‌های دقیق UI/resource، compile x64، DEVMODE/PrintTicket round-trip، GPD range، package validation و screenshot از Windows property sheet واقعی در محیط CI/Windows انجام بده.
6. مسیرهای GDI و WPF/XPS جدا گزارش شوند. برای GDI فقط با فرضیهٔ جدید و capture معتبر PDL/HP-GL کار کن؛ Form Feed تنها، StartDoc، ایجاد صف یا خروجی خالی PASS محسوب نمی‌شود. نتیجهٔ مثبت تاریخی Run #337 فقط سابقه است و PASS فعلی را ثابت نمی‌کند.
7. فقط پس از PASS آزمون‌های لازم و تأیید نهایی UI، نسخهٔ نصب‌پذیر و artifact/download تولید کن. هر limitation واقعی را شفاف گزارش کن.
8. تمام تغییرات، SHA/commit، نسخه‌ها، خروجی‌ها، تست‌ها و خطاها را به checkpoint و READMEها اضافه کن؛ checkpoint را در هر چت جدید اولین مرجع بدان.

## دستور شروع چت جدید
پرامپت موجود در فایل `PROMPT-HOSACO-HC630-V1.3-NEW-CHAT-FA.md` را به‌عنوان ورودی اجرا کن. هدف فعلی فقط طراحی دقیق، ساخت ماکاپ و ارائهٔ تصویر برای تأیید کاربر است؛ نه تولید installer. هیچ‌یک از تصمیم‌های بالا را دوباره از کاربر نپرس و از تست‌های گذشته که نتیجهٔ آن‌ها در همین checkpoint ثبت شده بدون فرضیهٔ تازه استفادهٔ مجدد نکن.

---

# وضعیت اجرایی جدید — ابعاد سفارشی موقت در Properties
تاریخ به‌روزرسانی: 2026-12-04
شاخه: `hc630-standalone-driver-v1`
وضعیت: **پیاده‌سازی و بسته‌بندی UI انجام شد؛ build برنامه موفق است؛ اعتبارسنجی کامل مسیر چاپ GDI هنوز باز است.**

## تصمیم‌های قطعی محصول (مبنای ادامهٔ کار)
- ابعاد دلخواه پس از نصب، از طریق Properties در پنجرهٔ چاپ برنامهٔ طراحی تنظیم می‌شود؛ مسیر هدف کاربر در FreeHand: `File > Print > HOSACO HC-630 > Properties > HOSACO Paper/Quality`.
- صفحهٔ HOSACO Paper/Quality دارای دو ورودی عددی مستقیم است: `Paper width (X)` و `Feed length (Y)` برحسب میلی‌متر.
- اندازه به DEVMODE/PrintTicket همان سند/Job منتقل می‌شود. رفتار در نظرگرفته‌شده **موقت و job-specific** است؛ هیچ Windows Form ثبت نمی‌شود، در فهرست دائمی Paper Size اضافه نمی‌شود و تعریف اندازه جزو Installer یا ساخت صف نیست.
- فعلاً ذخیرهٔ نام‌دار اندازهٔ سفارشی در خود Properties پیاده‌سازی نشده است. گزینهٔ Save در Control Center صرفاً پروفایل پایه/کاری را ذخیره می‌کند و Windows Form یا اندازهٔ نام‌دار ایجاد نمی‌کند. اگر بعداً ذخیرهٔ اندازه لازم شد باید به‌شکل انتخابی و جدا از فرم‌های دائمی Windows طراحی شود.
- رابط بومی به سه صفحه تقسیم شده: **HOSACO Paper/Quality**, **HOSACO Layout**, **HOSACO Advanced**. Paper/Quality صفحهٔ آغازین انتخاب می‌شود.
- Layout شامل margin، X/Y offsets، rotation و placement است. Advanced شامل Speed و Tool pressure است که تا تأیید پروتکل/واحد/محدودهٔ امن غیرفعال می‌مانند.
- این صفحات در مسیر **Document Properties** و تنظیمات Job افزوده شده‌اند تا ورودی همان سند را کنترل کنند؛ این کار به معنای تکمیل Device Properties سراسری در Control Panel یا صفحهٔ مستقل تنظیمات صف نیست.
- سرعت و فشار و هرگونه فرمان حرکتی دستگاه در محدودهٔ این تغییر نیستند. COM9 مسدود باقی می‌ماند و هیچ تست فیزیکی انجام نشده است.

## فایل‌ها و تغییرات انجام‌شده
- `driver-core/windows-ui/resource.h`: منابع سه صفحهٔ Paper، Layout و Advanced.
- `driver-core/windows-ui/HOSACOUI.rc`: سه صفحهٔ واقعی dialog resource با برچسب‌های انگلیسی و دکمهٔ تغییر زبان فارسی؛ توضیح موقت بودن ابعاد در Paper/Quality.
- `driver-core/windows-ui/HOSACOUI.cpp`:
  - اضافه‌شدن `HOSACO_PAGE_KIND` و context جداگانه برای هر تب، درحالی‌که هر سه صفحه روی private DEVMODE مشترک کار می‌کنند.
  - Paper/Quality فقط width/length/material/mirror را اعمال می‌کند؛ Layout فقط margin/offset/rotation/placement را اعمال می‌کند؛ Advanced کنترل سرعت/فشار را غیرفعال نگه می‌دارد.
  - `DocumentPropertySheets` سه صفحه را با عنوان‌های HOSACO اضافه می‌کند و با `CPSFUNC_SET_HSTARTPAGE` صفحهٔ Paper/Quality را نقطهٔ شروع انتخاب می‌کند.
  - `HosacoVerifyPlugin` وجود منابع هر سه صفحه را بررسی می‌کند و تبدیل DEVMODE/PrintTicket را با طول رول **4980 mm** (حد بالای مجاز) round-trip می‌کند.
  - برای طول‌های بیش از ظرفیت DEVMODE عمومی، اندازهٔ کامل باید در PrintTicket microns باقی بماند؛ نباید به‌صورت خاموش truncate یا clamp شود.
- `driver-core/package-template/HOSACO-HC630.gpd`: گزینهٔ `PaperSize/CUSTOMSIZE` و بازهٔ فعلی 30–630 × 30–4980 mm حفظ شده است. با `MasterUnits=1200`، MinSize/MaxSize موجود با این بازه تطبیق دارد؛ این بخش نیاز به ثبت Windows Form ندارد.
- `tools/HOSACO-ControlCenter/MainForm.cs`:
  - مسیرهای قبلی `WindowsMediaForm.Register/AddForm` از ذخیرهٔ اندازه و نصب/ساخت صف حذف شدند.
  - راهنمای FreeHand اکنون ابتدا Properties > HOSACO Paper/Quality را برای ابعاد توضیح می‌دهد و سپس Preview را.
  - دکمهٔ داشبورد اکنون «Save Control Center defaults» است، نه ثبت فرم یا ذخیرهٔ اندازهٔ دائمی.
- فایل قدیمی `tools/HOSACO-ControlCenter/WindowsMediaForm.cs` حذف شده و جستجوی مخزن هیچ ارجاع فعالی به `WindowsMediaForm` باقی نگذاشته است.
- README و راهنمای فارسی نیز با رفتار سندمحور به‌روزرسانی شدند.

## Build و آزمون‌های واقعی CI
### Native driver UI — Run #378
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47299281750
- commit سورس: `e2b629efc8cef30899ce0a6b844e4151cbc655b3`
- **موفق:** کامپایل `HOSACOUI.dll`، ساخت منابع سه صفحه، بررسی منابع dialog، آزمون DEVMODE/PrintTicket با feed length برابر 4980mm، ساخت پکیج V3 XPSDrv و اعتبارسنجی GPD.
- Artifact پکیج درایور: `HOSACO-HC630-Driver-x64-Test`، شناسهٔ `15823517065`؛ فایل DLL جدید در مسیر `HOSACO-V3-XPSDrv-Serial/HOSACOUI.dll` موجود است.
- **محدودیت/شکست CI:** نتیجهٔ کلی Run #378 شکست خورد. WPF/XPS path در V3 PASS بود، ولی Win32 GDI path FAIL شد؛ Local File Port فقط byte فرم‌فید `0x0C` داشت و payload گرافیکی نداشت. بعضی ایجاد صف‌های تشخیصی نیز با خطای Win32/CIM شکست خوردند. به همین علت گیت نهایی مسیر چاپ رد شد و آزمون نصب/چاپ فایل‌محور بعدی Skip شد. این شکست را به قابلیت Properties نسبت نمی‌دهیم و علت قطعی آن نیز در این چک‌پوینت اثبات نشده است. از تکرار ماتریس قبلی خودداری شود مگر فرضیهٔ مشخص جدیدی وجود داشته باشد.
### Control Center bundle — Run #17
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47299931470
- commit: `63e9bae2f91ebbdd9ee40490f28d4f0d54372a66`
- نتیجه: **SUCCESS**؛ دانلود artifact درایور Run #378، stage/embed بستهٔ V3 و OEM UI، publish self-contained Windows x64 EXE، package verification، installer UI smoke، PowerShell error decoder و capture دوازده تصویر واقعی از شش صفحهٔ Control Center در انگلیسی و فارسی موفق شدند.
- Artifact: `HOSACO-HC630-ControlCenter-Windows-x64`، شناسهٔ `15822634904`.
- خروجی EXE: 162,813,734 bytes؛ SHA-256:
  `13ede12b3705b35177f6f7e08c1fe4a96fcf7e31ea85eceb672a87d82bcde7eb`
- خروجی ZIP: SHA-256 `dd724a8d7669b5c6a14ca94a1dba2ca0272ec0fa5f7e860aab5c82c5fa7a7a26`
- Screenshot ZIP: SHA-256 `f84a9e610315f3f6e448cf52b69582de388d80f3e3cde8881708999f117165f5`
- EXE/ZIP/12 screenshots دریافت و checksum و integrity محلی بررسی شدند.

## مواردی که هنوز نباید انجام‌شده تلقی شوند
1. نمایش واقعی صفحات HOSACO در پنجرهٔ Properties پس از نصب درایور روی رایانهٔ کاربر (و به‌خصوص فراخوانی از FreeHand) هنوز روی سیستم واقعی کاربر تأیید نشده است. CI، DLL و منابع و round-trip را تأیید کرده اما screenshot از خود Property Sheet نساخته است.
2. مسیر GDI خروجی معتبر در Run #378 ندارد؛ WPF/XPS آزمون‌شده PASS بوده ولی گیت ترکیبی چاپ شکست خورده است.
3. هیچ چاپ فیزیکی، اتصال COM9، حرکت پلاتر یا اعتبارسنجی سرعت/فشار انجام نشده است.
4. امکان ذخیرهٔ نام‌دار preset از داخل تب Paper/Quality در نسخهٔ فعلی وجود ندارد؛ ابعاد موقت سندی اجرا شده‌اند.
5. نسخهٔ Control Center هنوز شامل داشبورد شش صفحه‌ای است؛ صفحه‌های چندتب در Properties بومی درایور قرار دارند و screenshotهای Run #17 مربوط به Control Center هستند، نه تصویر تب‌های Properties.

## ترتیب ادامهٔ کار
1. روی یک Windows 10/11 x64 آزمایشی، بستهٔ جدید را نصب/ثبت و از FreeHand > Print > Properties وجود سه تب HOSACO و مقدار شروع Paper/Quality را بررسی کن؛ پیش از ارسال خروجی به پلاتر، فقط مشاهده و تنظیم Properties.
2. ابتدا custom sizeهای 30×30، عرض 630، طول 3276 و طول 4980 را در UI/PrintTicket/file-capture بررسی کن؛ برای طول‌های بلند تضمین شود DEVMODE عمومی overflow نمی‌شود.
3. فقط با فرضیهٔ دقیق و بدون حرکت دستگاه، ایراد GDI/File Port را بررسی کن؛ مسیر WPF/XPS را که PASS شده بی‌جهت دستکاری نکن.
4. در صورت درخواست ذخیرهٔ preset، آن را به‌شکل انتخابی در HOSACO profile طراحی کن؛ از Windows Forms دائمی استفاده نکن.
5. Speed/Pressure همچنان قفل بماند تا پروتکل و حدود امن مستند شوند.

---

# چک‌پوینت جدید — تنظیم اندازهٔ سفارشی در Printer Properties
تاریخ ثبت: 2026-12-04
وضعیت هنگام ثبت اولیه: تصمیم محصول و یافته‌های مهندسی ثبت شد؛ پیاده‌سازی در آن مقطع هنوز انجام نشده بود. این بخش اکنون به‌عنوان سابقهٔ تصمیم و پژوهش نگهداری می‌شود؛ وضعیت اجرایی جدید در ابتدای فایل آمده است.

## خواستهٔ قطعی کاربر در این مرحله
1. کاربر باید پس از نصب درایور، در پنجرهٔ استاندارد **Printer Properties / Printing Preferences / Document Properties** به قابلیت‌های HC-630 دسترسی داشته باشد؛ نه در مرحلهٔ نصب.
2. **اندازهٔ سفارشی کاغذ باید در خود تنظیمات Properties تعریف شود**: عرض و طول/Feed Length به میلی‌متر، با اعمال مستقیم روی همان سند/Job.
3. رفتار پیش‌فرض، موقت و مختص همان سند/Job باشد؛ برای تعریف ابعاد، نیاز به ساخت Windows Form، ثبت دائمی در Print Server Properties، ایجاد فرم در صف چاپ یا داشتن دسترسی Administrator نباشد. در صورت افزودن گزینهٔ ذخیره‌سازی در آینده، باید انتخابی و جدا از رفتار موقت باشد؛ نه ذخیرهٔ اجباری/پیش‌فرض.
4. ساخت اندازهٔ سفارشی در Installer، Wizard نصب یا مرحلهٔ ایجاد صف ممنوع است. نصب درایور فقط درایور و صف امن HOSACO را نصب/ایجاد یا reuse کند؛ ابعاد کاغذ بعداً از Properties تنظیم شود.
5. ساختار منوها و نام‌گذاری صفحات Properties باید به رابط آشنای چاپگرهای تجاری مانند HP نزدیک باشد؛ دست‌کم صفحه/بخش **Paper/Quality** برای نوع رسانه و اندازه، **Layout** برای جهت و چیدمان، و صفحه/بخش **Advanced** برای گزینه‌های ویژهٔ HOSACO. تب‌ها باید در رابط واقعی Windows Driver UI دیده شوند و کنترل‌ها واقعاً به DEVMODE/PrintTicket و مسیر چاپ وصل باشند؛ صرفاً تغییر نام یا افزودن کنترل تزئینی کافی نیست.
6. Speed و Tool Pressure همچنان غیرفعال می‌مانند تا پروتکل، واحد و حدود ایمن آن‌ها جداگانه اثبات شود. این مرحله دربارهٔ اندازهٔ سفارشی و Properties است و مجوز تست فیزیکی یا ارسال فرمان به دستگاه نیست.

## بررسی سورس موجود در شاخهٔ فعال
مخزن: `ehsanahangar/hosaco`
شاخه: `hc630-standalone-driver-v1`
HEAD هنگام ثبت: `7af7cd5dd0df43bdb1fac5003a4ad5da2620b166`

یافته‌های مستقیم از سورس:
- `driver-core/windows-ui/HOSACOUI.cpp` یک OEM plug-in واقعی از نوع `IPrintOemUI` و `IPrintOemPrintTicketProvider` است.
- در `DocumentPropertySheets` فعلاً یک صفحهٔ OEM با عنوان **HOSACO Print Studio** اضافه می‌شود؛ UI موجود یک صفحهٔ اختصاصی است و هنوز ساختار چندصفحه‌ای شبیه Paper/Quality و Layout درایورهای HP را ندارد.
- صفحهٔ OEM فعلی ورودی‌های عرض و طول رول، Margin، Offset X/Y، Rotation، Placement، Material Profile و Mirror دارد. در `PSN_APPLY` مقادیر معتبر به private DEVMODE و برای ابعاد قابل نمایش به public DEVMODE منتقل می‌شوند.
- `ConvertDevModeToPrintTicket` تنظیمات را در private HOSACO PrintTicket feature و `PageMediaSize` (microns) ثبت می‌کند؛ `ConvertPrintTicketToDevMode` ابعاد را بازیابی می‌کند. DEVMODE عمومی فقط برای مقادیر کوتاه‌تر از حدود 3276 mm می‌تواند dmPaperWidth/dmPaperLength را در واحد یک‌دهم میلی‌متر نگه دارد؛ برای رول بلندتر باید پارامترهای PrintTicket حفظ شوند.
- بازهٔ فعلی اعتبارسنجی در OEM UI: عرض 30–630 mm، طول 30–4980 mm؛ Margin صفر تا 100 mm؛ Offsetها ±1000 mm.
- `driver-core/package-template/HOSACO-HC630.gpd` از `PaperSize/CUSTOMSIZE` با محدودهٔ دستگاه استفاده می‌کند.
- **ناسازگاری با تصمیم جدید:** `tools/HOSACO-ControlCenter/WindowsMediaForm.cs` از `AddForm` برای ایجاد فرم ویندوزی استفاده می‌کند. `MainForm.cs` این کار را از Material & Size و مسیر `--apply-media-settings` انجام می‌دهد؛ همچنین چند فراخوانی در مسیر بازیابی/نصب صف وجود دارد. این مسیرها باید بررسی و اصلاح شوند تا در زمان نصب یا برای اعمال موقت سندی اجرا نشوند.
- README فعلی نیز ادعا می‌کند Control Center فرم دائمی Windows را ثبت می‌کند و کاربر باید `HC630_...` را در FreeHand انتخاب کند؛ پس از اصلاح کد باید README، راهنمای نصب و متن‌های انگلیسی/فارسی UI نیز با رفتار واقعی هماهنگ شوند.
- وجود کد OEM در سورس به‌تنهایی ثابت نمی‌کند تب HOSACO در رایانهٔ کاربر بارگذاری شده است. تصویر فعلی کاربر فقط Layout و Paper/Quality و یک Advanced Options جدا را نشان می‌دهد؛ پس بارگذاری تب OEM، ثبت درست UI plug-in و ظاهر شدن صفحات آن باید با build/CI و در صورت امکان Windows property-sheet smoke test بررسی شود.

## پژوهش مرجع و مبنای طراحی
### الگوی HP
- راهنمای رسمی HP برای custom paper size مسیر **Paper/Quality → Custom** و ورود Name/Width/Height را توضیح می‌دهد: https://support.hp.com/us-en/document/ish_1677107-7687831-16
- راهنمای رسمی HP برای ویندوز نیز ایجاد اندازه از مسیر **Printer Properties → Paper/Quality → Custom → New** را معرفی می‌کند: https://support.hp.com/in-en/document/ish_1459715-1374013-16
- راهنمای System Administrator's Guide برای HP V3 Universal Print Driver نمونهٔ پنجرهٔ **Custom Paper Size** با Name، Width، Length، انتخاب واحد Inches/Millimeters و Save/OK را نشان می‌دهد: https://kaas.hpcloud.hp.com/pdf-public/pdf_8951296_en-US-1.pdf#page=94
- HP در روش‌های ساخت فرم از طریق Driver می‌تواند اندازه را دائمی و local به printer queue کند؛ این رفتار با ترجیح کاربر برای ابعاد موقت سندی یکسان نیست. HOSACO نباید صرفاً به تقلید از این قسمت، فرم پایدار ویندوز بسازد. مرجع: https://support.hp.com/us-en/document/ish_9716269-9962572-16

### مبنای Windows Driver
- مستندات Microsoft می‌گوید Unidrv از `PaperSize/CUSTOMSIZE` و محدودهٔ MinSize/MaxSize پشتیبانی می‌کند: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/specifying-paper-sizes
- نگاشت PrintTicket `CustomMediaSize` به GPD `CUSTOMSIZE` مستند شده است: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/default-pagemediasize-mappings
- `DEVMODE.dmPaperWidth` و `dmPaperLength` برای اندازهٔ سفارشی برحسب یک‌دهم میلی‌متر تعریف شده‌اند؛ می‌توان `dmPaperSize=0` گذاشت وقتی هر دو بُعد به‌صورت صریح تعیین می‌شوند، یا مقدار device-specific مناسب را به‌کار برد: https://learn.microsoft.com/en-us/windows/win32/api/wingdi/ns-wingdi-devmodea
- Microsoft امکان افزودن دادهٔ اختصاصی و صفحه‌های جدید به DEVMODE/Property Sheet را از طریق OEM UI plug-in مستند کرده است: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/providing-devmode-structure-additions
- پشتیبانی PrintTicket تنها وقتی مؤثر است که درایور علاوه بر تبدیل DEVMODE/PrintTicket، تنظیمات را در پردازش Job هم اعمال کند: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/adding-print-ticket-support-to-print-drivers

## تصمیم طراحی اجرایی
- مسیر اصلی، تعریف اندازهٔ سفارشی در خود UI درایور و در محدودهٔ همان سند/Job است؛ اندازه مستقیماً به DEVMODE/PrintTicket همان job منتقل شود.
- ساخت Windows Form از جریان عادی حذف شود. `AddForm` فقط در صورت نیاز کاربر به قابلیت اختیاری آینده و با رضایت روشن می‌تواند بازگردد؛ نباید پیش‌نیاز انتخاب اندازه یا چاپ باشد.
- UI بومی به چند صفحهٔ Properties با نام‌های آشنا تفکیک و سازمان‌دهی شود؛ تب Paper/Quality برای ابعاد/رسانه، Layout برای جهت و placement، و Advanced برای گزینه‌های اختصاصی HOSACO. هر گزینه باید به مدل دادهٔ مشترک و مسیر DEVMODE/PrintTicket وصل باشد.
- هنگام اعمال ابعاد، range validation سمت UI و provider و filter هم‌راستا بماند. برای رول بلندتر از ظرفیت dmPaperLength باید PrintTicket microns منبع معتبر باقی بماند؛ نباید با overflow یا clamp خاموش به DEVMODE تبدیل شود.
- پیش‌فرض موقت بودن باید از UI و متن راهنما واضح باشد. هرگز در نصب‌کننده یا اولین اجرای Setup فرم Windows ایجاد نشود.

## کارهای اجرایی باز برای ادامه
1. بازطراحی `DocumentPropertySheets` به صفحات واقعی/مرتب‌شدهٔ Paper/Quality، Layout و Advanced با کنترل‌های کاربردی و قابل استفاده در رابط Properties ویندوز؛ نام‌ها، DPI و Persian/English بودن باید درست بمانند.
2. تثبیت مسیر Custom Media: ورود مستقیم Width/Feed Length در Properties، اعمال per-job، رفت‌وبرگشت PrintTicket/DEVMODE و عدم نیاز به Windows Form.
3. حذف فراخوانی‌های اجباری `WindowsMediaForm.Register/AddForm` از مرحلهٔ نصب، ایجاد صف و مسیر عادی Material & Size؛ اصلاح یا بازطراحی کنترل‌های dashboard تا به کاربر قول ذخیرهٔ دائمی ندهند.
4. اصلاح FreeHand guide: به‌جای انتخاب فرم `HC630_...` از Paper Size، راهنمای ورود/انتخاب Custom Size در پنجرهٔ Properties را توضیح دهد؛ preview واقعی همچنان در FreeHand انجام می‌شود.
5. اضافه کردن آزمون‌های source/CI برای بازه‌ها، ابعاد کوتاه و بلند، PrintTicket round-trip و بررسی اینکه Installer هیچ Windows Form ثبت نمی‌کند؛ گرفتن اسکرین‌شات واقعی از صفحات Properties در Windows runner در صورت پشتیبانی.
6. Build جدید native OEM UI، package امضاشده، و Control Center x64؛ ثبت SHA، Run ID، screenshots و محدودیت‌ها در همین checkpoint و README.
7. عدم اجرای تست سخت‌افزاری، بازکردن COM9 یا فرمان حرکت دستگاه. این مرحله صرفاً build/CI و آزمون نرم‌افزاری است.

## مرز وضعیت
این ثبت، خواستهٔ تأییدشده و یافته‌های پژوهشی/سورس را تثبیت می‌کند؛ **پیاده‌سازی چندتب، حذف AddForm از مسیر نصب، و اثبات UI واقعی هنوز کارهای باز هستند و نباید انجام‌شده تلقی شوند.** وضعیت قبلی Run #13 و artifact مربوط به آن فقط baseline سالم Control Center است و از نظر قابلیت جدید Properties چیزی را ثابت نمی‌کند.

---

# چک‌پوینت مرجع پروژه HOSACO HC-630
تاریخ به‌روزرسانی: 2026-12-04
زبان مرجع: فارسی

> ## وضعیت قطعی Control Center — به‌روزرسانی 2026-12-04
>
> این بخش جدیدترین وضعیت اجرایی را ثبت می‌کند و یادداشت‌های قدیمی‌تر که Build یا UI جدید را «آزمایش‌نشده» می‌دانند، از نظر وضعیت Build با این نتیجه جایگزین می‌شوند. تاریخچهٔ قدیمی تست‌ها برای دانش فنی حفظ شده است.
>
> ### Build و Artifact موفق
> - شاخه: `hc630-standalone-driver-v1`
> - Commit سورس اجرایی ساخته‌شده: `352c896e328de9035b10eb686406c15a56124eb6`
> - Windows x64 Workflow: Run #13 — [47285494632](https://github.com/ehsanahangar/hosaco/actions/runs/47285494632)
> - نتیجهٔ Workflow: **SUCCESS**
> - Artifact: `HOSACO-HC630-ControlCenter-Windows-x64`، شناسهٔ `15817996435`، زمان انقضا: 2027-01-03
> - EXE: تک‌فایل، self-contained، PE32+ x86-64، اندازهٔ 162,817,830 bytes
> - SHA-256 EXE: `387b562294d20dbf4905639f646a3bd5ec79adcea37a46a2ac8cecdcf7ec5881`
> - ZIP توزیع: `HOSACO-HC630-ControlCenter-1.5.0-Windows-x64.zip`، SHA-256: `b9b6f4309832d7e19dc2d6843f3d140a751c3f2d783ba5857a3fc6f422279dd2`
> - ZIP تصاویر واقعی: `HOSACO-ControlCenter-Screenshots.zip`، SHA-256: `33d490cae67bfab6a6653be313fd276959b7c820bd9e064efabf264203551c81`
>
> ### موارد PASS در Run #13
> 1. `dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true`: PASS.
> 2. `--verify-package`: PASS؛ هر ۸ منبع INF، CAT، GPD، pipelineconfig، INI، HOSACOUI.dll، گواهی محلی و HOSACOFilter.dll به‌درستی به‌صورت Embedded Resource موجود و در مسیر محلی استخراج شدند.
> 3. `--verify-installer-ui`: PASS؛ شش صفحهٔ Overview، Material & Size، Print Preview، Device & Port، About و Installation؛ پنج دکمهٔ ناوبری؛ صفحهٔ شروع Overview؛ کنترل واقعی Install Progress؛ و مخفی بودن گزینهٔ داخلی File Output تأیید شد.
> 4. `--verify-powershell-error-decoder`: PASS.
> 5. `--capture-ui-screenshots`: PASS؛ دوازده PNG واقعی از اجرای WinForms، شش صفحه در انگلیسی و فارسی، هرکدام بیش از 10 KB. گزارش `ci-screenshot-capture.txt` داخل ZIP موجود است.
> 6. Assemble و Upload فایل اجرایی، ZIP توزیع و ZIP تصاویر: PASS.
>
> ### وضعیت واقعی تنظیمات چاپ
> - Material & Size در Control Center مستقیماً پروفایل کاری، عرض/طول رول، Mirror پیش‌فرض و ثبت Windows Custom Paper Form را مدیریت می‌کند.
> - گزینه‌های پیشرفته به‌صورت کنترل‌های واقعی در صفحهٔ OEM بومی HOSACO Print Preferences وجود دارند: عرض/طول، Margin از 0 تا 100 mm، Offset X/Y از ±1000 mm، Artwork Rotation برابر 0 یا 90 درجه، Placement برابر Start edge / Center / Fit to sheet و Mirror.
> - این مقادیر در private DEVMODE و HOSACO PrintTicket ذخیره می‌شوند؛ فیلتر آن‌ها را می‌خواند و مبدل برداری Rotation، Fit/Center، Margin، Offset، clipping و Mirror را روی مسیر خروجی اعمال می‌کند. آزمون round-trip مربوط به OEM PrintTicket/DEVMODE در Run #371 قبلاً PASS شده است.
> - Portrait/Landscape استاندارد ویندوز در Feature مربوط به Orientation در GPD تعریف شده و از Windows Layout/Page Setup انتخاب می‌شود؛ این گزینه از Artwork Rotation اختصاصی HOSACO جداست.
> - **محدودیت UI باقی‌مانده:** Control Center هنوز تمام گزینه‌های advanced را به‌صورت فیلدهای مستقل داخل داشبورد نشان نمی‌دهد؛ برای Margin، Offset، Rotation و Placement باید دکمهٔ Printer Preferences را باز کرد. این موضوع در README و متن UI شفاف شده است؛ کنترل نمایشی/بی‌اثر به برنامه اضافه نشده است.
> - Print Preview داخل Control Center یک مرجع شماتیک رسانه/چیدمان است، نه تصویر سند جاری FreeHand. پیش‌نمایش واقعی و جابه‌جایی طرح در FreeHand با File > Print > HOSACO HC-630 > Preview انجام می‌شود. در Run #13 خلاصهٔ Orientation به Windows Layout ارجاع می‌دهد و متن PAGE BOUNDS کوتاه شده تا پنل تنظیمات خوانا بماند.
>
> ### محدودهٔ پذیرش و کار باز
> - Build، استخراج بسته، smoke test ساختار UI، اجرای رمزگشای خطا و ساخت screenshots موفق‌اند.
> - این Workflow هیچ نصب روی رایانهٔ کاربر، چاپ فیزیکی، حرکت پلاتر یا تست صف واقعی انجام نداده است. این نتایج را با پذیرش فیزیکی یکی ندان.
> - گواهی درایور self-signed محلی است؛ بسته WHQL یا امضای تجاری ندارد و کاربر باید آگاهانه به گواهی اعتماد کند.
> - مسیر نصب فعلی از صفحهٔ Device & Port و صفحهٔ Installation status انجام می‌شود؛ Wizard چهارمرحله‌ای جداگانهٔ کارت‌محور در تصویر مرجع هنوز پیاده‌سازی نشده است.
> - راهنمای نصب فارسی در تحویل این مرحله با نام `HOSACO-Install-Guide-FA.txt` همراه است.
> - اگر ادامهٔ کار لازم شد، فقط اختلاف‌های مشخص باقی‌ماندهٔ UI/تجربهٔ کاربر و ارزیابی نصب روی Windows هدف را پیگیری کن؛ ماتریس تشخیصی قدیمی GDI/صف را بدون فرضیهٔ جدید تکرار نکن.
> ---

این سند مرجع رسمی ادامهٔ پروژه در چت‌های جدید است. هدف پروژه در طول به‌روزرسانی‌ها ثابت می‌ماند. **هر چت جدید باید ابتدا این سند و سپس وضعیت واقعی شاخه و آخرین CI را بررسی کند و از اولین کار بازِ ثبت‌شده ادامه دهد.** نتیجهٔ آزمایش‌نشده نباید موفق فرض شود.

## 1) هدف قطعی پروژه — غیرقابل تغییر مگر با درخواست صریح کاربر

ساخت و تحویل یک **درایور چاپگر مستقل و قابل نصب برای پلاتر/کاتر HOSACO HC-630** در ویندوزهای x64 شامل Windows 8، 8.1، 10 و 11.

پس از نصب، دستگاه باید مانند یک Printer معمولی در Windows دیده شود و کاربر بتواند از مسیر استاندارد Print برنامه‌های برداری مانند CorelDRAW، Adobe Illustrator، AutoCAD، FreeHand و نرم‌افزارهای مشابه برای آن خروجی بفرستد.

**Inkcut جزئی از محصول نهایی نیست و نباید برای نصب، اجرا یا استفاده از درایور لازم باشد.** فقط می‌توان از کد، تعریف دستگاه و پروتکل Inkcut به‌عنوان مرجع مهندسی در کنار فایل‌های درایور قدیمی HOSACO استفاده کرد. این پروژه ساخت پلاگین Inkcut یا اتصال درایور به Inkcut نیست.

هدف تحویل یک بستهٔ مستقل ویندوزی است؛ نه صرفاً کتابخانه، اسکریپت ارسال فرمان، پلاگین یا نمونهٔ آزمایشی.

## 2) معماری و تصمیم فعلی مسیر توسعه

هدف معماری چاپ:

1. برنامهٔ طراحی از رابط استاندارد چاپ ویندوز استفاده کند.
2. Windows سند را وارد مسیر چاپ استاندارد کند (برای برنامه‌های GDI، مسیر تبدیل GDI به XPS نیز باید بررسی شود).
3. فیلتر بومی HOSACO، هندسهٔ برداری پشتیبانی‌شدهٔ XPS را به فرمان‌های دستگاه تبدیل کند.
4. خروجی PDL/HP-GL مورد انتظار به صف چاپ تحویل و از پورت تنظیم‌شدهٔ کاربر (از جمله COM مربوط به CH341) ارسال شود.

### تصمیم مهندسی فعلی

- پیاده‌سازی V4 قبلاً مسیر اصلی بوده است، اما در CI ایجاد صف برای درایور HOSACO V4 هنوز شکست می‌خورد؛ حتی بسته‌های V4 تشخیصی حداقلی و پایه نیز پس از ثبت موفق، صف نمی‌سازند.
- در مسیر V3/XPSDrv، Run #220 با ترکیب PAPERADD در GPD تشخیصی، GDI روی صف اصلی V3 را هم با کاغذ پیش‌فرض LETTER و هم با CUSTOMSIZE صریح 300×400 صدم اینچ PASS کرد. GDI برداری روی صف Capture و WPF/XPS نیز PASS شدند و دو PDL معتبر HC-630 هرکدام ۷۶ بایت بودند. Run #218 قبلاً PAPERADD_EMPTY و PAPERADD_IN را روی Unidrv کنترل تأیید کرده بود.
- با وجود PASS کامل مسیر چاپ V3، Job کلی Smoke در Run #220 هنوز FAIL است: ساخت صف V4 و صف تشخیصی Unidrv بدون Hardware ID شکست می‌خورند؛ GDI کنترل Generic/Text Only موفق است اما GDI روی صف Unidrv سفارشی HC-630 در کنترل تشخیصی FAIL می‌ماند. بنابراین V3 موفق را نباید با شکست کنترل V4/Unidrv یکی دانست. Run #219 به‌علت Workflow خراب اصلاً Job نداشت.
- مسیر اجرایی بعدی: تثبیت بستهٔ مستقل V3/XPSDrv برای نصب واقعی و صف جدید امن؛ جدا کردن Gate موفق V3 از تست‌های تشخیصی V4/Unidrv که اکنون مانع Smoke کلی شده‌اند؛ سپس بررسی علت شکست ایجاد صف V4/No-Hardware-ID بدون دست‌زدن به صف موجود کاربر. Installer فعلی هنوز از `driver-core/package-template` مبتنی بر V4 تغذیه می‌شود و تا اتصال آن به INF/GPD/manifest/filt‌er مسیر V3 محصول قابل تحویل نیست.
- فیلتر نباید برای بازکردن COM به Inkcut یا Runtime خارجی متکی باشد. پورت واقعی فقط در مرحلهٔ ارسال از مسیر صف ویندوز استفاده می‌شود.

## 3) مخزن، شاخه و مسیرهای اصلی

- مخزن: https://github.com/ehsanahangar/hosaco
- شاخهٔ فعال توسعه: `hc630-standalone-driver-v1`
- لینک شاخه: https://github.com/ehsanahangar/hosaco/tree/hc630-standalone-driver-v1
- آخرین تغییر کد/Workflow: `a83d5ee5152c253dc3ae62a855798d83cfe1e5ec` — بازیابی Workflow سالم از commit `c5a89e06818c97877c3b75e60c75b08a388989ef` و انتقال ترکیب PAPERADD موفق به GPD مسیر V3؛ آزمون GDI پیش‌فرض و CUSTOMSIZE روی صف اصلی V3 اضافه شد. این SHA در Run #220 با موفقیت مسیر چاپ V3 را تأیید کرد.
- پیام کامیت: `test: restore workflow and validate V3 PAPERADD GDI`
- کامیت: https://github.com/ehsanahangar/hosaco/commit/a83d5ee5152c253dc3ae62a855798d83cfe1e5ec
- فایل Workflow پس از بازیابی: ۱۹۱٬۱۸۲ بایت و ۳٬۲۰۷ خط؛ شامل guard صحیح Old/New و ماتریس کامل PaperSize قبلی است.
- تغییر جدید در `.github/workflows/build-windows.yml`: در GPD مسیر V3 فقط Option سفارشی CUSTOMSIZE از GPD محصول جایگزین می‌شود و فهرست استاندارد TTY و LETTER پیش‌فرض حفظ می‌گردد؛ سپس GDI پیش‌فرض و GDI سفارشی 300×400 صدم اینچ مستقیماً روی صف اصلی V3 متصل به NUL آزمایش می‌شوند.
- HEAD کد/Workflow: `a83d5ee5152c253dc3ae62a855798d83cfe1e5ec`. آخرین commit مستنداتی پیش از این ثبت: `8e102d309087fef20f9e6e623029468a793e18f7`. Run #220 روی همین SHA کد/Workflow تکمیل شده است؛ این به‌روزرسانی فقط مستندات است.
- وضعیت HEAD نهایی شاخه و کامیت‌های بعدی مستندات را در شروع هر چت جدید مستقیماً از GitHub بررسی کن.
- فایل مرجع همین سند: `driver-core/PROJECT-CHECKPOINT-FA.md`

مسیرهای اصلی کد و مسئولیت آن‌ها:

| مسیر | مسئولیت |
|---|---|
| `driver-core/src/HosacoProtocol.cpp` و `driver-core/src/HosacoProtocol.hpp` | ساخت فرمان‌های دستگاه و هستهٔ پروتکل |
| `driver-core/src/XpsGeometry.cpp` و `driver-core/src/XpsJobConverter.cpp` | هندسه، clipping و تبدیل مسیرهای برداری XPS به فرمان‌های HC-630 |
| `driver-core/windows-filter/` | فیلتر بومی XPS و اتصال آن به pipeline چاپ |
| `driver-core/package-template/` | فایل‌های بسته، INF/GPD/manifest/pipeline و اجزای نصب |
| `driver-core/tests/` | تست‌های واحد و ابزارهای آزمون |
| `driver-core/tests/XpsPipelineSmoke/` | ابزار آزمون مسیر چاپ WPF/XPS و Win32/GDI |
| `tools/HOSACO-ControlCenter/` | ابزار کنترل و نصب مستقل از Inkcut |
| `.github/workflows/build-windows.yml` | ساخت، بسته‌بندی و آزمون‌های CI |

شاخه‌های قدیمی را حذف یا با شاخهٔ فعال مخلوط نکن. تغییرات توسعه باید روی `hc630-standalone-driver-v1` انجام شوند، مگر تصمیم صریح دیگری گرفته شود.

## 4) وضعیت پروتکل و سخت‌افزار — موارد تأییدشده

- دستگاه: HOSACO HC-630، اتصال سریال از طریق مبدل CH341 USB-to-Serial
- شناسهٔ سخت‌افزاری ثبت‌شده: `USB\\VID_4348&PID_5523`
- تنظیم سریال آزمون موفق: 9600 baud، 8 data bits، بدون parity، یک stop bit، XON/XOFF
- DTR و RTS خاموش
- مقیاس کنترلر: 40 واحد دستگاه به ازای هر میلی‌متر (1016 واحد به ازای اینچ)
- یک تست فیزیکی موفق ثبت شده: رسم مربع 40×40 میلی‌متر با قلم، روی COM7
- فرمان تست ثبت‌شده:

```text
\r\n;IN;PA0,0;PU1000,1000;PD2600,1000,2600,2600,1000,2600,1000,1000;PU0,0;!PG;
```

این شواهد فقط همان تست مربع با قلم و همان تنظیمات را تأیید می‌کنند. نباید از آن پشتیبانی قطعی همهٔ فرمان‌های HP-GL، سرعت/فشار ابزار، همهٔ اندازه‌های کاغذ یا همهٔ سناریوهای برش نتیجه گرفت. تست سخت‌افزار بعدی فقط با قلم و بدون تیغه انجام شود.

## 5) وضعیت فنی کد

- هستهٔ C++ پروتکل و هندسه ساخته می‌شود.
- تست‌های خودکار `ProtocolTests` و `XpsGeometryTests` در CI موفق بوده‌اند.
- `XpsJobConverter.cpp` واحد DIP را با ضریب 25.4/96 به میلی‌متر تبدیل می‌کند و مقیاس دستگاه را از `PageOptions.unitsPerMm` می‌گیرد؛ مقدار سخت‌افزاری ثبت‌شده 40 واحد بر میلی‌متر است.
- فیلتر XPS بومی ساخته می‌شود.
- بستهٔ x64 در CI ساخته و امضا می‌شود؛ امضای CI با گواهی موقت Self-Signed است و به معنی گواهی تجاری/WHQL یا اعتماد پیش‌فرض Windows کاربر نیست.
- ابزار نصب مستقل در Runهای #216، #217 و #218 به‌صورت self-contained ساخته شد؛ در #218 ساخت Setup و بستهٔ امضاشده **PASS** بود، اما چون دروازهٔ چاپ V3/GDI شکست خورد، Artifact نصب‌کننده منتشر نشد (**SKIPPED**). Run #220 در حال اعتبارسنجی Workflow اصلاح‌شده است؛ تا PASS شدن دروازهٔ چاپ، نصب‌کننده برای تحویل تأیید نشده است.
- ساخت DLL، ساخت CAT، امضای تستی، GPDCheck و Publish ابزار نصب به‌تنهایی معیار تحویل نیستند.

## 6) آخرین وضعیت CI و نتایج قطعی

### آخرین اجرای CI: Run #220 — SUCCESS با V3 PASS / Smoke کلی FAIL

- Run: **#220**؛ شناسه `46613810394`؛ [جزئیات اجرا](https://github.com/ehsanahangar/hosaco/actions/runs/46613810394)؛ SHA اجراشده `a83d5ee5152c253dc3ae62a855798d83cfe1e5ec`.
- نتیجهٔ GitHub Actions کلی **SUCCESS** است، زیرا Workflow موفقیت دروازهٔ V3/XPSDrv را به‌عنوان معیار موفقیت جایگزین می‌پذیرد؛ اما گزارش Smoke داخلی همچنان `HOSACO queue smoke test: FAIL` ثبت کرده است. این دو سطح نتیجه را نباید یکی دانست.
- Job هسته/تست‌های Windows x64: **PASS**. Job درایور: Build، Sign، GPDCheck، ساخت Installer self-contained و آماده‌سازی Artifact: **PASS**. Artifact بستهٔ درایور: `15469364779`؛ Artifact ابزار آزمون Pen: `15469900097`.
- **دروازهٔ مسیر اصلی V3/XPSDrv: PASS کامل.** GDI StartDoc روی صف اصلی V3 متصل به `HOSACO-CI-NULL:` با کاغذ پیش‌فرض: **PASS**؛ GDI با CUSTOMSIZE صریح 300×400 صدم اینچ: **PASS**؛ GDI برداری روی صف File-Port capture: **PASS**؛ WPF/XPS روی همان مسیر V3: **PASS**. گزارش صریح Workflow: `V3 XPSDrv combined WPF/XPS and GDI pipeline: PASS` و PDLهای GDI و WPF/XPS هرکدام ۷۶ بایت هستند.
- **تست‌های تشخیصی باقی‌مانده و ناموفق:** ساخت صف V4 با پیام `PrintUIEntry did not create the expected HOSACO queue` شکست خورد؛ ساخت صف V3 Unidrv بدون Hardware ID با CIM exception و HResult `0x80131500` شکست خورد؛ GDI کنترل Generic/Text Only PASS اما GDI روی صف Unidrv سفارشی HC-630 FAIL و `Win32Exception (6): The handle is invalid` شد. شکست این کنترل‌ها نباید PASS مسیر اصلی V3/XPSDrv را مخدوش کند، اما علت‌شان باید جداگانه روشن شود.
- گزارش Smoke: `HOSACO queue smoke test: FAIL`؛ `V3 XPSDrv combined WPF/XPS and GDI pipeline: PASS`. بنابراین Run در سطح GitHub SUCCESS اما بسته هنوز تحویل نهایی نیست.
- هیچ COM باز نشد و هیچ Plotter یا حرکت فیزیکی در این Run رخ نداد. آزمون‌ها روی NUL/File Port بودند.
- Workflow سالم ۱۹۱٬۱۸۲ بایت و ۳٬۲۰۷ خط دارد. در GPD مسیر V3، فهرست استاندارد TTY و LETTER حفظ شده و فقط Option سفارشی CUSTOMSIZE با Option نسبی HC-630 جایگزین می‌شود.

### آخرین اجرای بدون Job: Run #219 — Workflow نامعتبر

- Run: **#219**؛ شناسه `46612097092`؛ [جزئیات اجرا](https://github.com/ehsanahangar/hosaco/actions/runs/46612097092)؛ commit `c513a0d9a1801db7834a37f6124d876388d86ec4`.
- هیچ Job یا Artifactی ایجاد نشد؛ بنابراین این Run هیچ نتیجهٔ فنی دربارهٔ GPD، صف، GDI یا WPF/XPS ندارد.
- فایل Workflow در آن commit به‌اشتباه ۶۶۳٬۳۴۲ بایت و ۱۰٬۸۳۲ خط شده بود، درحالی‌که نسخهٔ سالم مبنا ۱۸۶٬۸۷۰ بایت و ۳٬۱۴۷ خط داشت. این خطا ناشی از جایگزینی رشته‌ای JavaScript بود که Regex انتهای‌یافته به `$` را به‌عنوان توکن continuation تفسیر کرد.
- فایل با نسخهٔ سالم مبنا از commit `c5a89e06818c97877c3b75e60c75b08a388989ef` بازیابی و اصلاح PAPERADD با جایگزینی callback امن ثبت شد. فایل بازیابی‌شده پیش از ثبت از نظر اندازه، تعداد خطوط، یکتایی Header و وجود guardها اعتبارسنجی شد.

### آخرین اجرای فنی کامل: Run #218 — FAIL دروازهٔ پذیرش چاپ

- Run: **#218**؛ شناسه `46609468353`؛ [جزئیات اجرا](https://github.com/ehsanahangar/hosaco/actions/runs/46609468353)؛ SHA اجراشده `f08d8b97714725dbedefd01cc5cb75b28362ab6c`.
- Job هسته و تست‌های Windows x64: **PASS**. ساخت و امضای بسته، GPDCheck و ساخت self-contained Installer: **PASS**. دروازهٔ نهایی چاپ **FAIL** و انتشار Artifact نصب‌کننده **SKIPPED** شد.
- Artifact آزمون: `15468595160`؛ SHA256: `a084b19d0f82ac021cae14bac5cfa35dc9aa1e2609391975b32f5f0869603d50`. فایل `queue-smoke-test.txt` و GPDهای Variant بررسی شدند.
- ماتریس GDI روی صف‌های Unidrv موقت متصل به NUL:
  - `PAPERADD_EMPTY`: صف **PASS**؛ GDI پیش‌فرض LETTER **PASS**؛ GDI صریح 300×400 **PASS**.
  - `PAPERADD_IN`: صف **PASS**؛ GDI پیش‌فرض LETTER **PASS**؛ GDI صریح 300×400 **PASS**.
  - `CUSTOMONLY_IN`: صف **PASS**؛ GDI پیش‌فرض **FAIL**؛ GDI صریح 300×400 **PASS**.
  - `PAPERSIZE` با CUSTOMSIZE تنها و پیش‌فرض سفارشی: صف **PASS**؛ GDI پیش‌فرض **FAIL**.
  - Baseline inbox TTY: GDI **PASS**؛ ROOTCOMBO بدون بلوک PaperSize سفارشی: GDI **PASS**.
- مسیر V3/XPSDrv اصلی: صف با `WinPrint/RAW` **PASS**؛ کنترل GDI inbox Generic/Text Only **PASS**؛ کنترل Unidrv با CUSTOMSIZE HC-630 **FAIL**؛ GDI روی صف V3/XPSDrv **FAIL**؛ WPF/XPS روی همان مسیر **PASS** و PDL معتبر ۷۶ بایتی تولید شد. این نتیجه نشان می‌دهد PAPERADD در Unidrv کنترل جواب می‌دهد، اما هنوز به GPD صف اصلی V3 منتقل نشده بود.
- تمام ماتریس‌های #218 فقط روی NUL یا File Port آزمایش شدند؛ هیچ COM یا دستگاه HC-630 استفاده نشد.

### آخرین اجرای کامل: Run #217 — FAIL

- Run: **#217**؛ شناسه `46608553103`؛ [جزئیات اجرا](https://github.com/ehsanahangar/hosaco/actions/runs/46608553103)؛ SHA کد/Workflow: `c476879535f07e6503baf1d7d48bbcb4c6e4f884`.
- Job هسته و تست‌های Windows x64: **PASS**. Build و امضای بسته، build ابزار نصب، build ابزار Smoke و GPDCheck: **PASS**. Job بسته به‌علت شکست دروازهٔ پذیرش چاپ **FAIL** شد؛ انتشار Artifact نصب‌کننده **SKIPPED** شد.
- Artifact آزمون: `15467043078`؛ SHA256: `288c91ec19b67496f54d682b0dd99faf65b854cc37d4407d480b627ee978f8d7`. فایل `queue-smoke-test.txt` نشان داد PAPERADD_EMPTY، PAPERADD_IN و CUSTOMONLY_IN در `Prepare one-attribute GPD` به علت تبدیل `$variant.Old` به رشتهٔ خالی متوقف شدند؛ برای این سه Variant ساخت صف و GDI **NOT RUN** بود.
- کنترل GDI inbox TTY: **PASS**؛ PAPER SIZE سفارشی فعلی HC-630: صف **PASS** ولی GDI default **FAIL**؛ ROOTCOMBO بدون بلوک PaperSize سفارشی: GDI **PASS**. MASTERUNITS/RESOURCEDLL/MAXCOPIES همراه PaperSize فعلی: GDI **FAIL**. WPF/XPS: **PASS** و PDL معتبر ۷۶ بایتی. GDI روی صف اصلی HOSACO هنوز با Win32 error 6 شکست می‌خورد.
- اصلاح بعدی در `f08d8b9` شرط `Old/New` را محدود کرد؛ نتیجهٔ آن فقط پس از تکمیل Run #218 مشخص می‌شود.

### سابقهٔ مبنایی: Run #202 (تاریخی)

- Workflow: HOSACO HC-630 Windows x64 validation
- Run: **#202**
- شناسه: `46592843483`
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/46592843483
- Commit: `62d62013474a09e196fea39cafcb2b1ad51420ff`
- تاریخ اجرا: 2026-12-01
- نتیجهٔ کلی: **failure**
- Job هسته و تست‌های Windows x64: **موفق**
- Job ساخت/امضای بسته و آزمون صف: ساخت و بسته‌بندی موفق؛ شکست در انتهای آزمون ایجاد صف.

### یافته‌های مهم Run #202

1. **هسته و تست‌ها:** Build و CTest موفق بوده‌اند.
2. **بستهٔ V4 اصلی:** staging/ثبت درایور انجام شده و اطلاعات آن به‌صورت MajorVersion=4 و IsPackageAware=True گزارش شده است؛ اما ایجاد صف HOSACO شکست خورده است.
3. **دو بستهٔ تشخیصی V4:** بستهٔ Minimal V4 و بستهٔ Basic V4 پس از اصلاح pipelineconfig در Driver Store ثبت شده و مشخصات V4 آن‌ها قابل مشاهده بوده است؛ با این حال ایجاد صف برای هر دو نیز شکست خورده است. پس علت را نباید فقط به GPD اختصاصی HC-630 یا یک گزینهٔ خاص GPD نسبت داد.
4. روش‌های ایجاد صف شامل `Add-Printer` و `AddPrinterW` در مسیرهای آزمایش‌شده ناموفق بوده‌اند. خطای ثبت‌شده برای ایجاد صف اصلی HRESULT `0x800703eb` و Win32 error `1003` (Cannot complete this function) است. اجرای PrintUIEntry با exit code صفر نیز صف مورد انتظار را ایجاد نکرده است.
5. **کنترل‌های ویندوز:** صف کنترل Microsoft IPP Class Driver V4 در همان محیط ساخته شده است؛ بنابراین نمی‌توان شکست را به ازکارافتادن کلی V4 یا Print Spooler نسبت داد.
6. **V3/XPSDrv:** بستهٔ V3/XPSDrv تشخیصی با موفقیت ثبت شده و صف محلی آن با `PrintProcessor=WinPrint` و `Datatype=RAW` ایجاد و تأیید شده است. این فعلاً مهم‌ترین مسیر جایگزین برای آزمون pipeline است.
7. **V3 plain Unidrv:** بعضی بسته‌های پایه/تشخیصی V3 Unidrv صف ایجاد نکرده‌اند. این نتیجه را نباید به V3/XPSDrv تعمیم داد؛ صف V3/XPSDrv جداگانه موفق بوده است.
8. **Inbox TTY GPD mirror:** آزمون آینه‌سازی GPD مبتنی بر TTY در CI موفقیت ایجاد صف داشته است. CUSTOMSIZE در آن آزمایش به‌تنهایی عامل شکست شناخته نشد.
9. **XPS Pipeline Smoke:** ابزار `XpsPipelineSmoke` ساخته شده است، اما اجرای WPF/XPS و Win32/GDI در این Run با وضعیت **SKIPPED** ثبت شده است. علت: در `.github/workflows/build-windows.yml` اجرای این مرحله پشت شرط `if ($passed)` قرار دارد و این متغیر به موفقیت مسیر صف اصلی V4 وابسته است.
10. صف V3/XPSDrv پایین‌تر در همان Workflow ساخته می‌شود، یعنی بعد از مرحله‌ای که XPS Pipeline Smoke را Skip می‌کند. در نتیجه وجود صف موفق V3 هنوز به معنی آزمایش شدن واقعی فیلتر روی آن صف نیست.

### تفسیر صحیح نتیجهٔ Run #202

- ساخت و تست هسته: موفق.
- ساخت و امضای تستی بسته: موفق.
- ثبت بسته‌های V4: موفق.
- ایجاد صف HOSACO V4: ناموفق.
- ایجاد صف V3/XPSDrv: موفق.
- عبور job واقعی WPF/XPS و GDI از فیلتر و تولید PDL: **هنوز آزمون نشده**.
- بنابراین درایور مستقل هنوز آمادهٔ تحویل یا نصب روی سیستم کاربر نیست.

Artifact آزمون و فایل `queue-smoke-test.txt` در صفحهٔ Run #202 قابل دسترسی‌اند. Job مربوط به ساخت/آزمون بسته با شناسهٔ `142455054965` و Job هسته با شناسهٔ `142454677717` اجرا شده‌اند.

### نتایج آزمون واقعی مسیر V3/XPSDrv — Run #204

- Run: [#204](https://github.com/ehsanahangar/hosaco/actions/runs/46597672278)
- Commit: `0a1519f52c5fef568e76b8dabfe410543d267364`
- نتیجهٔ کلی CI: **FAIL**؛ تست‌های هسته موفق، Job بسته شکست خورد.
- صف V3/XPSDrv با `PrintProcessor=WinPrint` و `Datatype=RAW` ایجاد شد و آزمون Pipeline واقعاً اجرا شد.
- **WPF/XPS: PASS.** فیلتر روی صف V3/XPSDrv یک فایل PDL معتبر ۷۶ بایتی ساخت. محتوای واقعی Artifact:

```text
\r\n;IN;PA0,0;PU1416,1416;PD2432,1416,2432,2432,1416,2432,1416,1416;PU0,0;!PG;
```

- اختلاف مختصات ضلع مربع برابر 1016 واحد است؛ با مقیاس 40 واحد/mm، برابر 25.4 میلی‌متر می‌شود. این نتیجه تبدیل هندسهٔ WPF/XPS به PDL را در محیط CI تأیید می‌کند.
- **Win32 GDI: FAIL.** خطای `System.ComponentModel.Win32Exception (6): The handle is invalid` در `System.Drawing.Printing.StandardPrintController.OnStartPrint` رخ داده است؛ یعنی Job پیش از رسیدن به رویداد رسم/تولید PDL در شروع چاپ GDI متوقف شده است.
- V4 همچنان صف اصلی HOSACO را ایجاد نکرد و Pipeline اختصاصی V4 در همین Run با وضعیت SKIPPED ثبت شد.
- Artifact اصلی آزمون: `15462317823` با نام `HOSACO-HC630-Driver-Windows-8-to-11-x64-Test`. فایل `HOSACO-V3-XPSDrv-PDL-Capture/WPF-XPS.pdl` از آن استخراج و محتوایش بررسی شد. به دلیل شکست GDI، فایل PDL مستقل GDI تولید نشد.
- هیچ COM واقعی یا دستگاه HC-630 در این تست استفاده نشد.

### آزمایش PAGE و اصلاح Workflow — Runهای #205 تا #207

- بر اساس نتیجهٔ Run #204، یک آزمایش کنترل‌شده تعریف شد: GPD تشخیصی V3/XPSDrv که از GPD مرجع Generic / Text Only ساخته می‌شود، پس از درج ویژگی‌های ریشه و `MaxCopies` از `PrinterType: TTY` به `PrinterType: PAGE` تبدیل شود. هدف، آزمودن مسیر گرافیکی GDI است؛ علت خطای GDI هنوز قطعی اثبات نشده است.
- Run #205: [لینک](https://github.com/ehsanahangar/hosaco/actions/runs/46598898800)، commit `38b156846d7b4e62ff9334b78a3e0c8d97dfd103`. Workflow به‌علت درج ناخواستهٔ بلوک تکراری در مرحلهٔ Build V3 و ناقص‌شدن خط شرط GPD خراب شد؛ Run هیچ Job یا Artifactی نداشت و **آزمون فنی PAGE محسوب نمی‌شود**.
- Run #206: [لینک](https://github.com/ehsanahangar/hosaco/actions/runs/46599333585)، commit `72719702933c370181292096dadc6132b71ffec9`. این نسخه فقط بخشی از خط معیوب را ترمیم کرده بود و بلوک تکراری همچنان وجود داشت؛ Run هیچ Job یا Artifactی نداشت و **آزمون فنی PAGE محسوب نمی‌شود**.
- در commit `b849bf1bbff2a7147039fb4b1443791ac9e94c46` فایل Workflow از نسخهٔ سالم Run #204 بازیابی شد؛ اصلاحات گزارش مستقل GDI/WPF روی آن اعمال شد و آزمایش PAGE اضافه شد. بلوک‌های تکراری Runهای نامعتبر قبلی در این نسخه وجود نداشتند.
- Run #207: [لینک](https://github.com/ehsanahangar/hosaco/actions/runs/46599721152)، commit `b849bf1bbff2a7147039fb4b1443791ac9e94c46`. نتیجهٔ نهایی CI: **FAIL**.
  - ساخت/امضای بسته، ساخت GPD تشخیصی PAGE، و GPDCheck همگی PASS شدند.
  - Driver تشخیصی V3/XPSDrv در Driver Store ثبت و در inventory دیده شد، اما ساخت صف محلی آن با `WinPrint/RAW` شکست خورد: Add-Printer با `HRESULT 0x800703eb` و فراخوانی بومی AddPrinterW با خطای 1003 (`Cannot complete this function`).
  - صف‌های کنترل Microsoft Print To PDF، کنترل V4، کنترل V3 موجود Generic / Text Only و آزمون جداسازی HC-630 CUSTOMSIZE با GPD از نوع TTY موفق شدند.
  - ماتریس ویژگی‌های ریشه: MASTERUNITS=PASS، RESOURCEDLL=PASS، MAXCOPIES=PASS؛ فقط تغییر مستقل `PrinterType: TTY -> PAGE` در ثبت/ساخت صف FAIL شد.
  - بنابراین در این Run مسیرهای GDI و WPF/XPS روی V3/XPSDrv هر دو **SKIPPED** شدند؛ هیچ PDL جدیدی تولید نشد. Run #207 آزمون GDI محسوب نمی‌شود و PAGE برای این GPD مبنای قابل استفاده‌ای نیست.
  - Artifact آزمون: `15463585552`، شامل گزارش `queue-smoke-test.txt` و بستهٔ امضاشده؛ پوشهٔ PDL Capture خالی بود.

### سابقهٔ نزدیک CI که باید از تکرار اشتباه جلوگیری کند

- Run #201: https://github.com/ehsanahangar/hosaco/actions/runs/46592246382
- Commit آن: `857517aa6587a054a498f1abca4cffcd35c27ca8`
- در آن اجرا، بعضی بسته‌های تشخیصی V4 فاقد `pipelineconfig.xml` لازم بودند و رویداد PrintService مربوط به نبود آن گزارش شده بود؛ بنابراین نتیجهٔ شکست همان بسته‌های ناقص را نباید مبنای تشخیص نهایی دانست.
- Commit `62d6201` فایل `pipelineconfig.xml` با محتوای خالی معتبر `<Filters />` را به بسته‌های تشخیصی V4 اضافه کرد. Run #202 بعد از این اصلاح اجرا شد و نشان داد که با وجود ثبت موفق بسته‌های V4، ایجاد صف آن‌ها همچنان شکست می‌خورد.
- در حال حاضر نیاز نیست آزمایش‌های ناقص Run #201 یا تغییرات مربوط به اضافه‌کردن pipelineconfig دوباره تکرار شوند.

## 7) محدودیت‌های فعلی فیلتر XPS

فیلتر فعلی فقط مسیرهای برداری صریح `Path.Data` را در سند تک‌صفحه‌ای پردازش می‌کند. موارد زیر هنوز به‌طور کامل پشتیبانی/اعتبارسنجی نشده‌اند:

- XPS Glyphs و متن زنده؛ متن باید فعلاً قبل از چاپ به Curve/Outline تبدیل شود.
- تصاویر Raster
- Brushها و Resourceها
- Path.Data مبتنی بر Resource
- برخی Clipها، Opacity/Transparency و Dashها
- سندهای چندصفحه‌ای

تا زمان پیاده‌سازی و آزمون، نباید سازگاری کامل با CorelDRAW، Illustrator، AutoCAD یا همهٔ انواع سند اعلام شود. باید خروجی برنامه‌های واقعی به‌صورت جداگانه آزمایش شود.

## 8) وضعیت نصب روی رایانهٔ کاربر — خط قرمز ایمنی

آخرین وضعیت گزارش‌شده از Windows 11 کاربر:

- Queue: `HOSACO HC-630`
- Driver: `HOSACO HC-630 Plotter`
- Port: `COM9:`
- Datatype: `RAW`
- Print Processor: `winprint`
- نسخهٔ نصب‌شدهٔ گزارش‌شده: `0.5.1.0`
- مسیر INF در Driver Store در آخرین گزارش: `C:\\Windows\\System32\\DriverStore\\FileRepository\\hosaco-hc630.inf_amd64_95ce6cbc56575a27\\hosaco-hc630.inf`

این وضعیت ممکن است از زمان ثبت تغییر کرده باشد، اما تا دریافت اطلاعات تازه باید محافظه‌کارانه فرض شود که صف، پورت COM9، RAW و winprint فعال و مهم‌اند.

**ممنوع:**
- حذف، بازسازی، تغییر پورت، تغییر Datatype یا Print Processor صف فعلی
- اجرای Installer/Updater روی رایانهٔ کاربر پیش از اعتبارسنجی کامل بسته و مسیر ارتقا
- ارسال تست حرکتی به دستگاه بدون تأیید صریح کاربر و رعایت تست قلم/بدون تیغه
- استفاده از COM9 یا هر پورت سخت‌افزاری واقعی کاربر در CI

تمام آزمون‌های CI باید از پورت Null محلی یا File Port موقت استفاده کنند. نصب‌کنندهٔ فعلی برای ایجاد صف جدید طراحی شده و نباید برای ارتقای صف هم‌نام موجود استفاده شود. مسیر ارتقای درجا هنوز باید طراحی و اعتبارسنجی شود.

## 9) نقشهٔ راه اجرایی — از همین نقطه ادامه بده

### گام 1 — در حال تکمیل: تثبیت مسیرهای WPF/XPS و Win32/GDI در V3/XPSDrv

**نتیجهٔ معتبر فعلی: WPF/XPS به PDL صحیح تبدیل می‌شود؛ Win32 GDI هنوز شکست می‌خورد.** در نتیجه این گام کامل نشده است.

کامیت پایهٔ پیاده‌سازی آزمون مستقل:
`0a1519f52c5fef568e76b8dabfe410543d267364`

آخرین کامیت Workflow:
`f08d8b97714725dbedefd01cc5cb75b28362ab6c`

فایل‌های تغییرکرده در این مسیر:
- `.github/workflows/build-windows.yml`
- `driver-core/tests/XpsPipelineSmoke/Program.cs`

یافته‌های تأییدشده:
- صف V3/XPSDrv به‌صورت مستقل از صف V4 ایجاد می‌شود.
- صف Capture جداگانه با File Port محلی و تنظیمات `WinPrint/RAW` استفاده می‌کند؛ COM واقعی باز نمی‌شود.
- آزمون WPF/XPS روی صف V3/XPSDrv در Run #204 موفق شد و ۷۶ بایت PDL معتبر تولید کرد؛ مختصات ضلع مربع 1016 واحد (25.4 mm) است.
- آزمون Win32 GDI در شروع `StartDoc` با Win32 error 6 شکست خورد؛ هنوز PDL برای این مسیر نداریم.
- آزمایش تبدیل GPD تشخیصی از TTY به PAGE در Run #207 به مرحلهٔ چاپ نرسید: صف V3/XPSDrv ساخته نشد و ماتریس جداسازی نیز شکست مستقل PrinterType=PAGE را تأیید کرد. در commit `f35d3b62969682f4fd19b01f0c879001c4e9bd8e` این آزمایش از GPD اصلی حذف و TTY شناخته‌شدهٔ Run #204 بازگردانده شد؛ PAGE فقط در ماتریس جداسازی باقی مانده است.
- گزارش CI برای Win32 GDI و WPF/XPS وضعیت مستقل PASS/FAIL/SKIPPED ثبت می‌کند. شکست V4 مانع اجرای تست V3 نمی‌شود.
- در commit `172d3db14cb5c5d43007a4f5d0f4b6a142834d6a` ابزار Smoke به آرگومان اختیاری صف کنترل GDI مجهز شد؛ در صورت استفاده، یک صفحهٔ خالی را فقط برای رسیدن به `PrintPage` چاپ می‌کند و هیچ هندسه/حرکت پلاتر تولید نمی‌کند.
- در commit `4451ef5df6b84e5adb99a4d00aedfe3b79c7eccf` Workflow یک صف مرجع مستقل V3 از نوع Generic / Text Only با `WinPrint/RAW` روی File Port موقت می‌سازد و پیش از آزمون HOSACO، GDI `StartDoc` را روی آن اجرا می‌کند. صف و پورت موقت پس از تست حذف می‌شوند.
- در commit `2a7ad99bc8d8724dadc8b26cc29fbdc33cf68324` parsing گزارش اصلاح شد تا خطای ساخت صف کنترل با خروجی `NOT RUN` اشتباه نشود.
- در commit `ab4abba3488dee1ba78264878f1559d58c32f506` ابزار برای اجرای دو کنترل GDI مستقل (صف مرجع Generic/Text Only و صف HC-630 Unidrv) گسترش یافت.
- در commit `142c38000438cbd8dde08549c603b6132818f369` صف دوم GDI control با GPD مرجع TTY به‌همراه `CUSTOMSIZE` HC-630 و درایور Unidrv روی File Port موقت اضافه شد؛ Run #213 آزمون این کنترل است.
- در commit `28be5a980ba1899014afb0c4d844cdea0e0e0394` ابزار Smoke حالت `--gdi-control-only <queue>` اضافه کرد تا بتوان StartDoc را مستقل از تست کامل چاپ روی هر صف اجرا کرد.
- در commit `0b27430b27b170dbfbe0921371e338d06f40808b` ماتریس GPD توسعه یافت: GDI StartDoc روی GPD مرجع TTY و نسخه‌های تک‌تغییری PaperSize، MasterUnits، ResourceDLL، MaxCopies، ترکیب سه ویژگی ریشه و PAGE اجرا می‌شود. تمام صف‌ها فقط روی پورت NUL موقت قرار می‌گیرند.
- در commit `82cc67953f9ec8a08b3e0469ae2cf192c1019359` ابزار Smoke حالت `--gdi-custom-control <queue> 300 400` را اضافه کرد؛ با `PaperSize` صریح در .NET، ابعاد را به صدم اینچ می‌گیرد و به `PrintPage` می‌رسد یا خطا را ثبت می‌کند. این تست فقط به صف NUL موقت متصل است.
- Run #216 نشان داد تبدیل کامل PaperSize با `.Replace($rootHosacoPaper, ...)` در سه Variant جدید پیش از چاپ با `oldValue` خالی شکست می‌خورد. در commit `c476879535f07e6503baf1d7d48bbcb4c6e4f884` این بخش به جایگزینی Feature بر اساس موقعیت و عمق آکولادها تغییر کرد؛ guard هم اطمینان می‌دهد PAPERADD گزینهٔ CUSTOMSIZE و default LETTER را حفظ کند.
- در commit `f08d8b97714725dbedefd01cc5cb75b28362ab6c` شرط حلقهٔ Variantها اصلاح شد: شاخهٔ تغییر ویژگی ریشه تنها وقتی اجرا می‌شود که Hashtable هر دو کلید `Old` و `New` را داشته باشد؛ پیش از `String.Replace` نیز خالی‌نبودن آن‌ها assert می‌شود. Variantهای PAPERADD و CUSTOMONLY دیگر وارد این شاخه نمی‌شوند.
- همین commit در Workflow سه نوع PaperSize تفکیکی را می‌سازد: (الف) حفظ گزینه‌های استاندارد inbox مانند LETTER با CUSTOMSIZE فعلی و فرمان خالی؛ (ب) همان ساختار با `rcNameID=USER_DEFINED_SIZE_DISPLAY` و فرمان تشخیصی HP-GL `IN;`؛ (ج) CUSTOMSIZE تنها با همان metadata/command. برای هرکدام StartDoc پیش‌فرض و در صورت امکان PaperSize صریح 300×400 صدم اینچ تست می‌شود. اینها تست تشخیصی‌اند و هنوز تغییر GPD محصول نیستند.
- `IN;` در HP-GL فرمان معتبر Initialize است و برای reset وضعیت قابل برنامه‌ریزی به‌کار می‌رود؛ اما به‌تنهایی انتخاب بزرگ‌ترین اندازهٔ رول را اثبات نمی‌کند. بنابراین نتیجهٔ مثبت این Variant فقط نشان‌دهندهٔ اثر «فرمان غیرخالی/RCID» است و نباید بی‌واسطه به GPD تولیدی منتقل شود. منابع: Microsoft CUSTOMSIZE: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/supporting-user-defined-paper-sizes ؛ HP-GL/2 Reference: https://www.hp.com/ctg/Manual/bpl13211.pdf.
- فایل‌های PDL در صورت تولید با نام‌های `Win32-GDI.pdl` و `WPF-XPS.pdl` جداگانه در Artifact قرار می‌گیرند.
- Push صرفاً مستندات چک‌پوینت با `paths-ignore` از اجرای کامل CI معاف است.

**CI آخرین اجرا و نتیجهٔ آزمون کنترل GDI:**
- Run #208: https://github.com/ehsanahangar/hosaco/actions/runs/46602751451 — **FAIL**؛ TTY صف V3/XPSDrv را ساخت، WPF/XPS فایل PDL معتبر ۷۶ بایتی تولید کرد، GDI با Win32 error 6 در `StandardPrintController.OnStartPrint` شکست خورد. Artifact: `15463699989`.
- Run #209: https://github.com/ehsanahangar/hosaco/actions/runs/46603662843 — **FAIL**؛ نسخهٔ اولیهٔ ابزار کنترل GDI کامپایل شد، اما Workflow هنوز آرگومان کنترل را پاس نمی‌داد؛ بنابراین نتیجهٔ کنترل این Run قابل استفاده نیست.
- Run #210: https://github.com/ehsanahangar/hosaco/actions/runs/46603761923 — **FAIL**؛ Workflow صف Generic/Text Only را برای کنترل GDI به File Port موقت متصل کرد. Run #211 با اصلاح parsing گزارش، نتیجهٔ قطعی همین آزمون را ثبت کرد.
- Run #211: https://github.com/ehsanahangar/hosaco/actions/runs/46603872352، commit `2a7ad99bc8d8724dadc8b26cc29fbdc33cf68324` — نتیجهٔ نهایی CI **FAIL** دروازهٔ پذیرش چاپ.
  - ساخت هسته، بستهٔ درایور/امضای موقت و GPDCheck موفق شدند؛ صف V3/XPSDrv از GPD نوع TTY با `WinPrint/RAW` ساخته شد.
  - **GDI control روی Generic / Text Only V3: PASS**؛ کنترل خالی به رویداد `PrintPage` رسید.
  - **GDI روی صف HOSACO V3/XPSDrv: FAIL**؛ `System.ComponentModel.Win32Exception (6): The handle is invalid` در `System.Drawing.Printing.StandardPrintController.OnStartPrint`.
  - **WPF/XPS روی صف HOSACO: PASS**؛ PDL واقعی ۷۶ بایتی تولید شد و همان هندسه/فرمان‌های HC-630 اجراهای #204 و #208 را تکرار کرد.
  - نتیجهٔ کنترل می‌گوید `PrintDocument/StartDoc` به‌طور عمومی در Runner خراب نیست و `WinPrint/RAW` به‌تنهایی علت کافی نیست؛ شکست فعلی به صف/درایور اختصاصی HOSACO یا مسیر GDI-to-XPS آن محدودتر شده است. علت ریشه‌ای دقیق هنوز اثبات نشده است.
  - Artifact: `15464284199`؛ گزارش `queue-smoke-test.txt` و فایل `HOSACO-V3-XPSDrv-PDL-Capture/WPF-XPS.pdl` (۷۶ بایت). هیچ COM واقعی یا دستگاه HC-630 استفاده نشد.
- Commit `ab4abba3488dee1ba78264878f1559d58c32f506` ابزار را برای کنترل دوم GDI گسترش داد؛ Run #212 از نسخهٔ واسط آغاز شد: https://github.com/ehsanahangar/hosaco/actions/runs/46604709443. در آن Workflow هنوز صف کنترل دوم ساخته نمی‌شود.
- Run #213: https://github.com/ehsanahangar/hosaco/actions/runs/46604778649، commit `142c38000438cbd8dde08549c603b6132818f369` — **FAIL**؛ Generic/Text Only GDI PASS، اما Unidrv با GPD حاوی HC-630 CUSTOMSIZE نیز همان Win32 error 6 را داد؛ XPSDrv GDI نیز FAIL و WPF/XPS PASS با PDL ۷۶ بایتی. Artifact: `15465402877`.
- Run #214: https://github.com/ehsanahangar/hosaco/actions/runs/46605706650، commit `28be5a980ba1899014afb0c4d844cdea0e0e0394` — اجرای واسط ابزار کنترل GDI مستقل؛ نتیجهٔ ماتریس تازه را شامل نمی‌شد و برای تشخیص PaperSize مبنا نیست.
- Run #215: https://github.com/ehsanahangar/hosaco/actions/runs/46605849778، commit `0b27430b27b170dbfbe0921371e338d06f40808b` — **FAIL** دروازهٔ پذیرش چاپ؛ ساخت/امضا و GPDCheck PASS، صف‌های تشخیصی ساخته شدند.
  - ماتریس GDI StartDoc: **GPD مرجع اصلی inbox TTY: PASS**.
  - **PAPERSIZE (فقط بلوک PaperSize سفارشی HC-630 با ریشهٔ TTY اصلی): صف PASS؛ GDI StartDoc FAIL**.
  - **MASTERUNITS (فقط تغییر MasterUnits همراه همان PaperSize سفارشی): صف PASS؛ GDI FAIL**.
  - **RESOURCEDLL (فقط تغییر ResourceDLL همراه همان PaperSize سفارشی): صف PASS؛ GDI FAIL**.
  - **MAXCOPIES (فقط افزودن MaxCopies همراه همان PaperSize سفارشی): صف PASS؛ GDI FAIL**.
  - **ROOTCOMBO (MasterUnits + ResourceDLL + MaxCopies با PaperSize اصلی inbox): صف PASS؛ GDI StartDoc PASS**.
  - **PRINTERTYPE=PAGE** با PaperSize سفارشی نتوانست صف بسازد؛ مطابق نتیجهٔ #207.
  - نتیجهٔ کنترل Generic/Text Only همچنان PASS؛ کنترل HC-630 CUSTOMSIZE Unidrv و مسیر GDI صف HOSACO XPSDrv همچنان FAIL با Win32 error 6 در `StandardPrintController.OnStartPrint`; WPF/XPS صف HOSACO PASS و PDL معتبر ۷۶ بایتی.
  - استنتاج قطعی این ماتریس: تغییرهای MasterUnits/ResourceDLL/MaxCopies به‌تنهایی علت GDI نیستند؛ وجود/محتوای بلوک `PaperSize/CUSTOMSIZE` فعلی عامل مشترک تمام نسخه‌های ناموفق است. علت دقیق درون بلوک هنوز تفکیک نشده است.
  - Artifact: `15466360901`، شامل `queue-smoke-test.txt`، GPDهای variant و `HOSACO-V3-XPSDrv-PDL-Capture/WPF-XPS.pdl` (۷۶ بایت). هیچ COM واقعی یا دستگاه HC-630 استفاده نشد.
- مستند رسمی Microsoft برای CUSTOMSIZE تأیید می‌کند `MaxPrintableWidth: 1` در روش نسبی مقدار مجازِ placeholder است؛ بنابراین این مقدار به‌تنهایی خطا نیست. همان مستند می‌گوید گزینه باید یک `*Command` برای انتخاب بزرگ‌ترین اندازهٔ چاپگر داشته باشد؛ GPD جاری `CmdSelect` با `*Cmd: ""` دارد. همچنین GPD جاری فقط CUSTOMSIZE را به‌عنوان گزینهٔ پیش‌فرض PaperSize دارد و گزینه‌های استاندارد مثل LETTER را حذف کرده است. هر دو مورد فقط فرضیهٔ بعدی برای آزمون‌اند، نه علت اثبات‌شده. <https://learn.microsoft.com/en-us/windows-hardware/drivers/print/supporting-user-defined-paper-sizes>
- Run #216: https://github.com/ehsanahangar/hosaco/actions/runs/46607532546، commit 82cc67953f9ec8a08b3e0469ae2cf192c1019359 — FAIL.
  - ساخت/امضای فیلتر، ساخت Installer، کامپایل Smoke و GPDCheck PASS شدند.
  - Baseline inbox TTY در GDI: PASS؛ PAPERSIZE با CUSTOMSIZE تنها و default آن: صف PASS ولی GDI default FAIL.
  - سه Variant تازهٔ PAPERADD_EMPTY، PAPERADD_IN و CUSTOMONLY_IN قبل از صف/چاپ به علت اسکریپت ساخت GPD (String.Replace با oldValue خالی) fail شدند؛ بنابراین هیچ نتیجه‌ای برای LETTER پیش‌فرض یا PaperSize صریح نداریم.
  - ماتریس قبلی تکرار شد: root attrs بدون CUSTOMSIZE، GDI را PASS می‌کنند؛ PaperSize سفارشی فعلی با آن attrs، GDI را FAIL می‌کند. GDI روی HOSACO XPSDrv هم error 6 دارد؛ WPF/XPS همچنان PASS و PDL معتبر ۷۶ بایتی تولید شد.
  - Artifact: 15466617758 شامل queue-smoke-test.txt، GPD variants و PDL WPF است. تست‌های این CI فقط روی پورت NUL انجام شدند.
- در commit c476879535f07e6503baf1d7d48bbcb4c6e4f884 خطای ساخت Variantها اصلاح شد. از تابعی استفاده می‌شود که Feature را با جست‌وجوی marker و عمق brace جایگزین می‌کند؛ دیگر به String.Replace با oldValue بلوک کامل متکی نیست.
- Run #217: https://github.com/ehsanahangar/hosaco/actions/runs/46608553103، commit `c476879535f07e6503baf1d7d48bbcb4c6e4f884` — **FAIL**. ساخت و امضای بسته، GPDCheck، baseline GDI و WPF/XPS موفق بودند؛ اما سه Variant جدید در آماده‌سازی با خطای `String.Replace` و `oldValue` خالی شکست خوردند. علت دقیق در شرط حلقه بود: Variantهای PAPERADD و CUSTOMONLY فاقد فیلدهای `Old/New` بودند ولی به شاخهٔ جایگزینی ویژگی ریشه وارد می‌شدند. هیچ نتیجهٔ GDI برای LETTER یا PaperSize صریح از این Run نداریم.

**اولین اقدام بعدی:** ابتدا Artifact `15469364779` و پروژهٔ `tools/HOSACO-ControlCenter` را با INF/GPD/manifest/pipelineconfig مسیر V3 تطبیق بده. Installer فعلی embed می‌کند بستهٔ `driver-core/package-template` که هنوز V4 است؛ باید Setup و Control Center را به بستهٔ V3/XPSDrv تأییدشده وصل کرد و نصب را به‌صورت Add-only طراحی کرد: ایجاد یک صف جدید با نام/پورت اختصاصی، بدون حذف یا تغییر صف موجود. در موازات آن، Gateهای Smoke را تفکیک کن تا PASS مسیر اصلی V3/XPSDrv مستقل و قابل گزارش باشد و تست‌های V4/Unidrv تشخیصی شکست مستقل داشته باشند؛ سپس علت PrintUIEntry و CIM queue-creation را با لاگ و دستورهای دقیق حل کن. پیش از نصب روی رایانهٔ کاربر، بسته باید روی VM/CI با Null Port نصب و تست شود. بعد از اتصال Installer به V3، آزمون برنامه‌های واقعی CorelDRAW/Illustrator/AutoCAD و تطبیق محتوای PDL مرحلهٔ بعد است؛ هیچ حرکت فیزیکی plotter بدون اجازهٔ صریح و تست Pen-only انجام نشود.

### گام 2 — تثبیت مسیر V3/XPSDrv

در صورت موفقیت گام 1:

- خروجی PDL ذخیره‌شده را بررسی و با مقیاس 40 واحد/mm، تبدیل DIP به mm و مسیر هندسی مورد انتظار تطبیق بده.
- فایل‌های INF/GPD/manifest/pipeline و فیلتر را برای بستهٔ V3/XPSDrv نهایی بررسی کن.
- نصب‌کنندهٔ مستقل را به‌نحوی اصلاح کن که درایور V3/XPSDrv تأییدشده را نصب و صف جدید امن ایجاد کند؛ از ارتقای مخرب یا جایگزینی صف موجود جلوگیری کن.
- آزمون نصب/ایجاد صف روی یک ماشین مجازی تمیز انجام شود، نه رایانهٔ اصلی کاربر.

### گام 3 — آزمون از نرم‌افزار برداری واقعی

- ابتدا یک برنامهٔ برداری سبک و مستقل مانند LibreCAD برای تست استاندارد Print انتخاب شود.
- یک فایل سادهٔ برداری با خطوط و چند شکل هندسی چاپ شود و به File Port هدایت شود.
- PDL تولیدشده، ابعاد، جهت صفحه و صحت مسیرها بررسی شود.
- سپس سازگاری CorelDRAW، Illustrator و AutoCAD به‌صورت مستقل و با فایل‌های تست مشخص توسعه یابد.
- LibreCAD فقط ابزار نخست آزمون است و هرگز به وابستگی محصول تبدیل نمی‌شود.

### گام 4 — آزمون سخت‌افزاری کنترل‌شده

فقط پس از عبور گام‌های قبلی و با تأیید صریح کاربر:

- تیغه برداشته شود و قلم نصب شود.
- ابتدا یک تست کوچک و کنترل‌شده اجرا شود.
- اندازهٔ خروجی، مبدأ، جهت، حرکت قلم و رفتار پایان job بررسی شود.
- تا پایان آزمون قلم، هیچ تست برش با تیغه انجام نشود.

### گام 5 — ماتریس سیستم‌عامل و تکمیل قابلیت‌ها

- نصب واقعی و ایجاد صف روی Windows 8، 8.1، 10 و 11 x64 جداگانه اعتبارسنجی شود. مقدار `Inf2Cat` یا Build target به‌تنهایی اثبات نصب واقعی روی آن سیستم‌عامل نیست.
- سپس Glyphs/متن، منحنی‌ها در صورت نیاز، clipping، resourceها، تصاویر و اسناد چندصفحه‌ای با آزمون‌های مستقل اضافه شوند.
- سازگاری کامل فقط بر مبنای آزمون واقعی هر برنامه و نوع محتوا اعلام شود.
- تحقیق علت شکست V4 به‌صورت شاخهٔ تشخیصی مستقل قابل ادامه است، اما دیگر نباید اجرای مسیر موفق‌تر V3/XPSDrv را متوقف کند.

## 10) معیارهای پذیرش — Build موفق به‌تنهایی کافی نیست

درایور فقط پس از تحقق معیارهای زیر می‌تواند آمادهٔ تحویل اعلام شود:

1. بسته روی سیستم‌عامل هدف نصب شود و یک صف Printer استاندارد و قابل استفاده بسازد.
2. jobهای برداری WPF/XPS و GDI از مسیر استاندارد Windows Print عبور کنند.
3. فیلتر، PDL معتبر HC-630 تولید کند و گزارش capture محتوای درست آن را اثبات کند.
4. برنامهٔ برداری مستقل با انتخاب Printer ویندوزی، بدون پلاگین و بدون Inkcut خروجی چاپ کند.
5. آزمون سخت‌افزاری قلم بدون تیغه موفق شود.
6. نصب‌کننده از صف موجود کاربر محافظت کند و مسیر ایجاد صف جدید/ارتقا صریح و آزمایش‌شده باشد.
7. ماتریس سیستم‌عامل‌های هدف و محدودیت‌های پشتیبانی در مستندات تحویل درج شود.

## 11) قواعد ثبت دستاورد و جلوگیری از تکرار کار

این قواعد برای تمام ادامهٔ پروژه الزامی‌اند:

- **هر دستاورد جدید باید در همین فایل `driver-core/PROJECT-CHECKPOINT-FA.md` ثبت شود.** صرف گفتن نتیجه در چت کافی نیست.
- ثبت باید همان کامیت تغییر باشد یا حداکثر در کامیت مستندات بلافاصله بعد از آن انجام شود؛ پیش از پایان چت یا واگذاری ادامه به چت جدید، سند باید به‌روز شده باشد.
- برای هر دستاورد این اطلاعات را ثبت کن:
  1. تاریخ و SHA کامیت
  2. مسیر دقیق تمام فایل‌های ایجاد/تغییریافته
  3. شرح تغییر و دلیل آن
  4. نام تست، دستور اجرا یا شماره و لینک CI Run
  5. نتیجهٔ واقعی PASS/FAIL/SKIPPED/NOT RUN
  6. محدودیت یا موضوع حل‌نشده و گام بعد
- نتایج ناموفق و آزمون‌های Skip شده نیز ثبت شوند؛ حذف آن‌ها باعث تکرار آزمایش و تشخیص اشتباه در چت‌های جدید می‌شود.
- **هیچ‌وقت آزمون Build را معادل آزمون نصب، ایجاد صف، عبور job، تولید PDL یا تست سخت‌افزاری ندان.** هرکدام وضعیت مستقل دارد.
- وقتی یک مسئله با شواهد کافی حل یا رد شد، نتیجه و لینک شواهد را نگه دار تا در چت‌های بعدی دوباره از ابتدا بررسی نشود؛ مگر اینکه کد یا محیط مربوط تغییر کرده و رگرسیون محتمل باشد.
- هر چت جدید باید ابتدا کل این فایل را بخواند، HEAD شاخه و آخرین Workflow Run را از GitHub بررسی کند، سپس از اولین گام باز در بخش 9 ادامه دهد.
- قبل از تغییر کد، تغییرات جدید بعد از SHA درج‌شده در این سند را بررسی کن؛ SHA این سند ممکن است با پیشرفت پروژه قدیمی شود.
- سؤال‌هایی را که پاسخشان در این سند هست دوباره از کاربر نپرس.
- گزارش‌ها کوتاه، واقعی و نتیجه‌محور باشند. وعدهٔ کار پس‌زمینه یا گزارش در آینده نده.
- هیچ‌وقت بدون تأیید صریح کاربر صف واقعی را تغییر نده، پورت COM9 را لمس نکن یا فرمان حرکتی به دستگاه نفرست.

## 12) دفتر ثبت دستاوردها و تغییرات

| تاریخ | کامیت / اجرا | دستاورد یا یافتهٔ ثبت‌شده | مسیرها / شواهد |
|---|---|---|---|
| پیش از 2026-12-01 | تست سخت‌افزاری قبلی | رسم مربع 40×40 mm با قلم روی COM7؛ تنظیمات سریال و مقیاس کنترلر ثبت شد. | `driver-core/src/HosacoProtocol.cpp`؛ بخش 4 همین سند |
| 2026-12-01 | `857517aa6587a054a498f1abca4cffcd35c27ca8`، Run #201 | اصلاح ساخت بسته‌های تشخیصی V4 و روش ثبت INF؛ آزمون همان Run مشکل pipelineconfig ناقص را آشکار کرد. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46592246382 |
| 2026-12-01 | `62d62013474a09e196fea39cafcb2b1ad51420ff`، Run #202 | pipelineconfig خالی معتبر به بسته‌های تشخیصی اضافه شد. بسته‌های V4 ثبت شدند اما صف‌های HOSACO V4 هنوز ایجاد نشدند. صف V3/XPSDrv ایجاد شد. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46592843483 |
| 2026-12-01 | Run #202 | اجرای XPS Pipeline Smoke به علت شرط وابسته به موفقیت V4، Skip شد؛ با وجود اینکه صف V3/XPSDrv در ادامهٔ همان Job با موفقیت ایجاد شده است. | `driver-core/tests/XpsPipelineSmoke/`؛ `.github/workflows/build-windows.yml`؛ گام 1 بخش 9 |
| 2026-12-01 | `0a1519f52c5fef568e76b8dabfe410543d267364`، Run #204 | صف V3/XPSDrv ایجاد شد؛ WPF/XPS با موفقیت PDL ۷۶ بایتی با فرمان‌های HC-630 تولید کرد؛ Win32 GDI در `StandardPrintController.OnStartPrint` با Win32 error 6 شکست خورد. | `.github/workflows/build-windows.yml`؛ `driver-core/tests/XpsPipelineSmoke/Program.cs`؛ Artifact `15462317823`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46597672278 |
| 2026-12-01 | `38b156846d7b4e62ff9334b78a3e0c8d97dfd103`، Run #205 | تلاش اولیه برای آزمایش PAGE به علت درج بلوک تکراری و ناقص‌شدن Workflow خراب بود؛ هیچ Job یا Artifactی ایجاد نشد. این Run نتیجهٔ فنی برای PAGE ندارد. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46598898800 |
| 2026-12-01 | `72719702933c370181292096dadc6132b71ffec9`، Run #206 | ترمیم ناقص Workflow؛ بلوک تکراری باقی ماند و هیچ Job یا Artifactی ایجاد نشد. این Run نتیجهٔ فنی برای PAGE ندارد. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46599333585 |
| 2026-12-01 | `b849bf1bbff2a7147039fb4b1443791ac9e94c46`، Run #207 | Workflow سالم اجرا شد؛ بسته و GPDCheck موفق بودند، اما GPD PAGE نتوانست صف V3/XPSDrv بسازد. ماتریس ریشه نشان داد PAGE تنها ویژگی ناموفق است؛ GDI/WPF در این Run اجرا نشدند. | `.github/workflows/build-windows.yml`؛ Artifact `15463585552`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46599721152 |
| `f35d3b62969682f4fd19b01f0c879001c4e9`، Run #208 | TTY صف V3/XPSDrv را ساخت و WPF/XPS دوباره PDL ۷۶ بایتی معتبر تولید کرد؛ GDI دوباره با Win32 error 6 در `StandardPrintController.OnStartPrint` شکست خورد. | `.github/workflows/build-windows.yml`؛ Artifact `15463699989`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46602751451 |
| `172d3db14cb5c5d43007a4f5d0f4b6a142834d6a`، Run #209 | ابزار Smoke آرگومان اختیاری برای آزمون کنترل GDI روی صف جداگانه اضافه کرد؛ این Run پیش از اصلاح Workflow آغاز شد و آزمون کنترل را اجرا نمی‌کند. | `driver-core/tests/XpsPipelineSmoke/Program.cs`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46603662843 |
| `4451ef5df6b84e5adb99a4d00aedfe3b79c7eccf`، Run #210 | Workflow صف مرجع Generic/Text Only V3 را به File Port موقت متصل و قبل از صف HOSACO تست GDI StartDoc را اجرا می‌کند. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46603761923 |
| `2a7ad99bc8d8724dadc8b26cc29fbdc33cf68324`، Run #211 | GDI control روی Generic/Text Only PASS؛ GDI روی صف HOSACO با Win32 error 6 FAIL؛ WPF/XPS روی HOSACO با PDL ۷۶ بایتی PASS. | `.github/workflows/build-windows.yml`؛ Artifact `15464284199`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46603872352 |
| `ab4abba3488dee1ba78264878f1559d58c32f506`، Run #212 | ابزار Smoke برای اجرای دومین کنترل GDI روی صف Unidrv با GPD سفارشی HC-630 گسترش یافت؛ CI واسط در حال اجراست. | `driver-core/tests/XpsPipelineSmoke/Program.cs`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46604709443 |
| `142c38000438cbd8dde08549c603b6132818f369`، Run #213 | GDI control Generic/Text Only PASS؛ GDI control با GPD دارای HC-630 CUSTOMSIZE FAIL؛ XPSDrv GDI FAIL؛ WPF/XPS PASS. | `.github/workflows/build-windows.yml`؛ Artifact `15465402877`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46604778649 |
| `28be5a980ba1899014afb0c4d844cdea0e0e0394`، Run #214 | ابزار Smoke حالت `--gdi-control-only` را برای تست StartDoc روی GPD variantها اضافه کرد؛ اجرای واسط پیش از اضافه‌شدن ماتریس کامل. | `driver-core/tests/XpsPipelineSmoke/Program.cs`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46605706650 |
| `0b27430b27b170dbfbe0921371e338d06f40808b`، Run #215 | ماتریس GDI ثابت کرد inbox TTY و ترکیب root attrs بدون CUSTOMSIZE PASS هستند؛ PaperSize سفارشی به‌تنهایی و در تمام ریشه‌های آزموده‌شده GDI را FAIL می‌کند. | `.github/workflows/build-windows.yml`؛ Artifact `15466360901`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46605849778 |
| `82cc67953f9ec8a08b3e0469ae2cf192c1019359`، Run #216 | PaperSize سفارشی تنها GDI را FAIL کرد؛ سه Variant PAPERADD پیش از تست به دلیل خطای Replace در Workflow اجرا نشدند. Baseline GDI PASS، WPF/XPS PASS. | `.github/workflows/build-windows.yml`؛ Artifact `15466617758`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46607532546 |
| `c476879535f07e6503baf1d7d48bbcb4c6e4f884`، Run #217 | brace-offset جایگزینی Feature اضافه شد؛ اما PAPERADD/CUSTOMONLY به‌اشتباه وارد شاخهٔ `Old/New` شدند و پیش از تست GDI با oldValue خالی شکست خوردند. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46608553103 |
| `f08d8b97714725dbedefd01cc5cb75b28362ab6c`، Run #218 | guard فیلدهای Old/New اصلاح شد. در ماتریس Unidrv، PAPERADD_EMPTY و PAPERADD_IN در GDI پیش‌فرض و صریح PASS؛ CUSTOMONLY_IN فقط در انتخاب صریح PASS. صف اصلی V3/XPSDrv GDI FAIL و WPF/XPS PASS ماند. | `.github/workflows/build-windows.yml`؛ Artifact `15468595160`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46609468353 |
| `3044c642c1a0ade57b34301b734f3f8ff61b7076` | چک‌پوینت با HEAD جاری، وضعیت Run #218 و سابقهٔ شکست Run #217 همگام شد؛ در این کامیت فقط فایل مستندات تغییر کرد. | `driver-core/PROJECT-CHECKPOINT-FA.md` |
| `a93e1dd62b4485332b5124d8ebb59ff9128f4ba6` | چک‌پوینت با عبور Run #218 از Build/Sign/GPDCheck/Installer و رسیدن Smoke صف به حالت IN_PROGRESS هماهنگ شد. | `driver-core/PROJECT-CHECKPOINT-FA.md`؛ Run #218: https://github.com/ehsanahangar/hosaco/actions/runs/46609468353 |
| `c513a0d9a1801db7834a37f6124d876388d86ec4`، Run #219 | Workflow به‌اشتباه با ۶۶۳٬۳۴۲ بایت/۱۰٬۸۳۲ خط ثبت شد؛ GitHub هیچ Job اجرا نکرد. این Run نتیجهٔ فنی ندارد. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46612097092 |
| `a83d5ee5152c253dc3ae62a855798d83cfe1e5ec`، Run #220 | Workflow سالم بازیابی شد؛ GPD مسیر V3 به PaperAdd استاندارد با LETTER default تغییر کرد و GDI پیش‌فرض و CUSTOMSIZE صریح روی صف اصلی V3/NUL اضافه شد. CI در حال اجراست. | `.github/workflows/build-windows.yml`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46613810394 |
| `9b95ee4f0c077df1972fc9e13f5bda34b621fe62` | چک‌پوینت با نتایج واقعی Run #218، Workflow نامعتبر #219، Commit اصلاحی #220 و مرحلهٔ جاری ساخت Installer همگام شد؛ این commit فقط مستندات را تغییر داد. | `driver-core/PROJECT-CHECKPOINT-FA.md` |
| `c2f6b0e4eaa5bfe9eadabfc3df0cbc4f41da9248` | مرحلهٔ Run #220 از Build Installer به Smoke-test ثبت درایور و ساخت صف رسید؛ تست‌های هسته و Build/Sign/GPDCheck PASS بودند. | `driver-core/PROJECT-CHECKPOINT-FA.md`؛ Run #220: https://github.com/ehsanahangar/hosaco/actions/runs/46613810394 |
| `8e102d309087fef20f9e6e623029468a793e18f7` | چک‌پوینت قبل از اتمام Run #220 فقط وضعیت Smoke در حال اجرا را ثبت کرده بود. | `driver-core/PROJECT-CHECKPOINT-FA.md` |
| `a83d5ee5152c253dc3ae62a855798d83cfe1e5ec`، Run #220 | GDI پیش‌فرض و CUSTOMSIZE و نیز GDI vector capture و WPF/XPS روی V3/XPSDrv PASS؛ اما V4 queue creation و No-HWID Unidrv queue creation شکست خوردند و Smoke کلی FAIL شد. GitHub Run به‌علت دروازهٔ جایگزین V3 SUCCESS گزارش شد. | Artifact `15469364779`؛ https://github.com/ehsanahangar/hosaco/actions/runs/46613810394 |

**وضعیت تحویل در تاریخ این چک‌پوینت: درایور مستقل هنوز آمادهٔ تحویل نهایی نیست، اما مسیر چاپ اصلی V3/XPSDrv اکنون در CI PASS شده است.** Run #220 روی صف اصلی V3، GDI پیش‌فرض LETTER، GDI سفارشی 300×400، GDI vector capture و WPF/XPS را PASS کرد و دو PDL معتبر ۷۶ بایتی تولید شد. با این حال Smoke کلی به‌علت شکست ساخت صف V4 و صف تشخیصی No-Hardware-ID Unidrv FAIL ثبت شده است. مهم‌تر از آن، Installer/Control Center فعلی هنوز از package-template مبتنی بر V4 تغذیه می‌شود و به بستهٔ V3 موفق متصل نشده است. گام بعدی ساخت بستهٔ نصب مستقل V3 و نصب امن Add-only در VM/CI، سپس اعتبارسنجی برنامه‌های برداری خارجی است؛ هنوز نصب روی PC کاربر یا اتصال COM/حرکت plotter مجاز/انجام نشده است.

---

## وضعیت به‌روزشدهٔ پروژه — 2026-12-01 (ادامهٔ گام نصب مستقل V3)

### کد و معماری فعلی

HEAD ثبت‌شده پیش از این چک‌پوینت: `37a4f394947ae4d2b5be2ae07329c46ad8ae21b0` روی شاخهٔ `hc630-standalone-driver-v1`.

- `a36c2f1f01acdd5f3e686e7243300da1ae9bdf4f`: Control Center به رفتار Add-only تغییر کرد؛ صف مستقل `HOSACO HC-630 (Standalone)` می‌سازد، در صورت وجود صف هم‌نام متوقف می‌شود، از `Set-Printer` استفاده نمی‌کند، پورت صف موجود را خودکار تغییر نمی‌دهد و COM9 را مسدود می‌کند. `pnputil /install` نیز حذف شد تا صرفاً Stage انجام شود.
- `52895170fb58bfdeeedf4b34be301de9040e1f41`: اسکریپت نصب قدیمی هم COM9 را فیلتر و رد می‌کند.
- `6bd897e4695e7310a2e57613b389154136b13b9b` و `536f8f6f5fc99c3397756ee4320123ac37fee6a0`: Control Center به بستهٔ V3/XPSDrv نسخهٔ 0.6.0 وصل شد؛ فایل‌های INF/GPD/CAT/pipelineconfig/گواهی و DLL فیلتر از خروجی تولیدشدهٔ CI به‌صورت منابع تعبیه‌شده وارد Setup می‌شوند. قالب V4 دیگر منبع Setup نیست.
- `77f992fdb8c5064ddc4d987a330ef90891eec85d`: ساخت تک‌فایل Setup پس از تولید بستهٔ V3 منتقل شد و بررسی `--verify-package` اضافه شد.
- `d2d1316b1d2d48b1f7ea1282678e7fb6962aeca0` و `d785dd20637edf046c7fc56c6253705737eb3743`: مسیر آزمون نصب Setup در CI با پورت NUL اضافه شد؛ صف آزمایشی فقط در Runner پاک می‌شود.
- `c62687b78c3829bfd643a1207e51b2155df44ca5`: تغییر Workflow برای Windows 10/11 ابتدا به‌علت خطای جایگزینی رشته، فایل را به 5,428 خط افزایش داد. Run #228 نامعتبر است. فایل از نسخهٔ سالم `d785dd2` بازیابی شد.
- `527675d33feeec79e97a08f3b5271b85865cd353`: Workflow سالم بازیابی شد؛ اندازهٔ آن 3,280 خط و حدود 196 KB است. فهرست هدف‌های Inf2Cat برای Windows 10/11 گسترش یافت، GPDCheck برای GPD تولیدی V3 سخت‌گیرانه شد و محتوای واقعی `gpdparse.log` بررسی می‌شود.
- `3553e37f14b4ec1354a6ad7a209729f71f03babf`: حالت CI نصب، فایل `ci-install-test.log` را می‌نویسد و خطاهای startup/نصب را ثبت می‌کند.
- `4ea95fee3cada0d341a40c1bef4328ead27f5937`: اجرای Setup در Workflow به `Start-Process -Wait -PassThru` تغییر کرد تا کد خروجی واقعی برنامهٔ GUI خوانده شود؛ فایل log نیز به Artifact اضافه شد.
- مستندات `README-FA.md`، `tools/HOSACO-ControlCenter/README.md` و `driver-core/package-template/README-FA.md` با معماری V3 و وضعیت فعلی هماهنگ شدند. پوشهٔ package-template صریحاً قالب قدیمی V4 تشخیصی معرفی شده است.

### نتایج تأییدشده

- Run #225، SHA `77f992f`: ساخت بستهٔ V3 و CAT، ساخت Setup 0.6.0، و `--verify-package` موفق. Artifact نصب‌کننده: `15482158285` (حدود 67.7 MB). بستهٔ خام V3: Artifact `15485055247`.
- در Run #225 و نیز Run #229، صف اصلی V3/XPSDrv به‌عنوان V3 با `WinPrint/RAW` ثبت شده است. مسیر GDI پیش‌فرض، GDI سفارشی 300×400، WPF/XPS و PDL capture روی NUL/File Port موفق بوده‌اند؛ این آزمون‌ها هیچ COM یا سخت‌افزاری را باز نکرده‌اند.
- Run #229، SHA `527675d`: Restore WDK، Build/Sign بسته، تولید V3، GPDCheck سخت‌گیرانه، ساخت Setup و `--verify-package` همگی PASS؛ مرحلهٔ Smoke ثبت درایور و صف V3 هم PASS. کل Run در مرحلهٔ آزمون Setup با خطای قبلی اجرای EXE گرافیکی متوقف شد.
- در Run #229، مرحلهٔ آزمون Setup از `& $exe --ci-install-test` و `$LASTEXITCODE` استفاده می‌کرد. مقدار exit code خالی برگشت و اسکریپت پیش از تأیید صف خطا داد. بنابراین این Run نه نصب موفق Setup را ثابت می‌کند و نه یک شکست قطعی در Add-Printer؛ روش اجرای GUI نادرست/ناکافی بوده است.
- Run #227 همین مشکل exit-code را داشت. Run #228 به‌علت Workflow خراب فاقد ارزش فنی است.
- فهرست هدف‌های Inf2Cat در Run #229 بدون خطا طی شد و GPDCheck strict نیز PASS شد. هدف‌های Setup فعلی Windows 10/11 x64 هستند؛ Windows 8/8.1 برای Setup 0.6.0 ادعا نمی‌شود.
- Smoke کلی در اجرای #220 و #225 به‌سبب آزمون‌های تشخیصی جداگانهٔ V4/Unidrv FAIL می‌ماند؛ این را نباید با PASS مسیر اصلی V3/XPSDrv یکی دانست.

### آزمون در حال اجرا

- Run #231: `https://github.com/ehsanahangar/hosaco/actions/runs/46641157615`، SHA `4ea95fe`. در آخرین بررسی، Core PASS بود و Job در مرحلهٔ Smoke چاپ V3 قرار داشت. پس از آن مرحلهٔ نصب Setup با اجرای منتظرماندهٔ فرایند و ثبت log باید اجرا شود.
- Run #232/#233/#234 به‌علت سه Commit مستندسازی متوالی نیز شروع شده‌اند؛ Run #234 روی HEAD مستندات فعلی است: `https://github.com/ehsanahangar/hosaco/actions/runs/46641602862`. در آخرین بررسی هنوز در مرحلهٔ Build هسته بود.
- نتیجهٔ تست نصب Setup تا این زمان **هنوز تأیید نشده**. وضعیت «فایل‌ها در Setup تعبیه و استخراج می‌شوند» تأیید شده است؛ وضعیت «نصب موفق Setup و ایجاد صف جدید از خود EXE» جداگانه در انتظار نتیجه است.

### محدودیت‌ها و ایمنی

- هیچ نصب یا تغییری روی رایانهٔ اصلی کاربر انجام نشده است.
- هیچ صف موجود، COM9، RAW/WinPrint صف کاربر و تنظیم پورت موجود دست‌کاری نشده است.
- تست CI فقط از NUL/File Port استفاده می‌کند؛ هیچ دستور حرکتی به HC-630 ارسال نشده است.
- گواهی بسته self-signed و آزمایشی CI است؛ WHQL/ناشر تجاری نیست.
- فیلتر فعلی فقط XPS vector Path را پردازش می‌کند؛ Glyphs/text، raster، brush/resource، مسیرهای وابسته به resource و اسناد چندصفحه‌ای هنوز محدودیت دارند.
- آزمون CorelDRAW، Illustrator و AutoCAD و سپس تست فیزیکی pen-only با تأیید صریح کاربر باقی است.

### گام بعدی

1. نتیجهٔ Run #231 و سپس #234 را از مرحلهٔ نصب Setup روی NUL بررسی کن؛ در صورت شکست، فایل `standalone-installer-ci.log` را مبنا قرار بده و خطای دقیق را رفع کن.
2. پس از PASS شدن نصب Setup، Artifact نهایی Setup و Hash آن را از همان Run دریافت و محتویات و امضای آن را بررسی کن.
3. Run/Workflowهای تشخیصی V4 و Unidrv را از معیار قبولی اصلی V3 جدا نگه دار؛ فقط آن‌ها را به‌عنوان تشخیص مستقل گزارش کن.
4. پس از تأیید CI، پذیرش نرم‌افزارهای CorelDRAW/Illustrator/AutoCAD در محیط ایزوله و سپس برنامه‌ریزی تست سخت‌افزاری pen-only با تأیید کاربر.
5. هرگز نصب، تغییر صف یا تست COM روی رایانهٔ اصلی کاربر بدون مجوز صریح انجام نده.


---

## نتیجهٔ نهایی آزمون نصب Setup در CI — 2026-12-01

<badge> </badge>

Run **#231** با SHA `4ea95fee3cada0d341a40c1bef4328ead27f5937` با نتیجهٔ **SUCCESS** به پایان رسید:
https://github.com/ehsanahangar/hosaco/actions/runs/46641157615

تمام مراحل کلیدی موفق شدند:
- Build هسته و تست‌های خودکار.
- تولید و امضای بستهٔ V3/XPSDrv.
- GPDCheck مسیر V3 و کنترل گزارش parser.
- ساخت Setup تک‌فایل 0.6.0 و بررسی `--verify-package`.
- Smoke مسیر چاپ V3/XPSDrv: GDI پیش‌فرض، GDI سفارشی 300×400 و WPF/XPS.
- اجرای خود Setup و نصب V3 در محیط ایزولهٔ GitHub Actions روی NUL.

گزارش `standalone-installer-smoke.txt` و لاگ `standalone-installer-ci.log` صریحاً نتیجهٔ زیر را ثبت کرده‌اند:
- Queue: `HOSACO HC-630 (Standalone)`
- Driver: `HOSACO HC-630 XPSDrv V3`
- Port: `NUL:`
- PrintProcessor: `winprint`
- Datatype: `RAW`
- `ExitCode: 0`
- هیچ COM باز نشده و هیچ فرمان حرکتی به پلاتر فرستاده نشده است.
پس از تأیید، فقط صف/درایور آزمایشی همان Runner پاک شده است.

Artifactهای همان Run:
- Setup: Artifact ID `15483944918`، نام `HOSACO-HC630-Setup-Windows-x64`، حجم ZIP برابر 67,696,830 bytes.
- بستهٔ درایور و گزارش‌ها: Artifact ID `15484144760`، نام `HOSACO-HC630-Driver-x64-Test`.
- ابزار pen-test: Artifact ID `15485256656`.

فایل Setup از Artifact #231 در محیط کاری استخراج شد:
- `HOSACO-HC630-Setup.exe`، اندازهٔ استخراج‌شده 162,408,218 bytes.
- SHA-256: `594f97b964330a525fc822d54b429ca144ad4e93455b6f114a29dc09aabfbfb8`.
- ZIP بستهٔ Setup: SHA-256 `9510da4a9657034e790e47a0db7e32fc43d32196ca1cfd50dddc6a8c29a6054e`.
- ZIP بستهٔ درایور/گزارش: SHA-256 `db2182a31d6eee3aec61792898b20024584766406b33a8494655f0d62d9d588c`.

**حد مرز تأیید:** این نتیجه نصب واقعی Setup و ساخت صف مستقل را روی Windows Runner با NUL Port تأیید می‌کند؛ هنوز معادل نصب روی PC کاربر، اتصال COM واقعی، ارسال چاپ به پلاتر فیزیکی یا پذیرش CorelDRAW/Illustrator/AutoCAD نیست. هیچ تغییر یا نصبی روی PC اصلی کاربر انجام نشده است.

Run #234 که روی Commit مستندسازی بعدی اجرا شده بود، در زمان ثبت این بخش هنوز در مرحلهٔ Build فیلتر/امضای بسته بود:
https://github.com/ehsanahangar/hosaco/actions/runs/46641602862


---

## تأیید نصب امن برای آزمون LibreCAD — 2026-12-01

### نتیجهٔ تأییدشدهٔ Run #244

Run #244 با نتیجهٔ **SUCCESS** کامل شد:
https://github.com/ehsanahangar/hosaco/actions/runs/46646406959

این اجرا روی نسخهٔ Setup 0.6.1 با حالت فایل‌محور و صف مجزای LibreCAD انجام شد:
- Queue: `HOSACO HC-630 (LibreCAD File Test)`
- Driver: `HOSACO HC-630 XPSDrv V3`
- Port: Local Port با مسیر فایل زیر Runner Temp
- PrintProcessor: `winprint`
- Datatype: `RAW`
- Setup install test: PASS
- Win32 GDI و WPF/XPS از همان صف ساخته‌شده توسط Setup: PASS
- خروجی هر دو مسیر PDL معتبر ۷۶ بایتی بود.
- هیچ COM باز نشد و هیچ فرمان حرکتی به پلاتر فرستاده نشد.

Artifact نصب‌کننده Run #244:
- Artifact ID: `15487064219`
- Artifact name: `HOSACO-HC630-Setup-Windows-x64`
- ZIP size: 67,701,636 bytes
- ZIP SHA-256: `1e74fa5061e59aabb99e9249f602c494d7d522adfa46dd22a963dd4f6dac6fe2`
- Extracted EXE: `HOSACO-HC630-Setup-0.6.1-LibreCAD-Test.exe`
- EXE size: 162,416,410 bytes
- EXE SHA-256: `ef16b4c6641687eb06bc7c0bd442c9e6bbbd4813237ffe24b285e54b97cceee0`

Artifact بستهٔ خام درایور:
- Artifact ID: `15486999191`
- ZIP SHA-256: `f66919c921c427e3e71211613753620eda836bd0d9869cbc422796a21611c91c`

### تأیید کد حالت امن در همان نسخه

کد منطبق با Run #244 در Commit `71db3a2e127ad48a88cf99e18ecbb19e1d6143b5` بررسی شد:
- حالت فایل‌محور به‌صورت پیش‌فرض فعال است.
- صف LibreCAD با نام `HOSACO HC-630 (LibreCAD File Test)` از صف سخت‌افزاری `HOSACO HC-630 (Standalone)` جداست.
- کنترل‌های COM و ارسال تست قلم در حالت امن غیرفعال می‌شوند.
- COM9 رد می‌شود و `Set-Printer` در برنامه وجود ندارد.
- خاموش‌کردن حالت امن برای رفتن به حالت COM، هشدار صریح نشان می‌دهد.

### وضعیت نسخهٔ بعدی / پاک‌سازی Runner

Run #246، SHA `09621e5e5ee391c74de6ffee2f9453c8945fcd8c`، در نصب فایل‌محور و چاپ GDI/WPF/XPS PASS شد؛ صف مجزای LibreCAD و دو PDL ۷۶ بایتی تولید شدند. کل Run فقط بعد از آن، در پاک‌سازی Runner FAIL شد، چون اسکریپت تلاش می‌کرد بستهٔ درایوری را حذف کند که صف‌های تشخیصی همان Runner هم از آن استفاده می‌کردند.

Commit `752f2655da096fd1f6b987e3d3119cfecdc2310d` پاک‌سازی را محدود کرد به صف و Local Port موقت؛ بستهٔ درایور مشترک در Runner باقی می‌ماند و Runner پس از پایان دور انداخته می‌شود. Run #247 در حال اعتبارسنجی همین اصلاح است:
https://github.com/ehsanahangar/hosaco/actions/runs/46647791596

### دستورالعمل آزمون کاربر

برای آزمون LibreCAD از Setup Artifact #244:
- فقط حالت امن فایل‌محور را نگه دار.
- گواهی تست self-signed است؛ اعتماد به آن باید آگاهانه و با قبول نسخهٔ آزمایشی انجام شود.
- صف `HOSACO HC-630 (LibreCAD File Test)` را در LibreCAD انتخاب کن.
- خروجی در پوشهٔ Documents با نام `HOSACO HC-630 Test Output` و پسوند `.prn` ذخیره می‌شود.
- فایل `.prn` را برای بررسی PDL ارسال کن.
- COM را انتخاب نکن، حالت امن را خاموش نکن و هیچ صف موجود را تغییر نده.
- این آزمون فقط خروجی نرم‌افزاری به فایل است؛ چاپ فیزیکی/حرکت پلاتر هنوز تأیید نشده است.


---

## عیب‌یابی خروجی واقعی LibreCAD و پشتیبانی محدود از Canvas.Clip — 2026-12-01

### شواهد استخراج‌شده از رایانهٔ کاربر

کاربر فایل‌های واقعی `LibreCAD-HC630-Diagnostic.oxps` و `.xps` را از صف Microsoft XPS Document Writer تولید و با PowerShell ساختار بسته را استخراج کرد.

نتیجهٔ هر دو بسته:
- یک `FixedPage` با ابعاد `816 × 1056` DIP.
- یک `Canvas` و هشت عنصر `Path`.
- هر هشت مسیر ویژگی صریح `Data` دارند.
- هیچ `Glyphs`، `Image`، `ImageBrush` یا `VisualBrush` وجود ندارد.
- XML واقعی صفحه دارای `Canvas Clip="M 0,0 L 0,527.2 408.16,527.2 408.16,0 z"` است؛ این Clip یک مستطیل محور-هم‌راستا و صریح است.
- مسیرهای مستطیل در محدودهٔ Clip قرار دارند. چهار ضلع به‌صورت چهار Path دوبار تکرار شده‌اند (هشت Path، چهار تعریف متمایز). هیچ حذف خودکار تکرار هندسه انجام نشده است؛ تکرار ممکن است از تنظیم تعداد نسخه یا هندسهٔ منبع ناشی شده باشد و باید جداگانه بررسی شود.

### علت قطعی توقف فیلتر نسخهٔ قبلی

`HOSACOFilter.cpp` پیش از پردازش Pathها، در `HasUnsupportedVisualEffects(reader, false)` وجود هر نوع `Canvas Clip` را رد می‌کرد. بنابراین با وجود سازگاری اولیهٔ Path.Data با parser، صفحه پیش از تولید PDL رد می‌شد. این علت مستقیماً از XML کاربر و شرط کد فیلتر تأیید شده است.

### اصلاح کد ثبت‌شده در این Commit

- پشتیبانی محدود از `Canvas.Clip` که به‌صورت Attribute و مستطیل بستهٔ محور-هم‌راستا بیان شده باشد.
- اعمال RenderTransform مربوط به Canvas روی مستطیل Clip؛ فقط وقتی شکل تبدیل‌شده همچنان مستطیل محور-هم‌راستا باشد.
- اعمال Clipهای فعال و تو‌در‌تو بر هندسهٔ Path پس از تبدیل به مختصات صفحه.
- Clip غیرمستطیلی، Clip چرخیده/کج‌شده، و Clip به‌شکل Property Element همچنان fail-closed رد می‌شود؛ فیلتر Clip را نادیده نمی‌گیرد.
- Clip روی خود Path، Opacity/OpacityMask پشتیبانی‌نشده، متن/تصویر و محدودیت یک‌صفحه‌ای همچنان خارج از دامنهٔ این اصلاح هستند.
- تست‌های واحد برای مستطیل دقیق MXDC، انتقال، رد Clip مثلثی و رد چرخش ۴۵ درجه اضافه شدند.

### وضعیت اعتبارسنجی

این Commit تغییر منبع و تست واحد را ثبت می‌کند. تا پیش از نتیجهٔ CI ویندوز، ساخت بستهٔ تازه و آزمون مجدد همان چاپ LibreCAD روی صف فایل‌محور، این اصلاح **تأییدشدهٔ اجرایی محسوب نمی‌شود**. هیچ تغییری روی رایانهٔ کاربر، صف چاپگر، COM یا دستگاه فیزیکی انجام نشده است.

---

## نتیجهٔ CI #248 و اعتبارسنجی Artifact نصب‌کننده — 2026-12-02

### وضعیت واقعی شاخه و CI

- HEAD کد پیش از این ثبت مستنداتی: `fa6eda199456863d9b238e52cbc30d98a5f52b7e` — `fix: support rectangular XPS Canvas clips for LibreCAD`.
- این Commit شامل پشتیبانی محدود و fail-closed از `Canvas.Clip` مستطیلی محورهم‌راستا و تست‌های متناظر است؛ Diff همان Commit بررسی شد.
- GitHub Actions Run **#248**، شناسهٔ `46700830742`، روی همین SHA در تاریخ 2026-12-01 با نتیجهٔ کلی **SUCCESS** پایان یافته است: https://github.com/ehsanahangar/hosaco/actions/runs/46700830742
- هر دو Job اصلی CI موفق‌اند. `ProtocolTests` و `XpsGeometryTests`: **PASS**؛ CTest گزارش `100% tests passed, 0 tests failed` داد.
- ساخت فیلتر XPS، CAT و امضای آزمایشی، ساخت بستهٔ V3/XPSDrv، GPDCheck، ساخت و Verify نصب‌کننده، ثبت درایور/صف V3 و آزمون فایل‌محور Setup در Runner: **PASS**.
- مسیر ترکیبی V3/XPSDrv شامل GDI روی Capture، WPF/XPS، GDI پیش‌فرض صف اصلی و GDI با CUSTOMSIZE صریح 300×400: **PASS**. فقط NUL/File Port استفاده شده؛ هیچ COM باز نشده و هیچ حرکت پلاتری رخ نداده است.
- تفکیک نتیجه ضروری است: گزارش تشخیصی کلی همچنان `HOSACO queue smoke test: FAIL` دارد، چون کنترل Unidrv با CUSTOMSIZE و برخی تست‌های تشخیصی V4/Unidrv موفق نشده‌اند؛ این شکست، PASS مستقل مسیر تولیدی V3/XPSDrv را نفی نمی‌کند. تست مستقل نصب Setup و چاپ GDI/WPF/XPS از صف فایل‌محور ایجادشده توسط Setup صریحاً **PASS** است.

### Artifactهای Run #248

- Setup: نام `HOSACO-HC630-Setup-Windows-x64`، Artifact ID `15516401992`، اندازهٔ ZIP برابر `67,721,719` bytes، SHA-256 برابر `9fd21b1d83e46569b8add280012c6a4001e18248ddbae77d685294f06994283e`.
- بستهٔ درایور: Artifact ID `15516741795`، نام `HOSACO-HC630-Driver-x64-Test`.
- ابزار Pen test: Artifact ID `15517546027`، نام `HOSACO-HC630-Pen-Test-Windows-x64`.

### اعتبارسنجی فایل دریافتی کاربر

کاربر ZIP را در مسیر پروژهٔ محلی خود بررسی کرد؛ اندازه دقیقاً `67,721,719` bytes و SHA-256 دقیقاً برابر مقدار رسمی Run #248 است. `ZipFile.OpenRead` موفق شد و آرشیو فقط ورودی `HOSACO-HC630-Setup.exe` با اندازهٔ `162,424,602` bytes دارد. بنابراین خود ZIP **تأییدشده و byte-identical با Artifact رسمی CI #248** است. استخراج و بررسی Hash فایل EXE روی رایانهٔ کاربر هنوز باید جداگانه انجام شود.

### محدودیت مهم نصب روی PC اصلی کاربر

- در `tools/HOSACO-ControlCenter/MainForm.cs`، نام صف فایل‌محور فعلی `HOSACO HC-630 (LibreCAD File Test)` و DriverName فعلی `HOSACO HC-630 XPSDrv V3` ثابت هستند.
- منطق نصب صریحاً در صورت وجود همین صف، از تغییر آن امتناع می‌کند. اگر DriverName از قبل ثبت شده باشد، بستهٔ موجود را با فایل‌های بستهٔ جدید byte-by-byte مقایسه می‌کند و بستهٔ متفاوت را رد می‌کند.
- از آنجا که Run #248 فیلتر جدیدی نسبت به نسخهٔ قبلی دارد، Setup فعلی نباید روی صف موجود کاربر اجرا شود و تلاش برای نصب آن می‌تواند با امتناع ایمنی متوقف شود. صف فعلی، پورت فایل، درایور ثبت‌شده، COM9 و تنظیمات RAW/WinPrint نباید حذف، بازسازی یا جایگزین شوند.

### گام بعدی — آزمون موازی بدون دست‌زدن به صف موجود

1. پیش از هر اجرای Setup روی PC کاربر، یک بسته/مسیر تست موازی طراحی شود که **DriverName و queue name مستقل و جدید** برای آزمون Clip داشته باشد؛ صف فعلی `HOSACO HC-630 (LibreCAD File Test)` دست‌نخورده باقی بماند.
2. INF/ModelName، نام Driver، منابع Setup و منطق نصب/Verify در مسیر موازی به‌صورت هماهنگ تغییر کنند؛ پورت فقط یک File Port اختصاصی در Documents باشد و COM9/سایر COMها به‌طور قطعی مسدود بمانند.
3. ابتدا CI نصب موازی، ساخت صف و چاپ GDI/WPF/XPS را روی NUL/File Port تأیید کند؛ پاک‌سازی Runner فقط صف و پورت موقت را حذف کند و بستهٔ درایور مشترک را دست نزند.
4. فقط پس از PASS این CI، Setup موازی برای نصب Add-only صف آزمایشی جدید به کاربر داده شود؛ سپس همان فایل LibreCAD مجدداً از مسیر Print ارسال و PDL بررسی شود.

تا انجام مرحلهٔ 4، پشتیبانی جدید `Canvas.Clip` فقط از نظر Build و تست واحد تأیید شده است؛ سازگاری اجرایی آن با چاپ LibreCAD واقعی روی PC کاربر **هنوز NOT TESTED** است. آزمون سخت‌افزاری و حرکت دستگاه نیز انجام نشده و به تأیید صریح جداگانه نیاز دارد.

---

## پیشرفت مسیر آزمون موازی LibreCAD برای فیلتر Canvas.Clip — 2026-12-02

### تأیید فایل Setup دریافت‌شده توسط کاربر

کاربر ZIP مربوط به Run #248 را از مسیر محلی زیر بررسی کرد:

`C:\Users\EHSAN AHANGAR\Desktop\TEMP\hosaco\New folder\HOSACO-HC630-Setup-Windows-x64.zip`

- ZIP size: `67,721,719` bytes — **PASS**.
- ZIP SHA-256: `9fd21b1d83e46569b8add280012c6a4001e18248ddbae77d685294f06994283e` — byte-identical با Artifact رسمی #248.
- ZIP structure: **PASS**؛ تنها ورودی `HOSACO-HC630-Setup.exe` با اندازهٔ `162,424,602` bytes.
- EXE استخراج‌شده در `HOSACO-CI248-Extracted\HOSACO-HC630-Setup.exe`: اندازهٔ `162,424,602` bytes و SHA-256 برابر `90ae670988d3c18417b3a0d01f1152a7bc537a330f4e01d1d635e0b5a4a75cb0` — **PASS**.
- این تأیید فقط صحت Artifact است؛ Setup اصلی #248 روی PC کاربر نصب نشده است و نباید نصب شود، چون نام Driver/Queue با نسخهٔ قبلی مشترک است و منطق محافظ نصب، تغییر بستهٔ ثبت‌شده یا صف موجود را رد می‌کند.

### طراحی مسیر موازی و ایزوله

هدف این مسیر، آزمایش فیلتر تازه با نام‌های کاملاً مستقل است تا صف فعلی `HOSACO HC-630 (LibreCAD File Test)` و درایور قبلی دست‌نخورده بمانند.

- Build ویژه با ثابت `HOSACO_CLIP_TEST_BUILD` و پارامتر `HosacoClipTestBuild=true` اضافه شد.
- نام Driver در build ویژه: `HOSACO HC-630 XPSDrv V3 Clip Test`.
- نام Queue فایل‌محور: `HOSACO HC-630 (LibreCAD Clip Test)`.
- PackageRoot مستقل: `%LOCALAPPDATA%\HOSACO\HC-630\DriverPackage\0.6.1-cliptest`.
- INF و GPD کپی موازی، با ModelName/مدل و Hardware ID مجزا بازنویسی می‌شوند؛ CAT جدید از INF/فایل‌های همین بسته تولید و با گواهی تست همان Runner امضا می‌شود.
- Setup ویژه فقط File Port را مجاز می‌کند؛ checkbox حالت امن غیرفعال، پورت‌ها در شروع enumerate نمی‌شوند، گروه تست سخت‌افزار و Preferences غیرفعال‌اند، backend نصب غیر File Capture را رد می‌کند و مسیر CLI سخت‌افزاری `--install` نیز به‌صورت صریح رد می‌شود.
- فایل capture در Documents با پیشوند `HC630-LibreCAD-ClipTest-` ایجاد می‌شود.
- منطق installer همچنان صف هم‌نام را تغییر نمی‌دهد و بستهٔ ثبت‌شده را فقط در صورت byte-identical بودن قبول می‌کند؛ هویت جدید برای جلوگیری از برخورد با بستهٔ قدیمی طراحی شده است.

### Commitهای مسیر موازی

- `e51b6e0eb6985cc83433f711c3fc7875066acc34` — افزودن حالت Setup فایل‌محور و نام‌های موازی.
- `92a9ee0f48884367f237a9d94001f1694b50c843` — تطبیق هویت INF/GPD با DriverName.
- `4d1737ae375463e0a16ffd0b712155900467a4ac` — پشتیبانی csproj از منابع بستهٔ موازی.
- `89c8688853809eefb61ea5b031eb05de15b6643f` — اصلاح مسیرهای EmbeddedResource شرطی.
- `036237c74e21a74946d357289b48d1ac14dd9eb4` — افزودن گام CI برای ایجاد/امضای بستهٔ Clip Test.
- `8ba46a32e353e8afa70e3da7d0c4891e9e8e267e` — افزودن آزمون نصب و چاپ File Port موازی.
- `606425038a1ced79aaf2daecb42f5b20126600ce` — اصلاح جداکنندهٔ مسیر/Hardware ID در INF موازی.
- `1466f29ac22edec8d20b6962091d59e6e0b77056` — hard guard برای رد CLI سخت‌افزاری در Setup ویژه.
- `aa313beeb379348e8381c88b3409f95b41a144b7` — استفاده از مسیر absolute در آماده‌سازی/امضای بسته.
- `cbf23124115f164894a4e07e479d12ddc20c9053` — بازسازی کامل انتهای Workflow پس از کشف فساد YAML در گام درج آزمون موازی.

### نتایج CI میانی و شکست‌ها (حفظ برای عدم تکرار)

- Run #253، شناسهٔ `46806364738` روی SHA `036237c74e21a74946d357289b48d1ac14dd9eb4`: Job هسته **PASS**؛ Job درایور در گام Prepare Clip Test **FAIL**. علت دقیق در log: رشتهٔ INF مورد انتظار با دو backslash نوشته شده بود و با یک backslash واقعی در INF تطبیق نمی‌کرد؛ خطای ثبت‌شده `The production INF model identity was not found exactly once.` بود. این رشته در Commit `6064250` به یک backslash اصلاح شد.
- Runهای #254، #255، #256 و #257 (شناسه‌های `46806467263`, `46806516013`, `46806530060`, `46806557466`) Job قابل اجرا نداشتند؛ آنها را به‌عنوان شکست آزمون فنی درایور تفسیر نکن. بررسی فایل Workflow نشان داد جایگزینی رشته‌ای JavaScript با suffix خاص `$'`، بخشی از متن PowerShell را از محل خود جدا و YAML را خراب کرده بود. انتهای Workflow در Commit `cbf2312` با slice کامل و بازنویسی ایمن بازسازی شد.
- Run #257 پیش از اصلاح بازسازی Workflow، روی Commit `aa313be` اجرا شد؛ نتیجه‌اش نیز فاقد Job اجرایی بود. هیچ نتیجهٔ تست نصب/صف از آن وجود ندارد.

### Run #258 — وضعیت زمان این ثبت

- Run **#258**، شناسهٔ `46806736405`، URL: https://github.com/ehsanahangar/hosaco/actions/runs/46806736405
- SHA اجراشده: `cbf23124115f164894a4e07e479d12ddc20c9053`.
- Job هسته: **SUCCESS**؛ Build x64 و `ProtocolTests` و `XpsGeometryTests` همگی PASS.
- Job درایور تا مرحلهٔ 17 شامل Restore WDK/SDK، Visual Studio، test certificate، build/sign فیلتر، WPF/XPS smoke utility، بسته‌های تشخیصی، V3 XPSDrv، GPDCheck و ساخت/Verify Setup اصلی و بسته/Setup موازی Clip Test: **PASS**.
- هنگام آخرین بررسی، گام 18 `Smoke-test native driver registration and queue creation` هنوز **IN_PROGRESS** بود و هیچ failure ثبت نشده بود.
- گام‌های بعدی، شامل فایل‌محور بودن Setup موازی، عبور GDI/WPF/XPS از صف جدید، تولید و بررسی PDL و upload Artifact، هنوز **NOT RUN / PENDING** بودند.
- بنابراین در این checkpoint، اجرای #258 هنوز پایان‌یافته نیست و Artifact موازی هنوز برای تحویل به کاربر تأیید نشده است. وضعیت CI را نباید SUCCESS یا نصب موازی را PASS اعلام کرد.

### گام بعدی

1. Run #258 را از GitHub دوباره بررسی کن؛ نتیجهٔ گام 18، سپس گام 19 و 20 را جدا ثبت کن.
2. اگر گام 18 شکست خورد، گزارش/لاگ دقیق همان Job را بخوان و فقط علت را اصلاح کن؛ اگر PASS شد، تست Setup عادی و سپس Setup Clip Test باید هر دو File Port-only و بدون COM باشند.
3. Artifact ویژهٔ `HOSACO-HC630-Clip-Test-Setup-Windows-x64` فقط پس از PASS نصب موازی و تولید غیرصفر PDL قابل تحویل است. SHA256 و اندازهٔ EXE را از log CI استخراج و در چک‌پوینت درج کن.
4. روی PC کاربر فقط Setup ویژهٔ Clip Test با نام صف `HOSACO HC-630 (LibreCAD Clip Test)` نصب شود؛ صف قدیمی، DriverName قدیمی، پورت، RAW/WinPrint، COM9 و هر صف موجود دیگر دست‌نخورده بمانند.
5. پس از نصب تأییدشدهٔ صف موازی، همان رسم تشخیصی LibreCAD به آن چاپ شود؛ فایل `.prn` واقعی از نظر PDL، ابعاد، تعداد خطوط/مسیرهای تکراری، مقیاس و جهت بررسی شود. تا آن زمان پشتیبانی اجرایی Canvas.Clip روی PC کاربر **NOT TESTED** است.
6. هیچ حرکت یا تست COM سخت‌افزاری در این مرحله انجام نشود.

---

## نتیجهٔ نهایی Run #258 و تأیید Artifact موازی Clip Test — 2026-12-02

### نتیجهٔ نهایی CI

- Run **#258**، شناسهٔ 46806736405، روی کد/Workflow SHA cbf23124115f164894a4e07e479d12ddc20c9053 با نتیجهٔ نهایی GitHub Actions **SUCCESS** پایان یافت: https://github.com/ehsanahangar/hosaco/actions/runs/46806736405
- هر دو Job اصلی CI: **SUCCESS**.
- Build هسته و CTest: **PASS**؛ ProtocolTests و XpsGeometryTests موفق.
- Build/Sign فیلتر XPS، ساخت CAT، بستهٔ V3/XPSDrv، GPDCheck و Verify Setup: **PASS**.
- گام 17: تهیهٔ INF/GPD/CAT و Setup با هویت مستقل Clip Test: **PASS**.
- گام 18: ثبت Native Driver و ایجاد صف آزمایشی: **PASS**.
- گام 19: نصب Setup اصلی V3 در CI و آزمون فایل‌محور: **PASS**.
- گام 20: نصب Setup موازی Clip Test، ایجاد صف مستقل و چاپ GDI/WPF/XPS به Local File Port: **PASS**.
- گام‌های آپلود Artifactهای Clip Test، Setup اصلی و بستهٔ درایور: **PASS**.
- همچنان نتیجهٔ تشخیصی کلی HOSACO queue smoke test: FAIL در فایل گزارش ثبت شده است؛ این شکست مربوط به بعضی تست‌های جداگانهٔ V4/Unidrv است. در همان Run، مسیر اصلی V3/XPSDrv و دو آزمون مستقل Setup/File-Port صریحاً **PASS** هستند. نباید این دو سطح را یکی دانست.

### شواهد آزمون Clip Test در CI

گزارش clip-test-installer-smoke.txt در Artifact نشان می‌دهد:
- Queue: HOSACO HC-630 (LibreCAD Clip Test).
- Driver: HOSACO HC-630 XPSDrv V3 Clip Test.
- Driver INF از FileRepository اختصاصی بستهٔ Clip Test بارگذاری شده است.
- Port: Local File Port در RUNNER_TEMP.
- PrintProcessor: winprint؛ Datatype: RAW.
- GDI PDL: **76 bytes**؛ WPF/XPS PDL: **76 bytes**؛ هر دو غیرخالی.
- گزارش صریح می‌گوید DriverName و INF model ID مستقل‌اند؛ Local Port تنها مسیر خروجی بوده؛ هیچ COM باز نشده و هیچ حرکت پلاتری رخ نداده است.
- این شواهد آزمون نصب/چاپ مصنوعی CI را اثبات می‌کند؛ هنوز معادل چاپ واقعی LibreCAD روی PC کاربر نیست.

### Artifact قابل استفاده برای آزمون کنترل‌شدهٔ کاربر

Artifact ویژهٔ Clip Test:
- نام: HOSACO-HC630-Clip-Test-Setup-Windows-x64.
- Artifact ID: 15569900786.
- لینک دانلود رسمی GitHub: https://github.com/ehsanahangar/hosaco/actions/runs/46806736405/artifacts/15569900786
- اندازهٔ ZIP: 67,848,911 bytes.
- SHA-256 خود ZIP: 5f605024b01a6cbaf2794222b173c031007b4d12bc507fa9607144dbdef4aa94.
- ZIP در محیط بررسی با unzip -t اعتبارسنجی شد؛ هیچ خطای ساختاری نداشت.
- EXE در مسیر داخلی HOSACO-HC630-Clip-Test-Installer/HOSACO-HC630-Clip-Test-Setup.exe است؛ اندازهٔ EXE: 162,424,670 bytes.
- SHA-256 EXE: 71172a75ac60f611b95e5eb8166d9225e600dea428c9b7477fdbe4db7b97921c؛ با Hash چاپ‌شده در CI مطابقت کامل دارد.
- PDLهای شاهد داخل Artifact: HOSACO-Clip-Test-FilePort-PrintCapture/Win32-GDI.pdl و WPF-XPS.pdl، هر کدام 76 bytes.

Artifact استاندارد Setup همین Run شناسهٔ جداگانهٔ 15568173836 دارد؛ **برای آزمون LibreCAD از آن استفاده نکن**. فقط Artifact با عنوان Clip Test و شناسهٔ 15569900786 برای صف موازی اختصاص دارد.

### محدودیت‌ها و اقدام بعدی کاربر

- Setup موازی برای Windows x64 ساخته شده و داخل CI با DriverName/Queue جداگانه تست شده است؛ گواهی بسته Self-Signed تستی است و Windows ممکن است برای اعتماد به آن تأیید آگاهانه بخواهد.
- کاربر باید ابتدا ZIP را از لینک Artifact رسمی دانلود و اندازه و SHA-256 را قبل از استخراج تطبیق دهد؛ سپس EXE را استخراج و SHA-256/اندازهٔ آن را نیز بررسی کند.
- پس از بررسی Hash، فقط HOSACO-HC630-Clip-Test-Setup.exe را اجرا کند؛ حالت پیش‌فرض File Output باقی بماند و در درخواست اعتماد به گواهی تستی، فقط در صورت پذیرش آگاهانه تأیید کند.
- صف جدید باید با نام HOSACO HC-630 (LibreCAD Clip Test) ایجاد شود. صف قبلی HOSACO HC-630 (LibreCAD File Test) و هر صف موجود دیگر نباید حذف، بازسازی، تغییر پورت یا تغییر تنظیمات شوند.
- COM9 و هر COM دیگری نباید انتخاب یا باز شود؛ گزینهٔ حالت سخت‌افزاری در Setup ویژه عمداً غیرفعال است.
- پس از نصب، ابتدا فقط یک Job آزمایشی از LibreCAD به صف Clip Test بفرستد؛ فایل خروجی PRN را نگه دارد تا PDL واقعی، هندسه، ابعاد، تعداد خطوط/مسیرهای تکراری و جهت بررسی شود.
- وضعیت فعلی چاپ واقعی LibreCAD روی PC کاربر: **NOT RUN**. وضعیت تست فیزیکی/حرکت پلاتر: **NOT RUN**؛ بدون تیغه و با قلم، و فقط پس از اجازهٔ صریح جداگانه.

### نقطهٔ ادامه

گام بعدی، تحویل Artifact ویژه و هدایت کاربر برای بررسی Hash و نصب Add-only صف Clip Test است؛ پس از آن باید اولین فایل PRN واقعی LibreCAD از صف موازی بررسی شود. هیچ تغییری روی صف قبلی یا COM انجام نشود.

---

## مشاهدهٔ چاپ واقعی LibreCAD روی صف Clip Test در PC کاربر — خروجی صفر‌بایتی (2026-12-02)

کاربر پس از نصب Setup موازی و چاپ از LibreCAD گزارش داد فایل زیر ایجاد شده اما صفر بایت است:

- `HC630-LibreCAD-ClipTest-14050911-075045-939.prn`
- حجم: **0 bytes**.
- این نام با پیشوند خروجی صف Clip Test مطابقت دارد و نشان می‌دهد فایل مقصد ایجاد شده، اما در این Job هیچ بایت PDL به آن نرسیده است.
- این مشاهده، آزمون واقعی LibreCAD روی رایانهٔ کاربر را **FAIL / NOT WORKING** ثبت می‌کند، هرچند CI #258 روی Runner برای GDI و WPF/XPS مصنوعی PASS بوده است. این دو نتیجه را با هم خلط نکن.

### آنچه هنوز مشخص نیست

- آیا LibreCAD Job را به صف درست فرستاده و آیا Spooler Job را پذیرفته است؟
- آیا Windows PrintService رویداد خطا برای XPS pipeline/filter/queue ثبت کرده؟
- آیا فایل صفر‌بایتی مورد بررسی دقیقاً همان مسیر Local Port ثبت‌شده برای صف Clip Test است؟
- آیا XPS تولیدی جدید LibreCAD از نظر ساختار/Content مشابه XPS/OXPS تشخیصی قبلی است یا تفاوت دارد؟
- آیا filter در زمان پردازش به علت Canvas.Clip، geometry، اندازه/تعداد صفحات یا parser با HRESULT شکست می‌خورد؟ هنوز دلیل دقیق در دست نیست.

### محدودیت CI که باید در نظر گرفته شود

آزمون `XpsPipelineSmoke` در CI دو مسیر مصنوعی را آزمایش می‌کند: GDI vector و WPF FixedDocument/XPS. `VerifyPdl` بررسی می‌کند خروجی هر دو حاوی مارکرهای HPGL مورد انتظار باشد و `PreserveCapture` فایل‌های evidence را ذخیره می‌کند. این آزمون، XPS واقعی تولیدشده از LibreCAD روی PC کاربر را اجرا نمی‌کند؛ بنابراین PASS آن دلیل قطعی سازگاری LibreCAD نیست.

### گام بعدی — فقط جمع‌آوری شواهد read-only از PC

از کاربر بخواه یک بلوک PowerShell تشخیصی read-only را اجرا کند که موارد زیر را ثبت کند:
1. مشخصات صف `HOSACO HC-630 (LibreCAD Clip Test)`: DriverName، PortName، Processor، Datatype، Status و JobCount.
2. جزئیات `Get-PrinterPort` برای PortName همان صف.
3. مشخصات Driver و مسیر INF واقعی FileRepository.
4. اندازه/زمان آخرین تغییر PRN صفر‌بایتی و تطبیق با Local Port واقعی.
5. Jobهای باقیمانده از `Get-PrintJob`.
6. رویدادهای Warning/Error و رویدادهای شناخته‌شدهٔ PrintService Admin/Operational در 30 دقیقهٔ اخیر؛ خصوصاً پیام‌های مرتبط با نام صف و XPS filter/pipeline.

تا دریافت این خروجی:
- صف قدیمی و صف جدید را حذف یا بازسازی نکن.
- Driver Store، INF، CAT، DLL، Local Port یا certificate را دست‌کاری نکن.
- تست COM یا هر حرکت سخت‌افزاری انجام نده.
- فایل صفر‌بایتی را حذف یا overwrite نکن؛ برای مقایسه نگه‌دار.
- هنوز XPS/OXPS جدید از LibreCAD درخواست نشده؛ ابتدا رخدادهای PrintService و queue/port را بخوان. اگر رویدادها نشان دادند Job به filter رسیده اما fail شده، گام بعدی دریافت XPS/OXPS همان Job از LibreCAD و تطبیق XML آن با parser است.


---

## تحلیل رویدادهای واقعی PrintService و تطبیق با کد فیلتر — 2026-12-02

### شواهد جمع‌آوری‌شده از رایانهٔ کاربر

کاربر خروجی کامل اسکریپت read-only PowerShell را ارسال کرد. نتایج مهم:

- صف Clip Test موجود است: `HOSACO HC-630 (LibreCAD Clip Test)`.
- DriverName: `HOSACO HC-630 XPSDrv V3 Clip Test`؛ MajorVersion=3؛ Package-aware=True.
- PortName دقیقاً همان فایل گزارش‌شده است:
  `C:\Users\EHSAN AHANGAR\Documents\HOSACO HC-630 Test Output\HC630-LibreCAD-ClipTest-14050911-075045-939.prn`.
- PrintProcessor=`winprint` و Datatype=`RAW`؛ صف Status=Normal و JobCount=0 پس از شکست.
- پورت Local Monitor است و فایل مقصد در 07:55:56 ایجاد شده، اما Length=0 است.
- Driver از FileRepository مسیر `hosaco-hc630-v3.inf_amd64_97d337cf8b69e077\hosaco-hc630-v3.inf` بارگذاری شده؛ DependentFiles شامل `HOSACOFilter.dll` و pipelineconfig است.

### رویدادهای قطعی Windows PrintService

در PrintService/Admin، رویداد ID 372 برای هر Job شکست ثبت کرده است:
- Clip Test: حدود 07:52:30، 07:53:22، 07:55:08 و 07:55:56.
- صف قبلی `HOSACO HC-630 (LibreCAD File Test)`: حدود 07:55:24.
- برای Clip Test، Spool file size برابر 9820 bytes بوده؛ برای صف قدیمی 9810 bytes.
- در هر مورد Number of bytes printed برابر کل Spool file size است، اما Number of pages printed=0.
- خطای Print Processor برابر Win32 error 50 با پیام `The request is not supported` است.

در PrintService/Operational:
- رویداد ID 842 می‌گوید Job از طریق `MS_XPS_PROC` به pipeline ارسال شده است؛ برای Clip Test، Driver همان `HOSACO HC-630 XPSDrv V3 Clip Test` گزارش شده است.
- رویداد ID 824 بلافاصله برای همان Job ثبت شده: `A fatal error occurred ... The print filter pipeline process was terminated. Error information: 0x80070032.`
- `0x80070032` برابر HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED) است.
- هر دو صف Clip Test و File Test در همان بازه با همین کد pipeline شکست خورده‌اند. بنابراین مشکل صرفاً از نام صف یا File Port موازی نیست؛ هر دو مسیر به XPS filter pipeline مشترک می‌رسند و همان خطای Not Supported را نشان می‌دهند.
- رویدادهای ID 809/810/812 حدود 07:50:58 دربارهٔ پاک‌سازی پوشهٔ قدیمی `spool\drivers\x64\3\Old\1` و فایل‌های مفقود آن ثبت شده‌اند. این رویدادها قبل از Jobهای ناموفق‌اند و کدهای 0x2/0x3 (یافت‌نشدن فایل/مسیر) دارند؛ در حال حاضر شاهدی نداریم که علت مستقیم HRESULT 0x80070032 چاپ باشند. جداگانه نگه‌داشته شوند و فعلاً دست‌کاری پوشهٔ Driver Store لازم نیست.

### تطبیق با پیاده‌سازی فعلی فیلتر در HEAD

HEAD شاخه هنگام بررسی همچنان `4fc06ce48232a75e60119ed69a7ff8e91b697dbc` بود.

در `driver-core/windows-filter/HOSACOFilter.cpp`، فیلتر در چند مسیر مشخص `HRESULT_FROM_WIN32(ERROR_NOT_SUPPORTED)` را برمی‌گرداند، از جمله:
1. Canvas دارای OpacityMask یا Opacity غیر از 1.
2. Canvas.Clip که به مستطیل صریح axis-aligned قابل‌تفسیر نباشد یا با Transform به مستطیل axis-aligned تبدیل نشود.
3. Property Elementهای XPS مانند Canvas.Clip / Path.Clip / Canvas.RenderTransform / Path.Data که در این نسخه پشتیبانی نمی‌شوند.
4. محتوای Glyphs، Image، ImageBrush یا VisualBrush.
5. Path دارای Clip، Opacity/OpacityMask پشتیبانی‌نشده یا StrokeDashArray.
6. Path بدون Data attribute صریح یا Path.Data دارای resource reference.
7. Job چندصفحه‌ای (بیش از یک FixedPage).

در `StartOperation`، خطای برگشتی RenderFixedPage یا شرط چندصفحه‌ای به `IPrintPipelineManagerControl::RequestShutdown(hr, nullptr)` فرستاده می‌شود؛ این با ثبت رویداد 824 و HRESULT گزارش‌شده سازگار است. پیام متنی تابع `Trace` فقط از `OutputDebugStringA` منتشر می‌شود و در خروجی فعلی Event Viewer علت مشخص (شمارهٔ 1 تا 7) ثبت نشده است.

تعداد صفحات گزارش‌شده توسط Spooler برای Jobهای شکست‌خورده 1 است؛ پس شرط چندصفحه‌ای فعلاً احتمال پایین‌تری دارد، هرچند شمار FixedPageهای دریافتی فیلتر باید با خود XPS تأیید شود.

### جمع‌بندی وضعیت

- **تأییدشده:** Job به MS_XPS_PROC و سپس XPS Print Filter Pipeline رسیده است.
- **تأییدشده:** خطای نهایی ERROR_NOT_SUPPORTED / 0x80070032 از مسیر چاپ XPS برگشته و قبل از خروج PDL متوقف شده است.
- **ردشده به‌عنوان علت اصلی فعلی:** اشتباه بودن نام/مسیر Local Port یا نبودن صف؛ پیکربندی صف و تطابق PortName با فایل صفر‌بایتی صحیح است.
- **هنوز نامشخص:** دقیقاً کدام ویژگی/ساختار XPS باعث ERROR_NOT_SUPPORTED می‌شود. کد فعلی دلیل‌های مختلف را با یک HRESULT یکسان برمی‌گرداند و رویدادهای PrintService متن Trace را حفظ نمی‌کنند.
- این نتیجه به معنی رفع مشکل نیست؛ چاپ واقعی LibreCAD همچنان **FAIL** است. CI #258 فقط آزمون‌های مصنوعی GDI/WPF-XPS را PASS کرده است.

### گام بعدی — جمع‌آوری XPS واقعی همان تنظیمات LibreCAD

1. هیچ Setup دیگری نصب نشود و هیچ صف، Driver، Port، Print Processor، INF، فایل DLL یا COM تغییر نکند.
2. از همان نقشه و همان تنظیمات چاپ LibreCAD، یک بار خروجی را به **Microsoft XPS Document Writer** بفرست و فایل `.oxps` یا `.xps` تولیدشده را ذخیره و در گفتگو بارگذاری کن. این فقط یک خروجی فایل‌محور است و به HC-630 یا COM وصل نمی‌شود.
3. فایل XPS/OXPS را در سطح package و تمام FixedPageها بررسی می‌کنیم و عناصر/attributeهای ناسازگار را دقیقاً با مسیرهای ERROR_NOT_SUPPORTED بالا تطبیق می‌دهیم.
4. اگر فایل ذخیره‌شده با Job واقعی تفاوت داشت یا علت را نشان نداد، نسخهٔ تشخیصی بعدی فیلتر باید هر شاخهٔ رد را با شناسهٔ HRESULT متمایز یا گزارش تشخیصی قابل‌خواندن ثبت کند؛ قبل از نصب هر build جدید، CI باید آن را روی Runner تأیید کند.
5. فایل صفر‌بایتی و هر دو صف موجود حفظ شوند؛ هیچ تست سخت‌افزاری یا COM انجام نشود.


---

## اصلاح اطلاعات پورت فیزیکی دستگاه بر اساس توضیح کاربر — 2026-12-02

کاربر تصریح کرد پورت COM متصل به دستگاه HOSACO HC-630، **COM8** است، نه COM9.

- از این نقطه به بعد، دستورالعمل‌های عملیاتی باید COM8 را پورت فیزیکی دستگاه فرض کنند.
- هر اشارهٔ قدیمی به COM9 در بخش‌های تاریخی/آزمون‌های قبلی، سابقهٔ ثبت‌شده است و نباید به‌عنوان وضعیت فعلی پورت تفسیر شود.
- سه صفی که کاربر در فهرست Printers دیده است:
  1. `HOSACO HC-630`
  2. `HOSACO HC-630 (LibreCAD Clip Test)`
  3. `HOSACO HC-630 (LibreCAD File Test)`
- صرف نام صف‌ها مشخص نمی‌کند کدام صف به COM8 متصل است. تا زمان دریافت خروجی read-only از `Get-Printer` شامل Name/DriverName/PortName، نباید فرض شود صف اصلی دقیقاً به COM8 وصل است.
- دو صف `LibreCAD Clip Test` و `LibreCAD File Test` برای آزمون فایل‌محور طراحی شده‌اند و باید Port فایل‌محور خود را حفظ کنند؛ آن‌ها را به COM8 تغییر نده.
- هیچ تست فیزیکی/حرکت دستگاه و هیچ تغییر در Port انجام نشود مگر با اجازهٔ صریح کاربر.


---

## اولویت اجرایی کاربر برای پایان سریع پروژه — 2026-12-02

کاربر تأکید کرد هدف فعلی پایان‌دادن به درایور نهایی با حداقل چرخه‌های اضافی است:
- دستگاه HOSACO فعلاً از سیستم جداست؛ این وضعیت برای تحلیل فایل و CI مطلوب است و هیچ نیازی به اتصال دستگاه نیست.
- پورت فیزیکی دستگاه COM8 است؛ اما تا مرحلهٔ نهایی سخت‌افزاری نباید باز یا تغییر داده شود.
- کاربر نمی‌خواهد تست‌های تکراری، نصب‌های مکرر، یا بررسی‌های اولویت دوم/سوم انجام شود.
- تنظیم ابعاد/مقیاس/صفحه در LibreCAD نامطمئن و نامطلوب است؛ در گام فعلی ابعاد ترسیم نباید محور تحلیل یا معیار پذیرش شود. تمرکز فقط روی رسیدن به PDL غیرخالی و صحت تبدیل مسیرهای برداری/فرمان‌های خروجی است.
- سه صف موجود HOSACO حفظ شوند؛ دو صف LibreCAD File Test و Clip Test همچنان file-only بمانند و صف اصلی هم بدون بررسی/اجازه تغییر نکند.
- به‌خاطر Event ID 824 و HRESULT 0x80070032، علت دقیق توقف XPS Filter Pipeline هنوز نامشخص است. به‌جای چاپ‌های تکراری روی صف‌های HOSACO، تنها ورودی ضروری بعدی یک‌بار خروجی XPS/OXPS واقعی LibreCAD به Microsoft XPS Document Writer است تا package/FixedPage بررسی شود. این کار هیچ اتصال یا حرکت فیزیکی ندارد و تست درایور HOSACO محسوب نمی‌شود.
- پس از دریافت XPS/OXPS، فقط مسیرهای رد ERROR_NOT_SUPPORTED بررسی و اصلاح شوند؛ سپس یک اجرای CI هدفمند برای Build/تست parser و تولید PDL. از تکرار ماتریس‌های قبلی GDI، نصب چندباره یا آزمون‌های خارج از مسئله پرهیز شود.
- تا وقتی ورودی XPS موجود نیست، ادعای رفع مشکل یا آماده‌بودن درایور نهایی ممنوع است. شکست چاپ واقعی LibreCAD و خروجی صفر‌بایتی همچنان وضعیت پذیرش فعلی را **FAIL** نگه می‌دارد.


---

## بازبینی واقعی شاخه، CI و Artifact پس از تشخیص XPS Pipeline — 2026-12-02

### وضعیت مخزن در شروع این نوبت

- شاخهٔ فعال: `hc630-standalone-driver-v1`.
- HEAD واقعی GitHub پیش از این ثبت: `902c9074a603658b1ef37ab2580d03d1191f15a9` — `docs: set finalization priorities and minimize LibreCAD retests`.
- مقایسهٔ `4fc06ce48232a75e60119ed69a7ff8e91b697dbc...902c9074a603658b1ef37ab2580d03d1191f15a9` نشان داد فقط ۳ کامیت بعدی وجود دارد و هر سه صرفاً `driver-core/PROJECT-CHECKPOINT-FA.md` را تغییر داده‌اند؛ مجموع تغییرات ۹۸ خط افزوده و صفر حذف است. هیچ تغییر کد یا Workflow بعد از آخرین نسخهٔ کد بررسی‌شده ثبت نشده است.
- آخرین Commit کد/Workflow مربوط به این مرحله: `cbf23124115f164894a4e07e479d12ddc20c9053`؛ آخرین Run فنی روی همین SHA اجرا شده است.
- Workflow در `.github/workflows/build-windows.yml` تغییر مستندات چک‌پوینت را با `paths-ignore` از CI push مستثنا می‌کند؛ بنابراین برای این ثبت مستنداتی انتظار Run فنی جدید وجود ندارد.

### راستی‌آزمایی آخرین CI و Artifact

- آخرین Run در شاخه: [Run #258](https://github.com/ehsanahangar/hosaco/actions/runs/46806736405)، شناسه `46806736405`، SHA `cbf23124115f164894a4e07e479d12ddc20c9053`، نتیجهٔ نهایی GitHub Actions: **SUCCESS**.
- هر دو Job کامل شدند: Build هسته و تست‌های خودکار؛ Build/Sign فیلتر و بستهٔ V3/XPSDrv؛ GPDCheck؛ ساخت و Verify Setup؛ ثبت درایور و ساخت صف Clip Test؛ آزمون چاپ فایل‌محور Setup اصلی و Clip Test؛ و Upload Artifactها همگی **PASS**. هیچ مرحلهٔ سخت‌افزاری یا COM اجرا نشد.
- Artifact Clip Test: `15569900786`، نام `HOSACO-HC630-Clip-Test-Setup-Windows-x64`، حجم `67,848,911` bytes. ZIP دانلود و با `unzip -t` اعتبارسنجی شد؛ SHA-256 مستقل آن `5f605024b01a6cbaf2794222b173c031007b4d12bc507fa9607144dbdef4aa94` است و با مقدار ثبت‌شدهٔ قبلی مطابقت کامل دارد.
- EXE داخل ZIP: `HOSACO-HC630-Clip-Test-Setup.exe`، حجم `162,424,670` bytes؛ SHA-256 مستقل `71172a75ac60f611b95e5eb8166d9225e600dea428c9b7477fdbe4db7b97921c` و مطابق Hash قبلی است.
- فایل `clip-test-installer-smoke.txt` صف `HOSACO HC-630 (LibreCAD Clip Test)`، Driver مستقل `HOSACO HC-630 XPSDrv V3 Clip Test`، Local File Port موقت، `winprint/RAW` و دو PDL مصنوعی غیرخالی را تأیید می‌کند: Win32 GDI برابر ۷۶ bytes و WPF/XPS برابر ۷۶ bytes. این فقط آزمون Runner/CI است و چاپ واقعی LibreCAD روی PC کاربر را اثبات نمی‌کند.
- Artifact و PDLهای آن، ورودی‌های مصنوعی Smoke هستند؛ نتیجهٔ PASS آن‌ها نباید با خطای واقعی LibreCAD یا پذیرش محصول نهایی یکی گرفته شود.

### وضعیت واقعی پذیرش LibreCAD — بدون تغییر

- آخرین خروجی واقعی گزارش‌شده از LibreCAD روی صف Clip Test همچنان فایل صفر‌بایتی است.
- PrintService/Admin Event ID 372، خطای Print Processor برابر Win32 error 50 را ثبت کرده است.
- PrintService/Operational Event ID 842 رسیدن Job به `MS_XPS_PROC` و Event ID 824 پایان یافتن XPS Filter Pipeline با `0x80070032` (`ERROR_NOT_SUPPORTED`) را ثبت کرده است.
- علت دقیق از میان شاخه‌های رد فیلتر هنوز معلوم نیست. مسیرهای محتمل در `driver-core/windows-filter/HOSACOFilter.cpp` قبلاً فهرست شده‌اند؛ تا مشاهدهٔ XPS/OXPS واقعی همین Job نباید یکی را حدس زد یا تغییر کد را بی‌دلیل شروع کرد.
- پورت فیزیکی دستگاه طبق اصلاح ثبت‌شده COM8 است؛ در این نوبت هیچ COM، صف، Driver Store، Port، Print Processor یا تنظیم Windows کاربر تغییر نکرده است.

### نقطهٔ ادامهٔ قطعی — ورودی لازم پیش از تغییر کد

1. از همان نقشه و همان تنظیمات LibreCAD، یک بار Printer را روی **Microsoft XPS Document Writer** قرار بده و فایل `.oxps` یا `.xps` خروجی را ذخیره و در گفتگو بارگذاری کن. این کار فقط فایل XPS تولید می‌کند و به هیچ‌یک از صف‌های HOSACO یا COM8 وصل نمی‌شود.
2. پس از دریافت فایل، package و همهٔ `FixedPage`ها را بررسی کن؛ Canvas/Path attributeها، Property Elementها، Clip/Transform/Opacity، resourceها، تعداد صفحات و Geometry را با شرط‌های رد در `driver-core/windows-filter/HOSACOFilter.cpp` تطبیق بده.
3. فقط شاخه‌ای را که فایل واقعی اثبات می‌کند اصلاح کن و برای همان ساختار XPS تست رگرسیون در `driver-core/tests/` اضافه کن؛ سپس یک CI هدفمند برای Build، تست parser و تولید PDL اجرا کن. ماتریس‌های قبلی GDI، نصب مجدد و تست سخت‌افزار تکرار نشوند.
4. تا دریافت و تحلیل این ورودی، تغییر کد برای دور زدن حدسی `ERROR_NOT_SUPPORTED` انجام نشود و چاپ LibreCAD/آماده‌بودن نهایی درایور همچنان **FAIL / NOT VERIFIED** باقی بماند.

**وضعیت این نوبت:** بازبینی شاخه، کامیت‌ها، CI و Artifact انجام شد؛ هیچ تغییر سورس یا تست جدیدی انجام نشد، زیرا ورودی XPS/OXPS واقعی هنوز در دسترس نیست. این ثبت صرفاً همگام‌سازی شواهد و تعیین گام بعدی است.


---

## تشخیص OXPS واقعی LibreCAD و اصلاح محدود Path.Clip — 2026-12-02

### فایل ورودی واقعی

- فایل کاربر: `test.oxps`
- حجم: `7,170` bytes؛ SHA-256: `db2c17bfd2bef39b43db34ba77bcf2a8da7e23b5811fff43180f2f5ad8a4278e`.
- ساختار ZIP: **PASS**؛ ۱۰ جزء، `ZipFile.testzip()` بدون خطا.
- یک `FixedDocument` و دقیقاً یک `FixedPage` دارد؛ اندازهٔ صفحه `816 × 1056 DIP`.
- `FixedPage` تنها یک `Path` دارد. `Path.Data` یک مسیر بسته با Cubic Bezier و marker نوع Fill `F1` است؛ متن/Glyph، تصویر Raster و Brush منبع‌دار در صفحه وجود ندارد.
- Path دارای `RenderTransform="1,0,0,1,816.48,527.84"` و `Clip` صریح به شکل یک مستطیل بستهٔ محورهم‌راستا است. Clip روی خود Path است، نه Canvas.
- PrintTicket اندازهٔ Letter، Portrait، 600×600 و یک نسخه را ثبت می‌کند. این Metadata علت خطای فیلتر را نشان نمی‌دهد.

### علت مستقیم با شواهد

- در HEAD پیش از اصلاح، `HasUnsupportedVisualEffects(reader, true)` وجود هر Attribute به نام `Clip` روی Path را بدون بررسی شکل Clip رد می‌کرد و `ERROR_NOT_SUPPORTED` برمی‌گرداند.
- این رفتار با Event ID 824 و `0x80070032` روی رایانهٔ کاربر سازگار است. اکنون علت مستقیم برای همین فایل مشخص است: **Path.Clip مستطیلیِ Attribute**.
- استاندارد OpenXPS تصریح می‌کند Clip و Path هر دو با effective RenderTransform عنصر تبدیل شوند. مرجع: ECMA-388، بخش Rendering Rules §18.3.2، نتیجهٔ جست‌وجوی استاندارد: https://www.ecma-international.org/wp-content/uploads/ECMA-388_1st_edition_june_2009.pdf
- parser موجود از قبل Cubic Bezier، marker `F1` و Path RenderTransform را پشتیبانی می‌کرد؛ Property Elementها و Clip غیرمستطیلی همچنان پشتیبانی‌نشده باقی می‌مانند.

### اصلاح کد در Commit

- Commit کد: `7567574e138caeffc7a8d9d2785230dd5264a1e3` — `fix: support rectangular Path.Clip from LibreCAD XPS`.
- مسیرهای تغییرکرده:
  - `driver-core/windows-filter/HOSACOFilter.cpp`: Clip از predicate رد عمومی حذف شد؛ پس از تبدیل Path به مختصات صفحه، Attribute `Path.Clip` با effective transform مشترک Parse و اعمال می‌شود.
  - `driver-core/src/XpsGeometry.hpp` و `driver-core/src/XpsGeometry.cpp`: تابع محدود `applyAxisAlignedRectClip` اضافه شد. فقط یک مستطیل صریح که پس از transform محورهم‌راستا بماند پذیرفته می‌شود؛ هندسه با clipping segment-level بریده می‌شود.
  - `driver-core/tests/XpsGeometryTests.cpp`: تست مسیر Cubic واقعی OXPS، انتقال، محدودهٔ Clip، clipping خط و رد Clip مثلثی/بدون mutation اضافه شد.
  - `driver-core/tests/XpsPipelineSmoke/Program.cs`: ورودی WPF/XPS Smoke به Path بستهٔ Cubic با همان Path.Clip و TranslateTransform تغییر کرد تا Filter Pipeline واقعی در CI این حالت را پردازش کند.
- Clip مثلثی، چرخیده/کج‌شده، Property Element `Path.Clip`، OpacityMask، resource reference و انواع Clip ناشناخته هنوز fail-closed رد می‌شوند. پشتیبانی عمومی از هر نوع Path.Clip ادعا نمی‌شود.

### CI هدفمند

- Run #259، شناسه `46890195015`، SHA `7567574e138caeffc7a8d9d2785230dd5264a1e3`: https://github.com/ehsanahangar/hosaco/actions/runs/46890195015
- در آخرین بررسی این ثبت: Job هسته و Build/CTest موفق؛ Job ساخت/امضای فیلتر و بسته در حال اجرا بود. نتیجهٔ Pipeline/Installer و Artifact هنوز **PENDING** است؛ تا پایان Run نتیجهٔ موفق اعلام نشود.
- هیچ COM، صف یا تنظیمی روی رایانهٔ کاربر تغییر نکرد و هیچ Jobی به دستگاه واقعی فرستاده نشد.

### گام بعد

1. Run #259 و لاگ‌های آن را تا پایان بررسی کن؛ به‌خصوص WPF/XPS روی صف Clip Test و تولید PDL غیرخالی را مستقل تأیید کن.
2. اگر WPF/XPS شکست خورد، گزارش/لاگ مرحلهٔ 20 و ساختار واقعی XPS تولیدی WPF را بررسی کن؛ پشتیبانی Path.Clip را گسترده‌تر از شواهد موجود نکن.
3. پس از PASS، فایل PRN واقعی LibreCAD باید در یک Job فایل‌محور کنترل‌شده دوباره تولید و بررسی شود؛ صفر‌بایتی قبلی و هر سه صف موجود حفظ شوند.
4. چاپ LibreCAD روی PC کاربر تا آن آزمون مجدد **NOT VERIFIED** است؛ تست فیزیکی COM8 یا حرکت دستگاه در این مرحله انجام نشود.


---

## نتیجهٔ نهایی Run #259 و ساخت هویت مستقل PathClip — 2026-12-02

### نتیجهٔ نهایی اصلاح Path.Clip

- Run **#259**، شناسه `46890195015`، Commit کد `7567574e138caeffc7a8d9d2785230dd5264a1e3`: **GitHub Actions SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Build و CTest هسته، ساخت/امضای فیلتر، ساخت ابزار WPF/XPS، GPDCheck، بستهٔ V3، ساخت و Verify Setup، ثبت Driver/Queue و آزمون‌های File-Port همگی **PASS** شدند.
- دروازهٔ V3/XPSDrv شامل GDI و WPF/XPS **PASS** شد. دو PDL معتبر تولید شد: GDI برابر ۷۶ بایت و WPF/XPS برابر **۱۳۱۰ بایت**.
- PDL مربوط به WPF/XPS شامل مارکرهای `;IN;`, `;PA0,0`, `;PU`, `;PD` و پایان `;PU0,0;!PG;` است؛ خروجی XML خام نیست.
- SHA-256 فایل WPF/XPS PDL: `72710da2417087e193a17281c357731914a50e7105b79347ee9ca06ed0b12993`.
- مختصات PDL در محدودهٔ Clip تبدیل‌شده قرار دارند؛ با مقیاس فعلی 40 واحد/mm، حداقل/حداکثر X برابر 400 و 9036 و حداقل/حداکثر Y برابر 1667 و 10306 واحد دستگاه است.
- گزارش تشخیصی کلی `HOSACO queue smoke test: FAIL` همچنان به علت شاخه‌های تشخیصی جداگانهٔ V4 و Unidrv شکست دارد؛ از جمله ساخت صف‌های V4 و کنترل GDI روی Unidrv. این موارد نتیجهٔ PASS مسیر تولیدی V3/XPSDrv را نفی نمی‌کنند و نباید با آن ادغام شوند.
- Artifact #259 با هویت قبلی `HOSACO HC-630 XPSDrv V3 Clip Test` و صف `HOSACO HC-630 (LibreCAD Clip Test)` ساخته شده بود. چون همین هویت روی PC کاربر قبلاً ثبت شده و بستهٔ جدید با همان نام از روی Hash متفاوت توسط محافظ نصب رد می‌شود، **Artifact #259 برای نصب روی PC کاربر مناسب نیست و نباید به‌عنوان Setup بعدی استفاده شود**.

### هویت موازی جدید برای آزمون واقعی کاربر

- Commit کد/Workflow هویت موازی: `92ecee143a9cf2ce5ecf70f6592fa597a457c09e` — `safety: isolate LibreCAD PathClip retest identity`.
- فایل‌های تغییرکرده:
  - `tools/HOSACO-ControlCenter/MainForm.cs`
  - `tools/HOSACO-ControlCenter/HOSACO.ControlCenter.csproj`
  - `.github/workflows/build-windows.yml`
- هویت مستقل:
  - Queue: `HOSACO HC-630 (LibreCAD PathClip Test)`
  - DriverName: `HOSACO HC-630 XPSDrv V3 PathClip Test`
  - INF Model Hardware ID: `ROOT\\HOSACO_HC630_V3_PATHCLIPTEST_SERIAL`
  - Package extraction directory: `0.6.1-pathcliptest`
  - Setup assembly/file version: `0.6.1.260`
- Build ویژه با `HosacoPathClipTestBuild=true` و `HOSACO_PATHCLIP_TEST_BUILD` ساخته می‌شود. در این Build متغیر محافظ file-only فعال است؛ پورت‌ها enumerate نمی‌شوند، کنترل‌های سخت‌افزار و Preferences غیرفعال‌اند، CLI سخت‌افزاری رد می‌شود و نصب فقط صف فایل‌محور را مجاز می‌کند.
- مسیر خروجی فایل کاربر با پیشوند `HC630-LibreCAD-PathClipTest-` است. این Build از مسیر بستهٔ `HOSACO-V3-XPSDrv-PathClipTest` و نام‌های جدید Driver/Queue/INF استفاده می‌کند.
- محافظ نصب همچنان صف هم‌نام موجود را تغییر نمی‌دهد؛ اگر صف جدید از قبل وجود داشته باشد نصب متوقف می‌شود. اگر DriverName از قبل موجود باشد، فقط بستهٔ byte-identical پذیرفته می‌شود و بستهٔ متفاوت رد خواهد شد. هیچ `Set-Printer` یا جایگزینی صف موجود اضافه نشده است.
- این هویت به صف قبلی `HOSACO HC-630 (LibreCAD Clip Test)` و DriverName قبلی متصل نیست؛ بنابراین می‌توان آزمون بعدی را Add-only و در صف موازی جدا انجام داد.

### نتیجهٔ نهایی CI هویت PathClip

- Run **#260**، شناسه `46892101205`، SHA اجراشده `92ecee143a9cf2ce5ecf70f6592fa597a457c09e`: [GitHub Actions Run #260](https://github.com/ehsanahangar/hosaco/actions/runs/46892101205) — **SUCCESS**؛ هر دو Job اصلی SUCCESS.
- Build/CTest، Build/Sign فیلتر و CAT، WPF/XPS smoke utility، بستهٔ تولیدی V3، GPDCheck، ساخت و Verify Setup اصلی، ساخت/امضای INF/GPD و Setup ویژهٔ PathClip، ثبت Driver/Queue و آزمون File-Port Setup اصلی و PathClip همگی **PASS**.
- گام 20، `Exercise isolated PathClip Test installer and file-port print path`: **PASS**.
- گزارش `pathclip-test-installer-smoke.txt`:
  - Queue: `HOSACO HC-630 (LibreCAD PathClip Test)`
  - Driver: `HOSACO HC-630 XPSDrv V3 PathClip Test`
  - Driver INF از FileRepository اختصاصی PathClip بارگذاری شده است.
  - Port: Local File Port موقت در Runner.
  - PrintProcessor: `winprint`؛ Datatype: `RAW`.
  - GDI PDL: **76 bytes**؛ WPF/XPS PDL: **1310 bytes**.
  - هیچ COM باز نشده و هیچ حرکت پلاتری رخ نداده است.
- Artifact نصب PathClip:
  - نام: `HOSACO-HC630-PathClip-Test-Setup-Windows-x64`
  - Artifact ID: `15609054390`
  - لینک: https://github.com/ehsanahangar/hosaco/actions/runs/46892101205/artifacts/15609054390
  - ZIP size: `67,852,493` bytes
  - ZIP SHA-256: `9b129a06be4d963d54a27717712235f648ae3df271f8a53d3a3986d7efcfbfda`
  - EXE داخل ZIP: `HOSACO-HC630-PathClip-Test-Installer/HOSACO-HC630-PathClip-Test-Setup.exe`
  - EXE size: `162,428,790` bytes
  - EXE SHA-256: `e8c8610350510681e656a527f92327ca612f2621ba0fa61b29f78d5078192736`
  - ZIP در محیط بررسی با `ZipFile.testzip()` اعتبارسنجی شد؛ هیچ خطای ساختاری نداشت.
  - WPF/XPS PDL داخل Artifact: ۱۳۱۰ بایت، SHA-256 همان `72710da2417087e193a17281c357731914a50e7105b79347ee9ca06ed0b12993`.
- این Artifact برای ایجاد **صف جدید PathClip Test** به‌صورت file-only طراحی شده است؛ هنوز روی PC کاربر نصب نشده است.

### گام بعدی — آزمون واقعی LibreCAD با صف جدید

1. کاربر ZIP را از لینک Artifact #260 دریافت و پیش از استخراج SHA-256 آن را با مقدار بالا تطبیق دهد؛ سپس EXE را استخراج و اندازه و SHA-256 آن را نیز جداگانه کنترل کند.
2. فقط `HOSACO-HC630-PathClip-Test-Setup.exe` را اجرا کند. گواهی self-signed/تستی است؛ اعتماد فقط با پذیرش آگاهانهٔ نسخهٔ آزمایشی انجام شود.
3. حالت File Output پیش‌فرض حفظ شود و صف جدید `HOSACO HC-630 (LibreCAD PathClip Test)` ایجاد گردد.
4. صف/Driver قدیمی `LibreCAD Clip Test`، صف `LibreCAD File Test`، صف اصلی `HOSACO HC-630`، پورت‌ها و تنظیمات آن‌ها دست‌نخورده باقی بمانند. هیچ COM انتخاب یا باز نشود؛ پورت فیزیکی اعلام‌شده COM8 است ولی در این آزمون استفاده نمی‌شود.
5. همان فایل/نقشهٔ LibreCAD یک بار از مسیر Print روی صف **PathClip Test** ارسال شود؛ PRN تازه با پیشوند `HC630-LibreCAD-PathClipTest-` حفظ و برای تحلیل PDL بارگذاری شود.
6. وضعیت چاپ واقعی LibreCAD روی PC کاربر تا دریافت PRN تازه **NOT RUN / NOT VERIFIED** است. CI #259/#260 اثبات می‌کند فیلتر نسخهٔ جدید برای یک WPF/XPS هم‌ساخت با ورودی OXPS، Path.Clip مستطیلی را درست پردازش می‌کند؛ اما هنوز اجرای واقعی LibreCAD روی PC کاربر پس از اصلاح انجام نشده است.
7. تست فیزیکی، COM8، حرکت دستگاه یا برش در این مرحله **NOT RUN** و خارج از دامنه است.

**وضعیت این نوبت:** Path.Clip مستطیلی تشخیص و اصلاح شد؛ Run #259/#260 موفق شدند؛ Artifact موازی با هویت یکتا ساخته و Hash آن بررسی شد. هیچ نصب یا تغییر صف روی رایانهٔ اصلی کاربر انجام نشد. نقطهٔ باز بعدی فقط نصب Add-only صف PathClip Test و بررسی PRN واقعی LibreCAD است.


---

## نتیجهٔ آزمون فایل‌محور HYCAD روی صف PathClip Test — 2026-12-02

### شواهد دریافت‌شده از رایانهٔ کاربر

- پس از نصب Add-only بستهٔ PathClip Test، بررسی فقط‌خواندنی صف نشان داده بود:
  - Queue: `HOSACO HC-630 (LibreCAD PathClip Test)`
  - Driver: `HOSACO HC-630 XPSDrv V3 PathClip Test`
  - Port: مسیر فایل در `Documents\HOSACO HC-630 Test Output\...`. این مسیر فایل‌محور است و COM نیست.
  - PrintProcessor: `winprint`؛ Datatype: `RAW`؛ Shared: `False`.
- کاربر برای بررسی مستقل از Print Preview مبهم LibreCAD، در HYCAD یک دایره و یک شکل چهارضلعی (که کاربر آن را مربع توصیف کرده) رسم و از صف PathClip Test چاپ کرده است.
- محتوای متنی فایل PRN گزارش‌شده در همان مسیر خروجی، اندازهٔ **۵۴۴ بایت** دارد. کاربر ابتدای ۵۰۰ بایت و انتهای ۳۰۰ بایت را ارسال کرد؛ بخش‌ها هم‌پوشانی دارند و دستورات هندسی و پایان فایل قابل شناسایی‌اند.
- خروجی با ` ;IN;PA0,0; ` آغاز می‌شود و با `PU0,0;!PG;` پایان می‌یابد. PDL شامل دستورات `PU` و `PD` با مختصات عددی است؛ XML/XPS خام نیست.

### تحلیل هندسهٔ PDL

- **دایره: PASS از نظر بسته‌بودن مسیر.** مسیر از `(2544,3194)` آغاز و پس از نقاط متعدد دوباره دقیقاً به همان نقطه ختم می‌شود. بازهٔ مختصات مشاهده‌شده: X حدود 1081 تا 2544 و Y حدود 2462 تا 3924؛ گسترهٔ دو محور تقریباً برابر است.
- **چهارضلعی: PASS از نظر بسته‌بودن مسیر.** مسیر از `(2847,2474)` آغاز شده و رأس‌های بعدی مشاهده‌شده `(2847,3758)`، `(4036,3758)`، `(4036,2474)` و بازگشت به `(2847,2474)` هستند. این مسیر بسته است. چون گسترهٔ X برابر 1189 و گسترهٔ Y برابر 1284 واحد گزارش شده، بدون بررسی نسبت مقیاس/تنظیمات نباید آن را مربع هندسیِ دقیق اعلام کرد؛ در این سند «چهارضلعی بسته» ثبت می‌شود.
- **مسیر کوچک اضافی: نیازمند بررسی منشأ.** یک کانتور بستهٔ بسیار کوچک در محدودهٔ X حدود 1479 تا 1482 و Y حدود 3253 تا 3257 وجود دارد. منشأ آن از متن فعلی معلوم نیست؛ فعلاً نباید آن را به خطای درایور یا جزء مورد انتظار نقشه نسبت داد.
- **پایان Job: PASS.** فرمان `PU0,0;!PG;` موجود است.

### طبقه‌بندی نتیجه و محدودیت ادعا

- تولید فایل غیرخالی از صف مستقل PathClip Test با خروجی برنامهٔ HYCAD: **PASS (طبق گزارش و متن PRN کاربر)**.
- تولید PDL با ساختار دستوری HP-GL و پایان صفحه: **PASS**.
- مسیر دایره‌ای بسته و مسیر چهارضلعی بسته در PDL: **PASS**.
- تطابق ابعاد فیزیکی، مقیاس، جهت و جانمایی با سند مرجع: **NOT VERIFIED**؛ ابعاد مورد انتظار و اندازه‌گیری مرجع ارائه نشده است.
- اجرای واقعی LibreCAD پس از اصلاح Path.Clip روی صف PathClip Test: **NOT RUN / NOT VERIFIED**. آزمون HYCAD جایگزین آزمون پذیرش LibreCAD نمی‌شود.
- اتصال COM8، حرکت دستگاه و آزمون برش/قلم فیزیکی: **NOT RUN**.

### تصمیم ادامه

- این نتیجه نشان می‌دهد صف و مسیر فایل‌محور PathClip Test صرفاً PDL مصنوعی CI تولید نمی‌کنند و توانسته‌اند خروجی واقعی گزارش‌شده از HYCAD را نیز به HP-GL غیرخالی تبدیل کنند.
- این نتیجه به‌تنهایی صحت تمام اشکال، تمام برنامه‌ها یا پذیرش نهایی درایور را ثابت نمی‌کند.
- گام پذیرش باز همان یک آزمون مستقیم LibreCAD با صف `HOSACO HC-630 (LibreCAD PathClip Test)` است؛ هیچ نصب مجددی لازم نیست. صف‌ها و پورت‌های موجود دست‌نخورده بمانند و هیچ تستی به COM8 یا دستگاه فیزیکی ارسال نشود.
- مسیر کوچک اضافی در PDL در تحلیل بعدی ثبت و ردیابی شود؛ فعلاً به‌خاطر آن تست تکراری یا تغییر کد انجام نشود.

**وضعیت این به‌روزرسانی:** فقط شواهد HYCAD و طبقه‌بندی آن ثبت شد؛ هیچ کد، صف، پورت، تنظیم Windows یا Workflow تغییر نکرد. چون تغییر فقط در چک‌پوینت است، اجرای CI فنی جدید لازم نیست.


---

## بازتنظیم اولویت توسعه: قابلیت‌های مستقل استاندارد XPS — 2026-12-02

### جهت قطعی محصول و نقش برنامه‌های بیرونی

کاربر مجدداً تأکید کرد محصول نهایی باید **درایور مستقل ویندوز برای HOSACO HC-630** باشد؛ نه راهکاری وابسته به LibreCAD، HYCAD یا هر نرم‌افزار طراحی دیگر.

- LibreCAD، HYCAD، CorelDRAW، Illustrator و AutoCAD فقط می‌توانند clientهای خارجی مسیر استاندارد Print برای آزمون پذیرش باشند.
- مقایسهٔ مکرر خروجی دو برنامه هدف توسعه نیست و نباید گام پیش‌فرض بعدی باشد.
- توسعه باید روی ورودی استاندارد XPS/Print Pipeline ویندوز، تبدیل هندسهٔ برداری عمومی، تولید PDL و بستهٔ نصب V3/XPSDrv متمرکز بماند.
- هیچ runtime، plugin یا وابستگی به Inkcut یا نرم‌افزار CAD در محصول نهایی مجاز نیست.

### وضعیت واقعی کد در شروع این مسیر

- HEAD شاخه: `8a91646c8776bee9067ebe92a7f0521019c75935`.
- آخرین کد پیش از این مسیر، مسیر XPS را فقط برای Pathهای دارای `Data` attribute پشتیبانی می‌کرد؛ Property Element `Path.Data` صریحاً رد می‌شد.
- شکاف‌های بزرگ‌تر فیلتر همچنان عبارت‌اند از: `PathFigure` و segmentهای verbose، منابع و resource-referenceها، XPS Glyphs/متن، تصاویر و Brushهای Raster/Visual، انواع Clip/Opacity خارج از subset امن و job چندصفحه‌ای.
- مسیر GDI و WPF/XPS در V3/XPSDrv طبق CIهای #259/#260 در Runner روی NUL/File Port به PDL رسیده‌اند؛ این آزمون‌ها پشتیبانی عمومی همهٔ محتواهای XPS را اثبات نمی‌کنند.
- بستهٔ نصب اصلی Control Center از V3/XPSDrv تولیدشده در CI تغذیه می‌شود. `driver-core/package-template` قالب قدیمی V4 تشخیصی است و نباید به‌عنوان منبع بستهٔ نصب فعلی فرض شود.

### تغییر کد: پشتیبانی محدود Path.Data / PathGeometry

دو Commit روی شاخه ثبت شده‌اند:

1. `18f2ce0ae71b67d8096832e0ea814b52ba809e84` — `feat: accept XPS Path.Data PathGeometry Figures property`
   - `driver-core/windows-filter/HOSACOFilter.cpp`: رد عمومی Property Element `Path.Data` برداشته شد. فیلتر اکنون ورودی تک‌هندسه‌ای `<Path.Data><PathGeometry Figures="..."/></Path.Data>` را به‌عنوان منبع صریح Figures می‌خواند؛ Data attribute قبلی همچنان حفظ شده است.
   - `driver-core/tests/XpsPipelineSmoke/Program.cs`: هندسهٔ نمونه از StreamGeometry به شیء PathGeometry تبدیل شد تا مسیر serialization این نوع هندسه در آزمون Windows نیز استفاده شود.
   - شکل‌های پیچیده‌تر GeometryGroup، child PathFigure/segment collection، Geometry resource reference و Path.Data مبتنی بر Resource همچنان fail-closed رد می‌شوند.
2. `8a91646c8776bee9067ebe92a7f0521019c75935` — `fix: keep PathGeometry transform separate from Path clip`
   - همان فایل `driver-core/windows-filter/HOSACOFilter.cpp`.
   - Transform مربوط به PathGeometry در ماتریس مختص هندسه نگه داشته می‌شود و فقط روی Path.Data اعمال می‌شود؛ Path.Clip از ماتریس Path/Canvas استفاده می‌کند و Transform هندسه به اشتباه به Clip منتقل نمی‌شود.

### اعتبارسنجی CI تا زمان این ثبت

- Run #261، شناسه `46903401014`، SHA `18f2ce0ae71b67d8096832e0ea814b52ba809e84`: [Run #261](https://github.com/ehsanahangar/hosaco/actions/runs/46903401014) — **IN PROGRESS**.
  - Job هسته و تست‌های Windows x64: **PASS**؛ Build و CTest موفق.
  - در Job درایور: Restore WDK/SDK، Build/Sign فیلتر، Build ابزار WPF/XPS، ساخت بستهٔ V3، GPDCheck و ساخت Setup اصلی و PathClip تا زمان این ثبت **PASS**.
  - گام 18، Smoke ثبت Driver و ایجاد Queue، در حال اجرا است؛ آزمون چاپ PDL هنوز **PENDING**.
- Run #262، شناسه `46903798967`، SHA نهایی `8a91646c8776bee9067ebe92a7f0521019c75935`: [Run #262](https://github.com/ehsanahangar/hosaco/actions/runs/46903798967) — **IN PROGRESS**.
  - Job هسته و تست‌ها: **PASS**.
  - Job درایور هنگام این ثبت در مرحلهٔ Restore WDK/SDK است؛ نتیجهٔ Build، صف، Pipeline و PDL هنوز **PENDING**.
- Run #262 اجرای مبنای نهایی این تغییر است، چون شامل جداسازی صحیح Transform هندسه از Clip هم هست. Run #261 فقط شواهد میانی برای Commit قبلی محسوب می‌شود.
- نکتهٔ تست: تغییر ورودی WPF به شیء PathGeometry به‌تنهایی تضمین نمی‌کند serializer حتماً markup verbose `Path.Data/PathGeometry Figures` را تولید کرده باشد. تا زمان اثبات markup واقعی یا تست fixture قطعی، عبور Smoke را اثبات قطعی ورود به شاخهٔ Property Element اعلام نکن؛ نتیجهٔ فعلی برای این شاخه **PENDING DIRECT-FIXTURE VERIFICATION** است.

### تصمیم و گام اجرایی بعدی

1. Run #262 را تا پایان بررسی کن و نتیجهٔ هر دو Job و به‌ویژه گام‌های Register/Queue/FilePort/WPF-XPS PDL را ثبت کن. Run #261 فقط برای تشخیص خطای واسط/Build دنبال شود و در صورت کافی بودن شواهد Run #262، دوباره مبنای کار قرار نگیرد.
2. تست قطعی برای markup verbose اضافه شود: باید ورودی ثابت و کنترل‌شده‌ای با `Path.Data`، یک `PathGeometry Figures` و در صورت نیاز Matrix Transform به Filter Pipeline داده شود و خروجی HP-GL غیرخالی را اثبات کند. صرف ساخت شیء PathGeometry در WPF کافی نیست مگر markup serializeشده بررسی شود.
3. پس از تأیید آن، مرحلهٔ بعد گسترش تدریجی همان parser به child `PathFigure` و segmentهای استاندارد است؛ هر segment با تست هندسی مشخص اضافه شود.
4. سپس XPS Glyphs/Text، resourceها و تصمیم صریح دربارهٔ raster/brush بررسی شوند. سند چندصفحه‌ای تا وقتی page advance/مبدأ هر صفحه در پروتکل HC-630 روشن و آزموده نشده، fail-closed باقی بماند.
5. نصب مجدد روی رایانهٔ کاربر، دست‌کاری صف‌ها/Portها، استفاده از COM8 و تست حرکتی در این مسیر انجام نشود.

### وضعیت پذیرش

- تولید PDL واقعی گزارش‌شده از HYCAD: شواهد ثبت‌شده در بخش قبل، صرفاً آزمون یکی از clientهاست و وابستگی محصول ایجاد نمی‌کند.
- پذیرش LibreCAD پس از Commitهای #261/#262: **NOT RUN / NOT VERIFIED**.
- پشتیبانی Path.Data Property Element: **CODE COMMITTED; CI AND DIRECT-MARKUP TEST PENDING**.
- درایور نهایی و پشتیبانی عمومی نرم‌افزارهای برداری: **NOT READY / NOT VERIFIED**.

**وضعیت این به‌روزرسانی:** جهت محصول بر اساس تأکید کاربر بازتنظیم و تغییرات Path.Data/PathGeometry مستند شد. این Commit فقط مستندات چک‌پوینت را تغییر می‌دهد؛ Workflow دارای paths-ignore برای این فایل است و CI فنی جدیدی انتظار نمی‌رود.


---

## تثبیت Transform هندسه و ساخت آزمون مستقیم Path.Data — 2026-12-02

### نتیجهٔ نهایی Run #262 برای اصلاح Geometry Transform

- Run **#262**، شناسه `46903798967`، SHA `8a91646c8776bee9067ebe92a7f0521019c75935`: [GitHub Actions Run #262](https://github.com/ehsanahangar/hosaco/actions/runs/46903798967) — **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Job هسته و تست‌های Windows x64: **PASS**.
- Job فیلتر و بسته:
  - Build و Sign فیلتر XPS، CAT: **PASS**.
  - ساخت ابزار WPF/XPS و بستهٔ V3/XPSDrv x64: **PASS**.
  - GPDCheck و ساخت/Verify Setup اصلی و PathClip Test: **PASS**.
  - ثبت Driver و ایجاد صف V3/XPSDrv: **PASS**.
  - آزمون File-Port نصب‌کنندهٔ اصلی و PathClip: **PASS**.
  - GDI PDL: **۷۶ بایت، PASS**؛ WPF/XPS PDL: **۱۳۱۰ بایت، PASS**.
  - GDI اندازهٔ پیش‌فرض و CUSTOMSIZE روی صف اصلی V3: **PASS**.
  - هیچ COM باز نشد و هیچ حرکت پلاتری در CI انجام نشد.
- گزارش تشخیصی کلی `HOSACO queue smoke test: FAIL` همچنان به علت کنترل‌های مستقل V4/Unidrv شکست دارد؛ در همان گزارش مسیر تولیدی V3/XPSDrv و ترکیب WPF/XPS+GDI **PASS** است. نتیجهٔ V3 را نباید با Gateهای تشخیصی V4/Unidrv یکی دانست.
- این Run اصلاح `geometryMatrix` جدا از ماتریس Path/Canvas را روی Build/Pipeline موجود اعتبارسنجی می‌کند؛ هنوز اثبات مستقیم اجرای XML فرم Property Element نیست.

### آزمون مستقیم و قطعی XPS Property Element — کد اضافه‌شده

سه Commit روی شاخه ثبت شده‌اند:

1. `bd543285de092e8a72375811c6b2b54dbbc4b45f` — `test: exercise direct XPS PathGeometry property markup`
   - `driver-core/tests/XpsPipelineSmoke/Program.cs`: حالت مستقل `--pathgeometry-property-smoke` اضافه شد. ابزار یک XPS package واقعی با WPF می‌سازد، FixedPage را در ZIP package بازنویسی می‌کند تا فرم صریح `<Path.Data><PathGeometry Figures="..." FillRule="NonZero" Transform="..."/></Path.Data>` را داشته باشد، markup را دوباره از package می‌خواند و تأیید می‌کند، سپس XPS را با `PrintQueue.AddJob(..., fastCopy:false)` به صف می‌فرستد.
   - آزمون شامل Path.RenderTransform، Path.Clip مستطیلی و Geometry.Transform مستقل است؛ هدف این است که فیلتر شکل property-element واقعی را دریافت کند و در انتهای File Port خروجی PDL تولید شود.
   - `.github/workflows/build-windows.yml`: آزمون مستقیم به گام File-Port نصب‌کنندهٔ اصلی V3 اضافه شد. XPS fixture و PDL آن در مسیر Artifact شواهد `HOSACO-Installer-FilePort-PrintCapture` کپی می‌شوند.
2. `02a8910547934e3c370e38b400ab76f43af7e020` — `fix: bind XPS property fixture to queue file port`
   - همان دو فایل بالا.
   - ورودی capture به Port واقعی صف وابسته شد؛ Program مقدار `PrintQueue.QueuePort.Name` را با مسیر درخواست‌شده مقایسه می‌کند و در صورت عدم تطابق پیش از چاپ fail می‌شود. Workflow همان File Port queue را برای این job مجدداً استفاده می‌کند.
3. `6ba6ea4c1b0b53af3ffd0e6cf5e87811974ec938` — `fix: use supported XDocument writer overload in XPS fixture`
   - `driver-core/tests/XpsPipelineSmoke/Program.cs`: فراخوانی نامعتبر `XDocument.Save(XmlWriter, SaveOptions)` با `XDocument.Save(XmlWriter)` جایگزین شد؛ تنظیمات عدم تورفتگی توسط XmlWriter حفظ می‌شود.

### CI آزمون مستقیم — وضعیت واقعی

- Run **#263**، شناسه `46905067745`، SHA `bd543285de092e8a72375811c6b2b54dbbc4b45f`: [Run #263](https://github.com/ehsanahangar/hosaco/actions/runs/46905067745) — **FAIL** در Job فیلتر/Setup، گام Build ابزار WPF/XPS.
  - علت قطعی کامپایل: `CS1503` در `Program.cs`، انتقال آرگومان `XmlWriter` به overload پشتیبانی‌نشدهٔ `XDocument.Save(XmlWriter, SaveOptions)`.
  - آزمون ثبت Driver، صف، مستقیم Path.Data، و تولید PDL به علت شکست کامپایل **NOT RUN**.
  - Job هسته و CTest در این Run **PASS**.
- Run **#264**، شناسه `46905342159`، SHA `02a8910547934e3c370e38b400ab76f43af7e020`: [Run #264](https://github.com/ehsanahangar/hosaco/actions/runs/46905342159) — همان خطای کامپایل `CS1503`؛ آزمون مستقیم **NOT RUN**. Job هسته **PASS**.
- Run **#265**، شناسه `46905722289`، SHA `6ba6ea4c1b0b53af3ffd0e6cf5e87811974ec938`: [Run #265](https://github.com/ehsanahangar/hosaco/actions/runs/46905722289) — **IN PROGRESS** در زمان این ثبت. Job هسته/CTest **PASS**؛ Job درایور هنوز در Restore وابستگی‌های WDK/SDK است. نتیجهٔ کامپایل جدید، XPS validation، File-Port printing و PDL **PENDING**.
- بنابراین پشتیبانی مستقیم Property Element در این لحظه **CODE COMMITTED; DIRECT XPS TEST PENDING** است؛ PASS اعلام نمی‌شود تا یک FixedPage با markup تأییدشده وارد فیلتر شود و PDL غیرخالی تولید کند.

### نقطهٔ ادامه و اولویت‌ها

1. فقط Run #265 را تا پایان دنبال کن؛ Runهای #263/#264 شکست‌های ثبت‌شدهٔ نسخه‌های قبل‌اند و نباید بی‌دلیل تکرار شوند.
2. اگر #265 در کامپایل شکست خورد، همان خط/علت را اصلاح کن. اگر XPS validation یا AddJob شکست خورد، XPS package و markup ذخیره‌شده را بررسی کن. اگر Job پردازش شد ولی PDL صفر/نامعتبر بود، Trace فیلتر و همان FixedPage را بررسی کن.
3. پس از PASS مستقیم Property Element، مرحلهٔ توسعهٔ بعدی پشتیبانی محدود و fail-closed از childهای `PathFigure` و segmentهای استاندارد (Line/PolyLine/Bezier/PolyBezier/Quadratic/PolyQuadratic/Arc) در `driver-core/windows-filter/HOSACOFilter.cpp` و helperهای هندسه است؛ برای هر نوع segment تست مشخص اضافه شود.
4. بعد از هندسهٔ برداری، Glyphs/Text، resource references و محتوای تصویری به‌صورت جداگانه بررسی شوند. سند چندصفحه‌ای تا وقتی رفتار صفحه/مبدأ و page advance در HC-630 ثابت نشده، fail-closed بماند.
5. هیچ مقایسهٔ تکراری LibreCAD/HYCAD، نصب روی PC کاربر، تغییر صف/Port یا تست COM8 لازم نیست. این برنامه‌ها فقط clientهای پذیرش در انتهای توسعه‌اند؛ درایور باید به‌طور مستقل از همهٔ آن‌ها کار کند.

**وضعیت این به‌روزرسانی:** Run #262 و اصلاح Transform در مسیر اصلی V3 تأیید شدند؛ آزمون مستقیم XML Property Element اضافه شد ولی دو CI اولیه به دلیل خطای build fixture به آن مرحله نرسیدند. اصلاح کامپایل در Commit `6ba6ea4` ثبت و Run #265 برای اعتبارسنجی آن فعال است.


---

## تشخیص و اصلاح ساختار XPS fixture برای PathGeometry Figures — 2026-12-02

### نتیجهٔ قطعی Run #265

- Run **#265**، شناسه `46905722289`، SHA `6ba6ea4c1b0b53af3ffd0e6cf5e87811974ec938`: [Run #265](https://github.com/ehsanahangar/hosaco/actions/runs/46905722289) — **FAIL** در مرحلهٔ Exercise standalone installer/File-Port؛ Job هسته و CTest **PASS**.
- Build/Sign فیلتر، Build ابزار WPF/XPS، ساخت بستهٔ V3، GPDCheck، Setup اصلی و PathClip، ثبت Driver و ایجاد صف **PASS** بودند.
- آزمون مستقیم fixture توانست فایل XPS را بسازد و FixedPage آن را دوباره بخواند. گزارش در لاگ:
  - `PASS: exact XPS markup verified: <Path.Data><PathGeometry Figures=... FillRule=NonZero Transform=... /></Path.Data>`
  - FixedPage: `Documents/1/Pages/1.fpage`
- **علت شکست پس از آن:** Windows/XPS reader در مرحلهٔ اعتبارسنجی `PrintQueue.AddJob(..., fastCopy:false)` مقدار Figures را رد کرد؛ متن attribute به شکل `F1M0,0C...` بود. نشانگر fill-rule `F1` بدون فاصله به اولین فرمان `M` چسبیده بود و در نتیجه reader آن را به‌عنوان دستور نامعتبر داخل `PathGeometry.Figures` تفسیر کرد.
- Stack و پیام اصلی:
  - `XamlParseException: Failed to create a 'Figures' from the text 'F1M0,0C...'`
  - inner `FormatException: Unexpected token 'F1M0,0C...' encountered at position '0'`
  - شکست پیش از رسیدن FixedPage به فیلتر رخ داد؛ بنابراین فیلتر هنوز در این Run ورودی Property Element را دریافت نکرد.
- طبقه‌بندی: XPS fixture از نظر XML و ZIP بازخوانی می‌شد، اما از نظر XPS object model معتبر نبود. این خطا **خطای ابزار تست/ساخت fixture** است و نه شاهد شکست parser فیلتر.

### اصلاح کد در Commit

- Commit: `ad726e5342f84e06bacfd20f147706661116b79b` — `fix: normalize attached XPS fill rule marker in fixture`
- فایل تغییرکرده: `driver-core/tests/XpsPipelineSmoke/Program.cs`.
- تابع `NormalizeFiguresAndFillRule` اکنون `F1` و `F0` را هم در صورت اتصال مستقیم به Move command (`F1M...` / `F0M...`) از Figures جدا می‌کند و مقدار متناظر را در Attribute مستقل `FillRule` قرار می‌دهد.
- بعد از نرمال‌سازی، fixture کنترل می‌کند که:
  - Figures خالی نباشد؛
  - اولین فرمان آن `M` یا `m` باشد؛
  - هیچ نشانگر `F0/F1` در آغاز Figures باقی نمانده باشد.
- XPS package همچنان پس از rewrite دوباره بازخوانی می‌شود و markup literal بررسی می‌شود؛ سپس فقط پس از XPS validation به صف File-Port می‌رود.

### وضعیت CI پس از اصلاح

- Run **#266**، شناسه `46906837358`، SHA `ad726e5342f84e06bacfd20f147706661116b79b`: [Run #266](https://github.com/ehsanahangar/hosaco/actions/runs/46906837358) — **IN PROGRESS** در زمان این ثبت.
- Job هسته/CTest هنگام ثبت در مرحلهٔ Configure x64 بود؛ Job درایور هنوز شروع نشده بود. نتیجهٔ Build، XPS validation، AddJob، Filter Pipeline و PDL همگی **PENDING**.
- #266 اجرای مبنای بعدی است؛ Runهای #263/#264/#265 نتایج شکست‌خوردهٔ نسخه‌های قدیمی‌تر هستند و نباید بی‌دلیل تکرار شوند.

### گام بعد

1. فقط Run #266 را تا پایان دنبال کن.
2. اگر XPS validation هنوز شکست خورد، پیام دقیق XamlParse/FormatException و FixedPage artifact را بررسی کن.
3. اگر AddJob موفق شد، رسیدن Job به فیلتر و تولید PDL غیرخالی را مستقل تأیید کن. فقط در این صورت پشتیبانی `Path.Data/PathGeometry Figures` را در این مسیر **PASS** اعلام کن.
4. اگر فیلتر Job را دریافت کرد ولی آن را رد کرد، Trace و منطق `PendingPath` در `driver-core/windows-filter/HOSACOFilter.cpp` را اصلاح کن؛ fixture یا ورودی را برای عبور ظاهری دور نزن.
5. نصب رایانهٔ کاربر، آزمون CAD، تغییر صف/Port، COM8 و سخت‌افزار در این مرحله انجام نشود.

**وضعیت این به‌روزرسانی:** علت خطای XPS fixture با شواهد مستقیم CI مشخص و در Commit `ad726e5` اصلاح شد. فقط مستندات این بخش تغییر کرد؛ به‌دلیل `paths-ignore`، برای این Commit مستنداتی انتظار CI جدید وجود ندارد.


---

## پذیرش قطعی Path.Data / PathGeometry Property Element و نتیجهٔ CI #266 — 2026-12-02

### وضعیت نهایی CI

- Run **#266**، شناسه `46906837358`، SHA کد `ad726e5342f84e06bacfd20f147706661116b79b`: [GitHub Actions Run #266](https://github.com/ehsanahangar/hosaco/actions/runs/46906837358) — **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Job هسته و تست‌های Windows x64: **PASS**؛ Build و CTest موفق.
- Job فیلتر و بسته:
  - Restore رسمی WDK/SDK: **PASS**.
  - Build فیلتر XPS، تولید CAT و امضای بسته: **PASS**.
  - Build ابزار WPF/XPS و fixture مستقیم: **PASS**.
  - Build بستهٔ تولیدی V3/XPSDrv x64، Setup مستقل و GPDCheck: **PASS**.
  - ثبت Driver و ایجاد صف آزمایشی V3: **PASS**.
  - آزمون File-Port نصب‌کنندهٔ اصلی و بستهٔ ایزولهٔ PathClip: **PASS**.
  - Upload نصب‌کنندهٔ اصلی، بستهٔ Native Driver و PathClip Test: **PASS**.
- خطاهای قبلی #263/#264 (کامپایل overload اشتباه XDocument.Save) و #265 (چسبیدن F1 به Move command در Figures) رفع شده‌اند. این Run همان fixture اصلاح‌شده را از XPS validation تا Filter/PDL عبور داد.

### شواهد مستقیم Property Element

Artifact شواهد: `HOSACO-HC630-Driver-x64-Test`، شناسه `15618913552`، حجم `2,182,612` بایت، در زمان ثبت منقضی نشده بود.

محتویات کلیدی:
- `HOSACO-Installer-FilePort-PrintCapture/XPS-PathGeometry-Property.fixture.xps`: 2,004 بایت، SHA256:
  `387e3a0ee95df39e36c388c427b9e197c3343dc9d18f2e445dbc979d95786582`.
- FixedPage واقعی داخل fixture شامل ساختار صریح:
  `<Path.Data><PathGeometry Figures="..." FillRule="NonZero" Transform="1,0,0,1,1,2" /></Path.Data>`.
- همان Path دارای `RenderTransform` و Clip مستطیلی است؛ Geometry.Transform جداگانه نیز وجود دارد.
- `XPS-PathGeometry-Property.pdl`: **1,283 بایت**، SHA256:
  `44ae447443813fefa817857e81b12a3119dfeff86f972ee77f0ae0a14ae39bb8`.
- PDL با `;IN;` شروع و با `;PU0,0;!PG;` تمام می‌شود؛ فرمان‌های قلم و مختصات برداری واقعی دارد.
- PDL معمول WPF/XPS همان Run نیز 1,310 بایت است؛ GDI PDL برابر 76 بایت.
- این شواهد از فایل‌های داخل Artifact دریافت و محتوای FixedPage و PDL مستقلاً بررسی شد؛ صرفاً به پیام PASS ابزار اکتفا نشده است.

### نتیجه و محدودهٔ ادعا

- **PASS:** شکل صریح XPS `Path.Data/PathGeometry Figures` با FillRule و Geometry.Transform مستقل، از Windows XPS Print Pipeline عبور می‌کند، به Filter می‌رسد و PDL غیرخالی HP-GL تولید می‌کند.
- **PASS:** ترکیب این هندسه با Path.RenderTransform و rectangular Path.Clip در fixture مستقیم.
- **NOT YET SUPPORTED:** child elementهای `PathFigure` و segment collectionهای verbose، منابع/Resource references، Glyphs/Text، تصاویر/Brushها و چندصفحه‌ای.
- **NOT RUN:** نصب/تست جدید روی رایانهٔ کاربر و پذیرش LibreCAD پس از این اصلاح. نیازی به نصب مجدد بسته برای ادامهٔ توسعهٔ کد نیست.
- هیچ تغییری روی صف‌های رایانهٔ کاربر، COM8/COM9 یا سخت‌افزار انجام نشده است.

### گام بعدی توسعه — بدون بازگشت به مقایسهٔ CADها

هدف بعدی گسترش parser خود درایور در `driver-core/windows-filter/HOSACOFilter.cpp` از `PathGeometry Figures` به childهای استاندارد `PathFigure` و segmentهای برداری XPS است. قبل از پیاده‌سازی:
1. قرارداد و محدودیت‌های parser فعلی `driver-core/src/XpsGeometry.cpp` و `Figure/Point` را بررسی کن.
2. در Filter XML reader، state machine محدود و fail-closed برای یک `PathGeometry` با `PathFigure StartPoint` و segmentهای شناخته‌شده طراحی کن.
3. مرحله‌ای پشتیبانی `LineSegment`، `PolyLineSegment`، `BezierSegment`، `PolyBezierSegment`، `QuadraticBezierSegment` و `PolyQuadraticBezierSegment` را اضافه کن؛ ArcSegment فقط پس از تعریف تبدیل هندسی و تست مستقل.
4. IsClosed/IsFilled و fill rule را صریح مدیریت کن؛ ورودی ناشناخته، segment ناقص، عدد نامعتبر، تعداد نقطهٔ نامعتبر و resource reference باید رد شوند و هرگز به هندسهٔ ظاهراً موفق تبدیل نشوند.
5. برای هر segment تست واحد هندسی و یک XPS fixture pipeline اضافه کن؛ سپس CI را اجرا کن و عبور واقعی Filter/PDL را تأیید کن.
6. تنها پس از پوشش segmentهای خطی و Bézier، سراغ Glyphs/Text، resources و image/brush برو. مقایسهٔ تکراری LibreCAD/HYCAD و تست سخت‌افزار در این مرحله انجام نشود.

**وضعیت این به‌روزرسانی:** #266 موفق و Path.Data Property Element به‌صورت مستقیم تأیید شد. این Commit فقط چک‌پوینت را به‌روز می‌کند؛ CI فنی جدید برای مستندات انتظار نمی‌رود.


---

## آغاز پشتیبانی child PathFigure و segmentهای استاندارد XPS — 2026-12-02

### تغییر فیلتر

- Commit کد: `596afacd9b215faaee8a572b362e70c96f1877ef` — `feat: parse explicit XPS PathFigure segment collections`.
- فایل: `driver-core/windows-filter/HOSACOFilter.cpp`.
- به‌جای رد فوری تمام childهای PathGeometry، parser اکنون subset صریح و محدود زیر را به مسیر هندسی داخلی تبدیل می‌کند:
  - `PathGeometry.Figures` و `PathFigure` با `StartPoint`.
  - `PathFigure.Segments`.
  - `LineSegment` و `PolyLineSegment` به فرمان L.
  - `BezierSegment` و `PolyBezierSegment` به فرمان C.
  - `QuadraticBezierSegment` و `PolyQuadraticBezierSegment` به فرمان Q.
  - `ArcSegment` به فرمان A با خواندن Size، RotationAngle، IsLargeArc، SweepDirection و Point.
  - `IsClosed` به فرمان Z تبدیل می‌شود؛ Booleanهای IsClosed/IsFilled اعتبارسنجی می‌شوند. IsFilled روی centerline ارسالی به پلاتر اثری ندارد و برای همین فقط صحت مقدار آن بررسی می‌شود.
- عددها و تعداد مختصات در parser هندسی موجود اعتبارسنجی می‌شوند؛ segment ناشناخته، attribute مفقود/دارای resource reference، شکل ناقص، collection اشتباه یا PathFigure بدون segment fail-closed رد می‌شود.
- محدودیت اندازهٔ markup/geometry و سقف تعداد نقطه/شکل موجود حفظ شده است.
- هنوز ادعای پشتیبانی کامل همهٔ اشکال XPS مطرح نیست؛ resourceها و segmentهای ناشناخته همچنان رد می‌شوند.

### CI مربوط به Build اولیه

- Run **#267**، شناسه `46910638096`، SHA `596afacd9b215faaee8a572b362e70c96f1877ef`: [Run #267](https://github.com/ehsanahangar/hosaco/actions/runs/46910638096).
- Job هسته و CTest: **PASS**.
- Job فیلتر: Restore WDK/SDK، Build و Sign فیلتر، Build ابزار WPF/XPS و ساخت بسته‌های V3/V4 تا گام 17 **PASS**.
- در زمان ثبت، گام 18 (ثبت Driver و ایجاد صف آزمایشی) هنوز `in_progress` بود؛ File-Port/PDL این Run **PENDING**. این Run قبل از اضافه‌شدن fixture جدید PathFigure ایجاد شده است؛ بنابراین فقط Build/کامپایل تغییر فیلتر را بررسی می‌کند.

### آزمون Pipeline مستقیم برای PathFigure

- Commit آزمون: `5c9228de5e8ac08b4731d71520ce1738bceb4dab` — `test: exercise XPS PathFigure segment collections in filter pipeline`.
- فایل‌ها:
  - `driver-core/tests/XpsPipelineSmoke/Program.cs`: حالت `--pathfigure-segments-smoke` اضافه شد. XPS package واقعی ایجاد و FixedPage آن به ساختار صریح `Path.Data/PathGeometry/PathGeometry.Figures/PathFigure/PathFigure.Segments` بازنویسی می‌شود؛ fixture قبل از AddJob از داخل ZIP دوباره خوانده و نام و ترتیب segmentها بررسی می‌شود.
  - `.github/workflows/build-windows.yml`: fixture به همان صف تولیدی V3 و Local File Port CI ارسال می‌شود؛ PDL و XPS fixture باید غیرخالی و در Artifact ذخیره شوند.
- Fixture عمداً هر هفت نوع segment را در یک مسیر واحد می‌آزماید: Line، PolyLine، Bezier، PolyBezier، QuadraticBezier، PolyQuadraticBezier و Arc؛ به‌علاوه PathFigure بسته و Geometry.Transform.
- Run **#268**، شناسه `46911067553`، SHA `5c9228de5e8ac08b4731d71520ce1738bceb4dab`: [Run #268](https://github.com/ehsanahangar/hosaco/actions/runs/46911067553) — هنگام ثبت **QUEUED** برای Job فیلتر؛ Job هسته/CTest **IN PROGRESS**. آزمون XPS/PDL هنوز **PENDING**.
- این fixture یک آزمون جدید است؛ هنوز هیچ segment child را PASS اعلام نکن.

### گام بعد

1. Run #267 را فقط برای نتیجهٔ Build فیلتر و علت وضعیت طولانی ثبت Queue دنبال کن؛ در صورت پایان، نتیجه‌اش را به‌عنوان Build-only ثبت کن.
2. Run #268 را تا پایان دنبال کن. اول Build C++ و ابزار WPF؛ سپس بررسی کن XPS reader خود Windows این markup را می‌پذیرد، Job به Filter می‌رسد و PDL غیرخالی/معتبر تولید می‌شود.
3. اگر #268 در XML/XPS validation یا AddJob شکست خورد، fixture و schema را اصلاح کن؛ اگر به Filter رسید و parser رد کرد، Trace state machine و نام property/segment واقعی را اصلاح کن.
4. بعد از PASS مستقیم، تست‌های واحد مثبت و منفی برای تعداد مختصات، Booleanها، attributeهای مفقود، resource references و segment ناشناخته اضافه کن. سپس فقط با شواهد، پشتیبانی subset را ثبت کن.
5. ArcSegment فقط پس از بررسی جهت Sweep و چند حالت قوس کوچک/بزرگ، clockwise/counterclockwise و transform در تست مستقل قابل اعلام PASS است؛ fixture فعلی فقط یک حالت Arc را می‌آزماید.
6. هیچ نصب روی رایانهٔ کاربر، دست‌کاری صف/Port موجود، COM8/COM9 یا تست حرکتی انجام نشود.

**وضعیت این به‌روزرسانی:** parser child PathFigure و segmentها به کد اضافه شده و Build فیلتر در #267 از مرحلهٔ کامپایل عبور کرده است؛ پذیرش XPS object model و تولید PDL برای این مسیر هنوز **PENDING DIRECT PIPELINE TEST** است. هدف همچنان درایور مستقل است؛ CADها فقط ابزارهای تولید Job برای پذیرش انتهایی هستند.


### تکمیل وضعیت اجرای Build-only #267 — به‌روزرسانی 2026-12-02

- Run **#267**، شناسه `46910638096`: پس از ثبت موقت وضعیت گام 18، اجرا ادامه یافت و در نهایت **SUCCESS** شد؛ هر دو Job اصلی موفق شدند.
- در این Run، Build/Sign فیلتر، Build ابزار Smoke، بسته‌های V3، ثبت Driver و صف، File-Port چاپ استاندارد و PathClip و Upload Artifactها **PASS** شدند.
- چون #267 از SHA پیش از fixture مستقیم PathFigure ساخته شده بود، موفقیت آن فقط Build و مسیرهای قبلی را تأیید می‌کند؛ پشتیبانی child PathFigure/segmentها با آن **اثبات نمی‌شود**.
- Run **#268**، شناسه `46911067553`، SHA `5c9228de5e8ac08b4731d71520ce1738bceb4dab`: در زمان این اصلاح، Job هسته/CTest **PASS** و Job فیلتر در مرحلهٔ Smoke ثبت Driver/Queue (گام 18) **IN PROGRESS** بود. گام‌های File-Port و PathFigure fixture هنوز **PENDING**.

---

## نتیجهٔ نهایی CI #268 — تأیید مستقیم PathFigure — 2026-12-02

### وضعیت اجرا

- Run **#268**، شناسه `46911067553`، SHA کد/Workflow برابر `5c9228de5e8ac08b4731d71520ce1738bceb4dab`: **SUCCESS**؛ [GitHub Actions Run #268](https://github.com/ehsanahangar/hosaco/actions/runs/46911067553).
- Job هسته و تست‌های Windows x64: **PASS**؛ Build و CTest و بستهٔ آزمون pen تکمیل شدند.
- Job فیلتر و بسته: **PASS**؛ Restore WDK/SDK، Build و Sign فیلتر، Build ابزار WPF/XPS، ساخت بستهٔ V3، ساخت Installer مستقل، آماده‌سازی بستهٔ PathClip، ثبت Driver و ساخت صف، آزمون File-Port نصب‌کننده و PathClip، و Upload Artifactها موفق شدند.
- شرط نهایی Fail در Workflow اجرا نشد (**SKIPPED**) چون مسیر V3/XPSDrv از آزمون چاپ عبور کرد.
- توجه: گزارش تشخیصی گسترده هنوز `HOSACO queue smoke test: FAIL` دارد؛ چند کنترل مستقل V4 و Unidrv و آزمون GDI روی صف تشخیصی HC-630 CUSTOMSIZE همچنان شکست می‌خورند. در مقابل، دروازهٔ چاپ اصلی V3/XPSDrv، شامل WPF/XPS و GDI روی صف Capture و GDI پیش‌فرض و CUSTOMSIZE روی صف اصلی، **PASS** است. نتیجهٔ کلی CI و نتیجهٔ ماتریس تشخیصی را یکی فرض نکن.

### آزمون مستقیم PathFigure و شواهد Artifact

- آزمون از نصب‌کنندهٔ مستقل V3 روی صف آزمایشی File-Port با `PrintProcessor=winprint` و `Datatype=RAW` اجرا شد؛ نام صف CI: `HOSACO HC-630 (LibreCAD File Test)`.
- ابزار WPF/XPS در حالت `--pathfigure-segments-smoke` یک XPS package واقعی ساخت، FixedPage را بازخوانی و ساختار markup را کنترل کرد، سپس سند را به همان صف چاپ فرستاد.
- Fixture: `HOSACO-Installer-FilePort-PrintCapture/XPS-PathFigure-Segments.fixture.xps`، اندازه **2,132 bytes**، SHA256:
  `3fbf96fb214a87dc12c74feeff59f7cfb5e67e5d59a51ed2c920bbb5a143e438`.
- محتوای FixedPage واقعاً شامل تمام segmentهای هدف بود: دو `LineSegment`، یک `PolyLineSegment`، یک `BezierSegment`، یک `PolyBezierSegment`، یک `QuadraticBezierSegment`، یک `PolyQuadraticBezierSegment` و یک `ArcSegment`. همچنین `PathFigure IsClosed=True`، `IsFilled=False` و `Geometry.Transform` در همان fixture وجود دارند.
- خروجی Filter: `XPS-PathFigure-Segments.pdl`، اندازه **706 bytes**، SHA256:
  `3170648267c6510c8bdd456269e6a05ebf67b413d0a408c6c5e3da4e40f1e962`.
- PDL غیرخالی است؛ شامل `;IN;`، `;PA0,0;`، فرمان‌های `PU/PD`، 68 جفت مختصات و خاتمهٔ `;PU0,0;!PG;` است. این مدرک، عبور همین fixture شامل هفت نوع segment از Windows XPS pipeline و فیلتر V3 و تولید خروجی HP-GL را تأیید می‌کند.
- بنابراین برای subset و ترکیب مشخص این fixture، پذیرش childهای `PathGeometry.Figures/PathFigure/Segments` و تبدیل segmentهای نام‌برده **PASS** است. این به معنی پشتیبانی کامل همهٔ حالت‌های Arc، تمام XPS، resourceها یا سندهای چندصفحه‌ای نیست؛ Arc فعلی فقط یک ترکیب Size/Rotation/IsLargeArc/SweepDirection را پوشش می‌دهد.

### اصلاح نکتهٔ گزارش PDL

- Artifact این Run علاوه بر خروجی PathFigure، فایل مستقل `XPS-PathGeometry-Property.pdl` با اندازهٔ **1,283 bytes** و SHA256 برابر
  `44ae447443813fefa817857e81b12a3119dfeff86f972ee77f0ae0a14ae39bb8`
  را نگه داشته است.
- در فایل `standalone-installer-smoke.txt`، خط `Direct property-element PDL bytes: 706` نادرست است: capture مشترک پس از آزمون PathFigure بازنویسی شده و متغیر اندازه در زمان گزارش به فایل 706 بایتی اشاره کرده است. فایل Property Element ذخیره‌شده جداگانه 1,283 بایت است و fixture قبلی در #266 نیز همان اندازه/هش ثبت‌شده را تأیید کرده بود. این فقط اشکال گزارش byte-count است؛ وجود دو PDL مجزا در Artifact و موفقیت هر دو مرحله برقرار است.
- اصلاح لازم در Workflow: اندازهٔ PDL مربوط به Property Element باید پیش از اجرای PathFigure در متغیر مستقل ذخیره شود؛ گزارش باید اندازهٔ PathFigure را نیز با عنوان خودش نشان دهد.

### Artifactها و هش‌ها

- Artifact شواهد/بستهٔ آزمون `HOSACO-HC630-Driver-x64-Test`، شناسه `15620193974`، اندازهٔ **2,199,727 bytes**، SHA256:
  `49c19cef3e7eb51b364af71f82098961c341a1330cfd50d6af4f5accca3f2744`.
- Artifact نصب‌کنندهٔ مستقل `HOSACO-HC630-Setup-Windows-x64`، شناسه `15622726148`، اندازهٔ **67,727,927 bytes**، digest:
  `080501a1815f64c3dd42e80de5b9152a4af18b7430ec79739a6839ec279a664a`.
- Artifact نصب‌کنندهٔ PathClip ایزوله `HOSACO-HC630-PathClip-Test-Setup-Windows-x64`، شناسه `15622456289`، اندازهٔ **67,864,022 bytes**، digest:
  `f0b02831314d9df9b4a35deeb10045c696dfafa70326b947118912db351ef006`.
- نصب‌کنندهٔ مستقل و PathClip در محیط CI هر دو از مسیر File-Port **PASS** شدند. این موضوع به معنی نیاز به نصب مجدد روی رایانهٔ کاربر نیست.

### محدودیت ایمنی و محدودهٔ اثبات

- همهٔ آزمون‌های این Run روی Runner موقت GitHub Actions و پورت NUL یا Local File Port انجام شدند. هیچ COM باز نشد، هیچ فرمانی به HC-630 واقعی ارسال نشد و هیچ حرکت مکانیکی رخ نداد.
- هیچ صف یا Port موجود روی رایانهٔ کاربر دست‌کاری نشد.
- این نتیجه فقط parser subset مشخص PathFigure را تأیید می‌کند؛ توسعهٔ متن/Glyphs، resource references، تصویر/Brush، رفتار چندصفحه‌ای، گسترهٔ کامل هندسه و پذیرش نهایی روی نسخه‌های واقعی Windows همچنان کار باقی‌مانده است.

### ادامهٔ توسعه

1. خطای شمارش PDL در گزارش Workflow اصلاح شود؛ اندازه‌های Property Element و PathFigure مستقل و بدون overwrite ثبت شوند.
2. تست واحد مثبت/منفی برای segmentهای ناقص، تعداد مختصات نامعتبر، Boolean نامعتبر، attribute مفقود، resource reference و segment ناشناخته تکمیل شود.
3. ArcSegment در تست مستقل برای قوس کوچک/بزرگ و دو جهت Sweep و ترکیب Rotation/Transform بررسی شود؛ تا آن زمان ادعا فقط به حالت آزموده‌شده محدود بماند.
4. سپس به‌ترتیب سراغ Glyphs/Text، resourceها و تصویر/Brush برویم؛ چندصفحه‌ای فقط پس از تعیین رفتار page origin و advance.
5. هدف همان درایور مستقل ویندوزی است؛ LibreCAD/HYCAD/Inkcut وابستگی محصول نیستند و مقایسهٔ مجدد آن‌ها در این مرحله انجام نشود.

**وضعیت نهایی این مرحله:** آزمون مستقیم child PathFigure و هفت نوع segment در Pipeline واقعی V3/XPSDrv و File-Port **PASS**؛ CI #268 **SUCCESS**؛ نصب و تست روی رایانهٔ کاربر و سخت‌افزار **NOT RUN**.

---

## اصلاح گزارش اندازهٔ PDL در CI و اجرای اعتبارسنجی #269 — 2026-12-02

### تغییر Workflow

- Commit: `95afacfa65a466ba152429b63842989c626f5cc2` — `fix: report independent XPS capture byte counts`.
- فایل تغییرکرده: `.github/workflows/build-windows.yml`.
- مسئله: آزمون Property Element و آزمون PathFigure از یک Local File Port capture path مشترک استفاده می‌کنند. آزمون دوم فایل capture را بازنویسی می‌کند؛ بنابراین گزارش قبلی که اندازهٔ `$propertyPdl` را در پایان هر دو آزمون می‌خواند، به‌اشتباه اندازهٔ PathFigure را به‌عنوان اندازهٔ Property Element چاپ می‌کرد.
- اصلاح: مقدار `$propertyPdlBytes` بلافاصله پس از اعتبارسنجی و پیش از اجرای PathFigure ذخیره می‌شود؛ گزارش همچنین مقدار مستقل `Direct PathFigure segment PDL bytes` را از capture مربوط به PathFigure ثبت می‌کند.
- اعتبارسنجی ایستا پیش از Commit:
  - جایگاه ذخیرهٔ اندازهٔ Property Element قبل از اجرای `--pathfigure-segments-smoke`: **PASS**.
  - حذف خواندن دیرهنگام اندازهٔ Property Element از capture بازنویسی‌شده: **PASS**.
  - وجود خط گزارش مستقل برای PathFigure: **PASS**.
- منطق فیلتر، parser، INF/GPD، صف و Port تغییر نکرده‌اند.

### اجرای CI

- Run **#269**، شناسهٔ `46920502234`، روی SHA `95afacfa65a466ba152429b63842989c626f5cc2`: [GitHub Actions Run #269](https://github.com/ehsanahangar/hosaco/actions/runs/46920502234).
- هنگام ثبت این بخش، Run #269 برابر **IN_PROGRESS** است؛ نتیجهٔ Build، تست‌های هسته، ثبت صف و آزمون File-Port **PENDING** هستند.
- این Run برای تأیید Workflow اصلاح‌شده است؛ تا پایان CI نباید نتیجهٔ اصلاح گزارش را PASS نهایی اعلام کرد.

### وضعیت شاخه و ادامه

- HEAD زنده هنگام ثبت این بخش، Commit کد/Workflow برابر `95afacfa65a466ba152429b63842989c626f5cc2` بود.
- گام بعد: Run #269 و محتوای تازهٔ `standalone-installer-smoke.txt` را بررسی کن؛ دو اندازه باید مستقل و غیرصفر باشند و با دو PDL مجزای Artifact تطابق داشته باشند.
- پس از تأیید گزارش، تست‌های منفی parser برای ورودی ناقص/نامعتبر و Arc sweep/large-arc در fixture مستقل توسعه یابند. از تکرار آزمون‌های CAD یا نصب روی رایانهٔ کاربر خودداری شود.
- هیچ صف، Port، COM8 یا سخت‌افزار کاربر در این تغییر لمس نشده است.

**وضعیت این به‌روزرسانی:** اشکال محاسبه و گزارش اندازهٔ PDL در کد Workflow اصلاح و Commit شد؛ CI #269 برای تأیید اجرایی **IN_PROGRESS**.

---

## اعتبارسنجی پرچم‌های Arc و تست‌های منفی مسیر — 2026-12-02

### تغییرات کد و تست

- Commit parser: `d3bfeda3e4a55f222b5f2ee45b61ea254ffe6f95` — `fix: validate XPS elliptical arc flags`.
  - فایل: `driver-core/src/XpsGeometry.cpp`.
  - در parser فرمان `A`، مقادیر `large-arc-flag` و `sweep-flag` اکنون فقط در صورت دقیقاً 0 یا 1 بودن پذیرفته می‌شوند؛ مقدارهای 2، -1 و هر عدد نامعتبر با `std::invalid_argument` رد می‌شوند.
  - این اصلاح از تبدیل بی‌صدای مقدارهای نامعتبر به Boolean true جلوگیری می‌کند. مسیر ArcSegment فیلتر همچنان IsLargeArc را با Boolean معتبر XPS و SweepDirection را با دو مقدار شناخته‌شده تبدیل می‌کند.
- Commit تست: `fbbc845a9df352f84f2e1845a5d59a817ffc10db` — `test: cover arc direction and malformed path segments`.
  - فایل: `driver-core/tests/XpsGeometryTests.cpp`.
  - چهار ترکیب Arc (small/large × clockwise/counterclockwise) بررسی می‌شوند؛ آزمون‌ها جهت مسیر، انتخاب قوس بزرگ‌تر، نقاط ابتدا/انتها و اثر RotationAngle را کنترل می‌کنند.
  - ورودی‌های Arc با flag خارج از مجموعهٔ {0,1}، Cubic ناقص و Quadratic ناقص باید با خطای parser رد شوند.
- اعتبارسنجی ایستا: وجود guard در parser و حضور هر دسته assertion در فایل تست **PASS**؛ نتیجهٔ کامپایل/CTest تا پایان CI هنوز **PENDING** است.

### CIهای مربوط

- Run #269، شناسه `46920502234`، SHA `95afacfa65a466ba152429b63842989c626f5cc2`: اصلاح گزارش byte-count؛ هنگام این ثبت **IN_PROGRESS**.
- Run #270، شناسه `46921031314`، SHA `d3bfeda3e4a55f222b5f2ee45b61ea254ffe6f95`: parser Arc flag validation؛ هنگام این ثبت **IN_PROGRESS**.
- Run #271، شناسه `46921038668`، SHA `fbbc845a9df352f84f2e1845a5d59a817ffc10db`: تست‌های Arc و malformed path؛ هنگام این ثبت **IN_PROGRESS**.
- لینک‌ها: [#269](https://github.com/ehsanahangar/hosaco/actions/runs/46920502234)، [#270](https://github.com/ehsanahangar/hosaco/actions/runs/46921031314)، [#271](https://github.com/ehsanahangar/hosaco/actions/runs/46921038668).
- برای نتیجهٔ نهایی، #271 روی HEAD نهایی مبنای تست کد است؛ #269 و #270 فقط برای بررسی مستقل اصلاح Workflow و تغییر parser ثبت می‌شوند. تا اتمام #271، PASS ساخت/CTest برای تغییر اخیر اعلام نشود.

### نتیجهٔ نهایی Run #269 و بررسی مستقل Artifact — 2026-12-02

- Run #269، شناسهٔ `46920502234`، SHA `95afacfa65a466ba152429b63842989c626f5cc2`: **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- مسیر Build/Sign فیلتر، ساخت بستهٔ V3/XPSDrv، ساخت/Verify Setup، ثبت Driver و Queue، نصب Setup اصلی، آزمون File-Port اصلی و PathClip و Upload Artifactها **PASS** شدند.
- گزارش `standalone-installer-smoke.txt` داخل Artifact نشان می‌دهد:
  - `Direct Path.Data/PathGeometry property-element XPS test: PASS`
  - `Direct PathGeometry.Figures/PathFigure segment-collection XPS test: PASS`
  - `Direct property-element PDL bytes: 1283`
  - `Direct PathFigure segment PDL bytes: 706`
  - GDI PDL: 76 bytes؛ WPF/XPS PDL: 1310 bytes
  - Queue: `HOSACO HC-630 (LibreCAD File Test)`؛ Driver: `HOSACO HC-630 XPSDrv V3`؛ Port: Local File Port زیر RUNNER_TEMP؛ PrintProcessor=winprint؛ Datatype=RAW.
- Artifact شواهد `HOSACO-HC630-Driver-x64-Test`: شناسه `15627867018`؛ حجم **2,200,039 bytes**؛ SHA-256:
  `90a8ce98dacb7280c5ec2419b2ae05ccabfb7b3785674cf74328d8a49ae983ab`.
- ZIP Artifact مستقلاً با `ZipFile.testzip()` بررسی شد و سالم بود؛ SHA-256 محاسبه‌شده دقیقاً با digest GitHub برابر است.
- فایل‌های PDL ذخیره‌شده مستقلاً کنترل شدند:
  - `XPS-PathGeometry-Property.pdl`: 1,283 bytes؛ SHA-256 `44ae447443813fefa817857e81b12a3119dfeff86f972ee77f0ae0a14ae39bb8`.
  - `XPS-PathFigure-Segments.pdl`: 706 bytes؛ SHA-256 `3170648267c6510c8bdd456269e6a05ebf67b413d0a408c6c5e3da4e40f1e962`.
- بنابراین اصلاح گزارش byte-count در Workflow **اجرای عملی و Artifact مستقل PASS** شده است. این آزمون CI روی Local File Port بوده و هیچ COM یا Plotter واقعی را لمس نکرده است.

### آخرین وضعیت اجراها پس از ثبت Commitها

- Run #269: کل Run **SUCCESS**؛ هر دو Job اصلی و تمام گام‌های نصب و File-Port اصلی و PathClip **PASS**؛ جزئیات و Artifact در بخش «نتیجهٔ نهایی Run #269» ثبت شده است.
- Run #270: Job هسته و CTest **PASS**؛ Build/Sign فیلتر، ساخت ابزار WPF/XPS، بسته‌های V3 و Setup تا گام 17 **PASS**؛ گام 18، ثبت native driver و ایجاد queue، در آخرین بررسی **IN_PROGRESS**؛ هیچ failure ثبت نشده است.
- Run #271: Job هسته و CTest **PASS**؛ لاگ CTest صریحاً `100% tests passed, 0 tests failed out of 2` را نشان می‌دهد و هر دو `ProtocolTests` و `XpsGeometryTests` PASS هستند. Build/Sign فیلتر، ساخت ابزار WPF/XPS، بسته‌های V3 و Setup تا گام 17 نیز **PASS**؛ گام 18، ثبت native driver و ایجاد queue، در آخرین بررسی **IN_PROGRESS**؛ مراحل File-Port و Artifact هنوز **PENDING**؛ هیچ failure ثبت نشده است.
- این به‌روزرسانی فقط وضعیت واقعی Jobها را ثبت می‌کند؛ CI کلی هیچ‌کدام هنوز در این لحظه به نتیجهٔ نهایی نرسیده است.

### وضعیت شاخه و ایمنی

- HEAD کد هنگام ثبت: `fbbc845a9df352f84f2e1845a5d59a817ffc10db`; دو Commit کد و تست پشت سر هم در تاریخچهٔ شاخه قرار دارند.
- اصلاح جداگانهٔ Workflow برای شمارش PDL در Commit `95afacfa65a466ba152429b63842989c626f5cc2` است و در #269 اعتبارسنجی می‌شود.
- فقط parser و تست‌های هسته تغییر کرده‌اند؛ فیلتر Windows، بسته، INF/GPD، تنظیمات صف و پورت تغییر نکرده‌اند.
- هیچ تغییری روی رایانهٔ کاربر، صف‌ها، پورت‌ها، COM8 یا سخت‌افزار انجام نشده است.

### گام بعد

1. #269، #270 و به‌ویژه #271 را تا پایان بررسی کن؛ در #271 CTest و سپس Build/Sign و Smoke اصلی V3/XPSDrv باید جداگانه PASS باشند.
2. Artifact گزارش #269 را بررسی کن تا اندازهٔ Property Element و PathFigure مستقل و منطبق با فایل‌های شواهد گزارش شوند.
3. اگر تست قوس شکست خورد، مختصات و تعداد نقاط واقعی را از assertion/log استخراج کن؛ expected value را صرفاً برای سبزشدن CI شل نکن.
4. پس از تأیید Arc، به پشتیبانی متن/Glyphs و resourceها برو؛ از مقایسهٔ مجدد CAD و نصب کاربر خودداری کن.

**وضعیت این به‌روزرسانی:** اعتبارسنجی flag قوس و تست‌های مثبت/منفی اضافه و Commit شدند؛ سه اجرای CI برای تأیید نهایی **IN_PROGRESS**.

---

## نتایج نهایی Runهای #270 و #271 — اعتبارسنجی Arc و تست‌های منفی — 2026-12-02

### نتیجهٔ قطعی CI

- Run **#270**، شناسهٔ `46921031314`، SHA `d3bfeda3e4a55f222b5f2ee45b61ea254ffe6f95`: **SUCCESS**؛ [GitHub Actions #270](https://github.com/ehsanahangar/hosaco/actions/runs/46921031314).
  - تست‌های هسته/CTest: **PASS**.
  - کامپایل و امضای XPS Filter، ساخت ابزار WPF/XPS، بستهٔ V3/XPSDrv، GPDCheck و Setup: **PASS**.
  - ثبت Driver/Queue، نصب Setup اصلی و PathClip و آزمون‌های File-Port: **PASS**.
  - این Run تغییر parser برای اعتبارسنجی flagهای Arc را Build و در Pipeline بسته‌بندی کرد؛ مجموعهٔ تست‌های تکمیلی در Run #271 اضافه شد.
- Run **#271**، شناسهٔ `46921038668`، SHA نهایی کد/تست `fbbc845a9df352f84f2e1845a5d59a817ffc10db`: **SUCCESS**؛ [GitHub Actions #271](https://github.com/ehsanahangar/hosaco/actions/runs/46921038668).
  - Job هسته: Build موفق؛ `ProtocolTests` و `XpsGeometryTests` هر دو **PASS**؛ گزارش CTest: `100% tests passed, 0 tests failed out of 2`.
  - Job فیلتر: Restore WDK/SDK، Build/Sign فیلتر، Build ابزار WPF/XPS، بستهٔ V3/XPSDrv، GPDCheck، ساخت/Verify Setup و بستهٔ PathClip: **PASS**.
  - ثبت Native Driver و ایجاد صف: **PASS**.
  - نصب Setup اصلی و چاپ GDI/WPF/XPS به Local File Port: **PASS**.
  - نصب Setup ایزولهٔ PathClip و چاپ GDI/WPF/XPS به Local File Port: **PASS**.
  - Upload Artifactهای Setup، PathClip و Driver: **PASS**.
  - هیچ COM یا سخت‌افزار واقعی استفاده نشد.
- Run #269 نیز طبق بخش قبلی **SUCCESS** است و اصلاح اندازه‌های مستقل PDL را تأیید کرده است.

### تأیید مستقل Artifact مربوط به #271

- Artifact: `HOSACO-HC630-Driver-x64-Test`، شناسهٔ `15628810809`، حجم **2,201,437 bytes**.
- SHA-256 محاسبه‌شده از ZIP دانلودشده:
  `eb8ec050f1cdcbf9e3e4384c126349918a7c9f2ce13511f1f449288924b925c4`
  که با digest اعلام‌شدهٔ GitHub برابر است. `ZipFile.testzip()`: بدون خطا.
- گزارش `standalone-installer-smoke.txt` داخل Artifact:
  - Path.Data/PathGeometry Property Element: **PASS**.
  - PathGeometry.Figures/PathFigure/Segments: **PASS**.
  - Property Element PDL: **1,283 bytes**.
  - PathFigure PDL: **706 bytes**.
  - GDI PDL: **76 bytes**؛ WPF/XPS PDL: **1,310 bytes**.
  - صف CI: `HOSACO HC-630 (LibreCAD File Test)`؛ Driver: `HOSACO HC-630 XPSDrv V3`؛ Local File Port زیر RUNNER_TEMP؛ PrintProcessor=winprint؛ Datatype=RAW.
- PDLها از ZIP استخراج و مستقل هش شدند:
  - `XPS-PathGeometry-Property.pdl`: SHA256 `44ae447443813fefa817857e81b12a3119dfeff86f972ee77f0ae0a14ae39bb8`.
  - `XPS-PathFigure-Segments.pdl`: SHA256 `3170648267c6510c8bdd456269e6a05ebf67b413d0a408c6c5e3da4e40f1e962`.
  - هر دو PDL با `;IN;` شروع و با `;PU0,0;!PG;` خاتمه می‌یابند.

### هشدار دربارهٔ گزارش Smoke تشخیصی

- در هر دو Run #270/#271، متن تشخیصی گسترده همچنان `HOSACO queue smoke test: FAIL` ثبت کرده است.
- کنترل GDI روی صف Generic/Text Only: **PASS**؛ کنترل GDI روی صف HC-630 CUSTOMSIZE/Unidrv: **FAIL**؛ مسیر WPF/XPS صف V3: **PASS**؛ مسیر ترکیبی تولیدی V3/XPSDrv شامل Capture GDI و WPF/XPS و GDI پیش‌فرض و CUSTOMSIZE روی صف اصلی: **PASS**.
- GitHub Actions کلی SUCCESS است، چون Workflow مسیر چاپ اصلی V3/XPSDrv را معیار نهایی قابل قبول قرار داده است؛ این SUCCESS به معنی PASS شدن تمام کنترل‌های Unidrv/V4 نیست. شکست کنترل تشخیصی Unidrv همچنان جداگانه باز است و نباید به مسیر اصلی V3 نسبت داده شود.

### نتیجهٔ فنی تست‌های Arc

- Guard parser در `driver-core/src/XpsGeometry.cpp` فقط flagهای دقیقاً 0 یا 1 را به‌عنوان ورودی معتبر Arc می‌پذیرد.
- تست‌های `driver-core/tests/XpsGeometryTests.cpp` در Run #271 چهار حالت small/large و clockwise/counterclockwise، جهت قوس، انتخاب قوس بزرگ‌تر، حفظ نقاط ابتدا/انتها، اثر RotationAngle، flag نامعتبر و دستورهای Cubic/Quadratic ناقص را بررسی کردند.
- کل CTest در #271 موفق بود؛ بنابراین این موارد در parser هندسهٔ مشترک **PASS** هستند. آزمون مستقل XPS Filter XML برای همهٔ ترکیب‌های ArcSegment هنوز جداگانه لازم است؛ fixture قبلی Pipeline تنها یک نمونهٔ Arc را پوشش می‌دهد.

### نقطهٔ ادامه

1. گام توسعهٔ بعدی قابلیت‌های مستقل XPS، شروع با `Glyphs/Text` و سپس resource references است؛ هرکدام به‌صورت subset محدود، fail-closed و با fixture مستقیم XPS/PDL اضافه شوند.
2. پیش از پیاده‌سازی متن، قرارداد مختصات Glyphs (OriginX/OriginY، FontRenderingEmSize، Indices، UnicodeString و FontUri) و تبدیل به مسیر/خطوطی که HC-630 می‌فهمد بررسی شود؛ نباید متن به خروجی ناقص یا بی‌صدا حذف شود.
3. PathFigure Segment parser و Arc flag validation در کد فعلی Build/CTest و Pipeline استاندارد را گذرانده‌اند. حالت‌های مختلف Arc در Pipeline XPS و تست‌های منفی XML مربوط به attribute/resource/segment ناشناخته هنوز باید به‌صورت مستقل پوشش داده شوند.
4. مسیر واقعی LibreCAD که پیش‌تر به علت Path.Clip شکست داشت، فقط پس از ادامهٔ توسعه و در صورت نیاز یک آزمون کنترل‌شدهٔ فایل‌محور بررسی شود؛ از مقایسهٔ تکراری CADها و نصب مجدد غیرضروری اجتناب شود.
5. هیچ Queue، Port، COM8 یا سخت‌افزار کاربر تغییر یا لمس نشده است.

**وضعیت این مرحله:** Runهای #270 و #271 هر دو **SUCCESS**؛ parser Arc flag و تست‌های واحد مثبت/منفی **PASS**؛ بسته و چاپ آزمایشی V3/XPSDrv در CI **PASS**؛ کنترل تشخیصی Unidrv همچنان **FAIL**؛ پذیرش نهایی LibreCAD و تست فیزیکی **NOT VERIFIED / NOT RUN**.


---

## بررسی فنی پشتیبانی XPS Glyphs/Text — 2026-12-03

### تطبیق وضعیت زنده پیش از ادامه

- شاخهٔ فعال: `hc630-standalone-driver-v1`.
- HEAD زنده در GitHub: `760d69f29c297f5015bf850839cebd5a9c7461fb`؛ با HEAD ثبت‌شده در نوبت قبل برابر است.
- Blob فعلی این چک‌پوینت پیش از این ثبت: `c9349e1316119dc66c8d717129b7487a5c93aa3b`.
- آخرین اجرای Workflow، Run #271 با شناسهٔ `46921038668` روی commit تست `fbbc845a9df352f84f2e1845a5d59a817ffc10db`: **SUCCESS**؛ هر دو Job و تمام مراحل اصلی Build/Sign، CTest، ثبت صف V3، چاپ به Local File Port و Artifact **PASS** هستند.
- آخرین Runهای فهرست‌شده #271، #270 و #269 هستند؛ Run جدیدتری پس از ثبت HEAD مستنداتی #271 وجود ندارد.
- CI روی HEAD مستنداتی `760d69f2` به علت تغییر صرفاً مستندات اجرا نشده است؛ نتیجهٔ #271 مربوط به commit کد/تست والد است، نه به‌معنی اجرای CI روی commit مستندات.

### یافته‌های مستقیم از کد فعلی

- در `driver-core/windows-filter/HOSACOFilter.cpp`، تابع `RenderFixedPage` عناصر `Glyphs` را همراه Image/Brush در شاخهٔ Unsupported می‌گیرد و با `ERROR_NOT_SUPPORTED` متوقف می‌کند؛ متن فعلاً پشتیبانی نمی‌شود و حذف بی‌صدای متن رخ نمی‌دهد.
- فیلتر در حال حاضر XML صفحه را از `IFixedPage::GetStream` می‌خواند و فقط هندسهٔ Path را به `hosaco::xps::Figure` تبدیل می‌کند.
- API رسمی Pipeline مسیر مستقیم دریافت Resource را فراهم می‌کند: پس از خواندن مقدار `FontUri` از markup، `IFixedPage::GetPagePart(uri, IUnknown**)` فونت وابسته به همان صفحه را می‌دهد؛ خروجی باید با `QueryInterface` به `IPartBase` تبدیل و سپس `IPartBase::GetStream(IPrintReadStream**)` خوانده شود. بنابراین نیازی به استخراج دستی ZIP، نصب فونت یا جست‌وجوی فونت در Windows Fonts نیست.
- XPS Font obfuscation باید پشتیبانی شود: نام استاندارد part شامل GUID است و فقط ۳۲ بایت نخست محتوای فونت با کلید ۱۶‌بایتی برگرفته از GUID XOR می‌شود. این de-obfuscation باید در حافظه و فقط در طول پردازش Job انجام شود؛ فایل موقتِ حاوی فونت رمزگشایی‌شده ساخته نشود.
- DirectWrite در Windows 7 و بالاتر موجود است و `IDWriteFontFace::GetGlyphRunOutline` می‌تواند outline برداری glyphهای مشخص را به یک Geometry Sink تحویل دهد. API در `dwrite.h` و `Dwrite.lib` تعریف شده است؛ این راه، تبدیل متن به مسیر برداری را ممکن می‌کند، بی‌آنکه به نصب فونت یا runtime نرم‌افزار طراحی وابسته باشیم.
- `Glyphs.Indices` فقط رشتهٔ سادهٔ کاراکترها نیست: syntax آن می‌تواند glyph index، cluster mapping، advance width و u/v offset داشته باشد. Advance و offset در واحد hundredths of em تعریف می‌شوند. پشتیبانی ناقص این فیلدها می‌تواند فاصله‌گذاری یا ترکیب حروف را خراب کند؛ پس مورد نامعتبر/خارج از subset باید fail-closed بماند.

### تصمیم معماری برای شروع Glyphs

1. Font resource فقط از `IFixedPage::GetPagePart` و `IPartBase::GetStream` گرفته شود؛ هیچ font نصب‌شدهٔ سیستم fallback خاموش نباشد.
2. فونت در حافظه خوانده شود، اندازه/نوع/حداکثر بایت آن کنترل شود و obfuscation استاندارد XPS در حافظه برداشته شود.
3. از DirectWrite با custom in-memory font-file loader/stream استفاده شود تا فونت موقتاً نصب یا روی دیسک نوشته نشود. در صورت ناممکن‌بودن بارگذاری معتبر فونت، Job با خطای روشن رد شود.
4. Glyph outlineها با `GetGlyphRunOutline` به contourهای برداری تبدیل، منحنی‌ها با tolerance و point budget محدود flatten، سپس Origin، advance/offset و ماتریس Canvas به آن‌ها اعمال شوند. Clip فقط در subset مستندشدهٔ فعلی پذیرفته شود؛ Clip/Opacity/Brushهای پشتیبانی‌نشده نباید نادیده گرفته شوند.
5. مرحلهٔ اول عمداً subset محدود و صریح داشته باشد: فونت‌های embedded قابل‌خواندن، متن افقی LTR، بدون sideways/bidi و style simulation، نگاشت‌های one-to-one و فیلدهای Indices قابل‌اعتبارسنجی. Clusterهای چندبه‌چند، فونت/فرمت ناشناخته، URI نامعتبر و syntax خارج از subset تا زمان پیاده‌سازی کامل با خطای مشخص رد شوند. این مرحله ادعای پشتیبانی کامل متن فارسی/عربی یا shaping پیچیده ندارد.
6. توسعهٔ بعدی باید cluster mapping، RTL، sideways و style simulation را با قواعد XPS جداگانه اضافه کند؛ تا آن زمان نباید متن پیچیده را به خروجی ظاهراً موفق ولی غلط تبدیل کرد.

### برنامهٔ اعتبارسنجی مستقیم

- تست واحد برای تجزیهٔ GUID و de-obfuscation، شامل ورودی کوتاه‌تر از ۳۲ بایت، نام فونت با GUID نامعتبر و بایت‌های آزمون شناخته‌شده.
- Fixture مستقیم XPS که FixedPage آن یک `Glyphs` با فونت embedded واقعی دارد؛ خروجی باید از مسیر V3 Filter و Local File Port گرفته شود.
- Fixture مثبت برای نگاشت one-to-one، advance و offset؛ Fixtureهای منفی برای FontUri گم‌شده/ناشناخته، فونت مخدوش، Indices ناقص/نامعتبر، cluster خارج از subset و effectهای بصری پشتیبانی‌نشده.
- بررسی PDL برای وجود contourهای غیرصفر، بسته‌شدن contourهای glyph و قرارگیری نسبت به Origin؛ مقایسهٔ صرفاً byte-count معیار صحت متن نیست.
- هیچ نصب یا آزمونی روی رایانهٔ کاربر، صف موجود، Port موجود، COM8 یا سخت‌افزار HC-630 در این مرحله انجام نشود.

### منابع فنی بررسی‌شده

- XPS specification — بخش Glyphs و Indices: https://www.ecma-international.org/wp-content/uploads/XPS-Standard.pdf
- XPS font part obfuscation rules: همان سند، بخش Font Parts / embedded font obfuscation.
- `IFixedPage::GetPagePart`: https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/filterpipeline/nf-filterpipeline-ifixedpage-getpagepart
- `IPartBase::GetStream`: https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/filterpipeline/nf-filterpipeline-ipartbase-getstream
- `IDWriteFontFace::GetGlyphRunOutline`: https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontface-getglyphrunoutline
- `IXpsOMFontResource` resource model: https://learn.microsoft.com/en-us/windows/win32/api/xpsobjectmodel/nn-xpsobjectmodel-ixpsomfontresource

**وضعیت این مرحله:** تطبیق زنده مخزن و CI انجام شد؛ مسیر Resource و چارچوب فنی Glyphs مستند شد. هنوز هیچ کد Glyphs یا Font Loader پیاده‌سازی/Build نشده است. گام کدنویسی بعدی: پیاده‌سازی و تست مستقل XPS font URI parser/de-obfuscation و سپس custom in-memory DirectWrite font loader؛ بعد از آن اتصال به FixedPage و fixture مستقیم.


---

## پیاده‌سازی اولیهٔ XPS FontUri و de-obfuscation — 2026-12-03

### Commit کد

- Commit: `63d7b6729407631b5185278559975b1b1afab682`
- پیام: `feat: add XPS embedded font URI and de-obfuscation helpers`
- والد: `f8c9592dff97965d1b504d5525235f9a275bdfea`
- فایل‌های تغییرکرده:
  - افزوده شد: `driver-core/src/XpsFontResources.hpp`
  - افزوده شد: `driver-core/src/XpsFontResources.cpp`
  - تغییر: `driver-core/CMakeLists.txt` برای build کردن helper در کتابخانهٔ مشترک
  - تغییر: `driver-core/windows-filter/HOSACOFilter.vcxproj` برای build شدن همان helper در native XPS filter
  - تغییر: `driver-core/tests/XpsGeometryTests.cpp` برای تست‌های مستقل helper

### محدودهٔ پیاده‌سازی

- `parseXpsFontPartReference` مقدار FontUri را با سقف طول 4096 کاراکتر اعتبارسنجی می‌کند، fragment عددی TTC را جدا و overflow را رد می‌کند؛ URI مربوط به Part برای درخواست منبع باقی می‌ماند.
- `getXpsFontObfuscationKey` نام آخرین segment را در قالب GUID با dash-position و hex معتبر تجزیه می‌کند و 16 بایت را دقیقاً در ترتیب XOR مقرر ECMA-388 برمی‌گرداند. پسوند فقط syntax نام part است؛ تصمیم obfuscation نباید از پسوند گرفته شود.
- `deobfuscateXpsFontData` فقط 32 بایت اول را با همان کلید 16‌بایتی XOR می‌کند؛ ورودی کوتاه‌تر از 32 بایت را بدون هیچ تغییر رد می‌کند.
- این helper به‌تنهایی فونت را بارگذاری یا رسم نمی‌کند و هنوز به `RenderFixedPage` وصل نشده است. در این نسخه Glyphs همچنان در Filter با `ERROR_NOT_SUPPORTED` fail-closed می‌شود.

### تست‌های افزوده‌شده

- استخراج کلید از GUID آزمون و کنترل ترتیب دقیق 16 بایت.
- جداسازی TTC face index از URI منبع، و کنترل رفتار index عددی.
- رد index غیرعددی/overflow، query، backslash، URI بدون نام part، و نام فایل فاقد GUID برای استخراج کلید.
- آزمون رفت‌وبرگشت دادهٔ شبیه‌سازی‌شدهٔ font obfuscation و اطمینان از اینکه 32 بایت انتهایی دست‌نخورده باقی می‌ماند.
- رد ورودی 31 بایتی بدون mutation جزئی.

### CI Run #272 — وضعیت هنگام ثبت این یادداشت

- Run: `47028653881`, شاخهٔ `hc630-standalone-driver-v1`, commit کد `63d7b6729407631b5185278559975b1b1afab682`.
- Job هسته روی Windows 2022: **SUCCESS**؛ هر دو `ProtocolTests` و `XpsGeometryTests` PASS؛ CTest برابر `100% tests passed, 0 tests failed out of 2`.
- لاگ build نشان می‌دهد `XpsFontResources.cpp` در MSVC x64 کامپایل و به `HosacoProtocol.lib` لینک شده است.
- در Job دوم، Restore رسمی WDK/SDK، یافتن Visual Studio، ساخت فیلتر XPS، ایجاد/امضای CAT و ساخت Installer و بستهٔ تولیدی V3 همگی مرحلهٔ **SUCCESS** هستند.
- مرحلهٔ `Smoke-test native driver registration and queue creation` هنوز در حال اجرا است؛ آزمون چاپ مستقیم با Local File Port و Uploadها پس از آن قرار دارند. بنابراین نتیجهٔ کلی Run #272 در زمان نوشتن این یادداشت هنوز **IN_PROGRESS** است و نباید SUCCESS کلی اعلام شود.
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47028653881

### تکمیل اصلاح فنی دربارهٔ دریافت Font resource

- پس از `IFixedPage::GetPagePart(FontUri, ...)`، صرفاً QI به `IPartBase` برای خواندن stream کافی نیست؛ باید interface مخصوص فونت `IPartFont` نیز QueryInterface شود و `GetFontProperties(BSTR* contentType, EXpsFontOptions*)` فراخوانی گردد.
- محتوای Content Type تعیین می‌کند فونت plain است یا `application/vnd.ms-package.obfuscated-opentype`; de-obfuscation فقط در حالت دوم اجرا شود. پسوند .odttf/.odttc به‌تنهایی معیار قابل اتکا نیست.
- برای خواندن bytes، `IPartBase::GetStream` استفاده شود. `IPartFont2::GetFontRestriction` نیز برای دسترسی به restriction metadata موجود است؛ لازم است enumها/رفتار آن و الزامات relationship در زمان اتصال منبع بررسی شوند.
- استاندارد تصریح می‌کند منابع فونت باید داخل Package باشند، FixedPage باید Required Resource relationship به Font part داشته باشد، fragment فونت TTC شمارهٔ face را مشخص می‌کند و اگر fragment نباشد face صفر انتخاب می‌شود. کلید XOR و فقط 32 بایت نخست از نام part استخراج می‌شوند؛ فونت de-obfuscated فقط برای مدت پردازش سند نگهداری و نباید به‌صورت کپی محلیِ قابل دسترس باقی بماند.

### گام بعد

1. تکمیل و بررسی نتیجهٔ Run #272؛ در صورت شکست هر مرحله، علت از لاگ استخراج و رفع شود.
2. تکمیل reader ایمن Font part با `GetPagePart`، `IPartFont::GetFontProperties` و `IPartBase::GetStream`؛ اعمال de-obfuscation براساس Content Type واقعی، نه extension.
3. پیاده‌سازی DirectWrite custom in-memory font file loader/stream با عمر محدود به Job؛ عدم نصب فونت وعدم نوشتن نسخهٔ de-obfuscated روی دیسک.
4. سپس تحلیل `Glyphs`، subset محدود و fixture واقعی دارای فونت embedded در XPS Filter pipeline.

**وضعیت فعلی این مرحله:** helperهای URI و de-obfuscation در Commit کد ثبت شده و Core CTest روی Windows PASS شده است؛ build و sign فیلتر WDK نیز PASS است. اتصال Font resource به Filter، DirectWrite outline و چاپ واقعی Glyphs هنوز پیاده‌سازی نشده و پشتیبانی متن اعلام نمی‌شود.


---

## تکمیل نتیجهٔ CI #272 و پیاده‌سازی Reader منبع فونت XPS — 2026-12-03

### اصلاح وضعیت نهایی Run #272

یادداشت قبلی #272 هنگام اجرای Job دوم نوشته شده بود؛ وضعیت زندهٔ GitHub و Artifactها پس از آن دوباره بررسی شد:

- Run #272، شناسهٔ `47028653881`، روی commit کد `63d7b6729407631b5185278559975b1b1afab682`: **SUCCESS**؛ هر دو Job نهایی شدند.
- Job هسته روی Windows 2022: **SUCCESS**؛ `ProtocolTests` و `XpsGeometryTests` هر دو PASS و CTest برابر `100% tests passed, 0 tests failed out of 2`.
- Job درایور: **SUCCESS**؛ Restore WDK/SDK، Build فیلتر XPS، ساخت CAT و امضای آزمایشی، بستهٔ V3 و Setup مستقل، ثبت Driver/Queue در Runner و آزمون File-Port تکمیل شدند.
- گزارش `standalone-installer-smoke.txt`:
  - نصب و ایجاد صف آزمایشی با Setup مستقل: **PASS**.
  - GDI به PDL: **76 bytes**.
  - WPF/XPS به PDL: **1310 bytes**.
  - Property Element مستقیم XPS: **1283 bytes**.
  - PathFigure segment collection مستقیم XPS: **706 bytes**.
  - Queue: `HOSACO HC-630 (LibreCAD File Test)`؛ Driver: `HOSACO HC-630 XPSDrv V3`.
  - Port فقط Local File Port در `RUNNER_TEMP` بود؛ هیچ COM باز نشد و هیچ فرمان حرکتی به دستگاه ارسال نشد.
- تفکیک گزارش تشخیصی: فایل `queue-smoke-test.txt` همچنان `HOSACO queue smoke test: FAIL` دارد؛ این گزارش چند کنترل تشخیصی V4/Unidrv و بعضی ترکیب‌های GDI/CUSTOMSIZE را نیز اجرا می‌کند که شکست خورده‌اند. مسیر تولیدی V3/XPSDrv و آزمون مستقل Setup/File-Port فوق **PASS** هستند و نباید این دو نتیجه با هم خلط شوند.
- Artifactهای Run #272:
  - `HOSACO-HC630-Setup-Windows-x64`، ID `15683022815`، SHA-256: `c0d2426bbbedb5f7a9356aaf77b53dfbeed5ccb36fb978346933f02a952aaabc`.
  - `HOSACO-HC630-Driver-x64-Test`، ID `15682952901`، SHA-256: `d2aa8a4bc79d4d31ea9ad0c1878ef1ce1ddb52cd8e5560d6ea85fde25f9348d6`.
  - `HOSACO-HC630-PathClip-Test-Setup-Windows-x64`، ID `15682908239`، SHA-256: `7bd0f24a3f0127e25c6f20d6613abdbc74e4f42546fd159907c4375d972030a3`.
  - `HOSACO-HC630-Pen-Test-Windows-x64`، ID `15681479646`، SHA-256: `2e835ee53e405b36b0ebbaec121fbcfc7bb3a5fbea46fedd307afb68ebedd3ee`.
- لینک Run: https://github.com/ehsanahangar/hosaco/actions/runs/47028653881

### Commit جدید Reader فونت

- Commit: `8438b1b5fb50759106fc48a9c4720fda4da80364`
- پیام: `feat: read embedded XPS font parts safely in memory`
- فایل‌های تغییرکرده:
  - افزوده شد: `driver-core/windows-filter/XpsFontResourceReader.hpp`
  - افزوده شد: `driver-core/windows-filter/XpsFontResourceReader.cpp`
  - تغییر: `driver-core/windows-filter/HOSACOFilter.vcxproj` برای build فایل جدید و لینک `oleaut32.lib`.

### محدوده و رفتار Reader

- `IFixedPage::GetPagePart` برای دریافت part مرتبط با همان FixedPage استفاده می‌شود؛ fragment مربوط به TTC face index از URI مربوط به Package Part جدا می‌ماند.
- شیء part باید به `IPartFont` QueryInterface شود و `GetFontProperties` برای دریافت `BSTR Content Type` و `EXpsFontOptions` فراخوانی شود.
- `IPartFont2::GetFontRestriction` خوانده می‌شود؛ `NoEmbedding` رد می‌شود و مقادیر مجاز Installable، PreviewPrint و Editable پذیرفته می‌شوند. مقادیر ناشناخته fail-closed هستند.
- برای دادهٔ واقعی فونت، `IPartBase::GetStream` استفاده می‌شود؛ سقف خواندن **64 MiB** است و خواندن به bufferهای 64 KiB محدود شده است.
- فقط دو Content Type استاندارد `application/vnd.ms-opentype` و `application/vnd.ms-package.obfuscated-opentype` پذیرفته می‌شوند. اختلاف Content Type با `EXpsFontOptions` رد می‌شود.
- de-obfuscation تنها در صورت وجود Content Type مربوط به obfuscated OpenType اعمال می‌شود؛ پسوند فایل به‌تنهایی معیار تصمیم نیست.
- بایت‌های فونت فقط در حافظه نگهداری می‌شوند؛ هیچ فایل موقت، نصب فونت در Windows یا تغییر Font Store ایجاد نمی‌شود.

### وضعیت اعتبارسنجی Commit Reader — Run #273

- Run #273، شناسهٔ `47031112074`، commit هدف `8438b1b5fb50759106fc48a9c4720fda4da80364`.
- Job هسته روی Windows 2022: **SUCCESS**؛ Build و CTest و بستهٔ آزمون پن انجام شدند.
- در Job درایور، مراحل Restore WDK/SDK، Locate Visual Studio، ایجاد گواهی آزمایشی موقت، و `Build XPS filter, create CAT and sign package`: **SUCCESS**. مرحلهٔ ساخت ابزار WPF/XPS در آخرین مشاهده در حال اجرا بود.
- نتیجهٔ کلی Run #273 در زمان این ثبت **IN_PROGRESS** است؛ ثبت صف، چاپ File-Port، Installer smoke و Artifactهای آن هنوز نتیجهٔ نهایی ندارند. هیچ‌کدام را PASS فرض نکن.
- لینک Run: https://github.com/ehsanahangar/hosaco/actions/runs/47031112074
- نکته: موفقیت Build فیلتر به معنای فراخوانی یا آزمون runtime تابع `readXpsEmbeddedFontResource` نیست. در این Commit Reader به `RenderFixedPage` وصل نشده و هنوز fixture واقعی دارای فونت Embedded آن را اجرا نکرده است؛ Glyphs همچنان fail-closed رد می‌شود.

### تصمیم سازگاری DirectWrite

- `IDWriteInMemoryFontFileLoader` آمادهٔ سیستم از Windows 10 Build 14393 به بعد است و برای هدف شامل Windows 8/8.1 مناسب نیست.
- بنابراین پیاده‌سازی بعدی باید از `IDWriteFontFileLoader` و `IDWriteFontFileStream` سفارشی همراه `IDWriteFactory::RegisterFontFileLoader` و `CreateCustomFontFileReference` استفاده کند. این خانوادهٔ API پایه در مستندات Microsoft برای Windows 7 و بالاتر موجود است.
- Loader باید عمر محدود به پردازش Job داشته باشد، fragmentها را با بررسی مرز buffer ارائه کند و پس از آزادشدن font face و file، از Factory unregister شود. هیچ نسخهٔ فونتی روی دیسک نوشته یا در سیستم نصب نشود.
- منابع رسمی:
  - https://learn.microsoft.com/en-us/windows/DirectWrite/custom-font-collections
  - https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefactory-createcustomfontfilereference
  - https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontfileloader-createstreamfromkey
  - https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontfilestream-readfilefragment
  - https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontface-getglyphrunoutline

### گام بعدی قطعی

1. تکمیل و بررسی نهایی Run #273؛ اگر شکست خورد، Log همان مرحله استخراج و علت اصلاح شود. در صورت موفقیت، Build/Sign و File-Port آن ثبت شوند؛ نه بیشتر.
2. پیاده‌سازی custom DirectWrite Font File Loader/Stream سازگار با Windows 8/8.1، بررسی نوع/تعداد faceهای فایل و ایجاد `IDWriteFontFace` بدون فایل موقت.
3. اتصال Reader و font face به پردازش `Glyphs` در `RenderFixedPage`؛ ابتدا فقط subset محدود و fail-closed (LTR، بدون sideways و بدون cluster/shaping پشتیبانی‌نشده).
4. افزودن XPS fixture واقعی دارای font part embedded و اجرای آن از V3 XPSDrv به Local File Port؛ بررسی contourهای خروجی، نه صرفاً non-zero byte count.
5. سپس تست advance/offset و متن ساده؛ موارد خارج از subset باید صریحاً رد شوند، نه نادیده گرفته شوند.

### وضعیت PC کاربر و ایمنی

- آخرین مشاهدهٔ ثبت‌شدهٔ LibreCAD روی PC کاربر، Job با خروجی PRN صفر‌بایتی و خطای Not Supported در مسیر قبلی بوده است. بعد از تغییرات بعدی، آزمون مجدد واقعی LibreCAD روی PC کاربر در این نوبت انجام نشده است؛ بنابراین وضعیت پذیرش واقعی هنوز **NOT VERIFIED** است.
- هیچ Setup جدیدی روی PC اصلی نصب نشده؛ صف‌های موجود، پورت‌ها و تنظیمات آن‌ها تغییر نکرده‌اند. COM9 و سخت‌افزار HC-630 لمس نشده‌اند.
- تست حرکت فیزیکی هنوز **NOT RUN** است و فقط با تأیید صریح جداگانه، با قلم و بدون تیغه مجاز خواهد بود.

**نقطهٔ ادامه:** پس از نهایی شدن Run #273، کار از `driver-core/windows-filter/XpsFontResourceReader.cpp` و ساخت custom DirectWrite loader/stream ادامه یابد. فایل `driver-core/windows-filter/HOSACOFilter.cpp` فعلاً Glyphs را fail-closed نگه می‌دارد؛ تا زمان پیاده‌سازی outline و fixture واقعی، پشتیبانی متن اعلام نشود.


---

## اصلاح وضعیت Run #273 و تکمیل DirectWrite Memory Font Loader — 2026-12-03

### اصلاح نتیجهٔ نهایی Run #273

یادداشت قبلی این Run را در حال اجرا ثبت کرده بود؛ وضعیت نهایی GitHub بررسی شد:

- Run #273 (`47031112074`) روی کد Reader با نتیجهٔ **SUCCESS** بسته شد.
- هر دو Job موفق شدند؛ Build/Sign فیلتر XPS و مراحل نصب/چاپ File-Port تکمیل شدند.
- Artifact درایور: ID `15684306528`، نام `HOSACO-HC630-Driver-x64-Test`، SHA-256: `d8a55aca32e9b2af149ecb9dd8c6e1057ab20eee76b808ccdda5414d9b8129e0`.
- لینک Run: https://github.com/ehsanahangar/hosaco/actions/runs/47031112074

### پیاده‌سازی DirectWrite Loader/Stream سفارشی

تغییرات روی شاخهٔ فعال و در Commitهای متوالی زیر ثبت شدند:

- `a7ef67266915415d0f5568746be5374c5f84fe4b` — `feat: add Windows 8-compatible DirectWrite memory font loader`
- `4abd0d4081395cde7ef0498f62c39b0cb78899c4` — `build: link DirectWrite and Automation for Release filter`
- `48b599ab4c6c77ab31a65bbc27400ceee7136468` — `test: fix DirectWrite font byte iterator construction`
- `660356c6100a62a313e7cae2cfbf183da0de05c4` — `fix: define DirectWrite PIMPL constructor out of line`

فایل‌های ایجاد/تغییر داده‌شده:

- افزوده شد: `driver-core/src/XpsDirectWriteFont.hpp`
- افزوده شد: `driver-core/src/XpsDirectWriteFont.cpp`
- افزوده شد: `driver-core/tests/XpsDirectWriteFontTests.cpp`
- تغییر: `driver-core/CMakeLists.txt` برای build ویندوزی و CTest جدید.
- تغییر: `driver-core/windows-filter/HOSACOFilter.vcxproj` برای کامپایل کلاس و لینک `dwrite.lib` و `oleaut32.lib` در هر دو پیکربندی Debug و Release.

رفتار پیاده‌سازی:

- از `IDWriteFontFileLoader` و `IDWriteFontFileStream` سفارشی با `DWRITE_FACTORY_TYPE_ISOLATED` استفاده می‌شود؛ به `IDWriteInMemoryFontFileLoader` جدیدتر متکی نیست.
- دادهٔ فونت در `shared_ptr` به بردار immutable نگهداری می‌شود و هیچ فایل موقت یا نصب فونت در Windows انجام نمی‌شود.
- `ReadFileFragment` محدودهٔ offset/size را پیش از دسترسی به حافظه بررسی می‌کند.
- Loader فقط کلید ثابت متعلق به نمونهٔ خودش را می‌پذیرد و Stream مستقلِ دارای عمر حافظهٔ مشترک برمی‌گرداند.
- DirectWrite فایل را با `IDWriteFontFile::Analyze` بررسی می‌کند؛ فایل نامعتبر، نوع ناشناخته، تعداد face صفر و TTC face index خارج از محدوده رد می‌شوند.
- عمر منابع صریح است: ابتدا FontFace و FontFile آزاد می‌شوند، سپس Loader از Factory unregister می‌شود.
- محدودیت حجم ورودی در این کلاس نیز 64 MiB است.
- سازگاری API انتخاب‌شده برای Windows 8/8.1 با استفاده از Custom Loader پایه حفظ می‌شود.

### سابقهٔ شکست‌ها و اصلاح‌ها (حذف نشوند)

- Run #274 (`47032012281`) روی Commit `a7ef6726...`: **FAIL** در Build هسته؛ MSVC به‌علت most-vexing-parse در ساخت `fontBytes`، خطاهای C2228 و C2664 داد. فایل Loader اصلی بدون خطای کامپایل بود.
- Run #275 (`47032096836`) روی Commit `4abd0d40...`: **FAIL** با همان خطا، زیرا Commit لینک Release پیش از اصلاح فایل تست ساخته شد. در این Commit، وابستگی‌های `oleaut32.lib` و `dwrite.lib` در Release فیلتر نیز تصحیح شدند.
- Run #276 (`47032136567`) روی Commit `48b599ab...`: **FAIL** در Build تست؛ خطاهای C2027 و C2338 به‌دلیل تعریف inline سازندهٔ پیش‌فرض کلاس دارای `unique_ptr<Impl>` و ناقص بودن نوع PIMPL.
- اصلاح نهایی در Commit `660356c6100a62a313e7cae2cfbf183da0de05c4` انجام شد: تعریف سازنده نیز مانند destructor به فایل CPP منتقل شد.
- تمام شکست‌های بالا در CI ثبت شده‌اند و نباید PASS تلقی یا از تاریخچه حذف شوند.

### نتیجهٔ نهایی Run #277

- Run #277، شناسهٔ `47032268851`، روی Commit `660356c6100a62a313e7cae2cfbf183da0de05c4`: **SUCCESS**؛ هر دو Job موفق‌اند.
- Job هسته:
  - Configure و Build ویندوز x64: **PASS**.
  - `ProtocolTests`: **PASS**.
  - `XpsGeometryTests`: **PASS**.
  - `XpsDirectWriteFontTests`: **PASS**.
  - CTest: `100% tests passed, 0 tests failed out of 3`.
- `XpsDirectWriteFontTests` روی Windows 2022 فایل فونت Windows (`Arial.ttf`) را از حافظه به DirectWrite تحویل داد، FontFace و glyph count معتبر گرفت، دادهٔ ناقص را رد کرد و پس از Reset، ثبت دوبارهٔ Loader را با موفقیت انجام داد. این آزمون به معنی آزمایش فونت واقعی Embedded در XPS نیست.
- Job فیلتر:
  - Restore WDK/SDK، Build ابزار WPF/XPS و بسته‌های native: **PASS**.
  - Build فیلتر XPS، ساخت CAT و امضای آزمایشی: **PASS**.
  - ساخت بستهٔ تولیدی V3/XPSDrv، Setup مستقل، GPDCheck و بستهٔ PathClip: **PASS**.
  - ثبت Driver/Queue در Runner و Smoke نصب/چاپ File-Port: **PASS**.
  - آزمون مسیر V3/V4 تشخیصی در فایل `queue-smoke-test.txt` همچنان **FAIL** کلی دارد؛ نباید با PASS مسیر تولیدی اشتباه شود.
- گزارش `standalone-installer-smoke.txt`:
  - Standalone installer setup file-port: **PASS**.
  - GDI به PDL: **76 bytes**.
  - WPF/XPS به PDL: **1310 bytes**.
  - Direct PathGeometry property fixture: **1283 bytes**.
  - Direct PathFigure segment fixture: **706 bytes**.
  - Queue: `HOSACO HC-630 (LibreCAD File Test)`؛ Driver: `HOSACO HC-630 XPSDrv V3`.
  - Port فقط Local File Port در `RUNNER_TEMP`؛ هیچ COM یا سخت‌افزاری استفاده نشد.
- گزارش `pathclip-test-installer-smoke.txt`:
  - Isolated PathClip Test installer file-port: **PASS**.
  - GDI به PDL: **76 bytes**؛ WPF/XPS به PDL: **1310 bytes**.
  - Queue و DriverName مجزا و Local File Port مستقل؛ هیچ COM باز نشد و هیچ حرکت سخت‌افزاری انجام نشد.
- تفکیک نتیجهٔ `queue-smoke-test.txt`:
  - `V3 XPSDrv local queue`: **PASS** با `PrintProcessor=winprint` و `Datatype=RAW`.
  - شاخه‌های تشخیصی Generic-style V3 Unidrv، Minimal V3 Unidrv و plain V3 Unidrv در ایجاد صف شکست خوردند.
  - دو شاخهٔ Minimal/Basic V4 و variant مربوط به `PRINTERTYPE` نیز شکست خوردند.
  - مسیر WPF/XPS از V4 در این ماتریس **SKIPPED** شد، چون ثبت صف V4 موفق نبود.
  - این موارد در کنار موفقیت نصب‌کنندهٔ V3/XPSDrv و File-Port باید جداگانه نگهداری شوند.
- SHA-256 فایل Native در Artifact: `amd64/HOSACOFilter.dll` برابر `A5FBFA7C9D79404362AEAC977007E75FD3333F5F3D909179A75A8136611FB8D7`.
- Artifactهای Run #277:
  - `HOSACO-HC630-Driver-x64-Test`، ID `15684103912`، SHA-256: `a900e21b3eb061333adf0046ae8f1b7e9560bb58785e92cfe1ebdfd9e9f4a471`.
  - `HOSACO-HC630-Setup-Windows-x64`، ID `15684218465`، SHA-256: `c7432ad4641c0878f6ddf6201463b0be17a7e8833cb6d08af582df0fe8fb905c`.
  - `HOSACO-HC630-PathClip-Test-Setup-Windows-x64`، ID `15683189833`، SHA-256: `6d9e13677f234e52238cf136a580370b502d3c386fea78d41954c80d5a7a8c09`.
  - `HOSACO-HC630-Pen-Test-Windows-x64`، ID `15684425837`، SHA-256: `a5de3b345e9c0977044708c7831e38048860c6e1c30eb17648614b696805095e`.
- لینک Run: https://github.com/ehsanahangar/hosaco/actions/runs/47032268851

### گام بعدی قطعی — اتصال Glyphs به مسیر چاپ

Loader و Reader هر دو build شده‌اند، اما هنوز هیچ‌کدام در `RenderFixedPage` برای رندر XPS `Glyphs` فراخوانی نمی‌شوند. `HOSACOFilter.cpp` همچنان برای `Glyphs` با `ERROR_NOT_SUPPORTED` fail-closed می‌کند؛ بنابراین هیچ پشتیبانی متن اعلام نشود.

ترتیب ادامه:

1. امضای `RenderFixedPage` را به‌گونه‌ای تغییر بده که `IFixedPage*` جاری نیز دریافت کند؛ در `StartOperation` همان `fixedPage` را پس از خواندن Markup عبور بده.
2. در شاخهٔ `Glyphs`، `FontUri` را با Reader همین FixedPage resolve کن، سپس از `XpsDirectWriteFont` با bytes و TTC face index استفاده کن. عمر FontFace/Loader باید تا پایان همان FixedPage حفظ شود و بعد آزاد شود.
3. در ابتدا فقط زیرمجموعهٔ دقیق و fail-closed را پشتیبانی کن: متن LTR ساده، `BidiLevel=0`، `IsSideways=false`، بدون cluster mapping/shaping پشتیبانی‌نشده و بدون resource reference یا اثر opacity/clip ناشناخته.
4. `IDWriteFontFace::GetGlyphRunOutline` را به یک `IDWriteGeometrySink` محدودشده وصل کن؛ contourها را با بودجهٔ point/figure و کنترل مختصات به فرمت geometry داخلی تبدیل و سپس از همان مسیر PDL فعلی عبور بده. origin، FontRenderingEmSize، advance، offset و Canvas transform باید با ترتیب درست اعمال شوند.
5. یک XPS fixture واقعی با Font Part تعبیه‌شده و Relationship به FixedPage اضافه کن؛ اجرای آن باید از صف مستقل V3/XPSDrv به Local File Port عبور کند و آزمون contour/PDL آن با خروجی خالی یا صرفاً non-zero byte count اشتباه نشود.
6. فقط پس از این تست، subset متن ساده را مرحله‌ای گسترش بده؛ Indices پیچیده، bidi، شکل‌دهی متن و اثرات پشتیبانی‌نشده تا زمان آزمون اختصاصی رد شوند.

### وضعیت PC کاربر و ایمنی

- آزمون مجدد LibreCAD روی PC اصلی کاربر پس از این Commitها انجام نشده است؛ خروجی PRN صفر بایتی و Not Supported قبلی همچنان آخرین نتیجهٔ واقعی کاربر است. پذیرش واقعی PC **NOT VERIFIED** است.
- هیچ Setup جدیدی روی ویندوز اصلی کاربر نصب نشد. صف موجود، پورت‌ها، `RAW`/`winprint` و COM9 تغییر نکردند.
- هیچ فرمانی به دستگاه HC-630 ارسال نشد؛ آزمون حرکت قلم/تیغه **NOT RUN** است و همچنان نیازمند تأیید صریح کاربر و اجرای بدون تیغه است.

**نقطهٔ ادامهٔ فعلی:** شاخهٔ `hc630-standalone-driver-v1`، کد تأییدشده تا SHA `660356c6100a62a313e7cae2cfbf183da0de05c4`؛ فایل آغاز اتصال: `driver-core/windows-filter/HOSACOFilter.cpp`، توابع `StartOperation` و `RenderFixedPage`. فایل‌های آماده برای استفاده: `driver-core/windows-filter/XpsFontResourceReader.cpp` و `driver-core/src/XpsDirectWriteFont.cpp`.


---

## ادامهٔ XPS Glyphs و تشخیص مستقیم خطای Fill — 2026-12-03

### Renderer جدید Glyph به outline

- Commit: 3447e0e56d3f9aa8d1102567cab89b806f70ee2b — افزودن XpsGlyphRenderer و تست‌های DirectWrite outline.
- فایل‌های جدید: driver-core/src/XpsGlyphRenderer.hpp و driver-core/src/XpsGlyphRenderer.cpp.
- Renderer از IDWriteFontFace::GetGlyphRunOutline و GeometrySink حافظه‌ای استفاده می‌کند؛ منحنی‌ها با tolerance محدود flatten می‌شوند، contourهای باز رد می‌شوند و خروجی به Figure مشترک هندسهٔ XPS تبدیل می‌شود.
- زیرمجموعهٔ فعلی فقط متن افقی LTR با نگاشت یک UTF-16 BMP code unit به یک Glyph را می‌پذیرد. Cluster چندبه‌چند، surrogate pair و shaping پیچیده fail-closed رد می‌شوند.
- Indices اختیاری شامل glyph index، advance و offset محدود پردازش می‌شود؛ تعداد نگاشت باید با تعداد نویسه‌های پذیرفته‌شده یکسان باشد.
- تست واحد برای outline کلمهٔ HOSACO، contourهای بسته و نقاط واقعی، advance/offset، glyph index نامعتبر و cluster خارج از subset افزوده شد.

### سابقهٔ Build و اتصال به فیلتر

- Run #278، شناسهٔ 47035091856، روی Commit 3447e0e56d3f9aa8d1102567cab89b806f70ee2b: FAIL در Core Build؛ macro ویندوز max با std::max و numeric_limits::max تداخل داشت.
- Commit اصلاح: 4c1ccbe8125b469ca2dbe1742e3a52e4828d37bf. Run #279، شناسهٔ 47035222703: SUCCESS؛ سه تست Core شامل XpsDirectWriteFontTests همگی PASS، Build/Sign فیلتر و نصب و File-Port مسیر V3 نیز PASS.
- Commit اتصال: 6ac6665d24ea4282fd11ae4002c7da1a0f6e3c06. RenderFixedPage اکنون IFixedPage صفحهٔ جاری را می‌گیرد، FontUri را از Relationship همان صفحه می‌خواند، FontFace حافظه‌ای را با Reader و custom DirectWrite loader می‌سازد و contour را با Origin، RenderTransform و Canvas Clip به مسیر PDL اضافه می‌کند.
- Run #280، شناسهٔ 47035596393: SUCCESS؛ Build/Sign فیلتر و تست‌های قبلی V3/File-Port موفق شدند. در آن Run هنوز fixture اختصاصی Glyphs اجرا نمی‌شد؛ بنابراین Glyphs هنوز از دید Print Pipeline تأیید نشده بود.

### Fixture واقعی XPS با فونت Embedded

- Commit fixture: da47a8d8896a35129e55b674aec8884d58d117c6.
- ابزار XpsPipelineSmoke حالت Glyphs Embedded Font اضافه کرد: سند عادی WPF/XPS با یک Glyphs و متن HOSACO ساخته می‌شود؛ WPF فونت Arial را داخل OPC package embed/obfuscate می‌کند.
- پیش از Submit، ابزار تعداد FixedPageها، Glyphs، FontUri داخلی، وجود Font Part غیرخالی، Content Type استاندارد OpenType و required-resource relationship از همان FixedPage را بررسی می‌کند.
- همان سند از صف V3/XPSDrv نصب‌شده در Runner و Local File Port موقت عبور می‌کند. کنترل خروجی علاوه بر non-empty PDL، تعداد contourهای PD و جفت مختصات را نیز می‌سنجد.
- محتوای فونت به‌صورت فایل جداگانه در Artifact صادر نمی‌شود؛ فقط metadata و SHA-256 ثبت می‌شود.

### شکست‌های تشخیصی ثبت‌شده

- Run #281، شناسهٔ 47035962056: fixture XPS ساخته شد، اما Print Pipeline با ERROR_NOT_SUPPORTED و HRESULT برابر 0x80070032 متوقف شد؛ PDL خالی ماند.
- Commit 20e596ba8b078f182e9c9e4ce438123b21d0deeb تشخیص PrintService و ذخیرهٔ XML/Relationship/Content Types را اضافه کرد. Run #282، شناسهٔ 47037003896: همان 0x80070032؛ این بار شواهد تشخیصی به Artifact افزوده شد.
- Commit 65a4acac11c6715f2c41c111083e8400d0ba8802 شناسه‌های موقت HRESULT مرحله‌ای را برای تشخیص نقطهٔ رد شدن اضافه کرد.
- Run #283، شناسهٔ 47038039924: خطای 0x80076306 نشان داد شرط Fill در subset پذیرفته نشده است.
- Commit d07c2bd3029a6be37916385ef281d4d149fcc60d تشخیص نبودن Fill را از مقدار Fill نامعتبر جدا کرد.
- Run #284، شناسهٔ 47038825960: Build/Sign فیلتر، ابزار Smoke و ساخت صف موفق بودند؛ fixture دارای Glyphs با Fill برابر #FF000000، Font Part با Content Type برابر application/vnd.ms-package.obfuscated-opentype و Relationship معتبر بود. با این حال Print Pipeline خطای تشخیصی 0x80076310 داد؛ یعنی Attribute خوانده شده بود اما تابع IsSupportedGlyphFill رنگ را رد کرد. هیچ PDL تولید نشد. این Run FAIL است و PASS تلقی نمی‌شود.

### اصلاح Fill و وضعیت Run #285

- Commit فعلی کد: 2d7611d972771a7e12b8da173246e0c76687f2fd — اصلاح parser رنگ Glyphs برای مستقل شدن از locale.
- تابع IsSupportedGlyphFill اکنون دقیقاً ۸ رقم ASCII hex بعد از # را با بررسی صریح 0-9 و a-f و A-F می‌خواند؛ دیگر از std::iswxdigit یا locale پردازش استفاده نمی‌کند. Alpha صفر همچنان رد می‌شود.
- Run #285، شناسهٔ 47039471652، روی همین SHA در آخرین بررسی IN_PROGRESS است.
- Core Build و CTest موفق‌اند: ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests هر سه PASS؛ نتیجهٔ CTest برابر 100% tests passed, 0 tests failed out of 3 است.
- Job فیلتر WDK/SDK را Restore کرده، Visual Studio را یافته، گواهی تستی را ساخته، Build/Sign فیلتر و Build ابزار WPF/XPS را با SUCCESS گذرانده است. در آخرین مشاهده، مرحلهٔ Assemble signed x64 driver test package در حال اجرا بود؛ ثبت صف و Glyphs File-Port هنوز PENDING هستند.
- تا پایان Run #285، پشتیبانی عملی Glyphs اعلام نشود. اگر Job Glyphs دوباره شکست خورد، HRESULT و PrintService log مرحلهٔ دقیق بعدی استخراج شود؛ Fill به‌صورت حدسی نادیده گرفته نشود.

### کارهای بعدی قطعی

1. Run #285 را تا پایان دنبال کن؛ نتیجهٔ Build/Sign، ثبت صف V3 و سپس Embedded Glyphs File-Port را جداگانه ثبت کن.
2. در صورت PASS، Artifact شواهد را بررسی کن؛ PDL باید contourهای مستقل و نقاط معنادار داشته باشد، نه فقط byte count غیرصفر.
3. پس از PASS مسیر Glyphs، instrumentation موقت HRESULTهای 0x6300 و پیام‌های تشخیصی مرحله‌ای از نسخهٔ production حذف شود؛ سپس یک CI تمیز Build/Sign/CTest/File-Port اجرا شود تا PDL با کد production بدون instrumentation تأیید گردد.
4. تا قبل از آن، متن خارج از subset شامل RTL، shaping، فارسی/عربی، sideways، StyleSimulation، Glyphs Clip، resource brush و effect ناشناخته fail-closed باقی بماند.
5. بعد از تثبیت Glyphs، ورودی واقعی OXPS/LibreCAD قبلی در اولویت پذیرش کاربر قرار گیرد؛ آزمون LibreCAD روی PC هنوز NOT VERIFIED است.

### وضعیت ایمنی و رایانهٔ کاربر

- تمام Runهای #278 تا #285 روی GitHub Windows Runner انجام شده‌اند؛ برای Jobهای چاپ از Local File Port موقت استفاده شده است.
- هیچ صف، پورت، Driver Store، Print Processor یا تنظیمی روی رایانهٔ اصلی کاربر تغییر نکرده است.
- پورت فیزیکی HC-630 طبق تصریح کاربر COM8 است؛ هیچ COM باز نشده و هیچ فرمان حرکتی به دستگاه فرستاده نشده است.
- نصب روی Windows اصلی کاربر، آزمون مجدد LibreCAD و تست فیزیکی قلم/تیغه در این مرحله NOT RUN هستند.

**نقطهٔ ادامه:** شاخهٔ hc630-standalone-driver-v1؛ کد جاری 2d7611d972771a7e12b8da173246e0c76687f2fd؛ Run #285 در حال اعتبارسنجی. مسیر اصلی کد: HOSACOFilter.cpp، XpsFontResourceReader.cpp، XpsDirectWriteFont.cpp و XpsGlyphRenderer.cpp؛ ابزار آزمون: XpsPipelineSmoke/Program.cs؛ Workflow: .github/workflows/build-windows.yml.


---

## اصلاح وضعیت نهایی Run #285 و تشخیص رنگ Glyphs — 2026-12-03

- یادداشت قبلی Run #285 را در حال اجرا ثبت کرده بود؛ نتیجهٔ نهایی آن اکنون مشخص است: Run #285، شناسهٔ 47039471652، روی کد 2d7611d972771a7e12b8da173246e0c76687f2fd با نتیجهٔ کلی **FAIL** بسته شد.
- Core Job موفق شد و هر سه تست CTest PASS شدند. Filter Job نیز Restore WDK/SDK، Build/Sign فیلتر، Build ابزار WPF/XPS، بستهٔ V3، Setup مستقل، GPDCheck و ایجاد صف CI را PASS کرد.
- مرحلهٔ Exercise the standalone installer and file-capture print path شکست خورد. Fixture XPS واقعی با Glyphs، Fill=#FF000000، FontUri داخلی، Font Part تعبیه‌شده با Content Type استاندارد obfuscated OpenType و required-resource Relationship معتبر ساخته شد؛ اما Event ID 824 همچنان HRESULT آزمایشی 0x80076310 را ثبت کرد. PDL خالی بود.
- Artifact تشخیصی Run #285: ID 15687037865، نام HOSACO-HC630-XPS-Glyphs-Diagnostics. در آن FixedPage.xml، Glyphs-element.xml، FixedPage.rels، Content_Types.xml، manifest و PrintService-Operational.txt وجود دارند؛ بایت‌های فونت به‌صورت جداگانه export نشده‌اند.
- نتیجهٔ Run #285 ثابت می‌کند که اصلاح locale در Commit 2d7611d به‌تنهایی مشکل را برطرف نکرده است. ادعای پشتیبانی Glyphs ممنوع است.

### Validator مستقل رنگ Glyphs

- Commit جدید: 76b8ff42e56d35f7904915f492db844233ea15b8 — test: isolate XPS Glyphs Fill validation and rejection reason.
- اعتبارسنجی Fill از HOSACOFilter.cpp به تابع مستقل validateXpsGlyphFill در XpsGlyphRenderer منتقل شد.
- تابع حالت‌های WrongLength، MissingHashPrefix، InvalidHexDigit و FullyTransparent را جدا می‌کند؛ در خطای رقم هگز، index نویسهٔ نامعتبر را هم برمی‌گرداند.
- تست‌های CTest افزوده‌شده: قبول #FF000000 و #ff000000، رد alpha=00، رد نبودن prefix و شناسایی دقیق نویسهٔ غیرهگز.
- Filter از همان تابع مشترک استفاده می‌کند؛ HRESULTهای موقت بعدی هر علت را جدا می‌کنند:
  - 0x6311 طول اشتباه
  - 0x6312 پیشوند # مفقود
  - 0x6313 تا 0x631A نویسهٔ هگز نامعتبر در index متناظر
  - 0x631C alpha صفر
- این کدهای stage-specific همچنان instrumentation موقت هستند و برای نسخهٔ production نهایی باید پس از عبور مسیر پاک‌سازی شوند.

### CI جاری

- Run #286، شناسهٔ 47040306015، روی Commit 76b8ff42e56d35f7904915f492db844233ea15b8 در آخرین مشاهده **QUEUED** است.
- هدف اول #286: Core Build/CTest باید validator مستقل را PASS کند؛ هدف دوم، Build/Sign Native Filter و اجرای دوبارهٔ fixture XPS Glyphs از V3/File-Port است.
- تا دریافت نتیجهٔ #286، علت دقیق 0x6310 حل‌شده محسوب نمی‌شود. نتیجهٔ #285 همچنان FAIL باقی می‌ماند و از تاریخچه حذف نمی‌شود.

**نقطهٔ ادامهٔ قطعی:** شاخهٔ hc630-standalone-driver-v1؛ Commit کد 76b8ff42e56d35f7904915f492db844233ea15b8؛ پیگیری Run #286، سپس بررسی HRESULT دقیق Glyphs. هیچ نصب یا آزمون COM8 روی رایانهٔ کاربر مجاز یا انجام‌شده نیست.


---

## نتیجهٔ نهایی Run #286 و قانون راهبردی مستقل بودن محصول — 2026-12-03

### نتیجهٔ قطعی Run #286

- Run #286، شناسهٔ 47040306015، روی Commit کد 76b8ff42e56d35f7904915f492db844233ea15b8 در تاریخ 2026-12-03 با نتیجهٔ کلی **FAIL** بسته شد.
- Core Job شمارهٔ 144026686084 موفق شد؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests هر سه PASS شدند و CTest گزارش 100% tests passed, 0 tests failed داد.
- Filter Job شمارهٔ 144026994433 مراحل Restore WDK/SDK، Build/Sign فیلتر، ساخت ابزار WPF/XPS، بستهٔ V3، Setup مستقل، GPDCheck و ثبت صف تست را PASS کرد.
- در همان Run، آزمون‌های چاپ Win32 GDI (76 بایت PDL)، WPF/XPS (1310 بایت)، Path.Data/PathGeometry (1283 بایت) و PathFigure/Segments (706 بایت) PASS شدند.
- Fixture متن XPS واقعی با UnicodeString=HOSACO، فونت Embedded، FontUri داخلی و Fill ظاهری #FF000000 ساخته و به صف فرستاده شد؛ اما capture فایل Glyphs خالی ماند. PrintService Event ID 824، HRESULT مرحله‌ای 0x80076311 را ثبت کرد که در validator فعلی به WrongLength نگاشت شده است.
- بنابراین علت محدودتر از یک رد عمومی Fill شناخته شده است: مقدار Fill که کد Native پس از خواندن Attribute دریافت می‌کند طول ۹ کاراکتری مورد انتظار را ندارد، هرچند XML ثبت‌شده مقدار #FF000000 را نشان می‌دهد. مرحلهٔ بعد باید اختلاف بین XML و مقدار واقعی بازگشتی از خواندن Attribute را با تشخیص امن و دقیق مشخص کند؛ مقدار یا کاراکترهای دریافتی باید به‌صورت طول و code pointهای محدود تشخیص داده شوند، نه با حدس یا پذیرش سهل‌گیرانه.
- Artifact تشخیصی Run #286: HOSACO-HC630-XPS-Glyphs-Diagnostics، شناسهٔ 15687518872.
- Run #286 نتیجهٔ FAIL دارد؛ هیچ ادعایی مبنی بر تکمیل Glyphs یا آماده‌بودن درایور نهایی از آن استخراج نشود.

### قانون راهبردی دائمی: محصول کاملاً مستقل HOSACO HC-630

این قانون از این تاریخ بر تمام تصمیم‌های معماری، پیاده‌سازی، تست، مستندسازی، انتشار و معیارهای پذیرش پروژه حاکم است:

1. هدف، تولید یک **درایور مستقل Windows برای HOSACO HC-630** است؛ نه افزونه یا مسیر چاپ وابسته به یک نرم‌افزار طراحی.
2. توسعه باید بر پایهٔ **درایورهای اصلی/فایل‌های درایوری که کاربر برای پروژه ارسال کرده** و تحلیل رفتار و قابلیت‌های **EasySIGN** انجام شود. این منابع برای استخراج پروتکل، ساختار داده، قابلیت‌ها و رفتار موردنیاز استفاده می‌شوند؛ نه برای تحمیل وابستگی اجرایی.
3. محصول نهایی نباید برای نصب، اجرا، طراحی، تبدیل فایل یا ارسال فرمان به دستگاه به EasySIGN یا نرم‌افزارهای دیگر وابسته باشد. EasySIGN صرفاً مرجع فنی و در صورت نیاز ابزار آزمون سازگاری است؛ خود درایور باید مستقل بماند.
4. **LibreCAD از مسیر جاری توسعه، معیار پذیرش، برنامهٔ آزمون و کارهای بعدی حذف است.** هیچ قابلیت جدیدی صرفاً برای سازگاری با LibreCAD طراحی یا پیاده‌سازی نشود و زمان پروژه صرف تکرار یا عیب‌یابی آزمون LibreCAD نشود.
5. ارجاع به LibreCAD در یادداشت‌های تاریخی برای حفظ صحت سوابق مجاز است؛ اما در مستندات و نام‌گذاری‌های جدید، تست‌ها، صف‌های CI، Artifactها و معیارهای آینده از نام‌ها و فرض‌های وابسته به LibreCAD استفاده نشود. صف موقت CI که پیش‌تر نام LibreCAD داشته است در فرصت مناسب به نام عمومی CI/File-Port تغییر کند.
6. درایورهای ارسال‌شده و EasySIGN باید از منظر ورودی/خروجی، پروتکل، دستورات، تنظیمات دستگاه، هندسه، متن/فونت، واحدها، قلم/ابزار و رفتار چاپ بررسی شوند. فقط بخش‌های لازم و قابل‌استفاده در پیاده‌سازی مستقل اقتباس شوند؛ کد یا جزء وابسته به برنامهٔ ثالث نباید وابستگی زمان اجرا ایجاد کند.
7. معیار پذیرش آینده، نصب تمیز درایور مستقل روی Windows پشتیبانی‌شده، دریافت مستقیم کار چاپ از یک برنامهٔ Windows (از جمله آزمون عملی EasySIGN در صورت دسترسی)، تولید PDL صحیح HC-630، حفظ هندسه/مقیاس/مختصات و ارسال امن از مسیر انتخاب‌شده است. تست خودکار File-Port و fixtureهای مستقل باید بدون نیاز به LibreCAD ادامه یابند.
8. هیچ نصب، حذف صف، تغییر Driver Store/Port/COM یا تست فیزیکی روی رایانه و دستگاه کاربر بدون اجازهٔ صریح او انجام نشود؛ به‌خصوص COM8 همچنان دست‌نخورده می‌ماند.

### اولویت اقدام بعدی با قانون جدید

1. ادامهٔ عیب‌یابی Glyphs با تمرکز بر لایهٔ XPS XML/FixedPage Attribute reader و مقدار Fill واقعی بازگشتی؛ instrumentation فقط تشخیصی و محدود باشد و پس از حل، از نسخهٔ production حذف شود.
2. هم‌زمان مسیر مستقل محصول را حول درایورهای اصلی ارسال‌شده و نیازمندی‌های فنی استخراج‌شده از EasySIGN نگه دار؛ مسیر یا آزمون LibreCAD را به کار جاری برنگردان.
3. پس از تثبیت ورودی‌های برداری و متنی و PDL، آزمون End-to-End با چاپ مستقیم از EasySIGN به صف درایور مستقل انجام شود؛ این آزمون فقط سازگاری است و EasySIGN جزئی از پیش‌نیازهای محصول نهایی نیست.
4. در پایان، Build/Sign/CTest/File-Port و نصب تمیز مستقل را در CI تکرار کن؛ سپس فقط با اجازهٔ کاربر تست روی Windows او و بعد تست کنترل‌شدهٔ سخت‌افزار مطرح شود.

**نقطهٔ ادامهٔ به‌روز:** شاخهٔ hc630-standalone-driver-v1؛ HEAD پیش از این یادداشت 9e10060d0a6e4855d858f218bd5fadf763ef0572؛ کد آزمایشی Glyphs در 76b8ff42e56d35f7904915f492db844233ea15b8؛ آخرین CI، Run #286 با نتیجهٔ FAIL و خطای 0x80076311. قانون محصول مستقل و حذف LibreCAD از مسیر آتی لازم‌الاجرا است.


---

## تشخیص دوگانهٔ خواندن XPS Glyphs Fill — 2026-12-03

- مبنای این مرحله: HEAD شاخه پیش از تغییرات `8cea8e61994828bc8a3dfda2ab3094399e50df47`؛ آخرین کد آزمایش‌شده `76b8ff42e56d35f7904915f492db844233ea15b8`؛ آخرین CI، Run #286 با نتیجهٔ **FAIL**.
- Artifact شمارهٔ `15687518872` بررسی شد. `FixedPage.xml` و `Glyphs-element.xml` مقدار `Fill="#FF000000"` را نشان می‌دهند؛ FontUri، Font Part از نوع obfuscated OpenType و required-resource relationship نیز در بسته وجود دارند. خطای PrintService برابر `0x80076311` و فایل PDL متن خالی است.
- در کد، `GetAttribute` مقدار را با `MoveToAttributeByName` و `GetValue(&raw, &length)` می‌خواند. در همان مسیر، `HasUnsupportedGlyphAttributes` صفات را با `MoveToFirstAttribute/MoveToNextAttribute` پیمایش می‌کند، اما مقدار آن‌ها را دریافت نمی‌کند.
- تغییر تشخیصی محدود در `driver-core/windows-filter/HOSACOFilter.cpp`: افزودن `GetUnqualifiedAttributeByEnumeration` برای یافتن دقیق `Fill` بدون namespace؛ کپی مقدار قبل از حرکت مجدد Reader؛ اندازه‌گیری محدود طول NUL-terminated (حداکثر 64 نویسه) و مقایسه با طول گزارش‌شدهٔ `GetValue`.
- در مسیر Glyphs، مقدار خوانده‌شده با روش قبلی و روش پیمایش صفات مقایسه می‌شود؛ در صورت اختلاف، فقط طول‌ها و حداکثر 12 واحد UTF-16 به‌صورت تشخیصی ثبت می‌شوند. مقدار مورد استفاده همچنان باید از همان validator سخت‌گیرانهٔ `#AARRGGBB` عبور کند؛ هیچ رنگ یا ورودی نامعتبر پذیرفته نمی‌شود.
- این تغییر هنوز **راه‌حل تأییدشدهٔ Glyphs نیست**؛ صرفاً تشخیص و مسیر خواندن جایگزین است. تا اجرای CI جدید، نتیجهٔ این تغییر **NOT RUN** است.
- هیچ بسته‌ای روی Windows اصلی نصب نشده؛ صف چاپ کاربر و پورت COM دست‌نخورده‌اند. تمام آزمون‌های این مرحله باید از صف مجزا و File Port در Windows Runner انجام شوند.

**نقطهٔ ادامه:** پس از Commit این تغییر، اجرای CI مربوط به همان SHA را پیگیری کن؛ ابتدا Compile/CTest، سپس Build/Sign/V3 و چاپ Glyphs روی File Port را جداگانه ثبت کن. اگر مقدار enumerated نیز طول غیرمنتظره داشت، همان HR و طول‌های گزارش‌شده را مبنا قرار بده؛ پشتیبانی Glyphs را تا تولید PDL دارای contour تأیید نکن.


---

## اصلاح escape در پیاده‌سازی تشخیصی و تفکیک Runها — 2026-12-03

- در بازبینی دستی پس از Commit قبلی مشخص شد literal پایان رشته در helper جدید به‌اشتباه با دو بک‌اسلش نوشته شده بود. این اشکال نگارشی اصلاح شد تا شرط C++ از escape استاندارد NUL با یک بک‌اسلش استفاده کند.
- Run #287، شناسهٔ `47047124317`، با SHA قبلی `b4542f4f70ed37dd46f26ce04987c7134cec6594` آغاز شده است؛ بنابراین آن اجرا snapshot دارای literal اشتباه را می‌سنجد و نتیجه‌اش اعتبار Build نسخهٔ اصلاح‌شده نیست. نتیجهٔ آن، هرچه باشد، در تاریخچه حفظ می‌شود.
- Commit اصلاحی حاضر فقط escape literal را در `HOSACOFilter.cpp` اصلاح می‌کند و این یادداشت را ثبت می‌کند. اجرای CI متصل به SHA جدید باید مرجع اعتبارسنجی نسخهٔ اصلاح‌شده باشد.
- تا PASS شدن چاپ Glyphs و تولید PDL دارای contour، این قابلیت **تأییدنشده** باقی می‌ماند. صف‌های واقعی و پورت COM کاربر تغییری نکرده‌اند.


---

## نتیجهٔ Run #287 و وضعیت اعتبارسنجی اصلاح‌شده — 2026-12-03

### Run #287 — FAIL (نسخهٔ پیش از اصلاح escape)

- Run: [#287](https://github.com/ehsanahangar/hosaco/actions/runs/47047124317)، شناسهٔ `47047124317`، SHA: `b4542f4f70ed37dd46f26ce04987c7134cec6594`.
- Core job `144049554608`: **PASS**؛ Configure، Build، CTest و بستهٔ ابزار تست همگی موفق.
- Filter/package job `144049839039`: **FAIL** فقط در step 19، `Exercise the standalone installer and file-capture print path`. WDK/SDK، پیدا کردن Visual Studio، امضای DLL/CAT، ساخت WPF smoke utility، بسته‌های V3/V4، GPDCheck، نصب‌کنندهٔ مستقل، بستهٔ PathClip و ثبت صف آزمایشی تا step 18 همگی PASS شدند.
- آزمون‌های GDI (76 بایت)، WPF/XPS (1310 بایت)، Path.Data/PathGeometry (1283 بایت) و PathFigure/Segments (706 بایت) PDL معتبر تولید کردند.
- Glyphs fixture شامل `UnicodeString=HOSACO`، `Fill="#FF000000"`، فونت `application/vnd.ms-package.obfuscated-opentype` با اندازهٔ 315524 بایت، FontUri داخلی و رابطهٔ required-resource بود؛ این موارد در Artifact تأیید شدند.
- Glyphs PDL خالی ماند. PrintService Event ID 824: HRESULT برابر `0x8007630F`؛ مرحلهٔ تشخیصی 0x630F یعنی helper پیمایش Attribute نتوانست مقدار unqualified `Fill` را با موفقیت برگرداند.
- Artifact: `HOSACO-HC630-XPS-Glyphs-Diagnostics`، ID `15691276775`، حجم 3454 بایت. شامل FixedPage.xml، Glyphs-element.xml، روابط، Content_Types، manifest و PrintService-Operational است.
- علت مهم برای تفسیر نتیجه: این Run بر commit `b4542f4` اجرا شد که در helper تازه، literal پایان رشته به‌اشتباه دو بک‌اسلش داشت. این اشکال در commit بعدی `141124c` اصلاح شده است؛ بنابراین FAIL فوق سابقهٔ معتبرِ snapshot قبلی است اما آزمون نسخهٔ اصلاح‌شده نیست.

### Run #288 — در حال اجرا (نسخهٔ دارای literal اصلاح‌شده)

- Run: [#288](https://github.com/ehsanahangar/hosaco/actions/runs/47047318475)، شناسهٔ `47047318475`، SHA: `141124c65b764b8915c9570d4d2e9936aa1c6160`.
- Core job `144050211598`: **PASS**؛ Configure، Build، CTest و بستهٔ ابزار تست همگی موفق.
- Filter/package job `144050546759`: تا آخرین مشاهده مراحل WDK/SDK، Visual Studio، certificate و Build/Sign در حال عبور بوده‌اند؛ مراحل بسته‌سازی و installer نیز تا این لحظه بدون شکست گزارش شده‌اند. Step 18، `Smoke-test native driver registration and queue creation`، در آخرین مشاهده **IN_PROGRESS** بود؛ Step 19 چاپ File-Port/Glyphs هنوز شروع نشده بود.
- Artifact Glyphs برای #288 هنوز موجود نبود. هیچ نتیجه‌ای برای مسیر Glyphs در این Run ثبت یا تأیید نشده است.

### وضعیت جاری و گام بعدی

- SHA شاخه در زمان ثبت این یادداشت: `141124c65b764b8915c9570d4d2e9936aa1c6160`.
- آخرین کد helper در `driver-core/windows-filter/HOSACOFilter.cpp` literal صحیح `L'\\0'` دارد؛ تغییر فقط خواندن Attribute و مقایسهٔ تشخیصی را هدف می‌گیرد و validator سخت‌گیرانهٔ Fill را تغییر نداده است.
- ادامه از Run #288 و step 18/19 باشد. پس از پایان، لاگ و Artifact همان Run را بخوان و مقدار HRESULT، non-empty بودن PDL و موفقیت واقعی contour را جداگانه ثبت کن. Build/Sign یا ایجاد صف به‌تنهایی PASS نهایی Glyphs محسوب نمی‌شود.
- در تمام این آزمون‌ها از Local File Port موقت GitHub Runner استفاده شده؛ COM و صف‌های چاپ رایانهٔ کاربر تغییر نکرده‌اند و هیچ فرمانی به HC-630 ارسال نشده است.


---

## نتیجهٔ Run #288 و تشخیص طول Attribute — 2026-12-03

- Run: [#288](https://github.com/ehsanahangar/hosaco/actions/runs/47047318475)، شناسهٔ `47047318475`، SHA آزمایش‌شده: `141124c65b764b8915c9570d4d2e9936aa1c6160`.
- Core job `144050211598`: **PASS** (Configure/Build/CTest و ابزار تست).
- Filter/package job `144050546759`: **FAIL** در step 19، `Exercise the standalone installer and file-capture print path`. ساخت و امضای فیلتر، بسته‌سازی، ساخت Installer، GPDCheck و ثبت صف آزمایشی PASS شدند.
- GDI (76 بایت)، WPF/XPS (1310 بایت)، Path.Data/PathGeometry (1283 بایت) و PathFigure/Segments (706 بایت) همچنان PDL معتبر تولید کردند.
- Glyphs fixture در Artifact شمارهٔ `15692165100` همان مقدار `Fill="#FF000000"`، فونت تعبیه‌شدهٔ obfuscated OpenType با اندازهٔ 315524 بایت، FontUri داخلی و required-resource relationship را دارد.
- PrintService Event ID 824 مقدار `0x80076311` (Win32 `0x6311`) ثبت کرد؛ در کد این stage دقیقاً به `XpsGlyphFillValidation::WrongLength` نگاشت شده است. پس در این نسخه، helper صفت بدون namespace را یافته و از stage 0x630F عبور کرده، اما مقدار نهایی به validator طول 9 نویسه را نداشته است. PDL مربوط به Glyphs همچنان خالی است. این هنوز **FAIL** است، نه تأیید پشتیبانی متن.
- Artifact: `HOSACO-HC630-XPS-Glyphs-Diagnostics`، ID `15692165100`، حجم 3286 بایت؛ شامل XML fixture، روابط/manifest و PrintService-Operational. Event 824 و لاگ runner شاهد شکست هستند.
- تغییر بعدی در همین فایل، فقط برای تشخیص طول سه خوانش است: Win32 error code اختصاصی `0x6DRT`، که رقم‌های hex به ترتیب طول `MoveToAttributeByName` (D؛ `F` یعنی پیدا نشد)، شمارش `GetValue` (R) و طول NUL-terminated (T) را encode می‌کنند. این کد تشخیصی موقت است و مقدار نامعتبر را قبول نمی‌کند.
- پس از این commit، Run جدید را فقط برای استخراج سه طول و تعیین علت واقعی دنبال کن؛ تا تولید PDL غیرخالی با contourهای متن، Glyphs **NOT PASS** باقی می‌ماند.

**نقطهٔ ادامه:** Build/Sign/CTest و مسیرهای برداری ثبت‌شده PASS؛ شکست محدود به مقدار Fill خوانده‌شده در مسیر Glyphs. فایل اصلی برای ادامه `driver-core/windows-filter/HOSACOFilter.cpp` و سپس چک‌پوینت حاضر است. هیچ تغییر یا فرمانی به صف چاپ/COM کاربر یا سخت‌افزار واقعی اعمال نشده است.


---

## وضعیت Run #289 پس از افزودن کدگشایی طول‌ها — 2026-12-03

- Run: [#289](https://github.com/ehsanahangar/hosaco/actions/runs/47048189879)، شناسهٔ `47048189879`، SHA کد `456dd96b45f15dd954e73fb61811d8babfb32d98`.
- Core job `144053113044`: **PASS**؛ Configure، Build، CTest و بسته‌بندی ابزار تست موفق شدند.
- Filter/package job `144053434761`: در آخرین بررسی **IN_PROGRESS**؛ در step 3، `Restore official WDK and Windows SDK NuGet packages` قرار داشت. تا این نقطه شکست ثبت نشده؛ Build/Sign فیلتر، بسته‌سازی V3 و آزمون File-Port هنوز تأیید نشده‌اند.
- کد تشخیصی فعلی در شاخه، هنگام WrongLength، خطای Win32 در قالب `0x6DRT` می‌سازد: `D` طول روش مستقیم/یا F برای not found، `R` شمارش GetValue و `T` طول NUL-terminated. این صرفاً ابزار تشخیص است؛ رنگ نامعتبر را نمی‌پذیرد.
- ادامهٔ کار از همین Run و step 3 باشد؛ پس از تکمیل Build/Sign، Event 824 را بخوان و D/R/T را از HRESULT رمزگشایی کن. اگر این Run قبل از File-Port متوقف یا لغو شد، نتیجه را **NOT RUN** ثبت کن و اجرای تازه را فقط پس از بررسی علت انجام بده.


---

## اصلاح اعتبارسنجی رنگ XPS برای دو قالب استاندارد sRGB — 2026-12-03

- Run #289: [شناسهٔ 47048189879](https://github.com/ehsanahangar/hosaco/actions/runs/47048189879)، SHA کد `456dd96b45f15dd954e73fb61811d8babfb32d98)، نتیجهٔ کلی **FAIL** در step 19؛ Core job PASS و Build/Sign فیلتر و ثبت صف آزمایشی PASS شدند.
- Artifact شمارهٔ `15691666598` بررسی شد. فایل داخل بستهٔ XPS صراحتاً `Fill="#FF000000"` را دارد، اما PrintService Event 824 با `0x80076777` ثبت شد. بر اساس کدگشایی HRESULT تشخیصی `0x6DRT`، هر سه خوانش مستقیم، GetValue و NUL-terminated مقدار 7 را گزارش کرده‌اند. این یعنی Reader در مسیر FixedPage فیلتر مقدار هفت‌نویسه‌ای را دریافت می‌کند؛ منبع OPC و stream نهایی لزوماً یکسان نیستند.
- تطبیق با XML Paper Specification، بخش 15.1.12 (sRGB Color Syntax): هر دو قالب `#RRGGBB` و `#AARRGGBB` معتبرند؛ وقتی alpha حذف شده باشد مقدار `FF` به‌صورت ضمنی فرض می‌شود. منبع: `https://www.ecma-international.org/wp-content/uploads/XPS-Standard.pdf#page=227`.
- علت کدی روشن شد: `validateXpsGlyphFill` فقط طول 9 را قبول می‌کرد و 7 را `WrongLength` رد می‌کرد. این اصلاح به‌جای تغییر XML یا دورزدن validator، انطباق دقیق آن با هر دو نحو استاندارد را انجام می‌دهد.
- تغییر در `driver-core/src/XpsGlyphRenderer.cpp`: پذیرش فقط طول‌های 7 و 9، بررسی ASCII hex برای تمام کانال‌ها، و استفاده از آلفای ضمنی `FF` برای قالب 6 رقمی. قالب 9 رقمی همچنان alpha صریح را بررسی می‌کند و alpha صفر همچنان به `FullyTransparent` رد می‌شود.
- تغییر در `driver-core/src/XpsGlyphRenderer.hpp`: اصلاح comment/API contract برای دو قالب معتبر.
- تغییر در `driver-core/tests/XpsDirectWriteFontTests.cpp`: افزودن تست‌های RGB کوتاه، سفید و سیاه، حروف کوچک، طول نامعتبر، پیشوند نامعتبر، hex نامعتبر در هر دو اندازه و حفظ ردکردن ARGB کاملاً شفاف.
- نتیجهٔ این اصلاح تا CI بعدی **NOT RUN** است؛ Run #289 همچنان FAIL تاریخی باقی می‌ماند. معیار PASS: آزمون واحد جدید موفق شود و Embedded-Glyphs File-Port به PDL غیرخالی دارای چند contour برسد.
- گام بعدی: اجرای Build/CTest و سپس Build/Sign/File-Port روی SHA جدید؛ اگر Glyphs از validator عبور کرد، خطاهای بعدی در فونت/DirectWrite/outline را جداگانه بررسی کن. پس از رفع کامل، instrumentation مربوط به `0x6DRT` و helperهای صرفاً تشخیصی حذف شوند.
- هیچ بسته‌ای روی Windows اصلی کاربر نصب نشده؛ صف‌های کاربر، COM8/COM9 و سخت‌افزار واقعی دست‌نخورده‌اند.

**نقطهٔ ادامه:** `driver-core/src/XpsGlyphRenderer.cpp` و `driver-core/tests/XpsDirectWriteFontTests.cpp`؛ سپس چک‌پوینت حاضر. مسیر محصول مستقل است و EasySIGN فقط مرجع/آزمون سازگاری خواهد بود؛ Inkcut وابستگی محصول نیست.


---

## اجرای اعتبارسنجی اصلاح دو نحو رنگ — Run #290 — 2026-12-03

- Commit کد و تست: `f5d4fc45b93f53c19878e85115d7cf5a4c17fbd4`; شاخهٔ فعال دقیقاً روی همین SHA قرار داشت.
- CI: [Run #290](https://github.com/ehsanahangar/hosaco/actions/runs/47049342850)، شناسهٔ `47049342850`، همان SHA؛ وضعیت هنگام ثبت این یادداشت **IN_PROGRESS**.
- آخرین مشاهده: Core job `144057004572` در مرحلهٔ Checkout بود؛ هنوز نتیجه‌ای برای Build/CTest و آزمون‌های جدید `XpsDirectWriteFontTests` صادر نشده است. نتیجهٔ Glyphs/File-Port نیز **NOT RUN** تا زمان عبور مراحل قبلی است.
- تغییر مورد آزمون: پذیرش استاندارد هر دو `#RRGGBB` و `#AARRGGBB` در `validateXpsGlyphFill`؛ alpha ضمنی `FF` برای RGB، بررسی تمام ارقام hex، و ردکردن ARGB شفاف.
- نقطهٔ ادامه: Run #290 را تا پایان Core Build/CTest و سپس Native Filter Build/Sign دنبال کن؛ در step 19، چاپ Embedded Glyphs روی Local File Port را بررسی کن. PASS فقط وقتی ثبت شود که PDL متن خالی نباشد و چند contour برداری معتبر داشته باشد.
- هیچ تستی روی صف اصلی یا COM9/COM8 یا سخت‌افزار کاربر انجام نشده است.


---

## بسته‌بندی مستقل V1 با شناسهٔ نصب جداگانه — 2026-12-03

### مبنای واقعی
- شاخه پیش از این تغییر روی `67d2ce71f7ea201e6557d9d591c048d7d37d7bbc` بود؛ این مرحله بر اساس نتیجهٔ Run #290 با شناسهٔ `47049342850` انجام می‌شود.
- در Run #290، Core/CTest، ساخت و امضای فیلتر، ساخت بستهٔ V3، GPDCheck، Verify فایل Setup، ثبت درایور و ایجاد صف CI موفق شدند.
- شواهد File-Port: GDI برداری ۷۶ بایت؛ WPF/XPS برداری ۱۳۱۰ بایت؛ Path.Data/PathGeometry برابر ۱۲۸۳ بایت؛ PathFigure/Segments برابر ۷۰۶ بایت.
- تنها آزمون Embedded-font XPS Glyphs شکست خورد: PDL خالی و PrintService Event 824 با کد `0x8007000D`. این قابلیت در بستهٔ تحویلی باید صریحاً unsupported اعلام شود؛ کل Run #290 همچنان FAIL باقی می‌ماند.

### تغییرات برای انتشار بستهٔ مهندسی نصب‌پذیر
- هویت Driver/Queue اصلی به `HOSACO HC-630 Independent V1` و `HOSACO HC-630 (Independent V1)` تغییر می‌کند. صف خروجی فایل `HOSACO HC-630 (File Output Test)` خواهد بود.
- هویت موازی PathClip نیز با پیشوند Independent V1 و نام File Test جدا می‌شود تا با صف‌ها/بسته‌های قبلی برخورد نکند؛ مسیر PackageRoot نسخهٔ `1.0.0` جداست.
- نام‌های LibreCAD/HYCAD از UI و Workflow جاری حذف می‌شوند؛ نصب‌کننده و درایور به نرم‌افزار CAD مشخصی وابسته نیستند.
- در همان CI، Artifact فایل Setup پس از موفقیت دروازهٔ برداری اصلی، حتی در صورت شکست آزمون مستقل Glyphs آپلود می‌شود. نتیجهٔ Job همچنان باید FAIL بماند تا شکست Glyphs مخفی نشود.
- فایل `INSTALL-INFO.txt` داخل Artifact توضیح می‌دهد: تست‌شده روی Windows 10/11 x64، امضای خودامضای تستی و نه WHQL، چهار مسیر برداری تأییدشده و محدودیت Glyphs، تصویر و brush.
- این تغییر هیچ نصب یا تغییری روی رایانهٔ کاربر ندارد؛ صف‌های موجود، Driver Store، RAW/WinPrint و COMها دست‌نخورده می‌مانند. COM9 همچنان مسدود است. اولین تست کاربر فقط در File Output انجام شود.

### وضعیت اعتبارسنجی این نسخه
- کد و Workflow تازه پس از Commit منتظر CI جدید هستند؛ فایل نصبی تا پایان CI، انتشار Artifact و بررسی Hash هنوز **تحویل‌شده محسوب نمی‌شود**.
- دامنهٔ این بسته یک نسخهٔ مهندسی نصب‌پذیر است، نه انتشار تجاری/WHQL و نه تأیید کامل متن XPS یا اتصال سخت‌افزار واقعی.


### اصلاح قبل از اجرای CI بستهٔ مستقل — 2026-12-03
- در بازبینی Diff، تورفتگی محتوای PowerShell here-string مربوط به `INSTALL-INFO.txt` اصلاح شد تا YAML Workflow معتبر باقی بماند. این اصلاح پیش از شروع تست جدید اعمال می‌شود؛ هیچ نتیجهٔ CI برای SHA قبلی فرض نشده است.

- تکمیل اصلاح تورفتگی: تمام خطوط PowerShell here-string اکنون دقیقاً هم‌سطح خطوط script در YAML هستند تا پس از حذف indent بلاک، delimiter و محتوای آن در ابتدای خط قرار بگیرند.


### نتیجهٔ Run #293 و اصلاح آزمون PathClip — 2026-12-03
- Run #293 روی SHA `b15d0306e9bb7f762e730207ba0ec395938c19cb` اجرا شد. Core/CTest، WDK restore، ساخت/امضای فیلتر، آماده‌سازی .NET، ابزار Smoke XPS، ساخت بستهٔ امضاشده، بسته‌های تشخیصی، V3 XPSDrv اصلی و GPDCheck همگی PASS شدند.
- Setup مستقل در مرحلهٔ 16 ساخته و با `--verify-package` تأیید شد؛ اما مرحلهٔ 17 (تبدیل بستهٔ جانبی PathClip) به دلیل باقی ماندن انتظار Hardware ID قدیمی `ROOT\\HOSACO_HC630_V3_SERIAL` در اسکریپت بازنام‌گذاری INF شکست خورد. Hardware ID واقعی تولیدشده برای محصول جدید `ROOT\\HOSACO_HC630_INDEPENDENT_V1` است.
- در نتیجه Smoke نصب اصلی، آزمون Glyphs و آپلود Artifact در #293 اجرا نشدند؛ هیچ فایل Setup از این Run منتشر نشد.
- اسکریپت PathClip اکنون از INF identity جدید `HOSACO_HC630_INDEPENDENT_V1` و شناسهٔ مستقل PathClip استفاده می‌کند؛ سپس CI جدید تمام مسیر اصلی Setup را اجرا می‌کند. این اصلاح فقط کنترل هویت بستهٔ جانبی را همسو می‌کند و به کد چاپ/درایور دست نمی‌زند.

---

## تحویل فایل نصب Independent V1 و نتیجهٔ Run #294 — 2026-12-03

### وضعیت CI و نصب‌کننده
- شاخهٔ hc630-standalone-driver-v1 در زمان ساخت و آزمون روی کد d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd بود؛ Run #294 شناسهٔ 47052371093 همان SHA را آزمایش کرد.
- Core build و CTest موفق شدند. در Job درایور، WDK/SDK restore، ساخت و امضای Native XPS filter/CAT، ساخت XPS smoke utility، بستهٔ V3 XPSDrv، GPDCheck، ساخت Setup و --verify-package موفق شدند.
- کنترل هویت PathClip با شناسهٔ مستقل جدید موفق شد. ثبت درایور و ایجاد صف درایور اصلی در محیط Windows CI نیز PASS شد.
- نصب‌کنندهٔ اصلی در حالت Local File Port تست شد؛ خود Setup صف HOSACO HC-630 (File Output Test) را ایجاد کرد. مسیرهای برداری GDI و WPF/XPS، Path.Data/PathGeometry و PathFigure/Segments خروجی غیرخالی ایجاد کردند. شواهد همان مسیر: GDI 76 bytes، WPF/XPS 1310 bytes، Path.Data/PathGeometry 1283 bytes و PathFigure/Segments 706 bytes.
- آزمون Embedded-font XPS Glyphs در مرحلهٔ 19 شکست خورد: PrintService Event 824 با کد 0x8007000D و PDL خالی. به همین علت نتیجهٔ کلی Run #294 برابر FAIL باقی می‌ماند؛ پشتیبانی متن/Glyphs در این Build تأیید نشده است. Raster، brush و resource-based Path.Data نیز تأیید نشده‌اند.
- با وجود شکست Glyphs، مرحلهٔ 23 آپلود Artifact نصب‌کنندهٔ مستقل با موفقیت انجام شد؛ شناسهٔ Artifact 15694250238، نام HOSACO-HC630-Setup-Windows-x64، حجم 67,775,210 بایت، URL: https://github.com/ehsanahangar/hosaco/actions/runs/47052371093/artifacts/15694250238.

### فایل محلی تحویل‌شده
- ZIP بسته از Artifact دانلود و بررسی شد: /mnt/data/HOSACO-HC630-Independent-V1-Setup.zip؛ محتویات شامل HOSACO-HC630-Setup.exe و INSTALL-INFO.txt است.
- EXE از ZIP استخراج شد: /mnt/data/HOSACO-HC630-Independent-V1-Setup.exe. فایل PE32+ x64 برای Windows است؛ اندازهٔ EXE برابر 162,518,810 بایت.
- SHA-256 فایل EXE: 3e306f267326a2e7020ef84f46e41832dbbdbbe3bb4c927e299febb9767a6369.
- SHA-256 بستهٔ ZIP: 66893510d6dbc6987ba8ba98f0c231d2cabaf6594e20571190edada0ec5577c6.
- این بسته برای Windows 10/11 x64 هدف‌گذاری شده؛ گواهی آن self-signed تستی است و WHQL/امضای تجاری نیست. ممکن است Windows نیاز به اعتماد دستی به گواهی تستی داشته باشد.
- اولین نصب/آزمون باید فقط با صف HOSACO HC-630 (File Output Test) و خروجی به فایل انجام شود. COM9 مسدود است. CI هیچ پورت COM یا سخت‌افزار واقعی را استفاده نکرده است.
- نصب روی رایانهٔ کاربر انجام نشده و صف‌ها/Driver Store/RAW/WinPrint موجود دست‌نخورده‌اند.

### وضعیت تحویل
- فایل نصب Independent V1 به کاربر تحویل شده است؛ آن را نسخهٔ مهندسی x64 با پشتیبانی تأییدشدهٔ مسیرهای برداری بدانید، نه نسخهٔ تجاری/WHQL یا نسخهٔ دارای پشتیبانی متن XPS. محدودیت Glyphs باید پیش از توسعهٔ بعدی در نظر گرفته شود.

---

## پذیرش نهایی مسیر چاپ توسط کاربر و تمرکز مرحلهٔ حرفه‌ای‌سازی — 2026-12-03

### نتیجهٔ پذیرش واقعی توسط کاربر
- کاربر اعلام کرد بستهٔ نصب‌شده را نصب کرده و با چند نرم‌افزار طراحی، از جمله FreeHand و HYCAD و برنامه‌های مشابه، آزمایش کرده و نتیجه در استفادهٔ عادی موفق بوده است.
- این اعلام کاربر به‌عنوان **پذیرش نهایی مسیر چاپ عادی در نرم‌افزارهای آزمایش‌شده** ثبت می‌شود. از این مرحله به بعد آزمون عمومی و تکراری سازگاری با همان نرم‌افزارها در اولویت نیست و نباید بی‌دلیل تکرار شود.
- این پذیرش به معنی تأیید همهٔ انواع محتوای XPS (از جمله متن تعبیه‌شده، Raster، Brush/Resource و اسناد چندصفحه‌ای) یا تأیید هر نسخه/قالب از هر نرم‌افزار نیست؛ محدودیت‌های فنی مستقل ثبت‌شده در CI تا زمان رفع کد و آزمون مربوط، همچنان در مستندات فنی باقی می‌مانند.
- مشاهدهٔ کاربر: خروجی در حالت معمولی/عادی به‌صورت آینه‌ای دیده می‌شود. این مورد به‌عنوان ایراد UX/جهت خروجی برای اصلاح در مسیر Settings و PrintTicket ثبت می‌شود؛ نباید آن را با قابلیت انتخابی Mirror اشتباه گرفت.

### الزام قطعی جهت و آینه‌ای‌بودن
- گزینهٔ چاپ عادی (Normal / بدون آینه) باید **پیش‌فرض** باشد.
- گزینهٔ Mirror / چاپ آینه‌ای باید به‌صورت انتخاب صریح کاربر در تنظیمات چاپ قابل انتخاب باشد و هیچ‌گاه پیش‌فرض نباشد.
- پیاده‌سازی باید به تنظیم واقعی چاپ ویندوز/PrintTicket و تبدیل هندسهٔ خروجی متصل شود؛ یک CheckBox صرفاً نمایشی در Control Center قابل قبول نیست.
- قبل از تغییر مختصات، محور و قرارداد مختصات XPS و HC-630 باید از کد و شواهد موجود روشن شود. به‌علت اعلام کاربر مبنی بر نهایی‌بودن آزمون چاپ، برای این مرحله آزمون عمومی/تکراری FreeHand و HYCAD برنامه‌ریزی نشود؛ اعتبارسنجی اولیه از طریق تست‌های واحد هندسه، تست PrintTicket/CI و بازبینی PDL انجام شود. هر آزمون فیزیکی تازه فقط با درخواست صریح کاربر و رعایت شرط قلم بدون تیغه مجاز است.

### محدودهٔ مرحلهٔ بعد: حرفه‌ای‌سازی پنل و تنظیمات
1. تنظیمات صفحه: اندازه‌های استاندارد و اندازهٔ سفارشی رول (عرض و طول)، جهت Portrait/Landscape، واحد mm/inch، حاشیه/ناحیهٔ قابل چاپ و پیش‌نمایش صفحه.
2. تنظیمات رسانه: نوع متریال/کاغذ فقط در حد گزینه‌هایی که سخت‌افزار یا مسیر فرمان واقعاً پشتیبانی می‌کند؛ از نمایش گزینهٔ بی‌اثر خودداری شود.
3. جهت خروجی: Normal به‌عنوان مقدار اولیه و Mirror به‌عنوان گزینهٔ انتخابی.
4. سرعت و فشار: ابتدا منبع فرمان معتبر در درایورهای قدیمی HOSACO/تعریف دستگاه و مرجع پروتکل بررسی شود. تا وقتی فرمان HC-630 و دامنهٔ ایمن آن تأیید نشده، کنترل سرعت/فشار نباید به‌صورت ظاهری یا با فرمان حدسی منتشر شود.
5. نصب‌کننده و Control Center: رابط دو‌زبانهٔ حرفه‌ای، مسیر نصب ساده و مرحله‌ای، تشخیص بسته/دستگاه، راهنمای اتصال COM و دسترسی روشن به تنظیمات چاپ؛ حفظ حالت ایمن File Output و رفتار Add-only.
6. تنظیمات باید در مسیر واقعی چاپ ذخیره و اعمال شوند؛ Control Center و Print Preferences نباید دو منبع متناقض داشته باشند.

### مرجع وضعیت کد برای این مرحله
- Control Center فعلی WinForms و self-contained است؛ بخش‌های نصب، انتخاب پورت، هشدار ایمنی و لاگ را دارد.
- دکمهٔ «تنظیم اندازه کاغذ و متریال» فعلی صرفاً پنجرهٔ استاندارد Windows Printing Preferences را باز می‌کند؛ هنوز یک پنل تنظیمات یکپارچه و پیش‌نمایش داخلی ندارد.
- تولید GPD مسیر V3 در Workflow از GPD مرجع Unidrv TTY ساخته می‌شود و PaperSize محصول با روش PAPERADD جایگزین می‌گردد؛ هر تغییر GPD باید این پایهٔ موفق، گزینهٔ استاندارد LETTER و ایجاد صف را حفظ کند.
- فیلتر فعلی HOSACOFilter.cpp در InitializeFilter، PropertyBag را نادیده می‌گیرد و در مسیر XPS هنوز PrintTicket را استخراج/اعمال نمی‌کند. تبدیل صفحه در XpsJobConverter هم PageOptions ثابت دارد (40 واحد/mm، حاشیهٔ 10mm، عرض 630mm و طول 5000mm).
- وضعیت کد مبنا: SHA نصب‌کننده و آزمون CI آخر d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd بوده است؛ مقایسهٔ فعلی شاخه نشان داد تنها commit جلوتر از آن، تغییر مستندات همین چک‌پوینت است و فایل کد/Workflow تغییر نکرده است.

### ترتیب اجرایی پیشنهادی
- اول: طراحی قرارداد تنظیمات صفحه و مسیر PrintTicket و افزودن Mirror استاندارد با مقدار پیش‌فرض None، همراه تست واحد تبدیل هندسه.
- دوم: اطمینان از اینکه تنظیم PaperSize/Orientation واقعی PrintTicket در GPD/فیلتر به هندسه منتقل می‌شود، سپس UI داخلی و Preview را به همان مدل مشترک متصل کن.
- سوم: ردیابی فرمان Speed/Force در مرجع HC-630 و فعال‌سازی فقط پس از اثبات.
- چهارم: ارتقای UX نصب و بسته‌بندی Release؛ حفظ نام صف و Driver مستقل و پرهیز از دست‌کاری صف قدیمی کاربر.

---

## پیشرفت پیاده‌سازی V1.1 — تنظیم واقعی Normal/Mirror و پنل صفحه — 2026-12-03

### تغییرات ثبت‌شده در شاخه
- `XpsJobConverter.hpp/.cpp`: گزینهٔ `PageOptions::mirrorWidth` با مقدار اولیهٔ `false` اضافه شد. تبدیل هندسه فقط وقتی گزینهٔ Mirror فعال است مختصات X را حول محور عمودی مرکز صفحه بازتاب می‌دهد.
- `XpsGeometryTests.cpp`: آزمون خودکار برای حفظ خروجی Normal در حالت پیش‌فرض و خروجی آینه‌ای فقط با فعال‌سازی صریح MirrorImageWidth اضافه شد.
- `HOSACOFilter.cpp`: استخراج `PageMirrorImage` از PrintTicket در سطوح FixedDocumentSequence، FixedDocument و FixedPage اضافه شد؛ مقدار صفحه بر سند و مقدار سند بر Sequence اولویت دارد. در صورت نبودن یا خطای خواندن تنظیم، مقدار به ارث رسیده حفظ می‌شود.
- `.github/workflows/build-windows.yml`: GPD تولیدشده، قابلیت استاندارد `PageMirrorImage` را با `None` به‌عنوان DefaultOption و `MirrorImageWidth` به‌عنوان گزینهٔ انتخابی عرضه می‌کند؛ بررسی Workflow یکتایی و مقدار پیش‌فرض را کنترل می‌کند.
- Control Center به نسخهٔ 1.1.0 ارتقا یافت؛ نام صف/درایور جدید V1.1 است تا نصب قبلی V1 دست‌نخورده باقی بماند. یک بخش مستقل «تنظیمات صفحه و چاپ» به UI اضافه شد که اندازهٔ استاندارد/رول سفارشی، Portrait/Landscape و انتخاب Normal/Mirror را به پنجرهٔ واقعی Windows Printing Preferences هدایت می‌کند.
- README کنترل‌سنتر به‌روزرسانی شد. پیش‌نمایش محتوای طرح در نرم‌افزار طراحی مبدأ باقی می‌ماند؛ Control Center سند گرافیکی بازشده را در اختیار ندارد.

### مواردی که هنوز آمادهٔ انتشار نیستند
- اجرای تازهٔ GitHub Actions برای آخرین تغییرات رابط کاربری (run #307، شناسهٔ 47068074650) در حال اجراست. Job هستهٔ Windows x64، CMake build و CTest با موفقیت پایان یافته است؛ Job ساخت/امضای فیلتر WDK هنوز کامل نشده است. تا پایان Job دوم، EXE نسخهٔ V1.1 تحویل‌شده/قابل نصب تلقی نشود.
- آزمون فیزیکی یا آزمون مجدد FreeHand/HYCAD انجام نشده و در این مرحله درخواست نمی‌شود. آزمون کاربر برای برنامه‌های آزمایش‌شده همچنان پذیرش نهایی است.
- تنظیمات نوع متریال و فرمان‌های سرعت/فشار هنوز به مرجع فرمان معتبر HC-630 متصل نشده‌اند؛ UI نباید کنترل ظاهری/بی‌اثر برای آن‌ها عرضه کند. لاگ Inkcut که speed_enabled و force_enabled را False نشان می‌دهد، به‌تنهایی پشتیبانی سخت‌افزار را اثبات نمی‌کند.
- حالت Normal اکنون مقدار پیش‌فرض PrintTicket/GPD است و هندسهٔ فعلی را بدون بازتاب اضافه حفظ می‌کند. اگر علت آینه‌ای دیده‌شدهٔ قبلی در قرارداد محور/مبدأ پایهٔ خروجی باشد، اصلاح آن مسئلهٔ جداگانه‌ای است و تا روشن‌شدن قرارداد مختصات نباید با حدس تغییر کند.
- Preview داخلی Control Center پیاده نشده است؛ پیش‌نمایش چاپ در نرم‌افزار مبدأ نمایش داده می‌شود. نصب‌کننده هنوز گواهی self-signed مهندسی دارد و انتشار عمومی/امضای تجاری محسوب نمی‌شود.

### وضعیت شاخه و CI
- آخرین commit UI: `bb50f848502d9580092e99cbd95168b8d075cd97`.
- Workflow تمیزسازی/بازسازی‌شده در commit `dc9e3148fff1244032f344bb94175381cfbbbca9` به 3,627 خط بازگشت و در بررسی مجدد فقط یک job اصلی و یک بخش PageMirrorImage در مرحلهٔ تولید GPD داشت.
- اجرای GitHub Actions مربوط به commit UI، run #307 (`47068074650`): Job `Build and test Windows core; package hardware test utility` موفق؛ Job `Build and sign XPS printer-driver test package` هنوز در حال اجرا هنگام ثبت این چک‌پوینت.
- پس از اتمام run #307، status دقیق Job ساخت/امضای فیلتر، GPDCheck، Setup و artifact V1.1 را بررسی کن. فقط artifact نسخه‌دار V1.1 در صورت وجود و موفقیت کامل آزمون‌های ضروری قابل ارائه است.

### ترتیب ادامه
1. اتمام run #307 و بررسی کامل log/steps/artifacts؛ در صورت compile/GPD failure، اصلاح همان علت و اجرای CI مجدد.
2. بازبینی اینکه Windows Preferences واقعاً گزینهٔ Normal و Mirror را نشان می‌دهد و PrintTicket در فیلتر به هندسه منتقل می‌شود؛ بدون چاپ فیزیکی.
3. تکمیل UX انتخاب اندازه، رول و جهت در چارچوب قابلیت‌های معتبر GPD/Windows؛ پیش‌نمایش طراحی در برنامهٔ مبدأ.
4. ردیابی فایل/فرمان مرجع HOSACO برای media/speed/force؛ تنها پس از اثبات، کنترل‌های واقعی به پنل اضافه شوند.
5. تکمیل نصب‌کننده و Release V1.1 پس از موفقیت CI، با حفظ V1 و صف‌های قدیمی.

---

## رفع خطای کامپایل و شواهد مرجع تنظیمات HC-630 — 2026-12-03

### نتیجهٔ بازبینی فایل‌های مرجع موجود
- بستهٔ `HOSACO-HC630-Test-Bundle-0.3.1.zip` و بستهٔ `HOSACO-HC630-Driver-0.5.3.0-Test-Package.zip` بازبینی شدند. GPDهای آن‌ها و نسخهٔ Run231 فقط Featureهای Orientation، InputBin (Roll)، Resolution و PaperSize را دارند؛ Feature نوع Media، سرعت، Force/Pressure یا Mirror در آن‌ها تعریف نشده است.
- سورس افزونهٔ ارسالی `HOSACO-HC630-Plugin-Update-0.2.9-FIX1.zip` (فایل `hosaco_inkcut/commands.py`) فقط فرمان شروع `IN;PA0,0`، حرکت مطلق `PU/PD` و پایان `PU0,0;!PG` را تولید می‌کند. در پروتکل/فرمان‌های HC-630 تعریف speed/force/pressure/media select وجود ندارد. ترجمهٔ واژه‌های Speed/Force در UI عمومی Inkcut یا مقدارهای مدل Material به معنی پیاده‌سازی این فرمان‌ها در پروتکل HC-630 نیست.
- بر همین مبنا README Control Center اصلاح شد: کنترل متریال/سرعت/فشار تا دریافت فرمان معتبر و دامنهٔ ایمن کنترلر در UI فعال نشود؛ کنترل ظاهری یا فرمان حدسی ممنوع است.

### اصلاح کامپایل Native Filter
- اجرای قبلی #307 در مرحلهٔ Build XPS filter با دو خطای `E_INVALID_DATA` در `HOSACOFilter.cpp` متوقف شد. این دو مورد به `HRESULT_FROM_WIN32(ERROR_INVALID_DATA)` اصلاح شد.
- همان Build یک هشدار C4066 در مقایسهٔ wide NUL نشان داد؛ literal اشتباه `L'\\0'` به `L'\0'` اصلاح شد تا ParseFiniteNumber واقعاً پایان رشته را بررسی کند.
- commit اصلاح HRESULT: `bf49397596a25afc0e30cf3c3eb4051b296b3e2c`؛ commit اصلاح wide NUL: `7737e3de99fe95bc2ac8221d15e461613325fae3`.

### اجرای تازهٔ CI
- اجرای تازهٔ شاخه پس از اصلاح کامپایل: run #309، شناسهٔ `47068630418`، checkout روی commit `7737e3de99fe95bc2ac8221d15e461613325fae3`.
- Job هستهٔ Windows x64 و CTest موفق است.
- در Job ساخت/امضای درایور: کامپایل `HOSACOFilter`, ساخت CAT و امضای بسته موفق؛ آماده‌سازی .NET و ابزار WPF/XPS smoke موفق؛ تولید بستهٔ V3 اصلی و بسته‌های baseline موفق؛ WDK GPDCheck موفق؛ ساخت و بررسی نصب‌کنندهٔ مستقل V1.1 موفق؛ ساخت بستهٔ جانبی PathClip Test موفق.
- هنگام ثبت این چک‌پوینت، مرحلهٔ `Smoke-test native driver registration and queue creation` هنوز در حال اجرا بود؛ آزمون file-port نصب‌کننده، بررسی نهایی مسیر چاپ، و Upload artifact V1.1 هنوز تأیید نشده‌اند. تا تکمیل run، EXE را Release نهایی اعلام نکن.
- اجرای قبلی #307 (`47068074650`) به‌دلیل E_INVALID_DATA شکست خورد و دیگر مرجع وضعیت جاری نیست؛ مرجع جاری run #309 است.

### ادامهٔ دقیق
1. اتمام run #309 و بررسی نتیجهٔ Smoke-test صف، آزمون نصب‌کنندهٔ file-port، پکیج PathClip و نتیجهٔ نهایی Job.
2. اگر آزمون embedded Glyphs شکست خورد ولی GDI/WPF vector و برنامه‌های مورد پذیرش کاربر موفق هستند، نتیجه را به‌عنوان محدودیت مستقل XPS Glyphs ثبت کن؛ آن را با آزمون موفق کاربر یکی نکن و دربارهٔ دامنهٔ پشتیبانی متن شفاف باش.
3. فقط artifact نسخهٔ مستقل V1.1 را پس از مشاهده در artifact list و بررسی نام/سایز/محتوا ارائه کن. از artifactهای V1 یا Pen-Test به‌عنوان Setup نهایی استفاده نکن.
4. سپس به UX جزئیات نصب، راهنمای تنظیم COM، و تکمیل UX اندازه/جهت بپرداز؛ هیچ فرمان speed/force یا media اختراعی اضافه نکن.

---

## بازسازی نهایی GPD و اجرای CI شمارهٔ 313 — 2026-12-03

### نتیجهٔ اجرای شمارهٔ 312
- Run #312، شناسهٔ `47070329186`، روی commit `0cda9e2ce0fdaef6ebcfe5fe761abdda283ecee4` به دلیل ParserError در اسکریپت PowerShell تولید GPD متوقف شد. لاگ نشان داد یک قطعهٔ ناقص duplicate وارد build script شده بود؛ بنابراین Run #312 هیچ نتیجهٔ معتبری دربارهٔ اثر MSxpsinc بر ایجاد صف نمی‌دهد و Setup V1.1 در آن ساخته/آپلود نشد.
- Workflow شاخه از یک نسخهٔ immutable پاک با commit `dc9e3148fff1244032f344bb94175381cfbbbca9` بازسازی شد. مراقبت شد فقط یک job، یک مرحلهٔ تولید GPD، یک GPDCheck و یک final guard باقی بماند.

### پیاده‌سازی Include با ترتیب منطبق بر فایل مرجع قدیمی
- فایل `HOSACO-HC630-Driver-x64-Test-Run231.zip` باز شد. ابتدای GPD قدیمی کاربر دقیقاً این ترتیب را دارد: `*GPDFileName`، `*Include: StdNames.gpd`، سپس `*Include: MSxpsinc.gpd` و بعد ModelName/root.
- Workflow جدید اکنون وجود `StdNames.gpd` را اعتبارسنجی می‌کند و `MSxpsinc.gpd` را دقیقاً بلافاصله بعد از StdNames و پیش از ModelName درج می‌کند؛ شمارش وجود دقیقاً یک Include را هم کنترل می‌کند. این تغییر نسبت به تلاش قبلی که Include را در ابتدای فایل می‌گذاشت، با فایل قدیمی موفق کاربر منطبق‌تر است.
- Commit اصلاح نهایی Workflow: `adcdfe24bc4b1539df1757f2bf93d6a25c8b30b0`؛ blob `5a420ccb096d856952d6c76ed6938e583b684b95`. فایل 3,644 خط است و کنترل ساختاری نشان داد workflow name، production GPD build، WDK GPDCheck و final guard هرکدام دقیقاً یک بار وجود دارند.

### اجرای جاری CI
- Run #313: شناسهٔ `47070910043`، روی commit `adcdfe24bc4b1539df1757f2bf93d6a25c8b30b0`.
- Job اول `Build and test Windows core; package hardware test utility` با موفقیت کامل شد؛ CMake build و CTest موفق‌اند.
- Job دوم `Build and sign XPS printer-driver test package` در حال اجراست. WDK/Windows SDK restore، Visual Studio locate و test-certificate setup موفق شده‌اند؛ مرحلهٔ `Build XPS filter, create CAT and sign package` در حال اجرا هنگام ثبت این چک‌پوینت است.
- پس از تکمیل، GPDCheck و سپس Smoke-test ثبت درایور/ایجاد صف V3 را بررسی کن. اگر صف ساخته نشد، از `queue-smoke-test.txt` مرحله و HRESULT دقیق را بخوان؛ بر اساس حدس تغییر دیگری انجام نده.
- اگر queue smoke و file-port print path موفق شدند، artifact list را بررسی و فقط artifact `HOSACO HC-630 Independent V1.1 standalone installer` را دانلود و محتوای آن را تأیید کن. Artifact درایور x64 یا Pen-Test package به‌تنهایی Setup نهایی نیست.

### نکات پذیرش و ایمنی (بدون تغییر)
- تست واقعی کاربر با FreeHand، HYCAD و برنامه‌های مشابه، پذیرش نهایی برای همان برنامه‌ها/کاربردهای آزمایش‌شده باقی می‌ماند؛ آزمون عمومی مجدد درخواست نشود.
- حالت Normal باید پیش‌فرض باشد و Mirror فقط با انتخاب کاربر. آزمون هندسهٔ خودکار Normal/Mirror در CI باید پاس باشد.
- تست CI فقط با NUL یا File Port باشد؛ به پورت COM و سخت‌افزار فرمان حرکتی ارسال نشود.
- MediaType، Speed و Force/Pressure تا پیدا شدن فرمان واقعی و دامنهٔ ایمن HC-630 به UI فعال اضافه نشوند. Preview سند واقعی در برنامهٔ طراحی مبدأ باقی می‌ماند؛ پنل نصب در حال حاضر فقط راه‌انداز تنظیمات واقعی ویندوز است.

---

## سازگاری اعتبارسنجی Include با CRLF و اجرای CI شمارهٔ 314 — 2026-12-03

### نتیجهٔ اجرای شمارهٔ 313
- Run #313، شناسهٔ `47070910043`، روی commit `adcdfe24bc4b1539df1757f2bf93d6a25c8b30b0`، کامپایل فیلتر و ساخت CAT را با موفقیت انجام داد؛ اما مرحلهٔ تولید GPD با پیام `The V3 XPSDrv root GPD must include MSxpsinc.gpd exactly once.` متوقف شد.
- خطا از نبودن Include نبود؛ اسکریپت آن را بعد از StdNames وارد کرده بود، ولی Pattern اعتبارسنجی `[ \t]*$` کاراکتر CR در انتهای خط CRLF را نمی‌پذیرفت. لاگ همان مرحله این تفاوت را ثابت کرد.
- Pattern به `[ \t]*\r?$` اصلاح شد؛ commit `48c31de199fe9ed2e97cf0ca56c74c23ead1c3f9`، blob `020e3312f53806266b23c0cfed19bc00f0b16db9`. این تغییر فقط اعتبارسنجی Include را اصلاح می‌کند و مدل/منطق GPD را عوض نمی‌کند.

### وضعیت اجرای شمارهٔ 314
- Run #314: شناسهٔ `47071466004`، commit `48c31de199fe9ed2e97cf0ca56c74c23ead1c3f9`.
- Job هستهٔ Windows x64 و CTest با موفقیت کامل شده است.
- Job ساخت/امضای درایور در وضعیت In Progress است؛ در آخرین بررسی، محیط WDK/SDK در حال Restore بود. نتیجهٔ تولید GPD و GPDCheck و آزمون صف هنوز معلوم نیست.
- ادامه: پس از پایان Restore، مرحلهٔ فیلتر، WPF smoke، تولید GPD، GPDCheck، build installer، queue smoke و file-port print path را به ترتیب بررسی کن. اگر Include count باز هم ناموفق شد، محتوای واقعی رشتهٔ تولیدشده و خروجی Pattern را در log ثبت کن؛ حدس نزن.
- فقط پس از موفقیت queue smoke و file-capture print path و مشاهدهٔ artifact جداگانهٔ Setup V1.1 آن را به کاربر ارائه کن.

---

## اصلاح INF برای CoreDriverSections و اجرای CI شمارهٔ 315 — 2026-12-03

### بررسی کامل نتیجهٔ CI شمارهٔ 314
- Run #314 (`47071466004`) کامل شد؛ Job هسته و CTest موفق بود. Native filter compile، CAT signing، production V3 GPD build، WDK GPDCheck و standalone installer build همگی موفق شدند.
- با وجود موفقیت مراحل بالا، `queue-smoke-test.txt` نشان داد ثبت درایور انجام می‌شود (`MajorVersion=3` و `DataFile=HOSACO-HC630-V3.gpd` دیده می‌شوند)، اما مرحلهٔ `Create V3 XPSDrv local-port queue with explicit WinPrint/RAW` با `CimException 0x80131500` شکست می‌خورد. به همین علت Smoke مسیر چاپ و آزمون فایل نصب‌کننده SKIP شده‌اند؛ artifact Setup V1.1 تولید/آپلود نشده است.
- صف‌های Microsoft Print To PDF، Microsoft IPP Class Driver، Generic/Text Only و آزمون‌های TTY isolation با INF اصلی Unidrv ساخته شدند. ماتریس Root نشان می‌دهد PAPERADD_EMPTY و PAPERADD_IN صف و GDI را می‌گذرانند. این شواهد مشکل را به تعریف بسته/INF یا GPD نهایی V3 محدود می‌کند، نه spooler عمومی ویندوز.
- بستهٔ artifact شمارهٔ 314 با نام `HOSACO-HC630-Driver-x64-Test` بررسی شد. GPD نهایی شامل `StdNames.gpd` و `MSxpsinc.gpd` است و گزینهٔ PageMirrorImage را با None پیش‌فرض دارد. GPDCheck موفق بوده است.

### تفاوت INF که اصلاح شد
- INF تولیدی قبلی `CoreDriverSections` را این‌گونه تعریف می‌کرد: GUID مربوط به Unidrv فقط `UNIDRV.OEM` را داشت؛ GUID مربوط به XPSDrv هم `XPSDRV.OEM,XPSGPD.OEM` را داشت.
- INF موفق TTY isolation نشان می‌دهد CoreDriverSections مربوط به Unidrv حداقل باید `UNIDRV.OEM,UNIDRV_DATA` را داشته باشد. راهنمای Microsoft برای XPSDrv نیز نیاز به `UNIDRV.OEM`, `XPSGPD.OEM` و `XPSDRV.OEM` را توضیح می‌دهد.
- در نتیجه Workflow اصلاح شد تا `XPSGPD.OEM` به CoreDriverSections مربوط به Unidrv (GUID F0) منتقل شود و `UNIDRV_DATA` نیز اضافه گردد؛ بخش XPSDrv (GUID F5) فقط `XPSDRV.OEM` را دارد. `CoreDriverDependencies` هر دو GUID را نگه می‌دارد.
- Commit اصلاح INF: `5d4ed3ed0ab9eeecd0b2480687b91b13d8af4a75`؛ blob Workflow `06dd340dfdc27b45f9c27fe240a3b6e8621455da`.

### وضعیت اجرای شمارهٔ 315
- Run #315، شناسهٔ `47092887620`، روی commit اصلاح INF شروع شده است.
- Job اول Windows core و CTest در حال اجرا هنگام ثبت این چک‌پوینت است. نتیجهٔ Job دوم، GPDCheck و ایجاد صف هنوز مشخص نیست.
- ادامهٔ اجباری: پایان Run #315 را بررسی کن. اگر صف V3 ساخته شد، آزمون WPF/XPS و GDI و سپس installer file-capture باید کامل اجرا شوند. اگر هنوز شکست داشت، از queue-smoke report و INF بسته artifact جدید استفاده کن؛ از روی CimException عمومی حدس نزن.

### شرط تحویل بدون تغییر
- فقط artifact جداگانهٔ `HOSACO HC-630 Independent V1.1 standalone installer` پس از موفقیت queue smoke، file-capture print path و مشاهده/بررسی Artifact list قابل تحویل است.
- تست کاربر با FreeHand/HYCAD پذیرش نهایی برای همان برنامه‌های آزمایش‌شده باقی می‌ماند؛ تست مجدد عمومی درخواست نشود.
- Normal پیش‌فرض و Mirror انتخابی باقی می‌ماند. Speed/Force/MediaType تا داشتن پروتکل معتبر فعال نشوند. CI فقط NUL/File Port داشته باشد و هیچ حرکت فیزیکی انجام ندهد.


---

## تصحیح نگاشت CoreDriverSections، هویت توسعه‌دهنده و زبان رابط — 2026-12-03

### اصلاح فنی بر اساس مقایسهٔ نمونهٔ Microsoft
- Run #315 (47092887620) نشان داد تغییر قبلی به نگاشت CoreDriverSections مشکل ایجاد صف را حل نکرد؛ ثبت درایور موفق بود، اما Create Queue با Win32 error 1003 شکست خورد. artifact آن در queue-smoke-test.txt موجود است و Setup آپلود نشده است.
- بررسی مجدد نمونهٔ نصب XPSDrv در Microsoft Learn و نمونهٔ INF مرتبط در Windows-driver-samples روشن کرد که XPSGPD.OEM نباید زیر GUID مربوط به Unidrv (F0) قرار گیرد. جای آن در گروه GUID مربوط به XPSDrv (F5) در کنار XPSDRV.OEM است. در مقابل، UNIDRV_DATA باید با UNIDRV.OEM زیر GUID F0 قرار بگیرد.
- نگاشت قبلی که در Run #315 آزموده شد، اشتباه بود؛ آن را به این نگاشت تصحیح کردم:
  CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM,UNIDRV_DATA", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"
- منابع مبنا:
  - Microsoft Learn — XPSDrv Installation: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/xpsdrv-installation
  - نمونهٔ INF با CoreDriverSections در Microsoft Windows-driver-samples discussion: https://github.com/microsoft/Windows-driver-samples/issues/539
  - Microsoft Learn — Package-Aware Print Drivers that Share Files: https://learn.microsoft.com/en-us/windows-hardware/drivers/print/package-aware-print-drivers-that-share-files
- همین تصحیح در workflow اعمال شد. Provider بستهٔ اصلی نیز به Ehsan Ahangar تغییر یافت تا نام توسعه‌دهنده در مشخصات درایور ویندوز دیده شود.

### نام توسعه‌دهنده، وب‌سایت و زبان Control Center
- در پنل پایین برنامه، Developer: Ehsan Ahangar و پیوند قابل کلیک https://ashkghalam.ir اضافه شد؛ در حالت فارسی معادل «توسعه‌دهنده: احسان آهنگر» نمایش داده می‌شود.
- رابط برنامه اکنون به‌طور پیش‌فرض انگلیسی/لاتین است. دکمهٔ «فارسی» در سربرگ، رابط را به فارسی و چیدمان راست‌به‌چپ تبدیل می‌کند؛ از حالت فارسی نیز دکمهٔ English در دسترس است.
- مشخصات فایل اجرایی شامل Company/Authors/Product/Description/PackageProjectUrl به‌روزرسانی شد. README و فایل INSTALL-INFO داخل بسته نیز نام توسعه‌دهنده، وب‌سایت و زبان پیش‌فرض را ثبت می‌کنند.
- Commit رابط: c997e64ec2dcbe786f7f04d3ee5c5d299c8f07e2؛ commit مشخصات اجرایی: f5254a126019652644c1a93ce9ec5f69a9774014؛ commit README: 38a2222961574f539d06b04d7a866c2c252e3db0؛ commit اصلاح workflow: 6eedc99995e8b50d161b6728c5f1273417759cba.

### ادامهٔ اعتبارسنجی
- بعد از commit نهایی workflow، CI جدید را بررسی کن: core build و CTest، ساخت فیلتر و بسته، GPDCheck، Driver Store registration و سپس Create Queue.
- اگر صف ساخته شد، آزمون‌های GDI و WPF/XPS و مسیر File Port را تا انتها بررسی کن؛ تنها artifact مستقل HOSACO HC-630 Independent V1.1 standalone installer پس از تکمیل همهٔ گیت‌ها قابل تحویل است.
- اگر صف همچنان شکست خورد، گزارش و INF جدید را عیناً بررسی کن. ایجاد صف بدون processor/datatype صریح را فقط به‌عنوان آزمون تشخیصی کنترل‌شده مقایسه کن؛ نتیجهٔ مورد انتظار را حدس نزن.
- قوانین ثابت باقی است: Add-only، بدون تغییر/حذف صف‌های قبلی، تست CI فقط NUL/File Port، بدون فرمان COM/حرکت فیزیکی، Normal پیش‌فرض و Mirror انتخابی؛ Speed/Force/MediaType تا تأیید پروتکل نمایش داده نشوند.


---

## نتیجهٔ CI شمارهٔ 320 و ماتریس تشخیص GPD در اجرای بعدی — 2026-12-03

### نتیجهٔ قطعی Run #320
- Run #320 شناسهٔ 47097190902 روی commit 186a17cabc5deb230c39df531eae5b89fdd12997 با conclusion=failure کامل شد.
- Build/Test هسته و CTest موفق بودند. WDK restore، ساخت XPS filter، امضای CAT، build ابزار WPF/XPS، تولید بستهٔ V3 و GPDCheck و Publish نصاب مستقل با --verify-package نیز موفق شدند.
- در آزمون زودهنگام، INF به Driver Store وارد شد و Add-PrinterDriver درایور HOSACO HC-630 Independent V1.1 را به‌عنوان Version 3 ثبت کرد؛ فایل GPD و فایل PipelineConfig و HOSACOFilter.dll در DependentFiles دیده شدند.
- اما Add-Printer برای صف اصلی V1.1 پیش از اجرای ماتریس تشخیصی با 0x80131500 / HRESULT 0x800703eb / Win32 error 1003 شکست خورد. بنابراین file-capture print test و آپلود HOSACO-HC630-Standalone-Installer انجام نشد.
- در همین اجرا صف‌های Microsoft Print To PDF و Microsoft IPP Class Driver، Generic / Text Only V3، Inbox TTY GPD Mirror و HC-630 CUSTOMSIZE PaperSize بر مبنای INF/GPD موفق TTY ساخته شدند. چند بستهٔ V3 و V4 دیگر با Add-Printer شکست خوردند.
- خلاصه: کامپایل و ثبت درایور پاس شده‌اند، اما ایجاد صف و مسیر چاپ هنوز پاس نشده‌اند. این Run artifact نصب‌کنندهٔ نهایی ندارد؛ فقط artifact تشخیصی و Pen-Test موجود است.

### تصحیح مجدد CoreDriverSections طبق نمونهٔ دقیق XPSDrv مایکروسافت
- در مرحلهٔ قبل، UNIDRV_DATA اشتباهاً به CoreDriverSections مربوط به XPSDrv اضافه شده بود. نمونهٔ رسمی XPSDrv در Microsoft Windows-driver-samples و بخش Vista+ آن، نگاشت را دقیقاً به این صورت نشان می‌دهد:
  CoreDriverSections="{D20EA372-DD35-4950-9ED8-A6335AFE79F0},UNIDRV.OEM", "{D20EA372-DD35-4950-9ED8-A6335AFE79F5},XPSDRV.OEM,XPSGPD.OEM"
- این نگاشت در INF production بازگردانده شد. Run #314 و #315 از نظر مرحلهٔ ایجاد صف شکست خورده بودند و این نگاشت را به‌تنهایی به‌عنوان علت ثابت نمی‌کنند؛ بنابراین این تصحیح برای منطبق‌شدن با مرجع است، نه ادعای رفع قطعی خطا.
- مرجع: https://github.com/microsoft/Windows-driver-samples/issues/772 (بخش INSTALL_XDSMPL_FILTERS_VISTA) و https://github.com/microsoft/Windows-driver-samples/issues/539.

### آزمون تفکیک GPD از قالب INF
- در workflow جدید، پس از ساخت صف مرجع TTY سالم، همان فایل GPD تولیدی V1.1 با دو حالت در قالب INF شناخته‌شدهٔ TTY نصب/آزموده می‌شود:
  1. FULL: GPD تولیدی عیناً، همراه MSxpsinc.gpd و PageMirrorImage.
  2. NO_XPS_MIRROR: همان GPD با حذف فقط Include مربوط به MSxpsinc.gpd و Feature مربوط به PageMirrorImage.
- هر variant با هویت مدل، INF و Catalog جدا در مسیر Driver Store موقت نصب می‌شود؛ صف و driver تشخیصی خودش را دارد و بعد از تست فقط همان اقلام پاک می‌شوند. هیچ صف یا درایور موجود کاربر در این فرایند دست‌کاری نمی‌شود.
- هدف: اگر FULL هم با INF مرجع TTY صف بسازد، بخش عمدهٔ GPD و featureها قابل قبول‌اند و تفاوت باید در نصب XPSDrv/CoreDriver pipeline بررسی شود. اگر فقط NO_XPS_MIRROR موفق شود، مسیر Print Schema / MSxpsinc / PageMirrorImage باید بازبینی شود. اگر هیچ‌کدام موفق نشوند، تفاوت در GPDهای دیگر یا feature/commandهای تولیدی است.
- Commit workflow دارای ماتریس: ecf99085c6a6ed0c56b52d508e73eb95d14ef280؛ blob 003e0711a6c496ab38426d9360b425496a4bd493.

### قوانین ثابت
- زبان نصب‌کننده انگلیسی/لاتین به‌صورت پیش‌فرض است و دکمهٔ فارسی دارد؛ Developer: Ehsan Ahangar؛ Website: https://ashkghalam.ir.
- رفتار نصب Add-only باقی می‌ماند؛ صف‌ها و درایورهای قدیمی نباید تغییر یا حذف شوند.
- تست CI فقط NUL/File Port؛ هیچ COM و هیچ فرمان حرکتی سخت‌افزاری.
- Normal بدون Mirror پیش‌فرض و Mirror انتخابی باقی می‌ماند. Speed/Force/MediaType تا اعتبارسنجی فرمان‌های واقعی HC-630 به UI اضافه نشوند.
- فقط artifact مستقل Setup پس از موفقیت queue smoke، file-port GDI/XPS capture و آزمون نصاب قابل تحویل است.


---

## نتیجهٔ ماتریس تفکیک GPD در Run #322 و اصلاح تولید GPD — 2026-12-03

### نتیجهٔ دقیق Run #322 (47106538349)
- چهار حالت با قالب INF مرجع TTY مقایسه شدند:
  - FULL (شامل MSxpsinc و PageMirrorImage): ایجاد صف شکست خورد.
  - NO_MSXPSINC (حذف فقط Include مربوط به MSxpsinc و حفظ PageMirrorImage): ایجاد صف شکست خورد.
  - NO_PAGEMIRROR (حذف فقط Feature مربوط به PageMirrorImage و حفظ MSxpsinc): ایجاد صف موفق شد.
  - NO_XPS_MIRROR (حذف هر دو): ایجاد صف موفق شد.
- نتیجهٔ دقیق: عامل شکست در این مقایسه Feature مربوط به PageMirrorImage است؛ حذف MSxpsinc به‌تنهایی مشکل را رفع نمی‌کند. این آزمون، ایجاد صف را ثابت می‌کند، نه موفقیت چاپ کامل GDI/XPS.
- هسته و CTest موفق بودند. ساخت فیلتر، امضای CAT، GPDCheck و Publish/verify نصاب نیز موفق بودند؛ اما به دلیل شکست صف اصلی XPSDrv، تست File Port نصب‌کننده و آپلود Setup V1.1 اجرا نشدند.

### اصلاح تولید GPD اصلی در commit c7215ae4c6d24d970205add0988523c8fef7478f
- منشأ Feature ناسازگار پیدا شد: workflow زمان ساخت بسته، PageMirrorImage را به GPD مرجع TTY تزریق می‌کرد.
- این Feature از GPD production V3 حذف شد؛ MSxpsinc همچنان حفظ می‌شود و گزینه‌های استاندارد Unidrv و PaperSize اختصاصی HC-630 بدون تغییر می‌مانند.
- parser مربوط به PageMirrorImage در HOSACOFilter حفظ شده تا مسیر PrintTicket جایگزین و معتبر بعداً بتواند Mirror اختیاری را فعال کند؛ در این نسخه گزینهٔ Mirror از UI تنظیمات چاپ آشکار نمی‌شود، زیرا تعریف قبلی باعث جلوگیری از ایجاد صف می‌شد. حالت عادی/بدون آینه پیش‌فرض عملیاتی است.
- ماتریس تشخیصی اصلاح شده: FULL production بدون PageMirrorImage، NO_MSXPSINC، و WITH_PAGEMIRROR فقط برای تشخیص. هیچ‌یک از آزمایش‌ها به COM یا دستگاه فیزیکی متصل نیستند.

### وضعیت Run #323
- Run #323 شناسهٔ 47109267858 روی commit c7215ae4c6d24d970205add0988523c8fef7478f اجرا شده است.
- نتیجهٔ اولیه در زمان ثبت این checkpoint هنوز در حال اجرا بود. باید ابتدا ایجاد صف اصلی، سپس تست‌های GDI و WPF/XPS و در پایان تست File Port نصاب بررسی شود.
- Setup V1.1 تنها پس از موفقیت queue smoke و چاپ capture و وجود artifact مستقل Setup قابل تحویل است.

### قوانین دائمی
- ساخت مستقل HOSACO HC-630، بدون LibreCAD؛ تطبیق با درایورهای قدیمی HOSACO و EasySIGN.
- Add-only؛ هیچ صف یا درایور موجود کاربر تغییر/حذف نمی‌شود.
- CI فقط NUL/File Port؛ هیچ COM و هیچ حرکت فیزیکی.
- حالت عادی بدون آینه؛ گزینه‌های Speed/Force/MediaType تا داشتن فرمان‌های اثبات‌شده در پروتکل نمایش داده نشوند.
- اگر تست فیزیکی در آینده لازم شد، فقط با اجازهٔ صریح و pen نصب‌شده و تیغه خارج‌شده.


---

## نتیجهٔ Run #323: اصلاح PageMirrorImage و عبور صف و چاپ برداری — 2026-12-03

### موفقیت‌های قطعی Run #323 (47109267858)
- GPD production بدون Feature ناسازگار PageMirrorImage ساخته شد؛ MSxpsinc و PaperSize اختصاصی حفظ شدند.
- ثبت Driver و ایجاد صف مستقل V1.1 روی Local File Port موفق شد.
- خود Setup از مسیر CI اجرا شد؛ لاگ نصب نشان داد درایور قبلی فقط وقتی hash همهٔ فایل‌های بسته byte-identical بود قابل استفادهٔ مجدد است؛ در تست نصب، صف جدید مستقل ساخته شد.
- چاپ Win32 GDI به PDL مخصوص HC-630 تبدیل شد: 76 bytes.
- چاپ WPF/XPS عادی به PDL تبدیل شد: 1310 bytes.
- XPS مستقیم با Path.Data/PathGeometry به PDL تبدیل شد: 1283 bytes.
- XPS مستقیم PathGeometry.Figures/PathFigure/Segments به PDL تبدیل شد: 706 bytes.
- در تمام این تست‌ها فقط Local File Port موقت استفاده شد؛ هیچ COM باز نشد و هیچ فرمان حرکتی سخت‌افزاری ارسال نشد.
- Artifact جداگانه Setup با نام HOSACO-HC630-Setup-Windows-x64 آپلود شد (Artifact ID 15722030322؛ فایل exe درون ZIP، 162,527,002 bytes). این فایل فقط engineering validation package است و با certificate موقت self-signed امضا شده؛ WHQL یا امضای تجاری نیست.
- محدودیت متن: تست XPS Glyphs با فونت جاسازی‌شده شکست خورد. PrintService کد 0x8007630B ثبت کرد؛ در HOSACOFilter این کد به مرحلهٔ DirectWrite Analyze/CreateFontFace و ERROR_NOT_SUPPORTED نگاشت می‌شود. در نتیجه در این build نباید XPS Glyphs/embedded-font text را پشتیبانی‌شده اعلام کرد.
- به دلیل شکست Glyphs، workflow اولیه Step 19 را fail کرد و تست جداگانه PathClip و artifact driver diagnostics را اجرا نکرد؛ با این حال Setup artifact از Step 23 آپلود شد.

### تغییرات ثبت‌شده پس از Run #323
- Workflow طوری تغییر کرد که Glyphs به‌صورت diagnostic-only گزارش شود و خطای شناخته‌شدهٔ آن مانع آزمایش مسیرهای برداری تأییدشده، PathClip installer و بستهٔ تشخیصی درایور نشود. گزارش نصب صریحاً Glyphs را unsupported نگه می‌دارد.
- فایل XpsDirectWriteFont.cpp حالا امضای SFNT de-obfuscated و خروجی مراحل DirectWrite Analyze را با کدهای تشخیصی متمایز 0x80076310 تا 0x80076314 ثبت می‌کند. فقط کد و مرحله ثبت می‌شود، نه محتوای فونت.
- Workflow مسیر فایل diagnostic را تصحیح کرد.

### وضعیت اجراهای بعد از Run #323
- Run #324 = 47110804198 (nonblocking Glyphs diagnostics)؛ نتیجه نیازمند بررسی.
- Run #325 = 47110995638 (DirectWrite font-stage diagnostics)؛ نتیجه نیازمند بررسی.
- Run #326 = 47111004449 (شامل تغییرات workflow و DirectWrite)؛ هنگام آخرین بررسی در مرحله Build core در حال اجرا بود.
- در ادامه فقط جدیدترین Run #326 را برای نتیجهٔ نهایی بررسی کن؛ نتایج اجراهای قبلی ممکن است بر اساس commit قدیمی‌تر باشند.

### شرط تحویل / اطلاع‌رسانی
- Setup اکنون به‌عنوان Artifact مهندسی/آزمایشی موجود است، اما برای انتشار نهایی هنوز باید اجرای #326 تست PathClip/file-port را تکمیل کند و محدودیت Glyphs به‌شکل روشن در INSTALL-INFO باقی بماند.
- تا وقتی مسیر Glyphs اصلاح نشده، ادعای پشتیبانی متن XPS ممنوع است. تست کاربر قبلی با FreeHand و HYCAD فقط برای آن برنامه‌ها و ورودی‌های آزمایش‌شده پذیرفته است و نباید تعمیم بی‌پشتوانه داده شود.


---

## نتیجهٔ Run #327 و تشخیص مستقل obfuscation فونت XPS — 2026-12-03

### نتیجهٔ Run #327
- Run #327 شناسهٔ 47113204383 روی commit 3966b37812f3804018b6bb5694dc2a48652a090f کامل شد؛ هر دو Job موفق بودند.
- Build/Test هسته و CTest، ساخت Filter، CAT signing، GPDCheck، build و verify نصاب، ایجاد صف اصلی V1.1 و File-Port install/print test موفق شدند.
- Win32 GDI به PDL (76 bytes)، WPF/XPS عادی به PDL (1310 bytes)، PathGeometry property element به PDL (1283 bytes)، PathFigure segments و PathClip test مستقل نیز در مسیرهای مربوط موفق شدند.
- Setup و Driver diagnostic و PathClip Test installer artifacts آپلود شدند.
- XPS Glyphs هنوز در فیلتر شکست داشت و PrintService 0x80076310 گزارش کرد؛ طبق کد تشخیصی، این مرحله پیش از DirectWrite و در تشخیص SFNT header رخ داده است.

### اثبات مستقل الگوریتم فونت در تست #327
- در smoke utility، XPS package fixture از فایل Arial ویندوز ساخته شد؛ بایت‌های فونت از artifact خارج نشدند.
- امضای چهار بایت اول Font Part خام: false.
- امضای چهار بایت اول پس از XOR استاندارد XPS با GUID مطابق WPF DeobfuscatingStream: true.
- پس الگوریتم مرجع GUID/XOR و فونت embedded در خود fixture معتبر است. هنوز معلوم نیست IPartBase::GetStream در فیلتر همین بایت‌های obfuscated را برمی‌گرداند یا یک نسخهٔ از قبل de-obfuscated؛ این تفاوت در کد قبلی در نظر گرفته نشده بود.

### اصلاح فیلتر در commit 7e82d28daf84c8c568350291fc6184066b389ca2
- XpsFontResourceReader اکنون ابتدا امضای SFNT stream را بررسی می‌کند.
- اگر stream از قبل دارای امضای معتبر OpenType باشد، XOR دوم انجام نمی‌شود.
- در غیر این صورت، یک بار de-obfuscation استاندارد انجام شده و امضای خروجی بررسی می‌شود؛ اگر همچنان نامعتبر باشد، کد تشخیصی 0x80076315 برگردانده می‌شود.
- یک regression vector برای GUID نمونهٔ واقعی WPF ODTTF به XpsGeometryTests.cpp افزوده شد تا ترتیب 16 بایت key دقیقاً با الگوریتم WPF مقایسه شود.
- این تغییر هنوز باید در CI شمارهٔ 328 تأیید شود.

### وضعیت Run #328
- Run #328 شناسهٔ 47114871247 روی commit 7e82d28daf84c8c568350291fc6184066b389ca2 شروع شده است.
- در آخرین بررسی، Job هسته و CTest در مرحلهٔ Build بود؛ نتیجهٔ native driver / Glyphs هنوز موجود نیست.
- شرط تحویل و محدودیت‌ها بدون تغییر باقی می‌مانند: V1.1 Setup engineering validation/self-signed است، Glyphs تا موفقیت آزمون واقعی پشتیبانی‌شده اعلام نشود؛ تست CI فقط Local File Port؛ بدون COM و حرکت سخت‌افزاری.


---

## نتیجهٔ کامل Run #330 و تأیید مسیر اصلی نصب و چاپ — 2026-12-03

### اجرای موفق Run #330
- Run #330 شناسهٔ `47116939204` روی commit `5d235e30570fd129b15d58ad08261389a699cc1e` با conclusion=success تمام شد. هر دو Job اصلی موفق بودند.
- Build هسته و CTest، ساخت XPS Filter، امضای CAT آزمایشی، WDK GPDCheck، build و verify نصاب مستقل V1.1 و ثبت V3 Driver موفق شدند.
- گزارش `queue-smoke-test.txt` نشان می‌دهد **صف اصلی V1.1 از نوع V3 XPSDrv ساخته شده** و مسیر ترکیبی GDI و WPF/XPS آن PASS است. توجه: همان گزارش برخی queueهای V4 و کنترل‌های تشخیصی فرعی را FAIL می‌زند؛ این کنترل‌ها مسیر اصلی محصول نیستند و به‌تنهایی نباید به‌عنوان شکست صف V1.1 تفسیر شوند.
- تست نصب‌کننده از طریق CI file-port با موفقیت انجام شد؛ همان Setup صف مستقل با DriverName و Port مشخص ایجاد کرد.
- خروجی‌های PDL تأییدشده روی Local File Port:
  - Win32 GDI: 76 bytes
  - WPF/XPS عادی: 1310 bytes
  - Path.Data/PathGeometry property-element: 1283 bytes
  - PathGeometry.Figures/PathFigure/Segments: 706 bytes
  - XPS Glyphs ساده BMP/LTR با فونت Arial embedded: 2648 bytes
- آزمون PathClip مستقل نیز PASS شد و هر دو مسیر GDI و WPF/XPS در فایل خروجی تولید شدند.
- PrintService/فایل Capture نشان می‌دهد سند عادی و Glyphs هر دو از مسیر `MS_XPS_PROC` عبور کرده و PDL دریافت کرده‌اند؛ در آزمون Glyphs دیگر خطای پیشین 0x8007630B وجود نداشت.
- CI فقط Local File Port موقت داشت؛ هیچ COM باز نشد و هیچ فرمان فیزیکی به HC-630 ارسال نشد.

### محدودیت‌های قطعی این Build
- XPS Glyphs فقط برای متن سادهٔ BMP/LTR با فونت OpenType embedded آزموده شده است. Complex shaping، cluster mapping، surrogate pair و متن non-BMP هنوز پشتیبانی/اعتبارسنجی نشده‌اند و باید fail-closed بمانند.
- Raster image، Brush/Resource rendering و resource-based Path.Data هنوز اعتبارسنجی نشده‌اند.
- Windows 10/11 x64 هدف‌های CI هستند؛ Windows 8/8.1 هنوز تأیید نشده‌اند.
- گواهی امضای بسته self-signed موقت CI است؛ WHQL یا امضای تجاری نیست و ممکن است Windows اعتماد صریح به گواهی را لازم بداند.
- تست فیزیکی دستگاه هنوز انجام نشده است. هیچ‌یک از نتایج File Port اثبات‌کنندهٔ حرکت/برش دستگاه واقعی نیست.

### Artifact نصب‌کننده Run #330
- Artifact مستقل: `HOSACO-HC630-Setup-Windows-x64`, ID `15725282832`.
- ZIP artifact حدود 67.8 MB؛ داخل آن `HOSACO-HC630-Setup.exe` به‌اندازهٔ 162,527,002 bytes و `INSTALL-INFO.txt` قرار دارد.
- SHA-256 فایل EXE: `a3f5d95f25235a2243b4056553553beb2f8c6d276a377f7a11b36caddb3c4776`.
- Artifactهای driver diagnostics و PathClip Test نیز به‌ترتیب ID `15725027997` و `15727236766` بارگذاری شدند.
- این Build را می‌توان engineering validation package دانست؛ به‌خاطر گواهی آزمایشی و نداشتن تست فیزیکی، نباید WHQL/commercial/physical-hardware certified معرفی شود.

### Run #331 — فقط تشخیص دقیق‌تر DirectWrite
- برای مشخص‌کردن زیرمرحلهٔ DirectWrite در خطای قبلی Glyphs، کد `XpsDirectWriteFont.cpp` در commit `9aff588f9da6004593d05c7090e0a0ce268ed3ca` تغییر تشخیصی گرفت؛ در صورت ERROR_NOT_SUPPORTED، کد HRESULT جداگانه برای DWrite factory, loader registration, custom font file reference, Analyze و CreateFontFace برمی‌گرداند. این تغییر نباید منطق موفق را عوض کند.
- Run #331 شناسهٔ `47118154189` روی همین commit شروع شد. در زمان این ثبت، core build/CTest موفق بود و Job ویندوز در مرحلهٔ Build XPS Filter/CAT signing اجرا می‌شد؛ باید نتیجهٔ نهایی آن بررسی شود تا رگرسیون احتمالی رد شود.
- Build معتبر و قابل‌استفاده تا این نقطه، artifact Run #330 است؛ تغییر تشخیصی Run #331 هنوز جایگزین آن نشده است.

### قوانین ثابت
- درایور مستقل HOSACO HC-630 بر اساس درایورهای قدیمی و EasySIGN؛ LibreCAD حذف‌شده از مسیر پروژه است.
- نصب Add-only؛ هیچ Queue یا Driver قدیمی کاربر تغییر یا حذف نشود.
- CI فقط NUL/File Port؛ هیچ COM و هیچ حرکت فیزیکی.
- حالت عادی بدون Mirror پیش‌فرض؛ گزینهٔ Mirror فعلاً از UI GPD حذف است تا مسیر سازگار آن جداگانه تأیید شود. parser PrintTicket در Filter حفظ شده است.
- Speed/Force/Pressure/MediaType تا وقتی فرمان‌ها و بازه‌های پروتکل معتبر ندارند به UI اضافه نشوند.
- زبان پیش‌فرض English/Latin با کلید فارسی؛ Developer: Ehsan Ahangar؛ Website: https://ashkghalam.ir.


---

## نتیجهٔ Run #332 و اصلاح محدودهٔ قابلیت‌های V1.1 — 2026-12-03

### اصلاح ایمنی ورودی فونت در Commit `9f866f2a1ea3f65cf6047ccb957481e778ff13e9`
- در `XpsDirectWriteFont.cpp` شرط اعتبارسنجی ورودی فونت از بررسی خالی‌بودن به بررسی حداقل طول ۴ بایت تغییر کرد؛ ورودی کوتاه‌تر از ۴ بایت پیش از خواندن امضای SFNT رد می‌شود.
- در `XpsDirectWriteFontTests.cpp` ورودی‌های ۱، ۲ و ۳ بایتی به‌عنوان regression test افزوده شدند؛ انتظار می‌رود هر سه بدون ساخت FontFace رد شوند.
- تغییر روی سرشاخهٔ تازهٔ `hc630-standalone-driver-v1` و بدون Force Push ثبت شد.

### نتیجهٔ کامل Run #332
- Run #332 شناسهٔ `47119874012` روی Commit بالا در 2026-12-03 با conclusion=success پایان یافت.
- Job هسته و تست‌های Windows x64 موفق شدند؛ CTest سه تست `ProtocolTests`، `XpsGeometryTests` و `XpsDirectWriteFontTests` را با نتیجهٔ ۳ از ۳ PASS ثبت کرد.
- Job ساخت درایور نیز موفق شد: ساخت و امضای فیلتر XPS، GPDCheck، build و verify نصب‌کنندهٔ مستقل V1.1، ثبت درایور و ایجاد صف اصلی V3 XPSDrv.
- مسیر چاپ اصلی V1.1 با Local File Port تأیید شد:
  - Win32 GDI: خروجی PDL برابر ۷۶ بایت
  - WPF/XPS عادی: خروجی PDL برابر ۱۳۱۰ بایت
  - Path.Data/PathGeometry property-element: خروجی PDL برابر ۱۲۸۳ بایت
  - PathGeometry.Figures/PathFigure/Segments: خروجی PDL برابر ۷۰۶ بایت
  - XPS Glyphs با OpenType embedded و متن ساده BMP/LTR: خروجی برداری ۲۶۴۸ بایت، شامل ۹ contour پایین‌قلم و ۲۵۰ جفت مختصات
- آزمون جداگانهٔ PathClip نیز GDI و WPF/XPS را با موفقیت به PDL تبدیل کرد.
- در ماتریس تشخیصی، ساخت صف Minimal V3 Unidrv و حالت آزمایشی WITH_PAGEMIRROR موفق نبودند؛ این‌ها صف اصلی تولیدی V3 XPSDrv نیستند. صف تولیدی V1.1 و آزمون File Port آن موفق شدند.

### تصحیح قطعی Mirror در رابط و مستندات
- GPD انتشار V1.1 عمداً Feature مربوط به `PageMirrorImage` را ارائه نمی‌کند؛ آزمون ایزوله نشان داده افزودن این Feature ساخت صف را مختل می‌کند.
- بنابراین در نسخهٔ فعلی فقط Normal/unmirrored قابل انتخاب و تضمین است؛ گزینهٔ Mirror در GPD واقعی در دسترس نیست.
- parser/کد تبدیل PrintTicket در فیلتر برای کار آینده حفظ شده، اما این به معنی وجود تنظیم Mirror قابل استفاده در نصب‌کنندهٔ فعلی نیست.
- متن Control Center و READMEها باید همین محدودیت را نشان دهند تا کاربر تصور نکند Mirror از تنظیمات واقعی قابل انتخاب است.

### EasySIGN — دو مسیر جدا
- مستند رسمی EasySIGN مدل‌های HOSACO HC 630 با پروتکل HPGL و DMPL را در لیست دستگاه‌های پشتیبانی‌شده ذکر می‌کند.
- مسیر `Windows Print` از صف چاپگر Windows استفاده می‌کند و هدف درایور مستقل V1.1 است.
- مسیر `Plotting` از پروفایل پلاتر داخلی EasySIGN و تنظیمات پورت استفاده می‌کند؛ این مسیر با تست GDI/XPS صف Windows اثبات نشده و باید جداگانه ارزیابی شود.

### Artifactهای Run #332
- نصب‌کننده: `HOSACO-HC630-Setup-Windows-x64`, artifact ID `15730475587`.
- گزارش و بستهٔ تست x64: `HOSACO-HC630-Driver-x64-Test`, artifact ID `15730785491`.
- شواهد تشخیص Glyphs: `HOSACO-HC630-XPS-Glyphs-Diagnostics`, artifact ID `15729031601`.
- بستهٔ نصب‌کننده self-signed و مهندسی است؛ WHQL یا امضای تجاری مورد اعتماد عمومی نیست.
- CI فقط Local File Port استفاده کرد؛ هیچ COM باز نشد و هیچ فرمانی به دستگاه واقعی ارسال نشد.

### محدودیت‌های تحویل
- هدف نصب‌کنندهٔ گرافیکی Windows 10/11 x64 است؛ Windows 8/8.1 در این Run تأیید نشده‌اند.
- Glyphs فقط متن سادهٔ BMP/LTR با فونت OpenType embedded را پوشش می‌دهد؛ complex shaping، cluster mapping چندکدواحدی، surrogate pair و non-BMP تأیید نشده‌اند.
- Raster image، Brush/Resource، resource-based Path.Data و تمام انواع سند XPS تأیید نشده‌اند.
- هیچ‌یک از تست‌های File Port جایگزین تست فیزیکی، تست برش یا پذیرش EasySIGN Plotting نیست.

---

## گزارش پذیرش کاربر و الزامات قطعی بستهٔ نهایی — 2026-12-03

### گزارش تست واقعی FreeHand از سوی کاربر
- کاربر اعلام کرد نسخهٔ قبلی در FreeHand با دقت مناسب چاپ کرده و از نظر دقتِ خروجی، برنامه را تأیید می‌کند.
- رفتار آینه‌ای خروجی در همان تست مشاهده شده است. این رفتار در فرآیند کاری کاربر مورد انتظار بوده، اما باید به تنظیمی قابل انتخاب تبدیل شود؛ مقدار پیش‌فرض چاپ باید **Mirror روشن** باشد و کاربر بتواند آن را خاموش کند.
- کاربر اعلام کرد در نسخهٔ تست‌شده انتخاب/تعریف اندازهٔ کاغذ یا متریال و پیش‌نمایش چاپ در دسترس نبوده است. این موارد نقص‌های بازِ محصول‌اند، نه دلیل برای تکرار آزمون دقت FreeHand.
- این پذیرش به تست واقعی گزارش‌شده توسط کاربر مربوط است؛ آن را به تمام انواع سند، تمام برنامه‌ها یا به نسخه/Artifact خاصی که صریحاً نام برده نشده تعمیم ندهید.

### نیازمندی‌های اجباری بستهٔ نهایی
1. یک فایل اجرایی نصب مستقل و کامل برای Windows x64، با نام/هویت روشن HOSACO HC-630؛ پس از نصب، صف چاپگر باید در فهرست Printerهای ویندوز و برنامه‌هایی مانند FreeHand قابل انتخاب باشد.
2. **آینه‌ای بودن پیش‌فرض خروجی** و کنترل قابل انتخاب Mirror On/Off در رابط تنظیمات؛ انتخاب باید روی خود مسیر چاپ اعمال شود، نه صرفاً یک برچسب یا پیش‌نمایش ظاهری.
3. فهرست اندازه‌های متداول به‌علاوهٔ تعریف اندازهٔ سفارشی متریال/ورق (عرض و طول بر حسب میلی‌متر)، نگه‌داری تنظیم و اعمال آن به چاپ؛ محدوده‌ها باید از حدود واقعی دستگاه تجاوز نکنند.
4. انتخاب نوع متریال/پروفایل کار (در صورت امکان). گزینه‌ای که صرفاً نام متریال را عوض کند ولی هیچ رفتار معتبر و مستندی در دستگاه ایجاد نکند، نباید به‌عنوان کنترل واقعی دستگاه معرفی شود.
5. پیش‌نمایش قابل فهم پیش از ارسال چاپ؛ باید مشخص باشد پیش‌نمایش، طرح واقعی را نمایش می‌دهد یا فقط چیدمان/ابعاد صفحه را. پیش‌نمایش صفحهٔ خالی نباید به‌عنوان پیش‌نمایش واقعی طرح فروخته شود.
6. کنترل سرعت و فشار ابزار فقط در صورتی وارد رابط شود که فرمان متناظر، واحدها و بازهٔ ایمن برای HC-630 از مستندات/درایور معتبر اثبات شده باشد. اسلایدر نمایشی یا ارسال مقدار حدسی ممنوع است.
7. رابط با زبان پیش‌فرض English/Latin و دکمهٔ فارسی؛ Developer: Ehsan Ahangar؛ Website: https://ashkghalam.ir.
8. نصب Add-only باقی بماند؛ صف‌ها/درایورهای قدیمی و پورت‌های موجود کاربر تغییر یا حذف نشوند.

### تصمیم‌های اجرایی و جلوگیری از اتلاف وقت
- تست دقت چاپ FreeHand که کاربر گزارش کرده، **پذیرفته‌شده** محسوب شود و برای اطمینان‌گیری تکرار نشود، مگر خود کاربر درخواست کند یا تغییر کد مستقیماً رفتار چاپ را تغییر دهد.
- تست‌های جانبی و تکراری، ماتریس‌های تشخیصی غیرمرتبط و تست سخت‌افزاری تازه اجرا نشوند. فقط Build/بسته‌بندی و بررسی حداقلی لازم برای تولید فایل نصب همان نسخه انجام شود.
- CI نباید COM را باز کند یا فرمان حرکتی بفرستد. تست سخت‌افزاری فقط با درخواست صریح کاربر و تمهید ایمنی جداگانه است.
- نسخهٔ V1.1 فعلی به‌تنهایی بستهٔ نهاییِ مورد درخواست نیست: رابط آن کنترل Mirror ندارد؛ افزودن مستقیم Feature استاندارد PageMirrorImage به GPD تولیدی قبلاً باعث شکست ساخت صف شده؛ و پیش‌نمایش واقعی سند در Control Center پیاده نشده است.
- GPD تولیدی فعلی فهرست استاندارد PaperSize و گزینهٔ CUSTOMSIZE دارد، ولی گزارش کاربر مبنی بر در دسترس نبودن انتخاب/تعریف اندازه باید به‌عنوان نقص تجربهٔ کاربری برطرف شود؛ وجود بلوک CUSTOMSIZE در فایل به‌تنهایی اثبات نمی‌کند کاربر در FreeHand/Windows می‌تواند آن را به‌درستی انتخاب کند.
- بررسی قبلی منبع پروتکل/درایور قدیمی، فرمان مستند سرعت/فشار/نوع متریال نشان نداده است؛ تا زمان ارائهٔ مرجع معتبر، این کنترل‌ها نباید جعل یا حدس زده شوند.

**این بخش، گزارش پذیرش و خواستهٔ صریح کاربر است و بر یادداشت‌های قدیمی‌تر همین سند دربارهٔ چاپ Normal پیش‌فرض و پذیرش‌نشدن FreeHand مقدم است.**


---

## پیاده‌سازی V1.2 بر مبنای پذیرش FreeHand — 2026-12-03

- کاربر دقت خروجی نسخهٔ قبلی از FreeHand را تأیید کرده و رفتار آینه‌ای را حالت مورد انتظار دانسته است؛ این تست پذیرش پایه پذیرفته شده و برای اطمینان‌گیری مجدد تکرار نمی‌شود.
- هدف V1.2: Mirror روشن به‌صورت پیش‌فرض و قابل خاموش‌کردن در Control Center؛ تنظیم در `%ProgramData%\HOSACO\HC-630\settings.ini` ذخیره می‌شود و XPS Filter در ابتدای هر Job آن را می‌خواند. اگر PrintTicket صریحاً PageMirrorImage داشته باشد، مقدار صریح آن همچنان اولویت دارد.
- GPD استاندارد PageMirrorImage همچنان به صف تولیدی اضافه نمی‌شود، زیرا آزمون قبلی ساخت صف را مختل کرده بود.
- Control Center: انتخاب پروفایل نامی متریال، عرض و طول سفارشی؛ ثبت فرم با Windows AddForm در Forms Database تا اندازه با نام `HC630_widthxlength` در برنامه‌هایی مانند FreeHand قابل انتخاب شود. حدود UI: عرض ۳۰ تا ۶۱۰ میلی‌متر و طول ۳۰ تا ۴۹۸۰ میلی‌متر.
- ACL پوشهٔ تنظیمات ProgramData در زمان نصب برای گروه Users به Modify محدود داده می‌شود؛ این مجوز فقط روی شاخهٔ تنظیمات HOSACO اعمال می‌شود تا Control Center عادی بتواند تنظیم Mirror را ذخیره کند و سرویس چاپ آن را بخواند.
- GPD اندازهٔ سفارشی: حداقل اندازه با حاشیهٔ ۱۰ میلی‌متری Renderer هم‌راستا می‌شود و PrintableArea فرم سفارشی با همین inset تعریف می‌گردد تا محدودهٔ نقطه‌چین FreeHand به محدودهٔ واقعی نزدیک باشد.
- GPD استاندارد: چون TTY inbox هندسهٔ PaperSize را با MasterUnits=600 می‌آورد و V3 ریشهٔ 1200 دارد، PrintableArea/PrintableOrigin/PageDimensions/CursorOrigin گزینه‌های استاندارد هنگام ساخت دوبرابر می‌شوند تا فرم‌های استاندارد با مقیاس فیزیکی درست به FreeHand ارائه شوند.
- FreeHand همان Print Preview اصلی است: File > Print، انتخاب HOSACO، Preview برای non-PostScript، انتخاب حالت Preview، drag با Hand cursor. Mirror در مرحلهٔ نهایی Filter اعمال می‌شود و ممکن است جهت تصویر در Preview نرم‌افزار را تغییر ندهد؛ این محدودیت شفاف به کاربر گفته می‌شود.
- نام متریال‌ها برچسب پروفایل کاری است و فعلاً فرمانی به کنترلر برای تغییر رفتار متریال ارسال نمی‌کند. Speed/Force/Pressure فعال نمی‌شوند تا فرمان و بازهٔ ایمن مستند شوند.
- نسخهٔ مستقل جدید با شناسه V1.2 نام‌گذاری می‌شود؛ نصب Add-only و حفاظت صف/درایور قبلی حفظ می‌شود. CI تنها برای ساخت و آزمون ضروری بسته است و به COM یا دستگاه واقعی وصل نمی‌شود.


### تکمیل ثبت اندازهٔ سفارشی روی صف چاپ — V1.2 follow-up

- ثبت فرم کاغذ از طریق `AddForm` اکنون با `OpenPrinter` روی نام صف واقعی HOSACO و دسترسی `PRINTER_ACCESS_ADMINISTER` انجام می‌شود؛ دیگر از handle عمومی print-server برای AddForm استفاده نمی‌شود.
- اگر صف فایل و صف سخت‌افزاری هر دو نصب باشند، اندازه روی هر دو ثبت می‌شود. اگر تنها یکی وجود داشته باشد، همان صف انتخاب می‌شود.
- هنگام نصب صف جدید، ابعاد سفارشی ذخیره‌شده به همان صف نیز متصل می‌شود؛ بنابراین اگر کاربر ابتدا صف File Output نصب کند و بعد صف اصلی COM را بسازد، فرم سفارشی از دست نمی‌رود.
- مسیر CI نصب File Output یک فرم ۱۰۰×۲۰۰ میلی‌متر روی صف موقت ثبت می‌کند تا API و دسترسی مدیریتی این قابلیت در همان آزمون نصب بررسی شود؛ این فقط یک فرم نرم‌افزاری است و هیچ فرمان حرکتی یا COM درگیر نیست.


---

## بازبینی واقعی شاخه و نتیجهٔ Run #337 — 2026-12-03

### وضعیت زندهٔ شاخه در ابتدای این نوبت

- شاخهٔ فعال: hc630-standalone-driver-v1
- HEAD بررسی‌شده: a284cdee795bd94d98eeb5a3e95a2c1d022a3173
- پیام Commit: fix: verify duplicate custom paper forms by exact dimensions
- چک‌پوینت پیش از این ثبت، آخرین follow-up ثبت فرم سفارشی را داشت، اما Commit اصلاح خطای duplicate form و Run #337 را ثبت نکرده بود.

### تغییر کد در Commit a284cdee

- فایل: tools/HOSACO-ControlCenter/WindowsMediaForm.cs
- خطای ERROR_FILE_EXISTS (80) که در نصب‌کنندهٔ Run #336 هنگام افزودن صف دوم ظاهر شد، اکنون همراه با ERROR_ALREADY_EXISTS (183) مدیریت می‌شود.
- پس از برخورد با فرم هم‌نام، تابع GetFormW اطلاعات فرم موجود را می‌خواند و نام، اندازهٔ فیزیکی و چهار ضلع ImageableArea را با فرم درخواستی مقایسه می‌کند.
- فرم فقط در صورت تطبیق دقیق دوباره استفاده می‌شود؛ اگر ابعاد یا حاشیهٔ چاپ متفاوت باشد، نصب‌کننده فرم موجود را overwrite نمی‌کند و با خطای روشن متوقف می‌شود.
- Run #336: FAIL در PathClip Test installer file-port test با Win32Exception (80) هنگام ثبت فرم کاغذ صف PathClip.
- این اصلاح مرحله‌ای بود و فقط WindowsMediaForm.cs را در Commit کد تغییر داد.

### نتیجهٔ قطعی Run #337

- Run: [#337 / 47148427352](https://github.com/ehsanahangar/hosaco/actions/runs/47148427352)
- SHA اجراشده: a284cdee795bd94d98eeb5a3e95a2c1d022a3173
- تاریخ: 2026-12-03؛ conclusion: **SUCCESS**
- Job هسته و تست‌های Windows x64: **PASS**؛ سه تست ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests با نتیجهٔ ۳ از ۳ PASS.
- Job ساخت درایور: Restore WDK/SDK، Build فیلتر XPS، ساخت و امضای CAT آزمایشی، GPDCheck، build و verify نصب‌کنندهٔ V1.2: **PASS**.
- صف تولیدی V3 XPSDrv در آزمون CI ثبت شد: WinPrint/RAW؛ مسیر ترکیبی GDI و WPF/XPS روی Local File Port: **PASS**.
- نصب‌کنندهٔ اصلی V1.2 در صف HOSACO HC-630 (File Output Test V1.2): **PASS**.
- نصب‌کنندهٔ ایزولهٔ PathClip با صف و هویت INF مستقل: **PASS**. این نصب دوم مسیر reuse فرم موجود را طی کرد؛ بنابراین مسیر برخورد با فرم هم‌نام و تطبیق اندازه/Printable Area نیز در CI بدون بازنویسی فرم موفق شد.
- PDLهای ثبت‌شده در آزمون نصب: Win32 GDI برابر ۷۶ بایت؛ WPF/XPS برابر ۱۳۰۹ بایت؛ Path.Data/PathGeometry برابر ۱۲۸۴ بایت؛ PathFigure/Segments برابر ۷۰۶ بایت؛ XPS Glyphs ساده BMP/LTR برابر ۲۶۴۸ بایت و شامل ۹ contour و ۲۵۰ جفت مختصات.
- تمام این تست‌ها فقط از Local File Port استفاده کردند؛ هیچ COM باز نشد و هیچ حرکت فیزیکی به HC-630 ارسال نشد.

### نتیجه‌ای که نباید با SUCCESS کلی پنهان شود

- Artifact queue-smoke-test.txt هنوز HOSACO queue smoke test: FAIL را ثبت می‌کند.
- در همان گزارش، صف V3 تولیدی و مسیر ترکیبی GDI/XPS **PASS** است. شکست‌های باقی‌مانده در ماتریس تشخیصی شامل صف HOSACO V4، صف‌های V3 Unidrv بدون Hardware ID/Generic/Minimal، و کنترل GDI روی Unidrv با CUSTOMSIZE است.
- Workflow conclusion=SUCCESS را بر اساس Gate مسیر اصلی V3 XPSDrv صادر می‌کند. شکست V4/Unidrvها باید حفظ شود، اما نباید به‌جای نتیجهٔ مسیر تولیدی V3 گزارش شود.
- V4 و Unidrv تشخیصی محصول انتشار V1.2 نیستند؛ در این مرحله بازگشت به آن ماتریس‌ها اولویت ندارد مگر شواهد جدید نشان دهد به مسیر V3 تولیدی لطمه می‌زنند.

### Artifactهای Run #337

- Setup: HOSACO-HC630-Setup-Windows-x64، ID 15748523543، ZIP SHA-256: 1473cc57bb92e19c997c311e3bad6486668074b08c3685fa93fb272355c38cf6.
- گزارش و بستهٔ درایور: HOSACO-HC630-Driver-x64-Test، ID 15747278691، ZIP SHA-256: 0716e85aa1ff0263ca24575ca6b028cf108b7f7da7ae51df644dd6f9032f1a47.
- نصب‌کنندهٔ PathClip: HOSACO-HC630-PathClip-Test-Setup-Windows-x64، ID 15746898955، ZIP SHA-256: 7b6d624ee236d1bea0a3172ff2bc47e3b986d4c8decee30b1de1517c212f156c.
- تشخیص Glyphs: ID 15748258868.
- ابزار تست قلم: HOSACO-HC630-Pen-Test-Windows-x64، ID 15746318224.
- Setup V1.2 در Artifact، فایل HOSACO-HC630-Setup.exe به‌اندازهٔ ۱۶۲٬۵۵۱٬۵۷۸ بایت و فایل INSTALL-INFO.txt دارد.
- گواهی بسته self-signed آزمایشی است؛ WHQL/تجاری نیست. Windows 10/11 x64 در CI هدف بوده‌اند؛ Windows 8/8.1 تأیید نشده‌اند.

### تصحیح گزارش بسته

در Artifact Run #337 دو متن قدیمی شناسایی شد: BUILD-REPORT-FA.txt هنوز Control Center/Setup 1.0.0 را نام می‌برد و BUILD-PACKAGE-FA.txt قالب V4 را به‌اشتباه در سطح بستهٔ کلی توضیح می‌دهد. این متن‌ها باید اصلاح شوند تا V4 فقط diagnostic template معرفی شود و Setup واقعی V1.2/V3 XPSDrv باشد. این نقص مستنداتی به معنی شکست باینری Setup نیست؛ INSTALL-INFO.txt در همان Artifact هویت V1.2 را درست ثبت کرده است.

### کارهای باز و اولویت فعلی — پس از ثبت مستندات

1. اصلاح READMEها، Roadmap و توضیحات Build برای یکسان‌شدن هویت V1.2 و تفکیک روشن V3 تولیدی از V4/Unidrv تشخیصی در Commit `2fd796e05988f287fdbc02917104b85a1314ff0c` انجام شد.
2. GitHub Actions Run #338 روی Commit مستندات با نتیجهٔ نهایی **SUCCESS** تکمیل شد؛ فایل نصب جدید از Artifact آن دریافت و SHA-256 آن از روی باینری واقعی محاسبه شد.
3. بستهٔ V1.2 برای تحویل در حالت اولیهٔ **File Output Test** آماده است؛ نصب اولیه باید بدون انتخاب یا باز کردن COM انجام شود.
4. روی رایانهٔ کاربر، نمایش PaperSize سفارشی در FreeHand و چیدمان/Preview را فقط پس از نصب امن File Output بررسی کن. کاربر دقت چاپ FreeHand نسخهٔ قبلی را تأیید کرده؛ تست دقت برای اطمینان‌گیری تکرار نشود.
5. نصب صف سخت‌افزاری و هر حرکت فیزیکی HC-630 فقط با تأیید صریح کاربر و در حالت قلم بدون تیغه انجام شود.
6. EasySIGN Plotting مستقیم، WHQL/امضای تجاری، Windows 8/8.1 و پشتیبانی عمومی Raster/Brush/complex text همچنان تأییدنشده‌اند.

### نقطهٔ ادامهٔ دقیق

بعد از اصلاح مستندات، گام بعدی در سطح محصول **آزمون نصب V1.2 در حالت File Output روی PC کاربر** است؛ نه بازگشت به V4، نه تکرار ماتریس‌های Unidrv و نه تکرار تست دقت قبلی FreeHand. فایل‌های مرتبط برای بازبینی بعدی:

- tools/HOSACO-ControlCenter/MainForm.cs — رابط، Mirror، رسانه و راهنمای Preview
- tools/HOSACO-ControlCenter/WindowsMediaForm.cs — ثبت/تطبیق فرم سفارشی
- driver-core/windows-filter/HOSACOFilter.cpp و driver-core/src/XpsGeometry.cpp — پردازش Job و هندسهٔ XPS



### ثبت Commit مستندات و وضعیت Run #338 — 2026-12-03

- Commit مستندات: `2fd796e05988f287fdbc02917104b85a1314ff0c`، پیام: `docs: sync V1.2 release status and record Run 337`.
- فایل‌های همگام‌شده: `.github/workflows/build-windows.yml`، `driver-core/package-template/BUILD-PACKAGE-FA.txt`، `driver-core/README-FA.md`، `driver-core/README-HOSACO-HC630-FA.md`، `tools/HOSACO-ControlCenter/README.md`، `driver-core/DRIVER-ROADMAP-FA.md` و همین چک‌پوینت.
- هدف اصلاحات مستنداتی: قالب V4 فقط diagnostic معرفی شود و Setup/صف جاری V1.2 مبتنی بر V3 XPSDrv معرفی گردد؛ نتیجهٔ داخلی FAIL در ماتریس تشخیصی از PASS مسیر تولیدی V3 تفکیک شود؛ نسخهٔ Control Center و حدود پشتیبانی Windows نیز دقیق شوند.
- Run #338: [47152950286](https://github.com/ehsanahangar/hosaco/actions/runs/47152950286)، SHA: `2fd796e05988f287fdbc02917104b85a1314ff0c`.
- وضعیت در زمان این ثبت: **IN_PROGRESS**؛ Job هسته پس از checkout در مرحلهٔ Configure x64 build است؛ هنوز conclusion نهایی یا Artifact تازه وجود ندارد.
- مسیر CI با تغییر فایل Workflow فعال شده است؛ تغییرات صرفاً مستنداتی/گزارشی هستند و تغییری در کد درایور ایجاد نکرده‌اند. نتیجهٔ Run #338 باید قبل از اعلام نهایی بسته ثبت شود.


### تکمیل نهایی Run #338 و تأیید بستهٔ V1.2 — 2026-12-03

- Run: [#338 / 47152950286](https://github.com/ehsanahangar/hosaco/actions/runs/47152950286)
- SHA اجراشده: `2fd796e05988f287fdbc02917104b85a1314ff0c`
- وضعیت نهایی: **SUCCESS**؛ هر دو Job با conclusion=success پایان یافتند.
- Job هسته: سه تست `ProtocolTests`، `XpsGeometryTests` و `XpsDirectWriteFontTests`، نتیجه **3/3 PASS**؛ total CTest: 0.22 sec.
- Job درایور: Restore رسمی WDK/SDK، ساخت و امضای فیلتر XPS، ساخت ابزار WPF/XPS، تولید بسته V3 XPSDrv، GPDCheck، build و verify نصب‌کننده، ثبت صف و آزمون File Output، آزمون PathClip و upload Artifactها: **PASS**.
- مرحلهٔ شرطی Fail Workflow در پایان **SKIPPED** بود، چون شرط fail فقط در صورت ناموفق‌بودن هر دو مسیر V4 و V3 فعال می‌شود؛ نتیجهٔ نهایی Run همچنان SUCCESS است.

#### Artifactهای قابل دریافت Run #338

- نصب‌کننده: `HOSACO-HC630-Setup-Windows-x64`، Artifact ID `15749994057`، ZIP size: 67,771,895 bytes، [دانلود از GitHub Actions](https://github.com/ehsanahangar/hosaco/actions/runs/47152950286/artifacts/15749994057).
- بستهٔ شواهد درایور: `HOSACO-HC630-Driver-x64-Test`، Artifact ID `15749554360`، ZIP size: 2,331,344 bytes، [دانلود از GitHub Actions](https://github.com/ehsanahangar/hosaco/actions/runs/47152950286/artifacts/15749554360).
- نصب‌کنندهٔ تشخیصی PathClip: `HOSACO-HC630-PathClip-Test-Setup-Windows-x64`، Artifact ID `15749572305`، ZIP size: 67,949,185 bytes.
- بستهٔ Pen Test: Artifact ID `15751340840`، فقط ابزار/بستهٔ آزمایشی است و به معنی تأیید حرکت سخت‌افزاری نیست.

#### راستی‌آزمایی باینری نصب‌کننده

- ZIP نصب‌کننده از GitHub دریافت و باز شد؛ درون آن `HOSACO-HC630-Setup.exe` و `INSTALL-INFO.txt` موجود بود.
- اندازهٔ EXE: **162,551,578 bytes**.
- SHA-256 واقعی EXE در Artifact Run #338: `5009fbef994ede1a2c107526aab3ac821652f69c783552ec7363af289750445f`.
- SHA-256 فایل EXE در Artifact قبلی Run #337: `9f9e9b6b0e29f2e43310521b04361fdb2a31f6601d7870d2eacc0cd1ff113b0e`. این دو فایل باینری متفاوت‌اند؛ هش قدیمی نباید برای فایل Run #338 استفاده شود.
- SHA-256 ZIP نصب‌کنندهٔ Run #338: `b5f95630397bb3eec4553fe9f552c403797abec95c0d45b9c282e2a0d71e123f`.
- BUILD-PACKAGE-FA.txt داخل بستهٔ Run #338 اصلاح شده و V4 را صریحاً قالب قدیمی تشخیصی معرفی می‌کند؛ BUILD-REPORT-FA.txt نیز Control Center 1.2.0 و Setup V1.2 را ثبت می‌کند.
- INSTALL-INFO.txt داخل بسته، Developer، وب‌سایت، English default/Persian toggle، صف‌های V1.2، File Output امن، COM9 block و test-signing بودن بسته را ثبت کرده است.

#### تفکیک نتایج CI که باید حفظ شود

- صف تولیدی V3 XPSDrv با `WinPrint/RAW`: **PASS**.
- مسیرهای واقعی GDI و WPF/XPS از صف تولیدی V3 روی Local File Port: **PASS**.
- گزارش `standalone-installer-smoke.txt`: نصب Setup V1.2، مسیرهای Path.Data/PathGeometry، PathFigure/Segments و Glyphs محدود **PASS**.
- گزارش `pathclip-test-installer-smoke.txt`: نصب‌کنندهٔ مستقل PathClip و چاپ GDI/WPF روی Local File Port **PASS**.
- گزارش `queue-smoke-test.txt` هنوز `HOSACO queue smoke test: FAIL` دارد، چون آزمون‌های تشخیصی V4 و چند حالت V3 Unidrv شکست دارند. در همان گزارش، صف اصلی V3 و مسیر ترکیبی GDI/XPS **PASS** هستند. به‌خصوص کنترل Unidrv مخصوص CUSTOMSIZE شکست خورده، درحالی‌که مسیر چاپ CUSTOMSIZE از صف تولیدی V3 XPSDrv در آزمون ترکیبی موفق ثبت شده است. این شکست تشخیصی را حذف یا با PASS مسیر محصول مخلوط نکن.
- CI فقط Local File/NUL Port استفاده کرده؛ هیچ COM باز نشده و هیچ حرکت فیزیکی به HC-630 ارسال نشده است.

#### وضعیت تحویل و گام بعدی

- بستهٔ نصب V1.2 از نظر Build، ثبت Driver Store/صف آزمایشی، عبور Job چاپ فایل‌محور و تست تکرار فرم کاغذ در CI آمادهٔ ارائه است.
- این نتیجه، نصب روی رایانهٔ اصلی کاربر یا کارکرد سخت‌افزار واقعی را اثبات نمی‌کند.
- اقدام بعدی: ارائهٔ فایل EXE و ZIP Run #338؛ نصب اولیه فقط در حالت **File Output Test V1.2**، بدون COM و بدون تغییر صف‌های موجود. سپس کاربر می‌تواند نمایش Paper Size سفارشی و Preview/placement را در FreeHand بررسی کند.
- نصب صف سخت‌افزاری و هر تست حرکتی فقط با تأیید صریح کاربر، قلم نصب‌شده و تیغهٔ خارج‌شده مجاز است.



---

## ثبت پذیرش نهایی کاربر و انتشار V1.2 — 2026-12-03

### تأیید عملی صریح کاربر
- کاربر صریحاً تأیید کرد که هنگام آزمایش واقعی، دستگاه پاسخ داده و چاپ انجام شده است؛ حرکت هد و ترسیم درست بوده و او نتیجه را پذیرفته است.
- این تأیید به‌عنوان **پذیرش عملی سخت‌افزار توسط کاربر** ثبت می‌شود. از این مرحله، حرکت هد و صحت ترسیم برای همان دستگاه، اتصال، تنظیمات و کارهای آزمایش‌شده مانع انتشار نیستند.
- کاربر درخواست کرده است بر مبنای همین پذیرش، فایل نهایی تولید و عرضه شود. بنابراین مجوز انتشار نسخهٔ نهایی V1.2 صادر شده است؛ آزمون فیزیکی تکراری یا درخواست تأیید مجدد لازم نیست.
- دامنهٔ این پذیرش به پیکربندی و کارهایی محدود است که کاربر واقعاً آزمایش کرده؛ از آن پشتیبانی تضمینی همهٔ برنامه‌ها، همهٔ اندازه‌ها، همهٔ فونت‌ها، Raster/Brush یا تمام امکانات برش نتیجه نگیرید.

### تغییرات بسته‌بندی نهایی
- فایل `INSTALL-INFO.txt` در گردش ساخت به‌روزرسانی شد تا پذیرش واقعی گزارش‌شده توسط کاربر را ثبت کند و آن را از تست‌های CI تفکیک کند.
- عددهای PDL در اطلاعات نصب با لاگ واقعی Run #338 همسان شدند: GDI برابر ۷۶ بایت، WPF/XPS برابر ۱۳۰۹ بایت، Path.Data/PathGeometry برابر ۱۲۸۴ بایت، و PathFigure/Segments برابر ۷۰۶ بایت.
- آزمون Embedded-font XPS Glyphs در Run #338 برابر ۲۶۴۸ بایت و محدود به متن سادهٔ BMP/LTR با فونت embedded است؛ complex shaping، cluster mapping، surrogate pair و non-BMP همچنان خارج از محدودهٔ تأیید هستند.
- گواهی درایور همچنان Test-Signed / Self-Signed است؛ انتشار این نسخه به معنی WHQL، امضای تجاری یا اعتماد پیش‌فرض گواهی در Windows نیست.
- CI همچنان فقط با NUL/Local File Port کار می‌کند و هیچ COM یا حرکت سخت‌افزاری را اجرا نمی‌کند. تأیید فیزیکی دستگاه، گزارش کاربر است و به‌اشتباه به CI نسبت داده نمی‌شود.
- شکست‌های تشخیصی V4 و Unidrv در گزارش Run #338 حذف یا پنهان نشده‌اند؛ آن‌ها مسیر تولیدی V3 XPSDrv را تغییر نمی‌دهند و جزو بستهٔ انتشار V1.2 نیستند.

### هویت انتشار
- نام انتشار: **HOSACO HC-630 Independent Driver V1.2 — Final User-Accepted Release**
- معماری بسته: Windows x64؛ Windows 10/11 در CI اعتبارسنجی شده‌اند. Windows 8/8.1 هنوز اعتبارسنجی نشده‌اند.
- توسعه‌دهنده: Ehsan Ahangar؛ وب‌سایت: https://ashkghalam.ir
- زبان رابط: English/Latin پیش‌فرض، همراه با امکان انتخاب فارسی.
- نصب Add-only است و نباید صف‌ها، درایورها یا پورت‌های قبلی کاربر را حذف یا تغییر دهد.
- COM9 همچنان ممنوع/مسدود است. آزمون‌های فایل‌محور برای بررسی آفلاین خروجی موجودند.

### گام بعد
- گام فنی پروژه از «اثبات حرکت هد و ترسیم» به «تحویل نسخهٔ نهایی و دریافت گزارش‌های احتمالی کاربر برای اصلاحات بعدی» تغییر می‌کند.
- هر اصلاح احتمالی آینده باید در نسخه/شمارهٔ ساخت جدید انجام شود؛ فایل V1.2 این نقطهٔ انتشار حفظ شود و بدون درخواست کاربر بازنویسی یا جایگزین نشود.


---

## نتیجهٔ ساخت انتشار نهایی V1.2 — Run #340 — 2026-12-03

### CI نهایی
- Run: [#340 / 47163139861](https://github.com/ehsanahangar/hosaco/actions/runs/47163139861)
- Commit اجراشده: `93d5ad833a86aff223e03a39a886ba5160bcc040`
- نتیجهٔ کلی GitHub Actions: **SUCCESS**
- Job هسته و تست‌های Windows x64، شناسهٔ `144455861187`: **SUCCESS**؛ سه تست ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests همگی PASS؛ نتیجهٔ CTest برابر ۳ از ۳ و صفر تست ناموفق.
- Job ساخت/امضای درایور و ساخت نصب‌کننده، شناسهٔ `144456719469`: **SUCCESS**؛ Build/Sign، GPDCheck، Setup V1.2، نصب فایل‌محور، مسیرهای GDI/XPS، Path.Data، PathFigure و Glyphs محدود موفق شدند.
- مسیر تولیدی V3 XPSDrv: صف اصلی و مسیر ترکیبی GDI و WPF/XPS **PASS**. دروازهٔ Workflow بر اساس همین مسیر اصلی موفق بوده است.

### نتایج فایل‌محور واقعی همین Run
- Win32 GDI: PDL برابر ۷۶ بایت.
- WPF/XPS: PDL برابر ۱۳۰۹ بایت.
- XPS Path.Data/PathGeometry: PDL برابر ۱۲۸۴ بایت.
- XPS PathFigure/Segments: PDL برابر ۷۰۶ بایت.
- Embedded-font XPS Glyphs سادهٔ BMP/LTR: PDL برابر ۲۶۴۸ بایت و PASS؛ این نتیجه پشتیبانی متن پیچیده، shaping، cluster mapping یا non-BMP را ثابت نمی‌کند.
- این آزمون‌ها صرفاً روی NUL/Local File Port بوده‌اند؛ CI هیچ COM یا حرکت فیزیکی اجرا نکرده است.

### گزارش محدودیت تست تشخیصی
- فایل `queue-smoke-test.txt` همچنان `HOSACO queue smoke test: FAIL` دارد؛ شکست‌های ماتریس تشخیصی V4/Unidrv و بعضی کنترل‌های GDI باقی‌اند.
- هم‌زمان در همان گزارش، `V3 XPSDrv Win32 GDI pipeline: PASS`، `V3 XPSDrv WPF/XPS pipeline: PASS`، و مسیر ترکیبی تولیدی V3 **PASS** است. شکست‌های diagnostic نباید پنهان شوند و نباید به‌جای نتیجهٔ مسیر اصلی V3 گزارش شوند؛ V4/Unidrv تشخیصی جزو بستهٔ انتشار نیستند.

### Artifact انتشار نهایی
- Artifact: `HOSACO-HC630-Setup-Windows-x64`
- Artifact ID: `15753869212`
- ZIP size: 67,771,843 bytes
- ZIP SHA-256: `9c8e96ce4e966b89d579c93cd4dd272bffbf30a7ea2efb4abe7afd3d2960dcc6`
- فایل نصب داخل ZIP: `HOSACO-HC630-Setup.exe`
- EXE size: 162,551,578 bytes
- EXE SHA-256: `adadd69b42069e4490d2acb70b1cb1c9923f2205b7f089b5a1e28146ab7b0c07`
- `INSTALL-INFO.txt` اکنون صریحاً انتشار V1.2 با پذیرش عملی کاربر را ثبت می‌کند و اعداد PDL آن با لاگ Run #340 همسان هستند.
- گواهی همچنان Self-Signed/Test-Signed است؛ نه WHQL و نه گواهی تجاری. CI Windows 10/11 x64 را پوشش می‌دهد؛ Windows 8/8.1 هنوز تأیید نشده‌اند.

### وضعیت تحویل
- نسخهٔ V1.2 برای تحویل نهایی بر اساس پذیرش سخت‌افزاری گزارش‌شدهٔ کاربر آماده و بستهٔ Run #340 به‌عنوان Artifact مرجع انتشار ثبت شد.
- تأیید هد و ترسیم، پذیرش واقعی کاربر است؛ CI به‌اشتباه به‌عنوان تست سخت‌افزار معرفی نمی‌شود.
- گام بعد فقط دریافت گزارش اشکال احتمالی کاربر است. هر اصلاح آینده باید به‌صورت نسخهٔ جدید ثبت شود و Artifact نهایی V1.2 دست‌نخورده بماند.


---

## پیاده‌سازی Control Center 1.2.1 و آزمون نصب مجدد — در انتظار CI — 2026-12-03

### علت اصلاح
- کاربر تصویر رابط قبلی را فرستاد که در آن پیام PowerShell خام و طولانی و خطای `Refusing to modify an existing printer queue: HOSACO HC-630 (Independent V1.2)` دیده می‌شد.
- علت چیدمان نامناسب در زبان فارسی نیز فعال‌بودن `RightToLeftLayout` برای کل فرم بود که محتوا را به‌صورت کامل mirror می‌کرد و پنجره را در سمت راست محدود نشان می‌داد.
- کاربر تأکید کرد که بستهٔ بعدی نباید یک نسخهٔ تست مستقل یا با عنوان آزمایشی باشد؛ بنابراین Control Center اصلی و پروژهٔ درایور واقعی اصلاح می‌شوند، نه یک نمونهٔ نمایشی جداگانه.

### تغییرات Commit
- Commit: `06df4f4ce4c6ec00a8ee01bc2907bea48332959d`
- Control Center version از 1.2.0 به **1.2.1** افزایش یافت؛ شناسه و معماری درایور چاپ همچنان Independent V1.2 / V3 XPSDrv است.
- فرم به اندازهٔ اولیهٔ 1180×900 و حداقل 980×740 ارتقا یافت؛ عرض گروه‌ها، ردیف‌های تنظیمات و گزارش Diagnostics با اندازهٔ پنجره تطبیق داده می‌شود.
- کل پنجره دیگر با RTL mirror نمی‌شود؛ فقط ترتیب و جهت متن/گروه‌های فارسی به‌صورت جداگانه RTL می‌شود.
- وضعیت صف HOSACO هنگام راه‌اندازی بررسی و driver/port موجود نمایش داده می‌شود؛ پورت صف موجود در صورت موجودبودن و مجازبودن در فهرست COM انتخاب می‌شود.
- اگر صف موجود با DriverName، PortName، PrintProcessor=WinPrint و Datatype=RAW مورد انتظار مطابقت کند، نصب‌کننده آن را بدون تغییر صف یا پورت دوباره استفاده می‌کند.
- اگر نام صف موجود باشد اما درایور/پورت/processor/datatype دیگری داشته باشد، نصب‌کننده توضیح می‌دهد و صف موجود را دست‌نخورده باقی می‌گذارد.
- نصب‌کننده در اجرای مجدد نباید یک صف همسان را به‌عنوان خطا رد کند؛ آزمون CI جداگانه باید Setup را دوبار پشت سر هم با همان صف و همان Local File Port اجرا کند و حفظ دقیق driver/port/WinPrint/RAW را بررسی کند.
- پیام‌های PowerShell در رابط به پیام کوتاه محلی‌سازی‌شده تبدیل می‌شوند؛ جزئیات فنی در `%ProgramData%\HOSACO\HC-630\Logs\ControlCenter.log` ثبت می‌شوند.
- رابط عمومی دیگر صف File Output Test را به‌عنوان گزینهٔ اصلی نمایش نمی‌دهد؛ مسیر File Port فقط برای CI داخلی نگه داشته می‌شود.
- دکمهٔ تست حرکتی مجدد از رابط انتشار حذف شد؛ پذیرش واقعی حرکت هد و ترسیم از سوی کاربر قبلاً ثبت شده است و آزمون سخت‌افزاری تکرار نمی‌شود.
- گواهی همچنان self-signed محلی و غیر-WHQL/تجاری است؛ UI به‌جای برچسب «نسخهٔ تست»، ضرورت اعتماد به گواهی محلی را شفاف توضیح می‌دهد.

### وضعیت فعلی
- اصلاحات فوق روی MainForm.cs و HOSACO.ControlCenter.csproj اعمال و Commit شده‌اند.
- گردش ساخت باید INSTALL-INFO، BUILD-REPORT، README و CI را با Control Center 1.2.1 همسان کند.
- معیار پذیرش بعدی: Windows x64 build/CTest موفق؛ ساخت و امضای بستهٔ V3؛ نصب‌کردن Setup در CI روی Local File Port؛ اجرای دوبارهٔ Setup روی همان صف بدون تغییر Port/PrintProcessor/Datatype؛ سپس GDI/XPS/PathGeometry/PathFigure/Glyphs مسیرهای قبلاً موفق.
- تا پایان CI و بررسی هش/محتویات Artifact، فایل اجرایی جدید برای دانلود عرضه نشود. این بخش در انتظار Run بعدی است.


---

## انتشار Control Center 1.2.1 و آزمون پذیرش نصب مجدد — Run #343 — 2026-12-03

### CI نهایی
- Run: [#343 / 47171502551](https://github.com/ehsanahangar/hosaco/actions/runs/47171502551)
- Commit اجراشده: `e7e072578262ce22a210c023fa8a1fa40f8c7dc7`
- نتیجهٔ GitHub Actions: **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Job هسته و تست‌های Windows x64، شناسهٔ `144485803891`: **SUCCESS**؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests برابر ۳ از ۳ PASS و صفر تست ناموفق.
- Job ساخت/امضای درایور و ساخت/آزمون Setup، شناسهٔ `144486756840`: **SUCCESS**؛ ساخت/امضای فیلتر V3، GPDCheck، build و verify نصب‌کننده، ثبت صف آزمایشی، آزمون نصب و مسیرهای چاپ فایل‌محور موفق شدند.

### تأیید مستقیم رفع خطای نصب مجدد
- Setup برای نخستین بار صف موقت CI را با File Port ساخت.
- سپس همان فایل اجرایی، با همان نام صف و دقیقاً همان Local File Port، بار دوم اجرا شد.
- گزارش دوم: `Existing HOSACO queue verified and reused without changes.`
- تست صریح: **Repeated installer pass against the existing HOSACO queue: PASS**.
- پس از بار دوم، CI دوباره DriverName، PortName، PrintProcessor و Datatype را خواند و آن‌ها را با مقادیر مورد انتظار مقایسه کرد؛ نتیجه PASS بود.
- در نتیجه خطای قبلی `Refusing to modify an existing printer queue` برای صف همسان رفع شده است. اگر صف از درایور، پورت یا processor/datatype دیگری استفاده کند، نصب‌کننده باید به‌جای تغییر خودکار صف، متوقف شود و توضیح روشن بدهد.
- هیچ COM باز نشد و هیچ فرمان حرکتی سخت‌افزاری ارسال نشد؛ این یک آزمون نرم‌افزاری روی Local File Port است.

### مسیرهای چاپ فایل‌محور Run #343
- Win32 GDI: PDL برابر ۷۶ بایت.
- WPF/XPS: PDL برابر ۱۳۰۹ بایت.
- XPS Path.Data/PathGeometry: PDL برابر ۱۲۸۴ بایت.
- XPS PathFigure/Segments: PDL برابر ۷۰۶ بایت.
- Embedded-font XPS Glyphs سادهٔ BMP/LTR: PASS و ۲۶۴۸ بایت.
- مسیر ترکیبی تولیدی V3 XPSDrv برای GDI و WPF/XPS: **PASS**.

### محدودیت ماتریس تشخیصی
- `queue-smoke-test.txt` همچنان `HOSACO queue smoke test: FAIL` دارد؛ شکست‌های تشخیصی V4، Unidrv بدون Hardware ID، چند حالت Generic/Minimal Unidrv و کنترل GDI مخصوص CUSTOMSIZE/Unidrv هنوز باقی‌اند.
- همان فایل، `V3 XPSDrv Win32 GDI pipeline: PASS`، `V3 XPSDrv WPF/XPS pipeline: PASS`، صف تولیدی V3 با `WinPrint/RAW` و مسیر ترکیبی تولیدی V3 را **PASS** ثبت می‌کند. این شکست‌های تشخیصی باید جدا بمانند و نباید با نتیجهٔ مسیر تولیدی V3 مخلوط شوند.

### Artifact انتشار
- نام Artifact: `HOSACO-HC630-Setup-Windows-x64`
- Artifact ID: `15757833291`
- ZIP size: **67,786,414 bytes**
- ZIP SHA-256: `665688261d11735555b3dee1fc9408a6e358fbf8f38d8ee727c9de1ac2f00685`
- فایل نصب داخل ZIP: `HOSACO-HC630-Setup.exe`
- EXE size: **162,559,770 bytes**
- EXE SHA-256: `57be598c210ad200409f8ddcc775adb4427b9709af10591ecf5e8adbfbdf41ff`
- INSTALL-INFO هویت درایور V1.2، Control Center 1.2.1، توسعه‌دهنده، وب‌سایت، زبان پیش‌فرض انگلیسی و گزینهٔ فارسی، صف اصلی سخت‌افزاری و گواهی self-signed محلی را ثبت می‌کند.
- گواهی همچنان محلی/self-signed است، WHQL یا امضای تجاری نیست؛ Windows 10/11 x64 هدف تأیید CI هستند و Windows 8/8.1 هنوز تأیید نشده‌اند.

### وضعیت نهایی محصول
- Control Center 1.2.1 با چیدمان واکنش‌گرا و RTL محدود به محتوا ساخته و بسته‌بندی شد.
- رابط انتشار، صف File Output Test را به‌عنوان گزینهٔ اصلی نمایش نمی‌دهد؛ File Port فقط برای CI داخلی نگه داشته شده است.
- رابط اصلی دکمهٔ تست حرکتی مجدد ندارد؛ پذیرش واقعی حرکت هد و ترسیم قبلاً توسط کاربر اعلام و در چک‌پوینت ثبت شده است.
- نصب مجدد صف همسان بدون تغییر تنظیمات، پورت، PrintProcessor یا Datatype در CI اثبات شد.
- فایل EXE و ZIP همین Run #343 به‌عنوان Artifact تحویل نسخهٔ Control Center 1.2.1 / Driver V1.2 ثبت شدند.
- نقطهٔ ادامه: دریافت گزارش اشکال احتمالی کاربر؛ تغییرات بعدی باید با نسخهٔ تازه انجام شوند و Artifact این انتشار حفظ شود.


---

## انتشار رابط مرحله‌ای نصب‌کننده — نسخهٔ 1.3.0 — Run #345 — 2026-12-03

### CI نهایی
- Workflow: [HOSACO HC-630 Windows x64 validation — Run #345](https://github.com/ehsanahangar/hosaco/actions/runs/47195365941)
- Commit اجراشده: `e255b7064dfa11f2862d2676549e5ffaec196ecd`
- نتیجهٔ کل Workflow: **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Job هسته و آزمون‌های Windows x64: **SUCCESS**؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests برابر ۳ از ۳ PASS و صفر تست ناموفق.
- Job ساخت/امضای V3 و Setup: **SUCCESS**؛ WDK/SDK restore، native filter build/sign، GPDCheck و build ابزار نصب انجام شد.
- مرحلهٔ Build و verify نصب‌کننده موفق شد. دو فرمان `--verify-package` و `--verify-installer-ui` با ExitCode موفق به پایان رسیدند؛ UI دارای شش صفحه، چهار مرحلهٔ تصمیم‌گیری و زبان انگلیسی پیش‌فرض/تغییر زبان فارسی است.
- Smoke تست ثبت native driver/queue موفق شد؛ نصب‌کنندهٔ اصلی و آزمون PathClip نیز Build و Artifact شدند.
- هیچ COM باز نشد و هیچ فرمان حرکتی سخت‌افزاری ارسال نشد؛ تمام تست‌های چاپ CI فقط روی NUL/Local File Port اجرا شدند.

### ساختار واقعی Wizard نسخهٔ 1.3.0
1. خوش‌آمدگویی، بررسی کامل بسته و تأیید آگاهانهٔ گواهی امضای محلی.
2. اتصال چاپگر، شناسایی صف HOSACO و انتخاب پورت COM؛ COM9 مسدود است.
3. اندازهٔ کاغذ، پروفایل متریال، Mirror و راهنمای پیش‌نمایش/جای‌گذاری FreeHand.
4. مرور نهایی درایور، صف و پورت و نمایش سیاست حفاظت از صف‌های موجود.
5. نصب با نمایش مرحلهٔ جاری، نوار پیشرفت و گزارش Diagnostics.
6. پایان نصب با نتیجه و دسترسی به Printer Properties.
- زبان پیش‌فرض English/Latin است؛ دکمهٔ فارسی RTL را فقط برای محتوای فارسی اعمال می‌کند و کل پنجره mirror نمی‌شود.
- اجرای UAC نیز همان Wizard را در پنجرهٔ elevated باز می‌کند؛ پیشرفت دیگر در فرایند پنهان انجام نمی‌شود.
- UI تولیدی File Output Test را نمایش نمی‌دهد؛ File Port فقط برای CI محفوظ است.
- درایور چاپ همچنان **Independent V1.2 / V3 XPSDrv** است؛ 1.3.0 فقط نسخهٔ رابط Setup/Control Center است.

### آزمون نصب مجدد و مسیر فایل‌محور
- گزارش `standalone-installer-smoke.txt`:
  - Standalone installer setup file-port install test: **PASS**
  - Repeated installer pass against existing queue (preserved port, processor and datatype): **PASS**
  - Direct Path.Data/PathGeometry property-element XPS test: **PASS**
  - Direct PathGeometry.Figures/PathFigure segment-collection XPS test: **PASS**
  - Embedded-font XPS Glyphs سادهٔ BMP/LTR: **PASS**
- گزارش نصب مجدد: صف موجود HOSACO با پورت و تنظیمات قبلی reuse شد؛ خروجی لاگ `Existing HOSACO queue verified and reused without changes` و `ExitCode: 0`.
- صف فایل‌محور CI: `HOSACO HC-630 (File Output Test V1.2)`؛ PrintProcessor=`winprint` و Datatype=`RAW`.
- اندازهٔ PDLها: GDI برابر ۷۶ بایت؛ WPF/XPS برابر ۱۳۰۹ بایت؛ Path.Data/PathGeometry برابر ۱۲۸۴ بایت؛ PathFigure/segments برابر ۷۰۶ بایت؛ Glyphs ساده برابر ۲۶۴۸ بایت.
- مسیر ترکیبی تولیدی V3 XPSDrv برای GDI و WPF/XPS: **PASS**.

### محدودیت ماتریس تشخیصی
- فایل `queue-smoke-test.txt` همچنان `HOSACO queue smoke test: FAIL` دارد؛ علت، شکست‌های ماتریس تشخیصی V4 و V3 Unidrv/custom-GPD و کنترل GDI روی Unidrv/CUSTOMSIZE است.
- در همان گزارش، صف تولیدی V3 XPSDrv، مسیر GDI، مسیر WPF/XPS و مسیر ترکیبی تولیدی V3 **PASS** هستند. شکست کنترل‌های تشخیصی نباید پنهان یا به مسیر تولیدی V3 نسبت داده شود.
- Embedded-font Glyphs فقط برای متن سادهٔ BMP/LTR با فونت OpenType تعبیه‌شده تأیید شده است؛ shaping پیچیده، cluster mapping و متن non-BMP هنوز تأیید نشده‌اند. Raster/Brush/Resource و resource-based Path.Data نیز در محدودهٔ پشتیبانی تأییدشده نیستند.

### Artifact انتشار
- Artifact: `HOSACO-HC630-Setup-Windows-x64`
- Artifact ID: `15770368418`
- Run #345: [Artifacts](https://github.com/ehsanahangar/hosaco/actions/runs/47195365941)
- فایل ZIP: **67,795,142 bytes**
- ZIP SHA-256: `04e6fb401f590d96f8b16ce0fec9ce4847029b5bbc0c4a04876f11dd60103b69`
- فایل نصب داخل ZIP: `HOSACO-HC630-Setup.exe`
- EXE: **162,572,058 bytes**
- EXE SHA-256: `147f9922d3384dd9e3468bffc584313eafae083e4c25eceb75eb938db124ca15`
- `INSTALL-INFO.txt` هویت درایور Independent V1.2، Setup Wizard / Control Center 1.3.0، توسعه‌دهنده، وب‌سایت و زبان‌ها را ثبت می‌کند.
- گواهی self-signed محلی است و WHQL یا گواهی تجاری نیست؛ Windows 10/11 x64 هدف تأیید CI هستند و Windows 8/8.1 تأیید نشده‌اند.

### وضعیت نهایی
- Setup Wizard / Control Center 1.3.0 با CI موفق بسته‌بندی و Artifact انتشار تولید شده است.
- هیچ تغییری در هویت یا بستهٔ چاپ Independent V1.2 ایجاد نشده؛ صف‌های چاپگر غیرمرتبط، پورت‌ها و COM9 دست‌نخورده/مسدود باقی می‌مانند.
- پذیرش حرکت واقعی هد و ترسیم همچنان مبتنی بر تست سخت‌افزاری موفقی است که قبلاً خود کاربر گزارش کرده؛ CI هیچ تست حرکتی انجام نداده است.
- نقطهٔ ادامه: بررسی ظاهری/عملی Wizard توسط کاربر و دریافت گزارش UI یا نصب احتمالی؛ اصلاحات بعدی باید با نسخهٔ جدید ثبت شوند.


---

## اصلاح گزارش خطای PowerShell و انتشار Setup 1.3.1 — Run #346 — 2026-12-04

### علت گزارش کاربر و محدودهٔ تشخیص
- کاربر دو بار این پیام را از لاگ نصب ارسال کرد: `System.InvalidOperationException: #< CLIXML` و stack trace مربوط به `MainForm.InstallPackage`.
- این متن به‌تنهایی علت اصلی شکست روی Windows کاربر را مشخص نمی‌کند؛ `#< CLIXML` نشانهٔ serialization خروجی خطای PowerShell 5.1 در جریان stderr ریدایرکت‌شده بود.
- پاک‌ساز 1.3.0 فقط خط اول این ساختار را انتخاب می‌کرد؛ بنابراین پیام واقعی Windows/PowerShell گم می‌شد. با شواهد نسخهٔ 1.3.0 نمی‌توان نتیجه گرفت که علت عمیق‌تر حتماً امضا، دسترسی، Driver Store یا صف چاپگر بوده است.

### اصلاح نسخهٔ 1.3.1
- wrapper اجرای PowerShell، پیام exception را با پیشوند ثابت `HOSACO_ERROR:` در StandardOutput می‌نویسد؛ دیگر پیام اصلی را عمداً روی StandardError نمی‌نویسد.
- stdout و stderr همچنان به‌صورت جداگانه جمع‌آوری می‌شوند؛ برای exit code غیرصفر، پیام plain-text صریح در اولویت است.
- CLIXML قدیمی به‌عنوان fallback با XmlReader امن (DTD ممنوع، محدودیت اندازهٔ سند) parse می‌شود و اولین متن Error قابل استفاده استخراج می‌شود.
- مرحلهٔ دقیق نصب به exception اضافه می‌شود: local signing certificate validation، ثبت certificate در Windows trust stores، Driver Store staging، پیدا کردن published OEM INF، ثبت printer driver/queue یا ثبت media/settings.
- آزمون خودکار جدید `--verify-powershell-error-decoder` دو ورودی کنترل‌شدهٔ CLIXML و plain-text را بررسی می‌کند؛ مرحلهٔ CI برای هر دو **PASS** شد.
- نسخهٔ Setup/Control Center از **1.3.0** به **1.3.1** ارتقا یافت؛ Driver Identity و بستهٔ چاپ تغییر نکردند: **HOSACO HC-630 Independent V1.2 / production V3 XPSDrv**.

### CI نهایی
- Workflow: [HOSACO HC-630 Windows x64 validation — Run #346](https://github.com/ehsanahangar/hosaco/actions/runs/47252748617)
- Commit اجراشده: `bd2c815e27e6dcc86a423bc8bc901c5f2d727ba1`
- نتیجهٔ کل Workflow: **SUCCESS**؛ هر دو Job اصلی موفق شدند.
- Job هسته: **SUCCESS**؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests برابر ۳ از ۳ PASS و صفر تست ناموفق.
- Job ساخت درایور و Setup: **SUCCESS**؛ WDK/SDK restore، V3 native filter build/sign، GPDCheck، تولید Setup، بررسی بسته، بررسی شش صفحهٔ Wizard و بررسی Error Decoder موفق شدند.
- Smoke test ثبت native driver/queue: **PASS**.
- نصب اصلی روی Local File Port و مسیرهای چاپ فایل‌محور: **PASS**.
- آزمون نصب PathClip مجزا و file-port: **PASS**.
- اجرای CI هیچ COM را باز نکرد و هیچ فرمان حرکتی سخت‌افزاری ارسال نکرد.

### آزمون نصب مجدد و مسیر چاپ
- گزارش `standalone-installer-smoke.txt`:
  - Standalone installer setup file-port install test: **PASS**
  - Repeated installer pass against existing queue (preserved port, processor and datatype): **PASS**
  - Direct Path.Data/PathGeometry property-element XPS test: **PASS**
  - Direct PathGeometry.Figures/PathFigure segment-collection XPS test: **PASS**
  - Embedded-font XPS Glyphs سادهٔ BMP/LTR: **PASS**
- گزارش نصب CI: `Existing HOSACO queue verified and reused without changes` و `ExitCode: 0`.
- صف آزمایشی File Output: `HOSACO HC-630 (File Output Test V1.2)`؛ PrintProcessor=`winprint` و Datatype=`RAW`.
- اندازهٔ PDL: GDI برابر ۷۶ بایت؛ WPF/XPS برابر ۱۳۰۹ بایت؛ Path.Data/PathGeometry برابر ۱۲۸۴ بایت؛ PathFigure/segments برابر ۷۰۶ بایت؛ Glyphs ساده برابر ۲۶۴۸ بایت.
- مسیر ترکیبی تولیدی V3 XPSDrv برای GDI و WPF/XPS: **PASS**.

### محدودیت‌های تشخیصی باقی‌مانده
- `queue-smoke-test.txt` همچنان `HOSACO queue smoke test: FAIL` دارد؛ شکست‌های باقی‌مانده در ماتریس تشخیصی V4 و V3 Unidrv/custom-GPD است (از جمله چند حالت Add-Printer برای Generic/Minimal/No-HWID Unidrv).
- در همان گزارش، صف اصلی V3 XPSDrv، مسیر GDI، مسیر WPF/XPS و مسیر ترکیبی تولیدی V3 همگی **PASS** هستند. این محدودیت تشخیصی نباید با شکست مسیر تولیدی V3 اشتباه گرفته شود.
- متن Glyphs فقط برای متن سادهٔ BMP/LTR با فونت تعبیه‌شده تأیید شده است؛ shaping پیچیده، cluster mappings و متن non-BMP هنوز تأیید نشده‌اند. Raster/Brush/Resource و resource-based Path.Data هم تأیید نشده‌اند.

### Artifact انتشار 1.3.1
- Artifact: `HOSACO-HC630-Setup-Windows-x64`
- Artifact ID: `15803297239`
- ZIP size: **67,798,228 bytes**
- ZIP SHA-256: `e9e43c11938d9978f6643a1498088e7c2e226629d53d5f6c553e0cb26cf6e557` — با digest ثبت‌شدهٔ GitHub برابر است.
- EXE داخل ZIP: `HOSACO-HC630-Setup.exe`
- EXE size: **162,580,250 bytes**
- EXE SHA-256: `e9d3581f6f70ac4bb1d46b4da700be063d633d134097e58448e950fff154057b`
- INSTALL-INFO هویت درایور Independent V1.2، Setup Wizard/Control Center 1.3.1، developer و website را ثبت می‌کند.
- گواهی امضا self-signed محلی است؛ WHQL یا تجاری نیست. CI هدف Windows 10/11 x64 را تأیید می‌کند؛ Windows 8/8.1 تأیید نشده‌اند.

### وضعیت نهایی
- اصلاح CLIXML و Error Decoder در Setup 1.3.1 پیاده‌سازی و CI آن موفق شد.
- Artifact جدید 1.3.1 آمادهٔ تحویل است؛ نسخهٔ 1.3.0 به‌عنوان انتشار قبلی حفظ می‌شود.
- علت دقیق خطای اولیهٔ Windows کاربر تنها با گزارش خطای واقعی پس از اجرای 1.3.1 قابل تعیین است؛ نسخهٔ جدید مرحله و پیام خطا را نگه می‌دارد تا اصلاح بعدی هدفمند باشد.
- نصب هیچ صف غیرمرتبطی را تغییر نمی‌دهد؛ صف موجود HOSACO فقط در صورت تطبیق کامل Driver/Port/WinPrint/RAW بدون تغییر reuse می‌شود و COM9 همچنان مسدود است.
- پذیرش حرکت واقعی HC-630 همچنان صرفاً بر مبنای تست فیزیکی موفق قبلی کاربر است؛ CI هیچ تست حرکتی انجام نداده است.


---

## ممیزی شکاف Printing Preferences و محدودهٔ نسخهٔ بعد — 2026-12-04

### نتیجهٔ ممیزی
- نسخهٔ Setup/Control Center **1.3.1** هنوز صفحهٔ اختصاصی HOSACO در Windows **Printing Preferences** ندارد. متد فعلی `OpenPrintingPreferences()` پنجرهٔ استاندارد Windows/Unidrv را با `PrintUIEntry /e` باز می‌کند؛ هیچ OEM UI plug-in برای HC-630 در بستهٔ تولیدی وجود ندارد.
- `MainForm.cs` در مرحلهٔ نصب فقط یک فرم Windows را با `AddForm` ثبت می‌کند. این کار به معنی تنظیم سایز برای هر Job نیست و برای ایجاد فرم جدید دسترسی Administrator می‌خواهد. داده‌های Material/Width/Length در `%ProgramData%\\HOSACO\\HC-630\\settings.ini` ذخیره می‌شوند، اما فیلتر تولیدی فعلاً از آن فایل فقط `MirrorWidth` را می‌خواند.
- پنجرهٔ فعلی Preferences در واقع همان UI عمومی Unidrv است؛ ظاهر، رنگ‌ها و چیدمان اختصاصی قبلی کاربر در آن پیاده‌سازی نشده است. Wizard نصب 1.3.1 نیز رابط WinForms سادهٔ شش‌صفحه‌ای است و نباید به‌عنوان HOSACO Print Studio نهایی معرفی شود.
- GPD تولیدی V3 در Workflow از TTY inbox ساخته می‌شود و Option سفارشی `CUSTOMSIZE` را از قالب HC-630 می‌گیرد؛ گزینه‌های استاندارد TTY و مقدار پیش‌فرض LETTER در حال حاضر حفظ می‌شوند. فایل `driver-core/package-template/HOSACO-HC630.gpd` به‌تنهایی فایل نهایی GPD صف V3 نیست.
- Converter فعلی، عرض صفحهٔ XPS را روی محور X (عرض رول، حداکثر 630 mm) و ارتفاع صفحه را روی محور Y (پیشروی طول رول، حداکثر 5000 mm) تبدیل می‌کند. حاشیهٔ 10 mm به هر دو محور اضافه می‌شود. بنابراین در سطح هندسهٔ نرم‌افزار، X=عرض و Y=طول است؛ اما این موضوع به‌تنهایی مبدأ مکانیکی/لبهٔ فیزیکی رول یا شروع نسبت به محل توقف هد را اثبات نمی‌کند.
- تنظیمات فعلی PrintTicket در Converter فقط شامل Mirror از تنظیمات Print Schema/فیلتر است؛ offset یا origin مستقل X/Y، margin قابل تغییر، speed و force از UI یا Job Ticket خوانده نمی‌شوند.

### مسیر فنی لازم برای صفحهٔ واقعی Preferences
- صفحه باید به **Document Properties / Printer Preferences** متصل شود، نه صرفاً به پنجره‌ای جدا در Installer. مسیر کلاسیک درایور Unidrv برای این کار، پیاده‌سازی `IPrintOemUI::DocumentPropertySheets` در OEM UI plug-in است.
- DLL اختصاصی UI باید با COM class factory و exportهای استاندارد plug-in ساخته و در نصب درایور از طریق بخش `[OEMFiles]` و مقدار `OEMConfigFile1=...` بسته‌بندی شود.
- ابعاد، مبدأ، حاشیه و گزینه‌های اختصاصی باید به تنظیمات همان سند/Job منتقل شوند. برای ویژگی‌های اختصاصی، plug-in باید `IPrintOemPrintTicketProvider` را برای PrintCapabilities/PrintTicket پیاده کند؛ سپس فیلتر XPS باید PrintTicket معتبر همان Job را parse و مقادیر را در تبدیل هندسه اعمال کند. فقط نوشتن تنظیمات سراسری در INI برای Jobهای هم‌زمان و برنامه‌های متعدد کافی نیست.
- PaperSize سفارشی استاندارد باید عرض فیزیکی X و طول Y را حفظ کند؛ انتخاب فرم از فهرست فرم‌های سراسری Windows نباید تنها راه تغییر اندازهٔ هر Job باشد.
- پیش‌نمایش در پنجرهٔ عمومی Preferences می‌تواند در لحظه قاب رسانه، نسبت عرض/طول، ناحیهٔ امن، حاشیه، نقطهٔ شروع و offset را نشان دهد. نمایش خود گرافیک سند FreeHand/Corel/Illustrator مستلزم دریافت محتوای همان Job از برنامه است و نباید با پیش‌نمایش رسانه اشتباه گرفته شود.

### طرح UX مورد انتظار
1. **Media & Orientation** — رول HC-630؛ عرض قابل تنظیم تا 630 mm؛ طول قابل تنظیم تا حد مجاز؛ پیش‌فرض عرض روی محور X و طول روی محور Y؛ presetهای قابل ذخیره برای متریال/اندازه.
2. **Placement & Origin** — انتخاب نقطهٔ شروع/لبهٔ مرجع، offset افقی و طولی، حاشیهٔ قابل تنظیم، center/left/right placement، rotate و mirror؛ پیش‌نمایش زنده با خط‌کش، محدودهٔ قابل چاپ و نشانهٔ مبدأ.
3. **Tool / Material** — پروفایل‌های متریال مجزا و محل تنظیم speed/pressure؛ مقادیر تنها وقتی فعال شوند که پروتکل همان حالت کنترلر و دامنهٔ معتبر دستگاه تأیید شده باشد.
4. **Live Preview** — قاب کاغذ با نسبت واقعی، ناحیهٔ امن، محل مبدأ، جابه‌جایی/چرخش و نمایش فضای باقی‌مانده؛ در صورت نبود محتوای سند، پیش‌نمایش media/layout باشد نه ادعای preview واقعی artwork.
5. پوستهٔ بصری باید با هویت HOSACO طراحی شود (سرمه‌ای/آبی، سطح روشن، کارت‌های منظم، تایپوگرافی خوانا و پیش‌نمایش بزرگ)؛ پیش‌فرض English و متن فارسی RTL بدون mirror کل پنجره.

### سرعت و فشار: وضعیت ایمنی
- پشتیبانی HC-630 در فهرست EasySIGN به دو حالت **HPGL** و **DMPL** اشاره دارد؛ بنابراین صرف نام مدل برای تعیین dialect فرمان‌ها کافی نیست.
- لاگ Inkcut ارسالی کاربر در 2026-11-30 نشان می‌دهد `speed_enabled=False` و `force_enabled=False` بوده‌اند؛ مقدار ذخیره‌شدهٔ Force به‌تنهایی اثبات ارسال فرمان یا پشتیبانی سخت‌افزار نیست.
- فرمان‌های رایج HP-GL مانند VS/FS نباید بدون اثبات حالت HPGL فعال کنترلر HC-630، رنج دستگاه و تست قلم به خروجی اضافه شوند. اسلایدر نمایشی که در PDL اثری نداشته باشد قابل قبول نیست. تا تأیید پروتکل، کنترل‌ها باید غیرفعال/با برچسب «Not verified for this controller mode» باشند، نه اینکه اعمال‌شدن آن‌ها ادعا شود.
- هیچ فرمان سرعت/فشار یا حرکتی برای آزمایش در CI یا هنگام نصب مجاز نیست. آزمون سخت‌افزاری احتمالی فقط با رضایت صریح کاربر و قلم نصب‌شده (بدون تیغه) انجام می‌شود.

### مبدأ و جهت شروع
- قرارداد مختصات فعلی فیلتر: X=عرض رول، Y=پیشروی طول رول؛ این قرارداد در تست‌های چاپ فایل‌محور اثبات حرکت فیزیکی یا مبدأ هد را پوشش نمی‌دهد.
- رابطهٔ «محل توقف هد» با لبهٔ مرجع رسانه هنوز در اسناد پروتکل تأییدشده ثبت نشده است. `IN`، `PA0,0` یا جابه‌جایی حدسی نباید برای تغییر مبدأ دستکاری شوند؛ ابتدا باید مرجع واقعی کنترلر/دستگاه و رفتار آن در تست کم‌خطر تأیید شود.
- پیش‌فرض UI هدف: 630 mm عرض روی X و طول رول روی Y، بدون چرخاندن محورها؛ تعیین offset فیزیکی نسبت به head-stop در انتظار تأیید مکانیکی است.

### اطلاعیهٔ ایمنی نصب
- متن کامل فعلی فقط در صفحهٔ Review نصب‌کننده نمایش داده می‌شود؛ در پنجرهٔ Printing Preferences تکرار نمی‌شود.
- نسخهٔ بعدی Wizard باید آن را از کادر زرد بزرگ به یک خط کوتاه کم‌مزاحمت تبدیل کند: «نصب هیچ فرمانی به دستگاه نمی‌فرستد. ارسال Job به COM واقعی می‌تواند هد را حرکت دهد.» جزئیات حفاظت از صف‌ها در بخش اطلاعات/جزئیات باقی بماند.

### معیار پذیرش و وضعیت
- **هیچ‌یک از قابلیت‌های این ممیزی با این ثبت مستندات پیاده‌سازی یا تحویل نشده است.** Setup 1.3.1 و Driver Independent V1.2 همان وضعیت انتشار قبلی را دارند؛ این ممیزی جایگزین کد یا Artifact جدید نیست.
- معیار پذیرش بعدی: OEM UI plug-in در Printing Preferences ظاهر شود؛ مقدارهای همان Job از طریق PrintTicket به فیلتر XPS برسند؛ custom width/length و preview زنده با تست چند Job مستقل (روی NUL/File Port) اثبات شوند؛ تنظیمات queue/port/PrintProcessor/Datatype موجود حفظ شوند؛ COM9 و همهٔ پورت‌ها/صف‌های غیرمرتبط دست‌نخورده بمانند.
- سرعت/فشار، محور/مبدأ مکانیکی و preview خود artwork تا زمان شواهد مستقل و تست‌های لازم «تأییدنشده» می‌مانند.
- مرجع مستندات Microsoft: `IPrintOemUI::DocumentPropertySheets`، `IPrintOemPrintTicketProvider`، `[OEMFiles]/OEMConfigFile1` و XPS PrintTicket processing. پیوندهای مرجع:
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/print/adding-new-property-sheet-pages
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/print/print-driver-plug-in-support
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/print/installing-customized-driver-components
  - https://learn.microsoft.com/en-us/windows-hardware/drivers/print/print-ticket-processing-in-the-print-driver

 
---

## checkpoint اجرای Print Studio — ثبت مرحله‌های PASS و نقطهٔ ادامه — 2026-12-04

این checkpoint برای جلوگیری از تکرار کار ثبت شده است. مراحل زیر با شمارهٔ Run و SHA مستقل ثبت شده‌اند؛ در ادامه دوباره از صفر اجرا/پیاده‌سازی نشوند، مگر تغییر بعدی باعث Fail شدن آن‌ها شود.

### مبنای کد و نسخه
- شاخه: hc630-standalone-driver-v1
- HEAD کد هنگام این ثبت: 7c032257f9f2b2a6211b8850e1a4a29cd235f782
- Commit: feat: honor standard PageMediaSize PrintTicket parameters
- Setup / Control Center در csproj: 1.4.0
- Driver Identity: HOSACO HC-630 Independent V1.2 / production V3 XPSDrv
- Setup 1.3.1 انتشار قبلی است؛ Artifact نهایی 1.4.0 هنوز وجود ندارد.

### مرحلهٔ A — Build هسته و تست‌های هندسه — PASS
- Run #360: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- SHA: 7c032257f9f2b2a6211b8850e1a4a29cd235f782
- Job هسته Windows x64: SUCCESS.
- Build و هر سه تست PASS، صفر شکست:
  - ProtocolTests
  - XpsGeometryTests
  - XpsDirectWriteFontTests
- XpsGeometryTests رفتارهای رسانه/Job را پوشش می‌دهد: مبدأ رسانه، offset مستقل X/Y، Center، Fit-to-sheet، چرخش ۹۰ درجه و Mirror.
- clipping مسیر مماس بر لبهٔ رسانه دارای تلورانس عددی محدود و clamp به محدودهٔ ورق است.
- قرارداد محورها X=عرض رول و Y=Feed/طول است؛ مقیاس موجود ۴۰ واحد به‌ازای هر میلی‌متر.
- پیش‌فرض موتور فعلی: 630×1000 mm، margin=0، مبدأ رسانه. حاشیه و offset فقط از تنظیم همان Job اعمال می‌شود.
- این PASS فقط تست نرم‌افزاری/File-based است؛ حرکت هد یا مبدأ مکانیکی را تأیید نمی‌کند.

### مرحلهٔ B — افزونهٔ Native Printing Preferences و PrintTicket — PASS در نسخهٔ Run #359
- Run #359: https://github.com/ehsanahangar/hosaco/actions/runs/47262891489
- SHA: 63059ad6c5c2a3ed2908a0d17d4f461ab7aa7cb0
- مراحل Build/Sign فیلتر XPS و Build/Verify افزونهٔ Native HOSACO Printing Preferences هر دو SUCCESS شدند.
- آزمون HosacoVerifyPlugin، ساخت DEVMODE پیش‌فرض و رفت‌وبرگشت DEVMODE ⇄ PrintTicket را اجرا می‌کند؛ مرحلهٔ Verify موفق شد.
- مرحلهٔ Set up .NET 8 برای Setup self-contained نیز PASS شد.
- فایل‌های افزونه در driver-core/windows-ui هستند: HOSACOUI.cpp, HOSACOUI.rc, HOSACOUI.def, HOSACOUI.vcxproj و HOSACO-HC630-V3.ini.
- افزونه بر IPrintOemUI::DocumentPropertySheets و IPrintOemPrintTicketProvider متکی است.
- نکته: PASS افزونه در Run #359 مربوط به SHA فوق است؛ commit بعدی 7c032 پارامترهای استاندارد PageMediaSize را اضافه کرده و باید در Run #360 دوباره Verify شود.

### زنجیرهٔ تنظیمات Job پیاده‌سازی‌شده
- PrintTicket خصوصی HC630Settings: media width/length، margin، offset X/Y، rotation، placement و mirror.
- HOSACOFilter.cpp تنظیمات sequence/document/page را از PrintTicket می‌خواند و به PageOptions می‌دهد.
- XpsJobConverter این گزینه‌ها را در هندسهٔ خروجی PDL اعمال می‌کند.
- GPD و فرم رسانه با مبدأ صفر رسانه و عرض 630 mm هم‌راستا شده‌اند؛ margin ثابت/پنهان 10 mm حذف شده تا دوباره اعمال نشود.
- commit 7c032 پردازش پارامترهای استاندارد PageMediaSize را نیز اضافه کرده؛ واحد میکرون و تبدیل به mm در انتظار تأیید مجدد Driver Job در Run #360 است.

### وضعیت Runها و کارهای تأییدنشده
- Run #360: Job هسته و تست‌های سه‌گانه PASS؛ Job درایور در زمان ثبت در Restore رسمی WDK/SDK بوده و هنوز نتیجهٔ نهایی ندارد.
- Run #359: Job هسته PASS، فیلتر build/sign PASS، OEM UI build/verify PASS، .NET Setup PASS؛ Job در Build ابزار Smoke WPF/XPS متوقف در حالت in-progress بود و تست نصب/صف/چاپ انجام نشده بود.
- هنوز موارد زیر تأیید نشده‌اند: Build/Verify مجدد PrintTicket در HEAD فعلی، GPDCheck، نصب OEM UI روی صف V3 ایزوله، نمایش آن در Document Properties/Printing Preferences، چاپ GDI و WPF/XPS با تنظیمات سفارشی، حفظ صف موجود در نصب مجدد و Artifact نهایی 1.4.0.
- CI فقط NUL/Local File Port استفاده کرده؛ هیچ COM باز نشده و هیچ فرمان حرکتی به دستگاه ارسال نشده است.

### مرز امکانات نسخهٔ فعلی
- UI اختصاصی با تم سرمه‌ای/آبی، پنل روشن، انگلیسی پیش‌فرض و دکمهٔ فارسی پیاده‌سازی اولیه شده؛ تأیید ظاهری/نصب نهایی در Windows هنوز باقی است.
- پیش‌نمایش داخل Preferences فقط media/layout/origin است؛ preview واقعی artwork باید از Print Preview نرم‌افزار مبدأ گرفته شود.
- Speed و Pressure عمداً غیرفعال‌اند؛ dialect واقعی HC-630 (HPGL/DMPL)، فرمان و محدودهٔ امن آن هنوز اثبات نشده است.
- Material profile فعلاً metadata است و تا وقتی نگاشت فرمان معتبر ثابت نشده، نباید ادعا کرد به دستگاه فرمان می‌دهد.
- مبدأ نرم‌افزاری media edge با مبدأ مکانیکی محل توقف هد یکسان فرض نمی‌شود؛ مبدأ فیزیکی نیازمند تست مجاز با قلم است.
- Raster/Brush/Resource و shaping پیچیدهٔ فونت و همهٔ حالات XPS هنوز تأیید نشده‌اند.

### نقطهٔ ادامه
1. Run #360 را تا پایان دنبال کن؛ Job هسته PASS شده و آن را دوباره تغییر نده مگر CI جدید آن را بشکند.
2. پس از PASS شدن Driver/OEM UI/GPDCheck، نصب صف مستقل V3 روی NUL/File Port و ظهور صفحهٔ HOSACO در Windows Printing Preferences را تست کن.
3. end-to-end هر تنظیم را از UI تا PDL بررسی کن و چند Job مستقل را برای جلوگیری از نشت تنظیمات تست کن.
4. ظاهر Setup Wizard/Control Center 1.4.0 را با تصاویر مرجع قبلی هم‌سطح کن؛ preview واقعی سند را با preview رسانه اشتباه نگیر.
5. با عبور هر Gate، بلافاصله همین checkpoint و README را با SHA، Run، تست و نتیجه Commit کن. شکست‌ها را هم با علت واقعی ثبت کن.
6. Artifact نهایی تنها پس از نصب ایزوله، حفظ مشخصات صف موجود، تست GDI/XPS و PrintTicket صادر شود. تست فیزیکی فقط با رضایت صریح و قلم، بدون تیغه، مجاز است.

### سیاست دائمی این مرحله
- مراحل PASSشده را دوباره از صفر انجام نده؛ فقط اعتبارسنجی مجدد لازم پس از تغییر وابسته را انجام بده.
- صف‌های موجود و غیرمرتبط، PortName، PrintProcessor=winprint، Datatype=RAW و COM9 طبق سیاست اصلی دست‌نخورده بمانند.
- پیش از Commit مستندات، HEAD را بررسی کن تا کار هم‌زمان overwrite نشود.

 
---

## به‌روزرسانی checkpoint — Run #360 پس از ثبت مرحلهٔ قبل — 2026-12-04

### تصحیح نتیجهٔ Run #359
- Run #359 در نهایت **Workflow FAILURE** شد، هرچند Job هسته SUCCESS بود و مراحل Build/Sign فیلتر، Build/Verify افزونهٔ OEM UI و self-contained .NET Setup با موفقیت گذشتند.
- شکست کل Run در آخرین gate با نام «Fail the workflow if neither V4 nor V3 XPSDrv print path passed» رخ داد؛ بنابراین Smoke نهایی مسیر چاپ برای این نسخه PASS نشده است.
- این شکست، موفقیت مستقل Build/Sign و OEM UI Verify را باطل نمی‌کند؛ اما Run #359 را نباید اجرای انتشار موفق معرفی کرد.
- لینک گزارش: https://github.com/ehsanahangar/hosaco/actions/runs/47262891489

### Run #360 — وضعیت تازهٔ گیت‌های Build
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- SHA کد: 7c032257f9f2b2a6211b8850e1a4a29cd235f782
- Job هسته Windows x64: SUCCESS؛ 3/3 tests PASS (ProtocolTests, XpsGeometryTests, XpsDirectWriteFontTests).
- در Job ساخت/امضای درایور، موارد زیر تا این لحظه **SUCCESS/PASS** شده‌اند:
  1. Restore رسمی WDK و Windows SDK
  2. Locate Visual Studio
  3. ایجاد گواهی Self-Signed موقت فقط برای CI
  4. Build فیلتر XPS، ساخت CAT و امضای بسته
  5. Build و Verify افزونهٔ Native HOSACO Printing Preferences
  6. Setup .NET 8 برای Setup self-contained
  7. Build ابزار Smoke WPF/XPS
  8. Assemble بستهٔ signed x64
  9. Build بسته‌های تشخیصی V4 و V3 Unidrv
  10. GPDCheck
  11. Build و Verify Installer مستقل HOSACO HC-630 V3
  12. آماده‌سازی بسته و Installer مجزای PathClip Test
- مرحلهٔ جاری هنگام ثبت: **Smoke-test native driver registration and queue creation — IN_PROGRESS**.
- مراحل Exercise نصب‌کننده و File Capture، تست PathClip، آپلود Artifactها و gate نهایی هنوز اجرا/تأیید نشده‌اند.

### قاعدهٔ جلوگیری از دوباره‌کاری
- موارد 1 تا 12 در بالا برای SHA این Run تأیید شده‌اند و نباید دوباره پیاده‌سازی/ساخته شوند مگر تغییر وابسته یا شکست CI آن‌ها را باطل کند.
- مرحلهٔ بعد فقط نتیجهٔ ثبت Driver/Queue را بررسی می‌کند؛ سپس مستقیماً به Standalone installer/file-capture print path می‌رود.
- چون SHA Run #360 قبل از Commit مستندات اجرا شده، این checkpoint صرفاً مستندات است و کد Run را تغییر نمی‌دهد.

---

## تصحیح نهایی وضعیت Run #360 و ریشه‌یابی GDI — 2026-12-04

این الحاقیه نتیجهٔ اجرای #360 را پس از پایان واقعی Smoke ثبت می‌کند. برداشت قبلی از in-progress بودن queue smoke با این نتیجه جایگزین است.

### نتیجهٔ قطعی Run #360
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- SHA کد: 7c032257f9f2b2a6211b8850e1a4a29cd235f782
- Job هسته: SUCCESS؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests: 3/3 PASS.
- Driver build/sign، OEM UI build/verify، .NET setup، build ابزار WPF/XPS، GPDCheck، ساخت/Verify نصب‌کننده V3، ساخت بستهٔ PathClip Test و ثبت صف V3: PASS.
- صف اصلی CI با Driver V3 ساخته و بررسی شد: PrintProcessor=WinPrint، Datatype=RAW.
- Pipeline WPF/XPS روی صف V3 و File Port: PASS؛ فایل PDL خروجی 1445 بایت.
- Win32 GDI pipeline: FAIL.
- کنترل Generic / Text Only: PASS.
- کنترل Unidrv با GPD اختصاصی HC-630 CUSTOMSIZE: FAIL.
- کنترل GDI روی صف اصلی V3 در اندازهٔ پیش‌فرض و 300x400: FAIL.
- Win32 GDI error روی صف اصلی هنگام OnEndPage با Win32Exception 0x80004005 گزارش شد؛ بعضی کنترل‌های GDI StartDoc روی Unidrv نیز خطای 6 (Invalid handle) دادند. در Generic Text Only همین کنترل PASS است.
- به علت شرط نهایی GDI، مرحلهٔ Standalone installer/File Capture، PathClip smoke و انتشار Artifact Setup اجرا نشدند. بنابراین Run #360 Workflow FAILURE است، هرچند مراحل Build و مسیر WPF/XPS جداگانه PASS هستند.
- Artifact شواهد Run #360، ID 15806449277، شامل queue-smoke-test.txt، GPD تولیدشده و WPF-XPS.pdl است. در آن GDI PDL capture وجود ندارد.

### مقایسهٔ تعیین‌کننده با Run #346
- Artifact Run #346 با ID 15803292118 بررسی شد؛ آن اجرا GDI و WPF/XPS را روی Production V3 XPSDrv با موفقیت ثبت کرده و PDLهای 76 بایتی GDI و 1309 بایتی WPF/XPS دارد.
- مقایسهٔ فایل GPD تولیدشده Run #346 و Run #360 نشان داد اختلاف واقعی در GPD تولیدی تقریباً فقط در Option مربوط به CUSTOMSIZE است:
  - Run #346: MaxSize=PAIR(28819,235276)، PrintableOrigin=(473,473)، PrintableSize=(PhysPaperWidth-946, PhysPaperLength-946)، یعنی inset تقریباً 10mm.
  - Run #360: MaxSize=PAIR(29764,235276)، PrintableOrigin=(0,0)، PrintableSize=(PhysPaperWidth,PhysPaperLength)، یعنی full-bleed و عرض حداکثر 630mm.
- سایر root directives اصلی مانند MasterUnits=1200، ResourceDLL=unires.dll، PrinterType=TTY و MaxCopies=1 در دو GPD یکسان هستند.
- بنابراین نقطهٔ بررسی بعدی، تعامل گزینهٔ جدید CUSTOMSIZE با root MasterUnits=1200 است؛ هنوز ثابت نشده کدام فیلد از MaxSize، printable origin یا printable size عامل GDI failure است.

### ماتریس تشخیصی موجود در Run #360
- PAPERADD_EMPTY: PaperAdd استاندارد inbox، Default=LETTER، HC-630 CUSTOMSIZE جایگزین شده، با MasterUnits=600/ResourceDLL=ttyres؛ GDI default و 300x400 هر دو PASS.
- PAPERADD_IN: همان ترکیب به‌علاوهٔ command IN; و display resource؛ GDI default و 300x400 هر دو PASS.
- MASTERUNITS: MasterUnits=1200 همراه PaperSize اختصاصی؛ GDI default FAIL.
- ROOTCOMBO: MasterUnits=1200، ResourceDLL=unires.dll و MaxCopies، با PaperSize مرجع غیر HC630؛ GDI default PASS.
- CUSTOMONLY_IN: CUSTOMSIZE تنها و MasterUnits=600؛ GDI default FAIL ولی GDI 300x400 PASS.
- نتیجه: علت هنوز تک‌متغیره نشده است. نباید MasterUnits را کورکورانه عوض کرد، چون اندازهٔ فیزیکی کاغذ و نگاشت مختصات به آن وابسته است.

### نقطهٔ ادامه — تست‌های تفکیکی بعدی
- سه GPD isolation variant جدید در همان root و با MasterUnits=1200 بساز:
  1. LEGACY_CUSTOM: تعریف CUSTOMSIZE دقیقاً مانند Run #346 (MaxSize=28819، origin=473/473، printable size منهای 946).
  2. NEW_BOUNDS_OLD_INSET: max width جدید 29764، اما inset قدیمی 473/946.
  3. OLD_BOUNDS_ZERO_INSET: max width قدیمی 28819، اما printable origin صفر و full printable size.
- هر variant فقط روی صف مجزای NUL/File Port، در اندازهٔ پیش‌فرض و 300x400 بررسی شود؛ هیچ صف موجودی تغییر نکند.
- اگر LEGACY_CUSTOM PASS و OLD_BOUNDS_ZERO_INSET FAIL شود، فرضیهٔ مبدأ zero/full-bleed تقویت می‌شود؛ اگر فقط NEW_BOUNDS_OLD_INSET FAIL شود، سقف width مقصر محتمل است؛ نتیجهٔ ترکیبی نیز جداگانه ثبت شود.
- پس از تعیین علت، یک تغییر واحد روی Production GPD اعمال کن، GPDCheck و Build/Sign را اجرا کن، سپس Run کامل و مسیر GDI/WPF/XPS را دوباره تأیید کن.
- پیش از هر تغییر کد، HEAD و checkpoint را دوباره بخوان. مراحل Core 3/3، OEM UI build/verify و driver packaging که PASS شده‌اند دوباره از صفر پیاده‌سازی نشوند؛ فقط بستهٔ وابسته پس از تغییر GPD باید بازساخته شود.
 
---

## ثبت گام بعدی ریشه‌یابی GDI — Run #361 — 2026-12-04

- کد تغییر‌یافته در Commit: bbb11b8444624319df78edc3f0bcff298ee6894b
- تغییر فقط در .github/workflows/build-windows.yml است؛ کد هسته، فیلتر، OEM UI و Setup تغییر نکرده‌اند.
- Run #361: https://github.com/ehsanahangar/hosaco/actions/runs/47264595730
- هدف Run: تفکیک اثر سه ویژگی CUSTOMSIZE تحت همان ریشهٔ واقعی Production:
  - LEGACY_CUSTOM: تعریف قابل‌مقایسه با Run #346 (MaxSize=28819، inset=473/946).
  - NEW_BOUNDS_OLD_INSET: سقف عرض جدید 29764 با inset قدیمی 473/946.
  - OLD_BOUNDS_ZERO_INSET: سقف عرض قدیمی 28819 با مبدأ صفر/full printable size.
- همهٔ سه variant از ریشهٔ Production شامل MasterUnits=1200، ResourceDLL=unires.dll، PrinterType=TTY و MaxCopies=1 ساخته می‌شوند؛ هر variant فقط یک تنظیم از CUSTOMSIZE را تغییر می‌دهد.
- قبل از Stage/Queue/Print، Workflow فیلدهای MaxSize، CustPrintableOriginX/Y و CustPrintableSizeX/Y را برای هر variant assert می‌کند.
- هر صف فقط NUL/File Port و مستقل است؛ تست‌های GDI default و explicit CUSTOMSIZE 300×400 اجرا می‌شوند. هیچ COM واقعی و فرمان حرکتی وجود ندارد.
- در زمان ثبت این الحاقیه، Run #361 در حال اجراست و هیچ نتیجه‌ای برای این سه variant PASS یا FAIL اعلام نشده است.
- گام بعد از پایان Run: بر اساس ماتریس واقعی فقط یک تغییر در GPD تولیدی انتخاب و با Build/GPDCheck/Smoke دوباره تأیید شود. هیچ مرحلهٔ PASSشدهٔ Run #360 از صفر تکرار نمی‌شود.

 
---

## اصلاح Workflow تشخیصی و Run #364 — 2026-12-04

### تصحیح و بستن Runهای نامعتبر #362 و #363
- Run #362 (SHA f4a824a593062612c970f4175bbeb5c85af9a7ee) و Run #363 (SHA 77172cb60d366507bc87ff34186c078ba69d9ac0) هر دو با conclusion=FAILURE و بدون حتی یک Job ثبت شدند (jobs total_count=0).
- علت، YAML/GitHub workflow ساختار نامعتبر بود: متن بخشی از اسکریپت PowerShell از انتهای Workflow و بیرون run block سرریز کرده بود. در کنار آن، یک خط جایگزینی CUSTOMSIZE نیز ناقص مانده بود.
- این Runها هیچ build/test/queue/print انجام ندادند؛ از آن‌ها هیچ نتیجهٔ سخت‌افزاری، GDI یا CUSTOMSIZE استخراج نمی‌شود و نباید دوباره بررسی محتوایی شوند.
- Run #361 نیز با SHA bbb11b8444624319df78edc3f0bcff298ee6894b روی نسخه‌ای اجرا شد که سه variant سفارشی جدید را به اجرای واقعی وصل نکرده بود؛ بنابراین نتایج آن Run برای سه variant جدید معتبر نیست.

### بازسازی Workflow — Commit a0f0f1a4...
- HEAD کد/Workflow جدید: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f
- Workflow از نسخهٔ سالم 8a51fb0d613ffaf6172d75a4ea6e396b246ba8b6 (3985 lines) بازسازی شد؛ فایل به 4055 خط رسید و fragmentهای خارج از YAML حذف شدند.
- بلوک PowerShell جایگزینی فرمان IN; کامل است.
- هر سه variant در آرایهٔ اجرایی قرار گرفته‌اند، برای هرکدام GPD مستقل ساخته می‌شود، سپس همان root Production اعمال می‌شود، فیلدهای CUSTOMSIZE assert می‌شوند و دو تست GDI اجرا می‌شوند.
- برای مقایسهٔ فیزیکی درست، کاغذهای استاندارد inbox TTY که روی MasterUnits=600 تعریف شده‌اند در variantهای تشخیصی به 1200 MasterUnits تبدیل می‌شوند.
- Variantها:
  1. PAPERADD_ROOT_LEGACY: MaxSize قدیمی 28819، حاشیه/printable inset قدیمی 473/946.
  2. PAPERADD_ROOT_NEWBOUNDS_OLDINSET: MaxSize جدید 29764، printable inset قدیمی 473/946.
  3. PAPERADD_ROOT_OLDBOUNDS_ZERO_INSET: MaxSize قدیمی 28819، مبدأ صفر و full printable size.
- هر variant با MasterUnits=1200، ResourceDLL=unires.dll، PrinterType=TTY و MaxCopies=1 ساخته می‌شود و فقط در NUL/File Port آزمایش می‌شود؛ GDI default و explicit 300x400 اجرا می‌شوند.

### Run #364 — اجرای معتبر در جریان
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47265516849
- SHA: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f
- GitHub اکنون دو Job را تشکیل داده است؛ Job هسته شروع شده و در Configure x64 build قرار دارد.
- هنوز نتیجه‌ای از سه variant نداریم. نتیجه فقط پس از اجرا و انتشار گزارش Smoke ثبت می‌شود.
- مراحل PASS قبلی که کدشان تغییر نکرده: هستهٔ 3/3 در Run #360؛ OEM UI Build/Verify در Run #360 و #359؛ V3 Build/Sign، GPDCheck و native queue registration در Run #360. CI جدید ممکن است به‌دلیل اجرای کامل Workflow آن‌ها را دوباره اجرا کند، اما از نظر پیاده‌سازی/طراحی Gateهای PASSشده تکرار نمی‌شوند مگر Fail شوند.
- نقطهٔ ادامه: Run #364 را دنبال کن و پس از تولید Artifact، فقط جدول سه variant و گزارش GDI را بررسی کن. اگر YAML/Job/variant setup fail شود، همان علت ثبت و اصلاح می‌شود؛ هیچ مقدار GPD بدون خروجی آزمایش تغییر production نمی‌کند.

 
### Run #364 — Gateهای اولیهٔ Driver Job — PASS — ثبت تدریجی
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47265516849
- SHA کد/Workflow: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f
- Job هسته قبلاً در همین Run با SUCCESS و 3/3 تست PASS شده است.
- Job ساخت Driver تا این لحظه از موارد زیر عبور کرده است:
  1. Restore رسمی WDK و Windows SDK — PASS
  2. Locate Visual Studio/MSBuild — PASS
  3. ساخت گواهی Self-Signed موقت فقط برای امضای CI — PASS
- مرحلهٔ جاری در زمان این ثبت: Build فیلتر XPS، ساخت CAT و امضا — IN_PROGRESS.
- هیچ نتیجه‌ای برای variantهای CUSTOMSIZE هنوز ثبت نشده است.

 
### Run #364 — فیلتر XPS Build/Sign — PASS
- Job: Build and sign XPS printer-driver test package.
- Run: 47265516849؛ SHA: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f.
- مرحلهٔ Build XPS filter, create CAT and sign package: **SUCCESS**.
- Gateهای Restore WDK/SDK، Locate Visual Studio و CI signing certificate که در ثبت قبلی آمده‌اند نیز PASS باقی می‌مانند.
- مرحلهٔ جاری: Build and verify native HOSACO Printing Preferences plug-in — IN_PROGRESS.
- هنوز هیچ نتیجه‌ای دربارهٔ سه variant جدید و GDI isolation نداریم.

 
### Run #364 — OEM UI / PrintTicket و Setup — PASS
- Run: 47265516849؛ SHA کد/Workflow: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f.
- Build and verify native HOSACO Printing Preferences plug-in: **SUCCESS**.
- آزمون HosacoVerifyPlugin، DEVMODE پیش‌فرض و رفت‌وبرگشت private settings میان DEVMODE و PrintTicket را گذراند.
- Set up .NET 8 for the self-contained HOSACO installer: **SUCCESS**.
- مراحل قبلی همین Run نیز PASS: WDK/SDK restore، locate VS، CI signing certificate، XPS filter build/CAT/sign.
- مرحلهٔ جاری: Build WPF XPS pipeline smoke utility — IN_PROGRESS.
- این PASSها فقط build/verify افزونه‌اند؛ هنوز نصب OEM UI در صف V3 و نمایش واقعی آن در پنجرهٔ Printing Preferences تأیید نهایی نشده است.

 
### Run #364 — WPF/XPS، بسته‌ها و GPDCheck — PASS
- Run: 47265516849؛ SHA: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f.
- Build WPF XPS pipeline smoke utility: **SUCCESS**.
- Assemble signed x64 driver package: **SUCCESS**.
- Build diagnostic packages:
  - Minimal V4 queue isolation: **SUCCESS**.
  - Plain baseline V4 package: **SUCCESS**.
  - Plain baseline V3 Unidrv package: **SUCCESS**.
  - Generic-style V3 Unidrv package: **SUCCESS**.
  - Production V3 XPSDrv package: **SUCCESS**.
- Validate GPD syntax with WDK GPDCheck: **SUCCESS**.
- مرحلهٔ جاری هنگام ثبت: Build and verify standalone HOSACO HC-630 V3 installer — IN_PROGRESS.
- سه CUSTOMSIZE variant هنوز اجرا/نتیجه‌گیری نشده‌اند.

 
---

## ریشه‌یابی تکمیلی Run #364 — نتیجهٔ سه CUSTOMSIZE variant و شکست GDI — 2026-12-04

### شواهد Artifact
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47265516849
- SHA اجرایی: a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f
- Artifact تشخیصی: HOSACO-HC630-Driver-x64-Test، ID=15809455756
- فایل گزارش: queue-smoke-test.txt داخل Artifact.
- ZIP دانلودشده در محیط کار: /mnt/data/HOSACO-HC630-Driver-x64-Test-Run364.zip
- فایل‌های بازشده در /mnt/data/hosaco_run364/ هستند.

### نتیجهٔ معتبر سه variant قبلی — PASS
هر سه variant، در همان ریشهٔ Production (MasterUnits=1200، ResourceDLL=unires.dll، PrinterType=TTY، MaxCopies=1) و در صف‌های NUL/File Port مستقل ایجاد شدند و GDI default و GDI explicit 300×400 هر دو PASS شدند:
1. PAPERADD_ROOT_LEGACY — MaxSize قدیمی 28819 و inset ده‌میلی‌متری: QUEUE PASS، GDI default PASS، GDI 300×400 PASS.
2. PAPERADD_ROOT_NEWBOUNDS_OLDINSET — MaxSize جدید 29764 (تا عرض 630mm) و inset قدیمی: QUEUE PASS، GDI default PASS، GDI 300×400 PASS.
3. PAPERADD_ROOT_OLDBOUNDS_ZERO_INSET — MaxSize قدیمی 28819 و مبدأ صفر/full printable area: QUEUE PASS، GDI default PASS، GDI 300×400 PASS.
- نتیجهٔ منطقی: افزایش سقف عرض از 610 به 630 mm و حذف inset 10 mm هیچ‌کدام به‌تنهایی علت شکست GDI قبلی نیستند.
- **توجه:** این variantها در Run #364 فقط تست خالی PrintGdiStartDocControl را اجرا کرده‌اند؛ آن‌ها تست رسم بردار PrintGdiVector و تولید PDL را اجرا نکرده‌اند. بنابراین فقط StartDoc/EndPage کنترل‌شده تأیید شده است، نه مسیر واقعی برداری.

### ماتریس Production GPD روی TTY INF
- Production GPD با include مربوط به MSxpsinc و بدون PageMirrorImage روی known-good TTY INF queue ایجاد شد: PASS.
- همان Production GPD با حذف فقط include مربوط به MSxpsinc queue ایجاد شد: PASS.
- حالت WITH_PAGEMIRROR در ایجاد صف FAIL شد؛ در این مسیر PageMirrorImage نباید به Unidrv/GPD افزوده شود.
- این ماتریس فعلاً فقط queue creation را آزمایش کرده، نه GDI vector print.

### خطای دقیق GDI روی صف اصلی V3
- صف اصلی V3 XPSDrv در Run #364 ایجاد شد و PrintProcessor=WinPrint، Datatype=RAW بود.
- GDI default-size control روی صف اصلی: FAIL در StandardPrintController.OnEndPage با Win32Exception (0x80004005): The operation completed successfully.
- GDI explicit CUSTOMSIZE 300×400 روی صف اصلی: همان شکست در OnEndPage با Win32Exception (0x80004005).
- GDI control روی صف Microsoft Generic / Text Only: PASS.
- GDI control روی صف HC-630 CUSTOMSIZE/Unidrv: FAIL در StandardPrintController.OnStartPrint با Win32Exception (6): The handle is invalid.
- WPF/XPS روی صف اصلی V3: PASS و 1445 بایت PDL تولید شد.
- این دو خطای GDI در دو مرحلهٔ متفاوت رخ می‌دهند: Unidrv control در StartPrint/StartDoc، اما V3 XPSDrv queue در EndPage. هنوز ثابت نشده که یک علت مشترک دارند.
- در log، OnEndPage پیام HRESULT عمومی می‌دهد و علت واقعی failure در PrintService Event log یا filter trace به‌صراحت ثبت نشده است؛ نباید آن را به CUSTOMSIZE، PageMediaSize یا PrintTicket نسبت داد بدون تست تفکیکی.

### نتیجهٔ Run #364
- Job هسته: SUCCESS؛ 3/3 tests PASS.
- Driver Job: تمام مراحل Build/Sign، OEM UI Build/Verify، .NET Setup، GPDCheck، build بستهٔ V3 و ثبت/ساخت صف V3 PASS.
- WPF/XPS: PASS.
- GDI: FAIL؛ دروازهٔ نهایی Smoke FAIL و به همین علت Standalone installer/File Capture، PathClip installer smoke و Setup Artifact انتشار SKIPPED شدند.
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47265516849

### نقطهٔ ادامه — تست بعدی بدون تکرار سه variant خالی
1. سه variant PAPERADD_ROOT_* را دوباره از ابتدا ایجاد نکن. فقط در صورت نیاز همان queue generation را reuse کن یا تنظیماتشان را به آزمون بعدی منتقل کن.
2. یک mode تشخیصی در XpsPipelineSmoke اضافه کن که همان تست vector GDI (PrintGdiVector) را روی queue انتخابی اجرا کند؛ با capture مستقل Local File Port و assert روی PrintPage/job completion و فایل خروجی. خروجی Unidrv TTY نباید به‌عنوان PDL مخصوص HC-630 تفسیر شود؛ فقط برای تشخیص سلامت GDI drawing/spool است.
3. همین GDI vector test را روی سه queue دارای root variant قبلی اجرا کن؛ همچنین روی دو Production GPD compatibility queue (با MSxpsinc و بدون MSxpsinc) که با known-good TTY INF ساخته می‌شوند.
4. روی صف اصلی V3، instrumentation فیلتر را افزایش بده تا failure در مرحلهٔ Initialize/ProcessDocument/FixedPage/GetPrintTicket/Render/Close با HRESULT دقیق در گزارش CI ثبت شود. OnEndPage به‌تنهایی محل failure را مشخص نمی‌کند.
5. برای جداسازی filter از GPD، یک V3 queue diagnostic با GPD known-good و همان filter/config/pipeline نصب کن؛ سپس همان GDI vector print را روی آن اجرا کن. تمام queue/portها موقت و NUL/File Port باشند.
6. فقط پس از اثبات علت، یک تغییر production انتخاب کن؛ هیچ تغییر حدسی PageMirrorImage، MasterUnits یا media bounds نده.
7. بعد از هر Gate، نتیجه و SHA/Run را در همین checkpoint ثبت کن. Artifact نهایی Setup 1.4.0 تا PASS کامل GDI/XPS/file-install و OEM UI نصب‌شده صادر نشود.

### عدم تغییرات ایمنی
- این Run و Artifact هیچ COM واقعی را باز نکردند و هیچ حرکت فیزیکی HC-630 رخ نداد.
- صف‌های ایجادشده در CI ایزوله بوده‌اند. سیاست صف‌های واقعی کاربر، WinPrint/RAW و COM9 تغییر نمی‌کند.


---

## مرحلهٔ جدید — GDI Vector File-Port و HRESULT مرحله‌ای فیلتر — 2026-12-04

### Commit کد
- Branch: hc630-standalone-driver-v1
- Commit: ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c
- Message: test: trace XPS filter stages and run GDI vector file-port matrix
- Run خودکار: #365 — https://github.com/ehsanahangar/hosaco/actions/runs/47269877694
- SHA اجراشده: ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c
- وضعیت هنگام ثبت: **QUEUED**؛ هیچ Gate این Commit هنوز PASS اعلام نشده است.

### تغییرات جدید — هنوز منتظر CI
1. فایل driver-core/tests/XpsPipelineSmoke/Program.cs:
   - CLI جدید: --gdi-vector-smoke <printer-queue> <capture-file>
   - حالت CUSTOMSIZE نیز با دو مقدار صدم اینچ پشتیبانی می‌شود: 300×400.
   - قبل از چاپ، از Windows Print Queue بررسی می‌شود که PortName دقیقاً همان Local File Port خواسته‌شده باشد؛ ارسال به پورت دیگری پذیرفته نیست.
   - PrintDocument یک مستطیل و خط واقعی با GDI رسم می‌کند، PrintPage را بررسی می‌کند و انتظار دارد فایل خروجی غیرخالی و پایدار شود.
   - برای queueهای TTY/Unidrv صرفاً سلامت GDI drawing/spooling و وجود دادهٔ چاپی سنجیده می‌شود؛ خروجی به‌عنوان HP-GL یا PDL تولیدی HC-630 تفسیر نمی‌شود.

2. فایل .github/workflows/build-windows.yml:
   - helper موقت Invoke-GdiVectorFilePortDiagnostic برای ساخت صف clone، افزودن Local File Port، چاپ برداری و حذف صف/Port موقت اضافه شده است.
   - سه variant دقیق Run #364 دوباره برای تست خالی StartDoc/custom-control اجرا نمی‌شوند؛ فقط تست جدید GDI Vector روی آن‌ها اجرا می‌شود:
     - PAPERADD_ROOT_LEGACY
     - PAPERADD_ROOT_NEWBOUNDS_OLDINSET
     - PAPERADD_ROOT_OLDBOUNDS_ZERO_INSET
   - برای هر variant دو حالت Default و CUSTOMSIZE 300×400 روی صف clone ایزوله با WinPrint/RAW و Local File Port اجرا می‌شود.
   - در ماتریس Production GPD با known-good TTY INF، فقط FULL و NO_MSXPSINC دو حالت Default و CUSTOMSIZE vector را اجرا می‌کنند؛ WITH_PAGEMIRROR به‌دلیل شکست queue creation قبلی دوباره برای چاپ اجرا نمی‌شود.
   - فایل‌های capture به artifacts/HOSACO-GDI-Vector-Diagnostics منتقل و در Artifact مستقل Workflow بارگذاری می‌شوند. Port/Queue clone فقط بعد از آزمون پاک می‌شود؛ فایل شواهد داخل Artifact باقی می‌ماند.
   - خلاصهٔ queue-smoke-test.txt، status هر vector job را تفکیک می‌کند.

3. فایل driver-core/windows-filter/HOSACOFilter.cpp:
   - تابع FilterStageFailure کدهای diagnostic Win32 در بازهٔ 0x6A01 تا 0x6A0C تولید می‌کند. این کدها در HRESULTهای PrintService قابل تفکیک هستند و مرحلهٔ خطا را مشخص می‌کنند؛ Trace نیز HRESULT اصلی را قبل از تبدیل ثبت می‌کند.
   - Stage 1/2: InitializeFilter RequestReader/RequestWriter.
   - Stage 3: GetXpsPart.
   - Stage 4/5/6: FixedPage GetStream / ReadMarkup / RenderFixedPage.
   - Stage 7: Job-size limit.
   - Stage 8: WriteAll.
   - Stage 10: FlushData.
   - Stage 11/12: no rendered pages / unsupported multi-page.
   - شکست QueryInterface مربوط به IPrintWriteStreamFlush به‌عنوان خطای چاپ جدید تلقی نمی‌شود؛ رفتار قبلی حفظ شده و فقط Trace می‌شود.
   - این کدها فقط تشخیص خطای فیلترند؛ اگر GDI پیش از ورود Job به XPS pipeline شکست بخورد، ممکن است هیچ کد stage-specific از فیلتر ثبت نشود.

### مرحلهٔ قبل که تکرار نمی‌شود
- نتایج Run #364 و سه empty GDI StartDoc/custom control آن‌ها در بخش قبلی checkpoint ثبت شده‌اند.
- این مرحله دیگر همان empty StartDoc را برای سه variant تکرار نمی‌کند؛ GDI vector واقعی را با Local File Port می‌سنجد.
- ماتریس سه variant همان ساختار اندازه/حاشیهٔ قبلی را حفظ می‌کند تا فقط نوع آزمون از empty به vector تغییر کند؛ تغییر تولیدی GPD انجام نشده است.
- مراحل PASS قبلی Build/Sign، OEM UI Build/Verify، GPDCheck و core tests از صفر طراحی یا اصلاح نشده‌اند؛ Workflow همچنان آن‌ها را در Run تازه برای همان Commit build/validate می‌کند.

### سیاست ایمنی
- تمام صف‌های vector diagnostic موقت هستند؛ Port هر صف clone یک مسیر فایل محلی در RUNNER_TEMP است.
- برای این تست‌ها COM باز نمی‌شود و هیچ فرمان حرکتی به HC-630 ارسال نمی‌شود.
- صف‌های واقعی و غیرمرتبط کاربر، PortName، PrintProcessor=WinPrint، Datatype=RAW و COM9 دست‌نخورده می‌مانند.

### نقطهٔ ادامه
1. ابتدا Run #365 را تا پایان دنبال کن؛ قبل از تغییر کد، نتایج core test و driver build و دو ماتریس GDI vector را جداگانه بررسی کن.
2. اگر Build برنامه یا فیلتر fail شد، فقط خطای تازهٔ همان Build را اصلاح کن.
3. اگر root variants و TTY compatibility vectorها PASS شدند اما main V3 GDI fail ماند، از Event 824 و diagnostic HRESULTهای 0x80076A01–0x80076A0C برای تعیین مرز خطا استفاده کن.
4. اگر همهٔ TTY vectorها Fail شدند، مسیر GDI/Unidrv/Local Port را مستقل از فیلتر XPS بررسی کن.
5. مرحلهٔ diagnostic V3 queue با GPD known-good و همان filter/config/pipeline در صورت نیاز بعدی باقی است؛ هنوز پیاده‌سازی نشده است.
6. Artifact نهایی Setup 1.4.0 تا PASS کامل GDI/XPS، نصب File-Port، نصب OEM UI و تست تنظیمات PrintTicket صادر نشود.

 
### به‌روزرسانی Gate هسته — Run #365 — PASS
- Run #365: https://github.com/ehsanahangar/hosaco/actions/runs/47269877694
- Commit کد اجراشده: ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c
- Job «Build and test Windows core; package hardware test utility»: SUCCESS.
- CMake/MSVC x64 build: SUCCESS.
- ProtocolTests: PASS.
- XpsGeometryTests: PASS.
- XpsDirectWriteFontTests: PASS.
- CTest: 3/3 tests passed, zero failures.
- Artifact آزمون قلم نیز در همین Job ساخته و بارگذاری شد؛ این فقط بستهٔ ابزار آزمون است و هیچ تست فیزیکی یا COM در CI اجرا نشده است.
- Job دوم «Build and sign XPS printer-driver test package» در زمان ثبت این append هنوز در حال اجرا بود؛ هیچ نتیجه‌ای برای آن ثبت نمی‌شود.
- بنابراین Gate هسته برای SHA این Run تأیید شده است و تا تغییر وابسته‌ای که این تست‌ها را بشکند، نیازی به بازطراحی یا اصلاح هسته وجود ندارد.

 
### Run #365 — Setup toolchain Gate — PASS
- در همان Run #365 و SHA کد ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c:
  - Restore official WDK and Windows SDK NuGet packages: **SUCCESS**.
  - Locate Visual Studio: **SUCCESS**.
- مرحلهٔ جاری هنگام ثبت: Create ephemeral local test-signing certificate.
- این دو مرحلهٔ Toolchain برای SHA این Run تأیید شده‌اند و نیازی به تکرار دستی/اصلاح ندارند؛ Job همان Run ادامه می‌یابد.

 
### Run #365 — Filter, OEM UI وSetup Toolchain — PASS
- در Run #365 با SHA ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c:
  - Build XPS filter, create CAT and sign package: **SUCCESS**.
  - Build and verify native HOSACO Printing Preferences plug-in: **SUCCESS**.
  - Setup .NET 8 for the self-contained HOSACO installer: **SUCCESS**.
- افزونهٔ Native UI در این Gate همان آزمون HosacoVerifyPlugin و رفت‌وبرگشت DEVMODE/PrintTicket را اجرا کرده است؛ تست نصب افزونه در صف واقعی/ایزوله در این Gate نیست و هنوز باید بعد از Package/Queue Smoke انجام شود.
- مرحلهٔ جاری هنگام ثبت: Build WPF XPS pipeline smoke utility — IN_PROGRESS.
- مراحل PASSشدهٔ WDK/SDK restore، Locate Visual Studio، ساخت گواهی موقت، filter Build/Sign، OEM UI Build/Verify و .NET Setup برای همین SHA ثبت شدند؛ در ادامه دوباره از صفر ساخته یا تغییر داده نشوند مگر CI بعدی شکست یا تغییر وابسته را نشان دهد.

 
### Run #365 — Installer Build/Verify وPathClip package — PASS
- در همان Run #365 و SHA ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c:
  - Build and verify standalone HOSACO HC-630 V3 installer: **SUCCESS**.
  - Prepare isolated PathClip Test driver package and installer: **SUCCESS**.
- Gateهای قبلی همین Run نیز PASS هستند: WDK/SDK restore، Locate VS، گواهی موقت، XPS filter build/CAT/sign، OEM UI Build/Verify، .NET Setup، WPF/XPS utility، signed x64 package، diagnostic V4/V3 Unidrv packages و GPDCheck.
- مرحلهٔ جاری هنگام ثبت: Smoke-test native driver registration and queue creation — IN_PROGRESS.
- Artifact نصب Setup 1.4.0 هنوز آمادهٔ انتشار نیست؛ Build/Verify نصب‌کننده معادل نصب صف و File-Port/GDI smoke نیست.


---

## بازبینی نهایی Run #365 و اصلاح مثبت کاذب GDI — 2026-12-04

### شناسه‌ها و نتیجهٔ معتبر Run
- Run: **#365**؛ ID: `47269877694`.
- SHA اجراشده: `ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c`.
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47269877694
- نتیجهٔ کلی: **FAIL** در Job درایور؛ Job هسته **PASS**.
- CMake/MSVC x64 و سه تست ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests: **3/3 PASS**.
- WDK/SDK restore، Locate Visual Studio، گواهی موقت، XPS filter Build/CAT/sign، OEM Printing Preferences Build/Verify، .NET 8 setup، WPF/XPS Smoke utility build، ساخت بستهٔ x64، بسته‌های تشخیصی، GPDCheck، Build/Verify نصب‌کنندهٔ V3 و بستهٔ PathClip: **PASS**.
- مرحلهٔ Smoke صف اجرا شد، اما دروازهٔ نهایی چاپ عبور نکرد. مراحل نصب File-Port برای Setup و PathClip و انتشار Setup نهایی به علت شرط نهایی **SKIPPED** شدند.
- Artifact درایور: ID `15811255679`، SHA256 ZIP: `736ccc50940507e09326a2659c486649e60987d1a098476f55c8b6f20fbe2fbb`.
- Artifact ماتریس GDI: ID `15811170792`، SHA256 ZIP: `2942d399a12d288baf299ffdd2a4bb9a76a01ec1e144fa03bdff9c57cbb4a4a3`.

### اصلاح تفسیر ماتریس GDI Vector
- Artifact مستقل GDI ده فایل Capture دارد: شش مورد برای سه Root Variant (Default و CUSTOMSIZE 300×400) و چهار مورد برای Production GPD با TTY INF (FULL و NO_MSXPSINC، هرکدام Default و CUSTOMSIZE).
- بررسی بایت‌به‌بایت تمام ۱۰ فایل نشان داد هر فایل دقیقاً **۱ بایت** و محتوای آن فقط `0x0C` (Form Feed) است.
- در نسخهٔ Run #365 از `RunGdiVectorFilePortSmoke`، شرط PASS فقط رسیدن رویداد PrintPage، وجود فایل غیرخالی و پایدار بود. محتوای فایل بررسی نمی‌شد؛ بنابراین Form Feed تنها به‌اشتباه PASS گزارش شد.
- نتیجهٔ قبلی «PASS» برای هر ۱۰ مورد **لغو و به NOT VERIFIED / false positive** تنزل داده می‌شود. هیچ‌یک، خروجی واقعی خطوط/بردار را ثابت نکرده‌اند. PASSهای queue creation در Run #364 نیز همان‌طور که ثبت شده بود فقط مربوط به ساخت صف و GDI خالی StartDoc هستند و به این اصلاح ربطی ندارند.
- سه Root Variant قبلی در Run #364 و #365 دوباره از ابتدا بازطراحی نشده‌اند؛ Run #365 آزمون متفاوت GDI vector را اجرا کرد اما assertion آن ناکافی بود.
- دو صف Compatibility با Production GPD و TTY INF نیز فقط یک Form Feed ثبت کردند؛ از این ماتریس نمی‌توان نتیجه گرفت include مربوط به MSxpsinc علت یا راه‌حل GDI است.
- در صف اصلی V3، WPF/XPS همچنان **PASS** شد و فایل `WPF-XPS.pdl` به‌اندازهٔ 1445 بایت PDL معتبر دارد. رویداد PrintService شمارهٔ 307 برای Job 16، یک صفحه و 9884 بایت چاپ‌شده را ثبت کرده و Event 842 خطای print processor را صفر گزارش می‌کند.
- کنترل GDI روی Generic / Text Only در این Run **PASS** بود، اما این کنترل اثبات چاپ برداری HC-630 نیست. کنترل CUSTOMSIZE روی Unidrv و مسیر Win32 GDI صف V3 **FAIL** ماندند.
- در Artifact/گزارش Run #365، Event 824 یا HRESULT مرحله‌ای `0x80076A01–0x80076A0C` برای شکست Win32 GDI مشاهده نشد. در نتیجه هنوز علت شکست GDI به مرحلهٔ مشخص XPS filter نسبت داده نشده است.
- ثبت صف V4 تولیدی و صف‌های تشخیصی Unidrv نیز مستقل از GDI همچنان با خطای ثبت/ساخت صف مواجه است: `AddPrinterW` خطای Win32 1003 / `0x800703EB` داد و PrintUIEntry با exit code صفر صف مورد انتظار را نساخت. این موضوع از PASS شدن Build/Verify بسته جداست.

### اصلاح ابزار تست در Commit بعدی
- Commit: `0995866e84b5c75f606aa3d7c3fbf0b363766992`.
- پیام: `test: reject form-feed-only GDI captures`.
- فایل: `driver-core/tests/XpsPipelineSmoke/Program.cs`؛ blob SHA جدید: `e5084411b05ca6146927a2a86f02376f5690d600`.
- `RunGdiVectorFilePortSmoke` اکنون محتوای capture را می‌خواند و اگر فایل فقط از بایت‌های Form Feed (`0x0C`) تشکیل شده باشد، با پیام صریح FAIL می‌دهد. گزارش PASS فقط می‌گوید دادهٔ غیر-Form-Feed دریافت شده؛ نه اینکه هندسه/شکل یا HP-GL به‌طور قطعی تأیید شده باشد.
- این patch فقط ابزار تست را تغییر داده است؛ هیچ GPD، INF، PrintTicket، queue/port یا منطق تولید PDL تغییر نکرده است.
- Run اعتبارسنجی اصلاح: **#366**؛ ID: `47273465599`؛ SHA: `0995866e84b5c75f606aa3d7c3fbf0b363766992`؛ هنگام ثبت این بخش: **IN_PROGRESS**. تا پایان این Run هیچ نتیجهٔ تستی برای patch جدید اعلام نمی‌شود.

### نقطهٔ ادامهٔ لازم
1. ابتدا Run #366 و Artifact جدید آن را بررسی کن؛ نتایج قبلی Build/Sign و Core در #365 برای SHA قبلی PASS شده‌اند اما به SHA جدید تعمیم خودکار نده.
2. انتظار می‌رود ۱۰ capture یک‌بایتی قدیمی دیگر PASS نشوند؛ نتیجه را فقط از گزارش و Artifact Run #366 تعیین کن.
3. اگر ماتریس با assertion جدید FAIL شد، همان FAIL را به‌عنوان نتیجهٔ معتبر ثبت کن؛ root variants و empty StartDoc را دوباره اجرا نکن.
4. برای اثبات واقعی GDI باید صف/درایور مرجع دارای قابلیت خروجی گرافیکی واقعی انتخاب شود و با capture محتوایی/PrintService event معتبر مقایسه گردد. صف TTY صرفاً Text-Only را بدون اثبات پشتیبانی Graphics به‌عنوان مرجع برداری قبول نکن.
5. شکست GDI صف اصلی V3 را جدا از ماتریس TTY پیگیری کن؛ اگر PrintService و filter stage trace همچنان مرحلهٔ مشخص ندهند، مرحلهٔ بعدی instrument کردن مسیر GDI-to-XPS و بررسی اینکه Job اصلاً وارد XPS filter می‌شود یا نه است.
6. هیچ اصلاح حدسی روی GPD تولیدی، MaxSize، printable origin/inset، MSxpsinc یا PageMirrorImage انجام نده.
7. Setup نهایی 1.4.0 تا PASS معتبر مسیر WPF/XPS و GDI موردنیاز، نصب صف File-Port، نصب OEM UI و تست تنظیمات PrintTicket منتشر نشود.

### ایمنی
- Run #365 و ماتریس‌های آن فقط با Local File Port/NUL انجام شدند؛ هیچ COM واقعی باز نشد و هیچ فرمان حرکتی به HC-630 ارسال نشد.
- هیچ تغییری روی صف واقعی کاربر، پورت COM9 یا PrintProcessor/Datatype صف‌های غیرمرتبط اعمال نشد.


---

## نتیجهٔ نهایی Run #366 و مقایسه با آخرین GDI موفق Run #337 — 2026-12-04

### Run #366 — اعتبارسنجی اصلاح Form Feed — FAIL معتبر
- Run: **#366**؛ ID: `47273465599`؛ لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47273465599
- SHA اجرایی: `0995866e84b5c75f606aa3d7c3fbf0b363766992`.
- نتیجهٔ کلی: **FAIL** در Job درایور؛ Job هسته **SUCCESS**.
- Core: CMake/MSVC x64 موفق؛ ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests همگی PASS؛ CTest برابر **3/3** و صفر شکست.
- Job درایور:
  - WDK/SDK restore، Locate VS، گواهی موقت، XPS filter Build/CAT/sign، Native OEM UI Build/Verify، .NET 8 setup، ابزار WPF/XPS، بستهٔ x64، بسته‌های تشخیصی V4/V3، GPDCheck، Setup Build/Verify و PathClip package preparation: **SUCCESS**.
  - Smoke ثبت درایور/صف اجرا شد؛ ماتریس GDI و Gate نهایی چاپ **FAIL**.
  - نصب‌کنندهٔ File-Port، PathClip installer smoke و انتشار Setup نهایی به علت Gate شکست‌خورده **SKIPPED**.
- Artifact اصلی: ID `15812990713`؛ حجم 2,213,297 بایت؛ SHA256 ZIP: `5058c8b3b2999906290b84510f0b99af69e552c2a2c0ff4a4b2f17284d1b736f`.
- گزارش `queue-smoke-test.txt`: SHA256 `dbb80a23c8ec5355f2c1e49ac9bd0f8772b3c671c957c7c4cfea262a59457524`.
- Artifact مجزای GDI Vector به دلیل اینکه همهٔ تست‌ها به‌درستی FAIL شدند تولید نشد؛ گزارش کامل ده FAIL در Artifact اصلی موجود است.

### اثبات رفع مثبت کاذب — 10/10 ماتریس اکنون FAIL درست
- patch در `driver-core/tests/XpsPipelineSmoke/Program.cs`، Commit `0995866e84b5c75f606aa3d7c3fbf0b363766992` و blob `e5084411b05ca6146927a2a86f02376f5690d600` اجرا شد.
- هر ۱۰ تست قبلیِ Run #365 اکنون از همان نقطهٔ assertion به‌درستی **FAIL** می‌شوند: فایل مقصد فقط `0C` (Form Feed) دارد؛ هیچ payload گرافیکی غیر-Form-Feed ثبت نشده است.
- شش تست روی سه Root Variant قبلی (Default و CUSTOM300X400) و چهار تست روی Production GPD/TTY INF (FULL و NO_MSXPSINC) همگی با همین علت FAIL شدند.
- صف‌های Root Variant و دو صف Compatibility ساخته شدند (queue creation موفق)، اما خروجی برداری از هیچ‌کدام اثبات نشد. نتایج queue creation را از GDI result جدا نگه دار.
- این نتیجه نشان می‌دهد اشکال assertion در Run #365 رفع شد؛ **به معنی رفع GDI یا اثبات خرابی خود GPDهای TTY نیست**.
- Run #366 روی صف اصلی V3: GDI control و GDI vector همچنان در `StandardPrintController.OnEndPage` با Win32Exception `0x80004005` / پیام «The operation completed successfully» **FAIL**؛ WPF/XPS **PASS** و مسیر PDL آن سالم باقی ماند.
- کنترل Generic/Text Only فقط کنترل سلامت پایهٔ صف/StartDoc است؛ از آن نباید پشتیبانی برداری HC-630 استنتاج شود.
- هیچ Event 824 یا HRESULT مرحله‌ای `0x80076A01–0x80076A0C` برای شکست GDI در شواهد Run #366 ثبت نشد؛ هنوز ورود Job GDI به XPS filter اثبات نشده است.
- فایل/گزارش ثابت نمی‌کند COM یا دستگاه واقعی استفاده شده باشد؛ این تست‌ها صرفاً CI و Local File Port بوده‌اند.

### مرجع بازگشت قابلیت GDI — Run #337 موفق
- Run: **#337**؛ ID: `47148427352`؛ SHA: `a284cdee795bd94d98eeb5a3e95a2c1d022a3173`.
- نتیجهٔ Workflow: **SUCCESS**؛ Job هسته و Job درایور هر دو SUCCESS.
- در صف اصلی V3 در همان Run:
  - GDI خالی/default control: PASS.
  - GDI explicit CUSTOMSIZE 300×400 control: PASS.
  - Win32 GDI vector: **PASS** و فایل معتبر 76 بایتی HC-630 PDL تولید شد.
  - WPF/XPS: PASS و 1309 بایت PDL تولید شد.
  - کنترل جداگانهٔ CUSTOMSIZE/Unidrv diagnostic همچنان error 6 در OnStartPrint داشت؛ آن شکست را با صف اصلی V3 یکی نکن.
- Artifact درایور Run337: ID `15747278691`; فایل `HOSACO-V3-XPSDrv-PDL-Capture/Win32-GDI.pdl` دارای 76 بایت HP-GL معتبر بود:
  `IN; PA0,0; PU...; PD...; PU0,0;!PG;`
- تفسیر: **Run #337 شاهد معتبر عملکرد GDI روی صف اصلی V3 است**؛ Runهای #365 و #366 پسرفت واقعی در همان مسیر را نشان می‌دهند. اینکه workflow #337 SUCCESS بود به معنی PASS شدن تمام صف‌های V4/Unidrv تشخیصی نیست؛ گزارش Queue Smoke آن Run همچنان شکست‌های جداگانهٔ تشخیصی داشت.

### اختلاف‌های مستند بین Run #337 و #365 — دو متغیر اصلی برای جداسازی
1. **GPD / CUSTOMSIZE geometry**
   - Run337: `*MaxSize: PAIR(28819, 235276)`؛ printable origin برابر 473/473 و printable size برابر PhysPaperWidth/Length منهای 946؛ حاشیهٔ renderer حدود 10mm.
   - Run365: `*MaxSize: PAIR(29764, 235276)`؛ printable origin صفر/صفر و printable size برابر کل PhysPaperWidth/Length.
   - اختلاف فعلی در GPD به محدودهٔ CUSTOMSIZE محدود است؛ هنوز ثابت نشده این تغییر علت GDI failure باشد.
2. **OEM UI / PrintTicket Provider**
   - در V3 INF مربوط به Run337، `OEMConfigFile1=HOSACOUI.dll` و فایل `HOSACO-HC630-V3.ini` وجود نداشت.
   - در Run365، INF فایل‌های `HOSACO-HC630-V3.ini` و `HOSACOUI.dll` را به DependentFiles/CopyFiles اضافه کرد و INI، `OEMConfigFile1=HOSACOUI.dll` را به Unidrv معرفی می‌کند.
   - افزونهٔ جدید هر دو interface `IPrintOemUI` و `IPrintOemPrintTicketProvider` را پیاده‌سازی می‌کند و `ConvertDevModeToPrintTicket`، `ConvertPrintTicketToDevMode` و `SetPageMediaSizeTicket` را اجرا می‌کند.
   - CI، `HosacoVerifyPlugin` و round-trip داخلی DEVMODE/PrintTicket را PASS کرده است؛ اما این تست مستقل، رفتار provider در صف نصب‌شده و تعاملش با GDI واقعی را نمی‌سنجد.
   - بنابراین OEM UI/PrintTicket یک **فرضیهٔ تشخیصی مهم** است، نه علت اثبات‌شده.
- کد اصلی `PrintGdiVector` در #337 و #365 تقریباً همان مسیر `PrintDocument + StandardPrintController + DrawRectangle` را دارد؛ نسخهٔ #365 خط مورب و optional CUSTOMSIZE نیز اضافه کرده است. در آزمون default، media size صریح ارسال نمی‌شود؛ پس تغییر رسم به‌تنهایی توضیح کافی برای شکست حتی GDI empty control نیست.

### نقطهٔ ادامه — دو تست A/B جداگانه، بدون تغییر Production
1. **A/B شمارهٔ 1 — OEM UI Off:** یک پکیج تشخیصی clone از GPD/Filter/INF فعلی بساز که فقط [OEMFiles] / `OEMConfigFile1=HOSACOUI.dll` و dependent OEM UI را در clone غیرفعال کند؛ سایر فایل‌ها و GPD فعلی بدون تغییر بمانند. روی Local File Port همان GDI empty/default، CUSTOMSIZE و vector را اجرا کن. نسخهٔ اصلی با OEM UI روشن فقط برای کنترل مقایسه شود.
2. **A/B شمارهٔ 2 — Legacy CUSTOMSIZE GPD:** با OEM UI و Filter فعلی، فقط بلوک PaperSize/CUSTOMSIZE را از نسخهٔ Run337 به clone تشخیصی GPD برگردان؛ باقی GPD، INF و DLLها عین نسخهٔ فعلی بماند. همان سه GDI probe را روی Local File Port اجرا کن.
3. برای هر A/B، ابتدا تأیید کن صف دقیقاً DriverName/GPD/ConfigFile/DependentFiles مدنظر را بارگذاری کرده است؛ بعد PrintService Eventها، JobId، تعداد صفحات، PrintTicket و فایل capture را ثبت کن. PASS فقط وقتی است که payload واقعی و قابل‌تفسیر HC-630 PDL از صف V3 حاصل شده باشد؛ صرف ساخت صف یا Form Feed کافی نیست.
4. نتیجه‌های دو متغیر را به‌صورت مستقل ثبت کن؛ در یک commit هر دو را با هم عوض نکن و تا نتیجهٔ تفکیکی، کد تولیدی را دست نزن.
5. اگر OEM UI Off GDI را برگرداند، مسئله را به INI/OEM PrintTicket Provider محدود کن و بعد متدهای provider را مرحله‌ای برگردان. اگر Legacy GPD نتیجه را برگرداند، تغییرات CUSTOMSIZE را جزءبه‌جزء تحلیل کن. اگر هیچ‌کدام تفاوتی نداشت، trace مسیر GDI-to-XPS و ورود واقعی job به filter مرحلهٔ بعد است.
6. Artifact نهایی Setup 1.4.0 تا Gateهای معتبر GDI/XPS، File-Port install، OEM UI نصب‌شده و PrintTicket round-trip روی صف نصب‌شده PASS نشوند منتشر نشود.

### وضعیت ایمنی
- Run #366 و Run #337 فقط CI/File Port/NUL بودند؛ هیچ COM واقعی باز نشده و فرمان حرکتی ارسال نشده است.
- صف واقعی کاربر، COM9 و صف‌های غیرمرتبط تغییر نکرده‌اند.
- تمام A/Bهای بعدی باید روی queue/port clone و بدون دستگاه واقعی اجرا شوند.


---

## Run #367 — آماده‌سازی دو A/B مستقل GDI — 2026-12-04
- Commit: `03cb0b33695512e3d25f0c0a518f594abfb1b7d2`; SHA مبنا برای اعتبارسنجی: همین Commit.
- فایل‌های تغییرکرده:
  - `driver-core/tests/XpsPipelineSmoke/Program.cs`: CLI جدید `--gdi-pdl-smoke`؛ ابتدا Form-Feed-only را رد می‌کند و سپس با `VerifyPdl` نشانگرهای معتبر HP-GL/HC-630 را بررسی می‌کند. با دو اندازهٔ پیش‌فرض و CUSTOMSIZE قابل اجراست.
  - `driver-core/scripts/Invoke-GdiAbDiagnostics.ps1` (جدید): دو clone از پکیج واقعی V3 XPSDrv می‌سازد و INF/CAT هرکدام را با گواهی موقت CI دوباره امضا می‌کند.
  - `.github/workflows/build-windows.yml`: پس از Queue Smoke و پیش از Upload diagnostics، اسکریپت A/B را با `if: always()` و `continue-on-error` اجرا می‌کند؛ نتیجهٔ تشخیصی به‌تنهایی Release Gate را تغییر نمی‌دهد.
- Variant A — `OEMOFF`: همان Filter و GPD جاری، اما بدون INI و `HOSACOUI.dll` در DependentFiles/CopyFiles؛ ModelName، Hardware ID و نام فایل GPD یکتا شده‌اند تا با فایل‌های صف اصلی برخورد نکند.
- Variant B — `LEGACYGPD`: همان OEM UI/PrintTicket و Filter جاری، اما فقط پنج مقدار CUSTOMSIZE به مقادیر Run337 برمی‌گردد: MaxSize 28819؛ origin 473/473؛ printable size برابر PhysPaperWidth/Length منهای 946. نام فایل و شناسه‌ها یکتا هستند.
- هر Variant باید DataFile، MajorVersion، DependentFiles، DriverName، File Port، WinPrint و RAW را پس از ثبت صف دوباره بررسی کند.
- برای هر Variant چهار probe ثبت می‌شود: GDI empty default، GDI empty CUSTOMSIZE 300×400، GDI vector PDL default و GDI vector PDL CUSTOMSIZE 300×400. دو تست vector فقط با خروجی PDL معتبر PASS می‌شوند؛ بایت غیر Form-Feed به‌تنهایی کافی نیست.
- گزارش، capture هر مرحله و PrintService Eventهای 307/842/824 در `artifacts/HOSACO-GDI-Vector-Diagnostics` ذخیره می‌شوند. تمام صف‌ها/پورت‌ها موقت و File-Port هستند.
- Commit شامل سه فایل با تغییرات فوق است؛ هیچ GPD/INF/Filter/PrintTicket تولیدی در سورس اصلی تغییر نکرده است.
- Run: **#367**؛ ID: `47274624913`; هنگام ثبت: **IN_PROGRESS**؛ فقط Job هسته هنوز در وضعیت اجرا گزارش شده و Artifact فعالی دیده نمی‌شود. نتیجهٔ Build درایور و A/B هنوز تأیید نشده است.
- پیش از تفسیر نتیجه، لاگ کامل Run #367، مرحلهٔ اجرای اسکریپت جدید و گزارش `GDI-AB-report.txt` را بررسی کن. اگر اسکریپت/بسته شکست خورد، آن را نتیجهٔ A/B محسوب نکن؛ مرحلهٔ بعد صرفاً syntax/package validation را اصلاح کن.


---

# CHECKPOINT: RESET TO USER-APPROVED CONTROL CENTER PRODUCTION — 2026-12-04

## دستور الزام‌آور کاربر: هدف کار را عوض نکن

کاربر صریحاً اعلام کرد که تولید و مسیر محصول را قبلاً تأیید کرده و دیگر نمی‌خواهد گفتگو دوباره در چرخهٔ بی‌پایان GDI/queue smoke/CI قرار گیرد. هدف جاری، **بازنویسی و تحویل برنامهٔ اجرایی HOSACO Control Center با UI تأییدشده** است. پاسخ قبلی دستیار بابت ادامهٔ تست‌های غیرمرتبط عذرخواهی کرد و باید این تصحیح مسیر دائمی بماند.

### اولویت مطلق از این checkpoint به بعد

1. ساخت و تحویل نسخهٔ اجرایی Windows x64 از HOSACO Control Center با UI جدیدی که کاربر در 2026-12-03 تأیید کرده است.
2. اضافه‌کردن امکان ورود و ذخیرهٔ عرض و طول کاغذ/رول از پنجرهٔ تنظیمات چاپ؛ فرم کاغذ سفارشی باید در Windows و فهرست Paper Size برنامه‌هایی مثل FreeHand ثبت و قابل انتخاب باشد.
3. امکان مشاهدهٔ پیش‌نمایش پیش از چاپ و تشخیص مرزهای صفحه/ناحیهٔ قابل چاپ، همراه با تعیین نحوه و محل قرارگیری طرح.
4. UI باید به زبان انگلیسی (Latin) به‌صورت پیش‌فرض باز شود و سوییچ فارسی داشته باشد.
5. نام توسعه‌دهنده: **Ehsan Ahangar / احسان آهنگر**؛ وب‌سایت: **https://ashkghalam.ir**.
6. برنامه مستقل Windows Print driver/control center باشد؛ محصول نهایی متکی به Inkcut، plug-in آن، LibreCAD، HYCAD یا یک برنامهٔ طراحی دیگر نباشد. FreeHand و HyCAD و برنامه‌های مشابه باید بتوانند از مسیر عادی File > Print و Windows Print استفاده کنند.
7. هدف تحویل، سورس به‌تنهایی یا وعدهٔ ساخت در آینده نیست: فایل اجرایی و بستهٔ نصب قابل دانلود باید ساخته و ارائه شود.

## مراجع قطعی UI تأییدشده — پیدا شده در Library

این تصاویر در Library موجودند و مرجع الزام‌آور UI هستند؛ در چت جدید دوباره از کاربر درخواست نشوند:

- HOSACO-UI-Review-Board.png — file ID: file_00000000cfec8210b3fe5b2f5fc9780f
- HOSACO-UI-01-Overview.png — file ID: file_000000004e08821086ca350c1085d9a1
- HOSACO-UI-02-Material-Size.png — file ID: file_0000000090b08210972a58d2ce7b37d5
- HOSACO-UI-03-Print-Preview.png — file ID: file_00000000290882109f4f363b923c332d
- HOSACO-Install-Steps-Preview.png — file ID: file_00000000ed088210bcfef03ac6ec1493
- HOSACO HC-630 Installer UI Overview.png — file ID: file_00000000e9288210a74d312a107cd4f7
- نسخه‌های نمای Overview / Material & Size / Print Preview در Review Board همان اجزای سه فایل مستقل هستند. طرح نصب چهارمرحله‌ای نیز مرجع جداگانهٔ Installer است.

### مفاد بصری و تعاملی طراحی تأییدشده

- Header با نشان H و عنوان HOSACO HC-630 / Plotter Control Center، badge طراحی/وضعیت و دکمهٔ فارسی/English.
- Sidebar تیره با پنج بخش: Overview، Material & Size، Print Preview، Device & Port، About. در پایین sidebar نام توسعه‌دهنده/وب‌سایت و وضعیت صف/دستگاه.
- Overview: وضعیت صف/پروفایل، Material، Sheet Size، Output/Mirror، Device Port؛ Quick Actions و Release/Safety information.
- Material & Size: Material profile؛ انتخاب preset؛ ورودی قابل ویرایش Width و Length به mm؛ امکان ذخیرهٔ preset؛ Output options شامل Mirror، Orientation (Portrait/Landscape) و Fit to sheet؛ Machine controls تا زمان تأیید فرمان‌ها غیرفعال بمانند.
- Print Preview: نمای برگه با تناسب ابعاد واقعی و مرزهای آن؛ نمایش طرح/نمونه و وضعیت Job settings شامل Media size، Orientation، Mirror، Scale، Fit to page، Page bounds؛ اقدام PRINT و بازگشت به تنظیمات.
- Device & Port: شناسایی صف/درایور، COM/CH341، تنظیمات و نصب درایور، نمایش ارتباط و هشدار ایمنی.
- About: نسخه، توسعه‌دهنده و وب‌سایت.
- Installer با مرحله‌های روشن Welcome، Driver package، Printer queue، Finish؛ انتخاب Safe file-output و نصب سخت‌افزاری باید شفاف و بدون ابهام باشند.
- کنترل‌های سرعت/فشار تیغه تا وقتی پروتکل و بازه‌های امن مستند نشده‌اند Locked/Disabled بمانند.
- Mirror به‌صورت پیش‌فرض On و در UI قابل تغییر باشد.

## کشف مهم دربارهٔ Print Preview و جای‌گذاری

کاربر دربارهٔ FreeHand پرسیده بود: وقتی تصویر را در FreeHand تولید و برای چاپ می‌فرستد، پنجرهٔ تنظیمات FreeHand دیده می‌شود؛ چگونه پیش‌نمایش قبل چاپ و محل قرارگیری روی صفحه را ببیند؟

در پاسخ قبلی، دستورالعمل FreeHand ثبت شده: File > Print، انتخاب HOSACO HC-630، Preview برای non-PostScript printer، انتخاب Preview (نه X-Box یا Keyline)، کادر خاکستری برای کاغذ و ناحیهٔ نقطه‌چین برای ناحیهٔ قابل چاپ، و جابه‌جایی طرح با Hand cursor. کاربر این مسیر را تأیید کرد.

**قانون صداقت Preview:** Control Center نباید نمونهٔ شماتیک را به‌عنوان محتوای واقعی سند FreeHand جا بزند. Preview داخل برنامه اگر صرفاً نمونه است باید با عبارت Schematic/Sample مشخص شود. محتوای واقعی سندی که در FreeHand باز است، فقط از preview واقعی FreeHand یا از print pipeline/spool capture قابل دسترسی است؛ اگر راه یکپارچهٔ واقعی در نسخهٔ هدف پیاده شد، باید خروجی document واقعی را نمایش دهد. تا آن زمان مسیر preview واقعی FreeHand و راهنمای جای‌گذاری ارائه شود. کاربر نباید یک preview جعلی را با preview سند واقعی اشتباه بگیرد.

برای کنترل اندازه، چرخش، حاشیه، offset، محل شروع/مرکز، Fit to sheet و Mirror باید رابطی فراهم شود که پارامترها در تنظیمات واقعی صف HOSACO/PrintTicket/DEVMODE ذخیره و به مسیر درایور منتقل شوند؛ صرفاً تغییر متن یا نقاشی UI کفایت نمی‌کند. اگر یکی از این گزینه‌ها در provider فعلی پشتیبانی نمی‌شود، ابتدا آن را در source/INF/GPD/PrintTicket بررسی کن؛ گزینه را fake یا cosmetic نشان نده.

## قوانین فنی دائمی کاربر و الزامات پروژه

### روند و مدیریت checkpoint
- **قبل از هر بررسی، تغییر کد، تست، prompt جدید یا ادامهٔ توسعه، آخرین driver-core/PROJECT-CHECKPOINT-FA.md در شاخهٔ hc630-standalone-driver-v1 را fetch و بخوان.** این الزام به‌معنی خواندن checkpoint واقعی GitHub است، نه اتکا به حافظه یا خلاصهٔ چت.
- قبل از تغییر هر فایل GitHub، نسخهٔ فعلی و blob SHA همان فایل را fetch کن؛ از SHA معتبر در update استفاده کن. از overwrite نسخهٔ stale خودداری کن.
- هر تغییر، یافته، نتیجهٔ آزمون، شکست، artifact، hash و تصمیم کاربر باید در همین checkpoint ثبت شود. دو README ریشه و driver-core نیز در صورت تغییر وضعیت نسخه/قابلیت باید هم‌خوان شوند.
- از تکرار آزمون‌ها یا بازکردن مجدد مسئله‌ای که در checkpoint شواهد قطعی دارد خودداری کن. پیش از هر اجرای تازه، سؤال روشن این است: «این اقدام مستقیماً چه چیزی از محصول مورد درخواست کاربر را جلو می‌برد؟»
- کاربر خواهان کار اجرایی و تحویل واقعی است، نه صرفاً پیشنهاد، فهرست برنامه یا گزارش وضعیت. از وعدهٔ کار در پس‌زمینه، زمان تخمینی آینده، یا گفتن «منتظر بمان» خودداری کن.
- در هر گفتگوی جدید، checkpoint را بخوان و با یک جملهٔ کوتاه بگو هدف جاری چیست؛ از درخواست دوبارهٔ جزئیاتی که قبلاً تأیید شده‌اند خودداری کن.

### معماری محصول
- محصول هدف درایور مستقل Windows برای HOSACO HC-630 است، مسیر: Windows Print → XPS → HOSACOFilter.dll → HP-GL/PDL → صف/پورت.
- از LibreCAD استفاده نشود. محصول نهایی به Inkcut یا plug-in آن وابسته نباشد؛ FreeHand/HyCAD و سایر نرم‌افزارها از Print عادی Windows استفاده کنند.
- درایور تولیدی V1.2 / V3 XPSDrv از GPD/INF، HOSACOFilter.dll، OEMUI/PrintTicket Provider و Setup مستقل تشکیل شده است.
- نام توسعه‌دهنده و وب‌سایت در About، Installer و metadata پروژه هماهنگ باشند.
- Setup/Control Center نباید صف‌های چاپ یا پورت‌های غیرمرتبط را حذف، بازنویسی یا پیکربندی کند. صف HOSACO سازگار باید reuse شود؛ صف conflict با همان نام باید به‌جای overwrite، توضیح داده و نصب متوقف شود.
- هیچ دستکاری خودکار در COM یا PrintProcessor/Datatype صف‌های نامرتبط انجام نشود.

### ایمنی سخت‌افزار
- هرگز COM9 یا دستگاه فیزیکی را برای آزمایش باز نکن و command حرکتی به پلاتر نفرست؛ تنها پس از اجازهٔ صریح کاربر و رعایت احتیاط قلم/تیغه، آزمایش فیزیکی ممکن است.
- تست‌های CI باید از Local File Port یا NUL/queue clone استفاده کنند.
- نصب‌کننده موقع install فرمان حرکت plotter نفرستد. تأیید explicit برای اعتماد به test certificate لازم است.
- از نمایش دکمهٔ pen motion test در UI نهایی خودداری شود؛ کاربر قبلاً hardware acceptance را تأیید کرده است.
- Speed و Tool pressure تا زمان اثبات فرمان، واحد و range امن، disabled باشند.

### اعتبار تست و انتشار
- Build موفق به معنی PASS قابلیت واقعی چاپ نیست.
- ایجاد صف، رویداد PrintPage، فایل غیرخالی، یا Form Feed تنها (بایت 0x0C) موفقیت GDI vector نیست.
- GDI vector فقط زمانی PASS است که capture دارای PDL/HP-GL معتبر و marker/sequence قابل تفسیر برای HC-630 باشد.
- GDI و WPF/XPS باید جداگانه سنجیده و گزارش شوند. Generic/Text Only و TTY را بدون مدرک پشتیبانی Graphics، مرجع برداری HC-630 تلقی نکن.
- هیچ تغییر حدسی روی GPD/INF/PrintTicket/Filter/queue production انجام نشود؛ علت باید با آزمایش تفکیکی و شواهد ثابت شود.
- نتایج قدیمی تشخیصی را از gate محصول جدا کن. تست Setup/File-Port و PrintTicket روی صف نصب‌شده تنها وقتی گزارش PASS شوند که واقعاً اجرا شده باشند.
- setup نهایی نسخهٔ قدیمی 1.4.0 تا gateهای معتبر GDI/XPS، File Port install، OEM UI installed و PrintTicket roundtrip روی صف نصب‌شده پاس نشده بود؛ این موضوع نباید مانع ابدی تحویل Control Center فعلی شود. در گفتگوی جدید، اولویت کار UI/Executable است و آزمون‌های درایور فقط در حد نیاز واقعی این deliverable انجام شوند.
- تست‌های ضروری برنامه (compile/build، verify UI، package embedded resources، launch/startup و بررسی installer) با تست فیزیکی/چاپ GDI متفاوت‌اند. برای تحویل executable، ابتدا build واقعی .NET Windows x64 و ساخت artifact لازم است؛ تست‌های غیرمرتبط چاپ نباید آن را متوقف کنند.

## سابقهٔ آزمون‌ها و یافته‌های تثبیت‌شده — حفظ کن، بی‌جهت تکرار نکن

### Run #337 — شاهد معتبر موفقیت GDI
- Run id 47148427352, SHA a284cdee795bd94d98eeb5a3e95a2c1d022a3173, نتیجهٔ workflow SUCCESS.
- صف اصلی V3: GDI default control PASS، CUSTOMSIZE 300×400 PASS، GDI vector PASS با PDL معتبر 76 بایت؛ WPF/XPS PASS با PDL معتبر 1309 بایت.
- PDL capture IN; PA0,0; PU...; PD...; PU0,0;!PG; را داشت.
- کنترل مجزای CUSTOMSIZE/Unidrv diagnostic همچنان error 6 در OnStartPrint داشت و نباید با صف اصلی V3 یکی شود.
- این Run موفقیت تاریخی واقعی GDI است، نه اثبات وضعیت کنونی.

### Run #364 — سه geometry Root variant
- سه variant: PAPERADD_ROOT_LEGACY، PAPERADD_ROOT_NEWBOUNDS_OLDINSET، PAPERADD_ROOT_OLDBOUNDS_ZERO_INSET.
- GDI empty StartDoc geometry tests pass، اما این تست vector نبود.
- GDI روی صف اصلی در StandardPrintController.OnEndPage با Win32Exception 0x80004005 fail شد؛ WPF/XPS pass.
- Generic/Text Only control pass و HC630 Unidrv CUSTOMSIZE error 6 بود.
- PageMirrorImage و TTY/Unidrv diagnostic queue issues بررسی شده‌اند.
- این variantها و empty StartDoc بدون فرضیه/تغییر مشخص تکرار نشوند.

### Run #365 — false positive
- Run id 47269877694, SHA ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c.
- Build/Sign/UI/plugin/package/GPDCheck/installer build/verify موفق؛ GDI main V3 شکست خورد و WPF/XPS PDL معتبر 1445 byte تولید کرد.
- ده capture در matrix هرکدام فقط یک بایت 0x0C Form Feed داشتند؛ بنابراین assertion قدیمی false-positive بود. هر ده PASS قبلی لغو شدند.
- V4/Unidrv diagnostic queue ثبت/ساخت نیز با AddPrinterW 1003 / 0x800703EB و رفتار PrintUI نامطمئن همراه بود.
- Event 824 و HRESULT مرحله‌ای در لاگ مشاهده نشد.

### Run #366 — اصلاح Form Feed assertion
- Run id 47273465599, SHA 0995866e84b5c75f606aa3d7c3fbf0b363766992.
- Core 3/3 tests PASS؛ build packages passed.
- ابزار capture اکنون Form-Feed-only را درست FAIL می‌کند؛ 10/10 matrix به‌درستی به علت فقط 0C شکست خوردند.
- GDI اصلی V3 همچنان OnEndPage با Win32Exception 0x80004005 fail؛ WPF/XPS valid 1445 byte PDL pass.
- نصب File Port و Setup smoke به علت release gate شکست‌خورده skip شد.

### Run #367 — آخرین تست قدیمی/تشخیصی (تکمیل با FAIL)
- Link: https://github.com/ehsanahangar/hosaco/actions/runs/47274624913
- Run id 47274624913, run #367, source SHA 03cb0b33695512e3d25f0c0a518f594abfb1b7d2, overall conclusion FAIL.
- Core job 144845269230 SUCCESS؛ ProtocolTests، XpsGeometryTests، XpsDirectWriteFontTests برابر 3/3 PASS.
- Driver job 144845637423 FAIL در Gate نهایی.
- WDK/SDK restore، XPS Filter build/sign، OEM UI build/verify، .NET 8 setup، smoke utility، build/packaging driver، GPDCheck و standalone installer Build/Verify، PathClip package preparation، queue smoke و artifact upload مراحل SUCCESS داشتند.
- Queue smoke گزارش V4 و queue diagnostic failure داشت؛ نمونهٔ ثبت صف V4 با HRESULT 0x800703eb / Win32 1003 (Cannot complete this function) و PrintUIEntry بدون ایجاد صف مورد انتظار. مشخصات صف اصلی HC630 نیز در log تشخیصی آمده بود، ولی ایجاد/آمادگی صف آزمون‌شده موفقیت gate چاپ را ثابت نکرد.
- مرحلهٔ جدید “Run isolated V3 GDI A/B probes for OEM UI and legacy CUSTOMSIZE” به‌عنوان یک action اجرا شد اما **هر دو variant اصلاً به A/B test واقعی نرسیدند**:
  - OEMOFF: INF DriverVer expected exactly one match, found 0.
  - LEGACYGPD: INF DriverVer expected exactly one match, found 0.
  - بنابراین هیچ نتیجه‌ای برای فرضیه OEMUI یا geometry به دست نیامده؛ این تست‌ها NOT RUN / inconclusive هستند، نه PASS و نه fail فنی GDI.
- آپلود artifact A/B فقط report 528 بایتی داشت، ID 15812711625, ZIP SHA256 3356332002763a919e1e85355bf0334688643bdda7313f5385de6fb2220fbcd5.
- Artifact driver: ID 15813061196, حجم 2,213,314 bytes، ZIP SHA256 51aebc20391444d4e3ce8785e5ede72f0f28fa2bcf2a20a809f89e987416259b.
- Gate نهایی step 28 FAIL کرد: “Neither the V4 path nor the V3 XPSDrv WPF/XPS plus GDI path passed.”
- Setup File-Port install, PathClip installer smoke و standalone Setup artifact upload **SKIPPED** شدند. بنابراین Run #367 نسخهٔ اجرایی/نصب‌کنندهٔ نهایی نداد.
- مهم: این workflow قبل از بازنویسی Control Center بوده و هیچ compile یا validation برای UI جدید انجام نداده است.

## وضعیت واقعی بازنویسی برنامهٔ اجرایی — سورس موجود اما هنوز Build نشده

### محل سورس
Repository: ehsanahangar/hosaco  
Branch: hc630-standalone-driver-v1

سورس برنامهٔ اجرایی:
- tools/HOSACO-ControlCenter/MainForm.cs
- tools/HOSACO-ControlCenter/HOSACO.ControlCenter.csproj
- tools/HOSACO-ControlCenter/Program.cs
- tools/HOSACO-ControlCenter/WindowsMediaForm.cs
- tools/HOSACO-ControlCenter/README.md

### تغییرات جدید این گفتگو
- Commit 004ff39635d3824a68cde2603261dd3bbd9ef6f1: شروع بازنویسی MainForm به داشبورد جدید.
- Commit 964bfaeb07e3826ab2322785ca120fe421f1f710: اصلاح page host / layout / progress navigation.
- Commit b43b99a3975984080039384a911b3ec8da5db727: نام فرم اجرایی به HOSACO Control Center 1.5.0 تغییر کرد.
- Commit 01d1cd890fac2eedbe566bea6b0c547e57f3b0f2: AssemblyName شد HOSACO-ControlCenter؛ Version/FileVersion/AssemblyVersion برابر 1.5.0/1.5.0.0.
- Commit 477e3d8fb373f6da0f91c587f4c2a60dc9c58a66: README برنامه برای UI و print workflow جدید بازنویسی شد.
- آخرین ثبت سورس MainForm هنگام این checkpoint: blob 2494d81b348d226c88c2bd132f4b4304ec5e419c.
- آخرین ثبت csproj: blob 92353c4cc384870e8b47287b9e270c3ff82907b8.
- آخرین ثبت README: blob 9579adb2c700d67a342a47c9bf6604553f53de55.
- آخرین branch HEAD هنگام نوشتن checkpoint: 477e3d8fb373f6da0f91c587f4c2a60dc9c58a66.

### چیزی که تغییر کرده است
- UI قدیمی Setup Wizard در MainForm با skeleton داشبورد پنج بخش Overview، Material & Size، Print Preview، Device & Port، About جایگزین شده است.
- Side navigation، Header، کارت‌های Overview، Quick Actions، Material/Sizing controls، preview diagram و page settings panel ایجاد شده‌اند.
- زبان فارسی/English toggle، developer/website metadata حفظ شده‌اند.
- پنل Device & Port برای queue info، COM port، package inspection و installer actions استفاده می‌کند.
- منطق اصلی نصب driver package، self-signed certificate consent، COM validation (COM9 blocked)، Add-only queue/reuse، settings file، WindowsMediaForm custom form registration، Mirror persistence و opening Printer Properties / Printer Preferences حفظ شده است.
- Preview diagram فعلی شماتیک است و صریحاً به‌عنوان SAMPLE/SCHEMATIC برچسب می‌خورد؛ محتوای واقعی FreeHand را جعل نمی‌کند.
- README توضیح داده که actual FreeHand preview و position باید از File > Print > Preview استفاده شود.

### هشدارهای مهم در سورس جدید (حل‌نشده / باید اولین کار چت جدید باشد)
- هنوز هیچ Windows .NET build پس از تغییرات UI جدید اجرا نشده است؛ بنابراین compile status نامعلوم است و executable جدید **وجود/تأیید نشده** است.
- --verify-installer-ui قبلاً برای wizard قدیمی نوشته شده بود و باید با dashboard واقعی تطبیق داده شود؛ آزمون UI قدیمی را نباید بی‌دلیل حذف یا PASS فرض کرد.
- wizardProgress و wizardStepInfo از منطق wizard قدیمی باقی مانده‌اند؛ مقداردهی اولیه/verification آن‌ها را با ساختار جدید مرور کن و dead control references را پاک‌سازی کن.
- SetWizardPage برای صفحات 0..4 و progress page 5 طراحی شده؛ مطمئن شو تب پنجم About واقعاً accessible است و progress page به‌طور اتفاقی در navigation disabled نمی‌ماند.
- مهم‌ترین بررسی layout: parent controls و docking در WinForms را verify کن. dashboardWorkspace.Controls.Add(wizardTabs) باید container درست باشد؛ dashboardBody.Controls.Add(wizardTabs) غلط است چون dashboardWorkspace در آنجا host مرکزی است. آخرین MainForm در commit b43... از dashboardWorkspace.Controls.Add(wizardTabs) استفاده می‌کند.
- Page heading dock order باید درست باشد (heading top، محتوا fill)؛ در نسخهٔ فعلی headingPanel را در host کنار content گذاشته است. از screenshot واقعی build/run یا UI smoke test استفاده کن تا header/controls overlap نداشته باشند.
- در نسخهٔ فعلی بعضی nav buttons disable شده‌اند وقتی page 5 نصب است؛ page 5 به navigation اصلی تعلق ندارد. بعد از نصب موفق کاربر باید به dashboard یا وضعیت completion قابل‌مشاهده بازگردد و navigation از کار نیفتد.
- RequestInstall و InstallPackage باید هر دو progress tab/page 5 را درست نگه دارند؛ failure retry/back behavior نیز بررسی شود.
- در Designer-less WinForms، FlowLayoutPanel.Dock، TableLayoutPanel و Panel child z-order ممکن است controls را پنهان کنند. صرف compile برای layout صحت کافی نیست.
- previewSurface در صفحهٔ Preview یک sample schematic را رسم می‌کند؛ تناسب کاغذ باید با width/length قابل تغییر هم‌زمان update شود؛ Mirror visual preview فقط نشان‌دهندهٔ final orientation است و باید از تنظیمات واقعی driver mirror مطابقت کند.
- صفحهٔ Material & Size هنوز تمام عناصر طراحی approved (preset controls, orientation choice, fit-to-sheet, margin/offset fields) را در UI فعال ندارد. این‌ها باید با PrintTicket/DEVMODE provider واقعی یا مسیر FreeHand/native preferences پیوند بخورند؛ از کنترل‌های تزئینی/بی‌اثر خودداری کن.
- ورودی Width/Length موجود در MainForm به WindowsMediaForm.Register و WriteSettingsFile وصل است. محدودیت فعلی: عرض 30–630 mm و طول 30–4980 mm؛ اگر GPD/PrintTicket حدود دیگری دارد، mismatch را آشکار و امن کن، نه اینکه silent clamp بزند.
- دکمهٔ Windows Printer Preferences باید dialog واقعی HOSACO را باز کند؛ provider باید اندازه/چرخش/offset/placement را واقعاً roundtrip کند. دکمه‌ای که فقط پنجره را باز می‌کند، خودش اثبات implement شدن controls جدید نیست.
- README می‌گوید Native Preferences دارای margin/offset/rotation/placement/fit-to-sheet options است؛ این ادعا باید با کد واقعی OEM UI/PrintTicket provider تطبیق داده شود. **اگر provider فعلی این موارد را ندارد، README را اصلاح یا provider را پیاده‌سازی کن؛ قابلیت خیالی را مستند نکن.**
- Review the UI’s 1360x900 minimum layout; verify 1920x1080 and 1366x768 minimum rendering, DPI scaling, Persian RTL and English LTR.
- Check MainForm.cs code changes for duplicate event handlers, repeated Translation items, and package resources/assembly name mismatch.
- Keep driver package version/identity consistent with V1.2 and do not bump printer driver identity just to version the Control Center app 1.5.0.

## دستور شروع چت جدید — کار اجرایی، نه عیب‌یابی قبلی

در چت جدید:
1. ابتدا همین checkpoint را از branch fetch/read کن.
2. هیچ سؤال تأییدی از کاربر نپرس؛ design refs و feature requirements در این checkpoint هستند.
3. ابتدا سورس MainForm/CSProj/README و provider فعلی را بخوان؛ موارد open above را بدون دور زدن بررسی کن.
4. فقط تست ضروری برای خود executable را اجرا کن: Windows x64 .NET build و UI smoke/screenshot verification، package-resource verification. هیچ GDI diagnostic matrix یا آزمایش صف/دستگاه را اجرا نکن، مگر یک blocker مستقیم و اثبات‌شده در بسته‌بندی executable وجود داشته باشد.
5. compile/runtime issues را در سورس اصلاح کن؛ screenshotهای واقعی English/Persian را با مراجع تأییدشده مقایسه کن؛ منطق Width/Length و print settings را به مسیر واقعی درایور متصل کن.
6. خروجی نهایی را به‌صورت executable single-file/self-contained Windows x64 و setup/archive قابل دانلود بساز. فایل را با ابزارهای در دسترس تولید کن و artifact یا repository release قابل دانلود واقعی تحویل بده.
7. نتیجهٔ Build را با واقعیت گزارش کن: اگر فقط compile موفق است، آن را با functional preview/PrintTicket/physical print success یکی نکن.
8. تمام تغییرات و تست‌های همین مرحله را در checkpoint، README و GitHub commit ذخیره کن.

## قانون نهایی اولویت

**درایور مشکل‌دار نباید باعث شود کار Control Center که کاربر تأیید کرده متوقف بماند.** کاربر از دستیار خواسته است برنامهٔ اجرایی با UI جدید و ورود ابعاد کاغذ/پنجرهٔ تنظیمات چاپ/پیش‌نمایش و چیدمان روی صفحه بازنویسی و تحویل شود. همهٔ گزارش‌های GDI فقط دانش تاریخی و شواهد فنی هستند؛ در چت جدید از آن‌ها برای جلوگیری از خطای قبلی استفاده کن، نه برای منحرف کردن کار از deliverable فعلی.


# گزارش خطای نصب و Hotfix نسخهٔ HOSACO HC-630 V1.3.1 — 2026-12-04

## حادثهٔ نصب V1.3
- کاربر هنگام نصب گزارش داد:
  Installation stage failed: registering the printer driver and creating or verifying the HOSACO queue. Exception calling InstallPrinterDriverFromPackage with 5 arguments: Unable to find an entry point named InstallPrinterDriverFromPackageW in DLL spoolss.dll.
- علت: declaration مربوط به P/Invoke در MainForm.cs، export را از spoolss.dll درخواست می‌کرد؛ روی Windows کاربر این entry point در آن DLL در دسترس نبود.
- اصلاح: declaration اکنون DllImport("winspool.drv", EntryPoint="InstallPrinterDriverFromPackageW", ...) است.
- مستندات API، پنج پارامتر را تعریف می‌کند و flags مجاز را 0 یا IPDFP_COPY_ALL_FILES می‌داند؛ مقدار 1 استفاده‌شده معادل IPDFP_COPY_ALL_FILES است. این خطا مربوط به resolve کردن DLL/EntryPoint بود، نه تعداد آرگومان یا flags.
- طبق ترتیب مراحل installer، گواهی محلی و staging با pnputil پیش از API رخ می‌دهند. خود API پیش از ایجاد صف یا تکمیل ثبت درایور فراخوانی می‌شود؛ بنابراین خطای اعلام‌شده نشان می‌دهد نصب در این مرحله متوقف شده است، نه اینکه صف جدید با موفقیت ایجاد شده باشد. وجود package در Driver Store و گواهی محلی ممکن است باقی مانده باشد و در صورت نیاز باید بررسی شوند؛ حذف خودکار انجام نشود.
- نام، پورت، processor و datatype صف سازگار موجود قبل از فراخوانی API فقط بررسی می‌شوند؛ در صورت عدم تطابق، installer باید متوقف شود و چیزی را بازنویسی نکند.

## تغییرات Hotfix
1. نسخهٔ محصول به V1.3.1 ارتقا یافت؛ پوشهٔ استخراج بسته 1.3.1-independent-v1.3.1 است تا خروجی V1.3 با نسخهٔ جدید مخلوط نشود.
2. مقدار INF DriverVer در زمان CI به 12/04/2026,1.3.1.0 تغییر می‌کند و catalog جدید ساخته و امضا می‌شود.
3. P/Invoke به winspool.drv منتقل شد.
4. workflow مرحلهٔ جدیدی دارد: بارگذاری winspool.drv و بررسی export با GetProcAddress("InstallPrinterDriverFromPackageW"). اگر export در Windows runner موجود نباشد، ساخت متوقف می‌شود و Artifact تحویل داده نمی‌شود.
5. نام‌های خروجی جدید: HOSACO-HC630-V1.3.1-Setup.exe و HOSACO-HC630-V1.3.1-Windows-x64.zip.
6. رابط، قابلیت‌ها، کنترل COM9، حذف Pen Test و محدودیت‌های نسخهٔ قبلی بدون تغییر باقی می‌مانند.

## وضعیت آزمون Hotfix
- قبل از اجرای Windows CI، فقط بازبینی ایستای سورس انجام شده است: DLL import اکنون winspool.drv است؛ هیچ reference قدیمی spoolss.dll برای این API باقی نمانده؛ نسخهٔ package directory و DriverVer به 1.3.1 تغییر کرده‌اند؛ مرحلهٔ preflight export اضافه شده است.
- تا پیش از تکمیل CI، فایل V1.3.1 برای نصب آماده تلقی نمی‌شود.
- آزمون بعدی: Windows CI باید Native UI را build کند، export واقعی را بیابد، installer را publish و verify کند، screenshot برنامه را ثبت و Artifact V1.3.1 را upload کند.
- پس از ساخت، Artifact دریافت و ZIP، EXE، Native DLL، SHA-256 و گزارش ساخت را مستقل کنترل کن.
- نصب واقعی و تأیید بارگذاری property sheetها روی Windows کاربر و چاپ GDI/فیزیکی همچنان آزمون‌های جداگانه و انجام‌نشده هستند.

## وضعیت بستهٔ قبلی
Artifact V1.3 با شناسهٔ 15831570140 و Run #18 همچنان مدرک build موفق نسخهٔ قبلی است، اما برای نصب مجدد پس از این حادثه توصیه نمی‌شود. برای رفع خطای کاربر فقط بستهٔ جدید V1.3.1 را ارائه کن.

---

# ثبت نهایی مرحلهٔ تولید HOSACO HC-630 V1.3 — 2026-12-04

**وضعیت: Windows x64 build و بسته‌بندی موفق؛ نصب واقعی روی رایانهٔ کاربر، بارگذاری زندهٔ Property Sheets، و چاپ GDI/فیزیکی هنوز تأیید نشده‌اند.**

## مبنای نسخه
- شاخه: `hc630-standalone-driver-v1`
- Commit تولید V1.3: `163f2c94fb6e1fb909979feae65c3e0b0ada0102`
- محصول: **HOSACO HC-630 V1.3**
- شناسهٔ مدل spooler و نام Driver قدیمی `HOSACO HC-630 Independent V1.2` عمداً حفظ شده تا صف موجود بدون rename یا ساخت صف تکراری، درجا به‌روزرسانی شود. شمارهٔ محصول/UI و بسته V1.3 است؛ نام مدل Driver در Windows همان V1.2 باقی می‌ماند.
- توسعه‌دهنده: Ehsan Ahangar — https://ashkghalam.ir

## تغییرات تولیدی ثبت‌شده
1. Native OEM UI: صفحه‌های Paper/Quality، Layout و Advanced با Paper/Quality به‌عنوان صفحهٔ آغازین؛ پنجرهٔ جداگانهٔ Custom Media Size؛ Media Width X، Feed Length Y، انتخاب mm/in، validation و اعمال per-job.
2. بازهٔ نرم‌افزاری فعلی: عرض 30–630 mm و Feed Length 30–4980 mm. این بازه ظرفیت فیزیکی تضمین‌شدهٔ دستگاه نیست.
3. هیچ AddForm یا Windows Print Server Form دائمی ساخته نمی‌شود. ابعاد به private DEVMODE / PrintTicket منتقل می‌شوند؛ در طول‌های بلند، DEVMODE عمومی محدود به حدود 3276 mm باقی می‌ماند و ابعاد بلند در مسیر PrintTicket/private data حفظ می‌شود.
4. Layout: Orientation، Rotation، Mirror، Placement، Safety Margin و Offset X/Y با پیش‌نمایش شماتیک رسانه. این preview محتوای واقعی FreeHand/HyCAD نیست.
5. Advanced: Copies فقط 1 بر اساس `*MaxCopies: 1` در GPD فعلی؛ Speed و Tool Pressure غیرفعال باقی مانده‌اند.
6. Device Properties: پیاده‌سازی یک صفحهٔ جداگانهٔ `HOSACO Device` در سطح Printer Properties، جدا از Document Properties. مدل، نام صف، درایور، نسخه، پورت و اطلاعات توسعه‌دهنده/وب‌سایت از metadata صف Windows نمایش داده می‌شود. هیچ وضعیت online/offline بدون query معتبر نشان داده نمی‌شود. دکمهٔ Printing Preferences، Document Properties را باز می‌کند. تب‌های استاندارد Windows جایگزین یا مخدوش نشده‌اند.
7. فارسی و انگلیسی: English پیش‌فرض است؛ متن صفحات و گزینه‌های کمبوباکس با تغییر زبان فارسی ترجمه می‌شوند و RTL اعمال می‌شود.
8. آزمون حرکتی سریال از Control Center حذف شده است؛ دیگر PenCommand، دکمهٔ pen-test، `SerialPort.Open` یا `SerialPort.Write` در مسیر برنامه وجود ندارد. COM9 همچنان مسدود است. پورت فقط برای شناسایی/تنظیم صف قابل مشاهده است؛ برنامه هیچ فرمان حرکتی ارسال نمی‌کند.
9. نصب‌کننده از `InstallPrinterDriverFromPackage` برای install/update بستهٔ امضاشده در Driver Store استفاده می‌کند تا DLL جدید V1.3 حتی در صورت وجود مدل Driver قبلی به‌روزرسانی شود. صف HOSACO موجود با نام، پورت، processor و datatype خود حفظ می‌شود؛ صف هم‌نام متعارض باعث توقف می‌شود. صف‌ها/پورت‌های غیرمرتبط بازنویسی نمی‌شوند.
10. نسخهٔ بستهٔ embedded در مسیر اختصاصی `1.3.0-independent-v1.3` استخراج می‌شود تا فایل‌های V1.2 قبلی به اشتباه reuse نشوند.

## Windows CI — Run #18
- Workflow: **HOSACO HC-630 V1.3 native UI and installer**
- Run ID: `47314995360`
- نتیجهٔ نهایی: **SUCCESS**
- لینک: https://github.com/ehsanahangar/hosaco/actions/runs/47314995360
- Commit آزمایش‌شده: `163f2c94fb6e1fb909979feae65c3e0b0ada0102`
- هر 14 مرحلهٔ workflow موفق شدند:
  - بازیابی WDK/Windows SDK build packages؛
  - دریافت baseline بستهٔ V3 و stage کردن آن؛
  - ایجاد گواهی self-signed موقت CI؛
  - کامپایل Release x64 افزونهٔ Native `HOSACOUI.dll`؛
  - اجرای `HosacoVerifyPlugin` و بررسی پنج Dialog و round-trip DEVMODE/PrintTicket تا 4980 mm؛
  - جایگزینی DLL جدید در بسته، ساخت catalog مجدد و امضای بسته؛
  - انتشار EXE مستقل Windows x64؛
  - موفقیت `--verify-package`، `--verify-installer-ui` و `--verify-powershell-error-decoder`؛
  - گرفتن 12 screenshot واقعی از شش صفحهٔ Control Center در انگلیسی و فارسی؛
  - ساخت ZIP نهایی و آپلود Artifact.
- خروجی EXE: 162,846,502 bytes.
- هش Native UI DLL:
  `E611E8D78D7B88CC9C04677BC00A910295BB9078EF2A593D357808EBF2A39102`
- هش EXE:
  `47EBF2CA0FB343E5EEC41386E6B4B2532EE60BB92A48960304936910469F2DC1`
- هش ZIP نهایی:
  `9747483F37E46C997B33D9DDFEE4207642163307AD34DE82220A1097A34C65FB`
- Artifact: `HOSACO-HC630-V1.3-Windows-x64`
- Artifact ID: `15831570140`
- حجم Artifact خام: 136,991,907 bytes
- انقضای Artifact طبق GitHub: 2027-01-03
- یک هشدار کامپایل C# غیرمسدودکننده ثبت شد: `CS0162 Unreachable code` در `MainForm.cs(461,21)` به‌علت شاخهٔ تستی compile-time disabled. Build و همهٔ verifyها موفق بودند.

## فایل‌های تحویلی و صحت‌سنجی محلی
- نصب‌کنندهٔ مستقل: `HOSACO-HC630-V1.3-Setup.exe`
  - اندازه: 162,846,502 bytes
  - SHA-256: `47ebf2ca0fb343e5eec41386e6b4b2532ee60bb92a48960304936910469f2dc1`
- آرشیو کامل نصب: `HOSACO-HC630-V1.3-Installer-Package.zip`
  - اندازه: حدود 66 MiB
  - SHA-256: `9747483f37e46c997b33d9ddfee4207642163307ad34de82220a1097a34c65fb`
  - `unzip -t`: PASS
  - فایل EXE و Native DLL داخل ZIP با SHA256SUMS.txt تطبیق داده شدند: PASS
- screenshotهای برنامه: `HOSACO-ControlCenter-V1.3-Screenshots.zip`
  - 12 screenshot واقعی از Control Center (شش صفحه × دو زبان)
  - این‌ها screenshot برنامهٔ Control Center هستند، نه Printer Properties.
- DLL مستقل برای بررسی: `HOSACO-HC630-V1.3-HOSACOUI.dll`
  - SHA-256: `e611e8d78d7b88cc9c04677bc00a910295bb9078ef2a593d357808ebf2a39102`
- Build report و SHA256SUMS.txt داخل ZIP قرار دارند.

## محدودیت‌ها و آزمون‌های NOT RUN / UNVERIFIED
1. **UNVERIFIED:** نمایش واقعی سه تب HOSACO در پنجرهٔ Windows Printer Properties پس از نصب روی Windows 10/11 کاربر و بازشدن از FreeHand/HyCAD. CI افزونه را compile و plugin/resource/round-trip را verify کرده است؛ screenshot واقعی Native Property Sheet نگرفته است.
2. **UNVERIFIED:** بارگذاری DevicePropertySheets در صفحهٔ زندهٔ Windows و کارکرد دکمهٔ Printing Preferences روی نصب واقعی.
3. **NOT RUN در این نسخه:** آزمون GDI vector/File Port تازه. نتیجهٔ آخرین آزمون معتبر قبلی Run #378 همچنان GDI FAIL با تنها Form Feed byte برابر 0x0C و بدون payload گرافیکی است؛ WPF/XPS در همان Run PASS بود. این نسخه ادعای رفع مشکل GDI ندارد.
4. **NOT RUN:** نصب/به‌روزرسانی روی رایانهٔ کاربر، صف موجود، FreeHand و HyCAD. API install/update در کد بسته‌سازی شده ولی روی سیستم کاربر آزمایش نشده است.
5. **NOT RUN:** چاپ فیزیکی، اتصال COM9، بازکردن هیچ پورت سریال، حرکت پلاتر یا آزمون Pen/Tool. هیچ فرمانی به دستگاه ارسال نشده است.
6. گواهی امضای بسته یک گواهی self-signed موقت CI است؛ **WHQL یا گواهی تجاری Microsoft-trusted نیست**. سیاست امنیتی Windows ممکن است نصب آن را مسدود کند یا نیازمند تأیید/حالت test-signing باشد. قبل از استفادهٔ عملی باید امضا و policy نصب روی رایانهٔ هدف بررسی شود.
7. screenshotهای فارسی Control Center روی Windows گرفته شده‌اند؛ متن فارسی در Native Property Sheet به‌صورت resource پیاده‌سازی شده، اما شکل‌دهی/RTL واقعی آن در پنجرهٔ نصب‌شده هنوز از نظر ظاهری روی Windows کاربر تأیید نشده است.

## قانون تحویل
این Run یک **ساخت و بسته‌بندی موفق V1.3** را ثابت می‌کند، نه موفقیت چاپ GDI، نه بارگذاری قطعی Native Property Sheet در FreeHand، و نه چاپ فیزیکی. هر گزارش بعدی باید این وضعیت‌ها را مستقل نگه دارد. COM9 و دستگاه فیزیکی تا اجازهٔ صریح کاربر قفل‌اند.

---

# چک‌پوینت تکمیلی — کشف به‌روزرسانی درایور قدیمی — 2026-12-05

**Branch HEAD هنگام ثبت:** `7c3e98b238bb718cbddb4e1a819d063e25af952b`  
**آخرین commit شناخته‌شدهٔ سورس Control Center:** `0504e5d80edfa471aaeb02786edb78192c9e36b1` (blob مربوط به `tools/HOSACO-ControlCenter/MainForm.cs`)  
**وضعیت:** عیب به‌روزرسانی درایور موجود، باز است؛ هیچ نصب روی رایانهٔ کاربر یا تست فیزیکی انجام نشده است.

## کشف کاربر
اگر ثبت مستقیم بسته با `ERROR_INVALID_NAME` شکست بخورد، مسیر جایگزین باید درایور هم‌نامِ از قبل نصب‌شده را نیز واقعاً به نسخهٔ جدید ارتقا دهد؛ صرفاً وجود بسته در Driver Store یا گزارش موفقیت یک cmdlet، اثبات جایگزینی فایل‌های فعال درایور نیست. `HOSACOUI.dll` جزئی از بستهٔ امضاشده است؛ پلاگین جداگانه، کپی دستی یا ثبت دستی DLL لازم/مجاز نیست.

## بازبینی سورس موجود در HEAD
- در `tools/HOSACO-ControlCenter/MainForm.cs`، مسیر `ERROR_INVALID_NAME` ابتدا INF منتشرشده را دوباره به `InstallPrinterDriverFromPackage` می‌دهد و در صورت تکرار خطای 123 وارد fallback می‌شود.
- در snapshot فعلی سورس، `Get-PrinterDriver` به‌عنوان `$driverBeforeFallback` خوانده می‌شود و فقط برای log استفاده شده؛ فراخوانی `Add-PrinterDriver -Name ... -InfPath ...` در همان شاخه نوشته شده است. این کد به‌تنهایی تضمین نمی‌کند که درایور موجود با همان نام واقعاً refresh شود.
- پس از آن، کد SHA-256 فایل GPD و `HOSACOUI.dll` را از مسیرهای گزارش‌شدهٔ `Get-PrinterDriver` بررسی می‌کند. این کنترل باید حفظ شود، اما نباید به‌تنهایی جایگزین اثبات registration/update موفق و بارگذاری فایل‌های نسخهٔ جدید شود.
- نکتهٔ تطبیق نسخه: توضیح کاربر دربارهٔ شرط «فقط وقتی درایور موجود نیست» با متن فعلی HEAD که خوانده شد دقیقاً یکسان نیست؛ ممکن است به executable نصب‌شده/نسخهٔ قدیمی‌تر یا رفتار واقعی `Add-PrinterDriver` روی سیستم هدف مربوط باشد. این اختلاف باید با build hash و log واقعی حل شود، نه با حدس یا تکرار نصب.
- مستندات Microsoft می‌گوید `InstallPrinterDriverFromPackage` بستهٔ موجود در Driver Store را نصب می‌کند و flag `IPDFP_COPY_ALL_FILES` باعث کپی همهٔ فایل‌ها بدون اتکا به timestamp می‌شود. `AddPrinterDriverEx` نیز گزینهٔ `APD_COPY_ALL_FILES` برای کپی اجباری همهٔ فایل‌ها دارد، ولی مستندات نصب driver بدون package را دیگر روش توصیه‌شده نمی‌دانند. پیش از استفاده از API جایگزین باید سازگاری آن با package امضاشده، INF و ساختار واقعی HOSACO اثبات شود.
- هیچ تغییری در سورس نصب‌کننده در این مرحله اعمال نشده و هیچ CI یا آزمون نصب جدیدی اجرا نشده است.

## اقدام بعدی — فقط با فرضیهٔ مشخص
1. نسخهٔ واقعی executable و build/commit متناظر آن را با HEAD و log نصب تطبیق بده.
2. منطق update را طوری اصلاح کن که وجود driver هم‌نام هرگز باعث skip/false-success نشود؛ اگر Windows واقعاً فایل‌های جدید را ثبت/جایگزین نکرد، نصب باید fail شود و صریحاً stale بودن نسخه را گزارش کند.
3. از حذف driver یا queue موجود، تغییر port/processor/datatype، restart اجباری spooler، دستکاری دستی DLL یا هر اقدام مخرب/غیرضروری خودداری کن.
4. پس از اصلاح، تست‌های CI جدید و هدفمند برای دو حالت «driver absent» و «driver already exists + ERROR_INVALID_NAME» اضافه کن؛ فقط اجرای Add-PrinterDriver کافی نیست، assert باید ثابت کند registered DataFile و HOSACOUI.dll با hash بستهٔ جدید منطبق‌اند.
5. نصب واقعی روی سیستم کاربر، تأیید بارگذاری property sheetها، و چاپ فیزیکی همچنان UNVERIFIED/NOT RUN هستند. COM9 و فرمان حرکتی قفل باقی می‌مانند.

## آزمون‌های تکرارنشدنی
- سه تب Paper/Quality، Layout و Advanced قبلاً در آزمون واقعی ویندوز تأیید شده‌اند؛ تکرار نشوند مگر تغییر کد UI یا فرضیهٔ تازه‌ای وجود داشته باشد.
- build/CI موفق V1.3.1 Run #19 با شناسهٔ `47318933001` و artifact `15832876027` سابقه است، نه مدرک نصب/به‌روزرسانی روی رایانهٔ کاربر.
- GDI تاریخی Run #378 همچنان FAIL (فقط Form Feed) و WPF/XPS همان run PASS است؛ این تست‌ها بدون فرضیهٔ تازه تکرار نشوند.
- هیچ آزمون COM9، حرکت پلاتر یا چاپ فیزیکی اجرا نشود.

---

# چک‌پوینت تکمیلی — آزمون اجباری مسیر fallback برای درایور قدیمی — 2026-12-05

**HEAD شاخه هنگام این ثبت:** `9be6ab0f44b5f7e5b44727e21e0d04798cc92781`  
**تغییر سورس نصب‌کننده:** در commit `c378c1df094ae3a2ed850bf3bac1fab558ee307a` و commit‌های متوالی ثبت شده است.  
**Windows CI:** Run #110، ID `47484896584` — در حال اجرا؛ هنوز PASS/FAIL نهایی ثبت نشده است.

## بازبینی منطق نصب
- در نسخهٔ فعلی `MainForm.cs`، فراخوانی `Add-PrinterDriver` در مسیر دو بار شکست خوردن InstallPrinterDriverFromPackage با Win32 error 123، بیرون از شرط تشخیص وجود درایور قرار دارد. بنابراین وجود درایور باعث skip شدن خود فراخوانی نمی‌شود.
- تفاوت مهم باقی‌مانده این است که فراخوانی cmdlet به‌تنهایی اثبات refresh نیست؛ کنترل SHA-256 فایل واقعی ثبت‌شدهٔ GPD و `HOSACOUI.dll` معیار نهایی است و هر دو mismatch باید install را fail کنند.
- log مسیر fallback اکنون mode را آشکارا نشان می‌دهد: `UPDATE_EXISTING` یا `REGISTER_NEW`. تشخیص وجود درایور صرفاً برای ثبت وضعیت است و مانع اجرای cmdlet نمی‌شود.
- عبارت تشخیصی قبلی CI برای `Add-PrinterDriver fallback registered and verified` حفظ شده است تا تشخیص مسیر نصب در گزارش workflow از کار نیفتد.

## آزمون جدید CI برای جلوگیری از false-success
- ورودی CLI جدید: `--ci-force-package-fallback`. فقط در کنار `--ci-file-install-test` و فقط وقتی `GITHUB_ACTIONS=true` پذیرفته می‌شود؛ در نصب عادی کاربر در دسترس نیست.
- این flag فقط در آزمون CI، HRESULT معادل `0x8007007B / ERROR_INVALID_NAME` را برای هر دو فراخوانی InstallPrinterDriverFromPackage تزریق می‌کند؛ Upload/staging واقعی بسته و اجرای واقعی `Add-PrinterDriver` همچنان انجام می‌شود.
- workflow ابتدا سناریوی عادی را روی بستهٔ V1.2 و صف موجود اجرا می‌کند. سپس در Runner موقت، صف/ثبت درایور آزمایشی را حذف و spooler آزمایشی را restart می‌کند، baseline V1.2 را دوباره ثبت می‌کند و سناریوی forced fallback را با همان صف RAW اجرا می‌کند.
- مرحلهٔ forced fallback باید هر دو نشانگر تزریق ERROR_INVALID_NAME، حالت `UPDATE_EXISTING`، log موفقیت fallback، تطبیق SHA-256 فایل GPD جدید، تطبیق SHA-256 `HOSACOUI.dll` جدید و حفظ نام/درایور/پورت/processor/datatype صف را assert کند.
- این reset/restart فقط روی Windows Runner دورریختنی CI انجام می‌شود؛ installer واقعی روی سیستم کاربر spooler را restart نمی‌کند و صف موجود را حذف نمی‌کند.
- آزمون harness جداگانه‌ای که در میانهٔ کار ساخته شد حذف شد، چون workflow اصلی از قبل آزمون end-to-end قوی‌تری داشت و اجرای موازی‌اش با سناریوی baseline تداخل می‌کرد.

## نتیجهٔ فعلی و قانون تحویل
- تا ثبت نتیجهٔ Run #110، قابلیت update در حالت ERROR_INVALID_NAME **هنوز تأییدشده نیست**.
- اگر cmdlet روی درایور ازقبل‌ثبت‌شده فایل‌های جدید را واقعاً جایگزین نکند، assertهای hash باید workflow را FAIL کنند؛ در آن حالت به‌جای اعلام موفقیت یا دور زدن بررسی، باید روش به‌روزرسانی دیگری طراحی و در همان سناریوی قدیمی آزموده شود.
- artifact/installer قبلی V1.3.1 از Run #19 مدرک build است، نه مدرک موفقیت مسیر forced fallback. تا PASS شدن Run #110 خروجی جدید را به‌عنوان نسخهٔ رفع‌شده تحویل نده.
- هیچ نصب روی رایانهٔ کاربر، دستکاری دستی DLL، نصب پلاگین جدا، حذف صف واقعی، دسترسی به COM9 یا فرمان حرکتی/چاپ فیزیکی انجام نشده است.

---

# نتیجهٔ Run #110 و اصلاح آزمون شواهد — 2026-12-05

**Run #110:** 47484896584 — FAILURE در assertion مربوط به log؛ نه در hash یا تغییر صف.  
**لینک:** https://github.com/ehsanahangar/hosaco/actions/runs/47484896584

## آنچه واقعاً رخ داد
- مرحلهٔ build Native UI، ساخت و انتشار EXE، exportهای spooler و بررسی embedded package موفق شدند.
- pre-upgrade: بستهٔ قدیمی روی runner ثبت شد و صف RAW موجود با همان مدل Driver و Local File Port ساخته شد.
- اجرای اول installer روی صف/driver قدیمی موفق شد؛ log ثبت‌شده می‌گوید fallback فراخوانی شده، فایل‌های ثبت‌شده hash-verify شدند، صف موجود با پورت و تنظیماتش حفظ شد و ExitCode=0.
- workflow سپس فقط اشیای آزمایشی CI را reset کرد، spooler runner را restart کرد و baseline قدیمی را دوباره ثبت کرد.
- اجرای دوم (با flag اجبار fallback) هم ExitCode=0 داد و log برنامه همان موفقیت fallback و حفظ صف را ثبت کرد.
- **علت FAILURE:** workflow دو marker مربوط به تزریق ERROR_INVALID_NAME را از فایل log برنامه می‌خواست؛ RunPowerShell stdout را به C# برمی‌گرداند اما خود markerهای PowerShell به‌صورت پیش‌فرض در log فایل نمی‌نوشتند. به همین علت assertion فقط برای marker شکست خورد و آزمون قبل از hash assertions نهایی متوقف شد. در log قابل مشاهده هیچ خطای cmdlet، hash mismatch یا تغییر صف گزارش نشده است؛ اما چون assertionهای مستقل نهایی اجرا نشدند، این run را PASS fallback تلقی نکن.

## اصلاح بعدی
- در commit 7b556ea5a702b7e53aa7f7be431db6a7a9dba647، C# پس از موفقیت اجرای PowerShell، هر دو marker اجباری را از registered.Output بررسی می‌کند و سپس همان markerها را در ci-install-test.log ثبت می‌کند. اگر marker در output نباشد، نصب CI fail می‌شود.
- این اصلاح باعث می‌شود workflow marker را از همان log بخواند، درحالی‌که هم‌چنان اجرای واقعی Add-PrinterDriver و hash-checkهای برنامه اجباری باقی می‌مانند.
- **Run #111 یا بالاتر باید روی همین source اجرا شود.** نتیجهٔ نهایی forced fallback، GPD hash، HOSACOUI.dll hash و queue preservation را از نو ارزیابی کن.
- Run #110 هیچ artifact نهایی ساخته/آپلود نکرد؛ screenshot/archive/upload در نتیجهٔ شکست test step اجرا نشدند. بستهٔ قبلی Run #99 جایگزین این نسخهٔ آزمون‌نشده نیست.
- هیچ عملیات روی رایانهٔ کاربر یا دستگاه واقعی انجام نشده است. هیچ COM9، serial write، motion یا physical print رخ نداده است.

---

# نتیجهٔ Run #111 و اصلاح قرارداد log برای UPDATE_EXISTING — 2026-12-05

**Run #111:** `47485195606` — FAILURE فقط در assertion متنی `UPDATE_EXISTING`.  
**لینک:** https://github.com/ehsanahangar/hosaco/actions/runs/47485195606

## شواهد قطعی این اجرا
- Build و verification افزونهٔ Native، چهار صفحهٔ Properties، بستهٔ امضاشده، EXE مستقل، exportهای spooler و بررسی embedded package موفق شدند.
- CI ابتدا بستهٔ قدیمی را با همان مدل Driver و یک صف RAW موجود ثبت کرد؛ اجرای عادی installer موفق شد و log خود برنامه اعلام کرد fallback اجرا شده، hash فایل‌های نصب‌شده بررسی شده و صف موجود حفظ شده است.
- CI سپس فقط runner موقت را به baseline قدیمی برگرداند و installer را با flag محدود به GitHub Actions برای اجبار دو خطای ERROR_INVALID_NAME اجرا کرد.
- هر دو marker تزریق خطا در log دوم ثبت شدند. اجرای installer با ExitCode=0 پایان یافت؛ C# مسیر fallback را تشخیص داد و hash-check داخلی GPD و HOSACOUI.dll را بدون خطا گذراند و حفظ صف را اعلام کرد.
- **علت FAILURE این Run:** workflow بعد از این موفقیت‌ها عبارت دقیق `Add-PrinterDriver fallback mode: UPDATE_EXISTING` را در فایل log می‌خواست؛ C# فقط متن هم‌معنی «An existing HOSACO driver was detected» را ثبت می‌کرد، پس assertion متنی پیش از hash assertions مستقل workflow متوقف شد. این Run نه hash mismatch داشت و نه خطای Add-PrinterDriver؛ اما چون assertionهای مستقل پس از آن اجرا نشدند، این اجرا PASS نهایی fallback محسوب نمی‌شود.

## اصلاح بعدی
- در commit `6e484a80d5fcbf5a15bf53c3d97ead172a2b36c8`، C# اکنون عبارت دقیق `Add-PrinterDriver fallback mode: UPDATE_EXISTING` را همراه خلاصهٔ عملیاتی در log می‌نویسد.
- آزمون بعدی Run #112 یا بالاتر باید همان baseline/صف قدیمی و forced invalid-name را اجرا کند؛ سپس hash مستقل GPD و HOSACOUI.dll و حفظ queue config باید واقعاً از workflow عبور کنند.
- این دو شکست متوالی نشان‌دهندهٔ دو نقص assertion/log بودند؛ هیچ‌کدام مجوز اعلام موفقیت مسیر کاربر نیستند. هیچ artifact نهایی از Run #111 آپلود نشد.
- هیچ تغییری روی رایانهٔ کاربر انجام نشده است. هیچ COM9، serial write، motion، physical print یا کپی/ثبت دستی DLL انجام نشده است.

---

## هش‌های قطعی فایل‌های فعال و آرشیو — تکمیل Run #112
- GPD نصب‌شده پس از forced fallback و GPD بستهٔ نهایی: `b337612dfe8afd04f3e3b5038ab90a8b7d1bfaffd61d42506acef4a29ea6f4db`.
- HOSACOUI.dll نصب‌شده پس از forced fallback و DLL بستهٔ نهایی: `7da8844dd76669667f11a1b3b1b11a29b0f85dd1a87082629655e803e2ff074a`.
- SHA256 آرشیو داخلی `HOSACO-HC630-V1.3.1-Windows-x64.zip` داخل artifact بیرونی: `cd3e98f890e33f80235f0d17b2daf2a67a8c93e3adc226580e99fec5c407e8ae`.
- SHA256 فایل GDI HP-GL capture 152-byte: `e78ee6f07eba21254b9ed8916f988ad9a2ad0ca1852f3832a1dd23782a6fba25`.
- SHA256 فایل XPS PathGeometry capture 1416-byte: `a1c16ad3a1ec97112e25c2d6d9ea60f2586b3b1b700ca588bbcea18819fed371`.
- اصل artifact بیرونی پس از دانلود، SHA256 `14b6f215acb951089b259ff512b6bdc68fc42d1c3b50d3d6be794bedd4d67f3b) داشت و با digest ثبت‌شدهٔ GitHub مطابقت داشت.

---



# چک‌پوینت تکمیلی — بستهٔ تمیز V1.3.1 و تطبیق فایل‌ها — 2026-12-06

## قانون بسته‌بندی کاربر
- ZIP نهایی مشتری فقط شامل فایل اجرایی Setup و فایل‌های موردنیاز بستهٔ درایور باشد؛ هیچ تصویر، screenshot، runtime proof، log، Build Report، README یا فایل تشخیصی در ZIP تحویلی قرار نگیرد.
- فهرست مجاز داخل ZIP: `HOSACO-HC630-V1.3.1-Setup.exe` به‌علاوهٔ هشت فایل runtime در `DriverPackage`: INF، CAT، GPD، INI، pipelineconfig XML، `HOSACOUI-V131.dll`، گواهی public test-signing و `amd64/HOSACOFilter.dll`. فایل `gpdparse.log` تشخیصی است و باید حذف شود.
- شواهد CI و screenshotها فقط در artifact مجزای داخلی نگهداری شوند؛ نه در بستهٔ قابل دانلود مشتری.

## اصلاح CI
- `tools/HOSACO-ControlCenter/Build-V131-CI.ps1` تغییر کرد تا فقط Setup + هشت فایل واقعی DriverPackage را در ZIP نهایی قرار دهد؛ وجود دقیق همهٔ فایل‌های لازم و نبود فایل اضافه assertion می‌شود.
- گواهی loose در DriverPackage و گواهی مورد استفاده برای embedded resource در Setup باید SHA-256 یکسان داشته باشند؛ build در صورت mismatch fail می‌شود.
- فایل workflow `.github/workflows/build-controlcenter-v131.yml` تغییر کرد تا ZIP تمیز مشتری با نام `HOSACO-HC630-V1.3.1-Clean-Installer` جدا از artifact شواهد CI آپلود شود.
- commitهای تغییر: build script `eca1b6fca8492a053547781a76eafcab6f4ec21a`؛ workflow `3725c415f06fb66177363c1cc3cc7a423733ccf1`.
- Runهای ناشی از دو commit: `47599121606` و `47599124533`. چون هر دو trigger شدند، فقط نتیجهٔ run نهاییِ دارای clean-artifact را برای تحویل آینده در نظر بگیر؛ این تکرار ناخواستهٔ trigger باید در گزارش ثبت شود.

## بستهٔ تمیز محلی ساخته‌شده از artifact موفق Release Run #12
- منبع: artifact همان Run #12 که در Windows CI صف موجود را upgrade کرد، DLL نسخه‌دار را hash-verify کرد، و چهار صفحهٔ Printer Properties / Printing Preferences را باز و ثبت کرد.
- مسیر فایل: `/mnt/data/HOSACO-HC630-V1.3.1-Clean-Package.zip`.
- ZIP دقیقاً 9 فایل دارد (Setup + 8 فایل runtime در DriverPackage)، CRC test موفق؛ حجم `66,148,164` bytes (~63.1 MiB).
- ZIP SHA-256: `5ecdc81d01f533d582fb91f31d88370c0f821a076983b71c3a733f7768089d16`.
- Setup SHA-256: `1d22e838d372787239e85f487ab8447baf5f0ec8baa0523b2b16480256e560be`.
- Certificate SHA-256: `2a060f955989c68285a25a77fb4242bf64485541bb0abba12bb590edbffdd8b2`.
- OEM UI DLL SHA-256: `983d4dc6b2ae66dbb3b83fd1508e2b4a33b3ffe54aa62e0a612d4600f6b8e82f`.
- این Setup و گواهی loose هر دو از یک artifact واحد هستند و hashهای آن‌ها با محتوای بستهٔ Build #12 تطبیق دارد. برداشت قبلی مبنی بر متفاوت‌بودن Run فایل Setup و گواهی برای فایل‌های تحویل‌شده در پاسخ آخر اشتباه بود؛ نباید تکرار شود.

## محدودیت باز — خطای اعتماد گواهی روی رایانهٔ کاربر
- پیام کاربر: `A certificate chain processed, but terminated in a root certificate which is not trusted by the trust provider.`
- گواهی همچنان self-signed CI است، نه WHQL/commercial-trusted.
- کد installer در مسیر نصبِ با رضایت کاربر، گواهی داخل embedded package را به LocalMachine\Root و LocalMachine\TrustedPublisher اضافه می‌کند؛ صرفاً پاک‌کردن DriverStore این خطا را حل نمی‌کند.
- تا دریافت log دقیق نصب از رایانهٔ کاربر، ریشهٔ خطای محیط کاربر قطعی اعلام نشود. هیچ فایل DriverStore به‌صورت دستی حذف نشود و هیچ bypass امنیت ویندوز پیشنهاد نشود.


# بازبینی عملکرد تب HOSACO Device در Printer Properties — 2026-12-06

## اثبات افزوده‌شدن واقعی
- تصویر `Device-HOSACO-Device.png` از Windows Server 2022 runner نشان می‌دهد تب `HOSACO Device` در پنجرهٔ Windows Printer Properties کنار تب‌های استاندارد اضافه شده است؛ این صرفاً صفحهٔ داخل Control Center یا ماکاپ نیست.
- گزارش runtime در artifact `HOSACO-run112-runtime.zip`:
  - Device window: `HOSACO HC-630 (File Output Test V1.2) Properties`.
  - UI Automation tab list شامل `HOSACO Device` است و screenshot واقعی ذخیره شد.
  - Document Preferences tab list شامل `HOSACO Paper/Quality`, `HOSACO Layout`, `HOSACO Advanced` است.
  - OEMUI runtime trace به‌صورت UTF-16LE decode شد و ثبت می‌کند: `IPrintOemUI::DevicePropertySheets reason=0` و `reason=2`; همچنین `DocumentPropertySheets reason=0` و `reason=2`.
  - این شواهد حضور plug-in و اجرای callback مربوط به ساخت/تخریب صفحات را اثبات می‌کنند.
- یک artifact قدیمی‌تر `HOSACO-V131-run1-artifacts.zip` خطای Device page داشت؛ آن نتیجه superseded شده و Run112 evidence موفق‌تر و جدیدتر است. در تکرار تست‌ها، نتیجهٔ Run112 را مبنا بگیر.

## محدودهٔ عملکرد اثبات‌شده
- کد `HOSACODevicePageProc` با `OpenPrinterW` و `GetPrinterW(level 2)` نام صف، پورت صف و نام درایور را از spooler می‌خواند؛ screenshot نشان می‌دهد مقادیر واقعی صف آزمایشی نمایش داده شده‌اند.
- مدل `HOSACO HC-630`، Product version `HOSACO HC-630 V1.3.1` و توسعه‌دهنده/وب‌سایت در حال حاضر hard-coded هستند.
- متن Device status صریحاً اعلام می‌کند وضعیت واقعی دستگاه query نشده؛ از این رو ادعای آنلاین/آفلاین در UI نشده است.
- دکمهٔ `Printing Preferences...` پیاده‌سازی شده و در WM_COMMAND تابع `DocumentPropertiesW(..., DM_PROMPT)` را فراخوانی می‌کند؛ اما UI Automation فعلی این دکمه را کلیک نکرده است. اسکریپت تست Device Properties و Printing Preferences را جداگانه باز می‌کند؛ بنابراین click-through همین دکمه هنوز اثبات نشده است. همچنین کد نتیجهٔ LONG تابع `DocumentPropertiesW` را بررسی نمی‌کند.
- دکمهٔ FA/EN تغییر متن و RTL را در همان context انجام می‌دهد؛ persistence زبان بین بارگذاری مجدد صفحه/پنجره تضمین نشده است.
- این تست روی صف آزمایشی Local File Port انجام شده، نه روی اتصال فیزیکی HC-630؛ هیچ COM یا فرمان حرکتی/سریال استفاده نشده است.

## ارزیابی و موارد بهبود پیش از اعلام نهایی
1. تست UI Automation باید روی خود تب Device دکمهٔ Printing Preferences را کلیک کند، پنجرهٔ مقصد را تشخیص دهد، HOSACO Paper/Quality را تأیید کند و برگشت/بستن پنجره را بدون crash بررسی کند.
2. `DocumentPropertiesW` باید خروجی موفق/ناموفق آن بررسی شود؛ در شکست، خطای قابل‌فهم نشان داده شود. `OpenPrinterW` و `GetPrinterW` نیز با خطای جداگانه و stale/unavailable data شفاف مدیریت شوند.
3. Product version hard-coded با نسخهٔ واقعی driver package/registry/file metadata همگام شود؛ ترجیحاً App version و Driver version جدا نمایش یابند.
4. وضعیت صف spooler (Ready/Paused/Printing/Error/Offline flag) در صورت نیاز به‌عنوان `Print queue status` جدا از `Plotter hardware status` نمایش داده شود. تا وقتی روش سخت‌افزاری تأییدشده وجود ندارد، Online/Offline واقعی HC-630 ادعا نشود.
5. چیدمان صفحهٔ Device بهبود یابد: تفکیک Device identity و Windows queue details، توازن فاصله‌ها، هم‌ترازی/اندازهٔ فونت، و دکمهٔ واضح‌تر برای ورود به تنظیمات چاپ.
6. ترجیح زبان EN/FA در سطح تنظیمات کاربر پایدار شود یا از تنظیم زبان Control Center دریافت شود.
7. نسخهٔ UI روی DPIهای 100/125/150/200 درصد و رزولوشن‌های متداول، همچنین زبان فارسی RTL، رگرسیون نشود.

## تصمیم
- تب واقعاً افزوده شده و نمایش/callback آن در Windows CI تأیید شده است.
- آن را هنوز «عملکرد کامل و نهایی Device page» تلقی نکن؛ click-through دکمه و سنجش داده/خطا باید آزمون شوند.
- موارد بالا برای مرحلهٔ بهبود بعدی ثبت شود و اجرای آزمون‌های قبلیِ tab presence تکرار نشود؛ فقط آزمون interaction جدید اضافه شود.


# نقشهٔ راه و اجرای عملی بهبود HOSACO Device — 2026-12-06

## هدف
تبدیل تب واقعی `HOSACO Device` در Windows Printer Properties از صفحهٔ اطلاعات ساده به پنل دقیق اطلاعات دستگاه و صف چاپ، بدون ادعای وضعیت سخت‌افزاریِ تأییدنشده.

## نقشهٔ راه مصوب
1. **هویت دستگاه:** مدل، درایور نصب‌شده، نسخهٔ واقعی بستهٔ درایور از Windows Driver API، توسعه‌دهنده و وب‌سایت.
2. **اطلاعات صف Windows:** نام صف، پورت، وضعیت/پرچم‌های Spooler، تعداد jobهای منتظر، Print Processor و Datatype.
3. **تفکیک وضعیت‌ها:** Queue Status فقط از `PRINTER_INFO_2` نمایش داده شود؛ Hardware/Plotter Online/Offline تنها پس از ایجاد و اعتبارسنجی query سخت‌افزاری مستقل مجاز است. تا آن زمان متن صریح «وضعیت سخت‌افزاری بررسی نمی‌شود» باقی بماند.
4. **Actions:** دکمهٔ Printing Preferences باید واقعاً پنجرهٔ Document Properties را باز کند و نتیجهٔ خطا را نمایش دهد؛ دکمهٔ Open Print Queue پنجرهٔ صف Windows را باز کند و شکست ShellExecute را گزارش دهد.
5. **زبان:** برچسب‌ها و وضعیت صف با انتخاب FA/EN هماهنگ شوند.
6. **آزمون تعاملی:** UI Automation باید دکمهٔ Printing Preferences در صفحهٔ Device را کلیک کند، هر سه صفحهٔ سندی را در پنجرهٔ بازشده شناسایی کند و تصویر runtime بگیرد. تست مستقل قبلی Printing Preferences همچنان برای رگرسیون حفظ شود.
7. **رگرسیون ظاهری:** آزمون واقعی Windows property sheet با تصویر، DPI و اندازه پنجره؛ بعداً 100/125/150/200 درصد و فارسی RTL اضافه شود.

## پیاده‌سازی انجام‌شده در سورس
- `driver-core/windows-ui/HOSACOUI.rc`:
  - دیالوگ Device به ساختار دو‌بخشی `DEVICE IDENTITY` و `WINDOWS PRINT QUEUE` بازچینی شد.
  - فیلدهای نسخهٔ بسته، وضعیت صف، تعداد job، Print Processor/Datatype و دو دکمهٔ عملی اضافه شدند.
  - اندازهٔ پنجره متناسب با اطلاعات جدید افزایش یافت.
- `driver-core/windows-ui/resource.h`:
  - شناسه‌های کنترل‌های جدید و GroupBoxها تعریف شدند.
- `driver-core/windows-ui/HOSACOUI.cpp`:
  - اطلاعات صف با `OpenPrinterW` و `GetPrinterW(level 2)` خوانده می‌شوند.
  - وضعیت صف از پرچم‌های شناخته‌شدهٔ `PRINTER_STATUS_*` و پرچم‌های ناشناخته با کد hex نمایش داده می‌شود؛ این داده، telemetry پلاتر نیست.
  - نسخهٔ بسته از `GetPrinterDriverW(level 6)` و `dwlDriverVersion` گرفته می‌شود؛ اگر Windows آن را گزارش نکند، عبارت `Not reported by Windows` نمایش داده می‌شود، نه نسخهٔ ساختگی.
  - نام صف/پورت/درایور، pending jobs، processor و datatype از metadata واقعی spooler مقداردهی می‌شوند.
  - دکمهٔ Printing Preferences نتیجهٔ `DocumentPropertiesW(DM_PROMPT)` را بررسی می‌کند و در خطا Win32 error نشان می‌دهد.
  - دکمهٔ Open Print Queue با `ShellExecuteW` و PrintUIEntry اجرا می‌شود و خطای Shell را گزارش می‌دهد.
  - متن Queue Status هنگام تغییر زبان دوباره قالب‌بندی می‌شود.
- `tools/HOSACO-ControlCenter/Verify-PrinterProperties.ps1`:
  - مسیر کلیک واقعی UI Automation روی Printing Preferences اضافه شد.
  - پس از کلیک باید یک پنجرهٔ جدا شامل هر سه تب Paper/Quality، Layout و Advanced پیدا شود؛ screenshot مسیر Device button ذخیره می‌شود.
  - cleanup پنجرهٔ Preferences و Device در مسیر موفق و خطا پیش‌بینی شده است.
  - موفقیت تست به بازشدن واقعی پنجره از همان دکمه وابسته شده و presence-only کافی نیست.
- `.github/workflows/build-controlcenter-v131.yml`:
  - اسکریپت Verify-PrinterProperties به path filter اضافه شد.
  - concurrency group با `cancel-in-progress: true` تنظیم شد تا اجراهای موازی و تکراری روی یک شاخه جایگزین شوند.

## Commitهای پیاده‌سازی
- resource IDs: `31410f676cccd054edd39fc162100b032d094dde`
- Device page layout: `8948ba9fb55a99e0d236d04528af0ad59a79ded3`
- group IDs: `a60e778160184711bcb257c26072a28257d2fc3a`
- live queue metadata/actions: `edd0d2b3a6683641689e46c50059c791bfc58206`
- Persian queue status synchronization: `9f249e3cd3f1f913e0344accc406bb11f6152d33`
- Device language handler fix: `7c4b4f9e6c7e5f5505e6a13547b9eb13693f64ee`
- UI Automation button interaction: `dbd35bd38b64b35f62cbdb66b406ebe7be5258aa`
- nested dialog cleanup: `32dd088c51cba2f6c001e34779a213128b59c760`
- CI concurrency/path filter: `e1ebf8e09e7e5b3350b77d1a96f17eac897bb606`

## وضعیت آزمون و قواعد ادامه
- آزمون قبلی تب Device و سه صفحهٔ Printing Preferences روی Windows CI موفق بوده است؛ این نتیجه فقط وجود تب‌ها را اثبات می‌کرد، نه دکمهٔ داخلی صفحهٔ Device را.
- تغییرات بالا در سورس ثبت شده‌اند؛ تا پایان Build/Runtime تازه، عملکرد نسخهٔ اصلاح‌شده را PASS اعلام نکن.
- در اجرای بعدی، یک Windows CI نهایی روی HEAD شاخه باید resource compile، UI plug-in build، نصب/upgrade package، نمایش Device، کلیک مستقیم دکمهٔ Preferences، شناسایی سه صفحه، و capture GDI/XPS قبلی را اجرا کند.
- فقط همان اجرای جدید و نهایی را برای تأیید بپذیر؛ تست‌های قبلی حضور تب را بی‌دلیل تکرار نکن.
- دکمهٔ Open Print Queue در کد پیاده‌سازی شده؛ اگر آزمون UI تعاملی‌اش اضافه نشد، آن را «کدش موجود است ولی کلیک آن در CI اثبات نشده» گزارش کن.
- هیچ COM، فرمان serial/motion یا چاپ فیزیکی مجاز/اجرا نشده است.
- تا زمانی که سخت‌افزار HC-630 به شکل ایمن و با پروتکل معتبر query نشده، وضعیت آنلاین/آفلاین دستگاه نمایش داده نشود.


## تکمیل مسیر آزمون دکمه‌ها و جزئیات اخیر — 2026-12-06
- مدیریت خطای نبودن نام صف اصلاح شد؛ در این مسیر دیگر `GetLastError` قدیمی/نامرتبط نمایش داده نمی‌شود: commit `6d4a4d4fb4dfd0bc076e9931eccbc320a5a91047`.
- تست دکمهٔ Printing Preferences با ارسال `BM_CLICK` غیرمسدودکننده به HWND همان کنترل انجام می‌شود تا modal بودن `DocumentProperties(DM_PROMPT)`، thread آزمون را متوقف نکند: `75a48cb5d23111a3d139c414beb3dd2de1b9bdae`.
- اسکریپت UI Automation اکنون وجود و کلیک دکمهٔ `Open Print Queue`، بازشدن یک پنجرهٔ مجزا با نام صف مورد انتظار و ذخیرهٔ screenshot را نیز مطالبه می‌کند: `3f0d9f9c401c13e983de0ef76bfc04067d93682d`.
- پاک‌سازی پنجره‌های تو‌در‌تو در مسیر موفق و خطا اصلاح شد: `9854ec8aeb31c16f61146abbbef70c032486ee8b`.
- rerun آزمون ویندوز: workflow run `47605607786`، attempt جدید job `145944186747`. این اجرا پس از checkout نسخهٔ اسکریپت کاملِ Open Print Queue انجام نشد؛ برای تأیید آزمون کلیک‌ها باید پس از پایان آن، یک rerun دیگر روی HEAD آخر شاخه انجام شود.
- توجه: PASS اجراهای اولیهٔ runهای `47605554786`, `47605569668`, `47605575733` مربوط به زمان قبل از پیاده‌سازی نهایی C++ بودند و به‌عنوان تأیید نسخهٔ بازطراحی‌شده حساب نمی‌شوند. run `47605607786` نیز build/runtime را PASS کرد، اما اسکریپت آزمون تعاملی کامل بعداً تغییر کرد؛ هیچ‌یک جایگزین rerun نهایی با دو کلیک واقعی نیستند.


## یافتهٔ تازهٔ آزمون تعاملی Device و اصلاح چیدمان — 2026-12-06
- اجرای runtime با سورس اولیهٔ بازطراحی‌شده، تب `HOSACO Device` را در Windows واقعی نشان داد و metadata زندهٔ صف را درست خواند: queue name، port، driver name، DriverVer برابر `1.3.1.1`، Print Processor/Datatype=`winprint / RAW`، jobs=0 و no Windows status flags.
- screenshot همان اجرا نشان داد دیالوگ 640 dialog units از عرض property sheet استاندارد بیشتر است؛ گروه سمت راست و دکمه‌ها خارج از محدودهٔ قابل‌مشاهده/دسترسی قرار گرفته بودند. این علت محتملِ پیدا نشدن دکمهٔ Preferences در آزمون است، نه اثبات خرابی callback درایور.
- اندازهٔ Device dialog به `520 × 420` برگشت و دو ستون در عرض استاندارد بازچینی شدند؛ دکمه‌های Open Print Queue و Printing Preferences اکنون در محدودهٔ صفحه قرار دارند. commit: `8bf542935a4d90d15aabeb518c7ffc2b7a333bdb`.
- گزارش آزمون در حالت fail اکنون علت داخلی تعامل Device را همراه جزئیات درج می‌کند: commit `d42b9e34d423c5dbb2a52bebd5347ebfe1ff9530`.
- Failure evidence artifact از اجرای قبلی: ID `15969446873`. این اجرا اثبات کرد Device callback/تب، queue metadata retrieval و نسخهٔ 1.3.1.1 کار می‌کنند؛ اما به‌دلیل clip شدن دکمه‌ها، interaction gate را PASS نکرد. نباید به‌عنوان تأیید دو دکمه گزارش شود.
- اجرای بعدی باید روی HEAD شامل عرض 520 و test script دارای asynchronous `BM_CLICK` برای هر دو دکمه انجام شود. انتظار می‌رود test screenshot جدید Device، پنجرهٔ Preferences بازشده از خود تب Device و پنجرهٔ Print Queue را ثبت کند.


## یافتهٔ دوم دربارهٔ clipping و اصلاح ارتفاع Device page — 2026-12-06
- اجرای جدیدتر run `47606213552`، artifact شواهد `15969631756`، ثابت کرد عرض 520 واحدی دو ستون را کامل در پنجره نمایش می‌دهد و queue metadata/version `1.3.1.1` درست می‌آید.
- با این حال screenshot نشان داد ناحیهٔ عمودی native property sheet برای ارتفاع 420 واحد کافی نیست؛ status note نزدیک لبهٔ پایین دیده می‌شد و دو دکمه در پایین قاب بریده بودند. بنابراین کلیک Preferences به پنجرهٔ مقصد نرسید و interaction test fail شد.
- Device dialog به `520 × 360` واحد کاهش یافت؛ ارتفاع GroupBoxها و خطوط اطلاعات بازچینی شد و status note + دو دکمه در نوار پایین، داخل ناحیهٔ قابل مشاهده قرار گرفتند.
- commit اصلاح ارتفاع: `e0570b667a173de3c3335c61c23f4d1a52569fb4`.
- این یک اصلاح UI مبتنی بر تصویر واقعی و runtime است، نه تغییر سهل‌گیرانه در assertion آزمون.
- تأیید بعدی باید screenshot جدید را بازبینی کند و دو دکمه را با UI automation از خود صفحه Device کلیک کند. تا آن زمان Device page را «نمایش و داده‌های صف PASS؛ interaction هنوز در انتظار آزمون» ثبت کن.


## اجرای اعتبارسنجی بعد از اصلاح اندازهٔ 520×360 — 2026-12-06
- Windows CI run: `47606566207`; job: `145946394330`.
- سورس Device dialog: commit `e0570b667a173de3c3335c61c23f4d1a52569fb4` (520×360) به‌عنوان نسخهٔ شروع این run.
- وضعیت زمان ثبت: Setup/checkout/.NET موفق؛ WDK/SDK restore در حال اجرا؛ هنوز هیچ نتیجه‌ای برای دکمه‌ها ثبت نشده است.
- پس از completion باید evidence screenshot جدید، Device button → Preferences و Device button → Open Print Queue را بازبینی کنی.
- اگر این run قبل از رسیدن به latest UIA test script checkout شده باشد، از آن صرفاً برای build/UI height evidence استفاده کن و rerun نهایی روی HEAD فعلی انجام بده.


## تشخیص قطعی مسیر دکمهٔ Printing Preferences و تغییر به PrintUIEntry — 2026-12-06
- در اجرای Windows روی دیالوگ 520×360، screenshot واقعی نشان داد دکمه‌های `Open Print Queue` و `Printing Preferences...` هر دو داخل قاب و قابل مشاهده‌اند؛ clipping برطرف شده است.
- با وجود نمایش دکمه، ارسال `BM_CLICK` به مسیر قبلی که `DocumentPropertiesW(DM_PROMPT)` را از callback صفحهٔ Device صدا می‌زد، پنجرهٔ جداگانهٔ Document Preferences را باز نکرد. این نتیجه برای تکرار در CI ثبت شد؛ آن پیاده‌سازی به‌عنوان عملکرد تأییدشده باقی نمی‌ماند.
- مستند رسمی Microsoft برای `rundll32 printui.dll,PrintUIEntry`، گزینهٔ `/e` را برای نمایش Printing Preferences و `/o` را برای نمایش Print Queue تعریف می‌کند: https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/rundll32-printui
- کد دکمهٔ Preferences اکنون:
  1. نام صف را بررسی می‌کند.
  2. با `OpenPrinterW` وجود صف را بررسی و handle را می‌بندد.
  3. با `ShellExecuteW` فرمان `rundll32.exe printui.dll,PrintUIEntry /e /n "<queue>"` را اجرا می‌کند.
  4. کد خطای ShellExecute را به کاربر نشان می‌دهد و تلاش موفق/ناموفق را در `OEMUI-runtime.log` trace می‌کند.
- commit این تغییر: `ef28aabd0015f4bfdd76eed0b7d18f2e7d97073b`.
- Windows validation run: `47606944770`, job `145947599297`; وضعیت آغاز: Set up/checkout/.NET موفق، WDK/SDK restore در حال اجرا.
- این مسیر باید با UI Automation از همان تب Device کلیک شود و پنجرهٔ جدید شامل سه صفحهٔ Paper/Quality، Layout و Advanced شناسایی گردد. بازکردن مستقل Preferences از بیرون صفحه به‌تنهایی کافی نیست.


## نتیجهٔ واقعی اجرای Windows پس از اتصال دکمه‌ها به PrintUIEntry — 2026-12-06
- اجرای Windows run `47606944770`, job `145947599297`، دروازه‌های build/sign و upgrade صف موجود را PASS کرد:
  - بستهٔ نسخه‌دار ساخته و ثبت شد.
  - صف RAW موجود حفظ شد و SHA-256 فایل `HOSACOUI-V131.dll` پس از upgrade با بسته برابر بود.
  - صفحهٔ Device در Windows نمایش داده شد و metadata واقعی صف و DriverVer=1.3.1.1 خوانده شد.
- **دکمهٔ Printing Preferences از خود تب HOSACO Device PASS شد.** پنجرهٔ جدید `HOSACO HC-630 (File Output Test V1.2) Printing Preferences` باز شد؛ UI Automation تب‌های `HOSACO Paper/Quality`, `HOSACO Layout`, `HOSACO Advanced` را پیدا کرد و screenshot واقعی گرفت.
- **دکمهٔ Open Print Queue از خود تب HOSACO Device نیز پنجرهٔ صف را باز کرد.** UI Automation پنجرهٔ جداگانه با نام صف درست را پیدا کرد و screenshot آن را ذخیره کرد. بنابراین مسیر اجرایی هر دو دکمه از نظر بازکردن پنجره در Windows runtime تأیید شده است.
- Run با وجود بازشدن هر دو پنجره، در مرحلهٔ نهایی screenshot validation fail شد: فایل PNG صف `7,558` بایت بود و قانون قبلی به‌اشتباه حداقل 10,000 بایت مطالبه می‌کرد. تصویر واقعی دیده شد و شامل نوار عنوان، منوها، ستون‌های Document Name/Status/Owner/Pages/Size/Submitted و صف خالی بود؛ پس تصویر خراب یا خالی نبود.
- شواهد:
  - Artifact ID `15969598057`؛ ZIP `HOSACO-HC630-V1.3.1-Device-Queue-Evidence-Run.zip`.
  - screenshot Device: `Device-HOSACO-Device.png`.
  - screenshot Preferences بازشده از دکمه: `Device-Button-Opened-Printing-Preferences.png`.
  - screenshot Print Queue بازشده از دکمه: `Device-Button-Opened-Print-Queue.png`.
  - گزارش `printer-properties-runtime-test.txt` متن دقیق PASS دکمهٔ Preferences و پنجرهٔ صف را ثبت کرده است.
- اسکریپت screenshot validation اصلاح شد: حداقل اندازه 2KB، بررسی PNG signature هشت‌بایتی و بررسی ابعاد/محدودهٔ پنجره. commit: `bb1412b661571d8f38b492c656623fb021f2e1a2`.
- اعتبارسنجی مجدد پس از اصلاح: run `47607218693`, job `145948481678` (در حال اجرا هنگام ثبت این چک‌پوینت).
- بنابراین تعامل هر دو دکمه در Windows CI عملاً باز شده و مشاهده شده است؛ اجرای بعدی باید فقط اصلاح آستانهٔ screenshot و بسته‌بندی تمیز را تأیید کند. این نتیجه هنوز نصب روی رایانهٔ کاربر یا ارتباط/وضعیت سخت‌افزار HC-630 را ثابت نمی‌کند.


# نتیجهٔ نهایی مسیر HOSACO Device و بسته‌بندی کم‌حجم — 2026-12-06

## وضعیت
<Badge>PASS — Windows CI runtime</Badge>
- Windows workflow run: `47607218693`
- Windows job: `145948481678` — completed / success
- Clean installer artifact: `HOSACO-HC630-V1.3.1-Clean-Installer`, artifact ID `15969726903`
- CI evidence artifact: `HOSACO-HC630-V1.3.1-CI-Evidence`, artifact ID `15968799608`

## اثبات‌های عملی صفحهٔ Device
- پنجرهٔ Windows Printer Properties با تب واقعی `HOSACO Device` باز شد.
- UI Automation از خود تب Device دکمهٔ `Printing Preferences...` را کلیک کرد؛ پنجرهٔ جداگانهٔ `HOSACO HC-630 (File Output Test V1.2) Printing Preferences` باز شد.
- تب‌های سفارشی `HOSACO Paper/Quality`, `HOSACO Layout`, `HOSACO Advanced` در پنجرهٔ Preferences پیدا و screenshot شدند.
- دکمهٔ `Open Print Queue` از خود تب Device کلیک شد؛ پنجرهٔ جداگانهٔ صف با عنوان `HOSACO HC-630 (File Output Test V1.2)` باز و screenshot شد.
- گزارش Runtime عبارت‌های PASS برای هر دو دکمه دارد؛ این نتیجه فراتر از presence-only است و مسیر واقعی کلیک و بازشدن پنجره‌ها را اثبات می‌کند.
- داده‌های Device/Queue به‌صورت runtime خوانده شدند: نام صف، نام درایور، پورت، وضعیت Print Spooler، تعداد Job، Print Processor/Datatype و DriverVer=`1.3.1.1`.
- وضعیت سخت‌افزاری پلاتر هنوز query نمی‌شود؛ UI صریحاً می‌گوید وضعیت نمایش‌داده‌شده فقط وضعیت صف Windows است.

## سایر دروازه‌های موفق همان Run
- signed versioned package build موفق.
- ارتقای صف قبلی موفق؛ identity صف RAW حفظ شد؛ SHA-256 فایل `HOSACOUI-V131.dll` نصب‌شده با بسته دقیقاً برابر بود: `6F4AB7A9170E2BDF8A45A5FE85D2D2A71EF3C25FB1416C0A26B7A5EF9A3E93F3`.
- چهار صفحهٔ native Windows Printer Properties/Printing Preferences ظاهر شدند.
- GDI native Win32 vector به payload سازگار HC-630 PDL تبدیل شد: 152 bytes.
- XPS PathGeometry از مسیر native filter به payload HC-630 PDL تبدیل شد: 1416 bytes.
- خروجی‌های GDI/XPS فقط Local File Port capture در runner هستند؛ این‌ها چاپ فیزیکی یا تست FreeHand روی PC کاربر نیستند.

## حل false-negative تصویر صف
- در run قبلی، پنجرهٔ صف واقعاً باز شد و screenshot PNG سالم 7,558 bytes بود، ولی شرط قدیمی 10,000 bytes آن را به‌اشتباه خالی تلقی کرد.
- شرط اصلاح‌شده حداقل 2KB، PNG signature و ابعاد پنجره را بررسی می‌کند.
- Run `47607218693` با این اصلاح به SUCCESS رسید و evidence شامل شش screenshot/runtime captures است.

## بستهٔ مشتری
- مسیر محلی بررسی‌شده: `/mnt/data/hosaco-clean-final/HOSACO-HC630-V1.3.1-Windows-x64.zip`.
- ZIP سالم است و دقیقاً 9 فایل دارد:
  1. `HOSACO-HC630-V1.3.1-Setup.exe`
  2. `DriverPackage/HOSACO-HC630-pipelineconfig.xml`
  3. `DriverPackage/HOSACO-HC630-TestSigning.cer`
  4. `DriverPackage/hosaco-hc630-v3.cat`
  5. `DriverPackage/HOSACO-HC630-V3.gpd`
  6. `DriverPackage/HOSACO-HC630-V3.inf`
  7. `DriverPackage/HOSACO-HC630-V3.ini`
  8. `DriverPackage/HOSACOUI-V131.dll`
  9. `DriverPackage/amd64/HOSACOFilter.dll`
- screenshot، گزارش، README، build report و فایل تست داخل ZIP مشتری نیستند.
- اندازهٔ ZIP داخلی: `68,502,514` bytes (~65.3 MiB).
- SHA-256 ZIP داخلی: `0d2691555f0a323263a0d78166e4ede53951502abdc0ca639bcfb6c5483866a4`.
- SHA-256 Setup: `d64a3de0eaf6f55e77403afabdd7ebf5a11322d52b0e2b9d80fee948d2590d62`.
- SHA-256 UI DLL: `6f4ab7a9170e2bdf8a45a5fe85d2d2a71ef3c25fb1416c0a26b7a5ef9a3e93f3`.
- SHA-256 artifact upload ZIP: `88e21b8bfca954a77578fb4a5411fb13191d7c74da181cc1801beec7c022c96b`.

## محدودیت‌های باقیمانده و هشدار انتشار
- **گواهی همچنان Self-Signed و CI test certificate است؛ WHQL یا Microsoft-trusted commercial signing نیست.** مشخصات گواهی این build:
  - Subject/Issuer: `CN=HOSACO HC-630 V1.3.1 CI Test Signing`
  - SHA-1 thumbprint: `E0DA14441DA0D6172F64A757E01B6F09DFAE9F08`
  - اعتبار: 2026-12-06 تا 2027-12-06.
- کاربر قبلاً خطای عدم اعتماد به root certificate را گزارش کرده است؛ PASS در CI این خطای نصب روی PC کاربر را رفع/تأیید نمی‌کند. این بسته را به‌عنوان انتشار تجاری بدون هشدار گواهی معرفی نکن.
- نصب روی PC کاربر، چاپ فیزیکی HC-630 و اجرای واقعی از FreeHand/HyCAD هنوز انجام نشده‌اند.
- هیچ COM port یا فرمان serial/motion استفاده نشده؛ Speed/Force همچنان غیرفعال است.
- تمام آزمون‌های قبلی Device tab presence، queue metadata و button interactions دیگر تکرار نشوند مگر سورس/UI/driver package mapping تغییر کند.

---

## درخواست جدید کاربر: آزادسازی تمام COMها و Auto-detect — 2026-12-06

### تصمیم اجرایی قطعی
- کاربر صریحاً درخواست کرد تمام پورت‌های COM آزاد، قابل مشاهده و قابل انتخاب باشند؛ محدودیت قبلی COM9 لغو شد.
- این ثبت، هر قانون تاریخی «COM9 blocked / remains locked» را برای رفتار Control Center از این تاریخ به بعد **رسماً supersede** می‌کند. یادداشت‌های قدیمی فقط تاریخچه‌اند و نباید در کد یا رفتار نسخهٔ جدید اعمال شوند.
- ایمنی همچنان برقرار است: آزادبودن انتخاب پورت به معنی مجوز تست سریال، بازکردن پورت، ارسال فرمان حرکتی یا چاپ فیزیکی در زمان نصب/تشخیص خودکار نیست.

### پیاده‌سازی سورس
- فایل: `tools/HOSACO-ControlCenter/MainForm.cs`
- Commit: `b285fa61eeb6b79f60a4a17c80d03363fac76a13`
- Blob فعلی MainForm پس از commit: `ba5f1a4a8a655549816765344c54407ca3f653b2`
- تمام خروجی‌های `SerialPort.GetPortNames()` بدون blacklist وارد فهرست می‌شوند؛ COM9 و هر شمارهٔ دیگر از نظر syntax و موجودبودن در Windows پذیرفته می‌شود.
- تابع `IsCom9` و تمام پیام‌های «COM9 is blocked» حذف شدند.
- اولویت ثابت COM8/COM7 از انتخاب پیش‌فرض حذف شد؛ برنامه نباید بر اساس شمارهٔ COM حدس بزند.
- برچسب پورت از CH341-only به Serial COM تغییر کرد.
- دکمهٔ مستقل `Auto-detect` / «تشخیص خودکار» به صفحهٔ Device & Port اضافه شد.
- الگوریتم تشخیص:
  1. اگر صف HOSACO موجود باشد، پورت COM فعلی همان صف و فقط در صورت حضور در فهرست پورت‌های فعال ویندوز انتخاب می‌شود.
  2. در غیر این صورت، اگر دقیقاً یک USB-to-serial adapter شناخته‌شده شناسایی شود، همان پورت انتخاب می‌شود. تشخیص شامل CH340/CH341، USB Serial، FTDI، Prolific، CP210x/Silicon Labs و شناسه‌های سخت‌افزاری شناخته‌شده است.
  3. اگر فقط یک COM فعال در ویندوز وجود داشته باشد، همان انتخاب می‌شود.
  4. اگر چند گزینه وجود داشته باشد و تشخیص یکتا ممکن نباشد، برنامه انتخاب حدسی انجام نمی‌دهد و انتخاب دستی می‌خواهد.
- تشخیص خودکار فقط metadata صف و PnP/WMI ویندوز را می‌خواند؛ هیچ `SerialPort.Open`, `SerialPort.Write` یا فرمانی به دستگاه اضافه نشده است.
- راهنمای پورت و پیام‌های اعتبارسنجی نیز از محدودیت COM9 پاک‌سازی شدند و محدودیت واقعی تشخیص adapter از تأیید پروتکلی خود پلاتر تفکیک شد.

### بازبینی ایستای پس از Commit
- `COM9` و `IsCom9` در MainForm باقی نمانده‌اند.
- انتخاب ثابت COM7/COM8 باقی نمانده است.
- `SerialPort.GetPortNames()` همچنان منبع فهرست پورت‌هاست.
- توابع Auto-detect، خواندن پورت صف HOSACO و جستجوی USB serial adapter در سورس وجود دارند.
- جستجوی ایستا هیچ `SerialPort.Open` یا `SerialPort.Write` در MainForm نشان نداد.
- Windows workflow پس از commit سورس: run `47616851655`، هنگام ثبت این checkpoint در حال اجرا بود. نتیجهٔ Build و Runtime تا زمان پایان workflow **NOT YET VERIFIED** است؛ PASS فرض نشود.
- هیچ COM، دستگاه فیزیکی یا فرمان حرکتی برای این اصلاح آزمایش نشده است.

### قاعدهٔ ادامه
- تست‌های قبلی نصب/ارتقای Driver V1.3.1، UI Device و GDI/XPS تکرار نشوند؛ فقط workflow جدیدی که به‌واسطهٔ تغییر MainForm اجرا شده برای build و regression استفاده شود.
- بعد از پایان CI، وضعیت COM9/all-COM enumeration و نمایش/کلیک Auto-detect را در صورت وجود آزمون UI موجود بررسی کن. CI نباید هیچ پورت COM واقعی را باز کند یا روی سخت‌افزار تست کند.
- تشخیص USB-to-serial adapter را هرگز به‌عنوان اثبات ارتباط واقعی با HC-630 یا تأیید آنلاین‌بودن دستگاه گزارش نکن.

### تکمیل آزمون پذیرش COM و Auto-detect — 2026-12-06
- برای جلوگیری از اکتفا به Build صرف، حالت `--verify-installer-ui` گسترش یافت تا:
  - قانون نام پورت `COM1`, `COM9`, `COM27` را بدون وابستگی به حضور سخت‌افزار معتبر بداند و `LPT1` را رد کند.
  - فهرست پورت‌های واقعی برگشتی از `SerialPort.GetPortNames()` را با آیتم‌های ComboBox مقایسه کند و اطمینان دهد هیچ پورت ویندوز از UI جا نمانده است.
  - معتبر بودن تمام پورت‌های فعال ویندوز برای انتخاب و اتصال کنترل Auto-detect به UI را assert کند.
- Commit افزودن assertionها: `29ef48d73f9ba75d7dcb1c41c55fdcd5b03c26e4`
- Blob فعلی MainForm: `03529689164137064ff956ca790c7047a865e20f`
- Windows CI تازه روی این commit: run `47616963462`؛ هنگام این ثبت در وضعیت **PENDING**. اجرای قبلی `47616851655` نباید به‌عنوان تأیید نسخهٔ نهایی تلقی شود؛ نسخهٔ دارای assertionهای جدید، معیار نهایی است.
- این آزمون‌ها صرفاً enumeration و UI را بررسی می‌کنند؛ هیچ پورت COM واقعی باز یا نوشته نمی‌شود و هیچ دستگاهی فرمان نمی‌گیرد.

### خطای کامپایل CI و اصلاح آن — 2026-12-06
- Windows CI run `47616963462` روی commit `29ef48d73f9ba75d7dcb1c41c55fdcd5b03c26e4`، بعد از ساخت موفق HOSACOUI native DLL و امضای Catalog، هنگام `dotnet publish` برنامه متوقف شد.
- خطای تازه: `MainForm.cs(314,22) CS1929`؛ فراخوانی `args.Contains("--verify-installer-ui", StringComparison.OrdinalIgnoreCase)` برای آرایهٔ string overload معتبری نداشت.
- اصلاح: استفاده از `StringComparer.OrdinalIgnoreCase` که با دیگر فراخوانی‌های آرایه‌ای پروژه سازگار است.
- commit اصلاح: `f96f71a672d6553cf082838ac484462e40113a06`.
- Blob اصلاح‌شده MainForm: `398bc28a33752fc4799f67e5c573d9da0b6c7f10`.
- در Run شکست‌خورده هیچ EXE تازه‌ای تولید/آپلود نشد؛ Artifact فقط شواهد CI و package signing evidence بود و artifact نصب مشتری ایجاد نشد.
- معیار ادامه: CI جدیدی که از commit اصلاح‌شده شروع شده باید ابتدا EXE publish و `--verify-installer-ui` را PASS کند، سپس upgrade/UI runtime و خروجی‌های بسته را بررسی کند. تکرار upgrade logic فقط چون CI fail شده لازم نیست مگر مرحلهٔ تازه نشان دهد به آن رسیده یا شکست مربوط به آن است.

### همگام‌سازی مستندات با رفتار جدید پورت — 2026-12-06
- `tools/HOSACO-ControlCenter/README.md` به‌روزرسانی شد؛ عبارت قدیمی «COM9 is blocked» حذف شده است.
- README اکنون آزادبودن تمام پورت‌های Windows، منطق Auto-detect از صف موجود و metadata مبدل‌های USB-to-serial، و عدم بازکردن پورت/عدم ارسال فرمان در مرحلهٔ تشخیص را مستند می‌کند.
- commit مستندات: `e6512b66b2b95a6a6da6c0609dbad72446843ea5`.
- این تغییر مستنداتی است و در مسیر Build/Runtime برنامه تغییری ایجاد نمی‌کند؛ آزمون اصلی همچنان run `47617388732` روی سورس اصلاح‌شدهٔ `f96f71a672d6553cf082838ac484462e40113a06` است.


### نتیجهٔ نهایی اصلاح COM و Auto-detect و بستهٔ جدید — 2026-12-06

#### CI و آزمون برنامه
- Windows workflow run: `47617388732` — **SUCCESS**؛ job: `145980534671`.
- Run با commit `f96f71a672d6553cf082838ac484462e40113a06` آغاز شده است. هنگام checkout، شاخه به commit مستنداتی `6b9b0918ff7eab125f1caed6a14cd3969d16abd7` رسیده بود؛ فایل اجرایی MainForm همان blob اصلاح‌شدهٔ `398bc28a33752fc4799f67e5c573d9da0b6c7f10` را داشت.
- اسکریپت `Build-V131-CI.ps1` پس از Publish، برنامه را با سه آرگومان `--verify-package`, `--verify-installer-ui`, و `--verify-powershell-error-decoder` اجرا می‌کند و برای هر ExitCode غیرصفر کل Build را fail می‌کند. چون job و run با SUCCESS پایان یافته‌اند، هر سه بررسی با ExitCode=0 تمام شده‌اند.
- آزمون `--verify-installer-ui` به‌طور مشخص سیاست نام `COM1`, `COM9`, `COM27` را معتبر و `LPT1` را نامعتبر بررسی می‌کند؛ تمام COMهایی را که Windows runner از `SerialPort.GetPortNames()` گزارش می‌کند باید در ComboBox ببیند و `IsValidPort` را برای آن‌ها true بیابد؛ کنترل Auto-detect باید فعال، دارای متن انگلیسی درست و ComboBox در حالت DropDownList باشد.
- این assertion، فهرست COMهای گزارش‌شده توسط همان Windows runner را پوشش می‌دهد؛ به معنی تست همهٔ سخت‌افزارها روی PC کاربر نیست. الگوریتم Auto-detect از queue/PnP metadata استفاده می‌کند؛ در CI هیچ COM باز یا نوشته نشد، دکمه با یک مبدل یا HC-630 فیزیکی handshake نشد و آنلاین‌بودن پلاتر اثبات نشده است.
- آزمون upgrade صف قبلی و fallback، حفظ RAW queue و hash verification فایل UI PASS شد. چهار صفحهٔ Windows Printer Properties/Printing Preferences ظاهر شدند. آزمون GDI برداری 152-byte و XPS PathGeometry 1416-byte نیز به PDL سازگار HC-630 رسیدند؛ این‌ها Local File Port capture هستند، نه چاپ فیزیکی یا آزمایش FreeHand/HyCAD روی PC کاربر.
- در سورس `MainForm.cs` هشدار کامپایل غیرمسدودکنندهٔ `CS0162 Unreachable code` در خط 493 ثبت شد؛ Build و آزمون‌ها با وجود آن موفق بودند.

#### Artifact و بررسی مستقل فایل
- Clean installer artifact: `HOSACO-HC630-V1.3.1-Clean-Installer`, ID `15974151311`, size `68,300,203` bytes, GitHub artifact SHA-256: `d0943649e67e6d3d488ad9bc4234219b939af145fffb81af46c65dab8f03de03`.
- CI evidence artifact: `HOSACO-HC630-V1.3.1-CI-Evidence`, ID `15974460158`, size `775,743` bytes, SHA-256: `415832ef73d31efe476fb62f8b8980865e1d24059e76c0e27864f6c19bab6f57`.
- آرشیو Clean installer دانلود و باز شد؛ ZIP داخلی با `testzip()` بررسی و سالم گزارش شد و دقیقاً 9 فایل داشت: Setup.exe به‌علاوه 8 فایل DriverPackage (INF, GPD, INI, XML, CAT, CER, HOSACOUI DLL, amd64 filter DLL).
- SHA-256 بستهٔ مشتری `HOSACO-HC630-V1.3.1-Windows-x64.zip`: `5f8100d9fa2f0df4e7a204b01ed3eb0bdf006f9bf56c1bc6c4497c5cfc0ada87`؛ اندازه: `68,502,439` bytes.
- SHA-256 فایل اجرایی `HOSACO-HC630-V1.3.1-Setup.exe`: `02589b4dccf28c6e804621eff998838785fc571b1c8d87389b53060870723e29`؛ فایل PE32+ معتبر Windows x64 است.
- SHA-256 فایل UI نصب‌شده در بسته `HOSACOUI-V131.dll`: `e40b8e0c78deea941c4604b19a1bceece9d81d76a76412e7b4323f2aaaca4e6d`؛ با hash گزارش‌شده در CI هنگام ثبت بسته و پس از upgrade صف برابر است.
- گواهی داخل DriverPackage self-signed است: Subject/Issuer `CN=HOSACO HC-630 V1.3.1 CI Test Signing`; SHA-1 thumbprint `37031533691AA692806BDB5300EA356542DC1169`; اعتبار از `2026-12-06 06:11:22 GMT` تا `2027-12-06 06:21:22 GMT`. این گواهی WHQL یا امضای تجاری مورد اعتماد Microsoft نیست؛ احتمال هشدار trust روی دستگاه کاربر پابرجاست.
- تولید Setup و artifact تأیید شده، اما نصب روی Windows شخص کاربر، چاپ فیزیکی، تست واقعی از FreeHand/HyCAD و شناسایی قطعی خود پلاتر هنوز انجام نشده‌اند.

#### قاعدهٔ عدم تکرار
- Run `47617388732` معیار نهایی CI برای سورس فعلی COM/Auto-detect است. آزمون‌های قبلی driver upgrade، native properties و GDI/XPS تکرار نشوند مگر کد مربوط تغییر کند یا کاربر خطای تازه گزارش دهد.
- مرحلهٔ بعدی واقعی فقط نصب آگاهانه روی PC کاربر و بررسی log/صف/پورت با حفظ صف موجود است؛ پس از آن تست چاپ می‌تواند روی خود دستگاه و با نظارت کاربر انجام شود. هیچ فرمان سریال/حرکتی در آزمون نصب یا Auto-detect ارسال نشود.


---

## خطای نصب واقعی کاربر و Hotfix دقیق — 2026-12-06

### گزارش و مدرک علت DLL قدیمی
- کاربر هنگام ارتقای نسخهٔ V1.3.1.1 با خطای stale OEM UI DLL مواجه شد:
  - Expected SHA-256: `E40B8E0C78DEEA941C4604B19A1BCEECE9D81D76A76412E7B4323F2AAACA4E6D`
  - Actual SHA-256: `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F`
  - Path: `C:\Windows\System32\spool\DRIVERS\x64\3\HOSACOUI-V131.dll`
- بازرسی Artifactهای پیشین GitHub نشان داد هش Actual دقیقاً با DLL در artifact `HOSACO-HC630-V1.3.1-Versioned-UI-Windows-x64`، artifact ID `15951964455`، از workflow run `47566404646` مطابقت دارد. بنابراین DLL باقی‌مانده، دادهٔ واقعی یک build قبلی HOSACO V1.3.1 است، نه هش تصادفی یا فایل ساختگی.
- هش DLL قدیمی دقیقاً `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F`؛ فایل 238,592 bytes؛ INF آن `DriverVer=12/05/2026,1.3.1.1` و INF/INI هر دو از نام ثابت `HOSACOUI-V131.dll` استفاده می‌کنند.
- علت قطعی: build بعدی همان basename ثابت را برای باینری متفاوت به‌کار برده بود. Windows Spooler می‌تواند فایل موجود با همان basename را در `spool\DRIVERS\x64\3` حفظ کند؛ در نتیجه تطبیق hash فایل نصب‌شده شکست می‌خورد.

### اصلاح DLL و هویت نسخه
- نسخهٔ hotfix در INF به `DriverVer=12/06/2026,1.3.1.2` ارتقا داده شد.
- هر native OEM UI build اکنون basename یکتا و مبتنی بر SHA-256 کامل محتوا می‌گیرد؛ الگو: `HOSACOUI-V131-<first-16-hex-of-SHA256>.dll`.
- INF، OEM INI مقدار `OEMConfigFile1`، MSBuild EmbeddedResource، استخراج بسته در Control Center، و verification نصب‌شده همگی از همان نام یکتای build استفاده می‌کنند.
- Setup هنگام استخراج، نسخه‌های hash-addressed قدیمی‌تر را از پوشهٔ محلی DriverPackage پاک می‌کند؛ فایل قدیمی ثابت `HOSACOUI-V131.dll` به‌عنوان وابستگی بستهٔ جدید استفاده نمی‌شود.
- hash نصب‌شده از `Get-PrinterDriver.DependentFiles` با فایل build-unique همان بسته مقایسه می‌شود؛ دیگر فایل ثابت قدیمی به اشتباه به‌عنوان dependency فعلی بررسی نمی‌شود.
- MainForm blob پس از اصلاحات اخیر: `22dcdfcac255abd170a741f29c265c1ffd1a2598`.
- csproj blob برای embedded UI filename پویا: `6f3467b2e8a029b3f60e0ea2d05beccc756d0cb8`.
- CI script blob فعلی: `56d8a3bdf096f4b3697dc4415eeddb61b03a3981`.

### اصلاح واقعی COM selector
- علت ضعف پیشین: کنترل ComboBox از نوع `DropDownList` بود و تنها `SerialPort.GetPortNames()` را می‌خواند؛ بنابراین ورودی دستی نداشت و برخی پورت‌هایی که در رجیستری/PnP ثبت شده بودند ممکن بود جا بمانند.
- ComboBox اکنون از نوع editable `DropDown` با تکمیل خودکار فهرست است؛ کاربر می‌تواند COM دیده‌شده را انتخاب کند یا نام آن را وارد کند.
- منابع فهرست‌سازی: `.NET SerialPort.GetPortNames()`، رجیستری `HKLM\HARDWARE\DEVICEMAP\SERIALCOMM`، WMI کلاس `Win32_SerialPort` و نام COM دستگاه‌های `Win32_PnPEntity`.
- نام COM دستی فقط وقتی برای نصب پذیرفته می‌شود که Windows از یکی از منابع فوق آن را گزارش کند؛ نام دلخواه/غیرموجود پذیرفته نمی‌شود.
- UI acceptance test اکنون به صفحهٔ Device & Port می‌رود و visible/enabled بودن گروه، ComboBox، Auto-detect، حالت editable، و پذیرش متن ورودی COM را بررسی می‌کند؛ همچنین COM1/COM9/COM14/COM27 synthetic normalize و LPT1 reject می‌شود.
- هیچ‌یک از این مراحل COM را باز نمی‌کند یا دادهٔ سریال/فرمان حرکتی نمی‌فرستد.

### آزمون ارتقای دقیق از همان DLL گزارش‌شده
- Workflow اکنون artifact قبلی `15951964455` از run `47566404646` را جداگانه دانلود می‌کند؛ Build script هش آن را قبل از شروع آزمون دقیقاً با هش گزارش‌شدهٔ کاربر تطبیق می‌دهد.
- Windows CI ابتدا همان بستهٔ قبلی V1.3.1.1 را stage و با همان مدل درایور ثبت می‌کند؛ سپس وابستگی `HOSACOUI-V131.dll` نصب‌شده را از `Get-PrinterDriver.DependentFiles` resolve کرده و الزام می‌کند hash آن دقیقاً `983D...` باشد.
- سپس همان queue و DriverName موجود را با hotfix 1.3.1.2 به‌روزرسانی می‌کند؛ hash DLL build-unique جدید بررسی و حفظ/عدم‌تغییر فایل قدیمی ثابت هم assert می‌شود.
- Workflow hotfix دقیق: run `47622249158`؛ در زمان ثبت این checkpoint در حال اجرا بود. نتیجهٔ Build، ارتقا، UI و artifactهای جدید هنوز **NOT YET VERIFIED** است؛ PASS فرض نشود.
- فایل/Artifact جدید تا پایان موفق این run آمادهٔ تحویل اعلام نشود.

### وضعیت باقیمانده
- UI/COM و نصب فقط روی Windows runner در حال آزمون هستند؛ نصب روی PC کاربر هنوز مجدداً تأیید نشده است.
- تشخیص خودکار فقط Windows queue/PnP/registry metadata می‌خواند؛ ارتباط پروتکلی یا آنلاین بودن خود HC-630 ثابت نمی‌شود.
- هیچ COM واقعی باز نشده، دادهٔ سریال ارسال نشده، فرمان حرکتی و چاپ فیزیکی اجرا نشده‌اند.
- پس از موفقیت CI، گواهی self-signed همچنان WHQL/تجاری نیست و هنگام نصب روی PC کاربر نیازمند بررسی اعتماد گواهی است.


## نتیجهٔ نهایی Hotfix دقیق 1.3.1.2 — 2026-12-06

<badge>Windows CI SUCCESS — exact prior DLL regression reproduced and resolved</badge>

### اجرای قطعی
- Workflow run: `47622249158` — SUCCESS؛ job `145995747881`.
- Commit آغازکنندهٔ workflow: `65decc3b7f000d3d82905b56a6a6a1351b085acc`.
- Artifact قبلی واقعی و دقیق: `15951964455` از run `47566404646`; دانلود آن در همین run با SHA-256 آرشیو `a46045c5f2484e16f47377aa1071b8a4826f6e855123d698f54bb9a573ed86d3` تأیید شد.
- CI هش فایل قدیمی را پیش از نصب و پس از ثبت Driver قبلی در Spooler بررسی کرد؛ هر دو دقیقاً `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F` بود، همان هش گزارش‌شده در PC کاربر.
- INF نسخهٔ قبلی `DriverVer=12/05/2026,1.3.1.1` و نام ثابت `HOSACOUI-V131.dll` داشت؛ همان صف و همان مدل driver ابتدا با این نسخهٔ قبلی ثبت شد.
- پس از ارتقای همان صف به `DriverVer=12/06/2026,1.3.1.2`, Windows Driver API مسیر fallback هم تحت آزمون قرار گرفت و `Get-PrinterDriver.DependentFiles` فایل جدید `HOSACOUI-V131-778709F2A5DA0926.dll` را گزارش کرد.
- SHA-256 فایل جدید روی دیسک بسته و فایل نصب‌شده دقیقاً برابر بود: `778709F2A5DA0926E302E4A5238977DE1945916002B723ED833821A42DB43591`.
- اسکریپت بعد از ارتقا دوباره hash فایل قدیمی ثابت را خواند و assert کرد که همچنان بدون تغییر باقی مانده؛ اجرای موفق run یعنی این شرط هم PASS شده است. فایل قدیمی دیگر dependency فعال نسخهٔ 1.3.1.2 نیست.
- دو مسیر نصب normal و forced `ERROR_INVALID_NAME` با موفقیت صف موجود را به‌روزرسانی کردند؛ log هر دو حالت می‌گوید صف موجود reuse شده و نام صف، پورت و تنظیماتش حفظ شده‌اند.
- تمام چهار صفحهٔ native Printer Properties/Printing Preferences در Windows ظاهر شدند. Native GDI vector به HP-GL/HC-630 PDL با payload برابر 152 bytes و XPS PathGeometry با payload برابر 1416 bytes PASS شدند.

### نتیجهٔ COM selector
- برنامه پس از Publish با `--verify-installer-ui` با ExitCode صفر اجرا شد؛ در صورت شکست هر assertion، workflow به خطا می‌رفت.
- assertionها: نام COM1/COM9/COM27 معتبر و LPT1 نامعتبر؛ normalization برچسب USB Serial (COM14)؛ نمایش تمام COMهای واقعی گزارش‌شده توسط Windows؛ معتبر بودن هرکدام؛ حضور و فعال‌بودن کنترل در صفحهٔ Device & Port؛ editable بودن ComboBox و امکان تایپ متن COM؛ حضور/فعال بودن Auto-detect.
- screenshot واقعی برنامه در دو زبان نشان می‌دهد فیلد `Serial COM port (select or type)`، دکمهٔ `Refresh ports` و `Auto-detect` در صفحهٔ Device & Port قابل‌مشاهده‌اند.
- Windows runner این CI سخت‌افزار COM فیزیکی نداشت؛ بنابراین خالی‌بودن فهرست در screenshot به معنای غیرفعال بودن کنترل نیست. کنترل editable است و منابع Windows شامل SerialPort، registry SERIALCOMM و WMI/PnP هستند؛ انتخاب/نصب واقعی COM متصل به دستگاه باید در PC کاربر انجام شود.
- هیچ COM باز یا نوشته نشد و هیچ فرمان حرکتی ارسال نشد.

### بستهٔ تحویل و hashهای مستقل
- Clean installer Artifact: `HOSACO-HC630-V1.3.1-Clean-Installer`, ID `15975534506`, size `68,298,459` bytes, artifact SHA-256 `c41c6389b1e0002ad5d6dfb80eecfe42a9e28b07d74e32c248300bf1faf7040f`.
- CI evidence Artifact: `HOSACO-HC630-V1.3.1-CI-Evidence`, ID `15975963338`, size `777,987` bytes, SHA-256 `4e2671d6af6175f8d2ad413476ca4906cbea56a17160840f28241edae35ca117`.
- فایل مشتری پس از استخراج مستقل از Artifact: `HOSACO-HC630-V1.3.1.2-Windows-x64.zip`, size `68,500,461` bytes, SHA-256 `c7fd5080b6427497cde0bfb077f1d8789ab7dd457acb888bce496e54eb4237bb`.
- Customer ZIP با `ZipFile.testzip()` سالم بود و دقیقاً 9 فایل داشت: Setup.exe و 8 فایل DriverPackage. هیچ `HOSACOUI-V131.dll` ثابت و هیچ `HOSACOUI.dll` قدیمی در بستهٔ تازه وجود ندارد.
- Setup: `HOSACO-HC630-V1.3.1-Setup.exe`, size `162,895,654` bytes, SHA-256 `0db3b82141deb9e55fa16aae5df7f9e5c1f136f89c57c56aaba66dfb12e97bb9`; PE32+ x64 machine `0x8664`.
- INF در بسته دقیقاً `DriverVer=12/06/2026,1.3.1.2` دارد و INF و OEM INI هر دو به `HOSACOUI-V131-778709F2A5DA0926.dll` ارجاع می‌دهند.
- فایل UI داخل بسته: SHA-256 `778709F2A5DA0926E302E4A5238977DE1945916002B723ED833821A42DB43591`.
- گواهی این build: Subject/Issuer `CN=HOSACO HC-630 V1.3.1 CI Test Signing`; SHA-1 thumbprint `2AEA9B9C73B90CBEBCD9CBFF27900B4BB595D812`; اعتبار `2026-12-06 07:10:27 UTC` تا `2027-12-06 07:20:26 UTC`. گواهی self-signed، غیر WHQL و فاقد امضای تجاری مورد اعتماد Microsoft است.

### محدودیت نهایی
- این نسخه از نظر build، شناسایی دقیق DLL قدیمی، ارتقای صف موجود، UI و runtime package verification در Windows CI تأیید شده است.
- نصب نهایی روی رایانهٔ کاربر، enumeration واقعی USB-Serial/COM روی همان PC، ارتباط HC-630، چاپ FreeHand/HyCAD و چاپ فیزیکی هنوز تأیید نشده‌اند. Auto-detect فقط queue/PnP/registry metadata می‌خواند و آنلاین بودن خود پلاتر را ثابت نمی‌کند.
- هنگام نصب روی PC کاربر، گواهی جدید self-signed باید با آگاهی از thumbprint بررسی/اعتماد شود؛ تأیید CI جایگزین trust کاربر در Windows نیست.
- لینک و فایل مشتری در نوبت 2026-12-06: `/mnt/data/HOSACO-HC630-V1.3.1.2-Windows-x64.zip`. SHA-256 فوق پس از استخراج مستقل در container تأیید شد.

## اصلاح تکمیلی انتخاب پورت‌های COM پس از بازخورد نصب واقعی — 2026-12-06

### دو علت مشخص‌شده
1. **DLL قدیمی در Windows Spooler:** خطای کاربر با hash دقیق `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F` بازتولید شد و مشخص شد همان DLL نسخهٔ 1.3.1.1 با basename ثابت `HOSACOUI-V131.dll` است. Spooler در ارتقای same-basename فایل قدیمی را نگه می‌داشت.
2. **COM selector خالی/قفل‌شده:** نسخهٔ قبلی فقط COMهایی را فهرست می‌کرد که APIهای enumeration ویندوز همان لحظه گزارش می‌کردند؛ `IsValidPort` هم ورود دستی را به همین enumeration محدود می‌کرد. در نتیجه تایپ COM9 هم در صورت عدم گزارش PnP/SerialPort رد می‌شد. UI test قبلی editable بودن کنترل را assert می‌کرد، ولی مستقل از آن پذیرش COM دستیِ غایب از enumeration را اثبات نمی‌کرد.

### اصلاح سورس در حال اعتبارسنجی
- `tools/HOSACO-ControlCenter/MainForm.cs`: فهرست انتخابی اکنون COM1 تا COM256 را به‌صورت پیش‌فرض دارد؛ COMهای واقعی گزارش‌شده توسط Windows، حتی بالاتر از COM256، نیز افزوده می‌شوند.
- هر نام مثبت `COM<number>` از نظر انتخاب معتبر است؛ اعتبار انتخاب از شناسایی فعلی PnP/SerialPort جدا شده است.
- Auto-detect فقط از `GetAvailableComPorts()` واقعی، metadata صف HOSACO و metadata مبدل USB-Serial استفاده می‌کند؛ گزینه‌های synthetic COM1..256 هرگز باعث انتخاب خودکار نمی‌شوند.
- اگر صف HOSACO از قبل COMی مانند COM9 را ثبت کرده اما enumeration لحظه‌ای آن را نمی‌بیند، همان assignment در UI حفظ می‌شود و پیام هشدار می‌دهد Windows فعلاً آن را enumerate نمی‌کند.
- برچسب UI صریحاً امکان انتخاب COM1–COM256 یا ورود دستی را نمایش می‌دهد.
- آزمون `--verify-installer-ui` اکنون وجود تک‌تک گزینه‌های COM1 تا COM256 در selector و پذیرش COM999 بدون PnP/سخت‌افزار را بررسی می‌کند؛ COM0 و LPT1 رد می‌شوند.
- `tools/HOSACO-ControlCenter/Build-V131-CI.ps1`: INF DriverVer به `12/06/2026,1.3.1.3` افزایش یافت تا Windows نسخهٔ جدید را به‌عنوان ارتقا ببیند.
- `tools/HOSACO-ControlCenter/README.md`: سیاست selectable range و تفاوت انتخاب دستی با تشخیص فیزیکی مستند شد.
- Commitهای این سری: MainForm `65785ba7e268b58aa9eaa5e8d2a343971e8a9bc9`; Build script `7e183686cf92c76d998ba53849d9e0ca860d48be`; README `c3583834e5b8f448c392bf4b7a6728ebdb3f7a05`.
- Workflow نهایی: commit assertion کامل `761d25661245bd8763d3adb6e748e3618ab85261`; run `47623157293` (#48). Run قبلی `47623097153` (#47) هنگام WDK restore با cancel-in-progress لغو شد. وضعیت run #48 در زمان ثبت: **PENDING / NOT YET VERIFIED**. هنوز هیچ artifact نسخهٔ 1.3.1.3 قابل تحویل نیست و PASS فرض نشود.

### قاعدهٔ ایمنی/تشخیص
- انتخاب یا تخصیص COM شماره‌ای، شناسایی وجود سخت‌افزار نیست. Auto-detect تنها از Windows metadata استفاده می‌کند.
- هیچ COM در زمان نصب/Auto-detect باز یا نوشته نمی‌شود؛ هیچ فرمانی برای حرکت پلاتر ارسال نمی‌شود. چاپ واقعی فقط پس از اطمینان کاربر از پورت متصل و با آزمون کنترل‌شده انجام می‌شود.
### تکمیل آخرین اصلاح Auto-detect — 2026-12-06
- پس از انتخاب نامزد یکتا (queue assignment، تنها COM واقعی یا یک USB-serial adapter)، کد حالا انتخاب را صریحاً روی ComboBox اعمال می‌کند؛ دیگر صرفاً متن موفقیت نشان نمی‌دهد و در فیلد انتخاب را جا نمی‌اندازد.
- آزمون assertion کامل COM1..COM256 و پذیرش COM999 مستقل از PnP در commit `761d25661245bd8763d3adb6e748e3618ab85261` افزوده شد.
- آخرین تغییر Auto-detect: commit `54b8d980043ae8ebec1a93e85fb23fd68d064fad`.
- Run #48 (`47623157293`) به‌دلیل push تغییر بعدی، طبق cancel-in-progress لغو می‌شود؛ برای commit نهایی Auto-detect در انتظار ثبت run تازه هستیم. هیچ artifact V1.3.1.3 نباید پیش از SUCCESS آن تحویل شود.
### شفاف‌سازی پیام نصب و آخرین سورس نهایی — 2026-12-06
- commit نهایی MainForm برای پیام عدم enumeration و پذیرش صریح COM دستی: `f5c5c014ae49fc67ad4e932b918ec78cfbd461ba`.
- اگر COM انتخاب‌شده در enumeration ویندوز وجود نداشته باشد، پیام تأیید نصب اکنون هشدار می‌دهد که فقط نام پورت به صف تخصیص می‌یابد و ارتباط واقعی تا زمان اتصال/شناسایی آداپتور برقرار نیست.
- پیام خطای validation نیز دیگر به‌اشتباه COM معتبر ولی enumerate‌نشده را «unavailable» نمی‌نامد.
- اجرای CI #49 (`47623217193`) مربوط به commit قبلی است و باید با push نهایی جایگزین شود؛ خروجی #49 هنوز در build مرحلهٔ بعدی نرسیده و لغو آن با شروع اجرای جدید مورد انتظار است. Run جدید بر commit `f5c5c014ae49fc67ad4e932b918ec78cfbd461ba` را بررسی کن؛ هیچ artifact نسخهٔ 1.3.1.3 تا PASS کامل run نهایی معتبر نیست.
- Workflow نهایی روی commit `f5c5c014ae49fc67ad4e932b918ec78cfbd461ba`: run `47623319041` (#50)، job `145999107806`؛ در حال اجرای WDK/SDK restore. Run #49 (`47623217193`) لغو شد. نتیجه و artifact هنوز **NOT YET VERIFIED** است.

## نتیجهٔ نهایی Windows CI و بستهٔ HC-630 V1.3.1.3 — 2026-12-06

### اجرای تأییدشده
- Windows workflow run #50: `47623319041` — **SUCCESS**؛ job `145999107806` و تمام 9 مرحلهٔ اصلی موفق شدند.
- CI commit: `f5c5c014ae49fc67ad4e932b918ec78cfbd461ba`.
- فایل MainForm در این commit شامل assertion کامل همهٔ گزینه‌های COM1..COM256 و آزمون ورود دستی COM999 مستقل از PnP بود. Build script آرگومان `--verify-installer-ui` را اجرا می‌کند و هر ExitCode غیرصفر را به شکست pipeline تبدیل می‌کند؛ موفقیت کامل run یعنی assertionهای UI نیز ExitCode صفر داده‌اند.
- بررسی سورس همان commit: `standardComChoicesPresent` تمام 256 نام را در ComboBox بررسی می‌کند؛ `manualComEntryValid` تایپ و اعتبار COM999 را در غیاب PnP می‌سنجد و COM0/LPT1 را رد می‌کند. `RefreshPorts` COM1..COM256 را همیشه درج می‌کند و پورت‌های واقعی Windows را نیز اضافه می‌کند. Auto-detect فقط از `GetAvailableComPorts()` واقعی استفاده می‌کند.

### بازتولید و حل stale DLL دقیق کاربر
- CI بستهٔ قبلی واقعی V1.3.1.1 را ابتدا نصب کرد و DLL با نام ثابت `HOSACOUI-V131.dll` را در `C:\Windows\system32\spool\DRIVERS\x64\3` با همان hash کاربر یافت: `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F`.
- نسخهٔ جدید DLL با نام محتوامحور `HOSACOUI-V131-1DBAD906064B9A64.dll` ثبت شد.
- SHA-256 DLL داخل ZIP و فایل فعال بعد از ارتقای صف هر دو دقیقاً برابر هستند: `1DBAD906064B9A647E8C4DCA8F7A16CB5D1BC242C8B2A8E972F564A34E1F9069`.
- log upgrade نشان داد همان صف موجود reuse شد و نام صف، port و queue settings حفظ شدند. هر دو مسیر نصب عادی و fallback اجباری `ERROR_INVALID_NAME` موفق شدند و hash verification فایل‌های نصب‌شده PASS شد.

### تأیید رابط و بسته
- Screenshot واقعی برنامه از صفحهٔ Device & Port در دو زبان داخل CI evidence ثبت شد. کنترل ComboBox، برچسب COM1–COM256، Refresh ports، Auto-detect و ورود دستی قابل مشاهده است. آرشیو screenshot شامل 12 تصویر (6 صفحه × 2 زبان) است.
- آزمون Windows Printer Properties تمام چهار صفحهٔ native HOSACO را باز و ثبت کرد؛ GDI native vector به PDL برابر 152 bytes و XPS PathGeometry به PDL برابر 1416 bytes تبدیل شدند. این‌ها Local File Port capture هستند و چاپ فیزیکی نیستند.
- Clean installer artifact ID `15975899075`, GitHub artifact SHA-256 `362587a808191610100abeee2a8fec8bbe6417016b034afbe3aab6cefe99d6ae`.
- CI evidence artifact ID `15976541816`, SHA-256 `f6946e66f838a60cf0bb35754c431e65e034dc8c5dde26a203f47bdda70c8088`.
- آرشیو واقعی مشتری استخراج و مستقل بررسی شد؛ ZIP سالم است و دقیقاً 9 فایل دارد: Setup.exe و 8 فایل DriverPackage. SHA-256 ZIP مشتری `cd0267aa80573825f13138a2fb2610e9fbae7ab985f589827a0a8fb58a6c815a`.
- SHA-256 Setup.exe `42b0117f22561a8575f1687fe6edee0bc8f4e7432d3bc0afc3f4d19e4c9519c7`; PE32+ x64. INF نسخهٔ `DriverVer=12/06/2026,1.3.1.3` دارد. SHA-256 DLL نسخهٔ جدید در بالا ثبت شد.
- Customer ZIP محلی: `/mnt/data/HOSACO-HC630-V1.3.1.3-Windows-x64.zip`.

### محدودیت‌ها
- COM1..COM256 و manual COM999 در آزمون UI بررسی شدند؛ این آزمون‌ها تعیین می‌کنند انتخاب در UI آزاد است، نه اینکه هر پورت سخت‌افزاری وجود دارد. Windows runner دستگاه HC-630 فیزیکی نداشت و نصب/ارتباط روی PC کاربر، شناسایی فیزیکی USB-serial، چاپ FreeHand/HyCAD و چاپ فیزیکی هنوز تأیید نشده‌اند.
- Auto-detect metadata-only است؛ هیچ COM در CI باز یا نوشته نشد و هیچ فرمان حرکتی ارسال نشد. انتخاب دستیِ یک COM که Windows enumerate نکرده، در مرحلهٔ تأیید نصب با هشدار عدم شناسایی همراه است.
- گواهی بسته self-signed است و WHQL/Microsoft-trusted commercial signing نیست؛ Windows ممکن است هشدار trust نشان دهد. نصب روی PC کاربر باید با آگاهی از این موضوع انجام شود.
- از این پس آزمون‌های #50 مبنای نسخهٔ 1.3.1.3 هستند و بی‌دلیل تکرار نشوند؛ هر آزمون آتی روی PC کاربر/پلاتر واقعی جدا از CI ثبت شود.

## اصلاح رابط و پروفایل‌های کاغذ نام‌دار — نسخهٔ هدف 1.3.1.4 — 2026-12-06

### درخواست‌های جدید کاربر
- صفحه/منوی تنظیمات در پنجره‌های کوچک و اندازه‌های مختلف ریسپانسیو باشد.
- اندازه‌های کاغذ سفارشی با نام مشخص ذخیره شوند و در استفاده‌های بعدی قابل انتخاب باشند.
- جایگاه و ترتیب عرض و طول در همهٔ زبان‌ها یکسان، بدون جابه‌جایی ناشی از RTL باشد.

### علت ریشه‌ای
- داشبورد قبلی حداقل اندازهٔ 1080×760 داشت و Sidebar اصلی 232px ثابت بود؛ در عرض‌های کوچک فضای کار مفید باقی نمی‌ماند.
- دکمهٔ Save Media Profile فقط مقادیر پیش‌فرض عمومی را در settings.ini نگه می‌داشت. هیچ مجموعه پروفایل رسانه‌ای نام‌دار برای بازیابی از Control Center یا Paper/Quality وجود نداشت.
- ورودی‌های عرض و طول کنار هم قرار گرفته بودند؛ در چیدمان RTL ترتیب دیداری می‌توانست برای کاربر مبهم/متفاوت شود.

### تغییرهای سورس آماده‌شده برای CI
- Control Center حداقل اندازهٔ پنجره را به 760×620 کاهش می‌دهد؛ Sidebar زیر عرض 1120 به نوار شماره‌دار 64px تبدیل می‌شود؛ محتوای صفحه، پنل‌ها، برچسب‌ها و کنترل‌ها با تغییر اندازه reflow/resize می‌شوند.
- چهار screenshot فشردهٔ واقعی در 820×640 به 12 screenshot قبلی افزوده شده‌اند؛ مجموع مورد انتظار 16 تصویر انگلیسی/فارسی است.
- در Material & Size، پروفایل‌های کاغذ نام‌دار تا سقف 32 مورد ذخیره/بازخوانی/حذف می‌شوند.
- Native OEM Custom Media Size نیز resizable شده است (حداقل track size برابر 570×620px) و همان registry store و باینری مشترک را به‌کار می‌برد.
- قرارداد داده در هر دو رابط یکسان است: دو DWORD میلی‌متری در REG_BINARY هشت‌بایتی؛ مقدار اول عرض X (30..630mm) و مقدار دوم طول تغذیه Y (30..4980mm). محل ذخیره: HKCU\\Software\\HOSACO\\HC-630\\MediaPresets. سقف 32 پروفایل؛ نام 1..48 نویسه.
- در دو UI، ردیف اول همیشه Media Width X و ردیف دوم Feed Length Y است. این جداسازی عمودی مستقل از LTR/RTL است.
- آزمون نامتقارن 123×4567mm در هر دو مسیر managed و native به‌کار رفته تا جابه‌جایی محورها مشخص شود.
- آرگومان --verify-installer-ui اکنون compact layout 820×640، دیدپذیری کنترل‌های پروفایل، ترتیب محور در هر دو زبان و registry round-trip را assert می‌کند.
- Verify-PrinterProperties.ps1 پنجرهٔ واقعی Custom Media Size را از Paper/Quality باز می‌کند و preset controls، Save/Delete، ترتیب X/Y و قابلیت Resize را با UI Automation بررسی و screenshot می‌گیرد.
- Windows workflow INF DriverVer را به 1.3.1.4 افزایش می‌دهد و پیش از بسته‌بندی دقیقاً 16 screenshot معتبر لازم دارد.

### فایل‌ها و blobهای آماده‌شده
- tools/HOSACO-ControlCenter/MainForm.cs: 95250375d4ff0d23cc6ef4d5a6342b922d5245a2
- driver-core/windows-ui/HOSACOUI.cpp: e95dac36288f15951dca83a5e0c274dd0d10f980
- driver-core/windows-ui/HOSACOUI.rc: 2adc9f9a9e64f5a551250bdf8b26825ce396dee3
- driver-core/windows-ui/resource.h: 891b175cbc267b57e000ab768bcff36fb5256b9a
- tools/HOSACO-ControlCenter/Verify-PrinterProperties.ps1: 55bc69686be36edad54797148caa0eca7ff529ee
- tools/HOSACO-ControlCenter/Build-V131-CI.ps1: 7f7635116578e10b64e906512358522720cec6a6
- .github/workflows/build-controlcenter-v131.yml: 999c2ccb560e0bac980da01ff203d321ac37d207
- نسخهٔ هدف release archive: HOSACO-HC630-V1.3.1.4-Windows-x64.zip

### وضعیت
- تغییرهای سورس و CI در commit `24bd903c1a349033480cf8ea5fb1d4fb8fd2854f` روی branch `hc630-standalone-driver-v1` ثبت شده‌اند.
- Windows workflow run `47630575909` روی commit `24bd903c1a349033480cf8ea5fb1d4fb8fd2854f` کامپایل native OEM DLL و WinForms را با موفقیت انجام داد و upgrade/hash test را گذراند؛ اما جست‌وجوی نخست UIA فقط پنجره‌های مستقیم دسکتاپ را می‌دید و پنجرهٔ Custom Media Size را کشف نمی‌کرد. این run **FAIL** شد؛ artifact مشتری منتشر نشد.
- Windows workflow run `47631251040` روی commit `fb29b33641d2687f5004d9c30d01c46b2d200f7b` پنجرهٔ Custom Media Size را در hierarchy فرزند پیدا کرد و وجود preset UI، ذخیره/حذف، ترتیب Width X قبل از Feed Length Y و بازشدن واقعی DialogBox را تأیید کرد؛ اما UI Automation مقدار `WindowPattern.CanResize=False` داد. این run نیز **FAIL** شد. Evidence artifact: `15980385164`؛ اسکرین‌شات واقعی Paper/Quality نشان داد دکمهٔ Custom Size با preview هم‌پوشانی داشت و بخشی از آن پنهان بود.
- در run `47631743435` / #53، native DLL و WinForms build موفق شدند، upgrade/hash test موفق بود، هر 16 screenshot dashboard تولید شد و پنجرهٔ Custom Media Size باز و screenshot شد. UIA همچنان `CanResize=False` می‌دهد، اما native HWND style `WS_THICKFRAME=True` شد. Screenshot واقعی نشان می‌دهد دکمهٔ Custom Size دیگر روی preview نمی‌افتد و خود dialog قاب resize دارد. Run #53 بر اساس تست API قبلی **FAIL** شد؛ مشتری ZIP منتشر نشد.
- در run `47632219735` / #54، `WS_THICKFRAME=True` و `SetWindowPos` موفق بود. `GetWindowRect` نشان داد عرض پنجره واقعاً از 891 به 987px افزایش یافت، ولی ارتفاع از 788px بالاتر نرفت؛ runner محیط نمایش کوتاه‌تری دارد. پنجره دقیقاً به ابعاد اولیه restore شد. آزمون به‌اشتباه افزایش هم‌زمان ارتفاع را هم اجباری کرده و **FAIL** شده بود؛ تصویر `Custom-Media-Size-Resized.png` افزایش واقعی عرض و re-layout را ثبت کرده است.
- اصلاح test بعدی: ارتفاع در حالت اصلی نگه داشته می‌شود و تنها عرض +96px request می‌شود؛ success بر اساس افزایش عرض واقعی و حفظ ارتفاع بررسی، سپس restore exact width/height بررسی می‌شود. علت محدودیت ارتفاع در comment test ثبت شده است. این به تست مستقل از UIA CanResize تبدیل می‌شود.
- تا PASS کامل Windows workflow، artifact مشتری ساخته/تأیید و screenshot واقعی بازبینی نشود، هیچ ادعای آماده‌بودن یا لینک دانلود نسخهٔ جدید صادر نشود.
- آزمون #50 نسخهٔ 1.3.1.3 همچنان مبنای نسخهٔ قبلی باقی می‌ماند. تست‌های قدیمی فقط به‌عنوان regression suite وابسته به تغییر جدید اجرا می‌شوند، نه به‌عنوان ادعای جدید برای چاپ فیزیکی.


## تکمیل آزمون Resize و اصلاح چرخهٔ بستن پنجره‌ها — 2026-12-06

### شواهد واقعی Windows run #55
- Run `47632603032`، commit `4cb34208ccb09b70e4f9023c77fbfa972e424402`؛ build native OEM DLL، WinForms و نصب/ارتقای درایور موفق بودند؛ آزمون property UI در پایان **FAIL** شد، بستهٔ مشتری منتشر نشد.
- این اجرا اولین تأیید مستقل و واقعی Resize است: UIA مقدار CanResize=False برگرداند، ولی HWND style برابر `0x94CD0044` بود و `WS_THICKFRAME=True`. با `SetWindowPos` عرض از **891 به 987px** افزایش یافت، ارتفاع در حد 788px ثابت ماند و Restore دقیق ابعاد اولیه موفق شد. محدودیت ارتفاع دسکتاپ hosted runner علت انتخاب resize افقی بود.
- UIA در همین پنجره وجود فهرست Presets، فیلد نام، دکمه‌های Save preset/Delete، برچسب‌های Width X و Feed Length Y و ترتیب دیداری صحیح آن‌ها را تأیید کرد. screenshotهای واقعی `Custom-Media-Size-Presets.png` و `Custom-Media-Size-Resized.png` نشان می‌دهند فرم در دو عرض مختلف درست reflow می‌شود.
- علت شکست بعدی harness: `Close-PropertyDialog` فقط `WindowPattern.Close` را صدا می‌زد و بررسی نمی‌کرد HWND واقعاً از بین رفته باشد. بنابراین Custom Media Size modal پس از تست باقی ماند و در screenshot بعدیِ موسوم به Print Queue هنوز همان پنجره نمایش داده می‌شد. Finder نیز تنها QueueName را می‌جست و به اشتباه پنجرهٔ Printing Preferences را به‌عنوان queue قبول می‌کرد. این یک PASS کاذب در مرحلهٔ queue و آلودگی آزمون بعدی ایجاد می‌کرد؛ هیچ نتیجه‌ای از run #55 برای queue یا Document Properties معتبر نیست.
- اصلاح جدید در `Verify-PrinterProperties.ps1`:
  - ابتدا دکمهٔ Cancel/Close واقعی modal با BM_CLICK زده می‌شود؛ سپس `IsWindow` تا نابودی HWND بررسی می‌شود؛ در صورت نیاز WindowPattern.Close و WM_CLOSE fallback انجام می‌شود.
  - custom modal و Preferences باید پیش از ادامه واقعاً destroy شده باشند؛ در غیر این صورت pipeline fail-fast می‌کند.
  - queue finder هر دو HWND متعلق به Device Properties و Preferences را exclude می‌کند و عنوان‌های Printing Preferences/Custom Media Size/Printer Properties را برای Print Queue رد می‌کند؛ پس دیگر screenshot modal نمی‌تواند به نام صف چاپ ثبت شود.
  - گزارش پس از کلیک /o نام و HWND همهٔ پنجره‌های قابل مشاهده را برای عیب‌یابی ثبت می‌کند.
- Blob جدید `Verify-PrinterProperties.ps1`: `2b50b198ea516d8b8d162288d5b1fc36234a9728`.
- وضعیت فعلی: این اصلاح تستی در blob ایجاد شده و باید با commit تازه اجرا شود. هنوز **هیچ installer قابل تحویل برای V1.3.1.4 وجود ندارد**. پس از SUCCESS، screenshotهای run نهایی، آزمون واقعی Save/Load/Delete، و سلامت ZIP مشتری قبل از انتشار بررسی شوند.


## پاک‌سازی نهایی Windows UI test harness — 2026-12-06

- بازبینی فایل در branch نشان داد در انتهای `Verify-PrinterProperties.ps1` یک بخش تکراری از Test-PropertySheet و بلوک اجرای دوم وجود داشت و بین دو بخش یک تکهٔ اضافی از close helper باقی مانده بود. فایل به یک نسخهٔ یکتا و پیوسته پاک‌سازی شد.
- بلوک P/Invoke هم اکنون `IsWindow(HWND)` را واقعاً اعلان می‌کند؛ پیش از این، تابع Close-PropertyDialog به آن ارجاع می‌داد ولی اعلان native آن در بلوک Add-Type موجود نبود.
- کنترل صحت فایل قبل از commit: فقط یک `Test-PropertySheet`، یک بلوک `Add-Type -Namespace HOSACO -Name NativeClick`، یک بلوک اجرایی اصلی، یک `Close-PropertyDialog` و یک اعلان `IsWindow` باقی مانده‌اند؛ فایل با finally کامل پایان می‌یابد.
- Blob پاک‌سازی‌شده: `670476970db6702b8d810ee814baa2ffe6d63e7b`.
- commit قبلی `8d5006b70d88b2c4086292314a005999df025feb` شامل کد close-helper بود، اما به دلیل وجود تکرار و اعلان ناقص native هنوز نباید مبنای release شود. commit بعدی نسخهٔ پاک‌سازی‌شده را اجرا می‌کند.


## اصلاح ParserError تابع بستن پنجره — 2026-12-06

- اجرای Windows run #57 (`47634149095`) با build موفق و upgrade/hash PASS به PowerShell ParserError در `Verify-PrinterProperties.ps1` خط 216 رسید؛ خطا ناشی از قطع شدن تابع `Close-PropertyDialog` در یک commit قبلی بود که عبارت Regex دکمهٔ Cancel را ناقص گذاشته بود.
- تابع `Close-PropertyDialog` اکنون به‌طور کامل از نو نوشته شد: دکمهٔ Cancel/Close واقعی را می‌زند، نابودی HWND را با `IsWindow` بررسی می‌کند، سپس به ترتیب WindowPattern.Close و WM_CLOSE را به‌عنوان fallback اجرا می‌کند. هیچ ScriptBlock داخلی یا الگوی چندخطی پارامتر برای این polling استفاده نشده است.
- کنترل ساختار سورس بعد از اصلاح: فقط یک Test-PropertySheet، یک Close-PropertyDialog، یک Add-Type UIAutomation، یک Add-Type NativeClick و یک IsWindow P/Invoke وجود دارد؛ الگوی Regex اکنون کامل است؛ پایان فایل شامل finally کامل است.
- Blob تازهٔ Verify-PrinterProperties.ps1: `23bbfe64f541c37777a62c913f2c25fdde5ebcd3`.
- Run #57 **FAIL** شد و بستهٔ مشتری منتشر نشد؛ علت فقط parser error آزمون PowerShell پس از موفقیت native compile و upgrade/hash verification بود. پس از commit این تابع کامل، اجرای بعدی باید parser/runtime UI را از نو بررسی کند.


## پیش‌بررسی نحوی PowerShell در pipeline — 2026-12-06

- Windows run #57 (`47634149095`) پس از موفقیت native compile و upgrade/hash، به ParserError در Verify-PrinterProperties.ps1 رسید. علت مشخص: تابع Close-PropertyDialog در نسخهٔ قبلی هنگام پاک‌سازی فایل، وسط الگوی Cancel ناقص مانده بود.
- تابع بستن پنجره در blob `23bbfe64f541c37777a62c913f2c25fdde5ebcd3` به‌طور کامل بازنویسی شد؛ یکپارچگی ساختاری فایل دوباره بررسی شد (یک Test-PropertySheet، یک main try، یک NativeClick Add-Type، یک Close helper و یک IsWindow P/Invoke).
- تغییر تازهٔ Build script قبل از build درایور، خود PowerShell Parser را روی Verify-PrinterProperties.ps1 اجرا می‌کند و هر خطا را با محل دقیق گزارش می‌دهد؛ بنابراین ParserErrorهای بعدی زود و بدون نصب/ارتقای بیهوده متوقف می‌شوند.
- نتیجهٔ این نسخهٔ اصلاحی هنوز pending است؛ تا parse PASS و سپس UI runtime PASS، بستهٔ مشتری منتشر نشود.


## Windows run #59 — آزمون‌های درایور و native UI موفق، شمارندهٔ screenshot اصلاح لازم داشت — 2026-12-06

- Run `47634640113` / #59 روی commit `75acef1e5278f607caa5143639b9e65b77bc157d`. پیش‌بررسی PowerShell Parser عبور کرد؛ native OEM UI و WinForms build شدند؛ بستهٔ قدیمی با hash دقیق DLL گزارش‌شده نصب شد و ارتقای صف موجود با DLL نسخه‌دار hash-verified موفق بود.
- تست Windows Printer Properties پس از اصلاح teardown اکنون **PASS** شد: پنجره‌های Device، Printing Preferences، Custom Media Size و Print Queue باز و بسته شدند؛ modal Custom Media Size واقعاً بسته شد؛ پنجره‌های stale اشتباه به‌عنوان queue استفاده نشدند. Trace واقعی OEMUI ثبت کرد DialogBoxParam وارد WM_INITDIALOG شد و پس از بسته‌شدن برگشت.
- آزمون‌های خروجی: native Win32 GDI vector به PDL برابر 152 bytes؛ XPS PathGeometry به PDL برابر 1416 bytes. این‌ها Local File Port capture هستند و چاپ فیزیکی نیستند.
- شکست run #59 فقط در capture تصاویر Control Center رخ داد. علت قطعی از سورس مشخص شد: پس از اضافه‌شدن 4 compact screenshot، MainForm هنوز برای ExitCode تعداد قدیمی 12 را می‌خواست؛ Build pipeline انتظار 16 داشت. بنابراین با 16 تصویر موفق هم برنامه به اشتباه ExitCode=1 برمی‌گرداند.
- اصلاح تازهٔ MainForm شمارنده را از 12 به 16 تغییر می‌دهد و متن گزارش را روشن می‌کند: 12 تصویر استاندارد + 4 تصویر فشرده. Blob: `9362acdff14d51730e2529ec9ba41b8b5a1dfec5`.
- Evidence artifact run #59: `15981501882`. اسناد واقعی native UI/printing test و OEM trace در آن قرار دارد؛ screenshotهای Control Center تولید نشدند چون مرحلهٔ capture به‌اشتباه ExitCode=1 داد. Customer installer هنوز منتشر نشده است.
- اجرای بعدی باید همان آزمون‌ها را با این شمارندهٔ اصلاح‌شده اجرا کند؛ تا PASS و بررسی ZIP نهایی، نسخهٔ 1.3.1.4 آمادهٔ تحویل محسوب نمی‌شود.


## تأیید نهایی Windows CI و بستهٔ مشتری V1.3.1.4 — 2026-12-06

### اجرای موفق
- Windows workflow run `47635060567` / #60 — **SUCCESS**، commit `e39d4dd8f65f67f227cbcd83100da48cc4b7c538`.
- Preflight واقعی PowerShell Parser، کامپایل native OEM DLL، کامپایل WinForms، تست ارتقای پکیج قبلی، تست native Printer Properties، GDI/XPS smoke، screenshot capture و packaging/upload همگی موفق شدند.

### UI و ذخیرهٔ کاغذ
- 16 PNG واقعی در `HOSACO-ControlCenter-Screenshots.zip`: شش صفحه × دو زبان (12 تصویر) به‌علاوه Overview و Material & Size فشرده در 820×640 برای دو زبان (4 تصویر).
- UIA پنجرهٔ واقعی Custom Media Size را از طریق Paper/Quality باز کرد و Saved paper presets، Preset name، Save preset، Delete، Width X و Feed Length Y را مشاهده کرد؛ ترتیب محور صحیح بود.
- Resize روی HWND واقعی: `WS_THICKFRAME=True`; عرض 891→987px و Restore به اندازهٔ اولیه موفق. `CanResize` از UIA به‌تنهایی معیار نبود.
- Custom Media Size وارد WM_INITDIALOG شد و با نابودی HWND بسته شد؛ سپس پنجرهٔ Printing Preferences و queue جداگانه باز/بسته شدند. سه تب Document Properties نیز مشاهده شدند.
- دو UI از Registry مشترک HKCU\\Software\\HOSACO\\HC-630\\MediaPresets و ذخیرهٔ دو DWORD به ترتیب width X سپس feed length Y استفاده می‌کنند. ذخیره/خواندن registry نامتقارن 123×4567mm در تست managed و native پاس شد.

### ارتقای درایور و خروجی
- CI بستهٔ V1.3.1.1 را نصب کرد و همان DLL قدیمی گزارش‌شده را با hash دقیق `983D4DC6B2AE66DBB3B83FD1508E2B4A33B3FFE54AA62E0A612D4600F6B8E82F` یافت.
- DLL build-specific پس از ارتقا: `HOSACOUI-V131-CADA236691849254.dll`, SHA-256 `CADA236691849254C212E93151A3AEA5B039D49BA74D5A0F103FF81643346A07`. Queue موجود، port و settings حفظ شدند؛ مسیر عادی و fallback اجباری ERROR_INVALID_NAME هر دو PASS.
- Printer Properties runtime report: **PASS**؛ تمام چهار صفحهٔ HOSACO (Device + سه صفحهٔ Document) باز و ثبت شدند.
- Native GDI vector به PDL برابر 152 bytes؛ XPS PathGeometry به PDL برابر 1416 bytes تبدیل شد. هر دو Local File Port capture هستند.

### بستهٔ مشتری و hashها
- Customer archive: `HOSACO-HC630-V1.3.1.4-Windows-x64.zip`, 68,540,567 bytes, SHA-256 `f4c1f3dc18f811b1b756ec74d2948ab3c8e61d3ca8904e192a1fd61e72b5e9ea`؛ ZIP integrity PASS؛ شامل 9 فایل است.
- Setup: `HOSACO-HC630-V1.3.1.4-Setup.exe`, PE32+ x64, 162,928,422 bytes, SHA-256 `243763269c070be3d98a99a3aa806b8f88730c03b87011808b7f6aefe0592c48`.
- INF: `DriverVer=12/06/2026,1.3.1.4`. DLL داخل Customer ZIP با hash فوق مطابقت دارد.
- GitHub artifact installer ID `15981448479`, digest `de237f06d592f9a4b0e08e1510dfcb5f2f5fef0316e8928b190fe4e7d2185723`; evidence ID `15981219498`, digest `3f4ebb373e0123e57e785aace2e5bb78343f3a56a973a92dd8e3d5db53bed14b`.

### محدودیت‌های باقی‌مانده
- گواهی driver self-signed است و WHQL/Microsoft-trusted commercial signing نیست.
- Runner پلاتر فیزیکی HC-630 نداشت؛ هیچ COM باز یا نوشته نشد و فرمان حرکتی به دستگاه ارسال نشد. نصب واقعی و چاپ فیزیکی روی PC کاربر و پذیرش نهایی FreeHand/HyCAD هنوز از طریق این CI تأیید نمی‌شوند.

## اصلاح ثبت کلاس Live Preview — 2026-12-10

### علت شکست Workflow نسخهٔ 1.6.0
- Workflow Control Center run `48556528784` روی commit `10b6caae083525e9cd7bd119b2b1924dbc8ba447` مرحلهٔ Build package / Windows runtime / assembly release را با موفقیت انجام داد؛ اما مرحلهٔ `Verify schematic media preview in installed Printer Properties` شکست خورد و در نتیجه artifact مشتری upload نشد.
- OEM UI trace خطای Win32 `1410 (ERROR_CLASS_ALREADY_EXISTS)` را هنگام ثبت `HOSACO.HC630.PdlPreviewCanvas.v1` ثبت کرد. در سورس قبلی، کلاس با `CS_GLOBALCLASS` ثبت می‌شد و lookup خطای تکرار با `GetClassInfoExW(nullptr,...)` و مقایسهٔ `existing.hInstance` انجام می‌شد.
- کلاس preview فقط متعلق به DLL فعلی است؛ global registration در محیط Spooler و درایورهای versioned می‌تواند ثبت نسخهٔ جاری را با ثبت قبلی هم‌نام در همان process namespace مخلوط کند. طبق قرارداد Win32، کلاس‌های application-local باید با HINSTANCE همان module ثبت/بازیابی شوند؛ خروجی GetClassInfoEx نیز hInstance را برای تأیید مالکیت بازنمی‌گرداند.

### اصلاح سورس در این commit
- `PdlPreviewCanvas.cpp`: حذف `CS_GLOBALCLASS` و ثبت کلاس به‌صورت application-local.
- مسیر `ERROR_CLASS_ALREADY_EXISTS` اکنون کلاس را با `GetClassInfoExW(instance,...)` از همان module می‌خواند و callback برابر `CanvasProc` را بررسی می‌کند؛ دیگر به فیلد hInstance برگشتی اتکا نمی‌کند.
- منطق PrintTicket، GDI، COM selector، صف چاپ و فرمان‌های حرکتی تغییر نکرده‌اند.
- بررسی ایستای سورس: دقیقاً یک نقطهٔ ثبت کلاس اصلاح شد؛ هیچ ارجاعی به `CS_GLOBALCLASS` باقی نماند و lookup با HINSTANCE همان DLL انجام می‌شود.

### وضعیت اعتبارسنجی
- این اصلاح هنوز **PENDING CI** است. فقط پس از موفقیت Workflow ویندوز، ثبت کلاس و ایجاد child window در صفحه‌های Paper/Quality و Layout تأیید می‌شوند.
- هیچ COM باز یا نوشته نمی‌شود و هیچ دستور حرکتی/چاپ فیزیکی اجرا نشده است.
- تا تکمیل CI و بررسی ZIP نهایی، نسخهٔ Control Center 1.6.0 برای تحویل نهایی اعلام نمی‌شود.


## اصلاح شرط نامعتبر LastExitCode در Gate پیش‌نمایش — 2026-12-10

### نتیجهٔ اجرای Control Center #160
- Run #160: `48567973129` روی commit `d4cc56435cec01822d553fed949815cd6ca74247`.
- Build 1.6.0، upgrade test، hash verification، آزمون چهار صفحهٔ Printer Properties، آزمون Custom Media Size و تولید خروجی GDI/XPS همه موفق شدند؛ مرحلهٔ ساخت و آزمون اصلی شمارهٔ 7 با SUCCESS تمام شد.
- کد اصلاح ثبت کلاس Preview به‌درستی عمل کرد: OEM trace هیچ `ERROR_CLASS_ALREADY_EXISTS / 1410` تازه‌ای برای کلاس preview ثبت نکرد؛ دو screenshot صفحهٔ Preview تولید شدند و `live-preview-runtime-proof.txt` هر پنج assertion صفحه‌های Paper/Quality و Layout را PASS ثبت کرد.
- علت FAIL نهایی فقط در wrapper مرحلهٔ 8 Workflow بود: پس از فراخوانی یک فایل PowerShell با `& Verify-LivePreviewCanvas.ps1`، شرط نامعتبر `$LASTEXITCODE -ne 0` اجرا می‌شد. `$LASTEXITCODE` کد خروجی اسکریپت PowerShell نیست و پس از موفقیت اسکریپت مقدار قابل اتکایی ندارد؛ به همین دلیل exception با پیام خالی رخ داد و Artifact مشتری upload نشد.
- Evidence artifact: `HOSACO-HC630-ControlCenter-1.6.0-CI-Evidence`, ID `16416537081`, digest `sha256:7eb4900a168d96ed86bdbe37289199842a191a015fc86f07b610304efd9919af`.
- فایل proof داخل همان Evidence صریحاً وجود کلاس native در هر دو صفحه را تأیید کرده است؛ دو screenshot واقعی نیز داخل Evidence هستند.

### اصلاح Workflow
- شرط `$LASTEXITCODE` برای فایل PowerShell حذف می‌شود و به‌جای آن خطای terminating با `try/catch` گزارش می‌شود.
- پس از اجرای اسکریپت، Workflow محتوای proof و وجود/حداقل اندازهٔ هر دو PNG را مستقلاً assert می‌کند؛ بنابراین خطا پنهان یا gate خاموش نمی‌شود.
- هنوز تا اجرای مجدد Workflow و upload موفق `HOSACO-HC630-ControlCenter-1.6.0-Clean-Installer`، بستهٔ 1.6.0 قابل تحویل اعلام نمی‌شود.
- هیچ COM باز/نوشته نمی‌شود و هیچ دستور حرکتی یا چاپ فیزیکی اجرا نشده است.


## تأیید نهایی Control Center 1.6.0 و بستهٔ مشتری — 2026-12-10

### Windows CI و انتشار
- Control Center workflow run #161: `48568972825` — **SUCCESS**, commit `ca672de9ffb4d8fcc4824e8c429d7919f361d2ce`.
- گام‌های build، native plugin، build/publish WinForms، آزمون‌های UI، ارتقای پکیج قبلی، hash verification، آزمون انتخاب پورت صف، تست چهار صفحهٔ Printer Properties، GDI/XPS Local File capture، بررسی پیش‌نمایش بومی و packaging/upload همگی موفق شدند.
- خطای قبلی شرط `$LASTEXITCODE` با اصلاح Workflow برطرف شد. این بار فایل PowerShell preview با try/catch اجرا و پنج assertion مربوط به دو صفحه و class window بررسی شد.
- Driver workflow run #532: `48567973019` — **SUCCESS** روی commit `d4cc56435cec01822d553fed949815cd6ca74247`.
- Installer artifact ID: `16415493647`; GitHub artifact wrapper size 68,409,094 bytes; digest `a923affc90b0a7f039ef87def1999c07f3f140ff9e332e45e53123f2ebd64de2`.
- Post-install screenshot artifact ID: `16415378702`; digest `2ec992deb2bf917c6618b18cef31b4c467124d63b4d18127ee472b351efc2529`.
- CI evidence artifact ID: `16417715700`; digest `9697bf03cec98e2a748e1afd2da334c1a1ccea16df4182ddc8cef9e444e8ec6b`.

### بستهٔ واقعی مشتری و هش‌ها
- Customer ZIP: `HOSACO-HC630-V1.6.0-Windows-x64.zip`؛ بستهٔ 10 فایل دارد و تست `unzip -t` با موفقیت انجام شد.
- SHA-256 Customer ZIP: `641d9fbb93a3f3a2973bb13fc0e370e34f605a22df9581bac8c190e75d8c2e4b`.
- Setup: `HOSACO-HC630-V1.6.0-Setup.exe`؛ فایل PE32+ / x64؛ اندازه 163,006,246 bytes؛ SHA-256 `37ba4077da1d9651cab198cdf5bfffa2294e44dbc58eaa0257bbae8cb2ce59d3`.
- INF: `DriverVer=12/08/2026,1.3.1.7`.
- OEM UI dependency داخل بسته: `HOSACOUI-V131-9B0D5F170C932ADA.dll`; SHA-256 `9B0D5F170C932ADADAAD8C5FEE4206DF4B57ACEAD6C353DBDC8FF1E2EB2875B7`.
- بستهٔ مشتری دقیقاً 8 فایل در DriverPackage و یک Setup EXE و INSTALL-INFO دارد؛ گواهی تست در DriverPackage ارائه شده است.

### اثبات‌های آزمون
- UI report: داشبورد و navigation، حالت compact 820×640، صفحات فارسی و انگلیسی، selector تمام گزینه‌های COM1..COM256، ورود دستی COM999، پذیرش COM2 واقعیِ Runner، wiring کنترل Auto-detect، ترتیب X و Y و preset registry round-trip برابر 123×4567mm همگی PASS.
- Installer smoke: ثبت پکیج امضاشده، حفظ صف موجود و RAW Local File Port، اجرای fallback مربوط به ERROR_INVALID_NAME، hash verification فایل DLL نصب‌شده و حفظ تنظیمات صف PASS.
- Printer Properties runtime: چهار صفحهٔ native HOSACO باز و capture شدند؛ Custom Media Size resize و restore شد؛ Named presets، عرض X و طول Y و Apply/PSN_APPLY مسیر سفارشی PASS.
- Live Preview proof: content-versioned OEM UI loaded، label `SCHEMATIC MEDIA PREVIEW` در Paper/Quality و `MEDIA BOUNDS` در Layout حاضر، و HWND کلاس `HOSACO.HC630.PdlPreviewCanvas.v1` در هر دو صفحه مشاهده شد.
- GDI native و XPS PathGeometry از طریق Local File Port خروجی PDL تولید کردند (152 bytes و 1416 bytes).

### محدودیت‌ها و دستور تست
- این CI از Local File Port استفاده کرد؛ هیچ HC-630 فیزیکی یا COM9 باز/نوشته نشد و هیچ فرمان حرکتی ارسال نشد. خروجی واقعی، اتصال USB-serial روی PC کاربر، سازگاری end-to-end با FreeHand/HyCAD و رفتار مکانیکی هنوز تأیید نشده‌اند.
- Canvas در Printer Properties فقط media-boundary geometry شماتیک را نشان می‌دهد، نه artwork واقعی سند؛ artwork در برنامهٔ CAD باقی می‌ماند.
- گواهی DriverPackage self-signed است، WHQL یا ناشر تجاری مورد اعتماد Microsoft نیست. پیش از trust/import مشخصات گواهی بررسی شود؛ حالت امنیتی Windows را برای نصب خاموش نکن.
- برای آزمون کاربر، ZIP مشتری 1.6.0 را استخراج و Setup را با دسترسی Administrator اجرا کن؛ فقط پس از بررسی گواهی تست ادامه بده. نخست نصب را بدون ارسال job چاپ واقعی بررسی کن؛ چاپ فیزیکی/فرمان به پلاتر فقط با تأیید صریح جداگانه انجام شود.
- هیچ‌یک از این نتایج، PrintTicket `MergeAndValidate` را به‌عنوان PASS اعلام نمی‌کند؛ diagnostics مربوط به API در Driver workflow جداگانه‌اند.



## بررسی واقعی FreeHand PRN و اصلاح مسیر GDI — 2026-12-13

### ورودی واقعی کاربر
- فایل‌های `FreeHand-Job.prn` و `FreeHand-Capture-Session.json` از capture روز 2026-12-13 بررسی شدند. PRN برابر 959 بایت و خروجی HP-GL/2 متنی است؛ XML/XPS خام نیست.
- Session نشان می‌دهد Job از صف اصلی `HOSACO HC-630 (Independent V1.6.2)` با `WinPrint` و `NT EMF 1.008` به صف موقت FreeHand Capture و Local File Port هدایت شده است. صف اصلی و COM8/COM9 از این capture نوشته یا تغییر داده نشدند.
- در PRN مسیر دایره شامل 64 قطعه است و دقیقاً به نقطهٔ آغاز بسته می‌شود؛ ولی در capture قدیمی در یک فرمان `PD` با طول حدود 441 نویسه قرار داشته است. مرز فرمان در این نسخه از درایور به‌اندازهٔ کافی کوتاه نبود و این مورد یک علت محتملِ حذف دایره در کنترلرهای دارای بافر محدود است؛ هنوز چاپ فیزیکی برای اثبات علت انجام نشده است.
- خطوط تکراری گزارش‌شده در PRN، کپی‌های دقیق یک Segment نیستند؛ چند Stroke باریک به‌صورت چندضلعی‌های Fill-only بسته (لبه‌های موازی و capها) آمده‌اند. بنابراین حذف تکرار دقیق Segment به‌تنهایی کافی نبود. فایل خام EMF به‌صورت SPL/SHD در فایل‌های بارگذاری‌شده موجود نبود؛ تشخیص معنای Fill/Stroke بر اساس هندسهٔ PRN و fixture بازتولیدشدهٔ GDI انجام شده است.

### اصلاحات سورس و آزمون‌های رگرسیون
- `HosacoProtocol.cpp`: فرمان‌های pen-down طولانی اکنون در قطعات حداکثر 80 نویسه‌ای صادر می‌شوند؛ بین قطعات فرمان `PU` درج نمی‌شود تا خط/منحنی به‌صورت یک حرکت پیوسته باقی بماند. اصلاح اصلی در commit `962ccfe197a6f4533ba9b7238820a34bc4dbbe72` است.
- `ProtocolTests.cpp`: منحنی 64 قطعه‌ای همان دایرهٔ ثبت‌شدهٔ FreeHand بازپخش می‌شود؛ آزمون تعداد قطعات، بسته‌شدن دقیق روی نقطهٔ آغاز و نبود `PU` بین فرمان‌های `PD` را بررسی می‌کند. آزمون در commit `bdee02f1ae1386123edb8a9a7b01333d2ef2cb6f` اضافه شد.
- `XpsJobConverter.cpp`: فقط مسیرهای Fill-only باریک و کشیده که هندسهٔ آن‌ها با نوار Stroke باریک منطبق است به centerline تبدیل می‌شوند؛ Stroke عادی، دایره و مستطیل Fill واقعی نباید تبدیل شوند. تشخیص نوارهای 4/6/8 ضلعی و joinهای bevel در commit `05e3519fb8d67641ba36c803d7874d302cc02c8b` گسترش یافت؛ حفظ تشخیص حلقه پس از clipping با تطبیق endpoint در commit `34e1988ba7da4e1004544d0617bc8915d8e686ec` اصلاح شد.
- fixture بومی GDI شامل مربع، دایره، PolyBezierTo/PolyDraw، Strokeهای مستقل، WidenPath/FillPath و polyline چندبخشی bevel شده است. آخرین آزمون regression در commit `b0f1ca519622a8aa8f5f108e0538377c00ef674c` ثبت شد.

### نتیجهٔ Windows CI — run #708
- Run: `49137193053`, commit: `b0f1ca519622a8aa8f5f108e0538377c00ef674c`.
- Windows core build/test job `151153576540`: SUCCESS؛ پنج تست از پنج تست قبول شدند.
- V3 GDI A/B diagnostics job `151153838053`: SUCCESS؛ 9 variant ایزوله بررسی شدند. خروجی‌های برداری پیش‌فرض 3340 بایت و CUSTOMSIZE برابر 2384 بایت تولید کردند. در هر دو مسیر، شمارندهٔ نوارهای باریک 4/6/8 ضلعی باقی‌مانده صفر بود؛ 430 Segment در آزمون default و 304 Segment در custom همگی یکتا بودند و به‌ترتیب 13 و 12 contour پیوستهٔ منحنی ثبت شد. گزارش در artifact `HOSACO-GDI-Vector-Diagnostics`، ID `16686480523`، SHA-256 `177b289dc218bb9389732492a53b3b6c4d0598690b194e6a53b4ca8d7a2f6b51` قرار دارد.
- نصب مستقل روی Windows Server 2022 x64، job `151156003088`: SUCCESS. نصب نخستین، ثبت درایور، بررسی Hash فایل‌های نصب‌شده و ساخت صف جدید با Local File Port / WinPrint / RAW همگی قبول شدند. GDI خروجی PDL برابر 70 بایت و WPF/XPS خروجی 1632 بایت تولید کرد؛ 197 Segment در fixture هندسی WPF/XPS یکتا بودند و طولانی‌ترین contour پیوسته 128 Segment داشت. Evidence artifact ID `16685384387` با SHA-256 `5c07f3fed4db0e36d56006620003bb42771af2a5ae06e20291c0dba2f88cc70d` است.
- job سوم `151156224798` در زمان ثبت این checkpoint در حال build/upgrade-test نسخهٔ Control Center 1.6.2 بود؛ گام‌های صف EMF سازگار با FreeHand، پیش‌نمایش Printer Properties و بستهٔ clean end-user هنوز نتیجهٔ نهایی نداشتند.

### محدودیت‌های پذیرش باقی‌مانده
- PASSهای فوق، آزمون‌های خودکار Windows و Local File Port هستند؛ به‌تنهایی چاپ روی HC-630 فیزیکی را ثابت نمی‌کنند.
- FreeHand واقعی هنوز پس از نصب binary جدید روی رایانهٔ کاربر دوباره capture/چاپ نشده است. PRN ارائه‌شده پیش از commitهای اصلاحی تولید شده بود؛ بنابراین نمی‌توان آن را خروجی پس از اصلاح معرفی کرد.
- آزمون اختصاصی Adobe Illustrator هنوز انجام نشده و مشکل گزارش‌شدهٔ «Job از Illustrator ارسال نمی‌شود» باز می‌ماند. آزمون generic GDI جایگزین پذیرش Illustrator نیست.
- هیچ COM باز/نوشته نشده و هیچ فرمان حرکتی یا برش به دستگاه فیزیکی ارسال نشده است. هیچ‌یک از این نتایج مجوز تست سخت‌افزاری نیست.
- تا پایان job سوم، بررسی artifact نهایی، آزمون واقعی FreeHand/Illustrator و تأیید فیزیکی جداگانه، بستهٔ نهایی کاربر و سازگاری end-to-end اعلام نشود.
