# گرفتن فایل چاپ واقعی FreeHand برای بررسی HOSACO HC-630

این آزمون یک صف موقت و مستقل می‌سازد تا خروجی خود FreeHand در فایل ذخیره شود. صف اصلی HOSACO، پورت COM و تنظیمات چاپگر فعلی دست‌نخورده می‌مانند. فرمانی به دستگاه فیزیکی فرستاده نمی‌شود و هد حرکت نمی‌کند.

## ۱) آماده‌سازی صف Capture

فایل New-FreeHandCaptureQueue.ps1 را روی رایانه Windows 11 ذخیره کنید. PowerShell را با گزینه Run as Administrator باز کنید و اجرا کنید:

    Set-ExecutionPolicy -Scope Process Bypass -Force
    & "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Setup

اسکریپت فقط وقتی ادامه می‌دهد که صف اصلی از همان درایور V3 و ترکیب WinPrint / NT EMF 1.008 استفاده کند. صف جدید، همان درایور و همان نوع Spool را دارد اما به‌جای COM به یک فایل محلی وصل می‌شود. همچنین گزینهٔ Keep Printed Jobs را فقط روی صف موقت فعال می‌کند تا فایل خام EMF ویندوز (.SPL و در صورت موجود بودن .SHD) پس از چاپ قابل کپی باشد؛ صف اصلی تغییری نمی‌کند.

در پایان، نام صف Capture، مسیر فایل .prn و مسیر فایل FreeHand-Capture-Session.json روی صفحه نمایش داده می‌شوند.

## ۲) گرفتن یک نمونه از FreeHand

1. یک طرح ساده شامل مربع، دایره و یک خط مورب باز کنید.
2. از File > Print وارد تنظیمات چاپ شوید.
3. صفی را انتخاب کنید که نام آن با HOSACO HC-630 (FreeHand Capture شروع می‌شود.
4. در Properties > HOSACO Paper/Quality عرض X و طول تغذیه Y را برای همان آزمون تنظیم کنید.
5. فقط یک بار چاپ کنید.

در این مرحله فایل .prn روی دیسک ذخیره می‌شود و هیچ خروجی به پورت COM واقعی نمی‌رود.

## ۳) بررسی اینکه فایل دریافت شده است

مسیر Session را که هنگام Setup نمایش داده شد وارد کنید:

    & "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Check -SessionFile "$env:USERPROFILE\Desktop\HOSACO-FreeHand-Capture-YYYYMMDD-HHMMSS\FreeHand-Capture-Session.json"

خروجی باید PASS، اندازه فایل و SHA-256 را نشان دهد. اگر Windows فایل خام Job را نگه داشته باشد، اسکریپت آن را در پوشهٔ Raw-Spool کنار فایل PRN کپی می‌کند. فایل .SPL دادهٔ خام چاپ قبل از تبدیل نهایی درایور است و برای تشخیص اینکه FreeHand خطوط را به شکل Stroke یا Fill فرستاده، بسیار مهم‌تر از PRN نهایی است.

## ۴) ارسال برای تحلیل

این دو مورد را در همین گفتگو بارگذاری کنید:

- فایل FreeHand-Job.prn (خروجی نهایی HP-GL)
- فایل Raw-Spool/Job-*.SPL (ورودی خام EMF ویندوز؛ در صورت ایجاد شدن)
- فایل Raw-Spool/Job-*.SHD (اطلاعات Job؛ در صورت ایجاد شدن)
- فایل ZIP که با Collect-PrintDiagnostics.ps1 ساخته می‌شود.

فایل PRN محتوای ترسیم شما را دارد؛ پیش از ارسال، مطمئن شوید اطلاعات محرمانه‌ای در طرح نیست.

## ۵) پاک‌کردن صف موقت پس از پایان آزمون

پس از اینکه فایل را نگه داشتید یا ارسال کردید:

    & "$env:USERPROFILE\Downloads\New-FreeHandCaptureQueue.ps1" -Action Cleanup -SessionFile "$env:USERPROFILE\Desktop\HOSACO-FreeHand-Capture-YYYYMMDD-HHMMSS\FreeHand-Capture-Session.json"

این کار فقط صف و پورت موقت Capture را حذف می‌کند؛ فایل PRN و Session را نگه می‌دارد و صف اصلی/COM را تغییر نمی‌دهد.
