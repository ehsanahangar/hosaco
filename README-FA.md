
# HOSACO HC-630 — درایور مستقل چاپ ویندوز x64

**وضعیت روزآمد (۱۲ دسامبر ۲۰۲۶):** سورس Control Center / OEM UI در شاخهٔ توسعه نسخهٔ 1.6.2 را اعلام می‌کند؛ با این حال، نسخهٔ قابل انتشار هنوز تأیید نشده و آخرین Driver CI مبنا در آزمون OEM UI/PrintTicket شکست خورده است.

**نقشهٔ راه اجرایی و اولویت‌بندی تعمیرات:** [docs/ROADMAP-HC630-FA.md](docs/ROADMAP-HC630-FA.md). این نقشه مرجع وضعیت و معیار پذیرش مراحل است؛ مطالب قدیمی‌تر این README ممکن است با وضعیت فعلی شاخه همگام نباشند.

هدف، ساخت Windows Print Driver مستقل برای HC-630 است تا از پنجرهٔ عادی Print در CorelDRAW، Illustrator، AutoCAD و FreeHand قابل استفاده باشد. Inkcut جزو Runtime محصول نیست.

## مشخصات
- Driver Identity: **HOSACO HC-630 Independent V1.2 / production V3 XPSDrv**
- Setup / Control Center در حال توسعه: **1.4.0**
- توسعه‌دهنده: **Ehsan Ahangar**
- وب‌سایت: https://ashkghalam.ir
- زبان پیش‌فرض English؛ دکمهٔ فارسی و RTL برای متن فارسی
- شاخه: hc630-standalone-driver-v1

## امکانات HOSACO Print Studio
رابط OEM UI بومی در Windows Document Properties / Printing Preferences قرار می‌گیرد و تنظیمات همان Job را از DEVMODE/PrintTicket به فیلتر می‌دهد: عرض و طول رول، margin، مبدأ و offset X/Y، rotation، Start edge/Center/Fit و Mirror. پیش‌نمایش پنجره رسانه/مبدأ/جانمایی را نشان می‌دهد؛ preview واقعی artwork از Print Preview برنامهٔ مبدأ می‌آید. Speed/Pressure تا اثبات پروتکل و محدودهٔ امن HC-630 قفل می‌ماند.

## اعتبارسنجی
- Run #360، SHA 7c032257f9f2b2a6211b8850e1a4a29cd235f782: سه تست هسته PASS شده‌اند.
- در همان Run، WDK/SDK restore، فیلتر build/sign، OEM UI build/verify، ساخت Setup self-contained، GPDCheck، بسته‌های تشخیصی و ساخت Installer V3 همگی PASS شده‌اند.
- مرحلهٔ جاری Run #360: ثبت native driver و ساخت queue؛ مراحل نصب/File Capture و smoke نهایی هنوز باقی است.
- Run #359، با وجود PASS شدن Build/Sign و OEM UI Verify، در gate نهایی Smoke چاپ FAIL شد؛ بنابراین انتشار نهایی محسوب نمی‌شود.

## ایمنی
- CI فقط NUL/Local File Port است؛ COM واقعی باز نمی‌شود و هیچ فرمان حرکتی ارسال نمی‌شود.
- صف‌های غیرمرتبط، PortName، PrintProcessor=winprint، Datatype=RAW و COM9 دست‌نخورده می‌مانند.
- تست فیزیکی فقط با رضایت صریح و قلم نصب‌شده، بدون تیغه، مجاز است.
- امضای CI Self-Signed است، نه WHQL/تجاری؛ Windows 10/11 هدف اعتبارسنجی هستند و Windows 8/8.1 هنوز تأیید نشده‌اند.

## آخرین CI
- Run #360: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- Run #359: https://github.com/ehsanahangar/hosaco/actions/runs/47262891489
- checkpoint و نقطهٔ ادامه: driver-core/PROJECT-CHECKPOINT-FA.md


## آخرین Smoke دقیق
Run #360، SHA 7c032257f9f2b2a6211b8850e1a4a29cd235f782:
- هسته 3/3 PASS، فیلتر Build/Sign PASS، OEM UI Build/Verify PASS، GPDCheck PASS، صف V3 با WinPrint/RAW ساخته شد.
- WPF/XPS روی V3 PASS و 1445 بایت PDL تولید شد.
- GDI روی صف اصلی V3 و Unidrv CUSTOMSIZE FAIL؛ Run کلی در gate نهایی FAILURE شد و نصب‌کننده/File Capture اجرا نشد.
- مقایسهٔ GPD با Run #346، اختلاف CUSTOMSIZE را به محدودهٔ حداکثر و printable origin/size محدود کرده است. Checkpoint مرجع سه isolation variant بعدی را تعریف می‌کند.

## گام تشخیصی جاری
- Run #360: GDI روی Production V3 شکست خورد، WPF/XPS PASS شد.
- مقایسهٔ Run #346 و Run #360، تفاوت Production GPD را در CUSTOMSIZE (MaxSize و printable origin/size) مشخص کرد.
- Run #361 سه variant را در همان ریشهٔ Production آزمایش می‌کند تا اثر هر فیلد جدا شود: https://github.com/ehsanahangar/hosaco/actions/runs/47264595730
- تا پایان این تست، Setup 1.4.0 Artifact نهایی محسوب نمی‌شود.

## تصحیح Workflow تشخیصی
- Runهای #362 و #363 به علت ساختار نامعتبر فایل Workflow قبل از ایجاد Job متوقف شدند؛ هیچ تستی در آن‌ها اجرا نشد.
- Workflow از نسخهٔ سالم بازسازی و سه CUSTOMSIZE isolation variant را به حلقهٔ واقعی اجرای صف/File Port متصل کرد.
- Run #364 با SHA a0f0f1a4ecca218d9be0740c4b2c0ac30d4e9e4f اولین اجرای معتبر این نسخه است و هنوز نتیجهٔ variantها در دست نیست: https://github.com/ehsanahangar/hosaco/actions/runs/47265516849

## Run #364 — پیشرفت تدریجی
- Job هسته Windows x64 و تست‌های آن PASS شده است.
- WDK/SDK Restore، Locate Visual Studio و ایجاد گواهی موقت CI در Driver Job PASS شده‌اند.
- Build/Sign فیلتر و سه CUSTOMSIZE diagnostic variant هنوز در حال اجرا هستند.

- Run #364: WDK/SDK، VS/MSBuild و Build/Sign فیلتر XPS همگی PASS شده‌اند؛ OEM UI Verify در حال اجرا است.

- Run #364: Build/Verify افزونهٔ OEM UI (شامل DEVMODE/PrintTicket roundtrip) و .NET 8 self-contained setup PASS شده‌اند؛ WPF/XPS smoke utility در حال Build است.

- Run #364: WPF/XPS smoke utility build، signed x64 package، V4/V3 diagnostic builds، Production V3 XPSDrv build و WDK GPDCheck همگی PASS شده‌اند؛ Setup مستقل V3 در حال Verify است.


## Run #364 — نتیجهٔ GDI diagnosis
- سه variant ریشهٔ Production (Legacy bounds/inset، new 630mm bounds + old inset، old bounds + zero inset) هر سه در GDI default و explicit 300×400 PASS شدند. بنابراین width 630 و حذف inset به‌تنهایی عامل شکست نیستند.
- Production GPD بدون PageMirrorImage روی known-good TTY INF صف می‌سازد؛ با PageMirrorImage صف‌سازی FAIL می‌شود. این تست queue-only بوده و هنوز GDI vector را اجرا نکرده است.
- GDI روی صف اصلی V3 در StandardPrintController.OnEndPage با Win32Exception 0x80004005 شکست خورد؛ روی Generic/Text Only PASS است. HC-630 CUSTOMSIZE/Unidrv control در OnStartPrint با error 6 شکست خورد. WPF/XPS روی V3 PASS شد.
- گام بعد: اجرای GDI vector با file capture روی سه variant و دو Production GPD compatibility queue، سپس trace مرحله‌ای فیلتر XPS برای HRESULT دقیق. سه variant خالی قبلی دوباره تکرار نشوند.
- Artifact: Run #364 ID 15809455756؛ گزارش و GPDها در Artifact ثبت شده‌اند.


## Run #365 — تشخیص GDI Vector با File Port و HRESULT مرحله‌ای
- Commit کد: ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c؛ Run #365 در صف اجراست و هنوز هیچ نتیجه‌ای برای آن تأیید نشده است.
- ابزار Smoke حالت جدید --gdi-vector-smoke را اضافه کرده است؛ یک مستطیل/خط واقعی با GDI رسم می‌شود، Local File Port صف کنترل می‌شود و فایل خروجی باید غیرخالی و پایدار باشد. CUSTOMSIZE 300×400 نیز پشتیبانی می‌شود.
- در Workflow فقط سه root variant قبلی و دو حالت Production GPD روی known-good TTY INF (FULL/NO_MSXPSINC) vector-test می‌شوند. empty StartDoc قبلی تکرار نمی‌شود. Captureها در HOSACO-GDI-Vector-Diagnostics نگه داشته می‌شوند.
- فیلتر XPS خطاهای stage را با diagnostic HRESULTهای Win32 در بازهٔ 0x6A01–0x6A0C گزارش می‌کند تا PrintService Event 824 مرز شکست را مشخص کند.
- تمام صف‌ها clone و موقت با WinPrint/RAW و Local File Port هستند؛ هیچ COM یا دستگاه واقعی استفاده نمی‌شود.
- نقطهٔ ادامه: ابتدا Run #365 و Artifact آن بررسی شود؛ نتیجهٔ هر ماتریس جداگانه در checkpoint ثبت می‌شود. هیچ Artifact Setup نهایی هنوز تأیید نشده است.

 
## Run #365 — Gate هسته
- Job هسته روی Commit ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c موفق شد.
- ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests برابر 3/3 PASS و صفر شکست.
- Job دوم ساخت/امضای درایور هنوز در حال اجراست؛ نتیجهٔ GDI vector و stage HRESULT هنوز تأیید نشده است.

 
## Run #365 — Toolchain
- WDK/Windows SDK Restore و Locate Visual Studio هر دو PASS شدند. مرحلهٔ بعدی ساخت گواهی موقت CI است؛ هنوز نتیجهٔ Build/Sign یا GDI Vector ثبت نشده است.

 
- Run #365: فیلتر XPS Build/CAT/sign، افزونهٔ Native HOSACO Printing Preferences Build/Verify (شامل DEVMODE/PrintTicket round-trip) و Setup .NET 8 همگی PASS شده‌اند. Build ابزار WPF/XPS Smoke هنوز در حال اجراست.

 
- Run #365: Build/Verify نصب‌کنندهٔ مستقل V3 و آماده‌سازی بستهٔ PathClip Test هر دو PASS شدند. مرحلهٔ فعلی Smoke-test ثبت Native Driver و صف ایزوله است؛ هنوز GDI vector matrix و نصب File-Port تأیید نشده‌اند.


## آخرین نتیجهٔ معتبر — Run #365 (2026-12-04)
- Run: https://github.com/ehsanahangar/hosaco/actions/runs/47269877694
- SHA اجراشده: `ae9138b7f4b6f43989294cbc2d5d7ac97da1be3c`؛ نتیجهٔ کلی Job درایور **FAIL** و Core **3/3 PASS**.
- Build/Sign فیلتر، OEM UI، Setup، بستهٔ V3، GPDCheck و Build/Verify نصب‌کننده موفق شدند؛ اما دروازهٔ نهایی چاپ عبور نکرد، پس Artifact نهایی Setup منتشر نشد.
- WPF/XPS روی صف V3 موفق بود و PDL معتبر 1445 بایتی ساخت. Win32 GDI روی صف اصلی V3 و کنترل CUSTOMSIZE/Unidrv ناموفق ماند.
- **تصحیح مهم:** ۱۰ فایل ماتریس GDI Vector در Artifact فقط یک بایت `0x0C` (Form Feed) دارند. PASS ثبت‌شده برای آن‌ها مثبت کاذب بود و اکنون به‌عنوان خروجی برداری تأییدشده محسوب نمی‌شوند. صف TTY نیز بدون اثبات قابلیت Graphics، مرجع معتبر GDI Vector نیست.
- ابزار تست در Commit `0995866e84b5c75f606aa3d7c3fbf0b363766992` اصلاح شد تا captureهای فقط Form Feed را FAIL کند. Run #366 با همین SHA برای اعتبارسنجی اصلاح در حال اجراست؛ نتیجه تا پایان Run اعلام نمی‌شود.
- چک‌پوینت مرجع و سوابق کامل: [driver-core/PROJECT-CHECKPOINT-FA.md](driver-core/PROJECT-CHECKPOINT-FA.md)


## Run #366 — نتیجهٔ اصلاح GDI Capture و مقایسه با Run #337
- Run #366: https://github.com/ehsanahangar/hosaco/actions/runs/47273465599 — SHA `0995866e84b5c75f606aa3d7c3fbf0b363766992` — نتیجهٔ کلی **FAIL**؛ تست‌های هسته **3/3 PASS**.
- اصلاح ابزار تست موفق بود: هر ۱۰ آزمون GDI vector روی Root Variantها و Production GPD/TTY INF به‌جای PASS کاذب، اکنون درست FAIL می‌شوند؛ فایل مقصد فقط Form Feed با بایت `0x0C` داشت.
- روی صف اصلی V3، GDI همچنان در `StandardPrintController.OnEndPage` با `0x80004005` شکست می‌خورد؛ WPF/XPS همچنان PASS و PDL معتبر 1445 بایتی تولید می‌کند. Setup نهایی و File-Port installer smoke همچنان منتشر/اجرا نشده‌اند.
- **مرجع بازگشت GDI:** Run #337 (SHA `a284cdee795bd94d98eeb5a3e95a2c1d022a3173`) روی صف اصلی V3 GDI default و CUSTOMSIZE را PASS کرد و فایل معتبر 76 بایتی HC-630 PDL تولید کرد.
- دو تفاوت اصلی بین Run #337 و #365 برای A/B مستقل ثبت شده‌اند: (1) تغییر هندسهٔ CUSTOMSIZE از MaxSize=28819 و inset 473/473 به MaxSize=29764 و مبدأ صفر؛ (2) اضافه شدن `HOSACO-HC630-V3.ini` و `OEMConfigFile1=HOSACOUI.dll` برای Native OEM UI/PrintTicket Provider.
- هیچ‌یک از این دو عامل هنوز علت اثبات‌شده نیست. گام بعد دو پکیج تشخیصی جداگانه است: OEM UI Off با GPD فعلی، و Legacy CUSTOMSIZE GPD با OEM UI فعلی؛ هر دو فقط روی queue/Local File Port موقت. تغییر Production تا نتیجهٔ تفکیکی انجام نمی‌شود.
- چک‌پوینت مرجع: [driver-core/PROJECT-CHECKPOINT-FA.md](driver-core/PROJECT-CHECKPOINT-FA.md)
