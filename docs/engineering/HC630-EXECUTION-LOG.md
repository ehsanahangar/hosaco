# HOSACO HC-630 — تاریخچهٔ اجرای مهندسی

این فایل افزایشی است. هر ورودی باید Commit، Workflow Run، تست و شواهد را ذکر کند. سوابق تاریخی به‌عنوان وضعیت فعلی تفسیر نمی‌شوند.

## 2026-12-08 — ممیزی Remote و بهبود تشخیص شکست Installer

### مبنا
- Repository: `ehsanahangar/hosaco`
- Branch: `hc630-standalone-driver-v1`
- HEAD قبل از تغییر: `a93afb4642620d7679ff8209b817fd90a00377b4`
- PR [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز و Merge نشده بود.
- checkout محلی در اختیار عامل نبود؛ `git status` محلی قابل گزارش نبود.

### شواهد Run 48001270183
- Windows Core موفق شد.
- Driver Job در `Exercise the standalone installer and file-capture print path` شکست خورد.
- پیام مستقیم: `The standalone installer did not produce its CI diagnostic log.`
- Workflow پیش از ثبت ExitCode وجود log را بررسی می‌کرد؛ بنابراین علت واقعی خروج Setup از این Run قابل تعیین نبود.
- XPS Glyph fixture سادهٔ فارسی PDL برابر 1813 بایت تولید کرد؛ پشتیبانی عمومی shaping اثبات نشد.
- PrintTicket API موجودی پارامترها را برگرداند، اما MergeAndValidate با `0x80004005` شکست خورد.
- GDI probe برای Default و CUSTOM300X400 خروجی 70 بایتی و checksum یکسان داشت؛ هندسهٔ واقعی اثبات نشد.
- هیچ دستگاه واقعی یا COM port استفاده نشد.

### تغییر
- ثبت ProcessId و ExitCode Setup پیش از بررسی diagnostic log.
- ثبت SHA256 و رخدادهای Application Error/.NET Runtime/Windows Error Reporting در نبود log.
- ایجاد فایل‌های وضعیت و تاریخچهٔ مهندسی.

### محدودیت
این تغییر diagnostic بود و رفع Installer، PrintTicket یا چاپ واقعی اعلام نشد.

## 2026-12-08 — تأیید Native UI Apply و اصلاح decode گزارش OEM

### مبنا
- Repository: `ehsanahangar/hosaco`
- Branch: `hc630-standalone-driver-v1`
- HEAD بررسی‌شده: `abed6253dc877fade1b31dd3db213fbdab203728`
- PR [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است.

### Root Cause
`OEMUI-runtime.log` به‌صورت دادهٔ `wchar_t`، UTF-16LE و بدون BOM نوشته می‌شود. خواندن آن با `Get-Content` بدون encoding صریح می‌توانست بایت‌های NUL متناوب را وارد متن کند و باعث شود آزمون رکوردهای واقعی `PSM_CHANGED` و `PSN_APPLY` را پیدا نکند. این مشکل در لایهٔ مشاهده و آزمون بود؛ به‌تنهایی Root Cause هندسهٔ چاپ محسوب نمی‌شود.

### تغییرات مرتبط
- Commit `abed6253dc877fade1b31dd3db213fbdab203728`، فایل `tools/HOSACO-ControlCenter/Verify-PrinterProperties.ps1`:
  - خواندن trace قبل و بعد از Apply با `[System.IO.File]::ReadAllText(..., [System.Text.Encoding]::Unicode)`؛
  - شمارش خطوط decode‌شده؛
  - استخراج 80 خط آخر از متن UTF-16LE؛
  - حفظ gateهای `PSM_CHANGED` و `PSN_APPLY` بدون تضعیف معیار قبولی.

### تست و شواهد
- Run: [48109824361](https://github.com/ehsanahangar/hosaco/actions/runs/48109824361)
- Check/Job: `Build, upgrade-test and capture Windows native printer UI`
- Check ID: `147631476235`
- Commit: `abed6253dc877fade1b31dd3db213fbdab203728`
- نتیجه: **SUCCESS**
- زمان اجرا: 2026-12-08 16:45:13Z تا 16:48:22Z

### ارزیابی
- موفقیت Check ثابت می‌کند مسیر آزمون Native UI و decode گزارش OEM در Windows CI از gate عبور کرده است.
- این شواهد ثابت نمی‌کند custom media تا renderer/PDL یا دستگاه واقعی حفظ شده است.
- هیچ تست سطح D روی HC-630 انجام نشده است.

### اشکالات باقی‌مانده
- capture و assertion ابعاد canonical در مرز DEVMODE/PrintTicket و renderer؛
- هندسه، orientation و X/Y واقعی برای Custom 300×400؛
- PrintTicket MergeAndValidate با `0x80004005`؛
- COM9 و تشخیص پایدار دستگاه؛
- Installer/DriverStore/DLL SHA256؛
- آزمون فیزیکی Origin، duplicate lines و فارسی.

### اقدام بعدی
Artifact و trace اجرای موفق UI را به assertion ابعاد در مرز چاپ متصل کن. قبل از تغییر schema یا transform، مقدار X/Y را در UI، DEVMODE/PrintTicket و ورودی renderer در یک Job واحد ثبت و مقایسه کن.

## 2026-12-08 — تثبیت دامنه روی Printer Properties و برنامهٔ تحویل

### درخواست محصول
کاربر تصریح کرد که تصاویر قبلی مربوط به Installer اهمیت UX ندارند. تمام درخواست‌های ابعاد کاغذ، Preset، فشار و سرعت مربوط به صفحهٔ **Printer Properties/Printing Preferences پس از نصب** هستند.

### وضعیت فنی مبنا
- HEAD قبل از این checkpoint: `82318183bd97db93a7d5f8f3107831ce0814219b`.
- Run [48126405832](https://github.com/ehsanahangar/hosaco/actions/runs/48126405832):
  - Windows core/hardware utility job: SUCCESS؛
  - XPS driver package job: SUCCESS.
- `MediaPipelineTests` تبدیل 300×400 و 63×100 را در مرز renderer و حالت relative origin تأیید کرد.

### تغییر مستندات
- `HC630-STATE.md` با دامنهٔ قطعی Property Sheet، معیار تصاویر و مسیر اجرایی تا RC بازنویسی شد.
- `HC630-PROPERTIES-DELIVERY-PLAN.md` ایجاد شد و Gateهای UI، persistence، DEVMODE، PrintTicket، GDI/XPS، PDL، screenshot، port، package و hardware را ثبت کرد.
- این ورودی به تاریخچه افزوده شد؛ سوابق قبلی حفظ شدند.

### محدودیت
این Commit مستنداتی است. هنوز ادعایی دربارهٔ انتقال end-to-end pressure/speed/media، تصاویر جدید Property Sheet یا چاپ سخت‌افزاری مطرح نمی‌شود.

### اقدام بعدی
مسیر Width/Length، Pressure و Speed را از callbackهای Property Sheet تا private DEVMODE ممیزی کن و capture/assertion پس از `PSN_APPLY` را برای سناریوی 300×400 با pressure/speed غیرپیش‌فرض اضافه کن.

## 2026-12-08 — ثبت نقشهٔ Preview/Decoder/Editor داخلی برای Printer Properties

### درخواست محصول
کاربر درخواست کرد که مسیر توسعه بدون گزارش میانی، روی responsive بودن پنجره‌های Printer Properties، auto-detect/auto-fit ارتفاع، ثبت لحظه‌ای تغییر ابعاد صفحه، پیش‌نمایش نهایی، Decoder داخلی، Debugger خطوط خروجی و ارسال کنترل‌شده از همان بخش Properties متمرکز شود. تصاویر Installer همچنان خارج از معیار اصلی هستند.

### وضعیت فنی مبنا
- آخرین HEAD مشاهده‌شده پیش از این checkpoint: `dd722192d9836df24735458d754ee9950f91e2ff` — `ci: publish post-install printer properties screenshots separately`.
- آخرین commitهای شاخه شامل تولید Artifact جداگانهٔ تصاویر post-install Properties، تثبیت دامنهٔ Properties، و تست مرز renderer برای media dimensions هستند.
- فایل‌های `HC630-STATE.md`، `HC630-EXECUTION-LOG.md` و `HC630-PROPERTIES-DELIVERY-PLAN.md` خوانده شدند.

### تغییر مستندات
- `HC630-PREVIEW-EDITOR-PLAN.md` ایجاد شد و معماری preview/decoder/editor داخلی، gateهای پذیرش و محدودیت‌های ارسال سخت‌افزاری را ثبت کرد.
- `HC630-STATE.md` با دامنهٔ جدید live preview، decoder، debug overlay، controlled send، responsive shell و خروجی تصویری موردنیاز به‌روزرسانی شد.
- این ورودی به تاریخچه افزوده شد.

### تصمیم ایمنی
اولین تغییر اجرایی آینده نباید فرمان سخت‌افزاری جدید، send مستقیم به COM، Home/Reset یا ارسال فیزیکی اضافه کند. مرحله بعد باید فقط responsive shell، canonical live dimension state و preview placeholder قابل تست را پیاده کند.

### اقدام بعدی
فایل‌ها و callbackهای Property Sheet را ممیزی کن و تغییر اجرایی کوچک برای responsive shell + live dimension preview state را بساز. سپس در CI تصاویر Properties/Preview و trace تغییر لحظه‌ای ابعاد را تولید کن.
