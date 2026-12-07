# چک‌پوینت رفع HRESULT 0x8007007B — HOSACO HC-630 V1.3.1
تاریخ: 2026-12-04
وضعیت: مسیر INF در سورس canonical شده و آزمون واقعی API نصب به Windows CI اضافه شده است؛ انتشار فقط پس از PASS این تست مجاز است.

## خطای گزارش‌شده
کاربر هنگام ثبت درایور و ساخت/بررسی صف HOSACO مقدار HRESULT 0x8007007B را دریافت کرده است؛ این کد به ERROR_INVALID_NAME اشاره می‌کند.
مسیر log کاربر: C:\ProgramData\HOSACO\HC-630\Logs\ControlCenter.log

## یافتهٔ سورس
سورس پیشین مسیر INF منتشرشده را در PowerShell با Join-Path و رشتهٔ ('INF\\' + 'oemNN.inf') می‌ساخت. در PowerShell، backslash در single-quoted string escape نیست؛ بنابراین دو backslash پشت سر هم به API می‌رسید. Test-Path می‌تواند چنین مسیری را resolve کند، ولی API ممکن است همان رشتهٔ خام را رد کند.
این نقص واقعی در ساخت مسیر است و با ERROR_INVALID_NAME سازگار است؛ هنوز برای نسبت‌دادن قطعی خطای کاربر به همین مورد، نتیجهٔ نصب API در CI و در صورت نیاز log کاربر لازم است.

## اصلاح انجام‌شده
- مسیر منتشرشده اکنون با Path.GetFullPath(Path.Combine(WindowsDirectory, "INF", publishedInf)) در C# ساخته می‌شود.
- فایل، canonical بودن و نبود separator تکراری پیش از فراخوانی API کنترل می‌شوند.
- مسیر INF، DriverName، Environment و flags در لاگ ثبت می‌شوند.
- HRESULT به Win32 code و پیام سیستمی decode می‌شود تا خطای بعدی مبهم نباشد.
- binding فعلی winspool.drv حفظ شده، چون نسخهٔ قبلی روی رایانهٔ کاربر با spoolss.dll خطای EntryPointNotFound داده و نسخهٔ جاری به API رسیده و HRESULT برگشتی دریافت کرده است.

## آزمون واقعی جدید
- Windows CI خود Setup تولیدشده را با --ci-file-install-test روی یک Local Port فایل موقت اجرا می‌کند.
- تست signed INF را stage می‌کند، API را صدا می‌زند، صف file-output مجزا را ایجاد و DriverName/PortName/PrintProcessor/Datatype را بررسی می‌کند.
- فقط صف و Port موقت همان CI در finally حذف می‌شوند.
- هیچ COM، SerialPort یا دستگاه فیزیکی باز/استفاده نمی‌شود؛ خروجی به فایل PRN موقت محدود است.
- نتیجهٔ تست در فایل INSTALL-API-TEST.txt بستهٔ release ثبت می‌شود. در صورت شکست، workflow نباید نسخهٔ release را upload کند.

## منابع فنی
https://learn.microsoft.com/en-us/windows/win32/printdocs/installprinterdriverfrompackage
https://learn.microsoft.com/en-us/openspecs/windows_protocols/ms-par/8c7c8847-8400-4a28-847f-b8a898b422d1

## محدودیت و ایمنی
- نسخهٔ V1.3.1 قبلی را دوباره اجرا نکنید.
- certificate و package ممکن است از تلاش قبلی در Windows کاربر باقی مانده باشند؛ بدون log شواهد، حذف یا reset دستی پیشنهاد نمی‌شود.
- COM9، serial write، motion test و چاپ فیزیکی ممنوع است.
- اگر API با مسیر canonical هم در CI شکست بخورد، ci-install-test.log و PrintService/Operational eventها بررسی می‌شوند؛ بدون شواهد فرضیهٔ بعدی مطرح نمی‌شود.
- log واقعی کاربر در صورت نیاز برای تحلیل نهایی لازم است.

## نتیجهٔ اجرای اول تست جدید پس از canonical کردن مسیر
- Run #47347207372 تا مرحلهٔ نصب بسته و یافتن INF پیش رفت؛ log مسیر سالم C:\Windows\INF\oem13.inf را نشان داد.
- آزمون پیش از فراخوانی API به‌علت escape نادرست شرط بررسی دو backslash در PowerShell متوقف شد؛ این failure متعلق به guard خود تست است، نه نتیجهٔ API نصب.
- guard اصلاح شد تا دو کاراکتر backslash را با String.Concat([char]92,[char]92) بسازد؛ اجرای بعدی باید به فراخوانی واقعی InstallPrinterDriverFromPackage برسد.


## یافتهٔ جدید پس از Run #23 — canonical INF به‌تنهایی کافی نبود
- Run #23: 47347768678، commit ee831acfa123867e08129f1afc3f025a78e9b630.
- مسیر ارسالی دقیقاً C:\Windows\INF\oem13.inf بود، فایل موجود بود و guard مسیر عبور کرد؛ بااین‌حال خود Install API هنوز 0x8007007B / ERROR_INVALID_NAME برگرداند.
- بنابراین مسیر تکراری علت کامل نیست و package release نشده است.
- مستند رسمی Microsoft می‌گوید UploadPrinterDriverPackage بسته را به print server driver store می‌فرستد و مسیر مقصد دقیق INF را در pszDestInfPath برمی‌گرداند؛ همان مسیر باید به InstallPrinterDriverFromPackage داده شود. نمونهٔ Chromium نیز ابتدا Upload و سپس Install را با همان dest path و environment=NULL فراخوانی می‌کند.
- اصلاح بعدی: پس از pnputil staging، Upload API با UPDP_SILENT_UPLOAD|UPDP_UPLOAD_ALWAYS (flags=3)، server=NULL و environment=NULL اجرا می‌شود؛ destination path بازگشتی ثبت و به Install API داده می‌شود. Install environment نیز NULL است تا print server local default را انتخاب کند.
- Windows CI preflight اکنون وجود Upload export در یکی از spoolss.dll/winspool.drv و وجود Install export در winspool.drv را بررسی می‌کند.
- تست واقعی API و queue file-capture همچنان release gate است؛ تا PASS کامل، Setup جدید تولید/آپلود نمی‌شود.
- منابع: https://learn.microsoft.com/en-us/windows/win32/printdocs/uploadprinterdriverpackage ؛ https://learn.microsoft.com/en-us/windows/win32/printdocs/installprinterdriverfrompackage ؛ https://chromium.googlesource.com/chromium/src/+/66.0.3359.158/cloud_print/virtual_driver/win/install/setup.cc


## آزمون جایگزین Add-PrinterDriver — موفق روی Windows runner
- Run تشخیصی: 47349798141، commit c2c0cafb3c293a023ec5e329c30cc7419620721d.
- مسیر InstallPrinterDriverFromPackage با وجود Upload API موفق، دوباره 0x8007007B داد؛ مسیر INF از پاسخ Upload API استخراج شده بود.
- مرحلهٔ تشخیصی پس از شکست، Add-PrinterDriver را با نام درایور، INF واقعی FileRepository و محیط Windows x64 اجرا کرد.
- Get-PrinterDriver ثبت‌شدن درایور را تأیید کرد؛ سپس یک Local Port موقت از نوع فایل ساخته شد و صف با PrintProcessor=WinPrint و Datatype=RAW ایجاد و با Get-Printer تأیید شد.
- نتیجه: **Add-PrinterDriver fallback — PASS**. صف و پورت موقت پس از تست پاک شدند؛ هیچ COM یا دستگاه فیزیکی استفاده نشد.
- اصلاح production: فقط در صورت Win32 error 123 از InstallPrinterDriverFromPackage، نصب‌کننده از Add-PrinterDriver با همان signed FileRepository INF استفاده می‌کند و سپس ثبت درایور را دوباره query می‌کند. خطاهای دیگر fatal می‌مانند.
- تست release gate اکنون به‌طور صریح یکی از دو حالت S_OK مستقیم یا fallback تأییدشده را در log لازم دارد؛ صرف exit code صفر کافی نیست.

---

## نتیجهٔ نهایی اصلاح و اعتبارسنجی نصب — Windows CI Run #26

**وضعیت: PASS — بستهٔ جایگزین V1.3.1 ساخته، آزمون نصب API/فالبک پاس و Artifact آپلود شد.**

- Run: 47350534679 — https://github.com/ehsanahangar/hosaco/actions/runs/47350534679
- Commit: d7a69fe94a33efbf2b94288702b42f649c9a044e
- Artifact ID: 15848253603 — HOSACO-HC630-V1.3.1-Windows-x64
- Artifact SHA-256: 5c4a150f163280078ac1f5875d084532eb46f25d9a1443065549e5cef0b3b2a6
- Distribution ZIP SHA-256: e8fc3c6f0b000770f910118727976b4223eb1e50644e8aad95c0c697b85f30c1
- Setup EXE SHA-256: ae7e380be6c9917ddde0a230c3727a14626ca7bea260188b3888654f77909dbf
- HOSACOUI.dll SHA-256: 4de75aeb41283fd556d8374b4b811ba48e954e184436e6772098b19e53e57069

### نتیجهٔ تست نصب واقعی
- PnPUtil بستهٔ امضاشده را stage کرد.
- UploadPrinterDriverPackage مسیر دقیق INF را در FileRepository برگرداند.
- InstallPrinterDriverFromPackage روی Windows runner همچنان HRESULT 0x8007007B / Win32 123 داد.
- fallback شرطی Add-PrinterDriver با همان signed FileRepository INF اجرا شد.
- Get-PrinterDriver ثبت موفق درایور HOSACO HC-630 Independent V1.2 را تأیید کرد.
- صف موقت HOSACO با پورت فایل PRN ساخته و بررسی شد:
  - Driver: HOSACO HC-630 Independent V1.2
  - Port: D:\a\_temp\HOSACO-V1.3.1-Installer-API-Smoke.prn
  - PrintProcessor: WinPrint
  - Datatype: RAW
- مرحلهٔ diagnostic fallback پس از شکست، Skip شد چون تست اصلی installer مسیر fallback را اجرا و با موفقیت تأیید کرده بود.
- تمام ۱۸ مرحلهٔ اصلی workflow موفق شدند؛ screenshots دوازده‌گانهٔ Control Center، ساخت ZIP و upload نیز PASS شدند.

### کنترل فایل تحویلی
- outer CI artifact با SHA-256 بالا دریافت و با GitHub digest تطبیق داده شد؛ unzip -t بدون خطا بود.
- Distribution ZIP داخلی نیز unzip -t موفق داشت.
- SHA-256 فایل Setup و HOSACOUI.dll با SHA256SUMS.txt داخل توزیع تطبیق داده شدند.
- راهنمای فارسی، BUILD-REPORT و INSTALL-API-TEST داخل ZIP وجود دارند.
- Setup یک PE32+ x86-64 executable است.

### مرز ادعا
این تست روی Windows Server 2022 x64 runner با صف Local Port فایل‌محور انجام شد؛ ثابت می‌کند ثبت درایور و ساخت صف در آن محیط از مسیر fallback موفق است. این معادل نصب روی رایانهٔ خاص کاربر، بارگذاری زندهٔ همهٔ صفحات native در FreeHand، یا چاپ فیزیکی نیست.
امضای گواهی self-signed آزمایشی است، WHQL یا تجاری نیست. GDI هنوز محدودیت تاریخی Form Feed-only از Run #378 دارد و به‌عنوان رفع‌شده اعلام نمی‌شود.
هیچ COM، SerialPort، COM9 یا دستگاه فیزیکی باز/استفاده نشد و هیچ فرمان حرکتی ارسال نشد.
