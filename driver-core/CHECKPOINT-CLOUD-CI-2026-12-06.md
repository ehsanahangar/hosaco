# Checkpoint — اجرای پایدار Codex / GitHub Actions / Email

تاریخ: 2026-12-06  
مخزن: `ehsanahangar/hosaco`  
شاخه توسعه: `hc630-standalone-driver-v1`  
HEAD پیش از ثبت این Checkpoint: `f5787439800ba7905c969332ff69aef9775fa3d8`

## وضعیت دروازه‌های فنی هنگام ثبت

- Windows driver run `47685638827` روی commit `b2dbb4459732fc1bd169eb21301848646c06fd7c`: **FAIL** در گام نهایی؛ پیام نهایی گزارش کرد که نه V4 و نه مسیر کامل V3 XPSDrv WPF/XPS به‌همراه GDI pass نشده‌اند.
- در همان run، job ساخت هسته/تست‌های خودکار موفق شد؛ job native driver نیز ساخت بسته، build و verifier افزونه OEM UI و چند مرحله تشخیصی را اجرا کرد، اما گیت نهایی چاپ شکست خورد. به‌علت شکست gate، آزمون نصب/چاپ standalone و PathClip که به شرط V3 pipeline وابسته‌اند، اجرا نشدند.
- artifact تشخیصی GDI: https://github.com/ehsanahangar/hosaco/actions/runs/47685638827/artifacts/16002064404
- artifact بستهٔ driver: https://github.com/ehsanahangar/hosaco/actions/runs/47685638827/artifacts/16001939630
- UI/installer run `47685638858` روی commit `b2dbb4459732fc1bd169eb21301848646c06fd7c`: **SUCCESS**؛ این موفقیت، اثبات عبور از گیت کامل GDI/چاپ یا تأیید فیزیکی دستگاه نیست.
- commit شاخه در زمان ممیزی `f5787439800ba7905c969332ff69aef9775fa3d8` بود؛ run شکست‌خورده فوق روی commit قبلی `b2dbb44...` اجرا شده است. بنابراین تغییرات کامل matrix تشخیصی نهایی که در commit `f578...` به workflow اضافه شده، باید در run بعدی مستقلاً بررسی شود.
- این runها از Local File Port روی runner استفاده می‌کنند؛ هیچ‌کدام حرکت فیزیکی HC-630 یا صحت مکانیکی محل توقف هد را اثبات نمی‌کنند.

## وضعیت آماده‌سازی اجرای پایدار

1. فایل ریشه `AGENTS.md` در شاخه توسعه ایجاد شد تا Codex قبل از هر task قواعد پروژه، preflight، انتخاب تست، ثبت Checkpoint و محدودیت‌های ایمنی را بخواند.
2. راهنمای عملیاتی `docs/HOSACO-CODEX-CLOUD-GITHUB-ACTIONS-FA.md` ایجاد شد.
3. ایمیل‌رسانی در شاخه پیش‌فرض `main` با workflow جداگانه `.github/workflows/notify-hosaco-email.yml` و script `.github/scripts/send_hosaco_email.py` آماده شد.
4. اعلان ایمیل روی رویداد `in_progress` و `completed` دو workflow اصلی شاخه `hc630-standalone-driver-v1` تعریف شده است.
5. SMTP secrets هنوز توسط مالک مخزن ثبت نشده‌اند؛ تا زمان تنظیم آن‌ها ایمیلی واقعاً ارسال نمی‌شود. Workflow در نبود Secrets هشدار می‌دهد و build اصلی را fail نمی‌کند.
6. طبق شرایط پلن فعلی حساب Free، Codex Cloud قابل ایجاد نیست. فایل‌های repo برای Codex آماده‌اند، اما انتشار Cloud Environment نیازمند پلن واجد شرایط و اقدام در رابط Codex است.

## کارهای باز — به‌ترتیب

1. آخرین run کامل Windows روی HEAD جدید پس از commit این Checkpoint را بررسی کن تا مشخص شود matrix جدید PrintTicket واقعاً اجرا شده است.
2. گزارش و DLLهای variantهای `PT-IID-ON/OFF`، `NoPrivateFeature`، `NoPageMediaSize`، `NoMutation` و `DefaultSnapshot` را با callbackها و GDI probes تطبیق بده؛ variant تشخیصی را راه‌حل production تلقی نکن.
3. شکست V3 GDI/CUSTOMSIZE و ثبت نشدن V4 queue را مستقل از هم ریشه‌یابی کن؛ provider را فقط بر اساس HRESULT/log واقعی اصلاح کن، نه با خاموش کردن آن.
4. به‌محض فعال شدن مسیر V3 XPS لازم، وجود فایل‌های `XPS-Persian-RTL.fixture.xps` و `XPS-Persian-RTL.pdl` را بررسی کن. تا وقتی artifact و گام PASS وجود ندارد، RTL را تأییدنشده ثبت کن.
5. پس از عبور CI از gateهای نرم‌افزاری، آزمون کنترل‌شدهٔ فیزیکی با قلم (نه تیغ) روی HC-630 لازم است؛ شروع از محل واقعی هد، محور X/Y، جهت متن، طول Feed و عدم بازگشت ناخواسته به صفر بررسی شود.

## سیاست حفظ

این فایل و Checkpointهای پیشین را حذف یا بازنویسی نکن. در هر milestone یک بخش تاریخ‌دار جدید اضافه کن و SHA commit، run ID، نتیجه، log/artifact و گام بعد را ثبت کن. صرفاً به تاریخچه چت تکیه نکن.


## ثبت نتیجهٔ راه‌اندازی اجرای پایدار — 2026-12-06، 18:48 UTC

- commit مستندات و AGENTS: `0b3caca1867328212dbe6ddf6daf21f3d4ee7006`.
- در پی این commit، Windows workflow به‌صورت خودکار روی همین HEAD اجرا شد: [run 47687372986](https://github.com/ehsanahangar/hosaco/actions/runs/47687372986). در زمان ثبت این بخش هنوز `in_progress` بود؛ نتیجهٔ نهایی آن عمداً پیش‌بینی نشده است.
- تست event ایمیل برای رویداد شروع همین Windows run به‌صورت خودکار آغاز شد: [notifier run 47687381406](https://github.com/ehsanahangar/hosaco/actions/runs/47687381406). Job موفق شد، اما log صریحاً نشان داد Secrets SMTP هنوز تعریف نشده‌اند و ایمیلی ارسال نشد. این یک **PASS در اجرای notifier و تشخیص نبود Secrets** است، نه PASS ارسال ایمیل.
- رویداد پایان اجرای UI پیشین نیز یک notifier run جداگانه در صف ایجاد کرد: `47687451117`. این موضوع نشان می‌دهد listener رویداد workflow_run روی main فعال است؛ ارسال واقعی همچنان منتظر Secrets است.
- برای جلوگیری از اجرای مجدد Windows build صرفاً با تغییرات متنی Checkpoint، مسیر `driver-core/CHECKPOINT-CLOUD-CI-2026-12-06.md` به `paths-ignore` همان workflow افزوده شد. خود فایل workflow نیز از قبل در `paths-ignore` است؛ بنابراین این commit فقط Checkpoint و filter را تغییر می‌دهد و نباید build جدیدی ایجاد کند.
- workflow notifier در `main` قرار دارد چون workflowهای `workflow_run` باید روی شاخه پیش‌فرض موجود باشند. ایمیل‌ها بر دو event سطح workflow یعنی `in_progress` و `completed` تکیه دارند؛ ایمیل ریزگزارش هر step طراحی نشده است.
- Codex Cloud provision نشده است: پلن فعلی Free واجد دسترسی Codex Cloud نیست. AGENTS و راهنمای مخزن آماده‌اند تا پس از دسترسی واجد شرایط، محیط روی branch توسعه Publish شود.

### گام بعدی
1. نتیجهٔ run `47687372986` و artifactهای matrix جدید PrintTicket را بررسی و سپس همین Checkpoint را با نتیجهٔ واقعی تکمیل کن.
2. Secrets SMTP را در تنظیمات Repository ثبت کن و workflow `HOSACO email run notifications` را با `test_email=true` اجرا کن؛ تا آن زمان Email کانال پیکربندی‌شده اما ارسال واقعی غیرفعال است.
3. در صورت دسترسی به پلن واجد شرایط، Codex Cloud Environment را روی `ehsanahangar/hosaco` و شاخه `hc630-standalone-driver-v1` ایجاد و Publish کن.
