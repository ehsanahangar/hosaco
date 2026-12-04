using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Globalization;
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
using System.Xml;
using System.Xml.Linq;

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
    private const string PrinterName = "HOSACO HC-630 (Independent V1.2)";
    private const string FileTestPrinterName = "HOSACO HC-630 (File Output Test V1.2)";
    private const string DriverName = "HOSACO HC-630 Independent V1.2";
    private const string PackageVersionDirectory = "1.2.0-independent-v1.2";
#endif
    private const string PenCommand =
        "\r\n;IN;PA0,0;PU1000,1000;PD2600,1000;PD2600,2600;PD1000,2600;PD1000,1000;PU0,0;!PG;";
    private const string ResourcePrefix = "Hosaco.Package.";
    private static readonly string PackageRoot = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "HOSACO", "HC-630", "DriverPackage", PackageVersionDirectory);

    private readonly Label packageInfo = new(), status = new(), portLabel = new(), queueInfo = new(), certificateInfo = new();
    private readonly LinkLabel attribution = new();
    private readonly TextBox log = new();
    private readonly ComboBox ports = new();
    private readonly CheckBox trust = new(), safeFileOutput = new(), blade = new(), paper = new(), online = new();
    private readonly Button language = new(), inspect = new(), install = new(), refresh = new();
    private readonly Button updatePort = new(), openProperties = new(), openPreferences = new(), portHelp = new(), send = new();
    private readonly GroupBox packageGroup = new(), connectionGroup = new(), pageSetupGroup = new(), testGroup = new();
    private readonly Label pageSetupInfo = new(), materialLabel = new(), widthLabel = new(), lengthLabel = new(), materialNote = new();
    private readonly ComboBox materialProfile = new();
    private readonly NumericUpDown materialWidth = new(), materialLength = new();
    private readonly CheckBox mirrorOutput = new();
    private readonly Button saveMediaProfile = new(), previewGuide = new();
    private readonly TabControl wizardTabs = new();
    private readonly ProgressBar wizardProgress = new(), installProgress = new();
    private readonly Label wizardStepInfo = new(), reviewSummary = new(), reviewSafety = new(), completionInfo = new();
    private readonly FlowLayoutPanel wizardNavigation = new();
    private readonly Button backStep = new(), nextStep = new(), cancelStep = new(), doneProperties = new();
    private readonly GroupBox reviewGroup = new();
    private bool fa = false, busy, ciInstallTestMode, suppressSettingsEvents, installFailed;
    private int wizardPageIndex;
    private string packageText = "", completionMessage = "";
    private bool packageReady;
    private const decimal MinimumMediaMm = 30m;
    private const decimal MaximumMediaWidthMm = 610m;
    private const decimal MaximumMediaLengthMm = 4980m;
    private static readonly string SettingsDirectory = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "HOSACO", "HC-630");
    private static readonly string SettingsFile = Path.Combine(SettingsDirectory, "settings.ini");
    private static readonly string[] MaterialKeys = { "General", "Vinyl", "Paper", "HeatTransfer", "Other" };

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
        Text = "HOSACO HC-630 Printer Driver | Setup Wizard 1.3.1";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(980, 740);
        Size = new Size(1180, 900);
        Font = new Font("Segoe UI", 9F);
        BackColor = Color.FromArgb(245, 247, 250);
        var root = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(18),
            BackColor = Color.FromArgb(245, 247, 250)
        };
        Controls.Add(root);

        var header = new FlowLayoutPanel
        {
            Width = 1080, Height = 66, WrapContents = false,
            FlowDirection = FlowDirection.LeftToRight, Padding = new Padding(4, 2, 4, 2),
            BackColor = Color.FromArgb(245, 247, 250)
        };
        header.Controls.Add(new Label
        {
            Text = "HOSACO HC-630", Font = new Font("Segoe UI", 21, FontStyle.Bold),
            AutoSize = true, ForeColor = Color.FromArgb(24, 53, 82),
            Margin = new Padding(0, 7, 18, 0)
        });
        header.Controls.Add(new Label
        {
            Text = "Independent Driver Setup Wizard  |  Version 1.3.1",
            AutoSize = true, ForeColor = Color.FromArgb(92, 105, 121),
            Margin = new Padding(0, 18, 20, 0)
        });
        language.AutoSize = true;
        language.Click += (_, _) =>
        {
            fa = !fa;
            header.FlowDirection = fa ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
            root.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
            Translate();
        };
        header.Controls.Add(language);
        root.Controls.Add(header);

        status.AutoSize = false; status.Width = 1060; status.Height = 54;
        status.Padding = new Padding(14);
        status.TextAlign = ContentAlignment.MiddleLeft;
        status.Font = new Font("Segoe UI", 10F, FontStyle.Bold);
        status.ForeColor = Color.FromArgb(31, 65, 98);
        status.BackColor = Color.FromArgb(228, 239, 249);
        status.Margin = new Padding(0, 2, 0, 4);
        root.Controls.Add(status);

        SetupGroup(packageGroup, "Driver installation", 1080, 190, root);
        packageInfo.AutoSize = true; packageInfo.Width = 1020;
        packageInfo.ForeColor = Color.FromArgb(32, 112, 78);
        Add(packageGroup, packageInfo);
        certificateInfo.AutoSize = true;
        certificateInfo.MaximumSize = new Size(1020, 0);
        certificateInfo.ForeColor = Color.FromArgb(92, 105, 121);
        Add(packageGroup, certificateInfo);
        trust.AutoSize = true; Add(packageGroup, trust);
        inspect.AutoSize = true; inspect.Click += (_, _) => CheckPackage(true);
        Add(packageGroup, inspect);
        install.AutoSize = true; install.Click += async (_, _) => await RequestInstall();
        Add(packageGroup, install);

        SetupGroup(connectionGroup, "Printer connection", 1080, 285, root);
        safeFileOutput.AutoSize = true;
        safeFileOutput.Checked = false;
        safeFileOutput.Enabled = !IsClipTestBuild;
        safeFileOutput.Visible = false;
        safeFileOutput.CheckedChanged += (_, _) => Translate();
        portLabel.AutoSize = true; Add(connectionGroup, portLabel);
        queueInfo.AutoSize = true;
        queueInfo.MaximumSize = new Size(1020, 0);
        queueInfo.Padding = new Padding(8);
        queueInfo.BackColor = Color.FromArgb(236, 241, 247);
        Add(connectionGroup, queueInfo);
        ports.DropDownStyle = ComboBoxStyle.DropDownList; ports.Width = 210;
        Add(connectionGroup, ports);
        refresh.AutoSize = true; refresh.Click += (_, _) => { RefreshPorts(); RefreshPrinterQueueStatus(); };
        Add(connectionGroup, refresh);
        updatePort.AutoSize = true; updatePort.Click += async (_, _) => await RequestPortUpdate();
        Add(connectionGroup, updatePort);
        openProperties.AutoSize = true; openProperties.Click += (_, _) => OpenPrinterProperties();
        Add(connectionGroup, openProperties);
        portHelp.AutoSize = true; portHelp.Click += (_, _) => ShowPortHelp();
        Add(connectionGroup, portHelp);

        SetupGroup(pageSetupGroup, "Page layout and print settings", 1080, 365, root);
        pageSetupInfo.AutoSize = true;
        pageSetupInfo.MaximumSize = new Size(780, 0);
        Add(pageSetupGroup, pageSetupInfo);
        mirrorOutput.AutoSize = true;
        mirrorOutput.Checked = true;
        mirrorOutput.CheckedChanged += (_, _) => { if (!suppressSettingsEvents) SaveMirrorPreference(); };
        Add(pageSetupGroup, mirrorOutput);
        var materialRow = new FlowLayoutPanel
        {
            Width = 1020, Height = 38, WrapContents = false, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 3, 0, 0)
        };
        materialLabel.AutoSize = true; materialLabel.Margin = new Padding(3, 8, 8, 0);
        materialRow.Controls.Add(materialLabel);
        materialProfile.DropDownStyle = ComboBoxStyle.DropDownList; materialProfile.Width = 165;
        materialProfile.Items.AddRange(new object[] { "General", "Vinyl", "Paper", "Heat transfer", "Other" });
        materialProfile.SelectedIndex = 0;
        materialRow.Controls.Add(materialProfile);
        Add(pageSetupGroup, materialRow);
        var sizeRow = new FlowLayoutPanel
        {
            Width = 1020, Height = 38, WrapContents = false, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 2, 0, 0)
        };
        widthLabel.AutoSize = true; widthLabel.Margin = new Padding(3, 8, 5, 0);
        sizeRow.Controls.Add(widthLabel);
        ConfigureMillimetres(materialWidth, 610m, MaximumMediaWidthMm);
        sizeRow.Controls.Add(materialWidth);
        lengthLabel.AutoSize = true; lengthLabel.Margin = new Padding(10, 8, 5, 0);
        sizeRow.Controls.Add(lengthLabel);
        ConfigureMillimetres(materialLength, 1000m, MaximumMediaLengthMm);
        sizeRow.Controls.Add(materialLength);
        Add(pageSetupGroup, sizeRow);
        materialNote.AutoSize = true; materialNote.MaximumSize = new Size(780, 0);
        Add(pageSetupGroup, materialNote);
        saveMediaProfile.AutoSize = true;
        saveMediaProfile.Click += async (_, _) => await SaveMediaProfile();
        Add(pageSetupGroup, saveMediaProfile);
        previewGuide.AutoSize = true;
        previewGuide.Click += (_, _) => ShowFreeHandPreviewGuide();
        Add(pageSetupGroup, previewGuide);
        openPreferences.AutoSize = true;
        openPreferences.Click += (_, _) => OpenPrintingPreferences();
        Add(pageSetupGroup, openPreferences);

        // Hardware acceptance was already confirmed by the owner.
        // The released Control Center intentionally has no repeat motion-test button.

        var logGroup = new GroupBox
        {
            Text = "Diagnostics", Width = 1080, Height = 150,
            Padding = new Padding(10), Margin = new Padding(0, 10, 0, 0)
        };
        var logPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, Padding = new Padding(5)
        };
        log.Size = new Size(1020, 105); log.Multiline = true; log.ReadOnly = true;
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
        openPreferences.Enabled = false;
#endif
        BuildInstallerWizard(root, header, logGroup, logPanel, attribution);
        Translate();
        packageReady = ExtractEmbeddedPackage();
        LoadSettings();
        if (!IsClipTestBuild)
        {
            RefreshPorts();
            RefreshPrinterQueueStatus();
        }
        CheckPackage(false);

        Shown += async (_, _) =>
        {
            if (args.Contains("--verify-package", StringComparer.OrdinalIgnoreCase))
            {
                Environment.ExitCode = CheckPackage(true) ? 0 : 1;
                Close();
            }
            else if (args.Contains("--verify-installer-ui", StringComparer.OrdinalIgnoreCase))
            {
                var valid = wizardTabs.TabPages.Count == 6 &&
                            wizardTabs.SelectedIndex == 0 &&
                            wizardProgress.Maximum == 4 &&
                            wizardProgress.Value == 1 &&
                            !safeFileOutput.Visible;
                WriteLog(valid
                    ? "Installer wizard UI structure: PASS (welcome, connection, media, review, progress, completion)."
                    : "Installer wizard UI structure: FAIL.");
                Environment.ExitCode = valid ? 0 : 1;
                Close();
            }
            else if (args.Contains("--verify-powershell-error-decoder", StringComparer.OrdinalIgnoreCase))
            {
                var valid = VerifyPowerShellErrorDecoder();
                WriteLog(valid
                    ? "PowerShell plain-text and CLIXML error decoding: PASS."
                    : "PowerShell plain-text and CLIXML error decoding: FAIL.");
                Environment.ExitCode = valid ? 0 : 1;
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
                        ? "نصب بدون تأیید صریح گواهی امضای محلی مجاز نیست."
                        : "Installation requires explicit local signing-certificate consent.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                var port = ArgumentValue(args, "--port") ?? "";
                if (!IsValidPort(port))
                {
                    MessageBox.Show(this,
                        fa ? "پورت سخت‌افزاری معتبر نیست یا COM9 مسدود است."
                           : "The hardware port is invalid or COM9 is blocked.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                if (ports.Items.Contains(port)) ports.SelectedItem = port;
                trust.Checked = true;
                UpdateReviewSummary();
                SetWizardPage(3);
                await RequestInstall(args.Contains("--confirmed-hardware", StringComparer.OrdinalIgnoreCase));
            }
            else if (args.Contains("--apply-media-settings", StringComparer.OrdinalIgnoreCase))
            {
                try
                {
                    if (!IsAdmin()) throw new InvalidOperationException("Administrator rights are required to register a Windows paper form.");
                    var width = ParseMediaArgument(args, "--media-width", MinimumMediaMm, MaximumMediaWidthMm);
                    var length = ParseMediaArgument(args, "--media-length", MinimumMediaMm, MaximumMediaLengthMm);
                    var mirror = string.Equals(ArgumentValue(args, "--mirror"), "1", StringComparison.OrdinalIgnoreCase);
                    var material = ArgumentValue(args, "--material") ?? "General";
                    if (!MaterialKeys.Contains(material, StringComparer.OrdinalIgnoreCase))
                        throw new ArgumentException("Unknown material profile.");
                    await EnsureSettingsAccessAsync();
                    var formName = WindowsMediaForm.Register(width, length);
                    WriteSettingsFile(mirror, material, width, length, formName);
                    Environment.ExitCode = 0;
                    MessageBox.Show(this,
                        (fa ? "اندازهٔ سفارشی ویندوز ثبت شد: " : "Windows custom paper form registered: ") +
                        formName + Environment.NewLine +
                        (fa ? "اکنون در FreeHand آن را از فهرست Paper Size انتخاب کنید." : "Select it from FreeHand's Paper Size list."),
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Information);
                }
                catch (Exception ex)
                {
                    Environment.ExitCode = 1;
                    ShowError(ex);
                }
                finally { Close(); }
            }
            else if (args.Contains("--update-port", StringComparer.OrdinalIgnoreCase))
            {
                ShowPortHelp();
            }
        };
    }


    private void BuildInstallerWizard(
        FlowLayoutPanel root, FlowLayoutPanel header, GroupBox logGroup,
        FlowLayoutPanel logPanel, LinkLabel attribution)
    {
        if (packageGroup.Controls.Count == 0 ||
            packageGroup.Controls[0] is not FlowLayoutPanel packageContent)
            throw new InvalidOperationException("The installer package panel was not initialized.");
        packageContent.Controls.Remove(install);

        root.SuspendLayout();
        root.Controls.Clear();

        wizardTabs.Appearance = TabAppearance.FlatButtons;
        wizardTabs.SizeMode = TabSizeMode.Fixed;
        wizardTabs.ItemSize = new Size(0, 1);
        wizardTabs.Multiline = false;
        wizardTabs.Margin = new Padding(0);
        wizardTabs.Padding = new Point(0, 0);
        wizardTabs.Height = 540;

        var welcomePage = new TabPage("Welcome") { BackColor = Color.White, Padding = new Padding(8) };
        var connectionPage = new TabPage("Connection") { BackColor = Color.White, Padding = new Padding(8) };
        var mediaPage = new TabPage("Paper and print") { BackColor = Color.White, Padding = new Padding(8) };
        var reviewPage = new TabPage("Review") { BackColor = Color.White, Padding = new Padding(8) };
        var progressPage = new TabPage("Installing") { BackColor = Color.White, Padding = new Padding(8) };
        var completePage = new TabPage("Complete") { BackColor = Color.White, Padding = new Padding(8) };
        wizardTabs.TabPages.AddRange(new[] { welcomePage, connectionPage, mediaPage, reviewPage, progressPage, completePage });

        foreach (var group in new[] { packageGroup, connectionGroup, pageSetupGroup })
        {
            group.Dock = DockStyle.Fill;
            group.Margin = new Padding(0);
            if (group.Controls.Count > 0 && group.Controls[0] is FlowLayoutPanel content)
                content.AutoScroll = true;
        }
        welcomePage.Controls.Add(packageGroup);
        connectionPage.Controls.Add(connectionGroup);
        mediaPage.Controls.Add(pageSetupGroup);

        reviewGroup.Text = "Review and install";
        reviewGroup.Dock = DockStyle.Fill;
        reviewGroup.Padding = new Padding(16);
        reviewGroup.BackColor = Color.White;
        reviewGroup.ForeColor = Color.FromArgb(32, 56, 80);
        reviewGroup.Font = new Font("Segoe UI", 10F, FontStyle.Bold);
        var reviewPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(14),
            BackColor = Color.White, Font = new Font("Segoe UI", 9.5F)
        };
        reviewSummary.AutoSize = true;
        reviewSummary.MaximumSize = new Size(900, 0);
        reviewSummary.Padding = new Padding(14);
        reviewSummary.BackColor = Color.FromArgb(244, 247, 250);
        reviewSummary.ForeColor = Color.FromArgb(36, 54, 72);
        reviewSummary.Font = new Font("Segoe UI", 10F);
        reviewSafety.AutoSize = true;
        reviewSafety.MaximumSize = new Size(900, 0);
        reviewSafety.Padding = new Padding(14);
        reviewSafety.BackColor = Color.FromArgb(255, 246, 225);
        reviewSafety.ForeColor = Color.FromArgb(112, 75, 20);
        reviewSafety.Font = new Font("Segoe UI", 9.5F);
        reviewPanel.Controls.Add(reviewSummary);
        reviewPanel.Controls.Add(reviewSafety);
        reviewGroup.Controls.Add(reviewPanel);
        reviewPage.Controls.Add(reviewGroup);

        status.AutoSize = false;
        status.Dock = DockStyle.Top;
        status.Height = 54;
        status.Padding = new Padding(14);
        installProgress.Dock = DockStyle.Top;
        installProgress.Height = 14;
        installProgress.Style = ProgressBarStyle.Blocks;
        installProgress.Margin = new Padding(8, 8, 8, 14);
        logGroup.Dock = DockStyle.Fill;
        logGroup.Margin = new Padding(6);
        logPanel.Dock = DockStyle.Fill;
        progressPage.Controls.Add(logGroup);
        progressPage.Controls.Add(installProgress);
        progressPage.Controls.Add(status);

        var completionPanel = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(28),
            BackColor = Color.White
        };
        completionInfo.AutoSize = true;
        completionInfo.MaximumSize = new Size(880, 0);
        completionInfo.Font = new Font("Segoe UI", 13F, FontStyle.Bold);
        completionInfo.ForeColor = Color.FromArgb(32, 112, 78);
        completionInfo.Padding = new Padding(8, 12, 8, 18);
        doneProperties.AutoSize = true;
        doneProperties.Click += (_, _) => OpenPrinterProperties();
        completionPanel.Controls.Add(completionInfo);
        completionPanel.Controls.Add(doneProperties);
        completePage.Controls.Add(completionPanel);

        wizardStepInfo.AutoSize = false;
        wizardStepInfo.Height = 28;
        wizardStepInfo.Font = new Font("Segoe UI", 10F, FontStyle.Bold);
        wizardStepInfo.ForeColor = Color.FromArgb(32, 56, 80);
        wizardStepInfo.TextAlign = ContentAlignment.MiddleLeft;
        wizardProgress.Minimum = 1;
        wizardProgress.Maximum = 4;
        wizardProgress.Value = 1;
        wizardProgress.Style = ProgressBarStyle.Continuous;
        wizardProgress.Height = 9;
        wizardProgress.Margin = new Padding(0, 0, 0, 6);

        wizardNavigation.Width = 1080;
        wizardNavigation.Height = 48;
        wizardNavigation.WrapContents = false;
        wizardNavigation.FlowDirection = FlowDirection.LeftToRight;
        wizardNavigation.Margin = new Padding(0, 8, 0, 0);
        backStep.AutoSize = false;
        backStep.Width = 112;
        backStep.Height = 34;
        nextStep.AutoSize = false;
        nextStep.Width = 148;
        nextStep.Height = 34;
        cancelStep.AutoSize = false;
        cancelStep.Width = 112;
        cancelStep.Height = 34;
        backStep.Click += (_, _) => GoBackWizard();
        nextStep.Click += async (_, _) => await AdvanceWizard();
        cancelStep.Click += (_, _) => Close();
        wizardNavigation.Controls.Add(backStep);
        wizardNavigation.Controls.Add(nextStep);
        wizardNavigation.Controls.Add(cancelStep);

        root.Controls.Add(header);
        root.Controls.Add(wizardStepInfo);
        root.Controls.Add(wizardProgress);
        root.Controls.Add(wizardTabs);
        root.Controls.Add(wizardNavigation);
        root.Controls.Add(attribution);
        root.ResumeLayout(true);

        root.SizeChanged += (_, _) => ResizeWizardLayout(root, header, logGroup, logPanel);
        ResizeWizardLayout(root, header, logGroup, logPanel);
        SetWizardPage(0);
    }

    private void ResizeWizardLayout(
        FlowLayoutPanel root, FlowLayoutPanel header, GroupBox logGroup, FlowLayoutPanel logPanel)
    {
        var availableWidth = Math.Max(760,
            root.ClientSize.Width - root.Padding.Horizontal - SystemInformation.VerticalScrollBarWidth - 12);
        header.Width = availableWidth;
        wizardStepInfo.Width = availableWidth;
        wizardProgress.Width = availableWidth;
        wizardTabs.Width = availableWidth;
        wizardTabs.Height = Math.Max(420, Math.Min(580, root.ClientSize.Height - 250));
        wizardNavigation.Width = availableWidth;
        reviewGroup.Width = Math.Max(700, availableWidth - 20);
        reviewGroup.Height = Math.Max(380, wizardTabs.Height - 32);

        foreach (TabPage page in wizardTabs.TabPages)
        {
            foreach (var group in page.Controls.OfType<GroupBox>())
            {
                group.Width = Math.Max(700, availableWidth - 28);
                group.Height = Math.Max(380, wizardTabs.Height - 30);
                if (group.Controls.Count > 0 && group.Controls[0] is FlowLayoutPanel content)
                {
                    content.Width = Math.Max(660, group.ClientSize.Width - 24);
                    foreach (Control child in content.Controls)
                    {
                        if (child is FlowLayoutPanel row)
                            row.Width = Math.Max(620, content.ClientSize.Width - 18);
                        else if (child is Label label && label.AutoSize)
                            label.MaximumSize = new Size(Math.Max(580, content.ClientSize.Width - 34), 0);
                    }
                }
            }
        }

        logGroup.Width = Math.Max(700, availableWidth - 28);
        logPanel.Width = Math.Max(660, logGroup.ClientSize.Width - 24);
        foreach (Control child in logPanel.Controls)
            if (child is TextBox textBox)
                textBox.Width = Math.Max(620, logPanel.ClientSize.Width - 20);

        reviewSummary.MaximumSize = new Size(Math.Max(580, availableWidth - 100), 0);
        reviewSafety.MaximumSize = new Size(Math.Max(580, availableWidth - 100), 0);
        completionInfo.MaximumSize = new Size(Math.Max(580, availableWidth - 100), 0);
    }

    private void SetWizardPage(int page)
    {
        if (wizardTabs.TabPages.Count != 6) return;
        wizardPageIndex = Math.Clamp(page, 0, 5);
        wizardTabs.SelectedIndex = wizardPageIndex;
        wizardProgress.Value = Math.Clamp(Math.Min(wizardPageIndex + 1, 4), 1, 4);
        wizardNavigation.FlowDirection = fa ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        wizardStepInfo.Text = wizardPageIndex switch
        {
            0 => fa ? "مرحلهٔ ۱ از ۴ — خوش‌آمدگویی و بررسی بسته" : "Step 1 of 4 — Welcome and package check",
            1 => fa ? "مرحلهٔ ۲ از ۴ — اتصال چاپگر" : "Step 2 of 4 — Printer connection",
            2 => fa ? "مرحلهٔ ۳ از ۴ — اندازهٔ کاغذ و تنظیمات چاپ" : "Step 3 of 4 — Paper and print settings",
            3 => fa ? "مرحلهٔ ۴ از ۴ — مرور نهایی و نصب" : "Step 4 of 4 — Review and install",
            4 => fa ? "در حال نصب درایور و آماده‌سازی صف چاپ..." : "Installing the driver and preparing the printer queue...",
            _ => fa ? "نصب با موفقیت پایان یافت" : "Installation completed successfully"
        };
        backStep.Text = fa ? "بازگشت" : "Back";
        cancelStep.Text = fa ? (wizardPageIndex == 4 ? "بستن" : "لغو") : "Cancel";
        nextStep.Text = wizardPageIndex switch
        {
            0 or 1 => fa ? "مرحلهٔ بعد" : "Next",
            2 => fa ? "مرور نهایی" : "Review",
            3 => fa ? "نصب درایور" : "Install driver",
            _ => fa ? "پایان" : "Finish"
        };
        backStep.Visible = (wizardPageIndex > 0 && wizardPageIndex < 4) ||
                           (wizardPageIndex == 4 && installFailed && !busy);
        nextStep.Visible = wizardPageIndex <= 3 || wizardPageIndex == 5;
        cancelStep.Visible = wizardPageIndex <= 3 ||
                             (wizardPageIndex == 4 && installFailed && !busy);
        backStep.Enabled = !busy;
        nextStep.Enabled = !busy;
        cancelStep.Enabled = !busy;
        if (wizardPageIndex == 4 && !installFailed)
        {
            backStep.Visible = false;
            nextStep.Visible = false;
            cancelStep.Visible = false;
        }
        if (wizardPageIndex == 5)
        {
            backStep.Visible = false;
            cancelStep.Visible = false;
            nextStep.Visible = true;
            nextStep.Text = fa ? "پایان" : "Finish";
        }
    }

    private async Task AdvanceWizard()
    {
        switch (wizardPageIndex)
        {
            case 0:
                if (!CheckPackage(true)) return;
                if (!trust.Checked)
                {
                    MessageBox.Show(this, fa
                        ? "برای ادامه، تأیید کنید که به گواهی امضای محلی در همین ویندوز اعتماد دارید."
                        : "To continue, explicitly approve trusting the local driver-signing certificate on this Windows PC.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                SetWizardPage(1);
                break;
            case 1:
                if (!IsValidPort(ports.SelectedItem?.ToString()))
                {
                    MessageBox.Show(this, fa
                        ? "پورت COM متصل به HC-630 را انتخاب کنید. COM9 در این برنامه مسدود است."
                        : "Select the COM port connected to the HC-630. COM9 is blocked.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                SetWizardPage(2);
                break;
            case 2:
                UpdateReviewSummary();
                SetWizardPage(3);
                break;
            case 3:
                await RequestInstall();
                break;
            case 5:
                Close();
                break;
        }
        await Task.CompletedTask;
    }

    private void GoBackWizard()
    {
        if (busy) return;
        if (wizardPageIndex == 4 && installFailed) SetWizardPage(3);
        else if (wizardPageIndex > 0 && wizardPageIndex < 4) SetWizardPage(wizardPageIndex - 1);
    }

    private void UpdateReviewSummary()
    {
        if (wizardTabs.TabPages.Count != 6) return;
        var selectedPort = ports.SelectedItem?.ToString() ?? (fa ? "انتخاب نشده" : "Not selected");
        reviewSummary.Text = fa
            ? $"درایور: HOSACO HC-630 Independent V1.2\nصف چاپ: {PrinterName}\nپورت انتخابی: {selectedPort}\n\nوضعیت صف فعلی:\n{queueInfo.Text}\n\nاقدام نصب: ثبت بستهٔ V3 در Driver Store و ایجاد صف مستقل فقط در صورت نبود صف سازگار."
            : $"Driver: HOSACO HC-630 Independent V1.2\nPrinter queue: {PrinterName}\nSelected port: {selectedPort}\n\nCurrent queue status:\n{queueInfo.Text}\n\nInstallation action: stage the V3 package in the Driver Store and create a separate queue only when no matching queue exists.";
        reviewSafety.Text = fa
            ? "ایمنی و حفظ تنظیمات: هنگام نصب هیچ فرمان حرکتی به پلاتر ارسال نمی‌شود. اگر صف HOSACO با همین درایور، پورت و WinPrint/RAW موجود باشد، بدون تغییر استفاده می‌شود؛ اگر مشخصات صف هم‌نام متفاوت باشد، نصب متوقف می‌شود. صف‌ها و پورت‌های دیگر دست‌نخورده می‌مانند. چاپی که بعداً به پورت COM انتخابی ارسال شود ممکن است دستگاه واقعی را حرکت دهد."
            : "Safety and preservation: installation sends no motion command to the plotter. A matching HOSACO queue using this driver, the same port and WinPrint/RAW is reused unchanged; a same-name queue with conflicting settings stops the install. Other queues and ports remain untouched. A print job later sent to the selected COM port may move the physical machine.";
    }

    private static string? ArgumentValue(string[] args, string name)
    {
        for (var i = 0; i < args.Length - 1; i++)
            if (string.Equals(args[i], name, StringComparison.OrdinalIgnoreCase))
                return args[i + 1];
        return null;
    }


    private void RefreshPrinterQueueStatus()
    {
        try
        {
            string? foundPort = null;
            string? foundDriver = null;
            using var searcher = new ManagementObjectSearcher(
                "SELECT Name, DriverName, PortName FROM Win32_Printer");
            foreach (ManagementObject printer in searcher.Get())
            {
                try
                {
                    if (!string.Equals(printer["Name"]?.ToString(), PrinterName, StringComparison.OrdinalIgnoreCase))
                        continue;
                    foundPort = printer["PortName"]?.ToString();
                    foundDriver = printer["DriverName"]?.ToString();
                    break;
                }
                finally { printer.Dispose(); }
            }

            var matches = string.Equals(foundDriver, DriverName, StringComparison.OrdinalIgnoreCase);
            var configuredPort = foundPort?.TrimEnd(':');
            if (IsValidPort(configuredPort) && ports.Items.Contains(configuredPort))
                ports.SelectedItem = configuredPort;
            queueInfo.ForeColor = foundPort == null
                ? Color.FromArgb(92, 105, 121)
                : matches ? Color.FromArgb(32, 112, 78) : Color.FromArgb(160, 92, 35);
            queueInfo.Text = foundPort == null
                ? (fa
                    ? "صف HOSACO هنوز نصب نشده است. هنگام نصب، یک صف مستقل ایجاد می‌شود؛ چاپگرها و پورت‌های دیگر دست‌نخورده می‌مانند."
                    : "No HOSACO queue is installed yet. Installation will create a separate queue; other printers and ports will remain untouched.")
                : (fa
                    ? $"صف موجود: {PrinterName}   |   پورت: {foundPort}   |   درایور: {(matches ? "HOSACO V1.2" : foundDriver ?? "نامشخص")}. تنظیمات موجود حفظ می‌شود."
                    : $"Existing queue: {PrinterName}   |   Port: {foundPort}   |   Driver: {(matches ? "HOSACO V1.2" : foundDriver ?? "Unknown")}. Existing settings will be preserved.");
        }
        catch (Exception ex)
        {
            queueInfo.ForeColor = Color.FromArgb(145, 95, 35);
            queueInfo.Text = fa
                ? "وضعیت صف از Windows خوانده نشد؛ هیچ تنظیمی تغییر داده نشده است."
                : "Windows printer status could not be queried. No printer setting was changed.";
            WriteLog(ex.Message);
        }
        UpdateReviewSummary();
    }

    private static void ResizeMainLayout(FlowLayoutPanel root, FlowLayoutPanel header, GroupBox logGroup, FlowLayoutPanel logPanel)
    {
        var availableWidth = Math.Max(760,
            root.ClientSize.Width - root.Padding.Horizontal -
            SystemInformation.VerticalScrollBarWidth - 12);
        header.Width = availableWidth;
        var statusControl = root.Controls.OfType<Label>().FirstOrDefault();
        if (statusControl != null) statusControl.Width = Math.Max(700, availableWidth - 12);

        foreach (var group in root.Controls.OfType<GroupBox>())
        {
            group.Width = availableWidth;
            if (group.Controls.Count == 0 || group.Controls[0] is not FlowLayoutPanel content)
                continue;
            content.Width = Math.Max(700, availableWidth - 26);
            foreach (Control child in content.Controls)
            {
                if (child is FlowLayoutPanel row)
                    row.Width = Math.Max(650, content.ClientSize.Width - 18);
                else if (child is Label label && label.AutoSize)
                    label.MaximumSize = new Size(Math.Max(600, content.ClientSize.Width - 34), 0);
            }
        }

        logGroup.Width = availableWidth;
        logPanel.Width = Math.Max(700, availableWidth - 28);
        foreach (Control child in logPanel.Controls)
            if (child is TextBox textBox)
                textBox.Width = Math.Max(650, logPanel.ClientSize.Width - 20);
    }

    private static void SetupGroup(GroupBox group, string title, int width, int height, FlowLayoutPanel root)
    {
        group.Text = title; group.Width = width; group.Height = height;
        group.Padding = new Padding(12); group.Margin = new Padding(0, 12, 0, 0);
        group.BackColor = Color.White;
        group.ForeColor = Color.FromArgb(32, 56, 80);
        group.Font = new Font("Segoe UI", 9.5F, FontStyle.Bold);
        group.Controls.Clear();
        group.Controls.Add(new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, AutoScroll = true, Padding = new Padding(8),
            BackColor = Color.White, Font = new Font("Segoe UI", 9F)
        });
        root.Controls.Add(group);
    }

    private static void Add(GroupBox group, Control control) =>
        ((FlowLayoutPanel)group.Controls[0]).Controls.Add(control);

    private void Translate()
    {
        RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        RightToLeftLayout = false;
        packageGroup.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        connectionGroup.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        pageSetupGroup.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        foreach (var group in new[] { packageGroup, connectionGroup, pageSetupGroup })
            if (group.Controls.Count > 0 && group.Controls[0] is FlowLayoutPanel panel)
            {
                panel.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
                foreach (var row in panel.Controls.OfType<FlowLayoutPanel>())
                {
                    row.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
                    row.FlowDirection = fa ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
                }
            }
        packageGroup.Text = fa ? "نصب درایور" : "Driver installation";
        connectionGroup.Text = fa ? "اتصال چاپگر" : "Printer connection";
        pageSetupGroup.Text = fa ? "تنظیمات صفحه و چاپ" : "Page layout and print settings";
        reviewGroup.Text = fa ? "مرور نهایی نصب" : "Review and install";
        doneProperties.Text = fa ? "ویژگی‌های چاپگر و پورت سریال" : "Printer properties and serial port";
        completionInfo.Text = fa
            ? "نصب کامل شد. صف HOSACO آماده است؛ برای دیدن پورت و تنظیمات ارتباطی می‌توانید ویژگی‌های چاپگر را باز کنید."
            : "Setup is complete. The HOSACO queue is ready. Open Printer Properties to review its port and serial communication settings.";
        pageSetupInfo.Text = fa
            ? "اندازه‌های استاندارد در FreeHand قابل انتخاب‌اند. برای اندازهٔ دلخواه، عرض و طول را اینجا ثبت کنید تا به فرم کاغذ ویندوز اضافه شود؛ سپس همان نام را در Paper Size نرم‌افزار انتخاب کنید. پیش‌نمایش و جابه‌جایی طرح در خود FreeHand انجام می‌شود."
            : "Standard sizes are available to FreeHand. Register a custom width and length here as a Windows paper form, then select that form by name in FreeHand Paper Size. Preview and artwork placement stay in FreeHand.";
        mirrorOutput.Text = fa ? "چاپ آینه‌ای (پیش‌فرض روشن)" : "Mirror output (enabled by default)";
        materialLabel.Text = fa ? "نوع متریال:" : "Material profile:";
        widthLabel.Text = fa ? "عرض (میلی‌متر):" : "Width (mm):";
        lengthLabel.Text = fa ? "طول (میلی‌متر):" : "Length (mm):";
        var selectedMaterialIndex = Math.Max(0, materialProfile.SelectedIndex);
        materialProfile.Items.Clear();
        materialProfile.Items.AddRange(fa
            ? new object[] { "عمومی", "وینیل", "کاغذ", "ترانسفر حرارتی", "سایر" }
            : new object[] { "General", "Vinyl", "Paper", "Heat transfer", "Other" });
        materialProfile.SelectedIndex = Math.Min(selectedMaterialIndex, materialProfile.Items.Count - 1);
        materialNote.Text = fa
            ? "نام متریال برای ذخیرهٔ پروفایل کاری است؛ فرمان سرعت و فشار تا زمان تأیید پروتکل به دستگاه ارسال نمی‌شود. اندازهٔ سفارشی پس از ثبت در ویندوز، در فهرست Paper Size برنامه‌هایی مانند FreeHand ظاهر می‌شود."
            : "Material names are saved as workflow profiles only. No speed or pressure command is sent until the controller protocol is verified. A registered custom size appears in the Windows Paper Size list used by applications such as FreeHand.";
        saveMediaProfile.Text = fa ? "ثبت و ذخیرهٔ اندازهٔ سفارشی در ویندوز" : "Register and save custom paper size";
        previewGuide.Text = fa ? "راهنمای پیش‌نمایش و جای‌گذاری در FreeHand" : "FreeHand preview and placement guide";
        openPreferences.Text = fa ? "تنظیمات پیشرفتهٔ چاپگر ویندوز" : "Advanced Windows printer preferences";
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
            ? (fa ? "ایجاد صف خروجی فایل" : "Create offline file-output queue")
            : (fa ? "نصب / استفاده از صف HOSACO" : "Install / use existing HOSACO queue");
        trust.Text = fa
            ? "اعتماد به گواهی امضای محلی برای نصب در این ویندوز"
            : "Trust the local driver-signing certificate on this Windows PC";
        certificateInfo.Text = fa
            ? "بسته با گواهی امضای محلی صادر شده است. Windows برای نصب درایور نیازمند اعتماد به این گواهی در همین رایانه است؛ این گواهی WHQL مایکروسافت نیست."
            : "This package uses a locally issued self-signed driver certificate. Windows must trust it on this PC; it is not a Microsoft WHQL signature.";
        safeFileOutput.Text = fa
            ? "ذخیرهٔ خروجی چاپ در فایل (بدون اتصال دستگاه)"
            : "Save print output to a file (no physical device connection)";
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
        openPreferences.Text = fa ? "تنظیمات پیشرفتهٔ چاپگر ویندوز" : "Advanced Windows printer preferences";
        portHelp.Text = fa ? "راهنمای تغییر COM و تنظیمات سریال" : "COM change and serial settings guide";
        blade.Text = fa ? "تیغه خارج شده و قلم نصب است" : "Blade removed; pen installed";
        paper.Text = fa ? "کاغذ ثابت است و مسیر هد خالی است" : "Paper secured; head travel area is clear";
        online.Text = fa ? "دستگاه روشن و ONLINE است" : "Plotter is powered on and ONLINE";
        send.Text = fa ? "ارسال مربع ۴۰×۴۰ میلی‌متر با قلم" : "Send 40 x 40 mm pen test";
        status.Text = fa ? "آماده — مراحل نصب در این بخش نمایش داده می‌شود." : "Ready — installation stages will be shown here.";
        status.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        wizardStepInfo.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        reviewSummary.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        reviewSafety.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        completionInfo.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        wizardNavigation.FlowDirection = fa ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
        packageInfo.Text = packageText;
        SetWizardPage(wizardPageIndex);
        RefreshPrinterQueueStatus();
    }

    private static void ConfigureMillimetres(NumericUpDown control, decimal initialValue, decimal maximum)
    {
        control.Minimum = MinimumMediaMm;
        control.Maximum = maximum;
        control.DecimalPlaces = 0;
        control.Increment = 1m;
        control.ThousandsSeparator = false;
        control.Width = 76;
        control.Value = initialValue;
    }

    private static decimal ParseMediaArgument(string[] args, string name, decimal minimum, decimal maximum)
    {
        var raw = ArgumentValue(args, name);
        if (!decimal.TryParse(raw, NumberStyles.Number, CultureInfo.InvariantCulture, out var value) ||
            value < minimum || value > maximum || decimal.Truncate(value) != value)
            throw new ArgumentOutOfRangeException(name, $"Value must be an integer from {minimum} to {maximum} mm.");
        return value;
    }

    private void LoadSettings()
    {
        suppressSettingsEvents = true;
        try
        {
            var values = ReadSettingsValues();
            mirrorOutput.Checked = values.Mirror;
            materialWidth.Value = Math.Clamp(values.Width, materialWidth.Minimum, materialWidth.Maximum);
            materialLength.Value = Math.Clamp(values.Length, materialLength.Minimum, materialLength.Maximum);
            var index = Array.FindIndex(MaterialKeys, k => string.Equals(k, values.Material, StringComparison.OrdinalIgnoreCase));
            materialProfile.SelectedIndex = index < 0 ? 0 : index;
        }
        finally { suppressSettingsEvents = false; }
    }

    private static (bool Mirror, string Material, decimal Width, decimal Length, string FormName) ReadSettingsValues()
    {
        var mirror = true;
        var material = "General";
        decimal width = 610m, length = 1000m;
        var form = "";
        if (!File.Exists(SettingsFile)) return (mirror, material, width, length, form);
        var section = "";
        foreach (var raw in File.ReadAllLines(SettingsFile))
        {
            var line = raw.Trim();
            if (line.Length == 0 || line.StartsWith(";") || line.StartsWith("#")) continue;
            if (line.StartsWith("[") && line.EndsWith("]"))
            {
                section = line[1..^1];
                continue;
            }
            var split = line.IndexOf('=');
            if (split <= 0) continue;
            var key = line[..split].Trim();
            var value = line[(split + 1)..].Trim();
            if (section.Equals("Print", StringComparison.OrdinalIgnoreCase) && key.Equals("MirrorWidth", StringComparison.OrdinalIgnoreCase))
                mirror = value == "1" || value.Equals("true", StringComparison.OrdinalIgnoreCase);
            else if (section.Equals("Media", StringComparison.OrdinalIgnoreCase))
            {
                if (key.Equals("Material", StringComparison.OrdinalIgnoreCase)) material = value;
                else if (key.Equals("WidthMm", StringComparison.OrdinalIgnoreCase) &&
                         decimal.TryParse(value, NumberStyles.Number, CultureInfo.InvariantCulture, out var w)) width = w;
                else if (key.Equals("LengthMm", StringComparison.OrdinalIgnoreCase) &&
                         decimal.TryParse(value, NumberStyles.Number, CultureInfo.InvariantCulture, out var h)) length = h;
                else if (key.Equals("FormName", StringComparison.OrdinalIgnoreCase)) form = value;
            }
        }
        if (!MaterialKeys.Contains(material, StringComparer.OrdinalIgnoreCase)) material = "General";
        width = Math.Clamp(width, MinimumMediaMm, MaximumMediaWidthMm);
        length = Math.Clamp(length, MinimumMediaMm, MaximumMediaLengthMm);
        return (mirror, material, width, length, form);
    }

    private static void WriteSettingsFile(bool mirror, string material, decimal width, decimal length, string formName)
    {
        Directory.CreateDirectory(SettingsDirectory);
        var data =
            "[Print]" + Environment.NewLine +
            "MirrorWidth=" + (mirror ? "1" : "0") + Environment.NewLine +
            Environment.NewLine + "[Media]" + Environment.NewLine +
            "Material=" + material + Environment.NewLine +
            "WidthMm=" + width.ToString("0", CultureInfo.InvariantCulture) + Environment.NewLine +
            "LengthMm=" + length.ToString("0", CultureInfo.InvariantCulture) + Environment.NewLine +
            "FormName=" + formName + Environment.NewLine;
        var temp = SettingsFile + ".tmp";
        File.WriteAllText(temp, data, new UTF8Encoding(false));
        File.Move(temp, SettingsFile, true);
    }

    private void SaveMirrorPreference()
    {
        try
        {
            if (!File.Exists(SettingsFile))
                throw new InvalidOperationException(fa ? "ابتدا درایور را نصب کنید تا فایل تنظیمات ایجاد شود." : "Install the driver first so its shared settings file can be created.");
            var values = ReadSettingsValues();
            WriteSettingsFile(mirrorOutput.Checked, values.Material, values.Width, values.Length, values.FormName);
            SetStatus(fa
                ? (mirrorOutput.Checked ? "آینه‌سازی برای چاپ‌های بعدی روشن شد." : "آینه‌سازی برای چاپ‌های بعدی خاموش شد.")
                : (mirrorOutput.Checked ? "Mirror is enabled for subsequent print jobs." : "Mirror is disabled for subsequent print jobs."));
        }
        catch (Exception ex)
        {
            suppressSettingsEvents = true;
            mirrorOutput.Checked = true;
            suppressSettingsEvents = false;
            ShowError(ex);
        }
    }

    private async Task EnsureSettingsAccessAsync()
    {
        Directory.CreateDirectory(SettingsDirectory);
        var script = "$ErrorActionPreference='Stop'; & icacls.exe '" + PsQuote(SettingsDirectory) +
            "' /grant '*S-1-5-32-545:(OI)(CI)M' /C; if ($LASTEXITCODE -ne 0) { throw ('icacls exit code: ' + $LASTEXITCODE) }";
        var result = await RunPowerShell(script);
        if (result.ExitCode != 0)
            throw new InvalidOperationException("Could not grant standard users access to HOSACO settings: " + result.Output);
    }

    private async Task SaveMediaProfile()
    {
        if (busy) return;
        var width = materialWidth.Value;
        var length = materialLength.Value;
        var material = MaterialKeys[Math.Max(0, materialProfile.SelectedIndex)];
        if (!IsAdmin())
        {
            try
            {
                var start = new ProcessStartInfo(Environment.ProcessPath!)
                {
                    UseShellExecute = true,
                    Verb = "runas"
                };
                foreach (var arg in new[]
                {
                    "--apply-media-settings", "--media-width", width.ToString("0", CultureInfo.InvariantCulture),
                    "--media-length", length.ToString("0", CultureInfo.InvariantCulture),
                    "--material", material, "--mirror", mirrorOutput.Checked ? "1" : "0"
                }) start.ArgumentList.Add(arg);
                Process.Start(start);
                SetStatus(fa ? "برای ثبت اندازهٔ کاغذ، تأیید مدیر ویندوز درخواست شد." : "Windows administrator approval was requested to register the paper form.");
            }
            catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
            {
                SetStatus(fa ? "ثبت اندازه لغو شد." : "Paper form registration was cancelled.");
            }
            catch (Exception ex) { ShowError(ex); }
            return;
        }
        try
        {
            await EnsureSettingsAccessAsync();
            var formName = WindowsMediaForm.Register(width, length);
            WriteSettingsFile(mirrorOutput.Checked, material, width, length, formName);
            SetStatus(fa ? "اندازهٔ سفارشی ثبت و ذخیره شد: " + formName : "Custom paper size registered and saved: " + formName);
            MessageBox.Show(this,
                (fa ? "اندازه در فهرست فرم‌های کاغذ ویندوز ثبت شد:" : "The size was added to the Windows paper forms list:") +
                Environment.NewLine + formName + Environment.NewLine + Environment.NewLine +
                (fa ? "در FreeHand، چاپگر HOSACO را انتخاب کنید و این نام را از فهرست Paper Size برگزینید." :
                      "In FreeHand, select the HOSACO printer and choose this name from the Paper Size list."),
                "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private void ShowFreeHandPreviewGuide()
    {
        var message = fa
            ? "در FreeHand ویندوز: File > Print را باز کنید و چاپگر HOSACO HC-630 را برگزینید. برای چاپگر غیر PostScript روی Preview کلیک کنید و در پایین پنجره حالت Preview را (نه X-Box یا Keyline) انتخاب کنید. کادر خاکستری اندازهٔ ورق و مستطیل نقطه‌چین محدودهٔ قابل چاپ را نشان می‌دهد. با نشانگر دست، طرح را در همان جلسه روی ورق جابه‌جا کنید؛ برای بازگشت، روی فضای خاکستری بیرون محدوده کلیک کنید. اندازهٔ سفارشی ثبت‌شده با نام HC630_... از فهرست Paper Size انتخاب می‌شود. آینه‌سازی توسط درایور در خروجی اعمال می‌شود؛ پیش‌نمایش FreeHand محل و مقیاس طرح را نشان می‌دهد و ممکن است جهت آینه‌ای نهایی را بازتاب ندهد."
            : "In FreeHand for Windows: open File > Print and select HOSACO HC-630. For a non-PostScript printer, click Preview and choose Preview (not X-Box or Keyline) at the bottom of the window. The gray outline is the paper and the dotted rectangle is the printable area. Drag the artwork with the Hand cursor to position it for that print session; click the gray pasteboard to reset. Select your registered HC630_... form from FreeHand's Paper Size list. The driver applies Mirror to final output; FreeHand preview shows page size and placement but may not reflect the final mirrored orientation.";
        MessageBox.Show(this, message, fa ? "پیش‌نمایش FreeHand" : "FreeHand Print Preview",
            MessageBoxButtons.OK, MessageBoxIcon.Information);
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

    private async Task RequestInstall(bool skipHardwareConfirmation = false)
    {
        if (busy || !CheckPackage(true)) return;
        if (IsClipTestBuild && !safeFileOutput.Checked)
            throw new InvalidOperationException("The PathClip Test installer is restricted to file capture.");
        var fileCaptureTest = safeFileOutput.Checked && IsClipTestBuild;
        var selected = fileCaptureTest ? CreateUserCaptureFilePath() : ports.SelectedItem?.ToString();
        if (!fileCaptureTest && !IsValidPort(selected))
        {
            MessageBox.Show(this, fa ? "ابتدا پورت COM دستگاه را انتخاب کنید." : "Select the plotter COM port first.");
            return;
        }
        if (!trust.Checked)
        {
            MessageBox.Show(this, fa
                ? "برای نصب، ابتدا گزینهٔ اعتماد به گواهی امضای محلی را تأیید کنید."
                : "Approve the local driver-signing certificate before installation.");
            return;
        }
        var prompt = fileCaptureTest
            ? (fa
                ? $"صف مستقل «{FileTestPrinterName}» برای آزمون خروجی فایل ساخته می‌شود. خروجی چاپ فقط در این فایل ذخیره می‌شود:\n{selected}\nهیچ پورت COM یا دستگاه فیزیکی استفاده نمی‌شود. صف‌های قبلی تغییر نمی‌کنند. ادامه؟"
                : $"A separate '{FileTestPrinterName}' queue will be created for file-output testing. Print output will be saved only to:\n{selected}\nNo COM port or physical device will be used. Existing queues will not be changed. Continue?")
            : (fa
                ? $"صف هدف «{PrinterName}» با پورت {selected} بررسی و آماده می‌شود. اگر صف سازگار وجود نداشته باشد، یک صف مستقل ایجاد خواهد شد؛ صف هم‌نام با مشخصات متفاوت بدون تغییر باقی می‌ماند و باعث توقف نصب می‌شود. هنگام نصب هیچ فرمان حرکتی ارسال نمی‌شود، اما چاپ بعدی از این پورت ممکن است دستگاه واقعی را حرکت دهد. فقط با قلم نصب‌شده و تیغهٔ خارج‌شده ادامه دهید. صف‌های دیگر دست‌نخورده می‌مانند. ادامه؟"
                : $"The '{PrinterName}' queue will be checked and prepared for {selected}. A separate queue is created only if no matching queue exists; a same-name queue with conflicting settings is left untouched and stops installation. Setup sends no motion command, but a later print to this port may move the physical plotter. Continue only with a pen installed and the blade removed. Other queues remain untouched. Continue?");
        if (!skipHardwareConfirmation &&
            MessageBox.Show(this, prompt, "HOSACO HC-630", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
            return;

        if (!IsAdmin())
        {
            if (LaunchElevated(fileCaptureTest ? "--install-file-test" : "--install",
                selected!, trustConsentConfirmed: true, captureFile: fileCaptureTest))
                Close();
            return;
        }

        installFailed = false;
        SetWizardPage(4);
        var installed = await InstallPackage(selected!, fileCaptureTest: fileCaptureTest);
        if (installed)
        {
            completionInfo.Text = (fa
                ? "نصب با موفقیت کامل شد.\n\n"
                : "Installation completed successfully.\n\n") + completionMessage;
            SetWizardPage(5);
        }
        else
        {
            installFailed = true;
            SetWizardPage(4);
        }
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
        if (!ciTest)
        {
            installProgress.Style = ProgressBarStyle.Marquee;
            installProgress.MarqueeAnimationSpeed = 24;
            SetWizardPage(4);
        }
        var installStage = fa ? "اعتبارسنجی گواهی امضای محلی" : "local signing certificate validation";
        try
        {
            var certPath = Path.Combine(PackageRoot, "HOSACO-HC630-TestSigning.cer");
            using var cert = new X509Certificate2(certPath);
            if (cert.HasPrivateKey || cert.Subject != cert.Issuer)
                throw new InvalidDataException("Unexpected public self-signed test certificate.");
            installStage = fa ? "ثبت گواهی در مخازن اعتماد Windows" : "registering the certificate in Windows trust stores";
            AddCertificate(StoreName.Root, cert);
            AddCertificate(StoreName.TrustedPublisher, cert);
            WriteLog(fa ? "گواهی آزمایشی در مخازن محلی ثبت شد." : "Test certificate added to local trust stores.");

            installStage = fa ? "ثبت بستهٔ درایور در Driver Store" : "staging the signed driver package in Driver Store";
            SetStatus(fa ? "در حال ثبت بسته V3 در Driver Store..." : "Staging V3 package in Driver Store...");
            var inf = Path.Combine(PackageRoot, "HOSACO-HC630-V3.inf");
            var stage = await RunPowerShell(
                "$ErrorActionPreference='Stop'; " +
                "$help = (& pnputil.exe /? 2>&1 | Out-String); " +
                "if ($help -match '(?i)/add-driver') { & pnputil.exe /add-driver '" + PsQuote(inf) + "' } " +
                "else { & pnputil.exe -a '" + PsQuote(inf) + "' }; " +
                "if ($LASTEXITCODE -ne 0) { throw ('pnputil exit code: ' + $LASTEXITCODE) }");
            if (stage.ExitCode != 0)
                throw new InvalidOperationException("Windows could not stage the signed driver package. " + CleanCommandOutput(stage.Output, fa));
            WriteLog(fa ? "بستهٔ امضاشدهٔ درایور در Driver Store ثبت شد." : "Signed driver package staged in the Windows Driver Store.");

            installStage = fa ? "شناسایی شناسهٔ منتشرشدهٔ INF در ویندوز" : "resolving the published Driver Store INF";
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
                "$existingQueue = Get-Printer -Name $printer -ErrorAction SilentlyContinue; " +
                "if ($existingQueue) { " +
                "  if ($existingQueue.DriverName -ne $driver) { throw ('A printer with the HOSACO queue name already exists but uses another driver: ' + $existingQueue.DriverName + '. No changes were made.') }; " +
                "  if ($existingQueue.PortName -ne $port) { throw ('The existing HOSACO queue is already assigned to ' + $existingQueue.PortName + ', not ' + $port + '. Its port was not changed. Select the existing port or change it manually in Printer Properties.') }; " +
                "  if ($existingQueue.PrintProcessor -ne 'WinPrint' -or $existingQueue.Datatype -ne 'RAW') { throw 'The existing HOSACO queue has a different print processor or datatype. It was left unchanged.' }; " +
                "}; " +
                "$existingDriver = Get-PrinterDriver -Name $driver -ErrorAction SilentlyContinue; " +
                "if ($existingDriver) { Write-Output ('Existing HOSACO V3 driver preserved: ' + $driver) } " +
                "else { Add-PrinterDriver -Name $driver -InfPath $publishedInfPath -PrinterEnvironment 'Windows x64' -ErrorAction Stop }; " +
                "if ($existingQueue) { " +
                "  $q = $existingQueue; " +
                "  Write-Output ('Existing HOSACO queue reused without changes: ' + $printer + ' [' + $port + ']'); " +
                "} else { " +
                "  if (!(Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $port -ErrorAction Stop }; " +
                "  Add-Printer -Name $printer -DriverName $driver -PortName $port -PrintProcessor 'WinPrint' -Datatype 'RAW' -ErrorAction Stop; " +
                "  $q=Get-Printer -Name $printer -ErrorAction Stop; " +
                "  Write-Output ('New independent HOSACO queue created: ' + $printer + ' [' + $port + ']'); " +
                "}; " +
                "if ($q.DriverName -ne $driver -or $q.PortName -ne $port -or $q.PrintProcessor -ne 'WinPrint' -or $q.Datatype -ne 'RAW') { throw 'Queue verification failed.' }; " +
                "$q | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String | Write-Output";
            installStage = fa ? "ثبت درایور چاپ و ایجاد یا شناسایی صف HOSACO" : "registering the printer driver and creating or verifying the HOSACO queue";
            var registered = await RunPowerShell(script);
            if (registered.ExitCode != 0)
                throw new InvalidOperationException(CleanCommandOutput(registered.Output, fa));
            var reusedQueue = registered.Output.Contains("Existing HOSACO queue reused", StringComparison.OrdinalIgnoreCase);
            WriteLog(reusedQueue
                ? (fa ? "صف موجود HOSACO با تنظیمات فعلی و بدون تغییر دوباره استفاده شد." : "Existing HOSACO queue verified and reused without changes.")
                : (fa ? "صف مستقل HOSACO ایجاد شد." : "Independent HOSACO queue created."));

            installStage = fa ? "ذخیرهٔ تنظیمات و ثبت اندازهٔ کاغذ" : "saving settings and registering the Windows paper form";
            await EnsureSettingsAccessAsync();
            if (!File.Exists(SettingsFile))
                WriteSettingsFile(true, "General", 610m, 1000m, "");
            LoadSettings();
            var savedMedia = ReadSettingsValues();
            if (!string.IsNullOrWhiteSpace(savedMedia.FormName))
                WindowsMediaForm.Register(savedMedia.Width, savedMedia.Length, queueName);
            if (ciTest && fileCaptureTest)
                WindowsMediaForm.Register(100m, 200m, queueName);
            RefreshPrinterQueueStatus();
            SetStatus(reusedQueue
                ? (fa ? "صف موجود HOSACO آماده است؛ تنظیمات و پورت قبلی دست‌نخورده باقی ماند." : "Existing HOSACO queue is ready; its port and settings were preserved.")
                : (fa ? "صف مستقل HOSACO نصب شد؛ چاپ آینه‌ای پیش‌فرض روشن است." : "Independent HOSACO queue installed; Mirror output is enabled by default."));
            if (!ciTest)
            {
                var completion = fileCaptureTest
                    ? (fa
                        ? "صف خروجی فایل آماده است. خروجی چاپ در این مسیر ذخیره می‌شود:\n" + portName
                        : "The offline file-output queue is ready. Print output will be saved to:\n" + portName)
                    : reusedQueue
                        ? (fa
                            ? "صف موجود HOSACO با موفقیت شناسایی و استفاده شد. هیچ تنظیم، پورت یا صف موجودی تغییر نکرد."
                            : "The existing HOSACO queue was verified and is ready to use. No queue, port or existing setting was changed.")
                        : (fa
                            ? "درایور نصب و صف مستقل ایجاد شد. برای بررسی تنظیمات سریال، ویژگی‌های همین صف را باز کنید."
                            : "The driver was installed and a separate queue was created. Open this queue's Printer Properties to review serial settings.");
                completionMessage = completion;
            }
            return true;
        }
        catch (Exception ex)
        {
            var contextualError = new InvalidOperationException(
                (fa ? "مرحلهٔ نصب ناموفق بود: " : "Installation stage failed: ") +
                installStage + ". " + ex.Message, ex);
            if (ciTest)
            {
                WriteLog(contextualError.ToString());
                SetStatus("CI installer installation test failed.");
            }
            else
            {
                ShowError(contextualError);
            }
            return false;
        }
        finally
        {
            busy = false;
            install.Enabled = packageReady;
            if (!ciTest)
            {
                installProgress.Style = ProgressBarStyle.Blocks;
                installProgress.Value = 0;
            }
        }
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
        var guardedScript =
            "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; try { " + script +
            " } catch { $record = $_; $message = [string]$record.Exception.Message; " +
            "if ([string]::IsNullOrWhiteSpace($message)) { $message = 'Windows returned an unspecified PowerShell error.' }; " +
            "[Console]::Out.WriteLine('HOSACO_ERROR: ' + $message); " +
            "$errorId = [string]$record.FullyQualifiedErrorId; " +
            "if (-not [string]::IsNullOrWhiteSpace($errorId)) { [Console]::Out.WriteLine('HOSACO_ERROR_ID: ' + $errorId) }; " +
            "[Console]::Out.Flush(); exit 1 }";
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(guardedScript));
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
        var standardOutput = await stdout;
        var standardError = await stderr;
        if (process.ExitCode == 0)
            return (0, standardOutput.Trim());
        var combined = standardOutput + Environment.NewLine + standardError;
        return (process.ExitCode, CleanCommandOutput(combined));
    }

    private static bool VerifyPowerShellErrorDecoder()
    {
        const string clixml =
            "#< CLIXML\r\n" +
            "<Objs Version=\"1.1.0.1\" xmlns=\"http://schemas.microsoft.com/powershell/2004/04\">" +
            "<S S=\"Error\">Add-PrinterDriver : Access is denied while registering the printer driver.</S>" +
            "<S S=\"Error\">CategoryInfo : PermissionDenied</S>" +
            "<S S=\"Error\">FullyQualifiedErrorId : HRESULT 0x80070005</S>" +
            "</Objs>";
        const string plainText =
            "pnputil returned output.\r\n" +
            "HOSACO_ERROR: pnputil exit code: 5\r\n" +
            "HOSACO_ERROR_ID: NativeCommandError";
        var fromClixml = CleanCommandOutput(clixml);
        var fromPlainText = CleanCommandOutput(plainText);
        return fromClixml.Contains("Add-PrinterDriver : Access is denied", StringComparison.OrdinalIgnoreCase) &&
               !fromClixml.Contains("CLIXML", StringComparison.OrdinalIgnoreCase) &&
               fromPlainText.StartsWith("pnputil exit code: 5", StringComparison.OrdinalIgnoreCase);
    }

    private static string? ExtractClixmlError(string output)
    {
        var xmlStart = output.IndexOf("<Objs", StringComparison.OrdinalIgnoreCase);
        if (xmlStart < 0) return null;
        const string closingTag = "</Objs>";
        var xmlEnd = output.IndexOf(closingTag, xmlStart, StringComparison.OrdinalIgnoreCase);
        if (xmlEnd < 0) return null;
        var xml = output.Substring(xmlStart, xmlEnd + closingTag.Length - xmlStart);
        try
        {
            var settings = new XmlReaderSettings
            {
                DtdProcessing = DtdProcessing.Prohibit,
                XmlResolver = null,
                MaxCharactersInDocument = 1024 * 1024
            };
            using var input = new StringReader(xml);
            using var reader = XmlReader.Create(input, settings);
            var document = XDocument.Load(reader);
            var messages = document.Descendants()
                .Where(element => element.Name.LocalName == "S" &&
                    string.Equals((string?)element.Attribute("S"), "Error", StringComparison.OrdinalIgnoreCase))
                .Select(element => element.Value.Trim())
                .Where(line => !string.IsNullOrWhiteSpace(line))
                .ToArray();
            return messages.FirstOrDefault(line => !IsPowerShellDiagnosticNoise(line)) ??
                   messages.FirstOrDefault();
        }
        catch (XmlException)
        {
            return null;
        }
    }

    private static bool IsPowerShellDiagnosticNoise(string line) =>
        line.StartsWith("At line:", StringComparison.OrdinalIgnoreCase) ||
        line.StartsWith("+", StringComparison.Ordinal) ||
        line.StartsWith("CategoryInfo", StringComparison.OrdinalIgnoreCase) ||
        line.StartsWith("FullyQualifiedErrorId", StringComparison.OrdinalIgnoreCase) ||
        line.StartsWith("PSComputerName", StringComparison.OrdinalIgnoreCase);

    private static string CleanCommandOutput(string? output, bool persian = false)
    {
        if (string.IsNullOrWhiteSpace(output))
            return persian ? "Windows یک خطای نامشخص گزارش کرد." : "Windows returned an unspecified error.";

        var lines = output.Replace("\r", "").Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        var explicitError = lines.FirstOrDefault(line =>
            line.StartsWith("HOSACO_ERROR:", StringComparison.OrdinalIgnoreCase));
        if (explicitError != null)
        {
            var message = explicitError["HOSACO_ERROR:".Length..].Trim();
            if (!string.IsNullOrWhiteSpace(message)) return LimitErrorMessage(message);
        }

        var decodedClixml = ExtractClixmlError(output);
        if (!string.IsNullOrWhiteSpace(decodedClixml))
            return LimitErrorMessage(decodedClixml);

        var useful = lines.Where(line =>
            !IsPowerShellDiagnosticNoise(line) &&
            !line.StartsWith("#< CLIXML", StringComparison.OrdinalIgnoreCase) &&
            !line.StartsWith("<Objs", StringComparison.OrdinalIgnoreCase) &&
            !line.StartsWith("</Objs>", StringComparison.OrdinalIgnoreCase) &&
            !line.StartsWith("HOSACO_ERROR_ID:", StringComparison.OrdinalIgnoreCase)).ToArray();
        var result = useful.FirstOrDefault(line => !line.StartsWith("The term", StringComparison.OrdinalIgnoreCase)) ??
                     useful.FirstOrDefault();
        if (string.IsNullOrWhiteSpace(result))
        {
            var flattened = Regex.Replace(output, @"(?is)#<\s*CLIXML\s*|<[^>]+>", " ");
            flattened = System.Net.WebUtility.HtmlDecode(flattened).Trim();
            result = flattened.Length > 0 ? flattened : null;
        }
        return LimitErrorMessage(result ??
            (persian ? "Windows یک خطای نامشخص گزارش کرد." : "Windows returned an unspecified error."));
    }

    private static string LimitErrorMessage(string message) =>
        message.Length > 420 ? message[..420] + "…" : message;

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

    private bool LaunchElevated(string mode, string port, bool trustConsentConfirmed = false, bool captureFile = false)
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
            {
                start.ArgumentList.Add("--trust-test-certificate");
                start.ArgumentList.Add("--confirmed-hardware");
            }
            var process = Process.Start(start);
            if (process == null) throw new InvalidOperationException("Windows did not start the elevated installer.");
            SetStatus(fa ? "پنجرهٔ نصب با دسترسی مدیر باز شد." : "The elevated installer window was opened.");
            return true;
        }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            SetStatus(fa ? "درخواست دسترسی مدیر لغو شد." : "Administrator approval was cancelled.");
            return false;
        }
        catch (Exception ex)
        {
            ShowError(ex);
            return false;
        }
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
        var message = ex.Message;
        string friendly;
        if (message.Contains("already assigned to", StringComparison.OrdinalIgnoreCase))
        {
            friendly = fa
                ? "صف HOSACO از قبل روی پورت دیگری تنظیم شده است. برای محافظت از تنظیمات قبلی، پورت تغییر نکرد. همان پورت موجود را انتخاب کنید یا آن را به‌صورت دستی از ویژگی‌های چاپگر تغییر دهید."
                : "The existing HOSACO queue is assigned to another port. Its port was not changed. Select its current port or change it manually in Printer Properties.";
        }
        else if (message.Contains("already exists but uses another driver", StringComparison.OrdinalIgnoreCase) ||
                 message.Contains("different print processor", StringComparison.OrdinalIgnoreCase))
        {
            friendly = fa
                ? "یک صف با همین نام وجود دارد اما مشخصات آن با این درایور مطابقت ندارد. هیچ صف یا تنظیمی تغییر نکرد. برای جلوگیری از آسیب، نصب متوقف شد."
                : "A queue with this name exists but does not match the HOSACO driver configuration. Nothing was changed; installation was stopped to protect the existing queue.";
        }
        else if (message.Contains("Access is denied", StringComparison.OrdinalIgnoreCase) ||
                 message.Contains("Administrator", StringComparison.OrdinalIgnoreCase))
        {
            friendly = fa
                ? "Windows اجازهٔ لازم را نداد. برنامه را با دسترسی مدیر اجرا کنید و دوباره تلاش کنید."
                : "Windows denied the required permission. Run the application as administrator and try again.";
        }
        else
        {
            friendly = message.Length > 420 ? message[..420] + "…" : message;
        }

        var diagnosticPath = SaveDiagnostic(ex);
        SetStatus((fa ? "عملیات کامل نشد: " : "Operation could not be completed: ") + friendly);
        WriteLog(friendly);
        if (!string.IsNullOrWhiteSpace(diagnosticPath))
            WriteLog((fa ? "گزارش فنی ذخیره شد: " : "Technical log saved: ") + diagnosticPath);
        MessageBox.Show(this,
            friendly + (string.IsNullOrWhiteSpace(diagnosticPath) ? "" :
                Environment.NewLine + Environment.NewLine +
                (fa ? "گزارش فنی: " : "Technical details: ") + diagnosticPath),
            "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    private static string SaveDiagnostic(Exception ex)
    {
        try
        {
            var directory = Path.Combine(SettingsDirectory, "Logs");
            Directory.CreateDirectory(directory);
            var path = Path.Combine(directory, "ControlCenter.log");
            File.AppendAllText(path,
                $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] {ex}{Environment.NewLine}{new string('-', 72)}{Environment.NewLine}",
                Encoding.UTF8);
            return path;
        }
        catch { return ""; }
    }
}
