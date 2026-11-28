اصلاح کامل گردش‌کار GitHub Actions برای HOSACO HC-630

این بسته از ریشه مخزن ساخته شده و باید روی فایل‌های موجود مخزن اعمال شود.

فایل‌های اصلاح‌شده:
- .github/workflows/build-windows.yml
  گردش‌کار کامل؛ تمام محتوای فایل قبلی را با این نسخه جایگزین کنید.
- driver-core/BUILD-HOSACO-PACKAGE.ps1
  نسخه اصلاح‌شده؛ مسیر WDK را از رجیستری ویندوز و مسیرهای استاندارد Windows Kits پیدا می‌کند.

محتویات ZIP را از ریشه مخزن استخراج و فایل‌ها را Commit کنید.
سپس از Actions گزینه Build HOSACO HC-630 (Windows x64) را اجرا کنید.

Runner: windows-2022
Actions: checkout@v6 و upload-artifact@v6
Build target: x64

توجه: موفقیت کامپایل به معنی امضای انتشار یا تأیید نصب نهایی درایور روی دستگاه نیست.
