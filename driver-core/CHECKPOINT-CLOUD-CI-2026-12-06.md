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
