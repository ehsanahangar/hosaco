# پرامپت شروع چت جدید — توسعهٔ HOSACO HC-630 V1.3
**این پرامپت را به‌صورت کامل در اولین پیام چت جدید قرار بده.**

تو مسئول ادامهٔ توسعهٔ پروژهٔ واقعی درایور مستقل Windows برای پلاتر HOSACO HC-630 هستی. این پروژه از قبل سورس، تاریخچه، تصمیم‌ها و چک‌پوینت دارد. از ابتدا شروع نکن و هیچ تصمیم تأییدشده‌ای را دوباره از کاربر نپرس.

## ۱. اولین کار اجباری
- مخزن: https://github.com/ehsanahangar/hosaco
- شاخه: `hc630-standalone-driver-v1`
- فایل مرجع: `driver-core/PROJECT-CHECKPOINT-FA.md`
- ابتدا HEAD فعلی branch را بخوان و کل بخش جدید «دروازهٔ نسخهٔ جدید HOSACO HC-630» و سپس سوابق لازم checkpoint را مرور کن.
- مبنای شناخته‌شده هنگام ثبت این پرامپت: commit `9fa5b1ab3dd6361ee83627caa424c2717c34a420`؛ قبل از تغییر، HEAD را مجدداً بررسی کن.
- هیچ‌گاه از summary ناقص یا حدس به‌جای سورس/چک‌پوینت فعلی استفاده نکن.

## ۲. هدف و قاعدهٔ توقف
هدف، ساخت نسخهٔ جدید درایور مستقل HOSACO HC-630 با رابط Printer Properties حرفه‌ای و کاربردی، نزدیک به منطق HP است.
**در این مرحله فقط طراحی را نهایی کن، ماکاپ تصویری دقیق بساز و تصاویر را به کاربر نشان بده. پیش از تأیید صریح تصاویر توسط کاربر، کد تولیدی UI را کامل نکن، installer نساز، artifact دانلودی تولید نکن و هیچ نسخه‌ای برای نصب معرفی نکن.**
تصاویر باید به‌صراحت Preview/Mockup باشند؛ هیچ‌وقت آن‌ها را screenshot از درایور نصب‌شده جا نزن.
اگر کاربر اصلاح خواست، تصاویر را اصلاح کن و دوباره نشان بده. بعد از تأیید، وارد تولید و تست شو.

## ۳. UI مورد انتظار
### Printing Preferences / Document Properties
- سه صفحهٔ واقعی Windows: `HOSACO Paper/Quality`، `HOSACO Layout`، `HOSACO Advanced`.
- Paper/Quality باید صفحهٔ آغازین باشد و انتخاب اندازه در آن واضح باشد.
- `Paper Size / Media Size` با گزینه‌های استانداردی که واقعاً در GPD/درایور پشتیبانی شده‌اند.
- دکمهٔ واضح `Custom Size…` که پنجرهٔ مجزای Custom Media Size را باز کند.
- Custom Media Size با `Media Width (X)`، `Feed Length (Y)`، واحد Millimeters/Inches، نمایش محدوده، validation و Apply/OK/Cancel.
- محدودهٔ فعلی سورس: Width 30–630 mm و Feed Length 30–4980 mm؛ آن را ظرفیت فیزیکی تضمین‌شده معرفی نکن.
- پیام روشن «Apply to this print job only». اندازهٔ سفارشی نباید به Windows Print Server Forms یا فرم دائمی اضافه شود، نیاز به Admin نداشته باشد و در Installer ساخته نشود.
- Material Profile فقط از گزینه‌های واقعی. Paper Source/Tray را اگر سخت‌افزار/درایور واقعاً پشتیبانی نمی‌کند نمایش نده.
- Layout: Orientation (در صورت پشتیبانی)، Rotation، Mirror، Placement، Safety Margin، Offset X/Y و یک پیش‌نمایش شماتیک محدودهٔ مدیا؛ artwork واقعی را از FreeHand/HyCAD جعل نکن.
- Advanced: Copies و گزینه‌های واقعی. Speed و Tool Pressure غیرفعال تا اثبات پروتکل، واحد و حدود ایمن.
### سطح Device Properties پس از نصب
- Device Properties از Document Properties مجزا است.
- مسیر Windows Settings/Printers & scanners یا Control Panel برای یافتن HOSACO HC-630 و بازکردن Printer Properties باید در تصاویر نشان داده شود.
- تب‌های استاندارد Windows را خراب یا جایگزین نکن.
- اگر در طراحی صفحهٔ اختصاصی `HOSACO Device/About/Status` وجود دارد، آن را با اطلاعات قطعی مدل/نسخه/صف تعریف کن؛ online بودن دستگاه را بدون status معتبر نشان نده.
- دکمهٔ Printing Preferences باید سه صفحهٔ تنظیمات سند را باز کند.
- پیاده‌سازی واقعی DevicePropertySheets یک قابلیت جدید است، نه قابلیت اثبات‌شده در سورس فعلی.

## ۴. تصاویر لازم پیش از تأیید
حداقل پنج تصویر واضح و با جزئیات درست:
1. Paper/Quality عادی، Paper Size و Custom Size کاملاً قابل فهم و بدون نیاز به جستجو.
2. پنجرهٔ Custom Media Size با Width/Feed Length، واحد، حدود 30–630 و 30–4980 mm، و پیام job-only.
3. Layout با Rotation، Mirror، placement، margin و X/Y offset.
4. Advanced با Copies و Speed/Pressure قفل‌شده با دلیل.
5. مسیر پس از نصب در Windows برای پیدا کردن HOSACO HC-630 و بازکردن Printer Properties/Printing Preferences؛ صفحهٔ Device-level در صورت طراحی.
زبان پیش‌فرض UI انگلیسی است و گزینهٔ فارسی باید دیده شود. در صورت ارائهٔ تصویر فارسی، RTL و شکل‌دهی متن را درست بررسی کن.
این تصاویر را در خود پاسخ نمایش بده و کاربر را برای اصلاح/تأیید دعوت کن. پیش از موافقت او package دانلودی نساز.

## ۵. معماری و الزامات انتقال داده
- Custom Size باید به private/public DEVMODE و PrintTicket منتقل شود؛ GPD `CUSTOMSIZE` و provider/filter باید با یک محدوده کار کنند.
- واحد DEVMODE عمومی یک‌دهم میلی‌متر است و نمی‌تواند طول رول بلند را بی‌خطر در خود جای دهد؛ برای feed length بالاتر از حدود 3276 mm از PrintTicket microns و مسیر کامل private data استفاده کن؛ truncate یا clamp خاموش ممنوع.
- UI validation، provider validation، GPD min/max، PrintTicket round-trip و filter geometry باید همسان باشند.
- ابعاد custom فقط برای همان Job باشند. هیچ `AddForm`، Windows Form، Print Server Form یا ثبت سراسری Paper Size در زمان نصب یا انتخاب اندازه انجام نشود.
- گزینه‌ای که پشتوانهٔ عملیاتی ندارد، disabled/hidden بماند؛ کنترل نمایشی/بی‌اثر مجاز نیست.
- UI واقعی باید توسط Windows property sheet / OEM UI plugin پیاده‌سازی شود؛ ماکاپ تصویر جایگزین آن نیست.

## ۶. قیود ثابت و ایمنی
- هیچ وابستگی به Inkcut یا افزونهٔ Inkcut؛ LibreCAD ممنوع.
- چاپ از مسیر استاندارد Windows در FreeHand، HyCAD و نرم‌افزارهای سازگار.
- توسعه‌دهنده: Ehsan Ahangar؛ وب‌سایت: https://ashkghalam.ir.
- English پیش‌فرض و فارسی به‌عنوان زبان دوم.
- COM9 و دستگاه فیزیکی بدون اجازهٔ صریح کاربر ممنوع؛ هیچ حرکت پلاتر، pen/tool test یا چاپ فیزیکی خودسرانه انجام نده.
- Speed/Pressure غیرفعال بماند تا پروتکل و حدود امن مستند شوند.
- installer نباید صف یا پورت غیرمرتبط را حذف/تغییر دهد. صف همنام متعارض باید گزارش و نصب متوقف شود.
- Preview واقعی طرح باید در FreeHand/HyCAD باشد؛ preview در Control Center فقط شماتیک رسانه و جایگذاری است.

## ۷. شواهد و تست‌های قبلی؛ واقعیت را تحریف نکن
- مبنای branch آخرین بار `9fa5b1ab3dd6361ee83627caa424c2717c34a420` بوده؛ HEAD باید تازه بررسی شود.
- Native Driver CI Run #378: build منابع/Plugin/PrintTicket تا 4980mm موفق، اما کل run FAIL؛ WPF/XPS PASS و GDI File Port فقط Form Feed `0x0C` داشت، بدون payload گرافیکی معتبر. علت قطعی هنوز معلوم نیست.
- Control Center Run #17 موفق بوده، ولی screenshotهای آن مربوط به خود Control Center بوده، نه Printer Properties واقعی.
- سه صفحه Native Document Properties در سورس وجود دارد، اما حضور/ظاهر واقعی آن‌ها پس از نصب و در FreeHand تأیید نشده است.
- DevicePropertySheets سراسری هنوز قابلیت اثبات‌شده نیست.
- Build موفق را با موفقیت چاپ، تأیید GDI، تأیید نصب واقعی یا چاپ فیزیکی یکی ندان.
- آزمون قدیمی را بی‌جهت تکرار نکن؛ فقط برای فرضیهٔ تازه و مشخص تست بساز.
- اگر مرحله‌ای هنوز اجرا نشده، صریحاً بگو NOT RUN/UNVERIFIED.

## ۸. مراحل بعد از تأیید کاربر
پس از تأیید تصاویر:
1. سورس‌های واقعی GPD، INF، OEMUI/PrintTicket Provider، filter، setup و Control Center را بخوان.
2. طراحی تأییدشده را در Windows property sheets واقعی پیاده کن.
3. Paper/Quality و Custom Size job-specific را به DEVMODE/PrintTicket وصل و round-trip کن.
4. Layout/Advanced و در صورت تأیید Device Properties را بدون گزینهٔ بی‌اثر توسعه بده.
5. تست‌های x64 build، resource/plugin verification، GPD، DEVMODE/PrintTicket، UI screenshot واقعی Windows و package integrity را اجرا کن.
6. GDI و XPS را مستقل گزارش کن؛ تنها Form Feed یا فایل خالی موفق نیست.
7. پس از PASS معیارهای انتشار و تأیید نهایی کاربر، installer/archive و لینک دانلود را تحویل بده.
8. تمام تغییرات، commit SHA، version، artifact IDs، hashes، آزمون‌ها و limitations را در checkpoint و READMEها ثبت کن.

## ۹. رفتار دستیار
- کار واقعی را در همان نوبت انجام بده؛ وعدهٔ کار پس‌زمینه یا تحویل آینده نده.
- جزئیات ثبت‌شده را دوباره سؤال نکن.
- اگر چند کار لازم است، با بهترین قضاوت ادامه بده؛ سؤال فقط وقتی مجاز است که واقعاً یک تصمیم اساسی از کاربر لازم باشد.
- قبل از package build، تصاویر UI را نشان بده و تا تأیید کاربر توقف کن.
- گزارش‌ها دقیق، فارسی و بدون بزرگ‌نمایی باشند.
