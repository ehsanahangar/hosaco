
# HOSACO HC-630 — درایور مستقل چاپ ویندوز x64

**وضعیت: توسعهٔ نسخهٔ 1.4.0 برای تحویل نهایی ادامه دارد؛ Artifact نهایی هنوز منتشر نشده است.**

هدف، ساخت Windows Print Driver مستقل برای HC-630 است تا از پنجرهٔ عادی Print در CorelDRAW، Illustrator، AutoCAD و FreeHand قابل استفاده باشد. Inkcut جزو Runtime محصول نیست.

## مشخصات
- Driver Identity: **HOSACO HC-630 Independent V1.2 / production V3 XPSDrv**
- Setup / Control Center در حال توسعه: **1.4.0**
- توسعه‌دهنده: **Ehsan Ahangar**
- وب‌سایت: https://ashkghalam.ir
- زبان پیش‌فرض English؛ دکمهٔ فارسی و RTL برای متن فارسی
- شاخه: hc630-standalone-driver-v1

## امکانات HOSACO Print Studio
رابط OEM UI بومی در Windows Document Properties / Printing Preferences قرار می‌گیرد و تنظیمات همان Job را از DEVMODE/PrintTicket به فیلتر می‌دهد: عرض و طول رول، margin، مبدأ و offset X/Y، rotation، Start edge/Center/Fit و Mirror. پیش‌نمایش پنجره رسانه/مبدأ/جانمایی را نشان می‌دهد؛ preview واقعی artwork از Print Preview برنامهٔ مبدأ می‌آید. Speed/Pressure تا اثبات پروتکل و محدودهٔ امن HC-630 قفل می‌ماند.

## اعتبارسنجی
- Run #360، SHA 7c032257f9f2b2a6211b8850e1a4a29cd235f782: سه تست هسته PASS شده‌اند.
- در همان Run، WDK/SDK restore، فیلتر build/sign، OEM UI build/verify، ساخت Setup self-contained، GPDCheck، بسته‌های تشخیصی و ساخت Installer V3 همگی PASS شده‌اند.
- مرحلهٔ جاری Run #360: ثبت native driver و ساخت queue؛ مراحل نصب/File Capture و smoke نهایی هنوز باقی است.
- Run #359، با وجود PASS شدن Build/Sign و OEM UI Verify، در gate نهایی Smoke چاپ FAIL شد؛ بنابراین انتشار نهایی محسوب نمی‌شود.

## ایمنی
- CI فقط NUL/Local File Port است؛ COM واقعی باز نمی‌شود و هیچ فرمان حرکتی ارسال نمی‌شود.
- صف‌های غیرمرتبط، PortName، PrintProcessor=winprint، Datatype=RAW و COM9 دست‌نخورده می‌مانند.
- تست فیزیکی فقط با رضایت صریح و قلم نصب‌شده، بدون تیغه، مجاز است.
- امضای CI Self-Signed است، نه WHQL/تجاری؛ Windows 10/11 هدف اعتبارسنجی هستند و Windows 8/8.1 هنوز تأیید نشده‌اند.

## آخرین CI
- Run #360: https://github.com/ehsanahangar/hosaco/actions/runs/47263175382
- Run #359: https://github.com/ehsanahangar/hosaco/actions/runs/47262891489
- checkpoint و نقطهٔ ادامه: driver-core/PROJECT-CHECKPOINT-FA.md
