
# HOSACO HC-630 — درایور مستقل چاپ ویندوز x64

**وضعیت: توسعهٔ نسخهٔ 1.4.0 برای تحویل نهایی ادامه دارد؛ Artifact نهایی هنوز منتشر نشده است.**

هدف ساخت Windows Print Driver مستقل برای HOSACO HC-630 است تا از مسیر عادی Print در CorelDRAW، Illustrator، AutoCAD، FreeHand و برنامه‌های مشابه قابل استفاده باشد. Inkcut جزو محصول یا Runtime نصب نیست.

## مشخصات
- Driver Identity: **HOSACO HC-630 Independent V1.2 / production V3 XPSDrv**
- Setup / Control Center: **1.4.0 در حال توسعه**
- توسعه‌دهنده: **Ehsan Ahangar**
- وب‌سایت: https://ashkghalam.ir
- زبان پیش‌فرض English؛ دکمهٔ فارسی با RTL برای متن فارسی
- شاخه: hc630-standalone-driver-v1

## امکانات هدف Print Studio
رابط Native HOSACO به Windows Document Properties / Printing Preferences متصل می‌شود. تنظیمات هر Job از DEVMODE/PrintTicket به فیلتر XPS می‌رسند:
- عرض رول X و طول/Feed Y
- margin و ناحیهٔ امن
- مبدأ و offset مستقل X/Y
- rotation، placement (Start edge / Center / Fit) و Mirror
- Material profile و preview رسانه/مبدأ/جانمایی

پیش‌نمایش Preferences قاب رسانه است، نه خود artwork؛ برای تصویر واقعی سند از Print Preview برنامهٔ مبدأ استفاده شود. Speed/Pressure تا تأیید پروتکل HC-630 غیرفعال می‌مانند.

## نتایج اعتبارسنجی
- Run #360 روی Commit 7c032257f9f2b2a6211b8850e1a4a29cd235f782: سه تست ProtocolTests، XpsGeometryTests و XpsDirectWriteFontTests با موفقیت PASS شدند.
- Run #359 روی Commit 63059ad6c5c2a3ed2908a0d17d4f461ab7aa7cb0: Build/Sign فیلتر XPS، Build/Verify افزونه Native Printing Preferences و رفت‌وبرگشت DEVMODE/PrintTicket موفق شدند.
- Run #360 باید Build/Verify نسخهٔ جدید PageMediaSize، GPDCheck، نصب صف ایزوله و smoke چاپ را تکمیل کند.
- این نسخه هنوز Artifact نهایی 1.4.0 ندارد و برای تحویل نهایی تأیید نشده است.

## ایمنی و حفظ صف‌ها
- CI فقط NUL/Local File Port دارد؛ COM واقعی باز نمی‌شود و فرمان حرکتی ارسال نمی‌شود.
- صف‌های موجود و غیرمرتبط دست‌نخورده می‌مانند؛ PortName، PrintProcessor=winprint و Datatype=RAW تغییر نمی‌کنند.
- COM9 مسدود است.
- تست فیزیکی احتمالی فقط با رضایت صریح کاربر و قلم نصب‌شده، بدون تیغه، انجام می‌شود.
- امضای CI با گواهی Self-Signed است و WHQL/گواهی تجاری نیست. Windows 10/11 x64 هدف CI است؛ Windows 8/8.1 هنوز تأیید نشده‌اند.

## مسیرهای اصلی
- driver-core/windows-ui/: OEM UI و PrintTicket Provider
- driver-core/windows-filter/: فیلتر XPS و خواندن تنظیمات Job
- driver-core/src/: پروتکل، هندسه و تبدیل Job
- driver-core/package-template/: INF/GPD و بستهٔ نصب
- driver-core/tests/: آزمون‌های خودکار
- tools/HOSACO-ControlCenter/: نصب‌کننده و Control Center
- driver-core/PROJECT-CHECKPOINT-FA.md: checkpoint و نقطهٔ دقیق ادامه

## آخرین CI
- Run #360: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- Run #359: https://github.com/ehsanahangar/hosaco/actions/runs/47262891489

پیش از ادامه، checkpoint، HEAD شاخه و آخرین Actions را بخوانید. هر Gate موفق باید همان موقع با SHA، شمارهٔ Run و نام تست در checkpoint ثبت شود تا دوباره‌کاری نشود.
