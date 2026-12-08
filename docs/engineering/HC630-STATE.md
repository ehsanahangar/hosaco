# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-08 17:05 UTC  
مخزن: https://github.com/ehsanahangar/hosaco  
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن

- HEAD بررسی‌شده: `abed6253dc877fade1b31dd3db213fbdab203728` — `test(driver-ui): decode OEM runtime trace as UTF-16LE`.
- PR شمارهٔ [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است؛ مبدأ `hc630-standalone-driver-v1` و مقصد `main` است.
- checkout محلی در اختیار این عامل نیست؛ وضعیت شاخه، فایل‌ها، Commitها و Checkها از GitHub بررسی شده‌اند و clean بودن working tree محلی ادعا نمی‌شود.

## آخرین نتیجهٔ تأییدشده

Check اجرای [48109824361](https://github.com/ehsanahangar/hosaco/actions/runs/48109824361) با نام `Build, upgrade-test and capture Windows native printer UI` برای Commit `abed6253dc877fade1b31dd3db213fbdab203728` با نتیجهٔ **SUCCESS** تمام شد.

این نتیجه موارد زیر را تأیید می‌کند:

- اسکریپت آزمون UI، فایل `OEMUI-runtime.log` را که بدون BOM و به‌صورت UTF-16LE نوشته می‌شود، صریحاً با `Encoding.Unicode` می‌خواند.
- مسیر آزمون Native Printer UI و Apply ابعاد سفارشی در محیط Windows CI از gate عبور کرده است.
- خطای قبلیِ از دست رفتن رکوردهای `PSM_CHANGED` و `PSN_APPLY` بر اثر تفسیر اشتباه بایت‌های NUL در اسکریپت آزمون برطرف شده است.

این نتیجه موارد زیر را **تأیید نمی‌کند**:

- اعمال هندسهٔ 300×400 میلی‌متر در PDL یا خروجی فیزیکی؛
- درستی محور X/Y روی دستگاه واقعی؛
- مبدأ فیزیکی هد؛
- نبود خطوط تکراری روی HC-630؛
- موفقیت عمومی PrintTicket Merge/Validate؛
- تشخیص پایدار COM9 و Reconnect؛
- نصب نهایی و همسانی DLL نصب‌شده با payload؛
- چاپ سخت‌افزاری فارسی و RTL.

## وضعیت مسائل اصلی

| حوزه | وضعیت | شواهد/محدودیت |
|---|---|---|
| Native UI و Apply ابعاد سفارشی | PASS در CI ویندوز | Check `147631476235` در Run `48109824361` موفق؛ تست سخت‌افزار نیست. |
| ابعاد واقعی چاپ | باز | موفقیت UI انتقال هندسه تا PDL و دستگاه را ثابت نمی‌کند. |
| X/Y و Orientation | باز | نیازمند Artifact هندسی و سپس تست دستگاه است. |
| Origin و موقعیت هد | باز | فرمان Home/Reset بدون قرارداد پروتکل نباید افزوده شود. |
| Duplicate rendering | باز در سطح سخت‌افزار | تست فیزیکی انجام نشده است. |
| فارسی و RTL | PASS محدود | Fixture سادهٔ قبلی موفق بود؛ Clusterهای پیچیده و چاپ فیزیکی تأیید نشده‌اند. |
| PrintTicket Merge | باز | شکست تاریخی `0x80004005` هنوز Root Cause اثبات‌شده ندارد. |
| COM detection | باز | COM9، هویت پایدار USB/PnP و Reconnect نیازمند بررسی‌اند. |
| Installer/DLL | باز | نتیجهٔ جدید UI معادل تأیید نصب نهایی، DriverStore یا SHA256 نیست. |

## تغییرات اخیر مرتبط

- `f617a38` تا `7a188b5`: اصلاح شناسایی property sheet، اعلان تغییر pending و فعال‌شدن Apply در CPSUI.
- `f4975e1`: ضمیمه‌کردن OEM runtime trace برای نتایج Apply.
- `abed625`: خواندن صریح OEM runtime trace به‌صورت UTF-16LE در آزمون UI.

## اولویت بعدی

1. Artifact اجرای `48109824361` را نگه‌داری و مقادیر واقعی ثبت‌شدهٔ X/Y در `PSN_APPLY` را با DEVMODE/PrintTicket خروجی مقایسه کن.
2. یک capture قابل‌تحلیل اضافه کن که اندازهٔ Job را بعد از Apply در مرز GDI/XPS و پیش از تولید PDL ثبت کند.
3. Default و Custom 300×400 را فقط بر اساس marker یا اندازهٔ فایل مقایسه نکن؛ ابعاد canonical و transform نهایی را در Artifact ثبت و assert کن.
4. پس از اثبات انتقال ابعاد تا renderer، PrintTicket Merge `0x80004005` را با XML حداقلی و مستقل ایزوله کن.
5. سطح D را تا زمان دسترسی به HC-630 انجام‌شده اعلام نکن.
