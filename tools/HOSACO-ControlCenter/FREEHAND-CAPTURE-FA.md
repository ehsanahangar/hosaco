# ثبت مسیر چاپ واقعی برنامه‌ها برای HOSACO HC-630

این ابزار برای گرفتن ورودی واقعی برنامه‌های Windows طراحی شده است. صف Capture موقت، با همان درایور V3 و مسیر WinPrint / NT EMF 1.008 ساخته می‌شود؛ فقط پورت آن به یک فایل محلی تغییر می‌کند. صف اصلی، پورت COM و تنظیمات چاپگر فعلی دست‌نخورده می‌مانند. هیچ فرمانی به دستگاه فیزیکی ارسال نمی‌شود و هد حرکت نمی‌کند.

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

اسکریپت تنها زمانی ادامه می‌دهد که صف اصلی از همان درایور V3 و ترکیب WinPrint / NT EMF 1.008 استفاده کند. صف جدید همان درایور را دارد، اما خروجی آن به Local File Port متصل است. گزینه Keep Printed Jobs فقط روی صف موقت فعال می‌شود تا فایل خام EMF ویندوز (.SPL و در صورت موجود بودن .SHD) کپی شود.

## ۲) چاپ آزمایشی

در برنامه، از File > Print صفی را انتخاب کنید که نام آن با یکی از این دو عبارت آغاز می‌شود:

- `HOSACO HC-630 (FreeHand Capture`
- `HOSACO HC-630 (Illustrator Capture`

در Properties > HOSACO Paper/Quality ابعاد X و Y را برای همان Job تنظیم کنید. در FreeHand یک مربع، دایره و خط مورب چاپ کنید. در Illustrator یک صفحهٔ برداری کوچک با مربع، دایره و خط مورب چاپ کنید.

برای هر برنامه فقط یک بار Print را اجرا کنید. این صف فایل محلی می‌سازد و از COM استفاده نمی‌کند.

## ۳) بررسی Capture

مسیر Session که هنگام Setup نمایش داده شد را به Check بدهید. نمونه برای FreeHand:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Check -SessionFile "$env:USERPROFILE\Desktop\HOSACO-FreeHand-Capture-YYYYMMDD-HHMMSS\FreeHand-Capture-Session.json"
```

نمونه برای Illustrator:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Check -SessionFile "$env:USERPROFILE\Desktop\HOSACO-Illustrator-Capture-YYYYMMDD-HHMMSS\Illustrator-Capture-Session.json"
```

اسکریپت فایل PRN، فایل‌های خام SPL/SHD، رویدادهای PrintService و لاگ‌های تازهٔ HOSACO را ذخیره می‌کند. حتی اگر برنامه هیچ Jobی به صف نفرستد، گزارش PrintService را ذخیره می‌کند. اگر Job پیش از اجرای Check از فهرست صف حذف شده باشد، اما دقیقاً یک فایل SPL جدید از زمان Setup در پوشهٔ Spool ویندوز ایجاد شده باشد، آن فایل را با نام Unmapped نگه می‌دارد؛ اگر چند فایل جدید و مبهم باشند، از کپی‌کردن دادهٔ نامرتبط خودداری می‌کند. نبودن PRN به‌تنهایی نتیجهٔ نهایی نیست و باید گزارش رویدادها و فایل خام بررسی شود.

## ۴) فایل‌هایی که باید ارسال شوند

تمام پوشهٔ Capture برنامهٔ مربوطه را ZIP کنید یا این موارد را بارگذاری کنید:

- `FreeHand-Job.prn` یا `Illustrator-Job.prn`، در صورت ایجاد شدن
- پوشهٔ `Raw-Spool` شامل `Job-*.SPL` و `Job-*.SHD`، در صورت ایجاد شدن
- `PrintService-Diagnostics.txt`
- پوشهٔ `HOSACO-Logs`، اگر ایجاد شده باشد
- فایل Session با پسوند JSON

فایل‌های PRN و SPL ممکن است حاوی محتوای طرح باشند؛ پیش از ارسال، مطمئن شوید اطلاعات محرمانه در آن‌ها وجود ندارد.

## ۵) پاک کردن صف موقت

پس از نگهداری یا ارسال فایل‌ها، با همان Session دستور Cleanup را اجرا کنید:

```powershell
& "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Cleanup -SessionFile "مسیر کامل فایل Session"
```

این کار فقط صف و پورت موقت Capture را حذف می‌کند و فایل‌های شواهد را نگه می‌دارد. صف اصلی و COM تغییر نمی‌کنند.
