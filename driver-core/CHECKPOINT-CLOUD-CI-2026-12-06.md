# Checkpoint — اجرای پایدار Codex / GitHub Actions / Email

تاریخ: 2026-12-06  
مخزن: `ehsanahangar/hosaco`  
شاخه توسعه: `hc630-standalone-driver-v1`  
HEAD پیش از ثبت این Checkpoint: `f5787439800ba7905c969332ff69aef9775fa3d8`

## وضعیت دروازه‌های فنی هنگام ثبت

- Windows driver run `47685638827` روی commit `b2dbb4459732fc1bd169eb21301848646c06fd7c`: **FAIL** در گام نهایی؛ پیام نهایی گزارش کرد که نه V4 و نه مسیر کامل V3 XPSDrv WPF/XPS به‌همراه GDI pass نشده‌اند.
- در همان run، job ساخت هسته/تست‌های خودکار موفق شد؛ job native driver نیز ساخت بسته، build و verifier افزونه OEM UI و چند مرحله تشخیصی را اجرا کرد، اما گیت نهایی چاپ شکست خورد. به‌علت شکست gate، آزمون نصب/چاپ standalone و PathClip که به شرط V3 pipeline وابسته‌اند، اجرا نشدند.
- artifact تشخیصی GDI: https://github.com/ehsanahangar/hosaco/actions/runs/47685638827/artifacts/16002064404
- artifact بستهٔ driver: https://github.com/ehsanahangar/hosaco/actions/runs/47685638827/artifacts/16001939630
- UI/installer run `47685638858` روی commit `b2dbb4459732fc1bd169eb21301848646c06fd7c`: **SUCCESS**؛ این موفقیت، اثبات عبور از گیت کامل GDI/چاپ یا تأیید فیزیکی دستگاه نیست.
- commit شاخه در زمان ممیزی `f5787439800ba7905c969332ff69aef9775fa3d8` بود؛ run شکست‌خورده فوق روی commit قبلی `b2dbb44...` اجرا شده است. بنابراین تغییرات کامل matrix تشخیصی نهایی که در commit `f578...` به workflow اضافه شده، باید در run بعدی مستقلاً بررسی شود.
- این runها از Local File Port روی runner استفاده می‌کنند؛ هیچ‌کدام حرکت فیزیکی HC-630 یا صحت مکانیکی محل توقف هد را اثبات نمی‌کنند.

## وضعیت آماده‌سازی اجرای پایدار

1. فایل ریشه `AGENTS.md` در شاخه توسعه ایجاد شد تا Codex قبل از هر task قواعد پروژه، preflight، انتخاب تست، ثبت Checkpoint و محدودیت‌های ایمنی را بخواند.
2. راهنمای عملیاتی `docs/HOSACO-CODEX-CLOUD-GITHUB-ACTIONS-FA.md` ایجاد شد.
3. ایمیل‌رسانی در شاخه پیش‌فرض `main` با workflow جداگانه `.github/workflows/notify-hosaco-email.yml` و script `.github/scripts/send_hosaco_email.py` آماده شد.
4. اعلان ایمیل روی رویداد `in_progress` و `completed` دو workflow اصلی شاخه `hc630-standalone-driver-v1` تعریف شده است.
5. SMTP secrets هنوز توسط مالک مخزن ثبت نشده‌اند؛ تا زمان تنظیم آن‌ها ایمیلی واقعاً ارسال نمی‌شود. Workflow در نبود Secrets هشدار می‌دهد و build اصلی را fail نمی‌کند.
6. طبق شرایط پلن فعلی حساب Free، Codex Cloud قابل ایجاد نیست. فایل‌های repo برای Codex آماده‌اند، اما انتشار Cloud Environment نیازمند پلن واجد شرایط و اقدام در رابط Codex است.

## کارهای باز — به‌ترتیب

1. آخرین run کامل Windows روی HEAD جدید پس از commit این Checkpoint را بررسی کن تا مشخص شود matrix جدید PrintTicket واقعاً اجرا شده است.
2. گزارش و DLLهای variantهای `PT-IID-ON/OFF`، `NoPrivateFeature`، `NoPageMediaSize`، `NoMutation` و `DefaultSnapshot` را با callbackها و GDI probes تطبیق بده؛ variant تشخیصی را راه‌حل production تلقی نکن.
3. شکست V3 GDI/CUSTOMSIZE و ثبت نشدن V4 queue را مستقل از هم ریشه‌یابی کن؛ provider را فقط بر اساس HRESULT/log واقعی اصلاح کن، نه با خاموش کردن آن.
4. به‌محض فعال شدن مسیر V3 XPS لازم، وجود فایل‌های `XPS-Persian-RTL.fixture.xps` و `XPS-Persian-RTL.pdl` را بررسی کن. تا وقتی artifact و گام PASS وجود ندارد، RTL را تأییدنشده ثبت کن.
5. پس از عبور CI از gateهای نرم‌افزاری، آزمون کنترل‌شدهٔ فیزیکی با قلم (نه تیغ) روی HC-630 لازم است؛ شروع از محل واقعی هد، محور X/Y، جهت متن، طول Feed و عدم بازگشت ناخواسته به صفر بررسی شود.

## سیاست حفظ

این فایل و Checkpointهای پیشین را حذف یا بازنویسی نکن. در هر milestone یک بخش تاریخ‌دار جدید اضافه کن و SHA commit، run ID، نتیجه، log/artifact و گام بعد را ثبت کن. صرفاً به تاریخچه چت تکیه نکن.


## ثبت نتیجهٔ راه‌اندازی اجرای پایدار — 2026-12-06، 18:48 UTC

- commit مستندات و AGENTS: `0b3caca1867328212dbe6ddf6daf21f3d4ee7006`.
- در پی این commit، Windows workflow به‌صورت خودکار روی همین HEAD اجرا شد: [run 47687372986](https://github.com/ehsanahangar/hosaco/actions/runs/47687372986). در زمان ثبت این بخش هنوز `in_progress` بود؛ نتیجهٔ نهایی آن عمداً پیش‌بینی نشده است.
- تست event ایمیل برای رویداد شروع همین Windows run به‌صورت خودکار آغاز شد: [notifier run 47687381406](https://github.com/ehsanahangar/hosaco/actions/runs/47687381406). Job موفق شد، اما log صریحاً نشان داد Secrets SMTP هنوز تعریف نشده‌اند و ایمیلی ارسال نشد. این یک **PASS در اجرای notifier و تشخیص نبود Secrets** است، نه PASS ارسال ایمیل.
- رویداد پایان اجرای UI پیشین نیز یک notifier run جداگانه در صف ایجاد کرد: `47687451117`. این موضوع نشان می‌دهد listener رویداد workflow_run روی main فعال است؛ ارسال واقعی همچنان منتظر Secrets است.
- برای جلوگیری از اجرای مجدد Windows build صرفاً با تغییرات متنی Checkpoint، مسیر `driver-core/CHECKPOINT-CLOUD-CI-2026-12-06.md` به `paths-ignore` همان workflow افزوده شد. خود فایل workflow نیز از قبل در `paths-ignore` است؛ بنابراین این commit فقط Checkpoint و filter را تغییر می‌دهد و نباید build جدیدی ایجاد کند.
- workflow notifier در `main` قرار دارد چون workflowهای `workflow_run` باید روی شاخه پیش‌فرض موجود باشند. ایمیل‌ها بر دو event سطح workflow یعنی `in_progress` و `completed` تکیه دارند؛ ایمیل ریزگزارش هر step طراحی نشده است.
- Codex Cloud provision نشده است: پلن فعلی Free واجد دسترسی Codex Cloud نیست. AGENTS و راهنمای مخزن آماده‌اند تا پس از دسترسی واجد شرایط، محیط روی branch توسعه Publish شود.

### گام بعدی
1. نتیجهٔ run `47687372986` و artifactهای matrix جدید PrintTicket را بررسی و سپس همین Checkpoint را با نتیجهٔ واقعی تکمیل کن.
2. Secrets SMTP را در تنظیمات Repository ثبت کن و workflow `HOSACO email run notifications` را با `test_email=true` اجرا کن؛ تا آن زمان Email کانال پیکربندی‌شده اما ارسال واقعی غیرفعال است.
3. در صورت دسترسی به پلن واجد شرایط، Codex Cloud Environment را روی `ehsanahangar/hosaco` و شاخه `hc630-standalone-driver-v1` ایجاد و Publish کن.


## ادامهٔ اصلاح PrintTicket — 2026-12-07

- بررسی run ویندوز `47687372986` و artifact تشخیصی `16003752319` نشان داد:
  - `PT-IID-ON`: چهار GDI probe شکست خورد.
  - `PT-IID-OFF`: چهار GDI probe موفق شدند و هر دو vector PDL، فایل 70 بایتی HC-630 با HP-GL markers تولید کردند.
  - ماتریس mutation: `PT-MUT-NO-PRIVATE` و `PT-MUT-NO-MUTATION` هر دو vector probe را PASS کردند؛ `PT-MUT-FULL`، `PT-MUT-NO-MEDIA` و `PT-MUT-SNAPSHOT` شکست خوردند.
  - بنابراین علت محدود به افزودن private `HC630Settings` Feature است؛ حذف `PageMediaSize` به‌تنهایی کمکی نمی‌کند.
- Runtime logهای UTF-16 از artifact بررسی شدند. هر دو تابع `SetPrivateTicketFeature` و `SetPageMediaSizeTicket` مقدار `HRESULT=0x00000000` ثبت کرده‌اند. پس شکست ناشی از HRESULT شکست‌خوردهٔ DOM نیست؛ محتمل‌ترین نقص فعلی، ساختار PrintTicket / نوع دادهٔ Value است.
- کشف کد: `AppendScoredProperty` برای `psf:Value` فقط متن عددی می‌نوشت و `xsi:type` تعیین نمی‌کرد، درحالی‌که `AppendParameterInit` همین فایل صریحاً از `xsi:type="xsd:integer"` استفاده می‌کند.
- اصلاح آزمایشی: `AppendScoredProperty` اکنون قبل از append کردن Value، ویژگی `xsi:type="xsd:integer"` را اضافه می‌کند. این تغییر هم private settings و هم scored properties مربوط به اندازهٔ رسانه را type-safe می‌کند.
- این اصلاح هنوز فقط در سورس است و تا عبور Windows CI تأیید نشده است. هیچ نسخهٔ نصب‌کننده‌ای منتشر نشده و production PrintTicket provider غیرفعال نشده است.
- منبع آزمون: [Windows run 47687372986](https://github.com/ehsanahangar/hosaco/actions/runs/47687372986)، [GDI diagnostic artifact 16003752319](https://github.com/ehsanahangar/hosaco/actions/runs/47687372986/artifacts/16003752319).

### گام بعدی
1. اجرای کامل Windows CI روی commit اصلاحی را بررسی کن؛ به‌ویژه چهار GDI probe با PT-IID-ON و matrix mutation.
2. اگر همچنان شکست خورد، XML نهایی PrintTicket را در callback به artifact ثبت کن تا تفاوت schema/namespace مستقیماً دیده شود؛ از حذف Feature خصوصی به‌عنوان راه‌حل نهایی استفاده نکن.
3. پس از عبور V3 GDI، دوباره مسیر V3 XPS و RTL smoke را بررسی کن؛ شکست/skip صف V4 را جدا نگه دار.


## ممیزی Run #456 و ثبت ابزار تشخیص XML PrintTicket — 2026-12-07

### نتیجهٔ آخرین Windows driver validation
- Run 47736015138 / #456 روی commit 4c2385f5c7321e8e273911a8e38740841e216ddf: **FAIL** در gate نهایی V3/V4.
- Job ساخت هسته و تست‌های خودکار Windows: **SUCCESS**.
- Job ساخت/امضای درایور، build افزونه OEM UI، verifier افزونه، ثبت صف‌های تشخیصی و GPDCheck: تا مرحلهٔ A/B موفق.
- Artifact تشخیصی GDI: 16024051530، SHA-256 فایل ZIP: 15ed815edd0b3179dc82dbc5bded99a88d6682f3cd7b299118bcd14834cb2466.
- نتیجهٔ matrix در artifact:
  - PT-MUT-NO-PRIVATE: چهار probe شامل GDI empty و vector روی media پیش‌فرض و CUSTOM300X400 همگی PASS؛ هر دو vector PDL برابر 70 بایت با HP-GL markers معتبر بودند.
  - PT-MUT-NO-MUTATION: هر چهار probe PASS؛ هر دو vector PDL برابر 70 بایت.
  - PT-MUT-FULL: هر چهار probe FAIL و capture ایجاد نشد.
  - PT-MUT-NO-MEDIA: هر چهار probe FAIL.
  - PT-MUT-SNAPSHOT: هر چهار probe FAIL.
- در PT-MUT-FULL، هر دو callback تغییر PrintTicket مقدار HRESULT=0x00000000 داشتند؛ بنابراین خطای COM/XML DOM گزارش نشده است. با این حال، وجود xsi:type="xsd:integer" در سورس فعلی به‌تنهایی مشکل را رفع نکرده است.
- جمع‌بندی: شواهد A/B دخالت Private Feature را با اطمینان بالا نشان می‌دهند؛ اما هنوز معلوم نیست کدام جزئیات XML آن Feature توسط Print Schema / spooler رد می‌شود. حذف Feature یا خاموش‌کردن provider راه‌حل تولیدی نیست.
- UI validation run 47736015104 / #96: **SUCCESS** و artifactهای candidate/evidence تولید شدند؛ این نتیجه، gate چاپ کامل یا پذیرش فیزیکی را تأیید نمی‌کند.
- Workflow تعمیر نام فایل OEM UI run 47736015126 شکست خورد و مرحلهٔ dispatch را اجرا نکرد؛ نباید آن را به‌عنوان اجرای validation جدید شمرد.

### تغییر تشخیصی ثبت‌شده
- Commit 1b351bf8a6063090b8f830f7316024cebf8ec505: اسکریپت driver-core/scripts/Invoke-GdiAbDiagnostics.ps1 اکنون قبل از هر variant snapshotهای XML را پاک می‌کند و فایل‌های XML ثبت‌شده را با نام variant به artifact تشخیصی کپی می‌کند.
- Commit 996a6419f48a97f01bb74ebac576858bb23bef45: driver-core/windows-ui/HOSACOUI.cpp اکنون XML نهایی PrintTicket را در دو مرز مستقل ثبت می‌کند: پس از SetPrivateTicketFeature و پس از SetPageMediaSizeTicket. هر snapshot در فایل مستقل XML ذخیره می‌شود؛ حداکثر 64 snapshot برای جلوگیری از رشد نامحدود log.
- این دو commit روی شاخه hc630-standalone-driver-v1 هستند. بررسی ref نشان داد HEAD شاخه برابر 996a6419f48a97f01bb74ebac576858bb23bef45 است.
- **اعتبارسنجی این instrumentation هنوز NOT RUN است**: برای commit جدید هنوز run مرتبطی از GitHub Actions قابل مشاهده نیست. بنابراین build کامپایلر ویندوز و صحت snapshot XML هنوز PASS اعلام نمی‌شود.

### گام بعدی واحد
- اجرای Windows workflow روی HEAD فعلی، سپس بازکردن XMLهای PT-MUT-FULL و PT-MUT-NO-PRIVATE و مقایسهٔ namespace URI، QName، xsi:type، ساختار Feature/ScoredProperty/Value و عناصر PageMediaSize. اصلاح production فقط پس از شناسایی تفاوت دقیق و تأیید A/B جدید انجام شود.

### وضعیت‌های مستقل و باز
- V3 GDI/CUSTOMSIZE: **FAIL / unresolved**.
- V4 queue registration: **FAIL / unresolved** و مستقل از GDI.
- V3 XPS و duplicate Path regression: سابقهٔ PASS حفظ شده؛ در Run #456 مرحلهٔ standalone installer/XPS smoke به‌علت gate قبلی **SKIPPED** شد.
- Persian RTL fixture در این run artifact مستقلی تولید نکرد؛ RTL فعلاً **UNVERIFIED**.
- آزمون فیزیکی HC-630: **NOT RUN**؛ CI فقط Local File Port دارد و هیچ COM یا حرکت دستگاه انجام نشده است.
- SMTP: workflow اعلان موجود است، اما Secrets هنوز تنظیم نشده و ارسال واقعی ایمیل تأیید نشده است.


## کشف ساختار معیوب PrintTicket و اصلاح آزمایشی — 2026-12-07

- Windows run 47737782023 روی commit 996a6419f48a97f01bb74ebac576858bb23bef45 پایان یافت: **FAIL** در gate نهایی چاپ V3/V4. Job هسته و تست‌های خودکار **SUCCESS**؛ build و امضای native package، OEM UI و verifier نیز **SUCCESS**. چهار GDI probe در variantهای PT-MUT-FULL و PT-MUT-SNAPSHOT شکست خوردند؛ variantهای بدون Private Feature/بدون mutation در ماتریس قبلی PASS بودند.
- UI validation run 47737782022: **SUCCESS**. این نتیجه فقط آزمون UI/media preset را تأیید می‌کند، نه مسیر چاپ.
- Artifact XML: HOSACO-GDI-Vector-Diagnostics، ID 16024957546، SHA-256 13e3df7ed9623219719d26efe5abafabcb84830264409df8703b428a3c315f2a.
- XMLهای UTF-16 artifact مستقیماً parse و مقایسه شدند. در PT-MUT-FULL، Feature خصوصی ns0000:HC630Settings شامل 9 عنصر psf:ScoredProperty به‌صورت فرزند مستقیم psf:Feature است؛ عنصر میانی psf:Option وجود ندارد. در PT-MUT-NO-PRIVATE این Feature وجود ندارد. ساختار مورد انتظار Print Schema برابر Feature > Option > ScoredProperty > Value است. هر دو callback HRESULT=0 ثبت کرده‌اند، پس موفقیت DOM به معنی اعتبار schema نیست.
- اصلاح production در commit 47ef81f01b9037d80bfc86c2ea89ccf978210ede: تابع SetPrivateTicketFeature اکنون psf:Option با نام QName خصوصی ns0000:Default ایجاد می‌کند و تمام ScoredPropertyها را زیر آن قرار می‌دهد. خواندن propertyها همچنان با جست‌وجوی descendant انجام می‌شود. Provider حذف یا غیرفعال نشده است.
- اصلاح هنوز تأیید نشده؛ دو Windows workflow روی commit اصلاحی در حال اجرا هستند:
  - Driver validation: https://github.com/ehsanahangar/hosaco/actions/runs/47738583280
  - UI validation: https://github.com/ehsanahangar/hosaco/actions/runs/47738583357
- Branch HEAD هنگام ثبت این بخش 47ef81f01b9037d80bfc86c2ea89ccf978210ede است. بستهٔ مشتری جدیدی منتشر نشده است.

### گام بعدی
1. نتیجهٔ run 47738583280 را بررسی کن؛ در artifact XML جدید تأیید کن ساختار دقیقاً Feature > Option > ScoredProperty > Value است و چهار GDI probe در PT-IID-ON و matrix مربوطه PASS شده‌اند.
2. اگر شکست ادامه داشت، XML و PrintService logs را بر اساس نام Option خصوصی و namespace بررسی کن؛ تا آن زمان ns0000:Default را راه‌حل قطعی اعلام نکن.
3. V4 queue registration، RTL، duplicate Path regression و آزمون فیزیکی HC-630 همچنان مستقل و باز هستند.


## نتیجهٔ UI validation جدید و ادامهٔ Driver A/B — 2026-12-07

### UI validation run 47738583357
- Workflow روی commit `47ef81f01b9037d80bfc86c2ea89ccf978210ede` با conclusion برابر **SUCCESS** پایان یافت.
- Artifact بستهٔ نصب candidate: `HOSACO-HC630-V1.3.1.4-Clean-Installer`، ID `16025036219`، حجم 68,342,357 بایت.
- Artifact شواهد: `HOSACO-HC630-V1.3.1.4-CI-Evidence`، ID `16023994010`، حجم 913,400 بایت.
- ارتقای نسخهٔ قدیمی V1.3.1.1 با DLL منسوخ واقعاً اجرا شد. فایل نصب‌شدهٔ جدید `HOSACOUI-V131-6A636FF9B5E15BF8.dll` با SHA-256 برابر `6A636FF9B5E15BF860D1BF6AA13C0CE3842926A5A81F28696166DA997712F033` با مقدار مورد انتظار تطبیق داشت.
- تمام چهار صفحهٔ native مربوط به HOSACO در Windows Printer Properties باز و ثبت شدند.
- آزمون resize واقعی پنجرهٔ Device و صفحات Paper/Quality، Layout و Advanced موفق بود: reflow، باقی‌ماندن کنترل probe در محدودهٔ صفحه و بازگردانی دقیق اندازهٔ اولیه تأیید شد.
- پنجرهٔ Custom Media Size واقعاً resize/restore شد. ترتیب محورهای ورودی در UI به‌صورت Media Width (X — across media) و Feed Length (Y — feed direction) نمایش داده شد؛ مقدار نمونهٔ ثبت‌شده 630 برای X و 1000 برای Y بود.
- UI دارای فهرست Saved paper presets و کنترل‌های Save preset و Delete است؛ اما این run فقط وجود کنترل‌ها را ثبت کرده و آزمون round-trip ذخیره، بستن پنجره، بازگشایی و بازیابی preset را مستند نکرده است. بنابراین **پایداری واقعی presetها هنوز UNVERIFIED** است.
- چاپ GDI در Local File Port به PDL با 152 بایت تبدیل شد و قرارداد absolute HP-GL بررسی شد.
- fixture مستقیم XPS Path.Data/PathGeometry به PDL با 1416 بایت تبدیل شد. این یک PASS برای این fixture است، نه اثبات رفع همهٔ حالت‌های duplicate Path.
- تست installer در حالت عادی و fallback مربوط به ERROR_INVALID_NAME موفق بود؛ صف Local RAW حفظ شد و hash فایل نصب‌شده بررسی شد.
- محدودیت صریح artifact: فقط Local File Port استفاده شد؛ COM باز نشد، دادهٔ serial ارسال نشد و plotter فیزیکی استفاده نشد. پس آزمون سخت‌افزاری **NOT RUN** باقی است.

### Driver validation run 47738583280
- روی همان commit `47ef81f01b9037d80bfc86c2ea89ccf978210ede` در حال اجراست.
- ساخت و امضای XPS filter/package، افزونهٔ OEM UI، سه variant تشخیصی provider، بسته‌های V3/V4 و GPDCheck تا این نقطه موفق بوده‌اند.
- ثبت native driver و ایجاد queue در مرحلهٔ 21 با **SUCCESS** پایان یافت.
- مرحلهٔ 22، یعنی isolated V3 GDI A/B probes برای OEM UI و legacy CUSTOMSIZE، در آخرین بررسی **IN_PROGRESS** بود. مراحل بارگذاری artifact تشخیصی، installer/file-capture و gate نهایی هنوز اجرا نشده بودند.
- لاگ زندهٔ job به‌دلیل در حال اجرا بودن در دسترس نبود؛ بنابراین دربارهٔ نتیجهٔ PrintTicket Option nesting یا چهار GDI probe هیچ PASS/FAIL جدیدی ثبت نمی‌شود.
- لینک run: https://github.com/ehsanahangar/hosaco/actions/runs/47738583280

### گام‌های بعدی
1. تکمیل و بررسی run `47738583280` و artifact XML؛ تأیید ساختار `Feature > Option > ScoredProperty > Value` و نتیجهٔ تمام GDI probeها.
2. افزودن/اجرای آزمون واقعی persistence برای presetها: save، close/reopen، reload، edit/delete و اطمینان از ذخیره‌سازی پایدار.
3. حفظ تفکیک V4 queue registration، RTL، duplicate Path و آزمون فیزیکی HC-630؛ هیچ‌کدام را از PASSهای محدود فعلی نتیجه‌گیری نکن.
4. بستهٔ candidate را تا عبور gate کامل چاپ و بررسی artifactهای امضاشده به‌عنوان release نهایی معرفی نکن.


## تشخیص قطعی‌تر PrintTicket و تکمیل PrintCapabilities — 2026-12-07

### شواهد Run #459
- Driver validation run `47738583280` روی commit `47ef81f01b9037d80bfc86c2ea89ccf978210ede` با **FAIL** در gate نهایی پایان یافت.
- Artifact: `HOSACO-GDI-Vector-Diagnostics`، ID `16024813801`، ZIP SHA-256 `3b29bf8315d77147b0c8005485dea25688d6352889b339a437defbe6d569e227`.
- Matrix:
  - `PT-MUT-FULL`: هر چهار GDI probe FAIL.
  - `PT-MUT-NO-PRIVATE`: هر چهار GDI probe PASS؛ دو vector PDL هرکدام 70 بایت با HP-GL markers معتبر.
  - `PT-MUT-NO-MUTATION`: هر چهار GDI probe PASS.
  - `PT-MUT-NO-MEDIA`: هر چهار GDI probe FAIL.
  - `PT-MUT-SNAPSHOT`: هر چهار GDI probe FAIL.
- XMLهای `PT-MUT-FULL` اکنون ساختار درست `Feature > Option > ScoredProperty > Value` را نشان می‌دهند؛ Feature خصوصی دارای یک Option و 9 ScoredProperty است و تمام Valueها `xsi:type="xsd:integer"` دارند. بنابراین اصلاح قبلی ساختار XML را درست کرده، اما مشکل را حل نکرده است.
- مقایسهٔ A/B نشان می‌دهد وجود Private Feature همچنان عامل شکست است؛ حذف PageMediaSize به‌تنهایی آن را رفع نمی‌کند. دو callback mutation در trace مقدار HRESULT موفق داشتند؛ موفقیت DOM به معنی پذیرش Print Schema نیست.
- علت کد مشخص شد: `CompletePrintCapabilities` قبلاً فقط `S_OK` برمی‌گرداند و هیچ Feature/ParameterDef خصوصی برای `HC630Settings` منتشر نمی‌کرد. مستند Microsoft می‌گوید هیچ Feature پشتیبانی‌شده در PrintTicket نیست مگر در PrintCapabilities expose شده باشد؛ برای مقادیر متغیر باید ParameterDef/ParameterInit/ParameterRef نیز تعریف شود.
- مرجع مستندات: Microsoft Learn، GetPrintCapabilities و PrintCapabilities construction checklist؛ لینک‌ها در گزارش گفت‌وگو ثبت شده‌اند.

### اصلاح جدید ثبت‌شده
- Commit `3c78426a02ac10992e79ede5029688e1d117f050`: تابع `CompletePrintCapabilities` اکنون `HC630Settings` را با Option خصوصی و 9 پارامتر integer منتشر می‌کند. هر ParameterDef شامل DataType، UnitType، Multiple، MinValue، MaxValue، DefaultValue و Mandatory است.
- `SetPrivateTicketFeature` اکنون 9 مقدار متغیر را به‌صورت ParameterInit در ریشه PrintTicket می‌نویسد و در Feature/Option با ParameterRef ارجاع می‌دهد. `ReadPrivateTicketFeature` نیز مقادیر را از ParameterInit می‌خواند.
- این تغییر **هنوز تأیید نشده** و به Windows validation نیاز دارد.
- Windows driver run: https://github.com/ehsanahangar/hosaco/actions/runs/47739515758
- UI validation run: https://github.com/ehsanahangar/hosaco/actions/runs/47739515759
- در آخرین مشاهده، core build/tests موفق بود؛ driver job در restore رسمی WDK/SDK بود؛ UI job پس از دانلود بستهٔ V3 قبلی و بستهٔ دقیق V1.3.1.1 وارد مرحلهٔ build و آزمون واقعی Windows شد.

### موارد اصلاحی/اعتبارسنجی باقی‌مانده
1. نتیجهٔ runهای بالا و artifact جدید را بررسی کن؛ در trace باید `CompletePrintCapabilities EnsurePrivateSettingsCapability HRESULT=0x00000000` دیده شود و چهار GDI probe در PT-MUT-FULL و PT-IID-ON PASS شوند.
2. پس از run فعلی، منطق `ValidatePrintTicket` را اصلاح کن: شرط فعلی `ReadPrivateTicketFeature(...) && !ValidateSettings(...)` عملاً اعتبارسنجی را دور می‌زند، چون `ReadPrivateTicketFeature` خودش در پایان `ValidateSettings` را اجرا می‌کند و برای دادهٔ نامعتبر false برمی‌گرداند. اگر Feature موجود است و پارامترها ناقص/نامعتبرند، callback باید E_INVALIDARG برگرداند.
3. آزمون واقعی persistence برای saved paper presets (save, close/reopen, reload, edit/delete) هنوز لازم است؛ UI run قبلی فقط کنترل‌ها و resize/reflow را بررسی کرده است.
4. V4، RTL، duplicate Path در همهٔ حالت‌ها و آزمون فیزیکی HC-630 همچنان مستقل و باز هستند. Local File Port معادل اتصال COM یا plotter فیزیکی نیست.


### اصلاح verifier پس از Windows UI run و commit جدید
- UI run `47739515759` روی commit `3c78426a02ac10992e79ede5029688e1d117f050` در مرحلهٔ native verifier شکست خورد؛ خود C++ DLL build شد.
- لاگ MSVC هشدار `C4066` را در شرط انتهای رشتهٔ عددی `ReadIntegerParameterInit` نشان داد. منبع آن literal اشتباه `L'\\0'` بود که به‌جای terminator صحیح `L'\0'` نوشته شده بود؛ این باعث می‌شد خواندن ParameterInitهای خصوصی موفق نشود و round-trip آزمون PrintTicket/DEVMODE مقدارهای پیش‌فرض برگرداند.
- commit `4048ec29db8d150c207ade7287f08e6fefe220f4` این literal را اصلاح کرد.
- در همان commit، `ValidatePrintTicket` اصلاح شد تا اگر Feature خصوصی موجود است، نبودن یا نامعتبر بودن هر ParameterInit با `E_INVALIDARG` رد شود؛ اگر Feature وجود ندارد، Ticket عادی همچنان پذیرفته می‌شود.
- دو Windows workflow جدید روی commit `4048ec29db8d150c207ade7287f08e6fefe220f4` شروع شدند:
  - Driver: https://github.com/ehsanahangar/hosaco/actions/runs/47739762794
  - UI: https://github.com/ehsanahangar/hosaco/actions/runs/47739762802
- این اصلاحات هنوز منتظر نتیجهٔ Windows CI هستند. Run قدیمی `47739515758` روی commit قبلی هنوز in-progress گزارش می‌شد و نباید نتیجه‌اش را به commit جدید نسبت داد.


## ممیزی Runهای 47739762794 و 47739762802 — 2026-12-07

### نتایج قطعی دو Workflow روی commit 4048ec29db8d150c207ade7287f08e6fefe220f4
- Driver run 47739762794: FAIL؛ job ساخت و تست Windows core موفق بود، اما job ساخت/امضای بستهٔ XPS driver در gate نهایی شکست خورد.
- UI run 47739762802: SUCCESS؛ ساخت بستهٔ نسخه‌دار، ارتقای صف موجود، بررسی SHA-256 DLL نصب‌شده و نمایش صفحات native Printer Properties و Printing Preferences موفق بود. DLL تأییدشده: HOSACOUI-V131-61FB02955C0822BE.dll با SHA-256 برابر 61FB02955C0822BECF80440C6E89334029214070F050B758B8A8C998DF89F7D2. GDI native smoke در این مسیر 152 بایت PDL با قرارداد legacy absolute HP-GL تولید کرد؛ fixture مستقیم XPS Path.Data/PathGeometry نیز 1416 بایت PDL تولید کرد. این موفقیت UI به معنی PASS شدن gate کامل درایور نیست.
- آزمون persistence کامل presetها (بستن/بازکردن برنامه و بازیابی داده) همچنان جداگانه نیازمند اثبات است.

### تشخیص شکست Driver run
- Artifact بستهٔ تشخیصی: HOSACO-HC630-Driver-x64-Test، ID 16025557682، SHA-256 digest اعلام‌شده توسط GitHub: 4228030464a39eafa2517c49f1bffc8e8faed9bf2a400a38f81fda3ab9c9dd37.
- Artifact matrix: HOSACO-GDI-Vector-Diagnostics، ID 16026031204، SHA-256 digest اعلام‌شده توسط GitHub: b9aef85bd5a27dfa01a7e691538c4819d821f3150cb41b3a44fd8f9a5fe98a2c.
- گیت نهایی صریحاً اعلام کرد نه مسیر V4 و نه مسیر ترکیبی V3 XPSDrv WPF/XPS به‌همراه GDI موفق نشده است.
- ثبت صف روی runner در چند baseline مستقل نیز شکست خورد: Generic-style V3، plain V3 Unidrv، no-Hardware-ID V3، minimal/basic V4 و صف HOSACO. برای صف‌های V4، مرحله شکست Create V4 queue با HRESULT 0x80131500 و MessageId HRESULT 0x800703eb بود. برای ایجاد صف محصول، Add-Printer با همان CIM exception شکست خورد؛ native AddPrinterW خطای Win32 1003 (Cannot complete this function) داد و PrintUIEntry نیز صف مورد انتظار را ایجاد نکرد.
- چون چند baseline مستقل V3/V4 روی همان runner در مرحله ایجاد queue شکست خورده‌اند، این شواهد به‌تنهایی نقص اختصاصی INF/GPD محصول را ثابت نمی‌کند؛ احتمال محدودیت/وضعیت Print Spooler یا زیرساخت Windows runner باید جداگانه آزموده شود. علت ریشه‌ای UNRESOLVED است و نباید با خاموش‌کردن gate پنهان شود.
- گزارش queue-smoke-test.txt در بسته، inventory درایورها را نشان می‌دهد؛ صف HOSACO ایجاد نشده است. دو V4 diagnostic driver در Driver Store ثبت شده‌اند، اما ثبت driver با ایجاد queue یکی نیست.
- در خروجی artifact، HOSACO-XPS-Glyphs-Diagnostics فایل نداشت و مرحله upload هشدار داد مسیر artifact خالی است؛ بنابراین آزمون Glyphs در این run مدرک artifact مستقلی ندارد و نباید PASS شمرده شود.

### نتیجهٔ GDI A/B برای PrintTicket
- PT-MUT-NO-PRIVATE: هر چهار probe (دو کنترل GDI و دو vector PDL روی default و CUSTOM300X400) PASS؛ هر دو vector capture برابر 70 بایت و دارای HP-GL markers معتبر بود.
- PT-MUT-NO-MUTATION: هر چهار probe PASS؛ هر دو vector capture برابر 70 بایت و دارای HP-GL markers معتبر بود.
- PT-MUT-FULL: هر چهار probe FAIL؛ capture ساخته نشد.
- PT-MUT-NO-MEDIA: هر چهار probe FAIL؛ حذف PageMediaSize به‌تنهایی مشکل را برطرف نکرد.
- PT-MUT-SNAPSHOT: هر چهار probe FAIL.
- در PT-MUT-FULL و PT-MUT-SNAPSHOT، callbackهای ثبت‌شده از جمله ConvertDevModeToPrintTicket و ValidatePrintTicket با HRESULT صفر گزارش شده‌اند، اما GDI print در StandardPrintController.OnEndPage شکست خورده و PrintService eventهای 307/842/824 نیز در آن variantها برنگشته‌اند.
- نتیجهٔ A/B همچنان این است که mutation/PrintTicket سفارشی با شکست GDI همبستگی قوی دارد؛ حذف private feature یا mutation، آزمون را عبور می‌دهد. با این حال، هنوز علت دقیق schema/spooler و جزئیات نهایی XML که باعث رد شدن ticket می‌شود، قطعی نشده است. این variantها تشخیصی‌اند و هیچ‌کدام جایگزین پیاده‌سازی production نیستند.
- در PT-MUT-FULL، snapshotهای XML دارای Feature HC630Settings و ParameterInitها بودند؛ در PT-MUT-NO-PRIVATE آن Feature وجود نداشت. موفقیت HRESULT در DOM یا callback به معنی پذیرش Print Schema یا موفقیت چاپ نیست.

### وضعیت‌های تفکیک‌شده پس از این ممیزی
- Windows core build/tests: PASS.
- Native UI build/upgrade/installed-DLL hash/native pages: PASS در run 47739762802.
- Driver package build/sign: تا مراحل پیش از gate نهایی موفق؛ کل driver workflow FAIL.
- V3 GDI با PrintTicket mutation کامل: FAIL.
- Queue creation در runner برای چندین baseline V3/V4: FAIL / root cause unresolved.
- V3 XPS combined WPF/XPS + GDI gate: FAIL؛ تا رفع مشکل صف/تفکیک علت آزمون، قابل انتساب قطعی به یک نقص واحد نیست.
- XPS Glyphs diagnostics artifact: MISSING در این run.
- V4: driver registration انجام شد، اما queue creation FAIL.
- RTL و persistence واقعی presetها: UNVERIFIED.
- HC-630 فیزیکی و COM: NOT RUN؛ این اجراها Local File Port/Windows runner بودند.

### گام‌های بعدی
1. ابتدا یک Windows runner تمیز/جدا یا اجرای کنترل با یک صف Inbox شناخته‌شده را برای بررسی سلامت Print Spooler و Add-Printer/AddPrinterW فراهم کن؛ نتیجه باید مشخص کند خطای 1003 و 0x800703eb محیطی است یا driver-specific.
2. شکست GDI PrintTicket را جداگانه پیگیری کن: XML snapshotهای PT-MUT-FULL را با NO-PRIVATE و NO-MUTATION مقایسه کن و علت پذیرش/رد شدن schema را با یک verifier Print Schema مستقل ثبت کن؛ صرفاً HRESULT callback کافی نیست.
3. مرحلهٔ XPS Glyphs را اصلاح/بررسی کن تا artifact مورد انتظار واقعاً تولید شود؛ هشدار مسیر خالی را PASS تلقی نکن.
4. پس از رفع موانع، دوباره gate کامل V3 XPS + GDI و V4 را اجرا کن؛ gateها را حذف یا تضعیف نکن.
5. سپس persistence کاغذهای ذخیره‌شده، RTL فارسی، duplicate Path، مبدأ/ابعاد صفحه و در نهایت آزمون فیزیکی ایمن با قلم (نه تیغ) را جداگانه اعتبارسنجی کن.



## آغاز آزمون مستقل Print Spooler — 2026-12-07

### تغییرات اجرایی
- اسکریپت جدید `driver-core/scripts/Invoke-SpoolerHealthDiagnostics.ps1` اضافه شد.
- آزمون سرویس Spooler و پردازش spoolsv، وابستگی‌ها، موجودی اولیه printer/port، درایور Inbox با نام Generic / Text Only و ساخت/حذف پورت و صف موقت را ثبت می‌کند.
- ساخت صف از دو مسیر مستقل سنجیده می‌شود: PowerShell `Add-Printer` و Win32 API `AddPrinterW`. برای مسیر بومی، Win32 error و متن متناظر ذخیره می‌شود.
- رخدادهای PrintService/Admin و Service Control Manager مرتبط با Spooler در artifact ثبت می‌شوند.
- آزمون non-gating است: شکست تشخیصی نباید gateهای V3/V4 را تضعیف کند یا خودش به‌تنهایی build را fail کند.
- Workflow اصلی اکنون artifact با نام `HOSACO-Spooler-Health-Diagnostics` را حتی در صورت شکست مرحلهٔ تشخیصی upload می‌کند.
- تغییرات workflow نیز اکنون روی push اعتبارسنجی می‌شوند؛ مسیر workflow از paths-ignore خارج شد تا تغییر خود workflow باعث اجرای آزمون شود.

### Commitها
- `55f4e7c410c80df1d6fd4aba0d9d782f52156eda`: افزودن اسکریپت تشخیصی.
- `4abc332bb983f0231c454abf1d9d08f4b7d119b5`: اتصال اسکریپت و upload artifact به Windows workflow.
- `4c43875149fa6a45ca979237de3b5675f1d7efcf`: ثبت inventory اولیهٔ صف‌ها و پورت‌ها.
- `dce93153a88a99b4f505b71f0f2bdd61a783286a`: فعال‌کردن اعتبارسنجی push برای تغییرات خود workflow.

### اجرای اعتبارسنجی
- Run `47742367867` روی commit `dce93153a88a99b4f505b71f0f2bdd61a783286a` شامل تغییرات کامل script و workflow است و در زمان ثبت این Checkpoint **IN_PROGRESS** است؛ نتیجهٔ آزمون Spooler هنوز معلوم نیست.
- Runهای `47742332740` و `47742280428` روی commitهای پیشین شروع شده‌اند و شامل اتصال نهایی workflow نیستند؛ نباید از آن‌ها نتیجهٔ آزمون مستقل Spooler استخراج کرد.
- هیچ نتیجهٔ PASS/FAIL برای Add-Printer یا AddPrinterW تا دریافت artifact run `47742367867` ثبت نمی‌شود.

### گام بعدی
1. تکمیل run `47742367867` و بررسی step تشخیصی و artifact `HOSACO-Spooler-Health-Diagnostics`.
2. اگر صف Inbox با هر دو API موفق شد، تمرکز را روی نصب/ثبت driver package محصول و PrintTicket قرار بده؛ اگر هر دو شکست خوردند، سرویس/runner و event logs را قبل از اصلاح INF/GPD بررسی کن.
3. اگر PowerShell و AddPrinterW نتایج متفاوت دادند، تفاوت را با Win32 error، وضعیت queue و PrintService events ریشه‌یابی کن.
4. سپس ماتریس PrintTicket را جداگانه با XML snapshot و verifier مستقل ادامه بده.


## نتیجهٔ آزمون مستقل Print Spooler و اصلاح پاک‌سازی — 2026-12-07

### نتیجهٔ Artifact در Run 47742367867
- Artifact واقعی `HOSACO-Spooler-Health-Diagnostics` با ID `16026865384`، حجم 2,664 بایت دریافت و ZIP آن استخراج شد.
- Spooler با وضعیت Running و StartupType=Automatic گزارش شد؛ پردازش `spoolsv.exe` نیز فعال بود. وابستگی‌های RPCSS و HTTP در وضعیت Running ثبت شدند.
- درایور پایهٔ Inbox با نام `Generic / Text Only` موجود بود.
- ایجاد پورت Local آزمایشی موفق شد.
- ایجاد صف پایه با PowerShell `Add-Printer` موفق شد؛ سپس صف دوم با Win32 API `AddPrinterW` نیز موفق شد و `Win32Error=0` ثبت شد.
- حذف هر دو صف آزمایشی موفق شد.
- بنابراین فرضیهٔ خرابی عمومی Spooler یا ناتوانی عمومی runner در queue creation با این کنترل پایه پشتیبانی نمی‌شود. بررسی بعدی باید روی نصب/ثبت driver package محصول، تنظیمات queue و PrintTicket متمرکز شود؛ این نتیجه به‌تنهایی سلامت نصب HOSACO را ثابت نمی‌کند.
- رویدادهای PrintService/Admin در بازهٔ آزمون موجود نبودند (WARN: no events matched) و رویدادهای SCM مرتبط نیز صفر بودند؛ این فقدان لاگ، دلیل PASS/FAIL محسوب نمی‌شود.
- پاک‌سازی پورت Local آزمایشی WARN شد؛ علت مشاهده‌شده، استفاده از نام پورت شامل مسیر کامل و backslash بود که cmdlet حذف پورت آن را در CIM query نپذیرفت. صف‌ها پاک شدند، اما پاک شدن پورت از طریق cmdlet تأیید نشد.

### اصلاح پاک‌سازی
- Commit `b808d09d3cdb12a24de10dc1038edfc8cb5bbcad`: نام پورت آزمایشی از مسیر فایل دارای backslash به نام Local Port ساده و یکتا تغییر کرد تا `Remove-PrinterPort` بتواند آن را بدون مشکل parsing پاک کند.
- این اصلاح هنوز روی Windows runner اجرا و تأیید نشده است؛ باید Artifact اجرای بعدی بررسی شود و پاک‌سازی پورت صریحاً PASS شود.
- Run `47742367867` هنگام ثبت نتیجهٔ Artifact هنوز در مرحلهٔ ساخت/نصب مستقل درایور ادامه داشت؛ موفقیت آزمون پایهٔ Spooler را نباید با عبور gate نهایی V3/V4 اشتباه گرفت.

### گام بعدی
1. نتیجهٔ run مربوط به commit `b808d09d3cdb12a24de10dc1038edfc8cb5bbcad` را بررسی کن تا پاک‌سازی پورت ساده‌شده تأیید شود.
2. run `47742367867` را تا پایان دنبال کن؛ به‌ویژه مرحلهٔ نصب standalone HOSACO، ایجاد صف native، GDI A/B، XPS Glyphs و gate نهایی V3/V4.
3. اگر baseline Inbox موفق و صف HOSACO ناموفق بود، نصب driver package/INF/registration و تفاوت‌های PrintTicket را بررسی کن؛ gate را تغییر نده.
4. نتیجهٔ XML PrintTicket را با A/Bهای موفق/ناموفق قبلی ترکیب کن؛ نبود PrintService event را به‌عنوان علت قطعی تفسیر نکن.


## نتایج Run 47742367867، تأیید پاک‌سازی پورت و ثبت instrumentation جدید — 2026-12-07

### Run 47742367867 روی commit `dce93153a88a99b4f505b71f0f2bdd61a783286a`
- Job هسته Windows: **SUCCESS**. Job ساخت/امضای درایور: **FAIL** در gate نهایی؛ بنابراین کل workflow **FAIL** است.
- آزمون Spooler پایه در همین run: سرویس Running، درایور Inbox موجود، ایجاد صف با PowerShell `Add-Printer` و Win32 `AddPrinterW` هر دو PASS؛ حذف صف‌ها PASS. در این اجرای اول حذف Local Port WARN بود.
- Artifact GDI: `HOSACO-GDI-Vector-Diagnostics`، ID `16026881427`. نتایج matrix:
  - `PT-MUT-FULL`: هر چهار probe GDI FAIL.
  - `PT-MUT-NO-PRIVATE`: هر چهار probe PASS؛ دو vector PDL هرکدام 70 بایت و دارای HP-GL markers.
  - `PT-MUT-NO-MUTATION`: هر چهار probe PASS.
  - `PT-MUT-NO-MEDIA`: هر چهار probe FAIL؛ حذف PageMediaSize به‌تنهایی کافی نیست.
  - `PT-MUT-SNAPSHOT`: هر چهار probe FAIL.
- این نتیجه، همبستگی A/B قوی میان Private Feature/PrintTicket mutation و شکست GDI را دوباره تأیید می‌کند؛ علت دقیق schema هنوز اثبات نشده است. Variantهای بدون Private Feature یا بدون mutation فقط کنترل تشخیصی‌اند و جایگزین production نیستند.
- Artifact driver: `HOSACO-HC630-Driver-x64-Test`، ID `16027041363`. در آن، WPF/XPS pipeline smoke **PASS** و duplicate XPS Path line regression **PASS** ثبت شده‌اند؛ Win32 GDI pipeline و HC-630 CUSTOMSIZE GDI control **FAIL** بوده‌اند. صف V4 کنترل Microsoft IPP و صف V3 کنترل Generic / Text Only ایجاد شدند؛ اما صف اصلی HOSACO در آزمون ثبت صف شکست خورد و گیت نهایی می‌گوید نه V4 و نه مسیر کامل V3 XPSDrv+GDI PASS نشده است.
- خروجی سادهٔ embedded-font Glyphs در log به‌عنوان PASS برای fixture ساده BMP/LTR با embedded Arial OpenType و PDL برابر 2648 بایت گزارش شده، اما upload مرحلهٔ `HOSACO-HC630-XPS-Glyphs-Diagnostics` صریحاً هشدار `No files were found` داده است. پس Glyphs در این run **artifact مستقل ندارد** و RTL/complex shaping همچنان تأییدنشده‌اند.
- فایل‌های PDL در artifact شامل `WPF-XPS.pdl` و `XPS-Duplicate-Lines.pdl` هستند. PASS fixture duplicate path محدود به همین تست است و رفع همهٔ حالت‌های duplicate rendering را ثابت نمی‌کند.

### Run 47742856583 — اصلاح پاک‌سازی Local Port
- Artifact `HOSACO-Spooler-Health-Diagnostics`، ID `16026439552`، نشان داد نام سادهٔ پورت `HOSACO-SPOOLER-CONTROL-...` مشکل را رفع کرد.
- ایجاد صف پایه با `Add-Printer` و `AddPrinterW` هر دو PASS؛ حذف هر دو صف PASS و حذف پورت Local نیز **PASS** شد.
- سرویس Spooler و spoolsv فعال بودند. PrintService/Admin در بازهٔ تست event نداشت؛ این موضوع فقط فقدان رویداد است، نه اثبات مستقل سلامت همهٔ مسیرهای چاپ.
- در زمان ثبت این بخش، job درایور همین run هنوز در حال اجراست و gate نهایی آن هنوز نتیجهٔ قطعی ندارد.

### instrumentation جدید برای تشخیص PrintTicket
- commit `7d07899266a035826cefdc012f087e21321c3333`: پس از اجرای `EnsurePrivateSettingsCapability`، سند کامل PrintCapabilities به‌صورت XML با نام `PrintCapabilities-*.xml` در کنار PrintTicket snapshots ثبت می‌شود؛ سقف snapshotها 16 است.
- commit `2f72ca8a3d38cd284ed994d1a06c8a6f122a4282`: اسکریپت GDI A/B اکنون PrintCapabilities XML را پیش/پس از هر variant پاک‌سازی و سپس در Artifact جمع‌آوری می‌کند.
- این instrumentation فقط برای جمع‌آوری شاهد است و رفتار تولیدی PrintTicket را تغییر نمی‌دهد. هنوز روی Windows runner کامپایل/اجرا و اعتبارسنجی نشده است.
- دو run جدید روی commit `2f72ca8a3d38cd284ed994d1a06c8a6f122a4282` آغاز شده‌اند:
  - Driver validation: https://github.com/ehsanahangar/hosaco/actions/runs/47743130937
  - UI validation: https://github.com/ehsanahangar/hosaco/actions/runs/47743131010

### گام بعدی
1. run `47743130937` را تا پایان دنبال کن؛ در Artifact جدید، XMLهای `PrintCapabilities-*.xml` مربوط به PT-MUT-FULL و PT-MUT-NO-PRIVATE را با PrintTicketهای متناظر تطبیق بده.
2. ساختار تمام 9 ParameterDef را از نظر namespace، QName، DataType، UnitType، Multiple، Min/Max/Default، Mandatory و تطابق ParameterRef/ParameterInit با سند Microsoft Print Schema بررسی کن؛ تا مشاهدهٔ XML کامل، تغییر معنایی در production انجام نده.
3. اگر callback کامل است اما GDI هنوز fail است، مرحلهٔ بعد یک آزمون مستقل Windows PrintTicket merge/validation روی Ticket و Capabilities ثبت‌شده است؛ HRESULT callback به‌تنهایی پذیرش schema را ثابت نمی‌کند.
4. پاک‌سازی پورت در اجرای جدید باید PASS باقی بماند. Gateهای V3/V4 بدون تغییر بمانند.
5. Glyphs artifact خالی را جداگانه رفع کن و RTL/complex shaping، saved-preset round-trip و آزمون فیزیکی COM/HC-630 را همچنان UNVERIFIED/NOT RUN نگه دار.


## بررسی مجدد PrintTicket و مستقل‌سازی XPS Glyphs — 2026-12-07

### شواهد جدید از Run 47743130937
- Job ساخت هسته Windows موفق و Job درایور در نهایت **FAIL** شد؛ Gate نهایی مسیر V3/V4 همچنان شکست‌خورده است.
- Artifact HOSACO-GDI-Vector-Diagnostics از این run دریافت و استخراج شد. هیچ فایل PrintCapabilities-*.xml در آن وجود نداشت؛ فقط PrintTicket snapshotها ثبت شده بودند.
- گزارش A/B برای هر پنج variant نشان داد:
  - PT-MUT-FULL: چهار probe GDI همگی FAIL.
  - PT-MUT-NO-PRIVATE: چهار probe GDI همگی PASS.
  - PT-MUT-NO-MEDIA: چهار probe GDI همگی FAIL.
  - PT-MUT-NO-MUTATION: چهار probe GDI همگی PASS.
  - PT-MUT-SNAPSHOT: چهار probe GDI همگی FAIL.
- شمارنده‌های trace برای تمام variantها نشان می‌دهند GetSupportedVersions، BindPrinter، PublishPrintTicketHelperInterface، QueryDeviceDefaultNamespace و ConvertDevModeToPrintTicket اجرا شده‌اند؛ اما CompletePrintCapabilities=0، ValidatePrintTicket=0 و ExpandIntentOptions=0 ثبت شده‌اند.
- بنابراین نبود PrintCapabilities XML در این Artifact فعلاً به‌دلیل اجرا نشدن callback مربوطه در این مسیر آزمایشی است، نه اثبات خرابی نوشتن فایل. از این run نمی‌توان دربارهٔ صحت ساختار 9 ParameterDef نتیجه گرفت.
- A/B همچنان همبستگی قوی میان درج Private Feature/ParameterInit در ConvertDevModeToPrintTicket و شکست GDI را نشان می‌دهد، اما علت دقیق هنوز اثبات نشده است. هیچ workaround تشخیصی به production منتقل نشود.
- مستندات Microsoft: PTGetPrintCapabilities برای دریافت سند قابلیت‌ها و PTMergeAndValidatePrintTicket برای merge/validation مستقل قابل استفاده‌اند. مرحلهٔ بعد باید این APIها را از یک smoke utility مستقل روی صف V3 صدا بزند تا callbackهای capability/validation عمداً فعال شوند و HRESULT، error message، XML خروجی و تغییرات ticket ذخیره شوند.

### تفکیک نتیجهٔ UI از مسیر اصلی درایور
- Run 47743131010 با **SUCCESS** پایان یافت:
  - نسخهٔ قبلی V1.3.1.1 و DLL قدیمی به‌صورت واقعی نصب شد؛ ارتقا، DLL جدید را جایگزین کرد و SHA256 نصب‌شده با مقدار مورد انتظار تطبیق داشت.
  - صفحات Printer Properties و Printing Preferences در Windows ظاهر شدند.
  - Native Win32 GDI vector و XPS Path.Data/PathGeometry property-element هر دو PDL معتبر تولید کردند.
- این موفقیت، مشکل ارتقای DLL و این دو fixture مشخص را پوشش می‌دهد؛ شکست GDI در ماتریس PrintTicket را رفع‌شده اعلام نمی‌کند.

### علت واقعی خالی بودن Glyphs Artifact و اصلاح workflow
- در workflow قبلی، تست Glyphs/RTL داخل مرحلهٔ Exercise the standalone installer and file-capture print path بود که فقط وقتی v3_xps_pipeline_passed == 'true' اجرا می‌شد؛ این خروجی ترکیبی، هم WPF/XPS و هم GDI را gate می‌کند.
- در Run 47743130937، WPF/XPS مستقل PASS بود اما GDI FAIL؛ بنابراین مرحلهٔ installer و تست Glyphs اجرا نشدند و Upload خالی قابل انتظار بود. این مشکل مسیر فایل یا صرفاً Upload نبود، بلکه وابستگی اشتباه تست Glyphs به gate ترکیبی بود.
- Commit 1acf8d0f0ea27e9883e943c80eb020a09fe31bad تست BMP/LTR و Persian RTL را از مرحلهٔ installer جدا و مرحلهٔ مستقل Exercise independent XPS Glyphs diagnostics اضافه کرد که با v3_wpf_pipeline_status == 'PASS' اجرا می‌شود؛ خروجی‌های PDL/XPS و گزارش مستقل را ذخیره می‌کند.
- Commit c3ce4f2b470f7925fb394f495c7db82dc1398fc9 گزارش صریح SKIPPED را برای حالتی که WPF/XPS هم PASS نشده باشد اضافه کرد تا Artifact بی‌دلیل خالی نماند.
- این تغییر workflow هنوز در Windows CI جدید در حال اعتبارسنجی است؛ تا دریافت Artifact جدید، موفقیت مستقل Glyphs و RTL اعلام نمی‌شود.

### وضعیت اجراهای جدید
- Run 47745949079 روی commit 1acf8d0f0ea27e9883e943c80eb020a09fe31bad: در حال اجرا؛ این نسخهٔ اول اصلاح workflow است.
- Run 47745973953 روی commit c3ce4f2b470f7925fb394f495c7db82dc1398fc9: در حال اجرا؛ نسخهٔ نهایی اصلاح skip-report را دارد و باید نتیجهٔ اصلی ملاک قرار گیرد.
- Branch HEAD در زمان ثبت این checkpoint: c3ce4f2b470f7925fb394f495c7db82dc1398fc9.

### Automation و تداوم کار
- Automation موجود HOSACO به‌روزرسانی و فعال شد؛ اکنون روزانه ادامهٔ پروژه را با اولویت تحلیل PrintTicket، اجرای APIهای مستقل PrintTicket، رفع/اعتبارسنجی Glyphs و حفظ checkpoint دنبال می‌کند.
- زمان اجرای بعدی گزارش‌شده: 2026-12-07 08:00 +01:00.
- ابزارهای متصل GitHub و Automations برای بررسی اجراها، Artifactها و ادامهٔ کار استفاده می‌شوند. اتصال ایمیل/SMTP و گیرندهٔ گزارش تأیید نشده؛ ارسال ایمیل ادعا یا اجرا نشده است.

### گام‌های بعدی
1. Run 47745973953 را تا پایان دنبال کن؛ تأیید کن مرحلهٔ مستقل Glyphs در حالی اجرا می‌شود که WPF/XPS=PASS و GDI=FAIL است؛ سپس Artifact را باز کن و وجود PDL/XPSهای غیرخالی را بررسی کن.
2. در XpsPipelineSmoke یک آزمون مستقل مبتنی بر PTOpenProvider، PTGetPrintCapabilities و PTMergeAndValidatePrintTicket اضافه کن؛ provider را در همان thread باز/استفاده/ببند، HRESULT و BSTR خطا را ذخیره کن، و XMLهای capability و merged ticket را استخراج کن.
3. در صورت اجرای CompletePrintCapabilities، 9 ParameterDef، 9 ParameterRef و ParameterInitهای واقعی را با هم تطبیق بده؛ سپس schema را بر اساس خروجی واقعی و نه صرفاً سورس C++ ممیزی کن.
4. پس از هر تغییر، Windows CI را اجرا کن و gateهای V3/V4 را حفظ کن. موفقیت UI upgrade را با موفقیت driver GDI قاطی نکن.
5. RTL فارسی را فقط در صورت داشتن XPS fixture و PDL معتبر PASS اعلام کن؛ COM/HC-630 فیزیکی همچنان NOT RUN است.


## افزودن آزمون مستقیم Windows PrintTicket API و مستقل‌سازی Glyphs — 2026-12-07

### تغییرات جدید
- Commit 1acf8d0f0ea27e9883e943c80eb020a09fe31bad تست BMP/LTR و Persian RTL را از مرحلهٔ installer جدا کرد تا WPF/XPS مستقل بتواند Glyphs را حتی هنگام شکست GDI اجرا کند.
- Commit c3ce4f2b470f7925fb394f495c7db82dc1398fc9 گزارش صریح SKIPPED را برای حالت عدم موفقیت WPF/XPS اضافه کرد.
- Commit f624634ba8f78303bbb2a472459ea2c7b15ff29e در XpsPipelineSmoke حالت جدید --printticket-api-diagnostics را اضافه کرد. این حالت:
  - PTOpenProvider را برای صف مشخص‌شده باز می‌کند.
  - PTGetPrintCapabilities را با PrintTicket پیش‌فرض اجرا و XML قابلیت‌ها را ذخیره می‌کند.
  - PTMergeAndValidatePrintTicket را یک بار روی PrintTicket پیش‌فرض با delta=NULL و یک بار روی base عمومی به‌همراه delta خصوصی HC-630 اجرا می‌کند.
  - HRESULT، BSTR error text، XML ورودی/خروجی و موجودی ParameterDef/ParameterRef/ParameterInit را ثبت می‌کند.
  - PTOpenProvider، همهٔ APIهای وابسته و PTCloseProvider را در همان STA thread اجرا می‌کند.
- Commit af15aa828d8bf09d7712ed460b416ba4d34e9959 مرحلهٔ مستقل اجرای PrintTicket API را پس از queue-smoke و پیش از ماتریس GDI اضافه کرد. مرحله non-gating است و Artifact مستقل HOSACO-PrintTicket-API-Diagnostics را upload می‌کند؛ اگر WPF/XPS مستقل PASS نباشد، گزارش SKIPPED تولید می‌شود.
- این آزمون هیچ job چاپی ارسال نمی‌کند؛ صف تشخیصی روی Local Port موقت است و صرفاً APIهای PrintTicket را فراخوانی می‌کند. هیچ COM یا سخت‌افزار فیزیکی استفاده نمی‌شود.

### اجرای CI
- Run 47746233350 روی commit f624634ba8f78303bbb2a472459ea2c7b15ff29e: Job هسته Windows **SUCCESS**؛ Job درایور هنگام ثبت این Checkpoint در مرحلهٔ Restore WDK/SDK قرار داشت. این run کد API جدید را build می‌کند، اما workflow step اجرای API در commit بعدی af15 اضافه شده است.
- Run 47746259781 روی commit af15aa828d8bf09d7712ed460b416ba4d34e9959: Job هسته Windows **SUCCESS**؛ Job درایور در صف/مرحلهٔ آغازین Restore WDK/SDK است. این run هم build جدید و هم اجرای PrintTicket API و Glyphs مستقل را شامل می‌شود و نتیجهٔ اصلی برای بررسی Artifactها خواهد بود.
- Run 47746233630 UI validation روی commit f624634ba8f78303bbb2a472459ea2c7b15ff29e نیز در حال اجرا بود.
- Runهای 47745973953 و 47745949079 همچنان برای اعتبارسنجی اصلاح مستقل‌سازی Glyphs دنبال می‌شوند؛ Run 47745973953 نسخهٔ نهایی گزارش SKIPPED را دارد.
- هیچ‌یک از این اجراها در زمان ثبت این Checkpoint هنوز نتیجهٔ نهایی API/Artifact جدید را ارائه نکرده‌اند؛ وجود کد و step به‌تنهایی PASS محسوب نمی‌شود.

### Automation
- Automation موجود HOSACO با اولویت جدید «اعتبارسنجی Artifact مستقل Glyphs و اجرای مستقیم PTGetPrintCapabilities/PTMergeAndValidatePrintTicket» به‌روزرسانی و فعال است.
- وضعیت Automation: active؛ اجرای بعدی روزانه 2026-12-07 ساعت 08:00 با اختلاف UTC+01:00.
- اجرای فوری نیز درخواست شده است تا پیگیری Runهای جدید و Artifactها در همین جریان ادامه یابد.
- اتصال ایمیل/SMTP و گیرندهٔ گزارش هنوز تأیید نشده؛ ارسال ایمیل انجام نشده است.

### گام‌های بعدی
1. Run 47746259781 را تا اجرای stepهای Build WPF XPS pipeline smoke، Run independent PrintTicket API diagnostics و Exercise independent XPS Glyphs diagnostics دنبال کن.
2. Artifact HOSACO-PrintTicket-API-Diagnostics را باز کن؛ HRESULT و BSTR خطا را تفسیر کن، تعداد ParameterDefها را با 9 مقدار مورد انتظار تطبیق بده و XMLهای capability/default/delta/merged را بررسی کن.
3. از OEMUI-runtime.log و PrintCapabilities-*.xml تأیید کن که CompletePrintCapabilities واقعاً اجرا شده است؛ سپس ValidatePrintTicket را نیز از trace بررسی کن.
4. Artifact Glyphs را از Run 47745973953 و سپس از اجرای جدید دریافت کن؛ BMP/LTR و Persian RTL را فقط با وجود XPS fixture و PDL غیرخالی PASS اعلام کن.
5. اگر API validation خطای scope/namespace/ParameterRef نشان داد، ابتدا A/B تشخیصی برای نام‌های فعلی و نسخهٔ scope-prefixed طراحی کن؛ تا قبل از شاهد مستقل، نام‌های production یا GDI gate را تغییر نده.


## مقاوم‌سازی آزمون مستقیم PrintTicket API — 2026-12-07

- Commit 2bbda09896cc251846f4acfbc11fc8048df7f579 آزمون PrintTicket API را مقاوم‌تر کرد:
  - PTGetPrintCapabilities اکنون با pPrintTicket=NULL فراخوانی می‌شود؛ طبق قرارداد API این ورودی اختیاری است، بنابراین دریافت PrintCapabilities دیگر به موفقیت خواندن DefaultPrintTicket وابسته نیست.
  - حتی در صورت HRESULT ناموفق، اگر stream خروجی محتوا داشته باشد، تلاش می‌شود آن محتوا ذخیره و بررسی شود.
  - اگر گرفتن queue.DefaultPrintTicket شکست بخورد، گزارش خطا ثبت و یک PrintTicket عمومی خالی برای ادامهٔ تست استفاده می‌شود.
  - وجود دقیق 9 ParameterDef مورد انتظار در XML قابلیت‌ها در گزارش ثبت و در صورت فقدان، نتیجهٔ diagnostic به‌صورت FAIL آشکار می‌شود.
  - شکست APIها در گزارش ذخیره می‌شود و exit code آزمون را غیرصفر می‌کند؛ step همچنان continue-on-error است و gateهای اصلی V3/V4 را تغییر نمی‌دهد.
- Run جدید 47746470476 روی همین commit شروع شده است. در زمان ثبت این Checkpoint، job هسته Windows در حال اجرا بود و نتیجهٔ build/driver هنوز مشخص نیست.
- Run 47746259781 روی commit قبلی af15aa828d8bf09d7712ed460b416ba4d34e9959 همچنان در حال اجرای job درایور بود؛ این run شامل اولین نسخهٔ اجرای API است، اما برای بررسی نهایی باید run جدید 47746470476 ملاک باشد.
- Run 47745973953 هنوز در مرحلهٔ Smoke-test ثبت driver/queue بود؛ تست مستقل Glyphs هنوز اجرا نشده است.
- هنوز هیچ PrintCapabilities XML واقعی از API جدید بررسی نشده و هیچ نتیجهٔ ValidatePrintTicket یا Glyphs مستقل PASS اعلام نمی‌شود.

### گام بعدی
1. Run 47746470476 را تا پایان دنبال کن؛ build utility، ایجاد صف تشخیصی، اجرای PrintTicket API و upload Artifact مستقل را بررسی کن.
2. اگر build خطا داد، فقط خطای واقعی کامپایل/Interop را اصلاح کن و دوباره CI اجرا کن.
3. اگر PTGetPrintCapabilities موفق شد، XML را باز کن و 9 ParameterDef را با names/namespace/values و ParameterRef/ParameterInit تطبیق بده؛ سپس نتیجهٔ دو MergeAndValidate را تحلیل کن.
4. اگر API شکست خورد، HRESULT و BSTR خطا را از Artifact استخراج کن؛ علت را به schema، registration یا API marshalling تفکیک کن و بدون شاهد، production feature را تغییر نده.
5. Run 47745973953 را تا اجرای مستقل Glyphs دنبال کن؛ WPF/XPS PASS باید کافی باشد حتی اگر GDI gate شکست خورده باشد. Artifact باید یا شامل PDL/XPS غیرخالی باشد یا گزارش SKIPPED روشن داشته باشد.


## اصلاح وابستگی ثبت درایور در آزمون‌های مستقل — 2026-12-07

- Run 47745973953 تکمیل شد و job درایور با FAIL پایان یافت. با وجود WPF/XPS=PASS، مرحلهٔ مستقل Glyphs اجرا شد اما پیش از ایجاد صف شکست خورد: Get-PrinterDriver نشان داد HOSACO HC-630 Independent V1.2 پس از cleanup مرحلهٔ queue-smoke دیگر register نیست.
- بررسی workflow نشان داد queue-smoke در پایان عمداً queue، printer driver و published INF مربوط به V3 را حذف می‌کند. بنابراین مرحله‌های مستقل PrintTicket API و Glyphs نمی‌توانند فرض کنند driver از مرحلهٔ قبلی باقی مانده است.
- در همان run، catch مرحلهٔ Glyphs نیز به‌اندازهٔ کافی فراگیر نبود: بررسی driver قبل از try انجام می‌شد، در نتیجه Glyphs-Run-Report.txt ساخته نشد و Upload دوباره با No files were found مواجه شد.
- Commit ab9c2cd5fe9c1b2c3c4f899f4ec1bb1bac91d511 هر دو مرحلهٔ PrintTicket API و Glyphs را اصلاح کرد: در صورت نبود driver، بستهٔ V3 تولیدشده در artifacts/HOSACO-V3-XPSDrv-Serial را با pnputil stage و با Add-PrinterDriver register می‌کند؛ مرحلهٔ API نام oemXX.inf را ثبت می‌کند؛ مرحلهٔ Glyphs در پایان driver و package موقتی را cleanup می‌کند؛ و بررسی‌ها داخل try/catch قرار گرفتند تا در شکست هم گزارش و PrintService evidence تولید شود.
- Run جدید 47746716427 روی commit ab9c2cd5fe9c1b2c3c4f899f4ec1bb1bac91d511 برای اعتبارسنجی این اصلاح شروع شده است. در زمان ثبت این Checkpoint، job هسته Windows در حال اجرا بود و نتیجهٔ driver هنوز مشخص نبود.
- Run 47746470476 روی commit 2bbda09896cc251846f4acfbc11fc8048df7f579 نسخهٔ قبلی workflow را اجرا می‌کند و هنوز در مرحلهٔ build/sign درایور بود؛ برای Glyph/PrintTicket نتیجهٔ نهایی باید run جدید 47746716427 ملاک قرار گیرد.

### گام بعدی
1. Run 47746716427 را تا پایان دنبال کن و تأیید کن هر دو مرحلهٔ PrintTicket API و Glyphs ابتدا V3 package را stage/register می‌کنند.
2. Artifact HOSACO-PrintTicket-API-Diagnostics را بررسی کن؛ به‌خصوص PTGetPrintCapabilities، CompletePrintCapabilities، تعداد 9 ParameterDef و HRESULTهای MergeAndValidate.
3. Artifact HOSACO-HC630-XPS-Glyphs-Diagnostics را بررسی کن؛ باید در صورت WPF/XPS=PASS شامل گزارش و خروجی‌های PDL/XPS باشد یا در شکست یک گزارش FAIL و PrintService event evidence داشته باشد.
4. Gateهای GDI/V3/V4 را تغییر نده و نتیجهٔ GDI را مستقل از تست Glyphs/PrintTicket گزارش کن.


## وضعیت اجرای اصلاح ثبت driver و PrintTicket API — 2026-12-07

- Run 47745973953 با FAILURE پایان یافت. در مرحلهٔ Exercise independent XPS Glyphs diagnostics، پیش‌شرط Get-PrinterDriver شکست خورد چون queue-smoke قبلاً driver V3 را unregister و package را از Driver Store حذف کرده بود؛ به‌دلیل قرار داشتن preflight خارج از try، فایل گزارش Glyphs هم ایجاد نشد. این مورد در commit ab9c2cd5fe9c1b2c3c4f899f4ec1bb1bac91d511 اصلاح شد.
- Run 47746470476 روی commit 2bbda09896cc251846f4acfbc11fc8048df7f579 در حال اجراست؛ Build WPF XPS pipeline smoke utility با SUCCESS تمام شده است، بنابراین C# mode جدید --printticket-api-diagnostics کامپایل شده است. این run هنوز به مرحلهٔ اجرای API نرسیده و workflow آن هنوز driver staging fix را ندارد.
- Run 47746716427 روی commit ab9c2cd5fe9c1b2c3c4f899f4ec1bb1bac91d511: Job هسته Windows با SUCCESS تمام شده و Job درایور آغاز شده و در مرحلهٔ Restore WDK/SDK قرار دارد. این run شامل driver staging fix و اجرای مستقل PrintTicket/Glyphs است.
- هنوز نتیجهٔ واقعی PTOpenProvider/PTGetPrintCapabilities/PTMergeAndValidatePrintTicket و Artifact جدید Glyphs در دسترس نیست؛ بنابراین هیچ نتیجهٔ API یا RTL به‌عنوان PASS ثبت نشده است.

### ادامهٔ کار
1. Run 47746716427 را تا پایان دنبال کن؛ ابتدا تأیید build utility و ثبت مجدد driver، سپس اجرای PrintTicket API و Glyphs را بررسی کن.
2. Artifactهای HOSACO-PrintTicket-API-Diagnostics و HOSACO-HC630-XPS-Glyphs-Diagnostics را دریافت و محتوا/اندازهٔ فایل‌ها را کنترل کن.
3. اگر PTGetPrintCapabilities خروجی معتبر داد، XML و callback trace را با 9 ParameterDef و تمام ParameterRef/ParameterInitها تطبیق بده.
4. اگر Glyphs step هنوز شکست خورد، report و PrintService evidence را بررسی و فقط همان پیش‌شرط/مسیر اجرا را اصلاح کن؛ gate اصلی GDI/V3/V4 دست‌نخورده بماند.


## نتایج قطعی Run 47746716427 و تشخیص ریشه‌ای schema/RTL — 2026-12-07

- Run 47746716427: job هسته Windows موفق؛ job درایور ناموفق. Build/sign بسته، build پلاگین OEM UI، نصب/ثبت driver، smoke صف و build ابزار تشخیصی همگی موفق شدند. دو تست تشخیصی مستقل خطای واقعی ثبت کردند.
- Artifact `HOSACO-PrintTicket-API-Diagnostics` موجود است. `PTOpenProvider=0x00000000`، اما `PTGetPrintCapabilities=0x80040004` و متن خطای API صریح است: `HC630MediaWidthMm` نام نامعتبر است؛ نام Feature/Parameter در سطح ریشه باید با `Job`، `Document` یا `Page` آغاز شود. خروجی PrintCapabilities خالی است. گرفتن queue default PrintTicket موفق بود، ولی MergeAndValidate روی base ticket نیز با همان نام نامعتبر رد شد؛ delta خصوصی هم به همین علت رد شد. این نخستین شاهد مستقیم و قطعی برای نقص scope در نام‌گذاری Print Schema است، نه صرفاً همبستگی GDI.
- Default PrintTicket شامل 9 ParameterInit بدون پیشوند scope با نام‌های HC630MediaWidthMm، HC630MediaLengthMm، HC630MarginMm، HC630OffsetXmm، HC630OffsetYmm، HC630RotationDegrees، HC630PlacementMode، HC630MaterialProfile و HC630MirrorWidth است؛ Feature خصوصی HC630Settings نیز بدون پیشوند scope است. تغییر production هنوز انجام نشده است.
- Artifact `HOSACO-HC630-XPS-Glyphs-Diagnostics` نشان می‌دهد embedded-font BMP/LTR موفق شده: PDL برابر 1774 بایت، 9 pen-down contour و 250 جفت مختصات. Persian RTL fixture با یک Glyphs run و odd BidiLevel تولید شده، اما هنگام rendering، Print filter pipeline با خطای `0x80076A06` متوقف شده و PDL خالی است. پس RTL فعلاً FAIL است، نه صرفاً مشکل wrapper یا انتظار زمان.
- PrintService events: job 46 با موفقیت چاپ و از MS_XPS_PROC عبور کرد؛ job 47 برای Persian RTL با خطای fatal filter pipeline متوقف شد. این تست Local Port بوده و هیچ سخت‌افزار HC-630 یا COM استفاده نشده است.

### اقدام فنی بعدی
1. یک A/B تشخیصی محدود بساز: variant فعلی را دست‌نخورده نگه دار و فقط نام‌های root-level خصوصی را به scope مناسب Job-prefix تغییر بده؛ Feature، ParameterInit، ParameterRef و ParameterDef باید هم‌نام و سازگار بمانند. نام‌های ScoredProperty را صرفاً بر اساس schema rule تغییر نده مگر API خطای مشخص بدهد.
2. در همان A/B، PTGetPrintCapabilities باید XML معتبر برگرداند و دقیقاً 9 ParameterDef را با DataType/UnitType/Min/Max/Default و نام‌های scope-prefixed نشان دهد؛ سپس MergeAndValidate برای base و private delta باید HRESULT قابل قبول و خروجی merged معتبر بدهد.
3. پس از موفقیت API، callbackهای CompletePrintCapabilities و ValidatePrintTicket را از runtime log بررسی کن و سپس GDI A/B را روی همان variant اجرا کن. فقط اگر نتیجهٔ A/B علت را تأیید کرد، production schema را تغییر بده.
4. RTL را جداگانه با یک fixture حداقلی تشخیص بده: ابتدا یک Glyphs run ثابت با embedded font و BidiLevel odd/Indices، سپس همان متن با TextBlock/WPF shaping. خطای 0x80076A06 را با حذف/تغییر کنترل‌شدهٔ BidiLevel، Indices، FontUri و IsSideways ایزوله کن؛ مسیر BMP/LTR سالم را حفظ کن.
5. پس از هر تغییر، artifactهای API و Glyphs را اجباری نگه دار؛ هیچ gate اصلی GDI/V3/V4 را پایین نیاور و RTL یا چاپ سخت‌افزاری را PASS اعلام نکن مگر شاهد مستقیم داشته باشی.



## ممیزی مستقیم Artifactهای Run 47746716427 — 2026-12-07، 08:11 +01:00

- Run نهایی با HEAD برابر `ab9c2cd5fe9c1b2c3c4f899f4ec1bb1bac91d511` و نتیجهٔ کلی **FAILURE** تأیید شد. Job هسته و تست‌های خودکار **SUCCESS**؛ job بستهٔ XPS driver در گام Glyphs شکست خورد. Build/sign بسته، ساخت OEM UI، ثبت driver/queue و اجرای مستقل PrintTicket API موفق بودند؛ شکست‌های تشخیصی API و Glyphs به‌صورت جداگانه ثبت شدند.
- Artifactهای run بررسی و دانلود شدند:
  - PrintTicket API: [artifact 16027314881](https://github.com/ehsanahangar/hosaco/actions/runs/47746716427/artifacts/16027314881)، شامل Default-PrintTicket.xml، Generic-Base-PrintTicket.xml، Private-Feature-Delta-PrintTicket.xml، OEMUI-runtime.log، گزارش API و INF منتشرشده.
  - Glyphs: [artifact 16028254467](https://github.com/ehsanahangar/hosaco/actions/runs/47746716427/artifacts/16028254467)، شامل XPS/PDL موفق BMP/LTR، manifest، XML و PrintService events.
  - GDI vector و Spooler Health نیز artifactهای مستقل دارند؛ هیچ gate اصلی بر اساس این ممیزی تغییر نکرد.
- بازخوانی XML واقعی یک نکتهٔ مهم را دقیق‌تر کرد: نام‌های private در XML دارای namespace prefix هستند (مانند `ns0000:HC630MediaWidthMm` و `ns0000:HC630Settings`)، اما **local name** همچنان با `HC630` آغاز می‌شود. پیام API الزام را برای نام Feature/Parameter در سطح ریشه به شروع نام با `Job`، `Document` یا `Page` مربوط می‌کند؛ صرف namespace prefix مثل `ns0000:` یا `hc630:` این شرط را برآورده نمی‌کند. بنابراین A/B باید local nameها را نیز به‌صورت scope-prefixed بسازد، مثلاً `JobHC630Settings` و `JobHC630MediaWidthMm`، و همین QName را بدون اختلاف در Feature، ParameterInit، ParameterDef، ParameterRef و هر ارجاع مرتبط به‌کار ببرد.
- گزارش API: `PTOpenProvider=0x00000000`؛ `PTGetPrintCapabilities=0x80040004` و stream خروجی خالی؛ خطای صریح نام نامعتبر root-level. Merge روی default/base با `0x80040003` و delta با `0x80040005` رد شد. فایل capability XML معتبر در artifact وجود ندارد؛ در نتیجه شرط «XML معتبر با دقیقاً 9 ParameterDef» هنوز اجرا/اثبات نشده است.
- کد provider در `driver-core/windows-ui/HOSACOUI.cpp` اکنون private Feature را با نام محلی `HC630Settings` و ParameterDefها را با local nameهای `HC630...` می‌سازد؛ private namespace به‌تنهایی scope لازم را تأمین نکرده است. **هیچ production schema تغییر نکرده است.** قدم فنی بعدی باید یک DLL/queue کاملاً تشخیصی A/B با نام‌های Job-prefixed در هر چهار سازه باشد؛ سپس API روی همان provider اجرا شود. تا وقتی هر دو شرط PTGetPrintCapabilities و MergeAndValidate موفق نشده‌اند، تغییر production ممنوع است.
- Artifact Glyphs واقعاً فایل `XPS-Embedded-Glyphs.fixture.xps` و PDL را دارد؛ PrintService job 46 را از MS_XPS_PROC با Win32 error صفر عبور داده است. Job 47 برای Persian RTL با fatal filter pipeline `0x80076A06` متوقف شده است. Artifact فقط fixture و PDL موفق BMP/LTR را نگه داشته؛ فایل‌های RTL در artifact حاضر نیستند، چون workflow فقط پس از موفقیت RTL آن‌ها را کپی می‌کند. پس برای اجرای بعدی باید fixture RTL بلافاصله پس از ساخت/اعتبارسنجی، پیش از ارسال job، به evidence directory کپی شود تا در شکست pipeline نیز حفظ شود.
- گزارش `Glyphs-Run-Report.txt` در مسیر failure صرفاً exception سطح PowerShell را ثبت می‌کند؛ PrintService events جزئیات job 47 را ثابت می‌کنند، اما خود XML تولیدشدهٔ RTL برای بررسی BidiLevel/Indices/FontUri/IsSideways در دسترس artifact نیست. این نقص جمع‌آوری شواهد باید قبل از matrix بعدی رفع شود.
- محدودیت آزمون: تمام jobها روی Local Port فایل‌گیر اجرا شده‌اند؛ نه COM باز شده و نه حرکت فیزیکی HC-630 آزمایش شده است. GDI/V3/V4 release gates بدون تغییر باقی می‌مانند.

### اجرای بعدی
1. ساخت variant صرفاً تشخیصی OEM UI با macro/variant مجزا؛ نام محلی Feature و تمام ParameterDef/ParameterInit/ParameterRefها باید `Job`-prefixed و به‌صورت یکسان تولید شوند. DLL production و schema جاری را دست‌نخورده نگه دار.
2. اجرای PrintTicket API روی queue variant و نگهداری capability XML، ticketهای ورودی/خروجی و HRESULTها؛ PASS فقط با XML قابل parse، دقیقاً 9 ParameterDef مورد انتظار و MergeAndValidate موفق برای base و private delta.
3. حفظ fixture RTL قبل از چاپ و افزودن ماتریس تک‌متغیره برای BidiLevel، Indices، FontUri، IsSideways و مسیر WPF shaping؛ در هر اجرا BMP/LTR باید ابتدا و مستقل اجرا شود و PDL قبلی‌اش حفظ شود.
4. workflow را فقط با artifactهای تشخیصی اضافه/اصلاح کن؛ شرط نهایی V3/V4 و GDI را تغییر نده. پس از push، run جدید و artifactهای واقعی را بازبینی کن؛ هیچ نتیجه‌ای را از روی build-only یا Local Port به سخت‌افزار تعمیم نده.


## حفظ شواهد RTL در شکست Filter Pipeline — 2026-12-07، 08:13 +01:00

- پس از ممیزی Artifact قبلی، workflow اصلاح شد تا در مسیر catch مرحلهٔ Glyphs، اگر فایل `*.persian-rtl-fixture.xps` ساخته شده باشد، همان‌جا و پیش از پایان job به `XPS-Persian-RTL.fixture.xps` کپی شود؛ در کنار آن inventory خلاصهٔ Glyphs شامل BidiLevel، وجود Indices، FontUri، IsSideways و طول UnicodeString ذخیره می‌شود.
- تغییر در commit `8e06a0a31b360adb26eea52f566e4cf2fc4563af` روی شاخه توسعه ثبت شد. Checkpoint به‌روزرسانی‌شدهٔ همین بخش در commit بعدی ثبت می‌شود؛ مسیر Checkpoint در workflow از buildهای غیرضروری مستثنا است.
- Windows Actions run `47770007515` روی همین commit خودکار آغاز شد. هنگام بررسی، job هسته در حال اجرا و job درایور هنوز در صف/عدم نمایش بود؛ artifact جدید هنوز منتشر نشده بود. بنابراین تغییر حفظ fixture هنوز **CI-verified نیست**.
- A/B مربوط به Job-prefix در این مرحله هنوز ساخته یا اجرا نشده است؛ علت فنی روشن است اما نیازمند variant جداگانهٔ OEM UI و اجرای provider واقعی است. Production schema دست‌نخورده باقی مانده و هیچ gate مربوط به GDI/V3/V4 تغییر نکرده است.

### گام بعدی
1. Run `47770007515` را تا پایان دنبال کن و artifact Glyphs را بررسی کن؛ در صورت شکست RTL باید fixture و inventory جدید موجود باشند و BMP/LTR PDL قبلی همچنان سالم بماند.
2. سپس variant مجزای OEM UI را با نام‌های محلی `Job...` در Feature/ParameterInit/ParameterDef/ParameterRef بساز و در queue تشخیصی مستقل اجرا کن. شرط عبور همچنان PrintCapabilities معتبر با دقیقاً 9 ParameterDef و دو MergeAndValidate موفق است.


## اصلاح محدود RTL: پذیرش GlyphIndex خالیِ مجاز در XPS — 2026-12-08

- مبنای بررسی: شاخه hc630-standalone-driver-v1 روی commit 84e650cd783e4d034a1e1d820dc411b747a41a40؛ Windows workflow run 47975175363، attempt 2، job درایور 147227850317 هنگام ثبت این checkpoint هنوز در حال اجرا بود و در step شمارهٔ 27 (GDI A/B) قرار داشت. Job هسته 147227853190 با SUCCESS تمام شده بود.
- علت کد-level با اطمینان بالا مشخص شد: buildXpsGlyphRun تمام GlyphMappingهای RTL بدون GlyphIndex صریح را با ERROR_NOT_SUPPORTED رد می‌کرد. اما XPS Specification صریحاً خالی بودن GlyphIndex را مجاز می‌داند؛ در این حالت glyph از cmap فونت و با استفاده از code unit متن تعیین می‌شود، مشروط بر اینکه نگاشت یک‌به‌یک باشد. برای نگاشت‌های cluster/non-1:1، GlyphIndex صریح الزامی است. مرجع: https://www.ecma-international.org/wp-content/uploads/XPS-Standard.pdf#page=127
- اصلاح فقط همان منع اضافی RTL را حذف می‌کند؛ مسیر RTL بدون Indices همچنان fail-closed می‌ماند و خوشه‌های چند-code-unit/چند-glyph بدون شناسهٔ صریح همچنان رد می‌شوند. BidiLevel فرد همچنان به GetGlyphRunOutline به‌عنوان isRightToLeft داده می‌شود؛ موتور shaping جدیدی اضافه نشده است.
- آزمون XpsDirectWriteFontTests.cpp اصلاح شد: تست قبلی رشتهٔ L"\\\\u0628" را به‌صورت escape لفظی آزمایش می‌کرد و آزمون معتبر یک نویسهٔ عربی نبود. اکنون یک run واقعی ب ا با GlyphIndex صریح برای نویسهٔ اول و GlyphIndex خالی/Advance صریح برای دومی، نگاشت cmap، advance و outline RTL را assert می‌کند؛ تست منفی برای cluster (2:1) بدون GlyphIndex اضافه شد.
- هنوز نتیجهٔ build/Windows CI بعد از این تغییر وجود ندارد؛ این اصلاح تا اجرای workflow جدید CI-verified نیست. خطای PrintService پیشین 0x80076A06 همچنان صرفاً شکست stage ششم RenderFixedPage را نشان می‌دهد؛ HRESULT درونیِ Glyphs در artifact قبلی ثبت نشده بود، بنابراین اتصال قطعی رخداد به این guard هنوز نیازمند اجرای مجدد fixture است.
- آزمون‌ها همچنان فقط روی Local File Port هستند؛ از آن‌ها هیچ نتیجه‌ای دربارهٔ حرکت مکانیکی یا چاپ فیزیکی HC-630/COM9 استنتاج نمی‌شود. Gateهای GDI/CUSTOMSIZE، V3/V4، PrintTicket و نصب‌کننده مستقل باقی می‌مانند.
- فایل‌های تغییرکرده در این milestone: driver-core/src/XpsGlyphRenderer.cpp, driver-core/tests/XpsDirectWriteFontTests.cpp, و همین checkpoint.
- گام بعدی: Windows workflow را روی commit جدید اجرا کن؛ artifact جدید باید XPS fixture فارسی را حتی در شکست نگه دارد، XPS Glyphs را از حالت fail به اجرای کامل برساند و PDL نهایی/خطای دقیق را ثبت کند. فقط پس از موفقیت pipeline و بررسی PDL می‌توان RTL smoke را PASS دانست.


### بازبینی fixture واقعی XPS و سخت‌گیری آزمون cluster — 2026-12-08
- Artifact قدیمی 16138346304 بررسی شد و فایل XPS-Persian-RTL.fixture.xps از بسته استخراج شد. FixedPage واقعی شامل UnicodeString=سلام دنیا، BidiLevel=1 و 9 مدخل Indices است که 3 مدخل GlyphIndex خالی با advance صریح دارند.
- فونت embedded طبق کلید obfuscation ECMA-388 بازگشایی و cmap بررسی شد: برای سه code point متناظر با مدخل‌های خالی، نگاشت یک‌به‌یک معتبر وجود دارد (م، فاصله و دال). بنابراین مسیر cmap fallback برای همین fixture قابل استفاده است.
- در بازبینی تست، cluster منفی در commit قبلی به‌اشتباه (2:1),100 داشت؛ این شامل GlyphIndex صریح بود و نباید رد شود. تست اصلاح شد تا (2:1) بدون GlyphIndex را در RTL آزمایش کند.
- Artifact قدیمی با کد پیش از commit f65128f ساخته شده و اثبات‌کنندهٔ شکست کد جدید نیست. نتیجهٔ معتبر اصلاح فقط از run جدید روی HEAD فعلی به‌دست می‌آید.


### تصحیح دقیق دستور Indices در آزمون cluster — 2026-12-08
- بازبینی grammar تابع parseGlyphMapping نشان داد برداشت قبلی از `"(2:1),100"` اشتباه بود: بعد از `)`، نبود رقم پیش از comma یعنی GlyphIndex خالی است و `100` مقدار Advance است؛ GlyphIndex صریح باید قبل از comma بیاید، مانند `(2:1)123,100`.
- بنابراین تست منفی اصلی `(2:1),100` از ابتدا یک cluster چندکدواحدی با GlyphIndex خالی را آزمایش می‌کرد و assertion آن صحیح بود. تست در commit `adaee4063b569c5cf826dd525d39ae88ef14dd93` به همان شکل دقیق بازگردانده شد؛ رفتار renderer تغییری نکرده است. توضیح قبلی که این تست شناسهٔ Glyph صریح داشت، پس گرفته می‌شود.
- نگاشت cmap برای سه GlyphIndex خالی در fixture فارسی همچنان با فونت تعبیه‌شده تطبیق داده شد و موجود است. اصلاح RTL در commit `f65128f` هنوز باید در run روی آخرین HEAD ارزیابی شود.


### تصحیح آزمون CTest و ترتیب فیلدهای XPS Indices — 2026-12-08
- Run `47993897351` روی commit `adaee4063b569c5cf826dd525d39ae88ef14dd93` در CTest شکست خورد؛ علت مستقیم در log: `oneGlyphClusterIndices` به‌اشتباه به رشتهٔ `(2:1),100` + glyph ID تبدیل شده بود، پس GlyphIndex صریح دیگر پیش از comma قرار نداشت و آزمون موجود (2:1) one-glyph شکست خورد.
- در grammar این parser، رقم‌های بعد از `)` و قبل از comma شناسهٔ GlyphIndex هستند؛ فیلد بعد از comma مقدار Advance است. بنابراین `(2:1),100` یک cluster با GlyphIndex خالی و Advance=100 است، نه cluster دارای GlyphIndex=100. ادعای معکوس قبلی در checkpoint پس گرفته می‌شود.
- Commit `8a94a2961d69fc9385c457a56ebee7158b5ceab5` هر دو fixture را به شکل صریح تصحیح کرد: positive = `(2:1)` به‌علاوهٔ glyph ID؛ negative RTL = `(2:1),100` بدون glyph ID و با advance صریح. منطق renderer تغییر نکرده است.
- آزمون جدید باید روی همین commit/HEAD اجرا شود. Run `47993809227` روی commit `cee61802` هنوز مسیر driver را اجرا می‌کرد، ولی مثبت one-glyph در آن دست‌نخورده بود؛ نتیجهٔ نهایی آن جداگانه بررسی می‌شود.


## ممیزی عامل اجرایی و تفکیک شکست Installer — 2026-12-08، Run 48001270183

### وضعیت مخزن و CI
- شاخه `hc630-standalone-driver-v1` پیش از تغییر روی Commit `a93afb4642620d7679ff8209b817fd90a00377b4` بود؛ پیام آن `ci: add AI patch application workflow` است.
- PR #1 باز و مقصد آن `main` است؛ Merge انجام نشد.
- `docs/engineering/` و دو فایل HC630-STATE / HC630-EXECUTION-LOG در این نقطه وجود نداشتند.
- checkout محلی در اختیار عامل نبود؛ `git status` محلی قابل گزارش نبود. وضعیت Remote ref از GitHub API خوانده شد.

### نتایج Run 48001270183
- https://github.com/ehsanahangar/hosaco/actions/runs/48001270183
- Core job `147256696969`: SUCCESS.
- Driver job `147256916606`: FAILURE در مرحلهٔ `Exercise the standalone installer and file-capture print path`.
- خطای مستقیم: `The standalone installer did not produce its CI diagnostic log.`
- اسکریپت قبلی پیش از ثبت `$process.ExitCode`، وجود log را بررسی می‌کرد؛ بنابراین خروج Setup ثبت نشده بود. نقص diagnostic handling تأیید شده است؛ علت شکست خود Setup هنوز معلوم نیست.
- مرحلهٔ XPS Glyphs موفق شد. Artifact `16141731394`: BMP/LTR و یک Persian fa-IR RTL TextBlock از V3 XPS Local File Port موفق، PDL برابر 1813 bytes. فقط همین Fixture ساده اثبات شده است.
- GDI diagnostics پنج Variant اصلی را با PDL برداری 70-byte برای Default و CUSTOM300X400 ثبت کرده‌اند؛ checksum دو حالت یکسان است و geometry واقعی از این Probe استنتاج نمی‌شود.
- PrintTicket API همچنان `PTMergeAndValidatePrintTicket=0x80004005` برای Base/Null delta و Private-feature delta دارد؛ PTGetPrintCapabilities موفق و inventory شامل 9 پارامتر خصوصی است.
- Artifact Setup `16140703615` Candidate است؛ تست File Port از مرحلهٔ نبود log عبور نکرد.

### تغییر تشخیصی این milestone
- Workflow باید ExitCode و ProcessId را پیش از بررسی log ثبت کند.
- در نبود log، SHA256 executable و رخدادهای Windows Application Log در smoke report ذخیره شوند.
- Missing log همچنان Failure است؛ gate کاهش نیافته است.
- هیچ تغییر production در Driver، PrintTicket، INF/GPD، rendering یا حرکت دستگاه انجام نشده است.

### ریسک‌های باز
- Root Cause واقعی Setup و اختلاف‌های تاریخی DLL/SHA256 هنوز حل نشده‌اند.
- PrintTicket Merge علت‌یابی نشده است.
- تست CUSTOM300X400 هندسهٔ فیزیکی را اثبات نمی‌کند.
- COM9/Auto Detect و تست فیزیکی HC-630 انجام نشده‌اند.
- نتیجهٔ RTL فقط یک Fixture سادهٔ Local File Port است.

### گام بعدی
Run جدید با diagnostic patch بررسی شود؛ ExitCode فرایند و Application Error/.NET Runtime رخدادها باید علت‌یابی را هدایت کنند. سپس PrintTicket Merge بدون دستکاری حدسی Production Scope یا خاموش‌کردن Provider ایزوله شود.


## بازبینی Run 48004635623: پیشرفت RTL و نتیجهٔ واقعی PrintTicket — 2026-12-08

### شواهد مستقیم CI
- آخرین run قابل مشاهده هنگام این بررسی: [48004635623](https://github.com/ehsanahangar/hosaco/actions/runs/48004635623)، روی commit `a69971924d4b4feb9b39890f439c12d6e427c370`، نتیجهٔ کلی **FAILURE**.
- Core/build/test job `147267791905`: **SUCCESS**. Driver package job `147268112430`: **FAILURE** فقط در step «Exercise the standalone installer and file-capture print path». Artifactهای شش‌گانه تولید شده‌اند؛ PrintTicket و Glyphs هر دو قابل دریافت و بررسی بودند.
- Artifact PrintTicket `16142443288`، SHA-256 برابر `97e58b6673e4a72dc9f4de32ff2bfffa869dc88614b5cdef0766d62fdb3336cd`.
- Artifact Glyphs `16142702252`، SHA-256 برابر `73458b99450692cb292907daa9dc41294483b4c177f6371db437ffa3b7cf7f5d`.

### نتیجهٔ مهم RTL: شکست قبلی در این fixture تکرار نشد
- در همان run، Embedded-font BMP/LTR همچنان **PASS** است: PDL برابر 1774 bytes، شامل 9 pen-down contours و 250 coordinate pairs.
- Persian fa-IR RTL از مسیر WPF `TextBlock` با `FlowDirection=RightToLeft` نیز **PASS** شد؛ XPS شامل یک shaped Glyphs run با odd BidiLevel، Indices صریح و `IsSideways=false` بود.
- RTL PDL برابر 1813 bytes تولید کرد؛ span افقی X=2687 و عمودی Y=755، نسبت X/Y=3.56 و 267 pen-down points. بنابراین برای همین fixture، متن در خروجی افقی است و خطای پیشین Print Filter Pipeline برابر `0x80076A06` بازتولید نشد.
- این نتیجه نشان می‌دهد crash قبلی عمومی/قطعی برای این متن و مسیر نیست؛ اما علت اختلاف run قبلی هنوز با ماتریس تک‌متغیرهٔ BidiLevel/Indices/FontUri/IsSideways جدا نشده است. مسیر WPF shaping در fixture موفق فعلی یک متغیر کلیدی است. BMP/LTR نیز مستقل و سالم باقی ماند.
- فایل‌های واقعی `XPS-Persian-RTL.fixture.xps` و `XPS-Persian-RTL.pdl` اکنون در artifact حفظ شده‌اند. آزمون صرفاً Local Port است؛ هیچ COM یا سخت‌افزاری استفاده نشده است.

### PrintTicket: ریشهٔ نام‌گذاری تا حدی اصلاح شده، Merge هنوز مسدود است
- در artifact جدید، `PTGetPrintCapabilities` با HRESULT=`0x00000000` موفق شد و XML خروجی 29,836 بایتی تولید شد. XML قابل parse است.
- گزارش API تعداد 13 ParameterDef کلی را نشان می‌دهد که 9 مورد آن private HC630 هستند؛ هر 9 نام مورد انتظار Job-prefixed در capabilities حاضرند و گزارش صریحاً «Exactly nine expected private ParameterDefs with the requested root scope: PASS» ثبت کرده است. چهار ParameterDef دیگر مربوط به schema استاندارد/صفحه‌اند؛ بنابراین تعداد کل 13 است، نه 9.
- Queue Default PrintTicket و private delta هر دو local nameهای `JobHC630...` دارند؛ Feature نیز `JobHC630Settings` است و ParameterRefها به همان نام‌های Job-prefixed اشاره می‌کنند. این شواهد با خطای root-level unscoped قبلی متفاوت است.
- با وجود موفقیت PrintCapabilities، `PTMergeAndValidatePrintTicket` همچنان برای base ticket با null delta و برای private-feature delta هر دو HRESULT=`0x80004005` برمی‌گرداند؛ error string هر دو null است. بنابراین شرط کامل MergeAndValidate هنوز **FAIL** است و PrintTicket را نمی‌توان validated اعلام کرد.
- نکتهٔ انحراف از درخواست A/B: سورس فعلی `HOSACOUI.cpp` از `JobHC630Settings` و `JobHC630` به‌عنوان نام پیش‌فرض (غیرتشخیصی) استفاده می‌کند و فقط variant شرطی `HOSACO_DIAG_PT_PAGE_SCOPE` برای Page دارد. در نتیجه Job-prefix فعلی در build مورد آزمایش صرفاً یک A/B تشخیصی جدا از schema تولیدی نیست. Production schema را در این مرحله بیشتر تغییر نده؛ ابتدا یک variant تشخیصی صریح و ایزوله بساز/اثبات کن و مسیر تولیدی را تا تصمیم مبتنی بر شواهد ثابت نگه دار.
- فایل `PrintCapabilities.xml` در artifact موجود است؛ inventory دقیق 9 private ParameterDef را تأیید می‌کند. معیار نهایی همچنان باید شامل XML معتبر، دقیقاً 9 تعریف private مورد انتظار (با تفکیک از تعریف‌های استاندارد)، و موفقیت هر دو MergeAndValidate باشد.

### مانع مستقل نصب‌کننده
- Run کلی به‌علت step «Exercise the standalone installer and file-capture print path» شکست خورده است؛ Core job موفق بوده و Glyphs diagnostic در همان driver job با موفقیت کامل شده است. این شکست را نباید به RTL نسبت داد.
- بستهٔ Setup نیز به‌عنوان artifact `16143596439` تولید شده، اما تولید artifact معادل نصب موفق یا عبور smoke test نیست. علت دقیق installer باید از بخش ابتدایی log همان step و فایل `standalone-installer-smoke.txt` پیگیری شود.

### تصمیم‌های اجرایی و گام بعد
1. RTL را برای همین fixture و مسیر WPF TextBlock به‌عنوان **CI Local-Port PASS** ثبت کن؛ crash قبلی را «رفع‌شدهٔ قطعی» یا پشتیبانی عمومی RTL اعلام نکن. یک ماتریس کنترل‌شده بساز که هر بار فقط BidiLevel، Indices، FontUri یا IsSideways را تغییر دهد و BMP/LTR را در هر اجرا به‌عنوان کنترل مثبت حفظ کند.
2. PrintTicket production schema را فعلاً دست‌نخورده نگه دار. یک variant تشخیصی مستقل Job-prefixed در برابر baseline فعلی بساز، با DLL/queue/artifact مجزا؛ نام‌ها را در Feature، ParameterInit، ParameterDef و ParameterRef هماهنگ کن.
3. برای MergeAndValidate ابتدا base ticket و ورودی scope را با نمونهٔ minimal استاندارد و سپس با private delta مقایسه کن؛ HRESULT=`0x80004005` با error string تهی، بدون dump ورودی/خروجی و کنترل namespace/ParameterRef قابل علت‌یابی نیست. تا موفقیت هر دو فراخوانی، تغییر production ممنوع است.
4. installer smoke failure را مستقل از Glyphs/PrintTicket تحلیل کن؛ ExitCode، stdout/stderr، process lifetime و Windows Application/.NET Runtime events باید در artifact باقی بمانند.
5. هیچ GDI/CUSTOMSIZE یا V3/V4 release gate را تغییر نده. هیچ تست فیزیکی HC-630/COM انجام نشده است.


### علت‌یابی قطعی Crash نصب‌کننده در همان Run — 2026-12-08
- ادامهٔ بررسی log کامل job `147268112430`، علت واقعی Crash را مشخص کرد: `System.IO.InvalidDataException: Expected exactly one content-versioned HOSACO OEM UI DLL resource; found 0.`
- Stack: `MainForm.get_UiPackageFileName()` → `MainForm.get_PackageFiles()` → `MainForm.CheckPackage(Boolean showLog)` → constructor → `Program.Main`.
- فرآیند `HOSACO-ControlCenter.exe` نسخهٔ 1.5.0.0 با ExitCode برابر `-532462766` (CLR unhandled exception) خاتمه یافت؛ Windows Application Error 1000 و .NET Runtime 1026 نیز همین exception را ثبت کردند. SHA-256 فایل اجرایی: `A8434F91EAEEA8700E906EA4E9E2405BED119B3DA4718BCB55C97B259390E5A1`.
- بنابراین نبودن `ci-install-test.log` علت اصلی نبود؛ پیامد crash پیش از آغاز مسیر تست است. بستهٔ standalone فاقد resource نسخه‌دار OEM UI است، درحالی‌که کد startup دقیقاً یک resource از این نوع را الزام می‌کند. مسیر بعدی باید مرحلهٔ packaging/resource embedding در build-controlcenter و قرارداد نام‌گذاری/نسخه‌گذاری DLL را تطبیق دهد؛ تا آن زمان installer smoke **FAIL** باقی می‌ماند.
- این یافته در commit `1e5d1854253e599304afe4607f12036122450f7d` به Checkpoint افزوده شد؛ این commit فقط سند append-only را تغییر داده و به‌علت paths-ignore، اجرای خودکار driver workflow برای آن انتظار نمی‌رود.


## ممیزی مستقل Windows run — 2026-12-09

- شاخه در زمان ممیزی روی commit `142ecc4dff25af9ffe52b5ab33240b8c280fc54b` بود.
- آخرین Windows x64 validation run: [48237738260](https://github.com/ehsanahangar/hosaco/actions/runs/48237738260)، نتیجهٔ workflow: **SUCCESS**. هر دو job ساخت/تست core و ساخت/امضای بستهٔ XPS driver موفق شدند.
- Artifactهای run حفظ شده‌اند؛ از جمله:
  - PrintTicket API Diagnostics: [16253675965](https://github.com/ehsanahangar/hosaco/actions/runs/48237738260/artifacts/16253675965)
  - XPS Glyphs Diagnostics: [16253547981](https://github.com/ehsanahangar/hosaco/actions/runs/48237738260/artifacts/16253547981)
  - Setup x64: [16253602836](https://github.com/ehsanahangar/hosaco/actions/runs/48237738260/artifacts/16253602836)
  - Driver x64 test package: [16253503036](https://github.com/ehsanahangar/hosaco/actions/runs/48237738260/artifacts/16253503036)
- PrintTicket A/B تشخیصی اکنون در scope برابر `kPTJobScope (2)` و با پیشوند `Job` اجرا شده است:
  - `PTOpenProvider`: PASS، HRESULT صفر.
  - `PTGetPrintCapabilities`: PASS، HRESULT صفر؛ XML معتبر با 29,836 بایت.
  - دقیقاً 9 مورد از 9 نام private مورد انتظار HC630 در میان ParameterDefها وجود دارد. کل ParameterDefها 13 است، چون چهار تعریف استاندارد/نامرتبط نیز وجود دارند؛ بنابراین معیار «دقیقاً 9» برای مجموعهٔ private برقرار است، نه کل XML.
  - Base-ticket `PTMergeAndValidatePrintTicket`: FAIL، HRESULT `0x80004005`؛ متن خطا null.
  - Private-feature delta `PTMergeAndValidatePrintTicket`: FAIL، HRESULT `0x80004005`؛ متن خطا null.
  - نتیجه: Job-prefixed نام‌گذاری، مشکل enumeration/PrintCapabilities را رفع می‌کند؛ اما اعتبارسنجی/merge هنوز موفق نیست. این A/B صرفاً تشخیصی است و هیچ مجوزی برای تغییر schema تولیدی ایجاد نمی‌کند.
  - فایل‌های XML ورودی و خروجی و `PrintTicket-API-Report.txt` در artifact فوق نگهداری شده‌اند.
- XPS Glyphs در همان run:
  - Embedded-font BMP/LTR: PASS؛ PDL برابر 1,787 بایت.
  - Persian fa-IR RTL TextBlock: PASS؛ PDL برابر 1,811 بایت.
  - این اعداد با runهای قبلی تفاوت جزئی دارند؛ خروجی این run مستقل ثبت می‌شود و فقط یک fixture ساده را پوشش می‌دهد.
  - Artifact شامل XPS fixtureها و PDL هر دو مسیر است. گزارش صریحاً complex scripts دیگر، cluster mapping و non-BMP را خارج از دامنه می‌داند.
- Smoke تست نصب standalone و چاپ Local Port نیز PASS گزارش شده؛ نصب تکراری queue/port/processor/datatype را حفظ کرده است. این نتیجه جایگزین آزمون فیزیکی نیست.
- اجرای موفق کل workflow به معنای عبور از همهٔ release gateها نیست: گام fail نهایی V3/V4 در این run به‌صورت skipped ثبت شده، زیرا مسیر XPS مستقل شرط لازم آن را برآورده نکرده بود. هیچ‌یک از gateهای GDI/V3/V4 تغییر داده نشده‌اند.
- محدودیت فعلی: گزارش PrintTicket هیچ متن تشخیصی برای HRESULT `0x80004005` برنگردانده است؛ بنابراین علت دقیق شکست merge هنوز نامشخص است. مرحلهٔ بعد باید بررسی تطابق ParameterDef/ParameterInit و scope/name در XML capabilities، schema namespace و پارامترهای الزامی در default ticket باشد؛ سپس log سطح API و ورودی/خروجی Merge به‌صورت جداگانه ثبت شود.
- تمام تست‌های چاپ این run از Local Port فایل‌محور در runner ویندوز استفاده کرده‌اند؛ هیچ پورت COM باز نشده و هیچ حرکت فیزیکی HC-630 آزمایش نشده است.
- وضعیت تولید: schema فعلی production بدون تغییر باقی می‌ماند؛ GDI/V3/V4 release gates بدون تغییر؛ هیچ ادعای تست سخت‌افزاری وجود ندارد.


## تحلیل کد MergeAndValidate پس از run 48237738260 — 2026-12-09

- کد تشخیصی `driver-core/tests/XpsPipelineSmoke/Program.cs` بازبینی شد:
  - مقادیر `EPrintTicketScope` درست‌اند: `kPTPageScope=0` و `kPTJobScope=2`؛ این مورد علت شکست نیست.
  - helper ساخت COM IStream پس از هر Write، موقعیت stream را به ابتدای داده برمی‌گرداند؛ بنابراین فرضیهٔ سادهٔ «delta stream در انتهای فایل مانده» نیز با کد فعلی تأیید نمی‌شود.
  - stream مربوط به base ticket نیز پیش از `PTMergeAndValidatePrintTicket` صریحاً Seek می‌شود.
  - خطای هر دو مسیر base-null-delta و generic-base/private-delta با `0x80004005` و BSTR تهی رخ می‌دهد؛ پس شکست فقط به private delta محدود نیست و نباید با اصلاح صرفاً نام‌گذاری private Feature حل‌شده تلقی شود.
- مستند رسمی Microsoft برای `PTMergeAndValidatePrintTicket` تأیید می‌کند که base ticket ابتدا با Print Schema Framework اعتبارسنجی می‌شود، سپس viability بررسی می‌شود؛ وقتی delta برابر NULL باشد، base ticket به‌تنهایی validate و بررسی می‌شود. در نتیجه مرحلهٔ بعد باید مرز شکست را با ورودی‌های حداقلی جدا کند: generic empty base، queue-default base، یک delta فقط شامل 9 ParameterInit بدون Feature، سپس Feature تنها با ParameterRefها. برای هر حالت باید HRESULT، BSTR، اندازه و XML خروجی ثبت شود.
- منابع فنی:
  - https://learn.microsoft.com/en-us/windows/win32/api/prntvpt/nf-prntvpt-ptmergeandvalidateprintticket
  - https://learn.microsoft.com/en-us/windows/win32/api/prntvpt/ne-prntvpt-eprintticketscope
- هیچ تغییر production schema یا release gate در این مرحله انجام نشده است. این یک نتیجهٔ کدخوانی/تحلیل مستندات است؛ نه تست جدید Windows و نه اثبات سخت‌افزاری.


## ممیزی run ویندوز 48391375127 — 2026-12-09

- آخرین run شاخه در زمان این بررسی: [48391375127](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127)، commit `d48801a3db9cc1d4a9be0e7773474313fbc3a733`؛ workflow نتیجهٔ **FAILURE** دارد. اجرای همراه UI preview با همان commit موفق بوده، اما این به معنی موفقیت تست درایور نیست.
- Job اصلی core و بستهٔ ابزار تست موفق شد. Job ساخت/آزمون XPS در گام **Verify OEM UI / DEVMODE without PrintTicket provider** متوقف شد: `HosacoVerifyPlugin()` از DLL تشخیصی `HOSACOUI-PT-OFF.dll` مقدار `0x80004005` برگرداند.
- کد `HosacoVerifyPlugin` در flavor بدون PrintTicket علاوه بر آزمون‌های IPrintOemUI و DEVMODE، چندین شرط دیگر را هم در یک HRESULT واحد تجمیع می‌کند (GetInfo، helper-interface request، DevMode defaults، DeviceCapabilities، رد QI/provider CLSID و DevMode size/convert/merge). در این run هیچ stage-specific failure marker ثبت نشده است؛ بنابراین از روی `0x80004005` نمی‌توان با اطمینان گفت کدام assertion شکست خورده. نباید آن را به‌عنوان اثبات خرابی خود IPrintOemUI یا DEVMODE تفسیر کرد.
- به‌دلیل توقف زودهنگام:
  - PrintTicket API مستقل **اجرا نشد**؛ artifact فقط گزارش SKIPPED با دلیل عدم PASS مسیر مستقل WPF/XPS دارد.
  - Glyphs/BMP و Persian RTL **اجرا نشدند**؛ artifact فقط گزارش SKIPPED دارد. نتایج موفق run قبلی همچنان شواهد مستقل همان commit قبلی‌اند و این run آنها را تکرار نکرده است.
  - اسکریپت GDI A/B نیز با مسیر ناموجود `artifacts/HOSACO-V3-XPSDrv-Serial` اجرا نشد؛ خطای آن پیامد توقف/عدم تولید package در این مسیر است، نه نتیجهٔ آزمون GDI.
- Artifactهای run حفظ شده‌اند:
  - PrintTicket API Diagnostics: [16327762578](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16327762578) — فقط SKIPPED.
  - GDI Vector Diagnostics: [16328322441](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16328322441) — شامل DLLهای تشخیصی و گزارش TOP-LEVEL ERROR مربوط به مسیر ناموجود.
  - XPS Glyphs Diagnostics: [16327223361](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16327223361) — فقط SKIPPED.
  - Pen Test Windows x64: [16329076967](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16329076967).
  - Spooler Health: [16329955194](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16329955194).
- SHA-256 فایل provider-disabled تشخیصی: `8DBF2E3E51E3243BB5EC311F65252D33F05EF4A999703BB3368477A0083EC1F4`. Artifact GDI شامل خود DLL و variantهای دیگر است؛ اما چون گام verify قبل از تست‌های پایین‌دستی fail شد، هیچ‌یک از آنها در این run به‌عنوان آزمون رفتاری تأیید نشده‌اند.
- اقدام لازم برای بازگشایی: `HosacoVerifyPlugin` باید failure stage را به‌صورت جداگانه trace/گزارش کند (بدون تغییر رفتار production)، سپس همان دو flavor `HosacoDisablePrintTicketProvider` و `HosacoDisablePrintTicketInterfaceOnly` دوباره اجرا شوند. تا روشن شدن assertion، نباید شرط را ساده‌سازی کرد یا نتیجهٔ PASS جعلی ثبت کرد.
- PrintTicket production schema در این run تغییر نکرده است. Job-prefixed A/B و MergeAndValidate همچنان به معیارهای قبلی وابسته‌اند و در این run اصلاً اجرا نشدند. هیچ GDI/V3/V4 release gate تغییر نکرده است.
- تمام artifactهای چاپ این workflow مربوط به runner ویندوز/Local Port ایزوله‌اند؛ هیچ COM port یا حرکت فیزیکی HC-630 آزمایش نشده است.

## ممیزی و اصلاح مسیر تشخیصی OEM UI — 2026-12-10

### شواهد مستقیم آخرین Windows CI
- آخرین اجرای کامل Windows x64 در شاخه هنگام این ممیزی: [48391375127](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127)، روی commit زمان اجرا `d48801a3db9cc1d4a9be0e7773474313fbc3a733`؛ وضعیت کلی **FAILURE**.
- HEAD شاخه پیش از این اصلاح `0f7f43367b7cbc5ab964b8dee3507cbf8b6a6fc1` بود و دو commit از `d48801a` جلوتر قرار داشت؛ برای همین HEAD هیچ push-run مستقلی در API پیدا نشد. تغییرات حاضر مستقیماً بر HEAD فعلی ساخته شده‌اند، نه بر commit قدیمی run.
- Job ساخت Core و ابزار pen-test موفق شد. Job ساخت/تست XPS در مرحلهٔ «Verify OEM UI / DEVMODE without PrintTicket provider» شکست خورد: `HosacoVerifyPlugin()` برابر `0x80004005` برگرداند. مرحلهٔ دوم provider-interface-only به علت شکست مرحلهٔ اول **SKIPPED** شد.
- PrintTicket API و Glyphs هر دو در همین run به‌درستی به‌صورت **SKIPPED** ثبت شدند؛ بنابراین از این run هیچ نتیجهٔ جدیدی دربارهٔ MergeAndValidate، BMP/LTR یا Persian RTL به دست نمی‌آید.
- Artifact `HOSACO-GDI-Vector-Diagnostics` شامل هشت DLL تشخیصی و hashهای آنها بود، اما گزارش GDI نشان داد اسکریپت با مسیر ناموجود `artifacts/HOSACO-V3-XPSDrv-Serial` اجرا شده است. این یک خطای ترتیب/شرط workflow بود؛ نه آزمون واقعی GDI و نه نتیجهٔ منفی CUSTOMSIZE.
- Artifactهای اصلی همان run:
  - [GDI Vector Diagnostics](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16328322441)
  - [PrintTicket API Diagnostics](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16327762578) — فقط گزارش SKIPPED
  - [XPS Glyphs Diagnostics](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16327223361) — فقط گزارش SKIPPED
  - [Pen Test Windows x64 utility](https://github.com/ehsanahangar/hosaco/actions/runs/48391375127/artifacts/16329076967) — ابزار قابل اجرای مالک، نه شاهد تست سخت‌افزاری انجام‌شده.

### اصلاحات تشخیصی و محافظتی اعمال‌شده
- در buildهای صرفاً تشخیصی `HOSACO_DISABLE_PRINTTICKET_PROVIDER` و `HOSACO_DISABLE_PRINTTICKET_INTERFACE_ONLY`، exportهای `HosacoGetVerifyFailureStage` و `HosacoGetVerifyFailureHresult` اضافه شده‌اند. `HosacoVerifyPlugin()` اکنون در این buildها اولین مرحلهٔ شکست را با شناسهٔ stage و HRESULT داخلی در اختیار workflow می‌گذارد؛ مرحله‌ها از resource/registry/COM و IPrintOemUI/GetInfo تا DeviceCapabilities، QI/CLSID و OEMDM_SIZE/CONVERT/MERGE تفکیک شده‌اند.
- این instrumentation فقط در دو flavor تشخیصی فعال است؛ DLL و PrintTicket schema تولیدی با این macro تغییر نمی‌کند.
- در مسیر diagnostic قبلی، `ui->Release()` داخل شاخهٔ production-only قرار داشت و در flavorهای provider-disabled اجرا نمی‌شد. Release به بیرون شرط compile-time منتقل شد تا reference مربوط به IPrintOemUI در همهٔ flavorها آزاد شود.
- هر دو آزمون provider-disabled و interface-only اکنون مستقل اجرا می‌شوند، حتی اگر آزمون اول شکست بخورد. خطاها تا پایان تولید Artifactها به‌صورت continue-on-error جمع می‌شوند، اما یک مرحلهٔ enforcement پس از upload همچنان موفقیت هر دو Probe را الزامی می‌کند؛ بنابراین شرط عبور حذف نشده است.
- GDI A/B فقط وقتی اجرا می‌شود که upstream V3 package واقعاً ساخته و WPF/XPS آن PASS شده باشد. در غیر این صورت Artifact صریحاً SKIPPED می‌شود و دیگر خطای کاذب «SourcePackage does not exist» به‌عنوان نتیجهٔ GDI ثبت نمی‌شود.
- متن BUILD-REPORT دیگر ادعای انجام/موفقیت چاپ فیزیکی HC-630 را نمی‌کند؛ تصریح می‌کند Local Port فقط بسته و PDL نرم‌افزاری را بررسی می‌کند و تست واقعی حرکت/خروجی دستگاه جداگانه لازم است.

### مرز تغییرات
- هیچ Production PrintTicket Feature/ParameterInit/ParameterDef/ParameterRef تغییر نکرده است.
- هیچ GDI/CUSTOMSIZE یا V3/V4 release gate حذف، تضعیف یا دور زده نشده است؛ شرط نهایی V4/V3 حفظ شده و gate دو Probe نیز پس از کامل‌شدن artifactها enforce می‌شود.
- تست‌های انجام‌شده در CI تا این نقطه فقط روی runner ویندوز و Local Port ایزوله بوده‌اند. هیچ COM port باز نشده و هیچ تست فیزیکی HC-630 انجام‌شده یا ادعا نشده است.

### شرط ادامه
- ابتدا run جدید را بررسی کن و stage ثبت‌شده برای هر دو flavor را از Artifact بخوان.
- پس از روشن‌شدن مرحلهٔ دقیق شکست، فقط همان assertion/قرارداد را اصلاح کن و دوباره هر دو variant را بسنج.
- PrintTicket A/B، MergeAndValidate و ماتریس متغیرهای RTL باید پس از عبور upstream V3/WPF اجرا شوند؛ تا آن زمان دربارهٔ آنها نتیجهٔ تازه صادر نکن.

## تکمیل diagnostics و اصلاح نام DLL/preview — 2026-12-10

### شواهد مبنای این تغییر
- Windows driver CI [run 48552098516](https://github.com/ehsanahangar/hosaco/actions/runs/48552098516) روی commit `359445b0b15613f0fdadbeea6f76af3c39093723` با نتیجه کلی SUCCESS تمام شد. هر دو Probe ایزولهٔ OEM UI/DEVMODE بدون PrintTicket provider و با CLSID بدون Interface موفق شدند.
- PrintCapabilities با HRESULT صفر و XML معتبر تولید شد: ۱۳ ParameterDef در کل؛ دقیقاً ۹ مورد خصوصی Job-prefixed مربوط به HC630، به‌علاوهٔ ۴ تعریف استاندارد.
- هر دو Merge قبلی با `0x80004005` شکست خوردند: Base با delta تهی و Private Feature delta. Artifactها نشان دادند delta قبلی HC630 فاقد PageMediaSize استاندارد و ParameterInitهای عرض/ارتفاع ۳۰۰×۴۰۰ میلی‌متر بود؛ بنابراین آزمون round-trip قبلی ورودی استاندارد کامل را فراهم نمی‌کرد.
- BMP/LTR و Persian `fa-IR` RTL هر دو در Artifact Glyphs موفق شدند: ۱۷۸۷ و ۱۸۱۱ بایت PDL. Standalone installer/file-capture smoke نیز PASS شد؛ تمام این نتایج از Local Port/runner هستند، نه از سخت‌افزار واقعی.
- GDI A/B به دلیل فرض نام ثابت `HOSACOUI.dll` پیش از تست برداری شکست خورد؛ INF واقعی به DLL محتوایی مانند `HOSACOUI-V131-<hash>.dll` اشاره می‌کند. آزمون Control Center هم به‌اشتباه عنوان‌های `LIVE DECODED PREVIEW` و `LIVE MEDIA BOUNDS` را مطالبه می‌کرد، درحالی‌که UI عنوان‌های واقعی `SCHEMATIC MEDIA PREVIEW` و `MEDIA BOUNDS` را نشان می‌دهد.

### تغییرات diagnostic-only
- GDI A/B اکنون basename واقعی UI DLL را از INF/DependentFiles استخراج می‌کند و حالت OEM-On/OEM-Off، فایل‌ها و سه reference INF و `OEMConfigFile1` در INI را بر اساس همان نام تنظیم می‌کند؛ بنابراین فایل‌های content-versioned هم پشتیبانی می‌شوند.
- Control Center validator اکنون عنوان‌های واقعی schematic preview و media bounds را بررسی می‌کند. Artifact proof تصریح می‌کند canvas مرز رسانه‌ای را از PDL مصنوعی decode می‌کند، نه artwork یک job؛ بدین‌ترتیب وضعیت را بیش از واقعیت معرفی نمی‌کند.
- PrintTicket API اکنون برای هر Merge از IStreamهای جدا و تازه استفاده می‌کند و A/Bهای زیر را ثبت می‌کند: Generic Job/Null Delta، Generic Page/Null Delta، Queue Default/Null Delta، فقط ParameterInit، فقط Feature/ParameterRef، فقط PageMediaSize، Full Private Delta روی Base خالی و روی Queue Default. برای هر case HRESULT، BSTR error، بایت خروجی و XML احتمالی ثبت می‌شود.
- Delta کامل تشخیصی علاوه بر ۹ HC630 ParameterInit و Feature/ParameterRef، PageMediaSize استاندارد را با ParameterInitهای width=300000 و height=400000 می‌سازد. این امر فقط fixture آزمون را کامل می‌کند؛ هیچ schema یا مقدار تولیدی تغییر نمی‌کند.

### Gateها و حدود آزمون
- GDI A/B همچنان فقط با V3 package معتبر اجرا می‌شود؛ release gates مربوط به GDI/V3/V4 دست‌نخورده هستند.
- موفقیت مرحلهٔ اسکریپت یا XML به معنی موفقیت `MergeAndValidate` نیست؛ هر case باید از گزارش Artifact ارزیابی شود.
- هیچ تست فیزیکی HC-630 یا COM انجام نشده/ادعا نمی‌شود؛ خروجی‌های چاپ فعلی فقط Local Port capture هستند.

## اصلاح فوری نام DLL تشخیصی GDI — 2026-12-10
- بازبینی مستقل فایل پس از commit `3f2bc4564e0e2caf462cb0e8aba44a2a6e091012` یک خرابی در خط regex مربوط به استخراج نام DLL نشان داد؛ بنابراین پیش از اعتبارسنجی نهایی، فایل GDI از نسخهٔ سالم قبلی بازسازی و با splice امن متنی اصلاح شد.
- کنترل ایستای این نسخه: طول فایل در محدودهٔ نسخهٔ سالم است، خط استخراج `DependentFiles` کامل است، و مسیرهای OEM-On/OEM-Off به basename استخراج‌شده از INF متکی هستند. CI تازه برای تأیید اجرایی این اصلاح الزامی است.
- هیچ schema تولیدی یا gate سخت‌افزاری تغییر نکرده است.


## آماده‌سازی نسخهٔ مستقل Control Center V1.6.6 — 2026-12-18
- مبنا: Windows CI Run #786 روی commit `b78e6212ff6396838730a950ceaf770e8c56f5fb`؛ چهار Job اصلی موفق بودند، اما gateهای OEM UI/DEVMODE و مسیر نهایی چاپ XPS در سطح workflow به‌صورت `Skipped` گزارش شدند. تست‌های مستقل V3/XPS و duplicate-line که در log همان run اجرا شدند، PASS بودند؛ این نتایج جایگزین آزمون Windows 11 کاربر یا چاپ فیزیکی نیستند.
- هدف این تغییر: ایجاد نسل مستقل `1.6.6` برای جلوگیری از تداخل با نصب‌های قبلی؛ بدون تغییر قرارداد حرکتی plotter یا پروتکل.
- فایل‌های تغییر‌یافته: `.github/workflows/build-windows.yml`, `tools/HOSACO-ControlCenter/HOSACO.ControlCenter.csproj`, `MainForm.cs`, `Build-V131-CI.ps1`, `Verify-PrinterProperties.ps1`, `Run-PrinterProperties-Windows11.ps1`, `Verify-LivePreviewCanvas.ps1`, `New-FreeHandCaptureQueue.ps1`, `Collect-PrintDiagnostics.ps1`, `driver-core/windows-ui/HOSACOUI.cpp`, و `driver-core/tests/XpsPipelineSmoke/Program.cs`.
- هماهنگ‌سازی نسخه شامل Assembly/File/Product version، صف و DriverName مستقل، پوشهٔ package cache، نام منبع DLL با نسل V166، شناسهٔ long-roll form، نام بسته/Artifact، و DriverVer بستهٔ V3 است.
- تغییرات روی شاخهٔ `hc630-standalone-driver-v1` ثبت شده‌اند؛ آخرین commit پیش از ثبت این checkpoint: `6f82a1c43905c8f7ed08eba6133a2a634c84e078`.
- وضعیت آزمون این commit: هنوز اجرا نشده؛ هیچ artifact نصب‌پذیر 1.6.6 تأیید نشده است. Run #786 فقط baseline قبلی 1.6.5 و اصلاح PrintTicket در commit پیشین را پوشش می‌دهد.
- ریسک باز: باید workflow ویندوزی پس از این تغییر، تمام identity checks، ساخت/امضا، نصب پاک، upgrade، PrintTicket و XPS smoke را دوباره اجرا کند. سپس بستهٔ 1.6.6 در Windows 11 کاربر با دو اندازهٔ `63×100` و `123×4567 mm` آزموده شود؛ FreeHand/Illustrator و چاپ فیزیکی همچنان gateهای جداگانه‌اند.
- اقدام بعدی: اجرای `.github/workflows/build-windows.yml` روی همین commit و بررسی artifactها و تمام Jobها؛ تا پیش از PASS، نصب روی سیستم کاربر توصیه نمی‌شود.

- به‌روزرسانی نهایی شناسهٔ workflow: commit `d109fe33b0e1ffb30c6b064ce92c5cfaa6a9c79a`؛ شناسهٔ Job و تاریخ DriverVer نیز با V1.6.6 همگام شدند. این commit آخرین HEAD شناخته‌شدهٔ شاخه است.
