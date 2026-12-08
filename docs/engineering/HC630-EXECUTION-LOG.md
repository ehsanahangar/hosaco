# HOSACO HC-630 — تاریخچهٔ اجرای مهندسی

این فایل افزایشی است. هر ورودی باید Commit، Workflow Run، تست و شواهد را ذکر کند. سوابق قبلی حذف یا بازنویسی نمی‌شوند.

## 2026-12-08 — ممیزی Remote و بهبود تشخیص شکست Installer

### مبنا
- Repository: `ehsanahangar/hosaco`
- Branch: `hc630-standalone-driver-v1`
- HEAD قبل از تغییر: `a93afb4642620d7679ff8209b817fd90a00377b4`
- PR [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است و Merge نشده.
- checkout محلی در اختیار این عامل نبود؛ `git status` محلی قابل گزارش نیست. شاخه و فایل‌ها از GitHub API بازبینی شدند.
- `docs/engineering/` و دو فایل engineering پیش از این Commit وجود نداشتند.

### شواهد Run 48001270183
- [Windows x64 validation — Run 48001270183](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183)، Commit `a93afb4642620d7679ff8209b817fd90a00377b4`، نتیجهٔ کلی FAILURE.
- Core Job `147256696969`: SUCCESS.
- Driver Job `147256916606`: FAILURE در `Exercise the standalone installer and file-capture print path`.
- خطای مستقیم: `The standalone installer did not produce its CI diagnostic log.`
- اسکریپت قبل از ثبت `$process.ExitCode` وجود log را بررسی می‌کرد؛ علت واقعی پایان Setup از این Run قابل تعیین نبود. نقص diagnostic handling تأیید شده، اما Root Cause خود Setup نامعلوم است.
- Artifact XPS Glyphs `16141731394`: BMP/LTR و یک Persian fa-IR RTL TextBlock از V3 XPS Local File Port موفق؛ PDL فارسی 1813 بایت. این فقط یک Fixture محدود است.
- Artifact PrintTicket `16140888608`: PTGetPrintCapabilities موفق؛ inventory شامل 9 پارامتر اختصاصی؛ هر دو MergeAndValidate با `0x80004005`.
- Artifact GDI `16140499749`: پنج Variant اصلی خروجی PDL برداری 70 بایتی برای Default و CUSTOM300X400 ثبت کرده‌اند؛ checksum دو حالت یکسان و geometry واقعی از این Probe استنتاج نمی‌شود.
- Artifact Setup candidate `16140703615`: خروجی Setup موجود، اما تست install/file-port به‌علت نبود log پیش نرفت. این Artifact Release یا تست سخت‌افزاری تأییدشده نیست.
- هیچ COM port یا دستگاه واقعی HC-630 در Run استفاده نشده است.

### Root Cause و سطح اطمینان
- **تأییدشده:** Workflow پیشین ExitCode را قبل از شرط وجود log ثبت نمی‌کرد؛ پیام missing log، دادهٔ اصلی خروج Setup را پنهان می‌کرد.
- **نامعلوم:** چرا Setup فایل `ci-install-test.log` را نساخت. برای تغییر MainForm، Installer یا Package شواهد کافی نبود.
- **تأییدشده:** PrintTicket Merge با `0x80004005` شکست دارد؛ علت داخلی نامعلوم است.
- **تأییدشده:** یک Fixture مشخص fa-IR RTL از Local File Port عبور کرده؛ پشتیبانی عمومی shaping استنتاج نمی‌شود.

### تغییرات این Commit
- `.github/workflows/build-windows.yml`: ثبت ProcessId و ExitCode بلافاصله پس از اتمام Setup؛ در نبود log، SHA256 executable و رخدادهای Application Error/.NET Runtime/Windows Error Reporting در smoke report ذخیره می‌شوند.
- `docs/engineering/HC630-STATE.md`: ایجاد Snapshot وضعیت جاری.
- `docs/engineering/HC630-EXECUTION-LOG.md`: ایجاد تاریخچهٔ افزایشی.
- `driver-core/CHECKPOINT-CLOUD-CI-2026-12-06.md`: افزودن شواهد به انتهای checkpoint بدون حذف تاریخچهٔ قبلی.

### تست و اعتبارسنجی
- Run 48001270183 فقط مبنای قبل از patch است.
- پس از Push، Windows Actions جدید باید تغییر PowerShell و مسیر diagnostic را اجرا کند؛ Run ID و نتیجه جدا ثبت می‌شوند.
- در این milestone هیچ production Driver C++/C#، PrintTicket schema، GPD/INF، COM logic یا فرمان سخت‌افزاری تغییر نکرده است.

### گام بعدی
Run جدید را بررسی کن، ExitCode و Application Error/.NET Runtime رخدادها را بخوان و فقط Root Cause اثبات‌شده را اصلاح کن. PrintTicket Merge را بدون دستکاری حدسی Production Scope یا خاموش‌کردن Provider ایزوله کن.

