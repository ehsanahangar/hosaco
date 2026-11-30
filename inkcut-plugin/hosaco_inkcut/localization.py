"""Persian UI translations for the HOSACO Inkcut launcher."""
from PyQt5.QtCore import QTranslator


_TRANSLATIONS = {
    # File menu and common actions
    ("File", "Open"): "باز کردن",
    ("File", "Save"): "ذخیره",
    ("File", "Close"): "بستن",
    ("File", "Open recent..."): "باز کردن فایل‌های اخیر",
    ("File", "No recent documents"): "سندی در فهرست اخیر وجود ندارد",
    ("core", "File"): "پرونده",
    ("core", "Quit"): "خروج",
    ("core", "Help"): "راهنما",
    ("settings", "Settings"): "تنظیمات",
    ("settings", "General"): "عمومی",

    # Device configuration and queue
    ("device", "Device"): "دستگاه",
    ("device", "Available Devices"): "دستگاه‌های در دسترس",
    ("device", "Activated Device"): "دستگاه فعال",
    ("device", "Add"): "افزودن",
    ("device", "Remove"): "حذف",
    ("device", "Custom"): "سفارشی",
    ("device", "Setup..."): "تنظیم دستگاه...",
    ("device", "Configure device"): "پیکربندی دستگاه",
    ("device", "General"): "عمومی",
    ("device", "Driver"): "درایور",
    ("device", "Manufacturer"): "سازنده",
    ("device", "Model"): "مدل",
    ("device", "Width"): "عرض",
    ("device", "Length"): "طول",
    ("device", "Customize"): "سفارشی‌سازی",
    ("device", "Connection"): "اتصال",
    ("device", "Type"): "نوع",
    ("device", "Protocol"): "پروتکل",
    ("device", "Language"): "زبان",
    ("device", "Filters"): "فیلترها",
    ("device", "Cancel"): "لغو",
    ("device", "OK"): "تأیید",
    ("device", "Send to device"): "ارسال به دستگاه",
    ("device", "Settings"): "تنظیمات",
    ("device", "Speed"): "سرعت",
    ("device", "Enabled"): "فعال",
    ("device", "Force"): "نیرو",
    ("device", "Output"): "خروجی",
    ("device", "Scale"): "مقیاس",
    ("device", "Advanced"): "پیشرفته",
    ("device", "Uses spooling service"): "استفاده از سرویس صف چاپ",
    ("device", "Interpolate paths"): "درون‌یابی مسیرها",
    ("device", "Step size"): "اندازهٔ گام",
    ("device", "Step time"): "زمان گام",
    ("device", "Test mode"): "حالت آزمایشی",
    ("device", "Job commands"): "فرمان‌های کار",
    ("device", "Before job"): "پیش از چاپ",
    ("device", "Commands here will get sent before starting a job"):
        "این فرمان‌ها پیش از شروع کار ارسال می‌شوند",
    ("device", "After job"): "پس از چاپ",
    ("device", "Commands here will get sent after finishing a job"):
        "این فرمان‌ها پس از پایان کار ارسال می‌شوند",
    ("device", "Connection commands"): "فرمان‌های اتصال",
    ("device", "After connect"): "پس از اتصال",
    ("device", "Commands here will get sent right after a connection is opened"):
        "این فرمان‌ها بلافاصله پس از برقراری اتصال ارسال می‌شوند",
    ("device", "Before disconnect"): "پیش از قطع اتصال",
    ("device", "Commands here will get sent right before a connection is closed"):
        "این فرمان‌ها درست پیش از قطع اتصال ارسال می‌شوند",
    ("device", "Live"): "زنده",
    ("device", "Abort job"): "لغو کار",
    ("device", "View all"): "نمایش کامل",
    ("device", "Clear plot"): "پاک کردن پیش‌نمایش",
    ("device", "Abort the current job"): "لغو کار جاری",
    ("device", "Resume"): "ادامه",
    ("device", "Pause"): "مکث",
    ("device", "Start"): "شروع",
    ("device", "Error starting job"): "خطا در شروع کار",
    ("device", "No file is open! Please open a file first."):
        "فایلی باز نیست. ابتدا یک فایل باز کنید.",
    ("device", "No device is setup! Please select Device->Setup from the menu."):
        "دستگاهی تنظیم نشده است. از منوی دستگاه، گزینهٔ تنظیم را انتخاب کنید.",
    ("device", "No configuration available."): "هیچ پیکربندی‌ای در دسترس نیست.",
    ("device", "Orientation"): "جهت صفحه",
    ("device", "Swap X/Y"): "جابه‌جایی محورهای X و Y",
    ("device", "Mirror X"): "آینه‌ای کردن محور X",
    ("device", "Mirror Y"): "آینه‌ای کردن محور Y",
    ("device", "Quality factor"): "ضریب کیفیت",

    # Job preparation and history
    ("job", "Graphic Rotation"): "چرخش طرح",
    ("job", "Rotate to save space"): "چرخش برای استفادهٔ بهتر از فضا",
    ("job", "Graphic Mirroring"): "قرینه‌سازی طرح",
    ("job", "Mirror about x-axis"): "قرینه نسبت به محور X",
    ("job", "Mirror about y-axis"): "قرینه نسبت به محور Y",
    ("job", "Graphic Spacing"): "فاصلهٔ طرح‌ها",
    ("job", "Plotting Order"): "ترتیب برش",
    ("job", "Reversed"): "معکوس",
    ("job", "Normal"): "عادی",
    ("job", "Shortest Path"): "کوتاه‌ترین مسیر",
    ("job", "Plot Weedlines"): "برش خطوط حاشیه",
    ("job", "Add weedline to plot"): "افزودن خط حاشیه به کل طرح",
    ("job", "Add weedline to copies"): "افزودن خط حاشیه به هر نسخه",
    ("job", "Weedline Padding"): "فاصلهٔ خط حاشیه",
    ("job", "Plot Area"): "محدودهٔ برش",
    ("job", "Plot Margins"): "حاشیه‌های برش",
    ("job", "Plot Alignment"): "تراز برش",
    ("job", "Align center horizontally"): "تراز افقی در مرکز",
    ("job", "Align center vertically"): "تراز عمودی در مرکز",
    ("job", "Plot Feeding"): "پیشروی متریال",
    ("job", "Return to origin"): "بازگشت به مبدأ",
    ("job", "Feed after"): "پیشروی پس از",
    ("job", "Jobs"): "کارها",
    ("job", "Open job"): "باز کردن کار",
    ("job", "Send job to device"): "ارسال کار به دستگاه",
    ("job", "Remove from list"): "حذف از فهرست",
    ("job", "Graphic Size"): "اندازهٔ طرح",
    ("job", "Lock aspect ratio"): "قفل نسبت ابعاد",
    ("job", "Fill to save space"): "چیدمان فشرده برای صرفه‌جویی در فضا",
    ("job", "Graphic"): "طرح",
    ("job", "Graphic Copies"): "تعداد نسخه‌ها",
    ("job", "Approve Job"): "تأیید کار",
    ("job", "Are you sure you want to start?"): "آیا از شروع کار مطمئن هستید؟",
    ("job", "Job"): "کار",
    ("job", "Name of the document"): "نام سند",
    ("job", "Duration"): "مدت‌زمان",
    ("job", "Estimated job duration based on given speed and the job size."):
        "مدت‌زمان تخمینی بر اساس سرعت و ابعاد طرح",
    ("job", "Material"): "متریال",
    ("job", "Estimated material usage"): "میزان تخمینی مصرف متریال",
    ("job", "Don't ask again"): "دیگر سؤال نکن",
    ("job", "Weedlines"): "خطوط حاشیه",
    ("job", "Layers"): "لایه‌ها",
    ("job", "Fill Colors"): "رنگ‌های زمینه",
    ("job", "Stroke Colors"): "رنگ‌های خطوط",
    ("job", "Row"): "ردیف",
    ("job", "Col"): "ستون",

    # Preview, protocols and controls
    ("preview", "Preview"): "پیش‌نمایش",
    ("protocols", "Mode"): "حالت",
    ("control", "Control"): "کنترل",
    ("control", "Lift head up"): "بالا بردن هد",
    ("control", "Put head down"): "پایین آوردن هد",
    ("control", "Set the virtual origin"): "تنظیم مبدأ مجازی",
    ("control", "move up"): "حرکت به بالا",
    ("control", "move left"): "حرکت به چپ",
    ("control", "move down"): "حرکت به پایین",
    ("control", "move right"): "حرکت به راست",
    ("control", "Return to virtual origin"): "بازگشت به مبدأ مجازی",
    ("control", "Return to the system origin (0,0)"):
        "بازگشت به مبدأ سیستم (۰،۰)",

    # Device filters
    ("filters", "Blade Offset"): "افست تیغه",
    ("filters", "Set to 0 to disable"): "برای غیرفعال‌سازی مقدار صفر وارد کنید",
    ("filters", "Cutoff angle"): "زاویهٔ آستانه",
    ("filters", "Overcut"): "برش اضافه",
}


class PersianTranslator(QTranslator):
    """A small Qt translator; untranslated strings fall back to their source."""

    def translate(self, context, source_text, disambiguation=None, n=-1):
        if context is None or source_text is None:
            return ""
        return _TRANSLATIONS.get((str(context), str(source_text)), str(source_text))


def install_persian_translator(workbench):
    """Install Persian translations and right-to-left layout on the Qt app."""
    from PyQt5.QtCore import Qt

    app = workbench.application._qapp
    translator = PersianTranslator(app)
    app.installTranslator(translator)
    app.setLayoutDirection(Qt.RightToLeft)
    workbench.translator = translator
    return translator
