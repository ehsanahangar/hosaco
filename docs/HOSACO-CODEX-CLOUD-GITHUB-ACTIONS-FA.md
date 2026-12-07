# راهنمای اجرای پایدار پروژه HOSACO با Codex و GitHub Actions

تاریخ ثبت: 2026-12-06  
مخزن: `ehsanahangar/hosaco`  
شاخه توسعه: `hc630-standalone-driver-v1`  
کانال گزارش: Email  
نوع گزارش: شروع اجرا + نتیجه نهایی

## 1) معماری اجرا

این پروژه دو مسیر مکمل دارد:

1. **Codex Cloud** برای مطالعه، تحلیل، تغییر سورس، آماده‌سازی اصلاحات و حفظ روند کار در محیط ابری OpenAI. این محیط مستقل از رایانه کاربر اجرا می‌شود و task فعال می‌تواند با خواب یا خاموش بودن رایانه ادامه یابد.
2. **GitHub Actions** برای build/test واقعی ویندوز روی runnerهای Windows؛ این مسیر مرجع آزمون WDK، Print Spooler، Unidrv/XPSDrv، OEM UI، نصب‌کننده و تست‌های Local File Port است.

چت ChatGPT به‌تنهایی موتور اجرای پس‌زمینه نیست. با قطع ارتباط چت، فقط taskای ادامه دارد که قبلاً در Codex Cloud شروع شده باشد یا workflowای که GitHub Actions اجرا کرده باشد.

## 2) محدودیت دسترسی فعلی Codex Cloud

طبق صفحه رسمی OpenAI با عنوان *Using Codex with your ChatGPT plan*، Codex معمولی در پلن Free وجود دارد، اما Codex Cloud در پلن Free/Go ارائه نمی‌شود و به پلن واجد شرایط مانند Plus، Pro، Business، Enterprise، Healthcare یا Education و نیز تنظیمات workspace بستگی دارد.

بنابراین تنظیمات این مخزن برای Codex آماده شده، اما ایجاد و Publish کردن Cloud Environment باید پس از دسترسی واجد شرایط در رابط Codex انجام شود؛ از این مخزن نمی‌توان Cloud Environment حساب را از راه دور provision کرد.

### پس از فعال بودن دسترسی Codex Cloud

1. Codex را در ChatGPT desktop یا وب باز کنید.
2. بخش Environments را باز و یک Environment جدید ایجاد کنید.
3. GitHub را متصل/انتخاب کنید و مخزن `ehsanahangar/hosaco` را برگزینید.
4. شاخه `hc630-standalone-driver-v1` را انتخاب کنید.
5. وابستگی‌های لازم برای تحلیل/تست‌های قابل‌حمل را آماده و Environment را Publish کنید.
6. taskها را روی همان Environment منتشرشده اجرا کنید و taskهای نیمه‌تمام را از همان task ادامه دهید.

هر task فضای کاری جداگانه دارد. تغییر مهم را فقط در فایل‌های موقت یا تغییرات commit‌نشده رها نکنید؛ Checkpoint و تغییرات معتبر باید در شاخه توسعه commit شوند. مستندات OpenAI می‌گوید وضعیت ذخیره‌شده VM معمولاً تا ۷ روز پس از آخرین turn یا resume قابل بازیابی است؛ این زمان، تضمین نگهداری تغییرات commit‌نشده نیست.

### محدودیت مهم محیط Cloud

محیط Codex Cloud جایگزین Windows runner نیست. حتی اگر آن محیط بتواند کد C++ یا تست قابل‌حمل را بررسی کند، نتیجه آن اثبات کارکرد Windows Print Spooler، WDK، صف V3/V4، OEM UI یا حرکت فیزیکی HC-630 نیست. این موارد فقط با GitHub Actions ویندوز و در نهایت آزمون کنترل‌شده روی دستگاه سنجیده می‌شوند.

## 3) راهنمای دائمی Codex داخل مخزن

فایل ریشه `AGENTS.md` قواعد دائمی پروژه را مشخص می‌کند؛ از جمله:
- فقط کار روی شاخه توسعه مگر با اجازه صریح؛
- خواندن Checkpoint و آخرین run قبل از تغییر؛
- عدم تکرار آزمون‌های قبلاً موفق بدون تغییر مسیر مرتبط؛
- حفظ مبدأ نسبی هد، قرارداد محور X/Y، جلوگیری از رسم دوگانه و رفتار media preset؛
- عدم استفاده از LibreCAD؛
- عدم خاموش کردن PrintTicket provider برای دور زدن GDI؛
- ثبت دقیق run، log، artifact و نتیجه در Checkpoint؛
- عدم اعلام Release نهایی تا عبور از همه gateهای لازم.

## 4) GitHub Actions و نگهداری نتایج

دو workflow اصلی فعلی حفظ شده‌اند:

| Workflow | مسئولیت |
|---|---|
| `HOSACO HC-630 Windows x64 validation` | build/test هسته، WDK، driver package، GDI/XPS/PrintTicket و نصب/صف |
| `HOSACO HC-630 V1.3.1.4 responsive UI and media preset Windows validation` | UI، media preset، upgrade و installer |

خروجی‌های آزمون با artifactهای GitHub Actions نگهداری می‌شوند. فایل‌ها و Checkpointها هم در Git شاخه توسعه باقی می‌مانند؛ artifactها جایگزین Checkpoint متنی و commit نیستند.

## 5) ایمیل شروع و پایان اجرا

Workflow اعلان ایمیل در شاخه پیش‌فرض `main` قرار گرفته تا رویدادهای workflowهای شاخه توسعه را دریافت کند. برای هر اجرای دو workflow اصلی:
- هنگام شروع اجرا (`in_progress`) ایمیل وضعیت RUNNING ارسال می‌شود.
- هنگام پایان (`completed`) ایمیل نتیجه SUCCESS / FAILURE / CANCELLED ارسال می‌شود.

این اعلان، log لحظه‌به‌لحظه یا تک‌تک stepها را ایمیل نمی‌کند؛ دو رویداد قابل‌اتکا، شروع و پایان هر workflow هستند.

### Secrets لازم

در GitHub به این مسیر بروید:

`https://github.com/ehsanahangar/hosaco/settings/secrets/actions`

در Repository secrets این مقادیر را تعریف کنید:

| Secret | مقدار |
|---|---|
| `HOSACO_SMTP_HOST` | آدرس SMTP سرویس ایمیل |
| `HOSACO_SMTP_PORT` | معمولاً `587` برای STARTTLS یا `465` برای SSL |
| `HOSACO_SMTP_USERNAME` | نام کاربری SMTP |
| `HOSACO_SMTP_PASSWORD` | App Password یا رمز اختصاصی SMTP |
| `HOSACO_EMAIL_TO` | آدرس دریافت‌کننده گزارش |
| `HOSACO_EMAIL_FROM` | اختیاری؛ فرستنده، در صورت خالی بودن از username استفاده می‌شود |

نمونه رایج Gmail: میزبان `smtp.gmail.com` و پورت `587`؛ برای حساب‌هایی که احراز هویت دومرحله‌ای دارند از App Password استفاده کنید، نه رمز اصلی حساب. هیچ رمز یا Secret را در چت، سورس یا Checkpoint قرار ندهید.

اگر Secrets تنظیم نشده باشند، workflow اعلان با Warning و وضعیت «Email not sent» خاتمه می‌یابد و workflow اصلی build را خراب نمی‌کند.

### آزمون ارسال ایمیل

پس از ساخت Secrets:
1. صفحه Actions مخزن را باز کنید.
2. workflow با نام `HOSACO email run notifications` را انتخاب کنید.
3. Run workflow را از شاخه `main` اجرا کنید و `test_email=true` بماند.
4. موفقیت ارسال در log همان run و ایمیل مقصد بررسی شود.

### ایمیل‌های بومی GitHub برای پایان اجرا

به `https://github.com/settings/notifications` بروید و در بخش System → Actions گزینه Email را فعال کنید. برای دریافت نتیجه موفق و ناموفق، گزینه «Only notify for failed workflows» را انتخاب نکنید. این قابلیت بومی GitHub فقط اعلان تکمیل را پوشش می‌دهد؛ ایمیل شروع اجرا از workflow اختصاصی SMTP بالا می‌آید.

## 6) سیاست حفظ و بازیابی

- Checkpoint معتبر و کد اصلاح‌شده را در شاخه `hc630-standalone-driver-v1` commit کنید.
- لینک run و artifact، SHA commit و وضعیت تست را در Checkpoint ثبت کنید.
- هر اصلاح جدید باید از آخرین Checkpoint شروع شود و فقط آزمون‌های متاثر را دوباره اجرا کند.
- شکست GDI/CUSTOMSIZE، عدم ثبت صف V4، تست RTL اجرا‌نشده و عدم آزمون مکانیکی را از PASSهای دیگر جدا گزارش کنید.
- نتیجه Local File Port را هرگز تأیید حرکت فیزیکی هد یا چاپ واقعی تلقی نکنید.
- هیچ انتشار، merge به main یا ارسال فرمان به دستگاه بدون اجازه صریح انجام نشود.
