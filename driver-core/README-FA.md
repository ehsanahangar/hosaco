# HOSACO HC-630 — درایور مستقل چاپگر ویندوز

این پوشه سورس درایور چاپگر مستقل HC-630 را دارد. هدف این است که برنامه‌های برداری از مسیر عادی Print ویندوز، چاپگر **HOSACO HC-630** را انتخاب کنند و فیلتر native درایور مسیرهای برداری را به فرمان‌های دستگاه تبدیل کند. Inkcut در زمان چاپ لازم نیست و افزونهٔ Inkcut جزو بستهٔ نصب نیست.

## معماری

- `src/HosacoProtocol.*`: ساخت فرمان‌های اختصاصی HC-630.
- `src/XpsGeometry.*`: تجزیه و تخت‌سازی هندسه‌های مسیر XPS.
- `src/XpsJobConverter.*`: تبدیل مسیرهای صفحه به PDL دستگاه و اعمال مرزهای رسانه.
- `windows-filter/HOSACOFilter.cpp`: فیلتر رندر XPS بومی ویندوز؛ ورودی XPS و خروجی جریان PDL.
- `package-template/`: INF، GPD، manifest، pipeline configuration و اسکریپت نصب صف.
- `tests/XpsPipelineSmoke/`: آزمون چاپ برداری WPF/XPS و Win32 GDI از مسیر عادی ویندوز، با کپچر خروجی در پورت فایل محلی و بدون اتصال به COM.

## پروتکل سخت‌افزاری ثبت‌شده

- CH341 USB-Serial
- 9600 baud، 8 data bits، no parity، 1 stop bit، XON/XOFF
- DTR و RTS غیرفعال
- 40 واحد کنترلر به‌ازای هر میلی‌متر
- یک مربع 40×40 میلی‌متر با قلم روی دستگاه واقعی رسم شده است.

این آزمایش فقط همان توالی و مقیاس را تأیید می‌کند؛ تأیید همهٔ اندازه‌ها، سرعت‌ها، فشار ابزار یا تیغه نیست.

## وضعیت ساخت و اعتبارسنجی

- هستهٔ C++ و تست‌های پروتکل/هندسه در CI ساخته و اجرا می‌شوند.
- DLL فیلتر XPS و بستهٔ V4 x64 با WDK ساخته و امضا می‌شوند.
- GPDCheck و ثبت بسته در Driver Store در Windows Server CI اجرا می‌شوند.
- آزمون ساخت صف و آزمون نهایی چاپ عادی GDI/XPS هنوز در حال تکمیل‌اند. موفقیت ساخت DLL یا ثبت Driver Store به‌تنهایی اثبات نمی‌کند که برنامهٔ طراحی می‌تواند خروجی نهایی را چاپ کند.
- پشتیبانی متن XPS از نوع Glyphs، تصویر Raster، Brush/Resource و اسناد چندصفحه‌ای هنوز کامل نیست؛ فیلتر در این موارد fail-closed عمل می‌کند.

## ساخت محلی

در Windows x64 با Visual Studio 2022 و WDK/Windows SDK:

```powershell
.driver-coreBUILD-HOSACO-PACKAGE.ps1 -Configuration Release
```

برای آزمون هسته:

```powershell
cmake -S .driver-core -B .uild -A x64
cmake --build .uild --config Release
ctest --test-dir .uild -C Release --output-on-failure
```

برای نصب تمیز صف جدید، اسکریپت `package-template/Install-HOSACO-Queue.ps1` وجود دارد. این اسکریپت صف هم‌نام موجود را تغییر یا حذف نمی‌کند. برای ارتقای صف موجود تا زمانی که مسیر جداگانهٔ ارتقای امن اعتبارسنجی نشده است، از آن استفاده نکنید.

هدف سازگاری بسته Windows 8، 8.1، 10 و 11 x64 است؛ اجرای CI فعلی به‌تنهایی جایگزین نصب واقعی روی هر نسخهٔ ویندوز و تست برنامه‌های CorelDRAW، Illustrator و AutoCAD نیست.
