# HOSACO HC-630 — بسته توسعه درایور Windows 11 x64 (v0.2)

## تأیید واقعی دستگاه
مربع 40×40 میلی‌متر با قلم روی HC-630 رسم شد. پورت COM7، تنظیمات 9600/8/N/1 و XON/XOFF و مقیاس 40 واحد/mm با همان تست تأیید شدند.

## محتویات
- `driver-core`: هسته پروتکل، تبدیل XPS Path به مختصات، تست‌ها، فیلتر native و قالب بسته v4.
- `HOSACO-XPS-Bridge`: ابزار آزمایشی تبدیل فایل XPS به فرمان HC-630، با پیش‌نمایش و تأیید صریح ارسال.
- `HOSACO-HC630-TestSquare.ps1`: تست فیزیکی مربع 40×40 تأییدشده.
- `ui-prototype`: پنل تنظیمات و ابزار CH341 نسخه اولیه.

## تست هسته
در Windows با CMake یا در Linux با CMake:
```powershell
cmake -S .\driver-core -B .\driver-coreuild
cmake --build .\driver-coreuild --config Release
ctest --test-dir .\driver-coreuild -C Release --output-on-failure
```

نتیجه آخرین اجرای محیط توسعه: 2 از 2 تست خودکار C++ موفق.

## ساخت بسته Windows
روی Windows 11 x64، Visual Studio 2022 و Windows SDK/WDK نصب‌شده:
```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\driver-core\BUILD-HOSACO-PACKAGE.ps1 -Configuration Release -Inf2CatOs 10_25H2_X64
```
اگر سیستم 24H2 است از `-Inf2CatOs 10_GE_X64` استفاده کنید؛ نسخه‌های قدیمی‌تر شناسه جداگانه Inf2Cat دارند.
پس از ساخت، DLL در `driver-core\package-templatemd64` و کاتالوگ در همان پوشه خواهد بود. CAT باید با گواهی معتبر امضا شود.

**وضعیت:** این بسته سورس توسعه و قالب نصب است، نه درایور نصب‌شدنی نهایی. فیلتر x64 در این محیط Linux با WDK کامپایل نشده و امضای کاتالوگ نیز تولید نشده است. پس از Build روی ویندوز باید خطاهای کامپایل/INF اصلاح و صف چاپ روی COM7 تست شود.

**محدودیت فعلی رندر native:** مسیرهای برداری XPS پردازش می‌شوند. متن Glyphs، تصاویر و منابع XPS پیچیده در فیلتر native فعلی رد می‌شوند؛ برای متن در ابزار XPS Bridge مسیر تبدیل WPF وجود دارد. تست چاپ واقعی از CorelDRAW، Illustrator و AutoCAD هنوز باید انجام شود.
