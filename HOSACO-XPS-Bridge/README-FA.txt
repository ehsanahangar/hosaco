HOSACO HC-630 — XPS Vector Bridge (مرحله واسط چاپ)

این ابزار فایل XPS/OXPS خروجی از نرم‌افزارهای طراحی را به فرمان‌های برداری HC-630 تبدیل می‌کند.

پیش‌نیاز:
- Windows 11 x64
- Windows PowerShell 5.1 در حالت STA
- اجزای WPF/XPS ویندوز (PresentationCore / ReachFramework)
- CH341 روی COM7 یا پورت انتخابی

روش استفاده:
1) در CorelDRAW / Illustrator / AutoCAD گزینه Print را باز کنید.
2) چاپگر Microsoft XPS Document Writer را انتخاب و فایل XPS/OXPS ذخیره کنید.
3) Windows PowerShell را باز کنید و به پوشه این ابزار بروید.
4) پیش‌نمایش:
   powershell.exe -STA -ExecutionPolicy Bypass -File .\HOSACO-XPS-Plot.ps1 -InputFile "C:\Path\job.oxps"
5) فقط پس از بررسی ابعاد و آماده‌سازی قلم، تیغه خارج، کاغذ و حالت Online:
   powershell.exe -STA -ExecutionPolicy Bypass -File .\HOSACO-XPS-Plot.ps1 -InputFile "C:\Path\job.oxps" -Send
6) در پاسخ به تأیید، فقط کلمه SEND را وارد کنید.

گزینه‌ها:
-PortName COM7
-UnitsPerMm 40
-MarginMm 10
-MaxDeviceWidthMm 630
-MaxPageLengthMm 5000

محدودیت‌های نسخه فعلی:
- این ابزار یک پل آزمایشی XPS به COM است، نه هنوز بسته نصب درایور چاپگر.
- مسیرهای برداری و متن‌های XPS (Glyphs) استخراج می‌شوند؛ تصاویر رستری، براش‌ها و برخی قابلیت‌های پیشرفته صفحه به مسیر برش تبدیل نمی‌شوند.
- تبدیل منحنی‌ها به قطعات خطی با تلورانس 0.25 DIP انجام می‌شود.
- تست دستگاه واقعی تا این لحظه فقط روی مربع 40x40 mm تأیید شده است. پیش از استفاده با تیغه یا کار بزرگ، با قلم و کاغذ تست کنید.
- مختصات صفحه به‌صورت 1:1 و با حاشیه تنظیم‌شده تبدیل می‌شوند؛ جهت محور و محدوده رسانه باید با چند تست دیگر اعتبارسنجی شود.
