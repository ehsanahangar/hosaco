# چک‌پوینت تأیید رابط Printer Properties — HOSACO HC-630 V1.3.1
تاریخ: 2026-12-04
شاخه: hc630-standalone-driver-v1
مبنای سورس: 6d85f8a63eadcfd6e4ba5973f532cda190726609

## تأیید کاربر
کاربر پیش‌نمایش چهار صفحهٔ تنظیمات HOSACO را بررسی و با پاسخ «اوکی» تأیید کرد. همین ساختار و دامنهٔ عملکرد، مبنای ادامهٔ توسعه است:
1. HOSACO Paper/Quality — اندازهٔ مدیا، Custom Size و پروفایل متریال.
2. HOSACO Layout — Orientation، چرخش طرح، Mirror، Placement، حاشیه و Offsetهای X/Y.
3. HOSACO Advanced — نمایش Copies و کنترل‌های Speed/Force قفل‌شده تا زمان تأیید پروتکل و محدودهٔ ایمن.
4. HOSACO Device — اطلاعات دستگاه، صف، درگاه و نسخهٔ محصول، بدون ادعای online/offline.

## جایگاه صحیح صفحات در Windows
این تفکیک باید حفظ شود؛ تغییر آن موجب مخلوط‌شدن تنظیمات پیش‌فرض چاپگر با تنظیمات اختصاصی Job می‌شود:
- سه صفحهٔ Paper/Quality، Layout و Advanced از مسیر IPrintOemUI::DocumentPropertySheets ارائه می‌شوند و متعلق به همان سند/کار چاپی‌اند. این مسیر برای ابعاد موقت 30–630 mm × 30–4980 mm ضروری است؛ هیچ Windows Form دائمی ثبت نمی‌شود.
- صفحهٔ HOSACO Device از مسیر IPrintOemUI::DevicePropertySheets ارائه می‌شود و در پنجرهٔ سطح چاپگر/Printer Properties قرار دارد. دکمهٔ Printing Preferences آن، تنظیمات سند را باز می‌کند.
- بنابراین سه صفحهٔ نخست در پنجرهٔ Properties از داخل File > Print برنامهٔ طراحی دیده می‌شوند؛ صفحهٔ Device در Printer Properties ویندوز. این تفکیک عمدی و مطابق نیاز تنظیم per-job است.

## اصلاحات لازم در همین Build
- در سورس قبلی، صفحهٔ Device اشتباهاً HOSACO HC-630 V1.3 نشان می‌داد؛ مقدار صحیح محصول V1.3.1 است. این خطا اصلاح شده و workflow باید نبود رشتهٔ قدیمی و حضور صفحات مصوب را کنترل کند.
- راهنمای فارسی نصب و تنظیمات به بسته افزوده می‌شود؛ فایل باید داخل ZIP نهایی موجود باشد، نه صرفاً در README به آن اشاره شود.
- native UI مجدداً برای x64 build و آزمون منابع/DEVMODE/PrintTicket اجرا می‌شود.
- فایل/Artifact نسخهٔ V1.3.1 قبلی پس از این اصلاحات جایگزین‌شده محسوب می‌شود؛ از خروجی جدید همین Run برای ارائهٔ بسته استفاده شود.

## وضعیت اثبات‌شده و محدودیت
- Run #19، شناسهٔ 47318933001، با هر ۱۵ مرحله SUCCESS شد؛ Artifact قبلی V1.3.1 شناسهٔ 15832876027 بود.
- وجود تابع InstallPrinterDriverFromPackageW در winspool.drv روی runner تأیید شد.
- CI قبلی منابع native و round-trip خصوصی DEVMODE/PrintTicket را build/verify کرده است.
- تصاویر پیش‌نمایش چهار صفحه، طرح تأییدشدهٔ رابط هستند؛ به‌خودی‌خود اسکرین‌شات اجرای زندهٔ Property Sheet ویندوز محسوب نمی‌شوند. بارگذاری/رندر روی رایانهٔ کاربر و تعامل واقعی با FreeHand هنوز تأیید نشده است.
- GDI در Run #378 همچنان شکست تاریخی Form Feed-only دارد؛ WPF/XPS در همان Run PASS بوده است. این وضعیت نباید پنهان یا رفع‌شده اعلام شود.
- COM9، بازکردن/نوشتن SerialPort، تست حرکت، فرمان پلاتر و چاپ فیزیکی همچنان ممنوع‌اند مگر با اجازهٔ صریح کاربر.
- Speed/Force تا تأیید مستندات کنترلر و محدودهٔ امن قفل بماند.

## معیار پذیرش Build بعدی
1. Native UI و package build موفق.
2. صفحهٔ Device نسخهٔ V1.3.1 را نمایش دهد.
3. workflow بررسی کند که چهار صفحهٔ مصوب در سورس وجود دارند و entry pointهای DocumentPropertySheets و DevicePropertySheets حفظ شده‌اند.
4. راهنمای فارسی در ZIP نهایی باشد.
5. آزمون‌های نصب/export و integrity بسته پاس شوند.
6. هیچ تست فیزیکی، COM یا حرکت دستگاه انجام نشود.

این فایل یک الحاقیهٔ وضعیت مصوب است؛ چک‌پوینت اصلی پروژه و سوابق تست‌های پیشین حذف یا بازنویسی نشده‌اند.


---

## نتیجهٔ ساخت اصلاحی V1.3.1 — 2026-12-04

- Windows CI Run #20: **SUCCESS** — Run ID: 47322274757.
- Commit ساخت: c84bc92ec83dc41e72c0fbe57a82279648b2db9a.
- هر ۱۶ مرحله موفق شدند: build و verify DLL native، کنترل شمارهٔ نسخه و جایگاه صفحات، recatalog/sign بسته، publish EXE، بررسی export تابع نصب در winspool.drv، بررسی بستهٔ embed شده، ۱۲ screenshot واقعی Control Center، ساخت ZIP و upload.
- Artifact ID: 15835425497، نام: HOSACO-HC630-V1.3.1-Windows-x64.
- SHA-256 آرشیو CI بیرونی: fac02b1958aefb7f8352bfe42675ac093a2819732c1515b74b7e543bdbdff4c6.
- SHA-256 بستهٔ توزیع داخلی: 5375f1bcd856cca4ed05c3d15e9e2443cd4a5ca8799c5e8d28a18eb9bb3c3bd7.
- SHA-256 Setup EXE: 01c9f14d1db7b3fe7162fca98385232297b40d57d136de58f151be83a5e546b4.
- SHA-256 HOSACOUI.dll: 5b6969a1f9f4652ba59d141331f3f7783ec52a0f6aa677f62905cc4bdc900436.
- صفحهٔ HOSACO Device اکنون V1.3.1 نشان می‌دهد؛ کنترل CI نبود نسخهٔ قدیمی و وجود چهار صفحه/دو entry point را تأیید کرد.
- HOSACO-Install-Guide-FA.txt اکنون داخل ZIP است. هش EXE و DLL با SHA256SUMS.txt داخل ZIP تطبیق داده شد و تست سلامت هر دو ZIP بدون خطا بود.

## اجرای جانبی Windows validation — محدودیت و عدم استفاده از سخت‌افزار

- Run ID: 47322274632، به‌صورت ناخواسته با اضافه‌شدن فایل چک‌پوینت زیر driver-core فعال شد.
- job ساخت هسته و آزمون‌های نرم‌افزاری موفق شد؛ ابزار serial/Pen-Test فقط build و package شد و اجرا نشد.
- ثبت درایور/صف در runner و GDI A/B probes ایزوله موفق بودند، اما گیت یکپارچهٔ مسیر چاپ در انتهای workflow شکست خورد؛ آزمون چاپ فایل‌محور پس از آن Skip شد. این نتیجه چاپ واقعی یا رفع GDI را اثبات نمی‌کند و جایگزین Release Run #20 نیست.
- هیچ COM باز نشد، هیچ SerialPort ارسال/دریافتی انجام نداد، و هیچ فرمان یا حرکت فیزیکی اجرا نشد.
- برای جلوگیری از تکرار روی تغییرات UI، فایل چک‌پوینت جدید به paths-ignore در build-windows.yml اضافه شد. Commit اصلاح trigger: a8fbdb27078e5250ac0f79df44c0fc17ac33725f.
