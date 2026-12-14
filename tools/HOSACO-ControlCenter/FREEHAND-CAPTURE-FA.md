# ثبت مسیر چاپ واقعی برنامه‌ها برای HOSACO HC-630

این ابزار برای گرفتن ورودی واقعی برنامه‌های Windows طراحی شده است. صف Capture موقت با همان درایور V3 و تنظیمات صف WinPrint / NT EMF 1.008 ساخته می‌شود؛ فقط پورت صف موقت به فایل محلی تغییر می‌کند. قالب واقعی فایل خام `.SPL` را باید از امضای محتوا تشخیص داد؛ در مسیر XPSDrv ممکن است فایل SPL یک بستهٔ XPS باشد و الزاماً EMF نباشد. صف اصلی، پورت COM و تنظیمات آن دست‌نخورده می‌مانند. هیچ فرمانی به دستگاه فیزیکی ارسال نمی‌شود.

## ۱) ساخت صف Capture

فایل `New-FreeHandCaptureQueue.ps1` را روی رایانه Windows 11 ذخیره کنید. PowerShell را با گزینه Run as Administrator باز کنید:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
```

برای FreeHand:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Setup -ApplicationName FreeHand
```

برای Illustrator:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Setup -ApplicationName Illustrator
```

## ۲) تثبیت ابعاد صف موقت قبل از چاپ

نام صف Capture را از خروجی Setup بردارید. پیش از باز کردن FreeHand یا Illustrator، اندازهٔ صف موقت را با ابزار پذیرش Windows 11 اعمال کنید. مثال برای آزمایش پایهٔ ۶۳×۱۰۰ میلی‌متر:

```powershell
$queue = 'HOSACO HC-630 (FreeHand Capture 20261214-080541)'
.\Run-PrinterProperties-Windows11.ps1 -QueueName $queue -MediaWidthMm 63 -FeedLengthMm 100
```

برای آزمون رول بلند، همان فرمان را با `-MediaWidthMm 123 -FeedLengthMm 4567` اجرا کنید. ادامه فقط زمانی مجاز است که فایل ZIP گزارش روی Desktop ساخته شود و داخل `windows11-launch-report.txt` و `printer-properties-runtime-test.txt` هر دو `RESULT: PASS` ثبت شده باشد. این کار ابعاد را در صف Capture اعمال و از DEVMODE ذخیره‌شدهٔ Windows بازخوانی می‌کند؛ پورت COM را باز نمی‌کند.

اسکریپت تنها زمانی ادامه می‌دهد که صف اصلی از همان درایور V3 و ترکیب WinPrint / NT EMF 1.008 استفاده کند. صف جدید همان درایور را دارد، اما خروجی آن به Local File Port متصل است. گزینه Keep Printed Jobs فقط روی صف موقت فعال می‌شود تا فایل‌های خام Windows Spool (`.SPL` و در صورت موجود بودن `.SHD`) کپی شوند. این پسوندها نوع محتوای داخلی را تضمین نمی‌کنند.

## ۳) چاپ آزمایشی

در برنامه، از File > Print صفی را انتخاب کنید که نام آن با یکی از این دو عبارت آغاز می‌شود:

- `HOSACO HC-630 (FreeHand Capture`
- `HOSACO HC-630 (Illustrator Capture`

در Properties > HOSACO Paper/Quality ابعاد X و Y را برای همان Job تنظیم کنید. در FreeHand یک مربع، دایره و خط مورب چاپ کنید. در Illustrator یک صفحهٔ برداری کوچک با مربع، دایره و خط مورب چاپ کنید.

برای هر برنامه فقط یک بار Print را اجرا کنید. این صف فایل محلی می‌سازد و از COM استفاده نمی‌کند.

## ۴) بررسی Capture

مسیر Session که هنگام Setup نمایش داده شد را به Check بدهید. نمونه برای FreeHand:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Check -SessionFile "$env:USERPROFILE\Desktop\HOSACO-FreeHand-Capture-YYYYMMDD-HHMMSS\FreeHand-Capture-Session.json"
```

نمونه برای Illustrator:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Check -SessionFile "$env:USERPROFILE\Desktop\HOSACO-Illustrator-Capture-YYYYMMDD-HHMMSS\Illustrator-Capture-Session.json"
```

اسکریپت فایل PRN (خروجی نهایی رندر، در صورت ایجاد)، فایل‌های خام SPL/SHD، رویدادهای PrintService و لاگ‌های تازهٔ HOSACO را ذخیره می‌کند. حتی اگر برنامه هیچ Jobی به صف نفرستد، گزارش PrintService را ذخیره می‌کند. اگر Job پیش از اجرای Check از فهرست صف حذف شده باشد، اما دقیقاً یک فایل SPL جدید از زمان Setup در پوشهٔ Spool ویندوز ایجاد شده باشد، آن فایل را با نام Unmapped نگه می‌دارد؛ اگر چند فایل جدید و مبهم باشند، از کپی‌کردن دادهٔ نامرتبط خودداری می‌کند. برای هر نشست فقط یک بار Print بزنید: چند Job ممکن است چند فایل SPL بسازد، درحالی‌که مسیر PRN یک فایل خروجی مشترک است و ممکن است فقط آخرین رندر را نگه دارد. نبودن PRN به‌تنهایی نتیجهٔ نهایی نیست و باید گزارش رویدادها و فایل خام بررسی شود.

## ۵) فایل‌هایی که باید ارسال شوند

تمام پوشهٔ Capture برنامهٔ مربوطه را ZIP کنید یا این موارد را بارگذاری کنید:

- `FreeHand-Job.prn` یا `Illustrator-Job.prn`، در صورت ایجاد شدن
- پوشهٔ `Raw-Spool` شامل `Job-*.SPL` و `Job-*.SHD`، در صورت ایجاد شدن
- `PrintService-Diagnostics.txt`
- پوشهٔ `HOSACO-Logs`، اگر ایجاد شده باشد
- فایل Session با پسوند JSON

فایل‌های PRN و SPL ممکن است حاوی محتوای طرح باشند؛ پیش از ارسال، مطمئن شوید اطلاعات محرمانه در آن‌ها وجود ندارد.

## ۶) پاک کردن صف موقت

پس از نگهداری یا ارسال فایل‌ها، با همان Session دستور Cleanup را اجرا کنید:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Cleanup -SessionFile "مسیر کامل فایل Session"
```

این کار فقط صف و پورت موقت Capture را حذف می‌کند و فایل‌های شواهد را نگه می‌دارد. صف اصلی و COM تغییر نمی‌کنند.
