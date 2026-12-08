# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-08 (UTC)
مخزن: https://github.com/ehsanahangar/hosaco
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن
- HEAD راه دور پیش از این Commit: `a93afb4642620d7679ff8209b817fd90a00377b4` — `ci: add AI patch application workflow`.
- GitHub API مجوز Push را تأیید می‌کند. checkout محلی در اختیار این عامل نبود؛ بنابراین `git status` محلی قابل خواندن نیست و clean بودن working tree ادعا نمی‌شود.
- PR شمارهٔ 1 باز است؛ مقصد `main` و در آخرین پاسخ API مقدار mergeable برابر false بود. Merge یا تغییر روی main انجام نشده است.
- مسیر `docs/engineering/` و دو فایل وضعیت درخواستی پیش از این Commit وجود نداشتند.

## آخرین Driver CI
[Run 48001270183](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183)، Commit `a93afb4642620d7679ff8209b817fd90a00377b4`، نتیجهٔ کلی **FAILURE**.

| قسمت | نتیجه | شواهد |
|---|---|---|
| Core Windows، Job `147256696969` | PASS | Build و تست خودکار Core موفق؛ معادل صحت چاپ واقعی نیست. |
| Driver package، Job `147256916606` | FAIL | نصب/File Port به‌علت نبود `ci-install-test.log` متوقف شد. ExitCode Setup ثبت نشده بود؛ علت خود Setup نامعلوم است. |
| XPS Glyphs | PASS محدود | یک Fixture فارسی `fa-IR` از TextBlock در صف V3 و Local File Port موفق؛ PDL برابر 1813 بایت. |
| GDI A/B | PASS محدود | پنج Variant اصلی PDL برداری 70 بایتی Default و CUSTOM300X400 تولید کردند؛ هندسهٔ واقعی از PDL استنتاج نشده است. |
| PrintTicket API | مشکل باز | `PTGetPrintCapabilities` موفق و 9 پارامتر اختصاصی موجود؛ MergeAndValidate برای Base/Null و Private-feature با `0x80004005` شکست می‌خورد. |

Artifactهای مهم:
- [XPS Glyphs — 16141731394](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183/artifacts/16141731394)
- [PrintTicket API — 16140888608](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183/artifacts/16140888608)
- [GDI vector — 16140499749](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183/artifacts/16140499749)
- [Setup candidate — 16140703615](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183/artifacts/16140703615)
- [Core package — 16141632205](https://github.com/ehsanahangar/hosaco/actions/runs/48001270183/artifacts/16141632205)

## مسائل محصول
### ابعاد سفارشی
GDI probe با `300 x 400 hundredths of an inch` اجرا شده، اما PDL حالت Default و CUSTOM300X400 هر دو 70 بایت و دارای SHA256 یکسان هستند. این فقط اجرای مسیر و markerهای PDL را نشان می‌دهد؛ اعمال هندسه یا ابعاد فیزیکی را ثابت نمی‌کند. بازگشت به 63×100 میلی‌متر، تبدیل واحدها، جابه‌جایی Width/Length و preview همچنان باز است.

### مختصات و مبدأ
طبق `AGENTS.md`: در حالت عادی X=عرض و Y=طول/Feed است؛ چرخش صریح 90 درجه‌ای حالت جابه‌جایی محورهاست. مبدأ Job باید نسبت به موقعیت واقعی هد در شروع همان Job باشد. Reset مطلق `PA0,0` یا Home به صفر ماشین ممنوع است مگر مالک قرارداد را تغییر دهد. آزمون مکانیکی در این Run انجام نشده است.

### خطوط تکراری
اصلاح قبلی Path duplicate-segment باید حفظ شود؛ Run اخیر پذیرش فیزیکی عدم تکرار خطوط را ثابت نمی‌کند.

### فارسی و RTL
یک TextBlock سادهٔ fa-IR RTL از V3 XPS به Local File Port رسیده و PDL برابر 1813 بایت ثبت شده است. این نتیجه shaping عمومی فارسی/عربی، Cluster پیچیده، Non-BMP یا همهٔ فونت‌ها را تأیید نمی‌کند.

### PrintTicket
PTOpenProvider و PTGetPrintCapabilities موفق‌اند و 9 پارامتر اختصاصی HOSACO موجود است. MergeAndValidate با `0x80004005` شکست می‌خورد؛ BSTR توضیحی خالی و Root Cause نامعلوم است. Scope یا Provider را حدسی تغییر نده و Provider را برای سبز کردن تست خاموش نکن.

### Installer و DLL
Artifact نصب‌کننده تولید شده و publish/verify داخلی پیش از File Port موفق بوده‌اند. تست File Port به‌علت نبود `ci-install-test.log` پیش نرفته؛ از این خطا علت خود Setup یا وضعیت DLL نصب‌شده نتیجه‌گیری نمی‌شود. خطای تاریخی stale DLL و اختلاف SHA256 مستقل و باز است.

### COM و سخت‌افزار
این Run هیچ COM port را باز نکرده و هیچ فرمان حرکتی نفرستاده است. COM9 و Auto Detect نیازمند بررسی‌اند. تست فیزیکی HC-630 در شواهد این Run وجود ندارد؛ مبدأ هد، محورهای واقعی، ابعاد فیزیکی و عدم تکرار رسم تأیید نشده‌اند.

## تغییر تشخیصی این Commit
در `.github/workflows/build-windows.yml`:
- ProcessId و ExitCode بلافاصله پس از اتمام Setup ثبت می‌شوند.
- اگر log غایب باشد، SHA256 فایل اجرایی و رخدادهای Application Error/.NET Runtime/Windows Error Reporting در گزارش smoke ذخیره می‌شوند.
- نبود log همچنان FAILURE است؛ هیچ gate حذف یا تضعیف نشده است.

این تغییر فقط تشخیصی است و Installer را رفع‌شده اعلام نمی‌کند.

## اقدام بعدی
Windows Workflow جدید را بررسی و از `standalone-installer-smoke.txt` مقدار ExitCode و رخدادهای Application را برای تعیین علت واقعی Setup استخراج کن. سپس فقط Root Cause اثبات‌شده را اصلاح کن. PrintTicket Merge نیز با XML/HRESULT جدید ادامه یابد؛ تا پیش از اثبات علت، Production Schema تغییر نکند.

