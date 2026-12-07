# HOSACO HC-630 — XPS Render Filter Source

این پوشه مرحله نخست فیلتر native چاپ ویندوز را فراهم می‌کند. فیلتر `IXpsDocumentProvider` را از pipeline دریافت می‌کند، صفحات ثابت XPS را می‌خواند، `Path.Data` را به مسیرهای برداری تبدیل می‌کند و PDL تأییدشده HC-630 را در `IPrintWriteStream` می‌نویسد.

## محتویات
- `HOSACOFilter.cpp`: پیاده‌سازی COM filter، خواندن XPS FixedPage، تبدیل Pathها و نوشتن خروجی.
- `HOSACO-HC630-pipelineconfig.xml`: تنظیم ورودی/خروجی pipeline.
- `BUILD-WINDOWS-FA.txt`: نیازمندی‌ها و محدودیت‌های ساخت.

## محدودیت ضروری
این سورس هنوز در Windows 11 + WDK کامپایل نشده است؛ بنابراین DLL و بسته نصب‌کننده‌ای وجود ندارد. قبل از نصب باید پروژه Visual Studio/WDK، INF/manifest صحیح، تنظیم پورت و امضای بسته تکمیل شود. قابلیت‌های XPS غیرپشتیبانی‌شده عمداً با خطا متوقف می‌شوند، نه اینکه بی‌صدا حذف شوند.
