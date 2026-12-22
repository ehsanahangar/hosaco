# HOSACO HC-630 — درایور مستقل چاپ ویندوز x64

**وضعیت پروژه: در حال تعمیر و اعتبارسنجی؛ نسخهٔ نهایی تأیید نشده است.**  
آخرین به‌روزرسانی: ۲۲ دسامبر ۲۰۲۶

HOSACO HC-630 یک Windows Print Driver مستقل است. مسیر محصول از Windows Print Spooler و فیلتر بومی XPS به PDL دستگاه می‌رسد؛ Inkcut و ابزارهای واسط ارسال مستقیم COM جزو Runtime محصول نیستند.

## نقطهٔ شروع توسعه

- شاخهٔ توسعه: `hc630-standalone-driver-v1`
- مبنای معماری مستقل: `driver-core/`
- اصلاح هندسهٔ Clip در شاخهٔ جداگانهٔ `fix/hc630-filled-outline-clipping` و PR شمارهٔ ۲ قرار دارد؛ هنوز Draft است و نباید با نسخهٔ نهایی یکی گرفته شود.
- شاخهٔ `main` مقصد مستقیم تغییرات توسعه نیست.

## اسناد مرجع

1. [چک‌لیست اجرایی و تایملاین](docs/engineering/HC630-EXECUTION-TODO-FA.md) — وضعیت زندهٔ مراحل؛ پس از عبور از معیار پذیرش هر مرحله تیک می‌خورد.
2. [نقشهٔ راه پروژه](docs/ROADMAP-HC630-FA.md) — اولویت‌ها و معیارهای فنی.
3. [چک‌پوینت کامل پروژه](driver-core/PROJECT-CHECKPOINT-FA.md) — تاریخچهٔ تصمیم‌ها، تست‌ها و شواهد.
4. [تنظیمات Printer Properties تأییدشده](driver-core/CHECKPOINT-PRINTER-PROPERTIES-APPROVED-FA.md) — چهار صفحهٔ پذیرفته‌شده.
5. [الزامات انتشار](driver-core/FINAL-RELEASE-REQUIREMENTS-FA.md) — معیارهای لازم برای تحویل.

## معماری و اجزای فعال

- `driver-core/src/`: پروتکل، تبدیل XPS و هندسه.
- `driver-core/windows-filter/`: فیلتر بومی چاپ.
- `driver-core/windows-ui/`: رابط Native Printer Properties و Preview شماتیک.
- `driver-core/tests/`: تست‌های پروتکل، هندسه، رسانه و فونت.
- `tools/HOSACO-ControlCenter/`: Control Center و ابزارهای تشخیص/اعتبارسنجی.
- `.github/workflows/build-windows.yml` و `.github/workflows/build-controlcenter.yml`: workflowهای اصلی CI.

## قراردادهای ثابت

- در حالت عادی X عرض رول و Y طول تغذیه است؛ فقط Rotation صریح ۹۰ درجه می‌تواند محور را جابه‌جا کند.
- شروع Job نسبت به موقعیت واقعی فعلی Head است؛ reset خودکار به `PA0,0` یا machine zero مجاز نیست.
- Preview داخل Properties در حال حاضر شماتیک رسانه/جانمایی است؛ نباید آن را پیش‌نمایش واقعی artwork معرفی کرد.
- Speed و Force تا تأیید پروتکل و محدودهٔ ایمن غیرفعال می‌مانند.
- CI فقط از Local File Port استفاده می‌کند. COM واقعی، از جمله COM9، و حرکت دستگاه بدون اجازهٔ صریح کاربر ممنوع است.
- Build سبز، نصب روی Runner یا File-Port capture به معنی تأیید چاپ فیزیکی نیست.

## وضعیت انتشار

هیچ installer فعلی به‌عنوان نسخهٔ نهاییِ اصلاح‌شده تأیید نشده است. کاربر پس از V1.6.6 گزارش کرده که تغییر محسوسی در مشکلات قبلی مشاهده نشده؛ بنابراین V1.6.6 پاسخ نهایی محسوب نمی‌شود. ساخت installer جدید فقط پس از عبور مراحل و دروازه‌های ثبت‌شده در [چک‌لیست اجرایی](docs/engineering/HC630-EXECUTION-TODO-FA.md) انجام می‌شود.
