# HOSACO HC-630 — هسته و مسیر چاپ ویندوز

## تأیید سخت‌افزاری
- USB-Serial CH341 روی COM7
- 9600 / 8 / None / 1 / XON-XOFF
- مقیاس کنترلر: 40 واحد به‌ازای هر میلی‌متر
- مربع 40×40 میلی‌متر با قلم روی دستگاه واقعی رسم شد.

## اجزای توسعه
- `src/`: تولید فرمان، ارتباط سریال Win32، پردازش مسیر XPS و تبدیل مختصات.
- `tests/`: تست‌های پروتکل و هندسه.
- `windows-filter/`: فیلتر COM/XPS x64 برای Windows Print Pipeline و Solution ویژوال استودیو.
- `package-template/`: قالب INF/GPD/manifest و راهنمای ساخت بسته v4.
- `../HOSACO-XPS-Bridge/`: ابزار توسعه برای تبدیل فایل XPS به فرمان و پیش‌نمایش/ارسال کنترل‌شده.

## تست‌های قابل اجرا
```powershell
cmake -S . -B build
cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
```

## وضعیت واقعی
هسته C++ و تست‌های پورتابل در محیط توسعه ساخته و اجرا شده‌اند. فیلتر COM ویندوز و بسته v4 هنوز باید با Visual Studio 2022 + Windows SDK/WDK روی Windows x64 کامپایل، امضا و روی صف چاپ آزمایش شوند. فیلتر فعلاً اسناد چندصفحه‌ای را صریحاً رد می‌کند تا رفتار تعویض صفحه و مبدأ هر صفحه روی دستگاه واقعی تأیید شود. تا آن زمان، این سورس را درایور نصب‌شدنی نهایی معرفی نمی‌کنیم.

نسخه فعلی فیلتر native مسیرهای برداری XPS را پردازش می‌کند؛ Glyphs، تصاویر، براش‌های تصویری، Path.Data مبتنی بر resource، مسیرهای دارای Clip/OpacityMask/Opacity غیر از 1، StrokeDashArray (چه به‌صورت attribute و چه property-element) و فرم property-element برای Data/Transform را صریحاً رد می‌کند تا خروجی ناقص یا هندسهٔ خارج از ناحیهٔ دید به دستگاه نرود. ابزار PowerShell XPS Bridge مسیرهای متنی را نیز از طریق WPF به هندسه تبدیل می‌کند، اما آن هم باید روی XPS واقعی تولیدشده از CorelDRAW/Illustrator/AutoCAD آزمایش شود.
