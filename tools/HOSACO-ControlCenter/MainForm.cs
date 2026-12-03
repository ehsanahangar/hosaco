using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Ports;
using System.Linq;
using System.Management;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Security.Principal;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Hosaco.ControlCenter;

internal sealed class MainForm : Form
{
#if HOSACO_PATHCLIP_TEST_BUILD
    private const bool IsClipTestBuild = true;
    private const string PrinterName = "HOSACO HC-630 (Independent V1 PathClip Test Hardware Disabled)";
    private const string FileTestPrinterName = "HOSACO HC-630 (PathClip File Test)";
    private const string DriverName = "HOSACO HC-630 Independent V1 PathClip Test";
    private const string PackageVersionDirectory = "1.0.0-independent-v1-pathcliptest";
#else
    private const bool IsClipTestBuild = false;
    private const string PrinterName = "HOSACO HC-630 (Independent V1.1)";
    private const string FileTestPrinterName = "HOSACO HC-630 (File Output Test V1.1)";
    private const string DriverName = "HOSACO HC-630 Independent V1.1";
    private const string PackageVersionDirectory = "1.1.0-independent-v1";
#endif
    private const string PenCommand =
        "\r\n;IN;PA0,0;PU1000,1000;PD2600,1000;PD2600,2600;PD1000,2600;PD1000,1000;PU0,0;!PG;";
    private const string ResourcePrefix = "Hosaco.Package.";
    private static readonly string PackageRoot = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "HOSACO", "HC-630", "DriverPackage", PackageVersionDirectory);

    private readonly Label packageInfo = new(), status = new(), portLabel = new();
    private readonly LinkLabel attribution = new();
    private readonly TextBox log = new();
    private readonly ComboBox ports = new();
    private readonly CheckBox trust = new(), safeFileOutput = new(), blade = new(), paper = new(), online = new();
    private readonly Button language = new(), inspect = new(), install = new(), refresh = new();
    private readonly Button updatePort = new(), openProperties = new(), openPreferences = new(), portHelp = new(), send = new();
    private readonly GroupBox packageGroup = new(), connectionGroup = new(), pageSetupGroup = new(), testGroup = new();
    private readonly Label pageSetupInfo = new();
    private bool fa = false, busy, ciInstallTestMode;
    private string packageText = "";
    private bool packageReady;

    private static readonly (string Resource, string RelativePath)[] PackageFiles =
    {
        (ResourcePrefix + "HOSACO-HC630-V3.inf", "HOSACO-HC630-V3.inf"),
        (ResourcePrefix + "HOSACO-HC630-V3.cat", "HOSACO-HC630-V3.cat"),
        (ResourcePrefix + "HOSACO-HC630-V3.gpd", "HOSACO-HC630-V3.gpd"),
        (ResourcePrefix + "HOSACO-HC630-pipelineconfig.xml", "HOSACO-HC630-pipelineconfig.xml"),
        (ResourcePrefix + "HOSACO-HC630-TestSigning.cer", "HOSACO-HC630-TestSigning.cer"),
        (ResourcePrefix + "HOSACOFilter.dll", Path.Combine("amd64", "HOSACOFilter.dll"))
    };

    public MainForm(string[] args)
    {
        Text = "HOSACO HC-630 Printer Driver";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(760, 680);
        Size = new Size(900, 790);
        Font = new Font("Segoe UI", 9F);
        var root = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(16)
        };
        Controls.Add(root);

        var header = new FlowLayoutPanel { Width = 830, Height = 55, WrapContents = false };
        header.Controls.Add(new Label
        {
            Text = "HOSACO HC-630", Font = new Font("Segoe UI", 19, FontStyle.Bold),
            AutoSize = true, ForeColor = Color.FromArgb(24, 53, 82),
            Margin = new Padding(0, 5, 28, 0)
        });
        language.AutoSize = true;
        language.Click += (_, _) => { fa = !fa; Translate(); };
        header.Controls.Add(language);
        root.Controls.Add(header);

        status.AutoSize = true; status.Width = 820; status.Padding = new Padding(10);
        status.BackColor = Color.FromArgb(231, 240, 248);
        root.Controls.Add(status);

        SetupGroup(packageGroup, "Driver installation", 830, 150, root);
        packageInfo.AutoSize = true; packageInfo.Width = 790;
        Add(packageGroup, packageInfo);
        trust.AutoSize = true; Add(packageGroup, trust);
        inspect.AutoSize = true; inspect.Click += (_, _) => CheckPackage(true);
        Add(packageGroup, inspect);
        install.AutoSize = true; install.Click += async (_, _) => await RequestInstall();
        Add(packageGroup, install);

        SetupGroup(connectionGroup, "Printer connection", 830, 205, root);
        safeFileOutput.AutoSize = true;
        safeFileOutput.Checked = true;
        safeFileOutput.Enabled = !IsClipTestBuild;
        safeFileOutput.CheckedChanged += (_, _) =>
        {
            if (!safeFileOutput.Checked &&
                MessageBox.Show(this,
                    fa
                        ? "هشدار: با خروج از حالت امن، نصب روی پورت COM انتخابی فعال می‌شود و چاپ می‌تواند پلاتر واقعی را حرکت دهد. فقط با قلم نصب‌شده و پس از بررسی اتصال ادامه دهید. آیا حالت سخت‌افزاری را فعال می‌کنید؟"
                        : "Warning: leaving safe mode enables installation on the selected COM port; printing may move the physical plotter. Continue only with a pen installed and after checking the connection. Enable hardware mode?",
                    "HOSACO HC-630", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
            {
                safeFileOutput.Checked = true;
            }
            Translate();
        };
        Add(connectionGroup, safeFileOutput);
        portLabel.AutoSize = true; Add(connectionGroup, portLabel);
        ports.DropDownStyle = ComboBoxStyle.DropDownList; ports.Width = 180;
        Add(connectionGroup, ports);
        refresh.AutoSize = true; refresh.Click += (_, _) => RefreshPorts();
        Add(connectionGroup, refresh);
        updatePort.AutoSize = true; updatePort.Click += async (_, _) => await RequestPortUpdate();
        Add(connectionGroup, updatePort);
        openProperties.AutoSize = true; openProperties.Click += (_, _) => OpenPrinterProperties();
        Add(connectionGroup, openProperties);
        portHelp.AutoSize = true; portHelp.Click += (_, _) => ShowPortHelp();
        Add(connectionGroup, portHelp);

        SetupGroup(pageSetupGroup, "Print layout and preferences", 830, 135, root);
        pageSetupInfo.AutoSize = true;
        pageSetupInfo.MaximumSize = new Size(780, 0);
        Add(pageSetupGroup, pageSetupInfo);
        openPreferences.AutoSize = true;
        openPreferences.Click += (_, _) => OpenPrintingPreferences();
        Add(pageSetupGroup, openPreferences);

        SetupGroup(testGroup, "First hardware test — pen only", 830, 185, root);
        foreach (var check in new[] { blade, paper, online }) { check.AutoSize = true; Add(testGroup, check); }
        send.AutoSize = true; send.Click += async (_, _) => await SendTest();
        Add(testGroup, send);

        var logGroup = new GroupBox
        {
            Text = "Activity log", Width = 830, Height = 180,
            Padding = new Padding(10), Margin = new Padding(0, 10, 0, 0)
        };
        var logPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, Padding = new Padding(5)
        };
        log.Size = new Size(790, 135); log.Multiline = true; log.ReadOnly = true;
        log.ScrollBars = ScrollBars.Vertical; log.Font = new Font("Consolas", 9F);
        logPanel.Controls.Add(log); logGroup.Controls.Add(logPanel); root.Controls.Add(logGroup);

        attribution.AutoSize = true;
        attribution.Margin = new Padding(3, 10, 3, 0);
        attribution.Cursor = Cursors.Hand;
        attribution.LinkClicked += (_, _) =>
        {
            try
            {
                Process.Start(new ProcessStartInfo("https://ashkghalam.ir") { UseShellExecute = true });
            }
            catch (Exception ex)
            {
                WriteLog((fa ? "باز کردن وب‌سایت ناموفق بود: " : "Could not open website: ") + ex.Message);
            }
        };
        root.Controls.Add(attribution);

#if HOSACO_PATHCLIP_TEST_BUILD
        testGroup.Enabled = false;
        openPreferences.Enabled = false;
#endif
        Translate();
        packageReady = ExtractEmbeddedPackage();
        if (!IsClipTestBuild) RefreshPorts();
        CheckPackage(false);

        Shown += async (_, _) =>
        {
            if (args.Contains("--verify-package", StringComparer.OrdinalIgnoreCase))
            {
                Environment.ExitCode = CheckPackage(true) ? 0 : 1;
                Close();
            }
            else if (args.Contains("--ci-install-test", StringComparer.OrdinalIgnoreCase))
            {
                ciInstallTestMode = true;
                var ciLogPath = Path.Combine(AppContext.BaseDirectory, "ci-install-test.log");
                var exitCode = 1;
                try
                {
                    File.WriteAllText(ciLogPath, "HOSACO Control Center CI install test" + Environment.NewLine);
                    if (!string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("Refusing CI-only install test outside GitHub Actions.");
                    exitCode = await InstallPackage("NUL", ciTest: true) ? 0 : 1;
                }
                catch (Exception ex)
                {
                    WriteLog("CI installer test exception: " + ex);
                    exitCode = 1;
                }
                finally
                {
                    try { File.AppendAllText(ciLogPath, "ExitCode: " + exitCode + Environment.NewLine); } catch { }
                    Environment.ExitCode = exitCode;
                    Close();
                }
            }
            else if (args.Contains("--ci-file-install-test", StringComparer.OrdinalIgnoreCase))
            {
                ciInstallTestMode = true;
                var ciLogPath = Path.Combine(AppContext.BaseDirectory, "ci-install-test.log");
                var exitCode = 1;
                try
                {
                    File.WriteAllText(ciLogPath, "HOSACO Control Center CI file-port install test" + Environment.NewLine);
                    if (!string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("Refusing CI-only file-port test outside GitHub Actions.");
                    var captureFile = ArgumentValue(args, "--capture-file");
                    if (!IsAllowedCaptureFilePath(captureFile, ciTest: true))
                        throw new ArgumentException("CI capture file must be a .prn file under RUNNER_TEMP.");
                    exitCode = await InstallPackage(captureFile!, ciTest: true, fileCaptureTest: true) ? 0 : 1;
                }
                catch (Exception ex)
                {
                    WriteLog("CI file-port installer test exception: " + ex);
                    exitCode = 1;
                }
                finally
                {
                    try { File.AppendAllText(ciLogPath, "ExitCode: " + exitCode + Environment.NewLine); } catch { }
                    Environment.ExitCode = exitCode;
                    Close();
                }
            }
            else if (args.Contains("--install-file-test", StringComparer.OrdinalIgnoreCase))
            {
                if (!args.Contains("--trust-test-certificate", StringComparer.OrdinalIgnoreCase))
                {
                    MessageBox.Show(this, fa
                        ? "نصب بدون تأیید صریح گواهی آزمایشی مجاز نیست."
                        : "Installation requires explicit test-certificate consent.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                var captureFile = ArgumentValue(args, "--capture-file");
                if (!IsAllowedCaptureFilePath(captureFile, ciTest: false))
                {
                    MessageBox.Show(this, fa
                        ? "مسیر فایل Capture معتبر نیست."
                        : "The print-capture file path is invalid.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                await InstallPackage(captureFile!, fileCaptureTest: true);
            }
            else if (args.Contains("--install", StringComparer.OrdinalIgnoreCase))
            {
                if (IsClipTestBuild)
                {
                    WriteLog("PathClip Test installer refused hardware/COM installation mode.");
                    Environment.ExitCode = 2;
                    Close();
                    return;
                }
                if (!args.Contains("--trust-test-certificate", StringComparer.OrdinalIgnoreCase))
                {
                    MessageBox.Show(this, fa
                        ? "نصب از خط فرمان بدون تأیید صریح گواهی آزمایشی مجاز نیست. از دکمهٔ نصب در برنامه استفاده کنید."
                        : "Command-line installation requires explicit test-certificate consent. Use the Install button in the application.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                var port = ArgumentValue(args, "--port") ?? ports.SelectedItem?.ToString() ?? "";
                if (!IsValidPort(port))
                {
                    MessageBox.Show(this,
                        fa ? "پورت سخت‌افزاری معتبر نیست یا COM9 مسدود است."
                           : "The hardware port is invalid or COM9 is blocked.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                if (MessageBox.Show(this,
                    fa
                        ? $"تأیید نهایی سخت‌افزار: نصب صف روی {port}: انجام می‌شود. هر چاپ ارسالی به این صف ممکن است پلاتر واقعی را حرکت دهد. فقط با قلم نصب‌شده، تیغه خارج‌شده و پس از بررسی دستگاه ادامه دهید. نصب و ادامه؟"
                        : $"Final hardware confirmation: the queue will use {port}:. Any print sent to it may move the physical plotter. Continue only with a pen installed, blade removed and the machine checked. Install and continue?",
                    "HOSACO HC-630 — Hardware warning",
                    MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
                {
                    Close();
                    return;
                }
                await InstallPackage(port);
            }
            else if (args.Contains("--update-port", StringComparer.OrdinalIgnoreCase))
            {
                ShowPortHelp();
            }
        };
    }

    private static string? ArgumentValue(string[] args, string name)
    {
        for (var i = 0; i < args.Length - 1; i++)
            if (string.Equals(args[i], name, StringComparison.OrdinalIgnoreCase))
                return args[i + 1];
        return null;
    }

    private static void SetupGroup(GroupBox group, string title, int width, int height, FlowLayoutPanel root)
    {
        group.Text = title; group.Width = width; group.Height = height;
        group.Padding = new Padding(10); group.Margin = new Padding(0, 10, 0, 0);
        group.Controls.Clear();
        group.Controls.Add(new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(5)
        });
        root.Controls.Add(group);
    }

    private static void Add(GroupBox group, Control control) =>
        ((FlowLayoutPanel)group.Controls[0]).Controls.Add(control);

    private void Translate()
    {
        RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        RightToLeftLayout = fa;
        packageGroup.Text = fa ? "نصب درایور چاپگر" : "Driver installation";
        connectionGroup.Text = fa ? "اتصال چاپگر" : "Printer connection";
        pageSetupGroup.Text = fa ? "تنظیمات صفحه و چاپ" : "Page layout and print settings";
        pageSetupInfo.Text = fa
            ? "اندازهٔ استاندارد یا رول سفارشی و جهت عمودی/افقی را در تنظیمات واقعی چاپ ویندوز انتخاب کنید. خروجی فعلی در حالت عادی و بدون آینه است؛ گزینهٔ Mirror فعلاً فعال نیست، چون تعریف آن در GPD مانع ایجاد صف چاپ می‌شد. پیش‌نمایش طرح در نرم‌افزار طراحی مبدأ نمایش داده می‌شود."
            : "Choose a standard or custom roll size and portrait/landscape orientation in the real Windows driver preferences. The current production queue prints in Normal (unmirrored) mode; Mirror is not exposed because its GPD feature prevented queue creation. The design preview is shown by the originating design application.";
        testGroup.Text = fa ? "آزمون نخست سخت‌افزار — فقط قلم" : "First hardware test — pen only";
        language.Text = fa ? "English" : "فارسی";
        attribution.Text = fa
            ? "توسعه‌دهنده: احسان آهنگر | وب‌سایت: https://ashkghalam.ir"
            : "Developer: Ehsan Ahangar | Website: https://ashkghalam.ir";
        attribution.Links.Clear();
        const string website = "https://ashkghalam.ir";
        var websiteStart = attribution.Text.IndexOf(website, StringComparison.OrdinalIgnoreCase);
        if (websiteStart >= 0)
            attribution.Links.Add(websiteStart, website.Length, website);
        inspect.Text = fa ? "بررسی فایل‌های نصب" : "Inspect install package";
        install.Text = safeFileOutput.Checked
            ? (fa ? "نصب صف آزمایشی امن (ذخیرهٔ خروجی در فایل)" : "Install safe file-output test queue (save output to file)")
            : (fa ? "نصب صف مستقل روی پورت COM انتخابی" : "Install standalone queue on selected COM port");
        trust.Text = fa
            ? "گواهی آزمایشی خودامضا را برای همین رایانه مورد اعتماد قرار بده (نسخهٔ انتشار عمومی نیست)"
            : "Trust the self-signed test certificate on this PC (not a public-release signature)";
        safeFileOutput.Text = fa
            ? "حالت ایمن تست: خروجی چاپ در فایل ذخیره شود؛ هیچ COM یا پلاتری متصل نشود"
            : "Safe test mode: save print output to a file; do not connect to any COM port or plotter";
        portLabel.Text = fa ? "پورت CH341 متصل به HC-630 (فقط در حالت سخت‌افزاری):" : "CH341 COM port connected to HC-630 (hardware mode only):";
        portLabel.Enabled = !safeFileOutput.Checked;
        ports.Enabled = !safeFileOutput.Checked;
        refresh.Enabled = !safeFileOutput.Checked;
        updatePort.Enabled = !safeFileOutput.Checked;
        openProperties.Enabled = !safeFileOutput.Checked;
        portHelp.Enabled = !safeFileOutput.Checked;
        blade.Enabled = !safeFileOutput.Checked;
        paper.Enabled = !safeFileOutput.Checked;
        online.Enabled = !safeFileOutput.Checked;
        send.Enabled = !safeFileOutput.Checked;
        updatePort.Text = fa ? "راهنمای تنظیم دستی پورت صف مستقل" : "Manual port setup guide for standalone queue";
        openProperties.Text = fa ? "ویژگی‌های چاپگر و تنظیمات سریال" : "Printer properties and serial settings";
        openPreferences.Text = fa ? "باز کردن تنظیمات صفحه و چاپ" : "Open page and print preferences";
        portHelp.Text = fa ? "راهنمای تغییر COM و تنظیمات سریال" : "COM change and serial settings guide";
        blade.Text = fa ? "تیغه خارج شده و قلم نصب است" : "Blade removed; pen installed";
        paper.Text = fa ? "کاغذ ثابت است و مسیر هد خالی است" : "Paper secured; head travel area is clear";
        online.Text = fa ? "دستگاه روشن و ONLINE است" : "Plotter is powered on and ONLINE";
        send.Text = fa ? "ارسال مربع ۴۰×۴۰ میلی‌متر با قلم" : "Send 40 x 40 mm pen test";
        status.Text = fa ? "آماده — هنوز فرمان حرکتی ارسال نشده است." : "Ready — no movement command has been sent.";
        packageInfo.Text = packageText;
    }

    private bool ExtractEmbeddedPackage()
    {
        try
        {
            var assembly = typeof(MainForm).Assembly;
            Directory.CreateDirectory(PackageRoot);
            var extracted = 0;
            foreach (var (resource, relativePath) in PackageFiles)
            {
                using var input = assembly.GetManifestResourceStream(resource);
                if (input == null) continue;
                var destination = Path.Combine(PackageRoot, relativePath);
                Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
                using var output = new FileStream(destination, FileMode.Create, FileAccess.Write, FileShare.None);
                input.CopyTo(output);
                extracted++;
            }
            WriteLog((fa ? "فایل‌های تعبیه‌شدهٔ بسته استخراج شدند: " : "Embedded package files extracted: ") + extracted);
            return extracted == PackageFiles.Length;
        }
        catch (Exception ex)
        {
            WriteLog((fa ? "استخراج بسته ناموفق بود: " : "Package extraction failed: ") + ex.Message);
            return false;
        }
    }

    private bool CheckPackage(bool showLog)
    {
        var missing = PackageFiles
            .Select(x => Path.Combine(PackageRoot, x.RelativePath))
            .Where(x => !File.Exists(x))
            .Select(x => Path.GetFileName(x))
            .ToList();
        if (missing.Count != 0)
        {
            packageInfo.ForeColor = Color.Firebrick;
            packageText = (fa ? "بستهٔ نصب کامل در این فایل اجرایی تعبیه نشده است. فایل‌های مفقود: " : "This executable does not contain the complete signed driver package. Missing: ")
                + string.Join(", ", missing);
            packageReady = false;
            packageInfo.Text = packageText; install.Enabled = false;
            if (showLog) WriteLog(packageText);
            return false;
        }
        var inf = File.ReadAllText(Path.Combine(PackageRoot, "HOSACO-HC630-V3.inf"));
        var gpd = File.ReadAllText(Path.Combine(PackageRoot, "HOSACO-HC630-V3.gpd"));
        if (!inf.Contains(string.Concat("\"", DriverName, "\"=HOSACO_V3_INSTALL"), StringComparison.OrdinalIgnoreCase) ||
            !gpd.Contains(string.Concat("*ModelName: \"", DriverName, "\""), StringComparison.OrdinalIgnoreCase))
        {
            packageInfo.ForeColor = Color.Firebrick;
            packageText = "The embedded INF/GPD model identity does not match this installer build.";
            packageReady = false;
            packageInfo.Text = packageText; install.Enabled = false;
            if (showLog) WriteLog(packageText);
            return false;
        }
        var match = Regex.Match(inf, @"DriverVer\s*=\s*[^,]+,\s*([0-9.]+)", RegexOptions.IgnoreCase);
        packageInfo.ForeColor = Color.DarkGreen;
        packageText = (fa ? "بستهٔ کامل و امضاشدهٔ محلی · نسخهٔ " : "Complete locally signed package · version ")
            + (match.Success ? match.Groups[1].Value : "unknown");
        packageReady = true;
        packageInfo.Text = packageText; install.Enabled = true;
        if (showLog) WriteLog(packageText);
        return true;
    }

    private void RefreshPorts()
    {
        var previous = ports.SelectedItem?.ToString();
        var all = SerialPort.GetPortNames()
            .Where(port => !IsCom9(port))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .OrderBy(x => x, StringComparer.OrdinalIgnoreCase)
            .ToList();
        var ch341 = FindCh341Ports().Where(port => !IsCom9(port)).ToList();
        ports.Items.Clear();
        foreach (var port in ch341.Concat(all).Distinct(StringComparer.OrdinalIgnoreCase))
            ports.Items.Add(port);

        if (previous != null && ports.Items.Contains(previous)) ports.SelectedItem = previous;
        else if (ch341.Count == 1 && ports.Items.Contains(ch341[0])) ports.SelectedItem = ch341[0];
        else if (ports.Items.Contains("COM8")) ports.SelectedItem = "COM8";
        else if (ports.Items.Contains("COM7")) ports.SelectedItem = "COM7";
        else if (ports.Items.Count > 0) ports.SelectedIndex = 0;

        var found = ports.Items.Cast<string>().ToArray();
        WriteLog((fa ? "پورت‌های موجود: " : "Available ports: ") + (found.Length == 0 ? "none" : string.Join(", ", found)));
        if (ch341.Count == 1)
            WriteLog((fa ? "مبدل CH341 شناسایی شد: " : "CH341 adapter detected: ") + ch341[0]);
        else if (ch341.Count > 1)
            WriteLog((fa ? "چند مبدل CH341 یافت شد؛ پورت مربوط به پلاتر را انتخاب کنید." : "Several CH341 adapters found; select the one connected to the plotter."));
    }

    private static List<string> FindCh341Ports()
    {
        var found = new List<string>();
        try
        {
            using var searcher = new ManagementObjectSearcher(
                "SELECT Name, PNPDeviceID FROM Win32_PnPEntity WHERE " +
                "Name LIKE '%CH341%' OR Name LIKE '%CH340%' OR " +
                "PNPDeviceID LIKE '%VID_1A86&PID_7523%' OR " +
                "PNPDeviceID LIKE '%VID_4348&PID_5523%'");
            foreach (ManagementObject device in searcher.Get())
            {
                var name = device["Name"]?.ToString() ?? "";
                var match = Regex.Match(name, @"\((COM\d+)\)", RegexOptions.IgnoreCase);
                if (match.Success) found.Add(match.Groups[1].Value.ToUpperInvariant());
                device.Dispose();
            }
        }
        catch { }
        return found.Distinct(StringComparer.OrdinalIgnoreCase).ToList();
    }

    private async Task RequestInstall()
    {
        if (busy || !CheckPackage(true)) return;
        if (IsClipTestBuild && !safeFileOutput.Checked)
            throw new InvalidOperationException("The PathClip Test installer is restricted to file capture.");
        var fileCaptureTest = safeFileOutput.Checked;
        var selected = fileCaptureTest ? CreateUserCaptureFilePath() : ports.SelectedItem?.ToString();
        if (!fileCaptureTest && !IsValidPort(selected))
        {
            MessageBox.Show(this, fa ? "ابتدا پورت COM دستگاه را انتخاب کنید." : "Select the plotter COM port first.");
            return;
        }
        if (!trust.Checked)
        {
            MessageBox.Show(this, fa
                ? "برای نسخهٔ آزمایشی باید رضایت صریح خود را برای اعتماد به گواهی خودامضا اعلام کنید."
                : "For this test build, explicitly consent to trusting its self-signed certificate.");
            return;
        }
        var prompt = fileCaptureTest
            ? (fa
                ? $"صف مستقل «{FileTestPrinterName}» برای آزمون خروجی فایل ساخته می‌شود. خروجی چاپ فقط در این فایل ذخیره می‌شود:\n{selected}\nهیچ پورت COM یا دستگاه فیزیکی استفاده نمی‌شود. صف‌های قبلی تغییر نمی‌کنند. ادامه؟"
                : $"A separate '{FileTestPrinterName}' queue will be created for file-output testing. Print output will be saved only to:\n{selected}\nNo COM port or physical device will be used. Existing queues will not be changed. Continue?")
            : (fa
                ? $"صف مستقل «{PrinterName}» روی {selected}: ساخته می‌شود. چاپ به این پورت COM می‌تواند باعث حرکت دستگاه واقعی شود. فقط با قلم نصب‌شده و پس از تأیید ایمنی ادامه دهید. صف‌های قبلی تغییر نمی‌کنند. ادامه؟"
                : $"A separate queue '{PrinterName}' will be created on {selected}:. Printing to this COM port can move the physical plotter. Continue only with a pen installed and after confirming hardware safety. Existing queues will not be changed. Continue?");
        if (MessageBox.Show(this, prompt, "HOSACO HC-630", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
            return;

        if (!IsAdmin())
        {
            LaunchElevated(fileCaptureTest ? "--install-file-test" : "--install",
                selected!, trustConsentConfirmed: true, captureFile: fileCaptureTest);
            return;
        }
        await InstallPackage(selected!, fileCaptureTest: fileCaptureTest);
    }

    private async Task<bool> InstallPackage(string selected, bool ciTest = false, bool fileCaptureTest = false)
    {
        if (IsClipTestBuild && !fileCaptureTest)
            throw new InvalidOperationException("The PathClip Test build cannot install a hardware/COM queue.");
        if (busy) return false;
        if (!CheckPackage(false)) throw new FileNotFoundException("The embedded driver package is incomplete.");
        if (ciTest && !fileCaptureTest)
        {
            if (!string.Equals(selected, "NUL", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("NUL CI install test is restricted to the NUL port.");
        }
        else if (fileCaptureTest)
        {
            if (!IsAllowedCaptureFilePath(selected, ciTest))
                throw new ArgumentException("Invalid print-capture file path.");
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(selected))!);
        }
        else if (!IsValidPort(selected))
        {
            throw new ArgumentException("Invalid or unavailable COM port.");
        }
        if (!IsAdmin()) throw new InvalidOperationException("Administrator rights are required.");

        busy = true; install.Enabled = false;
        try
        {
            var certPath = Path.Combine(PackageRoot, "HOSACO-HC630-TestSigning.cer");
            using var cert = new X509Certificate2(certPath);
            if (cert.HasPrivateKey || cert.Subject != cert.Issuer)
                throw new InvalidDataException("Unexpected public self-signed test certificate.");
            AddCertificate(StoreName.Root, cert);
            AddCertificate(StoreName.TrustedPublisher, cert);
            WriteLog(fa ? "گواهی آزمایشی در مخازن محلی ثبت شد." : "Test certificate added to local trust stores.");

            SetStatus(fa ? "در حال ثبت بسته V3 در Driver Store..." : "Staging V3 package in Driver Store...");
            var inf = Path.Combine(PackageRoot, "HOSACO-HC630-V3.inf");
            var stage = await RunPowerShell(
                "$ErrorActionPreference='Stop'; " +
                "$help = (& pnputil.exe /? 2>&1 | Out-String); " +
                "if ($help -match '(?i)/add-driver') { & pnputil.exe /add-driver '" + PsQuote(inf) + "' } " +
                "else { & pnputil.exe -a '" + PsQuote(inf) + "' }; " +
                "if ($LASTEXITCODE -ne 0) { throw ('pnputil exit code: ' + $LASTEXITCODE) }");
            WriteLog(stage.Output);
            if (stage.ExitCode != 0) throw new InvalidOperationException("pnputil failed: " + stage.Output);

            var publishedInf = FindPublishedInf(inf);
            if (publishedInf == null)
                throw new InvalidOperationException("The signed package was staged, but its published oem INF could not be identified safely.");

            SetStatus(fa ? "در حال ثبت درایور V3 و ایجاد صف مستقل..." : "Registering V3 driver and creating a separate queue...");
            var portName = ciTest && !fileCaptureTest
                ? "NUL:"
                : fileCaptureTest ? Path.GetFullPath(selected) : selected.ToUpperInvariant() + ":";
            var queueName = fileCaptureTest ? FileTestPrinterName : PrinterName;
            var script =
                "$ErrorActionPreference='Stop'; $driver='" + PsQuote(DriverName) + "'; $printer='" + PsQuote(queueName) + "'; $port='" + PsQuote(portName) + "'; " +
                "$sourceInf='" + PsQuote(inf) + "'; $publishedInfPath=Join-Path $env:windir ('INF\\' + '" + PsQuote(publishedInf) + "'); " +
                "if (!(Test-Path -LiteralPath $sourceInf)) { throw ('Original package INF missing: ' + $sourceInf) }; " +
                "if (!(Test-Path -LiteralPath $publishedInfPath)) { throw ('Published Driver Store INF missing: ' + $publishedInfPath) }; " +
                "if (Get-Printer -Name $printer -ErrorAction SilentlyContinue) { throw ('Refusing to modify an existing printer queue: ' + $printer) }; " +
                "$existingDriver = Get-PrinterDriver -Name $driver -ErrorAction SilentlyContinue; " +
                "if ($existingDriver) { " +
                "  $existingInf = [string]$existingDriver.InfPath; " +
                "  if (!(Test-Path -LiteralPath $existingInf)) { throw ('Existing driver INF is unavailable: ' + $existingInf) }; " +
                "  $existingPackageRoot = Split-Path -Parent $existingInf; " +
                "  $sourcePackageRoot = Split-Path -Parent $sourceInf; " +
                "  function Get-HosacoFileSha256([string]$path) { " +
                "    $sha = [System.Security.Cryptography.SHA256]::Create(); " +
                "    try { $bytes = [System.IO.File]::ReadAllBytes($path); [System.BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') } " +
                "    finally { $sha.Dispose() } " +
                "  }; " +
                "  $relativeFiles = @('HOSACO-HC630-V3.inf','HOSACO-HC630-V3.cat','HOSACO-HC630-V3.gpd','HOSACO-HC630-pipelineconfig.xml','amd64\\HOSACOFilter.dll'); " +
                "  foreach ($relativeFile in $relativeFiles) { " +
                "    $sourceFile = Join-Path $sourcePackageRoot $relativeFile; " +
                "    $existingFile = Join-Path $existingPackageRoot $relativeFile; " +
                "    if (!(Test-Path -LiteralPath $sourceFile) -or !(Test-Path -LiteralPath $existingFile)) { throw ('Existing driver package is incomplete: ' + $relativeFile) }; " +
                "    $sourceHash = Get-HosacoFileSha256 $sourceFile; " +
                "    $existingHash = Get-HosacoFileSha256 $existingFile; " +
                "    if ($existingHash -ne $sourceHash) { throw ('Refusing to use a different registered driver package file: ' + $relativeFile) }; " +
                "  }; " +
                "  Write-Output ('Reusing the byte-identical registered V3 driver package: ' + $driver); " +
                "} else { Add-PrinterDriver -Name $driver -InfPath $publishedInfPath -PrinterEnvironment 'Windows x64' -ErrorAction Stop }; " +
                "if (!(Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $port -ErrorAction Stop }; " +
                "Add-Printer -Name $printer -DriverName $driver -PortName $port -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop; " +
                "$q=Get-Printer -Name $printer -ErrorAction Stop; " +
                "if ($q.DriverName -ne $driver -or $q.PortName -ne $port -or $q.PrintProcessor -ne 'WinPrint' -or $q.Datatype -ne 'RAW') { throw 'Queue verification failed.' }; " +
                "$q | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String | Write-Output";
            var registered = await RunPowerShell(script);
            WriteLog(registered.Output);
            if (registered.ExitCode != 0)
                throw new InvalidOperationException("Driver registration or queue creation failed: " + registered.Output);

            SetStatus(fa
                ? "درایور V3 ثبت شد و صف مستقل ایجاد شد؛ پورت: " + portName
                : "V3 driver registered and separate queue created; port: " + portName);
            if (!ciTest)
            {
                var completion = fileCaptureTest
                    ? (fa
                        ? "صف آزمایشی ساخته شد. در نرم‌افزار طراحی، چاپگر «" + queueName + "» را انتخاب کنید. خروجی در این فایل ذخیره می‌شود:\n" + portName
                        : "The safe test queue is ready. In your design application choose '" + queueName + "'. Print output will be saved to:\n" + portName)
                    : (fa
                        ? "درایور نصب شد. برای پیکربندی سریال، تنظیمات چاپگر را باز کنید و در زبانه Ports گزینه Configure Port را انتخاب کنید."
                        : "Driver installed. To configure serial communication, open Printer Properties and choose Configure Port on the Ports tab.");
                MessageBox.Show(this, completion, "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
            return true;
        }
        catch (Exception ex)
        {
            if (ciTest)
            {
                WriteLog(ex.ToString());
                SetStatus("CI installer installation test failed.");
            }
            else
            {
                ShowError(ex);
            }
            return false;
        }
        finally { busy = false; install.Enabled = packageReady; }
    }

    private Task RequestPortUpdate()
    {
        ShowPortHelp();
        return Task.CompletedTask;
    }

    private void OpenPrinterProperties()
    {
        try
        {
            var start = new ProcessStartInfo("rundll32.exe")
            {
                UseShellExecute = true,
                Arguments = "printui.dll,PrintUIEntry /p /n \"" + PrinterName + "\""
            };
            Process.Start(start);
            ShowPortHelp();
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private void OpenPrintingPreferences()
    {
        try
        {
            var start = new ProcessStartInfo("rundll32.exe")
            {
                UseShellExecute = true,
                Arguments = "printui.dll,PrintUIEntry /e /n \"" + PrinterName + "\""
            };
            Process.Start(start);
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private void ShowPortHelp()
    {
        var message = fa
            ? "تنظیم ارتباط سریال HC-630:\n\n" +
              "1) در پنجرهٔ Printer Properties زبانهٔ Ports را باز کنید.\n" +
              "2) پورت COM فعال چاپگر را انتخاب و Configure Port را بزنید.\n" +
              "3) مقدارها را دقیقاً چنین قرار دهید:\n" +
              "   Bits per second: 9600\n   Data bits: 8\n   Parity: None\n   Stop bits: 1\n   Flow control: Xon / Xoff\n" +
              "4) DTR و RTS باید خاموش باشند، اگر گزینه‌شان نمایش داده شد.\n\n" +
              "اگر شمارهٔ COM تغییر کرد، فقط صف مستقل HOSACO HC-630 (Standalone) را از همین پنجره و به‌صورت دستی تنظیم کنید. این ابزار عمداً پورت هیچ صفی را خودکار تغییر نمی‌دهد. COM9 نیز در این ابزار مسدود است."
            : "HC-630 serial settings:\n\n" +
              "1) In Printer Properties, open the Ports tab.\n" +
              "2) Select the COM port for the standalone HOSACO queue and click Configure Port.\n" +
              "3) Set: 9600 baud, 8 data bits, None parity, 1 stop bit, Xon/Xoff flow control.\n" +
              "4) Keep DTR and RTS disabled if those options are shown.\n\n" +
              "When the COM number changes, configure only the separate HOSACO HC-630 (Standalone) queue manually in this dialog. This tool never changes a queue port automatically. COM9 is blocked in this tool.";
        MessageBox.Show(this, message, fa ? "راهنمای پورت سریال" : "Serial port guide",
            MessageBoxButtons.OK, MessageBoxIcon.Information);
    }

    private async Task SendTest()
    {
        if (busy) return;
        if (!blade.Checked || !paper.Checked || !online.Checked)
        {
            MessageBox.Show(this, fa ? "هر سه مورد ایمنی باید تأیید شوند." : "Confirm all three safety checks first.", "Safety check");
            return;
        }
        var selected = ports.SelectedItem?.ToString();
        if (!IsValidPort(selected))
        {
            MessageBox.Show(this, fa ? "ابتدا پورت COM دستگاه را انتخاب کنید." : "Select the plotter COM port first.");
            return;
        }
        var prompt = fa
            ? $"مربع ۴۰×۴۰ میلی‌متر از نقطهٔ ۲۵،۲۵ روی {selected} ارسال می‌شود. فقط با قلم نصب‌شده ادامه دهید. ارسال؟"
            : $"Send a 40 x 40 mm square from 25,25 mm to {selected}? Continue only with a pen installed.";
        if (MessageBox.Show(this, prompt, "Final safety check", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) return;

        busy = true; send.Enabled = false;
        try
        {
            SetStatus(fa ? "در حال ارسال مربع آزمایشی..." : "Sending pen test square...");
            await Task.Run(() =>
            {
                using var serial = new SerialPort(selected!, 9600, Parity.None, 8, StopBits.One)
                {
                    Handshake = Handshake.XOnXOff,
                    DtrEnable = false, RtsEnable = false, WriteTimeout = 5000
                };
                serial.Open();
                serial.Write(PenCommand);
                serial.BaseStream.Flush();
            });
            SetStatus(fa ? "فرمان ارسال شد؛ حرکت دستگاه را زیر نظر بگیرید." : "Command sent; supervise plotter movement.");
        }
        catch (Exception ex) { ShowError(ex); }
        finally { busy = false; send.Enabled = true; }
    }

    private static async Task<(int ExitCode, string Output)> RunPowerShell(string script)
    {
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(script));
        using var process = new Process();
        process.StartInfo = new ProcessStartInfo("powershell.exe")
        {
            UseShellExecute = false, CreateNoWindow = true,
            RedirectStandardOutput = true, RedirectStandardError = true
        };
        foreach (var arg in new[] { "-NoLogo", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-EncodedCommand", encoded })
            process.StartInfo.ArgumentList.Add(arg);
        if (!process.Start()) throw new InvalidOperationException("Could not start Windows PowerShell.");
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        await process.WaitForExitAsync();
        return (process.ExitCode, (await stdout) + Environment.NewLine + (await stderr));
    }

    private static string? FindPublishedInf(string sourceInf)
    {
        try
        {
            var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "INF");
            using var sha = SHA256.Create();
            var target = Convert.ToHexString(sha.ComputeHash(File.ReadAllBytes(sourceInf)));
            foreach (var candidate in Directory.EnumerateFiles(root, "oem*.inf"))
            {
                try
                {
                    var hash = Convert.ToHexString(sha.ComputeHash(File.ReadAllBytes(candidate)));
                    if (string.Equals(hash, target, StringComparison.OrdinalIgnoreCase))
                        return Path.GetFileName(candidate);
                }
                catch { }
            }
        }
        catch { }
        return null;
    }

    private static string CreateUserCaptureFilePath()
    {
        var folder = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments),
            "HOSACO HC-630 Test Output");
        var prefix = IsClipTestBuild ? "HC630-PathClipTest-" : "HC630-Independent-";
        return Path.Combine(folder, prefix + DateTime.Now.ToString("yyyyMMdd-HHmmss-fff") + ".prn");
    }

    private static bool IsAllowedCaptureFilePath(string? path, bool ciTest)
    {
        if (string.IsNullOrWhiteSpace(path)) return false;
        try
        {
            var fullPath = Path.GetFullPath(path);
            if (!fullPath.EndsWith(".prn", StringComparison.OrdinalIgnoreCase)) return false;
            var root = ciTest
                ? Environment.GetEnvironmentVariable("RUNNER_TEMP")
                : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "HOSACO HC-630 Test Output");
            if (string.IsNullOrWhiteSpace(root)) return false;
            var fullRoot = Path.GetFullPath(root).TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)
                + Path.DirectorySeparatorChar;
            return fullPath.StartsWith(fullRoot, StringComparison.OrdinalIgnoreCase);
        }
        catch { return false; }
    }

    private static string PsQuote(string value) => value.Replace("'", "''");
    private static bool IsCom9(string? port) =>
        string.Equals(port?.Trim(), "COM9", StringComparison.OrdinalIgnoreCase);

    private static bool IsValidPort(string? port) =>
        !string.IsNullOrWhiteSpace(port) &&
        !IsCom9(port) &&
        Regex.IsMatch(port.Trim(), @"^COM\d+$", RegexOptions.IgnoreCase) &&
        SerialPort.GetPortNames().Contains(port.Trim(), StringComparer.OrdinalIgnoreCase);

    private static void AddCertificate(StoreName name, X509Certificate2 cert)
    {
        using var store = new X509Store(name, StoreLocation.LocalMachine);
        store.Open(OpenFlags.ReadWrite);
        if (store.Certificates.Find(X509FindType.FindByThumbprint, cert.Thumbprint, false).Count == 0)
            store.Add(cert);
    }

    private void LaunchElevated(string mode, string port, bool trustConsentConfirmed = false, bool captureFile = false)
    {
        try
        {
            var start = new ProcessStartInfo(Environment.ProcessPath!)
            {
                UseShellExecute = true, Verb = "runas"
            };
            start.ArgumentList.Add(mode);
            start.ArgumentList.Add(captureFile ? "--capture-file" : "--port");
            start.ArgumentList.Add(port);
            if (trustConsentConfirmed)
                start.ArgumentList.Add("--trust-test-certificate");
            Process.Start(start);
            SetStatus(fa ? "نسخهٔ دارای دسترسی مدیر اجرا شد." : "Started an elevated instance.");
        }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            SetStatus(fa ? "درخواست دسترسی مدیر لغو شد." : "Administrator approval was cancelled.");
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private static bool IsAdmin()
    {
        using var id = WindowsIdentity.GetCurrent();
        return new WindowsPrincipal(id).IsInRole(WindowsBuiltInRole.Administrator);
    }

    private void WriteLog(string value)
    {
        if (InvokeRequired) { BeginInvoke(new Action(() => WriteLog(value))); return; }
        if (!string.IsNullOrWhiteSpace(value))
        {
            var line = $"[{DateTime.Now:HH:mm:ss}] {value.Trim()}{Environment.NewLine}";
            log.AppendText(line);
            if (ciInstallTestMode)
            {
                try { File.AppendAllText(Path.Combine(AppContext.BaseDirectory, "ci-install-test.log"), line); }
                catch { }
            }
        }
    }

    private void SetStatus(string value)
    {
        status.Text = value;
        WriteLog(value);
    }

    private void ShowError(Exception ex)
    {
        SetStatus((fa ? "خطا: " : "Error: ") + ex.Message);
        WriteLog(ex.ToString());
        MessageBox.Show(this, ex.Message, "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
