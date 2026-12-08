# HOSACO HC-630 — وضعیت جاری مهندسی

آخرین بازبینی: 2026-12-08 20:55 UTC  
مخزن: https://github.com/ehsanahangar/hosaco  
شاخه: `hc630-standalone-driver-v1`

## Snapshot مخزن

- آخرین HEAD مشاهده‌شده پیش از این checkpoint: `dd722192d9836df24735458d754ee9950f91e2ff` — `ci: publish post-install printer properties screenshots separately`.
- PR شمارهٔ [#1](https://github.com/ehsanahangar/hosaco/pull/1) باز است؛ مبدأ `hc630-standalone-driver-v1` و مقصد `main` است.
- Run `48149743105` برای تصاویر post-install Printer Properties قبلاً موفق گزارش شده و Artifact `HOSACO-HC630-PostInstall-Printer-Properties-Screenshots` ساخته شده است.
- checkout محلی در اختیار این عامل نیست؛ وضعیت remote و CI از GitHub بررسی شده و clean بودن working tree محلی ادعا نمی‌شود.

## دامنهٔ محصول و اولویت قطعی کاربر

تمرکز اصلی پروژه، **Printer Properties / Printing Preferences پس از نصب درایور** است؛ نه صفحات یا تصاویر مراحل نصب.

بخش هدف باید پس از نصب از مسیر Windows Printer Properties/Printing Preferences در دسترس باشد و قابلیت‌های زیر را ارائه و واقعاً به Job چاپ منتقل کند:

1. تعریف و انتخاب اندازهٔ کاغذ، شامل Width/X و Length/Y؛
2. ساخت، ذخیره، و بازیابی Presetهای کاغذ؛
3. تنظیم فشار قلم؛
4. تنظیم سرعت حرکت/چاپ؛
5. پنجره‌های responsive با ارتفاع auto-detect/auto-fit؛
6. تغییر لحظه‌ای ابعاد صفحه و بازتاب آن در preview؛
7. پیش‌نمایش نهایی با نمایش ابعاد صفحه، محور X/Y، bounding box و خطوط خروجی؛
8. Decoder داخلی برای نمایش فایل/Job ارسالی و خروجی کامل خطوط؛
9. Debug overlay برای بررسی segmentها، pen up/down، duplicate احتمالی و warnings؛
10. ارسال کنترل‌شده از همان preview پس از تأیید کاربر؛
11. نمایش و Apply صحیح مقادیر در UI فارسی و انگلیسی؛
12. انتقال مقادیر Applyشده به DEVMODE/PrintTicket و سپس renderer/PDL.

تصاویر Installer معیار اصلی پذیرش UI نیستند. شواهد تصویری موردنیاز باید از **Printer Properties/Printing Preferences نصب‌شده** و صفحات Paper/Media، Preview/Decoder، Preset، Pressure و Speed تولید شوند.

## آخرین نتیجهٔ تأییدشده

Run `48126405832` تست `MediaPipelineTests` را با موفقیت گذراند. تست در مرز renderer بررسی می‌کند که:

- Custom `300 × 400 mm` به `12000 × 16000` واحد کنترلر تبدیل شود؛
- Default `63 × 100 mm` به `2520 × 4000` واحد کنترلر تبدیل شود؛
- X و Y جابه‌جا نشوند؛
- بازگشت مختصات در حالت `CurrentHeadRelative` با خروجی نسبی سازگار باشد.

Run `48149743105` خروجی تصویری post-install Printer Properties را منتشر کرده است. این تصاویر برای مرحله قبلی UI evidence هستند، اما طبق درخواست جدید کاربر باید مسیر Preview/Decoder/Editor داخلی نیز طراحی و پیاده‌سازی شود.

## وضعیت مسائل اصلی

| حوزه | وضعیت | شواهد/محدودیت |
|---|---|---|
| Printer Properties و Apply ابعاد | PASS محدود در CI ویندوز | Run `48109824361` مسیر Native UI و `PSN_APPLY` را تأیید کرد؛ انتقال end-to-end هنوز باز است. |
| Renderer custom media | PASS در تست کد | Run `48126405832`، مقادیر 300×400 و 63×100 در مرز renderer را assert کرد. |
| Post-install Properties screenshots | PASS محدود | Run `48149743105` Artifact جداگانه تولید کرد؛ تصاویر Installer معیار نیستند. |
| Responsive/Auto-height Properties | باز | باید در Property Sheet واقعی پیاده و با screenshot حداقل/عادی ثابت شود. |
| Live preview ابعاد | باز | تغییر Width/Length باید در لحظه canvas را تغییر دهد. |
| Decoder داخلی | باز | باید PDL/Job capture را به segment، bounding box، warnings و خطوط قابل نمایش تبدیل کند. |
| Debug overlay / internal editor | باز | نسخه اول inspect/preview/send است، نه CAD کامل. |
| Presetهای کاغذ | باز | ذخیره، انتخاب مجدد و انتقال به Job باید end-to-end آزموده شود. |
| Pressure | باز | باید از Property UI تا DEVMODE/PrintTicket و PDL ردیابی و assert شود؛ ارسال سخت‌افزاری بدون قرارداد ممنوع است. |
| Speed | باز | باید از Property UI تا DEVMODE/PrintTicket و PDL ردیابی و assert شود؛ ارسال سخت‌افزاری بدون قرارداد ممنوع است. |
| X/Y و Orientation | باز در سطح خروجی واقعی | renderer unit test پاس است؛ GDI/XPS capture و دستگاه واقعی باقی است. |
| PrintTicket Merge | باز | شکست تاریخی `0x80004005` هنوز Root Cause اثبات‌شده ندارد. |
| فارسی و RTL | PASS محدود | Fixture ساده موفق بوده؛ Cluster پیچیده و چاپ فیزیکی تأیید نشده‌اند. |
| Duplicate rendering و Origin | باز در سطح سخت‌افزار | بدون HC-630 واقعی تأییدشدنی نیست. |
| COM detection | باز | COM9، USB/PnP identity و Reconnect باید بررسی شوند. |
| Installer | پشتیبان، نه تمرکز UI | فقط برای تولید بستهٔ نصب قابل‌اعتماد، نصب/upgrade و دسترسی به Properties لازم است. تصاویر Installer خروجی مطلوب نیستند. |

## مسیر اجرایی تا بستهٔ قابل نصب

1. **Property-sheet inventory:** تمام فایل‌ها، dialogها، callbackها، resourceها و صفحات Paper/Media، Preview، Preset، Pressure و Speed را شناسایی کن.
2. **Responsive shell:** پنجره‌های Properties/Preferences را resize-aware و auto-height کن؛ layout کوچک/عادی و فارسی/انگلیسی باید تست شود.
3. **Canonical settings model:** Width/X، Length/Y، Preset، Pressure، Speed، Orientation، Origin و Preview state را در مدل واحد نگه دار.
4. **Live dimension update:** هر تغییر Width/Length باید بلافاصله preview canvas و trace داخلی را تغییر دهد؛ Apply فقط مرحلهٔ ذخیره باشد.
5. **Property-sheet contract:** تمام کنترل‌های Width/X، Length/Y، Preset، Pressure و Speed را به فیلدهای canonical و محدوده‌های معتبرشان نگاشت و مستند کن.
6. **Persistence:** ذخیره/بازیابی و Cancel/Apply را برای هر مقدار و Preset تست کن؛ Cancel نباید DEVMODE را تغییر دهد.
7. **DEVMODE boundary:** بعد از `PSN_APPLY`، DEVMODE عمومی و private را capture و مقادیر دقیق را assert کن.
8. **PrintTicket boundary:** تبدیل DEVMODE↔PrintTicket و حفظ Media/Pressure/Speed را تست کن؛ سپس `0x80004005` را با Ticket حداقلی ایزوله و رفع کن.
9. **GDI/XPS integration:** یک Job واحد از Property Sheet با مقادیر نامتقارن به هر دو مسیر GDI و XPS بفرست و canonical options ورودی renderer را ثبت کن.
10. **PDL decoder v1:** خروجی renderer/PDL را به segmentها، bounding box، pen up/down، pressure/speed events و warnings تبدیل کن.
11. **Preview/debug overlay:** خطوط، ابعاد، محور X/Y، origin، bounding box، duplicate warnings و خارج‌زدگی از صفحه را نمایش بده.
12. **Controlled send:** ارسال از preview فقط پس از تأیید کاربر و فقط به مسیر امن مجاز باشد؛ در CI Local File Port/capture استفاده شود.
13. **Installed Properties screenshots:** پس از نصب در CI ویندوز، مستقیماً Printer Properties/Printing Preferences را باز و از صفحات Paper/Media، Preview/Decoder، Pressure و Speed در حالت English/Persian و اندازهٔ عادی/فشرده screenshot بگیر.
14. **Port and queue:** COM enumeration، انتخاب دستی، هویت پایدار USB/PnP و Reconnect را بدون تغییر خودکار ناامن Queue تکمیل کن.
15. **Installer/package:** DLL و payload همسان، upgrade، uninstall، Queue creation، SHA256 و بازشدن Property Sheet نصب‌شده را تأیید کن.
16. **Release candidate:** Installer، Driver package، checksum، راهنمای نصب و Artifactهای Properties/Preview را تولید کن.
17. **Hardware acceptance:** اندازهٔ 63×100 و 300×400، X/Y، origin، duplicate lines، pressure، speed، فارسی و reconnect را روی HC-630 واقعی اجرا کن. بدون این مرحله نسخه فقط RC است، نه تأیید سخت‌افزاری نهایی.

## معیار خروجی تصویری

Artifact تصویری بعدی باید حداقل شامل این نماها باشد:

- Printer Properties/Printing Preferences، صفحهٔ اصلی Media/Paper؛
- Width/X و Length/Y با مقادیر Default 63×100؛
- Width/X و Length/Y با Custom 300×400؛
- تغییر لحظه‌ای ابعاد و تغییر preview canvas؛
- فهرست Presetها و انتخاب یک Preset ذخیره‌شده؛
- Pressure و Speed با حداقل/میانه/حداکثر معتبر یا وضعیت امن/غیرفعال مستند؛
- Preview/Decoder با خطوط واقعی decode‌شده، bounding box و ابعاد صفحه؛
- Debug overlay شامل segment direction و pen up/down؛
- حالت فارسی و انگلیسی؛
- پنجره در اندازهٔ عادی و حداقل اندازهٔ پشتیبانی‌شده؛
- نمای پس از Apply و بازکردن مجدد Properties برای اثبات persistence؛
- صفحهٔ تأیید ارسال به Local File Port یا مسیر سخت‌افزاری مجاز.

تصاویر Welcome، License، Progress یا Finish نصب به‌عنوان شواهد رابط هدف پذیرفته نمی‌شوند.

## محدودیت‌های اعلام موفقیت

- Build سبز معادل چاپ صحیح نیست.
- UI Apply معادل انتقال مقدار تا PDL نیست.
- Screenshot معادل عملکرد صحیح نیست و باید با trace و assertion همراه باشد.
- Preview بدون decoder واقعی معادل اثبات هندسه نیست.
- Send بدون مسیر ایمنی و تست سخت‌افزار واقعی نباید به دستگاه واقعی انجام شود.
- CI بدون دستگاه، سطح D را پوشش نمی‌دهد.
- تا پایان تست سخت‌افزار واقعی، خروجی باید `Release Candidate` نامیده شود.

## اقدام بعدی دقیق

فایل‌ها و callbackهای Property Sheet را ممیزی کن و اولین تغییر اجرایی را فقط روی **responsive shell + canonical live dimension state + preview placeholder قابل تست** انجام بده. این تغییر نباید ارسال فیزیکی یا فرمان سخت‌افزاری جدید اضافه کند. سپس در CI تصاویر Properties/Preview و trace تغییر لحظه‌ای ابعاد را تولید کن.
