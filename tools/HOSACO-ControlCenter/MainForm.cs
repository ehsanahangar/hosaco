using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Globalization;
using System.IO.Ports;
using System.Linq;
using Microsoft.Win32;
using System.Management;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Security.Principal;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Xml;
using System.Xml.Linq;

namespace Hosaco.ControlCenter;

internal sealed class MainForm : Form
{
#if HOSACO_PATHCLIP_TEST_BUILD
    private static bool IsClipTestBuild => true;
    private const string PrinterName = "HOSACO HC-630 (Independent V1 PathClip Test Hardware Disabled)";
    private const string FileTestPrinterName = "HOSACO HC-630 (PathClip File Test)";
    private const string DriverName = "HOSACO HC-630 Independent V1 PathClip Test";
    private const string PackageVersionDirectory = "1.0.0-independent-v1-pathcliptest";
#else
    private static bool IsClipTestBuild => false;
    private const string PrinterName = "HOSACO HC-630 (Independent V1.6.6)";
    private const string FileTestPrinterName = "HOSACO HC-630 (File Output Test V1.6.6)";
    private const string DriverName = "HOSACO HC-630 Independent V1.6.6";
    private const string PackageVersionDirectory = "1.6.6-independent-v1.6.6";
#endif
    private const string ResourcePrefix = "Hosaco.Package.";
    private static readonly string PackageRoot = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "HOSACO", "HC-630", "DriverPackage", PackageVersionDirectory);

    private readonly Label packageInfo = new(), status = new(), portLabel = new(), queueInfo = new(), certificateInfo = new();
    private readonly LinkLabel attribution = new();
    private readonly TextBox log = new();
    private readonly ComboBox ports = new();
    private readonly CheckBox trust = new(), safeFileOutput = new();
    private readonly Button language = new(), inspect = new(), install = new(), refresh = new(), autoDetect = new();
    private readonly Button updatePort = new(), openProperties = new(), openPreferences = new(), portHelp = new();
    private readonly GroupBox packageGroup = new(), connectionGroup = new(), pageSetupGroup = new();
    private readonly Label pageSetupInfo = new(), materialLabel = new(), widthLabel = new(), lengthLabel = new(), materialNote = new();
    private readonly ComboBox materialProfile = new();
    private readonly NumericUpDown materialWidth = new(), materialLength = new();
    private readonly Label savedMediaPresetLabel = new(), mediaPresetNameLabel = new();
    private readonly ComboBox savedMediaPresets = new();
    private readonly TextBox mediaPresetName = new();
    private readonly Button saveNamedMediaPreset = new(), deleteNamedMediaPreset = new();
    private readonly CheckBox mirrorOutput = new();
    private readonly Button saveMediaProfile = new(), previewGuide = new();
    private readonly TabControl wizardTabs = new();
    private readonly ProgressBar wizardProgress = new(), installProgress = new();
    private readonly Label wizardStepInfo = new(), reviewSummary = new(), reviewSafety = new(), completionInfo = new();
    private readonly FlowLayoutPanel wizardNavigation = new();
    private readonly Button backStep = new(), nextStep = new(), cancelStep = new(), doneProperties = new();
    private readonly GroupBox reviewGroup = new();

    private readonly Button navOverview = new(), navMaterial = new(), navPreview = new(), navDevice = new(), navAbout = new();
    private readonly Button quickMaterialAction = new(), quickPreviewAction = new(), quickDeviceAction = new();
    private readonly Button previewPreferencesAction = new(), previewGuideAction = new();
    private readonly Button loadPlotPreview = new();
    private readonly Button createSafeCaptureQueue = new(), refreshCapturedPreview = new(), cleanupCaptureQueue = new();
    private readonly Label plotPreviewStatus = new(), captureQueueStatus = new(), previewCaption = new();
    private readonly List<PlotPreviewSegment> plotPreviewSegments = new();
    private string plotPreviewFileName = "", plotPreviewWarning = "";
    private PlotPreviewJobMetadata? plotPreviewJobMetadata;
    private string captureSessionFile = "", captureOutputFile = "", captureQueueName = "", captureOutputDirectory = "";
    private string captureStatusEnglish = "No safe capture queue is active.";
    private string captureStatusPersian = "صف امن ضبط خروجی فعال نیست.";
    private bool captureOperationRunning, plotPreviewIsCapture;
    private readonly Label appTitle = new(), appSubtitle = new(), designBadge = new();
    private readonly Label sidebarDeviceTitle = new(), sidebarDeviceStatus = new();
    private Panel dashboardSideStack = new(), dashboardSidebarDivider = new();
    private FlowLayoutPanel dashboardSideNav = new();
    private Label dashboardSidebarHeading = new(), dashboardSidebarDeveloper = new();
    private readonly ToolTip navigationToolTip = new();
    private readonly Label overviewQueueStatus = new(), dashboardMaterialValue = new(), dashboardSheetValue = new();
    private readonly Label dashboardMirrorValue = new(), dashboardPortValue = new();
    private readonly Label previewSizeValue = new(), previewOrientationValue = new();
    private readonly Label previewMirrorValue = new(), previewBoundsValue = new();
    private readonly Label progressHeading = new(), aboutInfo = new();
    private readonly Panel previewSurface = new(), dashboardBody = new(), dashboardSidebar = new(), dashboardWorkspace = new();
    private readonly List<(Label Title, Label Subtitle, string EnTitle, string FaTitle, string EnSubtitle, string FaSubtitle)> pageHeadings = new();
    private readonly List<(Label Control, string English, string Persian)> dashboardTranslations = new();
    private readonly List<(DateTime Timestamp, string English, string Persian)> logHistory = new();
    private readonly GroupBox diagnosticsGroup = new();
    private bool fa = false, busy, ciInstallTestMode, suppressSettingsEvents, installFailed, suppressMediaPresetSelection;
    private int wizardPageIndex;
    private string packageText = "", completionMessage = "";
    private bool packageReady;
    private readonly record struct PlotPreviewSegment(double X1, double Y1, double X2, double Y2, bool PenDown);
    private sealed record PlotPreviewJobMetadata(
        decimal MediaWidthMm, decimal MediaLengthMm, int OffsetXmm, int OffsetYmm,
        int RotationDegrees, bool OffsetsAvailable, bool MirrorWidth, string MediaSource);
    private sealed class PlotPreviewDocument
    {
        public List<PlotPreviewSegment> Segments { get; } = new();
        public HashSet<string> UnsupportedCommands { get; } = new(StringComparer.OrdinalIgnoreCase);
        public int InvalidCommands { get; set; }
        public bool Completed { get; set; }
    }

    private const decimal MinimumMediaMm = 30m;
    private const decimal MaximumMediaWidthMm = 630m;
    private const decimal MaximumMediaLengthMm = 4980m;
    private static readonly string SettingsDirectory = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "HOSACO", "HC-630");
    private static readonly string CaptureWorkspaceRoot = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "HOSACO", "HC-630", "PreviewCaptures");
    private static string CaptureSessionIndexPath => Path.Combine(CaptureWorkspaceRoot, "active-session.txt");
    private static readonly string SettingsFile = Path.Combine(SettingsDirectory, "settings.ini");
    private static readonly string[] MaterialKeys = { "General", "Vinyl", "Paper", "HeatTransfer", "Other" };
    private const string MediaPresetsRegistryPath = @"Software\HOSACO\HC-630\MediaPresets";
    private const int MaximumSavedMediaPresets = 32;

    private static string UiPackageFileName
    {
        get
        {
            var resources = typeof(MainForm).Assembly.GetManifestResourceNames();
            // The Control Center is also used by the driver-core CI pipeline,
            // which can embed the V131 OEM UI while validating the legacy V1.2
            // queue. Do not hard-code the release UI generation here: identify
            // the one content-versioned OEM UI resource actually embedded by
            // the current build. Control Center 1.6.7 reuses the unchanged V1.6.6 driver plug-in.
            var versionedPrefix = ResourcePrefix + "HOSACOUI-V";
            var matches = resources
                .Where(name => name.StartsWith(versionedPrefix, StringComparison.OrdinalIgnoreCase) &&
                               name.EndsWith(".dll", StringComparison.OrdinalIgnoreCase))
                .ToArray();
            if (matches.Length == 1)
                return matches[0][ResourcePrefix.Length..];
            if (matches.Length > 1)
                throw new InvalidDataException("Expected one content-versioned HOSACO OEM UI DLL resource; found " + matches.Length + ".");

            // Compatibility for developer builds that embed a fixed-name DLL.
            var legacyNames = new[]
            {
                ResourcePrefix + "HOSACOUI-V166.dll",
                ResourcePrefix + "HOSACOUI.dll"
            };
            var legacyMatches = resources
                .Where(name => legacyNames.Contains(name, StringComparer.OrdinalIgnoreCase))
                .ToArray();
            if (legacyMatches.Length == 1)
                return legacyMatches[0][ResourcePrefix.Length..];

            throw new InvalidDataException(
                "Expected exactly one versioned HOSACO OEM UI DLL resource (or one developer fallback); found " +
                matches.Length + " versioned and " + legacyMatches.Length + " fallback resources.");
        }
    }

    private static (string Resource, string RelativePath)[] PackageFiles
    {
        get
        {
            var uiFileName = UiPackageFileName;
            return new[]
            {
                (ResourcePrefix + "HOSACO-HC630-V3.inf", "HOSACO-HC630-V3.inf"),
                (ResourcePrefix + "HOSACO-HC630-V3.cat", "HOSACO-HC630-V3.cat"),
                (ResourcePrefix + "HOSACO-HC630-V3.gpd", "HOSACO-HC630-V3.gpd"),
                (ResourcePrefix + "HOSACO-HC630-pipelineconfig.xml", "HOSACO-HC630-pipelineconfig.xml"),
                (ResourcePrefix + "HOSACO-HC630-V3.ini", "HOSACO-HC630-V3.ini"),
                (ResourcePrefix + uiFileName, uiFileName),
                (ResourcePrefix + "HOSACO-HC630-TestSigning.cer", "HOSACO-HC630-TestSigning.cer"),
                (ResourcePrefix + "HOSACOFilter.dll", Path.Combine("amd64", "HOSACOFilter.dll"))
            };
        }
    }

    public MainForm(string[] args)
    {
        Text = "HOSACO HC-630 | Plotter Control Center 1.6.7";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(760, 620);
        Size = new Size(1360, 900);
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
            Text = "CUSTOM MEDIA WORKSPACE  |  Control Center 1.6.7",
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
        ports.DropDownStyle = ComboBoxStyle.DropDown;
        ports.AutoCompleteMode = AutoCompleteMode.SuggestAppend;
        ports.AutoCompleteSource = AutoCompleteSource.ListItems;
        ports.Width = 210;
        Add(connectionGroup, ports);
        refresh.AutoSize = true; refresh.Click += (_, _) => { RefreshPorts(); RefreshPrinterQueueStatus(); };
        Add(connectionGroup, refresh);
        autoDetect.AutoSize = true; autoDetect.Click += (_, _) => AutoDetectPort(true);
        Add(connectionGroup, autoDetect);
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
        mirrorOutput.Checked = false;
        mirrorOutput.CheckedChanged += (_, _) => { if (!suppressSettingsEvents) SaveMirrorPreference(); };
        Add(pageSetupGroup, mirrorOutput);
        var materialRow = new FlowLayoutPanel
        {
            Width = 1020, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 3, 0, 0), Padding = new Padding(0, 1, 0, 1)
        };
        materialLabel.AutoSize = true; materialLabel.Margin = new Padding(3, 8, 8, 0);
        materialRow.Controls.Add(materialLabel);
        materialProfile.DropDownStyle = ComboBoxStyle.DropDownList; materialProfile.Width = 165;
        materialProfile.Items.AddRange(new object[] { "General", "Vinyl", "Paper", "Heat transfer", "Other" });
        materialProfile.SelectedIndex = 0;
        materialRow.Controls.Add(materialProfile);
        Add(pageSetupGroup, materialRow);
        var presetSelectRow = new FlowLayoutPanel
        {
            Width = 1020, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 4, 0, 0), Padding = new Padding(0, 2, 0, 2)
        };
        savedMediaPresetLabel.AutoSize = true;
        savedMediaPresetLabel.Margin = new Padding(3, 8, 8, 0);
        presetSelectRow.Controls.Add(savedMediaPresetLabel);
        savedMediaPresets.DropDownStyle = ComboBoxStyle.DropDownList;
        savedMediaPresets.Width = 260;
        savedMediaPresets.SelectedIndexChanged += (_, _) => LoadSelectedMediaPreset();
        presetSelectRow.Controls.Add(savedMediaPresets);
        Add(pageSetupGroup, presetSelectRow);

        var presetNameRow = new FlowLayoutPanel
        {
            Width = 1020, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 2, 0, 0), Padding = new Padding(0, 2, 0, 2)
        };
        mediaPresetNameLabel.AutoSize = true;
        mediaPresetNameLabel.Margin = new Padding(3, 8, 8, 0);
        presetNameRow.Controls.Add(mediaPresetNameLabel);
        mediaPresetName.MaxLength = 48;
        mediaPresetName.Width = 220;
        presetNameRow.Controls.Add(mediaPresetName);
        saveNamedMediaPreset.AutoSize = true;
        saveNamedMediaPreset.Click += (_, _) => SaveNamedMediaPreset();
        presetNameRow.Controls.Add(saveNamedMediaPreset);
        deleteNamedMediaPreset.AutoSize = true;
        deleteNamedMediaPreset.Click += (_, _) => DeleteNamedMediaPreset();
        presetNameRow.Controls.Add(deleteNamedMediaPreset);
        Add(pageSetupGroup, presetNameRow);

        // Logical axis order is vertical and stable in both LTR and RTL layouts.
        var widthRow = new FlowLayoutPanel
        {
            Width = 1020, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 3, 0, 0), Padding = new Padding(0, 2, 0, 2)
        };
        widthLabel.AutoSize = true; widthLabel.Margin = new Padding(3, 8, 5, 0);
        widthRow.Controls.Add(widthLabel);
        ConfigureMillimetres(materialWidth, 630m, MaximumMediaWidthMm);
        materialWidth.Width = 160;
        widthRow.Controls.Add(materialWidth);
        Add(pageSetupGroup, widthRow);

        var lengthRow = new FlowLayoutPanel
        {
            Width = 1020, AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 2, 0, 0), Padding = new Padding(0, 2, 0, 2)
        };
        lengthLabel.AutoSize = true; lengthLabel.Margin = new Padding(3, 8, 5, 0);
        lengthRow.Controls.Add(lengthLabel);
        ConfigureMillimetres(materialLength, 1000m, MaximumMediaLengthMm);
        materialLength.Width = 160;
        lengthRow.Controls.Add(materialLength);
        Add(pageSetupGroup, lengthRow);
        materialNote.AutoSize = true; materialNote.MaximumSize = new Size(780, 0);
        Add(pageSetupGroup, materialNote);

        // Keep the three final actions together so short windows can wrap them
        // into one or two compact rows instead of pushing the last buttons below
        // the Material & Size viewport.
        var mediaActionsRow = new FlowLayoutPanel
        {
            Name = "mediaActionsRow", Width = 1020,
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink,
            WrapContents = true, FlowDirection = FlowDirection.LeftToRight,
            Margin = new Padding(0, 4, 0, 0), Padding = new Padding(0, 1, 0, 1)
        };
        saveMediaProfile.AutoSize = true;
        saveMediaProfile.Margin = new Padding(3, 2, 5, 2);
        saveMediaProfile.Click += async (_, _) => await SaveMediaProfile();
        mediaActionsRow.Controls.Add(saveMediaProfile);
        previewGuide.AutoSize = true;
        previewGuide.Margin = new Padding(3, 2, 5, 2);
        previewGuide.Click += (_, _) => ShowFreeHandPreviewGuide();
        mediaActionsRow.Controls.Add(previewGuide);
        openPreferences.AutoSize = true;
        openPreferences.Margin = new Padding(3, 2, 5, 2);
        openPreferences.Click += (_, _) => OpenPrintingPreferences();
        mediaActionsRow.Controls.Add(openPreferences);
        Add(pageSetupGroup, mediaActionsRow);

        // Hardware acceptance was already confirmed by the owner.
        // The released Control Center intentionally has no repeat motion-test button.

        var logGroup = diagnosticsGroup;
        logGroup.Text = "Diagnostics";
        logGroup.Width = 1080;
        logGroup.Height = 150;
        logGroup.Padding = new Padding(10);
        logGroup.Margin = new Padding(0, 10, 0, 0);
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
        RestoreCaptureSessionState();
        RefreshSavedMediaPresets();
        if (!IsClipTestBuild)
            AutoDetectPort(false);
        CheckPackage(false);

        Shown += async (_, _) =>
        {
            if (args.Contains("--verify-package", StringComparer.OrdinalIgnoreCase))
            {
                var verificationPath = Path.Combine(AppContext.BaseDirectory, "ci-package-verification.txt");
                try
                {
                    var valid = CheckPackage(true);
                    var details = new StringBuilder()
                        .AppendLine("Package verification: " + (valid ? "PASS" : "FAIL"))
                        .AppendLine("Package root: " + PackageRoot)
                        .AppendLine("Expected resources:");
                    foreach (var (resource, relativePath) in PackageFiles)
                    {
                        using var stream = typeof(MainForm).Assembly.GetManifestResourceStream(resource);
                        var diskPath = Path.Combine(PackageRoot, relativePath);
                        details.AppendLine($"{resource} -> {relativePath}: resource={(stream != null)}, extracted={File.Exists(diskPath)}");
                    }
                    details.AppendLine("Result: " + packageText);
                    File.WriteAllText(verificationPath, details.ToString(), Encoding.UTF8);
                    Environment.ExitCode = valid ? 0 : 1;
                }
                catch (Exception ex)
                {
                    try { File.WriteAllText(verificationPath, "Package verification threw: " + ex, Encoding.UTF8); } catch { }
                    Environment.ExitCode = 1;
                }
                Close();
            }
            else if (args.Contains("--verify-installer-ui", StringComparer.OrdinalIgnoreCase))
            {
                var expectedPages = new[] { "Overview", "Material & Size", "Print Preview", "Device & Port", "About", "Installation" };
                var actualPages = wizardTabs.TabPages.Cast<TabPage>().Select(page => page.Text).ToArray();
                var expectedHeadings = new[] { "Printer overview", "Material & sheet size", "Print preview", "Device & port", "About HOSACO", "Installation status" };
                var actualHeadings = pageHeadings.Select(page => page.EnTitle).ToArray();

                // Verify COM-number policy independently of hardware presence.
                var comNamePolicyValid = IsComPortName("COM1") &&
                                         IsComPortName("COM9") &&
                                         IsComPortName("COM27") &&
                                         !IsComPortName("LPT1");
                var syntheticComPorts = NormalizeComPortCandidates(new[]
                {
                    "COM1", "COM9", "COM27", "USB Serial Port (COM14)", "LPT1"
                });
                var syntheticComPolicyValid = syntheticComPorts.SequenceEqual(
                    new[] { "COM1", "COM9", "COM14", "COM27" }, StringComparer.OrdinalIgnoreCase);
                RefreshPorts();
                var windowsComPorts = GetAvailableComPorts();
                var listedComPorts = ports.Items.Cast<string>().ToArray();
                var allWindowsPortsListed = windowsComPorts.All(port =>
                    listedComPorts.Contains(port, StringComparer.OrdinalIgnoreCase));
                var allWindowsPortsValid = windowsComPorts.All(IsValidPort);
                var initialPageValid = wizardTabs.SelectedIndex == 0 && wizardPageIndex == 0;
                SetWizardPage(3);
                var originalPortText = ports.Text;
                ports.Text = "COM999";
                var manualComEntryEnabled = string.Equals(ports.Text, "COM999", StringComparison.OrdinalIgnoreCase);
                var manualComEntryValid = manualComEntryEnabled && IsValidPort("COM999") &&
                                          !IsValidPort("COM0") && !IsValidPort("LPT1");
                var portItemSet = ports.Items.Cast<string>().ToHashSet(StringComparer.OrdinalIgnoreCase);
                var standardComChoicesPresent = Enumerable.Range(1, 256)
                    .All(number => portItemSet.Contains("COM" + number.ToString(CultureInfo.InvariantCulture)));
                ports.Text = originalPortText;
                var portSelectorReachable = connectionGroup.Visible && ports.Visible && ports.Enabled &&
                                            autoDetect.Visible && autoDetect.Enabled &&
                                            ports.DropDownStyle == ComboBoxStyle.DropDown &&
                                            ports.AutoCompleteSource == AutoCompleteSource.ListItems &&
                                            manualComEntryEnabled && manualComEntryValid &&
                                            standardComChoicesPresent;
                var autoDetectConfigured = autoDetect.Enabled &&
                                           string.Equals(autoDetect.Text, "Auto-detect", StringComparison.Ordinal);
                SetWizardPage(0);

                var originalWindowSize = Size;
                var originalLanguageState = fa;
                var originalPageIndex = wizardPageIndex;
                Size = new Size(820, 640);
                SetWizardPage(1);
                Application.DoEvents();
                var compactNavigationValid = dashboardSidebar.Width <= 100 &&
                                             dashboardWorkspace.ClientSize.Width >= 480 &&
                                             navOverview.Visible && navMaterial.Visible &&
                                             savedMediaPresets.Visible && mediaPresetName.Visible &&
                                             materialWidth.Visible && materialLength.Visible;
                var materialContentPanel = pageSetupGroup.Controls.OfType<FlowLayoutPanel>()
                    .FirstOrDefault(panel => panel.Name != "mediaActionsRow");
                var compactActionsRow = pageSetupGroup.Controls.OfType<FlowLayoutPanel>()
                    .FirstOrDefault(row => row.Name == "mediaActionsRow");
                bool IsCompactActionFooterVisible()
                {
                    if (materialContentPanel == null || compactActionsRow == null ||
                        !materialContentPanel.Visible || !compactActionsRow.Visible)
                        return false;

                    var footerInsideGroup = compactActionsRow.Top >= 0 &&
                        compactActionsRow.Bottom <= pageSetupGroup.ClientSize.Height &&
                        compactActionsRow.Left >= 0 &&
                        compactActionsRow.Right <= pageSetupGroup.ClientSize.Width;
                    var scrollAreaStopsAboveFooter = materialContentPanel.Bottom <= compactActionsRow.Top;
                    var buttonsInsideFooter = compactActionsRow.Controls.OfType<Button>().Count() == 3 &&
                        compactActionsRow.Controls.OfType<Button>().All(button =>
                            button.Visible && button.Left >= 0 && button.Top >= 0 &&
                            button.Right <= compactActionsRow.ClientSize.Width &&
                            button.Bottom <= compactActionsRow.ClientSize.Height);
                    return footerInsideGroup && scrollAreaStopsAboveFooter && buttonsInsideFooter;
                }

                bool AreMediaAxesSideBySide()
                {
                    if (widthLabel.Parent == null || lengthLabel.Parent == null ||
                        !ReferenceEquals(materialWidth.Parent, widthLabel.Parent) ||
                        !ReferenceEquals(materialLength.Parent, lengthLabel.Parent))
                        return false;

                    var xRow = widthLabel.Parent;
                    var yRow = lengthLabel.Parent;
                    var xBounds = new Rectangle(xRow.PointToScreen(Point.Empty), xRow.Size);
                    var yBounds = new Rectangle(yRow.PointToScreen(Point.Empty), yRow.Size);
                    var sameVisualRow = Math.Abs(xBounds.Top - yBounds.Top) <= 8 &&
                                        Math.Abs(xBounds.Height - yBounds.Height) <= 12;
                    var separateColumns = xBounds.Width >= 180 && yBounds.Width >= 180 &&
                        (xBounds.Right <= yBounds.Left + 2 || yBounds.Right <= xBounds.Left + 2);
                    var editorsVisible = materialWidth.Visible && materialLength.Visible &&
                        materialWidth.Bounds.Width >= 100 && materialLength.Bounds.Width >= 100;
                    return sameVisualRow && separateColumns && editorsVisible;
                }

                var compactActionsVisibleEnglish = IsCompactActionFooterVisible();
                var mediaAxesSideBySideEnglish = AreMediaAxesSideBySide();
                if (!fa) language.PerformClick();
                Application.DoEvents();
                var compactActionsVisiblePersian = IsCompactActionFooterVisible();
                var mediaAxesSideBySidePersian = AreMediaAxesSideBySide();
                var compactActionsVisible = compactActionsVisibleEnglish && compactActionsVisiblePersian;
                if (fa != originalLanguageState) language.PerformClick();
                bool IsScrollAtBottom(ScrollableControl? control)
                {
                    if (control == null) return false;
                    control.PerformLayout();
                    var maxOffset = Math.Max(0, control.DisplayRectangle.Height - control.ClientSize.Height);
                    return maxOffset == 0 || maxOffset + control.AutoScrollPosition.Y <= 3;
                }

                bool materialScrollReachable = materialContentPanel != null &&
                    materialContentPanel.DisplayRectangle.Height > materialContentPanel.ClientSize.Height + 3;
                var materialScrollMaxOffset = materialContentPanel == null ? 0 :
                    Math.Max(0, materialContentPanel.DisplayRectangle.Height - materialContentPanel.ClientSize.Height);
                var originalMaterialAutoScrollMinSize = materialContentPanel?.AutoScrollMinSize ?? Size.Empty;
                if (materialContentPanel != null)
                {
                    // Simulate content overflow such as a high-DPI compact layout so
                    // the regression check always exercises the actual scroll anchor.
                    materialContentPanel.AutoScrollMinSize = new Size(
                        originalMaterialAutoScrollMinSize.Width,
                        Math.Max(originalMaterialAutoScrollMinSize.Height, materialContentPanel.ClientSize.Height + 160));
                    materialContentPanel.PerformLayout();
                    materialScrollMaxOffset = Math.Max(0,
                        materialContentPanel.DisplayRectangle.Height - materialContentPanel.ClientSize.Height);
                }
                materialScrollReachable = materialContentPanel != null && materialScrollMaxOffset > 3;
                if (materialScrollReachable && materialContentPanel != null)
                    materialContentPanel.AutoScrollPosition = new Point(0,
                        materialScrollMaxOffset);
                Application.DoEvents();
                var materialScrollBottomReached = materialScrollReachable && IsScrollAtBottom(materialContentPanel);
                var materialScrollOffsetAtBottom = materialContentPanel == null ? 0 : -materialContentPanel.AutoScrollPosition.Y;
                Size = new Size(1240, 840);
                Application.DoEvents();
                var materialScrollBottomAfterResize = materialScrollBottomReached && IsScrollAtBottom(materialContentPanel);
                var materialScrollOffsetAfterFullResize = materialContentPanel != null
                    ? -materialContentPanel.AutoScrollPosition.Y : 0;
                Size = new Size(820, 640);
                Application.DoEvents();
                var materialScrollStable = materialScrollBottomAfterResize && IsScrollAtBottom(materialContentPanel);
                var materialScrollOffsetAfterCompactResize = materialContentPanel == null ? 0 :
                    -materialContentPanel.AutoScrollPosition.Y;
                var materialScrollMaxOffsetAfterCompactResize = materialContentPanel == null ? 0 :
                    Math.Max(0, materialContentPanel.DisplayRectangle.Height - materialContentPanel.ClientSize.Height);
                if (materialContentPanel != null)
                {
                    materialContentPanel.AutoScrollPosition = Point.Empty;
                    materialContentPanel.AutoScrollMinSize = originalMaterialAutoScrollMinSize;
                    materialContentPanel.PerformLayout();
                }
                Size = originalWindowSize;
                SetWizardPage(originalPageIndex);
                Application.DoEvents();
                var mediaPresetStorageValid = VerifyMediaPresetStorageRoundTrip();
                var mediaSettingsStorageValid = VerifyMediaSettingsFileRoundTrip();
                var plotPreviewDecoderValid = VerifyPlotPreviewDecoder();

                var valid = wizardTabs.TabPages.Count == expectedPages.Length &&
                            compactNavigationValid && compactActionsVisible &&
                            materialScrollStable &&
                            mediaAxesSideBySideEnglish && mediaAxesSideBySidePersian &&
                            mediaPresetStorageValid && mediaSettingsStorageValid &&
                            plotPreviewDecoderValid &&
                            actualPages.SequenceEqual(expectedPages, StringComparer.Ordinal) &&
                            actualHeadings.SequenceEqual(expectedHeadings, StringComparer.Ordinal) &&
                            initialPageValid &&
                            navOverview.Enabled && navMaterial.Enabled &&
                            navPreview.Enabled && navDevice.Enabled && navAbout.Enabled &&
                            !safeFileOutput.Visible &&
                            installProgress.Style == ProgressBarStyle.Blocks &&
                            progressHeading.AutoSize &&
                            comNamePolicyValid && syntheticComPolicyValid &&
                            allWindowsPortsListed && allWindowsPortsValid &&
                            portSelectorReachable && autoDetectConfigured;

                var report = new StringBuilder()
                    .AppendLine("Dashboard verification: " + (valid ? "PASS" : "FAIL"))
                    .AppendLine("Tabs: " + string.Join(" | ", actualPages))
                    .AppendLine("Headings: " + string.Join(" | ", actualHeadings))
                    .AppendLine("Initial page: " + wizardTabs.SelectedIndex)
                    .AppendLine("Navigation: " + string.Join(", ", new[] { navOverview, navMaterial, navPreview, navDevice, navAbout }.Select(button => button.Enabled ? "enabled" : "disabled")))
                    .AppendLine("Internal File Output hidden: " + !safeFileOutput.Visible)
                    .AppendLine("COM name policy COM1/COM9/COM27 accepted; LPT1 rejected: " + (comNamePolicyValid ? "PASS" : "FAIL"))
                    .AppendLine("Windows COM ports (SerialPort + registry + WMI): " + (windowsComPorts.Length == 0 ? "none reported" : string.Join(", ", windowsComPorts)))
                    .AppendLine("Synthetic COM1/COM9/COM14/COM27 enumeration; LPT1 excluded: " + (syntheticComPolicyValid ? "PASS" : "FAIL"))
                    .AppendLine("Standard COM1-COM256 selector choices present; manual COM999 valid without PnP: " + (standardComChoicesPresent && manualComEntryValid ? "PASS" : "FAIL"))
                    .AppendLine("All Windows COM ports listed: " + (allWindowsPortsListed ? "PASS" : "FAIL"))
                    .AppendLine("All Windows-detected COM ports listed and valid: " + (allWindowsPortsValid && allWindowsPortsListed ? "PASS" : "FAIL"))
                    .AppendLine("Device & Port selector visible/enabled; every COM1-COM256 option present; manual COM999 accepted without PnP: " + (portSelectorReachable ? "PASS" : "FAIL"))
                    .AppendLine("Auto-detect control wired into UI: " + (autoDetectConfigured ? "PASS" : "FAIL"))
                    .AppendLine("Responsive 820x640 compact navigation and workspace: " + (compactNavigationValid ? "PASS" : "FAIL"))
                    .AppendLine("Material & Size docked action footer fits in the compact English and Persian viewport: " + (compactActionsVisible ? "PASS" : "FAIL"))
                    .AppendLine("Material sheet scroll preserves the bottom under simulated compact overflow through full-size and compact resizes: " + (materialScrollStable ? "PASS" : "FAIL"))
                    .AppendLine("Material scroll measurements: reachable=" + materialScrollReachable +
                        ", initialMaxOffset=" + materialScrollMaxOffset +
                        ", bottomOffset=" + materialScrollOffsetAtBottom +
                        ", fullResizeOffset=" + materialScrollOffsetAfterFullResize +
                        ", compactResizeOffset=" + materialScrollOffsetAfterCompactResize +
                        ", compactMaxOffset=" + materialScrollMaxOffsetAfterCompactResize)
                     .AppendLine("Compact action footer English: " + (compactActionsVisibleEnglish ? "PASS" : "FAIL"))
                     .AppendLine("Compact action footer Persian: " + (compactActionsVisiblePersian ? "PASS" : "FAIL"))
                    .AppendLine("Width X and Feed Length Y occupy separate side-by-side columns in English and Persian: " +
                        (mediaAxesSideBySideEnglish && mediaAxesSideBySidePersian ? "PASS" : "FAIL"))
                    .AppendLine("Named media preset registry round-trip (123 x 4567 mm, exact axes): " + (mediaPresetStorageValid ? "PASS" : "FAIL"))
                    .AppendLine("Control Center settings.ini atomic save/read round-trip (123 x 4567 then 321 x 4000 mm): " + (mediaSettingsStorageValid ? "PASS" : "FAIL"))
                    .AppendLine("PLT preview decoder (absolute/relative coordinates, pen up/down, !PG terminator): " + (plotPreviewDecoderValid ? "PASS" : "FAIL"))
                    .AppendLine("Dedicated installation progress control: " + (installProgress.Style == ProgressBarStyle.Blocks && progressHeading.AutoSize));
                try { File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "ci-ui-verification.txt"), report.ToString(), Encoding.UTF8); } catch { }
                WriteLog(report.ToString());
                Environment.ExitCode = valid ? 0 : 1;
                Close();
            }
            else if (args.Contains("--capture-ui-screenshots", StringComparer.OrdinalIgnoreCase))
            {
                var screenshotsDirectory = ArgumentValue(args, "--screenshots-dir");
                var reportPath = string.IsNullOrWhiteSpace(screenshotsDirectory)
                    ? Path.Combine(AppContext.BaseDirectory, "ci-screenshot-capture.txt")
                    : Path.Combine(screenshotsDirectory, "ci-screenshot-capture.txt");
                try
                {
                    if (string.IsNullOrWhiteSpace(screenshotsDirectory))
                        throw new ArgumentException("Pass --screenshots-dir with an output folder.");
                    CaptureDashboardScreenshots(screenshotsDirectory);
                    var files = Directory.GetFiles(screenshotsDirectory, "*.png")
                        .Select(path => new FileInfo(path))
                        .OrderBy(info => info.Name, StringComparer.OrdinalIgnoreCase)
                        .ToArray();
                    var report = new StringBuilder()
                        .AppendLine("Dashboard screenshot capture: PASS")
                        .AppendLine("Count: " + files.Length)
                        .AppendLine("Files:");
                    foreach (var file in files)
                        report.AppendLine(file.Name + " | " + file.Length + " bytes");
                    File.WriteAllText(reportPath, report.ToString(), Encoding.UTF8);
                    WriteLog("Actual Control Center screenshots captured: 12 standard English/Persian images plus four compact 820x640 images.");
                    Environment.ExitCode = files.Length == 16 && files.All(file => file.Length >= 10000) ? 0 : 1;
                }
                catch (Exception ex)
                {
                    try { File.WriteAllText(reportPath, "Dashboard screenshot capture: FAIL" + Environment.NewLine + ex, Encoding.UTF8); } catch { }
                    WriteLog("Dashboard screenshot capture failed: " + ex);
                    Environment.ExitCode = 1;
                }
                finally { Close(); }
            }
            else if (args.Contains("--verify-plot-preview-file", StringComparer.OrdinalIgnoreCase))
            {
                var flagIndex = Array.FindIndex(args, argument =>
                    string.Equals(argument, "--verify-plot-preview-file", StringComparison.OrdinalIgnoreCase));
                var inputPath = flagIndex >= 0 && flagIndex + 1 < args.Length ? args[flagIndex + 1] : "";
                var reportPath = Path.Combine(AppContext.BaseDirectory, "plot-preview-file-verification.txt");
                try
                {
                    var report = VerifyPlotPreviewFile(inputPath);
                    File.WriteAllText(reportPath, report, Encoding.UTF8);
                    WriteLog(report);
                    Environment.ExitCode = 0;
                }
                catch (Exception ex)
                {
                    var report = "Captured PDL preview verification: FAIL" + Environment.NewLine + ex;
                    try { File.WriteAllText(reportPath, report, Encoding.UTF8); } catch { }
                    WriteLog(report);
                    Environment.ExitCode = 1;
                }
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
                    var forcePackageFallback = args.Contains("--ci-force-package-fallback", StringComparer.OrdinalIgnoreCase);
                    if (forcePackageFallback && !string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("Forced package-install fallback is restricted to GitHub Actions CI.");
                    exitCode = await InstallPackage(captureFile!, ciTest: true, fileCaptureTest: true, ciForcePackageFallback: forcePackageFallback) ? 0 : 1;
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
            else if (args.Contains("--ci-selected-port-test", StringComparer.OrdinalIgnoreCase))
            {
                ciInstallTestMode = true;
                var ciLogPath = Path.Combine(AppContext.BaseDirectory, "ci-install-test.log");
                var exitCode = 1;
                try
                {
                    File.WriteAllText(ciLogPath, "HOSACO Control Center CI selected-COM queue update test" + Environment.NewLine);
                    if (!string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("Refusing selected-COM queue test outside GitHub Actions.");
                    var selectedPort = ArgumentValue(args, "--port")?.Trim().ToUpperInvariant();
                    if (string.IsNullOrWhiteSpace(selectedPort) || !IsComPortName(selectedPort) ||
                        !GetAvailableComPorts().Contains(selectedPort, StringComparer.OrdinalIgnoreCase))
                        throw new InvalidOperationException("CI selected-COM test requires an enumerated COM port and never opens that port.");
                    ports.Text = selectedPort;
                    exitCode = await InstallPackage(selectedPort!, ciTest: true, ciSelectedPortTest: true) ? 0 : 1;
                }
                catch (Exception ex)
                {
                    WriteLog("CI selected-COM queue test exception: " + ex);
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
                SetWizardPage(5);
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
                        fa ? "نام پورت نامعتبر است. یک شمارهٔ مثبت مانند COM9 وارد کنید."
                           : "Invalid COM port name. Enter a positive COM number such as COM9.",
                        "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    Close();
                    return;
                }
                // Preserve the exact media profile selected in the non-elevated
                // Control Center window when the elevated child process performs
                // driver registration and initializes the fresh printer queue.
                var elevatedWidth = ParseMediaArgument(args, "--media-width", MinimumMediaMm, MaximumMediaWidthMm);
                var elevatedLength = ParseMediaArgument(args, "--media-length", MinimumMediaMm, MaximumMediaLengthMm);
                var elevatedMaterial = ArgumentValue(args, "--material") ?? "General";
                if (!MaterialKeys.Contains(elevatedMaterial, StringComparer.OrdinalIgnoreCase))
                    throw new ArgumentException("Unknown material profile passed to the elevated installer.");
                suppressSettingsEvents = true;
                materialWidth.Value = elevatedWidth;
                materialLength.Value = elevatedLength;
                materialProfile.SelectedIndex = Array.FindIndex(MaterialKeys,
                    key => string.Equals(key, elevatedMaterial, StringComparison.OrdinalIgnoreCase));
                mirrorOutput.Checked = string.Equals(ArgumentValue(args, "--mirror"), "1", StringComparison.OrdinalIgnoreCase);
                suppressSettingsEvents = false;
                if (ports.Items.Contains(port)) ports.SelectedItem = port; else ports.Text = port;
                trust.Checked = true;
                UpdateDashboardSummaries();
                UpdateReviewSummary();
                SetWizardPage(3);
                await RequestInstall(args.Contains("--confirmed-hardware", StringComparer.OrdinalIgnoreCase));
            }
            else if (args.Contains("--apply-media-settings", StringComparer.OrdinalIgnoreCase))
            {
                try
                {
                    var width = ParseMediaArgument(args, "--media-width", MinimumMediaMm, MaximumMediaWidthMm);
                    var length = ParseMediaArgument(args, "--media-length", MinimumMediaMm, MaximumMediaLengthMm);
                    var mirror = string.Equals(ArgumentValue(args, "--mirror"), "1", StringComparison.OrdinalIgnoreCase);
                    var material = ArgumentValue(args, "--material") ?? "General";
                    if (!MaterialKeys.Contains(material, StringComparer.OrdinalIgnoreCase))
                        throw new ArgumentException("Unknown material profile.");
                    WriteSettingsFile(mirror, material, width, length, "");
                    Environment.ExitCode = 0;
                    MessageBox.Show(this,
                        fa ? "پروفایل پایه ذخیره شد؛ ابعاد موقت هر سند را از Properties چاپگر HOSACO تعیین کنید. فرم دائمی ویندوز ساخته نشد."
                           : "The default profile was saved. Set each document's temporary dimensions in HOSACO Printer Properties; no permanent Windows form was created.",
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

        root.SuspendLayout();
        root.Controls.Clear();
        root.FlowDirection = FlowDirection.TopDown;
        root.WrapContents = false;
        root.AutoScroll = true;
        root.Padding = new Padding(0);
        root.BackColor = Color.FromArgb(242, 245, 249);

        header.SuspendLayout();
        header.Controls.Clear();
        header.FlowDirection = FlowDirection.LeftToRight;
        header.WrapContents = false;
        header.Padding = new Padding(18, 8, 18, 8);
        header.Height = 66;
        header.BackColor = Color.White;
        header.Margin = new Padding(0);

        var logo = new Label
        {
            Text = "H", Width = 42, Height = 42, TextAlign = ContentAlignment.MiddleCenter,
            Font = new Font("Segoe UI", 19F, FontStyle.Bold), ForeColor = Color.White,
            BackColor = Color.FromArgb(38, 103, 216), Margin = new Padding(0, 3, 10, 0)
        };
        var brand = new FlowLayoutPanel
        {
            FlowDirection = FlowDirection.TopDown, WrapContents = false, Width = 340, Height = 48,
            Margin = new Padding(0), Padding = new Padding(0), BackColor = Color.White
        };
        appTitle.Text = "HOSACO HC-630";
        appTitle.AutoSize = true;
        appTitle.Font = new Font("Segoe UI", 15F, FontStyle.Bold);
        appTitle.ForeColor = Color.FromArgb(24, 42, 64);
        appTitle.Margin = new Padding(0);
        appSubtitle.Text = "PLOTTER CONTROL CENTER";
        appSubtitle.AutoSize = true;
        appSubtitle.Font = new Font("Segoe UI", 7.5F, FontStyle.Bold);
        appSubtitle.ForeColor = Color.FromArgb(105, 121, 142);
        appSubtitle.Margin = new Padding(1, -2, 0, 0);
        brand.Controls.Add(appTitle);
        brand.Controls.Add(appSubtitle);
        designBadge.Text = "JOB MEDIA · X / Y";
        designBadge.AutoSize = true;
        designBadge.Padding = new Padding(9, 6, 9, 6);
        designBadge.ForeColor = Color.FromArgb(40, 100, 205);
        designBadge.BackColor = Color.FromArgb(235, 243, 255);
        designBadge.Font = new Font("Segoe UI", 8F, FontStyle.Bold);
        designBadge.Margin = new Padding(0, 12, 12, 0);
        var headerSpacer = new Panel { Width = 20, Height = 1, Margin = new Padding(0), BackColor = Color.White };
        language.AutoSize = false;
        language.Width = 104;
        language.Height = 36;
        language.FlatStyle = FlatStyle.Flat;
        language.FlatAppearance.BorderColor = Color.FromArgb(220, 228, 238);
        language.BackColor = Color.FromArgb(248, 250, 253);
        language.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
        language.Margin = new Padding(0, 7, 0, 0);
        header.Controls.Add(logo);
        header.Controls.Add(brand);
        header.Controls.Add(headerSpacer);
        header.Controls.Add(designBadge);
        header.Controls.Add(language);
        header.ResumeLayout(true);

        dashboardBody.Controls.Clear();
        dashboardBody.Dock = DockStyle.None;
        dashboardBody.BackColor = Color.FromArgb(242, 245, 249);
        dashboardSidebar.Controls.Clear();
        dashboardSidebar.Dock = DockStyle.Left;
        dashboardSidebar.Width = 232;
        dashboardSidebar.BackColor = Color.FromArgb(20, 39, 62);
        dashboardWorkspace.Controls.Clear();
        dashboardWorkspace.Dock = DockStyle.Fill;
        dashboardWorkspace.BackColor = Color.FromArgb(242, 245, 249);
        dashboardBody.Controls.Add(dashboardWorkspace);
        dashboardBody.Controls.Add(dashboardSidebar);

        dashboardSideStack = new Panel { Dock = DockStyle.Fill, Padding = new Padding(12, 24, 12, 16), BackColor = dashboardSidebar.BackColor };
        dashboardSidebarHeading = new Label
        {
            Text = "WORKSPACE",
            Dock = DockStyle.Top, Height = 26, ForeColor = Color.FromArgb(151, 169, 191),
            Font = new Font("Segoe UI", 7.5F, FontStyle.Bold), Padding = new Padding(8, 4, 0, 0)
        };
        RegisterDashboardTranslation(dashboardSidebarHeading, "WORKSPACE", "فضای کاری");
        dashboardSideNav = new FlowLayoutPanel
        {
            Dock = DockStyle.Top, Height = 250, FlowDirection = FlowDirection.TopDown,
            WrapContents = false, Padding = new Padding(0, 6, 0, 0), Margin = new Padding(0),
            BackColor = dashboardSidebar.BackColor
        };
        ConfigureNavigationButton(navOverview);
        ConfigureNavigationButton(navMaterial);
        ConfigureNavigationButton(navPreview);
        ConfigureNavigationButton(navDevice);
        ConfigureNavigationButton(navAbout);
        navOverview.Click += (_, _) => SetWizardPage(0);
        navMaterial.Click += (_, _) => SetWizardPage(1);
        navPreview.Click += (_, _) => SetWizardPage(2);
        navDevice.Click += (_, _) => SetWizardPage(3);
        navAbout.Click += (_, _) => SetWizardPage(4);
        dashboardSideNav.Controls.AddRange(new Control[] { navOverview, navMaterial, navPreview, navDevice, navAbout });
        navigationToolTip.SetToolTip(navOverview, "Overview");
        navigationToolTip.SetToolTip(navMaterial, "Material & sheet size");
        navigationToolTip.SetToolTip(navPreview, "Print preview");
        navigationToolTip.SetToolTip(navDevice, "Device & port");
        navigationToolTip.SetToolTip(navAbout, "About HOSACO");

        dashboardSidebarDivider = new Panel { Dock = DockStyle.Top, Height = 1, BackColor = Color.FromArgb(56, 76, 100), Margin = new Padding(0, 18, 0, 12) };
        sidebarDeviceTitle.Text = "HOSACO HC-630";
        sidebarDeviceTitle.Dock = DockStyle.Top;
        sidebarDeviceTitle.Height = 28;
        sidebarDeviceTitle.ForeColor = Color.White;
        sidebarDeviceTitle.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
        sidebarDeviceTitle.Padding = new Padding(7, 5, 0, 0);
        sidebarDeviceStatus.Text = fa ? "در انتظار پیکربندی" : "READY TO CONFIGURE";
        sidebarDeviceStatus.Dock = DockStyle.Top;
        sidebarDeviceStatus.Height = 30;
        sidebarDeviceStatus.ForeColor = Color.FromArgb(155, 238, 204);
        sidebarDeviceStatus.Font = new Font("Segoe UI", 7.5F, FontStyle.Bold);
        sidebarDeviceStatus.Padding = new Padding(7, 6, 0, 0);

        dashboardSidebarDeveloper = new Label
        {
            Dock = DockStyle.Bottom, Height = 44,
            Text = "Ehsan Ahangar\nashkghalam.ir",
            ForeColor = Color.FromArgb(176, 191, 209),
            Font = new Font("Segoe UI", 8F), Padding = new Padding(7, 4, 0, 0)
        };
        dashboardSideStack.Controls.Add(dashboardSidebarDeveloper);
        dashboardSideStack.Controls.Add(sidebarDeviceStatus);
        dashboardSideStack.Controls.Add(sidebarDeviceTitle);
        dashboardSideStack.Controls.Add(dashboardSidebarDivider);
        dashboardSideStack.Controls.Add(dashboardSideNav);
        dashboardSideStack.Controls.Add(dashboardSidebarHeading);
        dashboardSidebar.Controls.Add(dashboardSideStack);

        wizardTabs.SuspendLayout();
        wizardTabs.TabPages.Clear();
        wizardTabs.Appearance = TabAppearance.FlatButtons;
        wizardTabs.SizeMode = TabSizeMode.Fixed;
        wizardTabs.ItemSize = new Size(0, 1);
        wizardTabs.Multiline = false;
        wizardTabs.Margin = new Padding(0);
        wizardTabs.Padding = new Point(0, 0);
        wizardTabs.Dock = DockStyle.Fill;
        wizardTabs.BackColor = Color.FromArgb(242, 245, 249);

        var overviewPage = new TabPage("Overview") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        var materialPage = new TabPage("Material & Size") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        var previewPage = new TabPage("Print Preview") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        var devicePage = new TabPage("Device & Port") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        var aboutPage = new TabPage("About") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        var progressPage = new TabPage("Installation") { BackColor = Color.FromArgb(242, 245, 249), Padding = new Padding(24, 18, 24, 18) };
        wizardTabs.TabPages.AddRange(new[] { overviewPage, materialPage, previewPage, devicePage, aboutPage, progressPage });
        wizardTabs.ResumeLayout(true);

        Panel CreatePageContent(TabPage page, string enTitle, string faTitle, string enSubtitle, string faSubtitle)
        {
            var content = new Panel { Dock = DockStyle.Fill, BackColor = page.BackColor, Padding = new Padding(0) };
            var title = new Label
            {
                Dock = DockStyle.Top, Height = 40, Font = new Font("Segoe UI", 20F, FontStyle.Bold),
                ForeColor = Color.FromArgb(24, 42, 64), Padding = new Padding(0, 0, 0, 2)
            };
            var subtitle = new Label
            {
                Dock = DockStyle.Top, Height = 28, Font = new Font("Segoe UI", 9.5F),
                ForeColor = Color.FromArgb(107, 124, 146), MaximumSize = new Size(980, 0)
            };
            pageHeadings.Add((title, subtitle, enTitle, faTitle, enSubtitle, faSubtitle));
            var headingPanel = new Panel { Dock = DockStyle.Top, Height = 72, BackColor = page.BackColor };
            headingPanel.Controls.Add(subtitle);
            headingPanel.Controls.Add(title);
            var host = new Panel { Dock = DockStyle.Fill, BackColor = page.BackColor };
            host.Controls.Add(content);
            host.Controls.Add(headingPanel);
            page.Controls.Add(host);
            return content;
        }

        pageHeadings.Clear();
        var overviewContent = CreatePageContent(
            overviewPage, "Printer overview", "نمای کلی چاپگر",
            "Manage your HOSACO HC-630 print queue and job settings.",
            "صف چاپ HOSACO HC-630 و تنظیمات کار را مدیریت کنید.");
        var materialContent = CreatePageContent(
            materialPage, "Material & sheet size", "متریال و اندازهٔ صفحه",
            "Choose the working material label and the actual sheet dimensions.",
            "نوع متریال و ابعاد واقعی کاغذ یا رول را تعیین کنید.");
        var previewContent = CreatePageContent(
            previewPage, "Print preview", "پیش‌نمایش چاپ",
            "Review the configured sheet and open the application's real print preview before sending a job.",
            "اندازهٔ صفحه را بررسی کنید و پیش از ارسال کار، پیش‌نمایش واقعی نرم‌افزار طراحی را باز کنید.");
        var deviceContent = CreatePageContent(
            devicePage, "Device & port", "دستگاه و پورت",
            "Install or reuse the independent HOSACO queue and review its connection.",
            "صف مستقل HOSACO را نصب یا استفاده کنید و ارتباط آن را بررسی کنید.");
        var aboutContent = CreatePageContent(
            aboutPage, "About HOSACO", "دربارهٔ HOSACO",
            "Product information, developer details and operating notes.",
            "اطلاعات محصول، توسعه‌دهنده و نکات استفاده.");
        var progressContent = CreatePageContent(
            progressPage, "Installation status", "وضعیت نصب",
            "Driver installation progress and the final result.",
            "پیشرفت نصب درایور و نتیجهٔ نهایی.");

        // OVERVIEW
        overviewQueueStatus.AutoSize = false;
        overviewQueueStatus.Dock = DockStyle.Top;
        overviewQueueStatus.Height = 62;
        overviewQueueStatus.Padding = new Padding(18, 13, 18, 10);
        overviewQueueStatus.Font = new Font("Segoe UI", 9.5F, FontStyle.Bold);
        overviewQueueStatus.BackColor = Color.White;
        overviewQueueStatus.ForeColor = Color.FromArgb(50, 105, 82);
        overviewQueueStatus.Margin = new Padding(0, 6, 0, 12);

        var cards = new FlowLayoutPanel
        {
            Dock = DockStyle.Top, Height = 145, WrapContents = false,
            FlowDirection = FlowDirection.LeftToRight, Padding = new Padding(0, 4, 0, 4),
            Margin = new Padding(0), BackColor = overviewContent.BackColor
        };
        Panel CreateSummaryCard(string captionEn, string captionFa, Label value, string noteEn, string noteFa, Color accent)
        {
            var card = new Panel
            {
                Width = 205, Height = 122, BackColor = Color.White,
                BorderStyle = BorderStyle.FixedSingle, Margin = new Padding(0, 0, 12, 0),
                Padding = new Padding(14, 10, 12, 8)
            };
            var stripe = new Panel { Dock = DockStyle.Left, Width = 4, BackColor = accent };
            var heading = new Label
            {
                Text = captionEn, Dock = DockStyle.Top, Height = 22,
                ForeColor = Color.FromArgb(102, 119, 141), Font = new Font("Segoe UI", 7.8F, FontStyle.Bold)
            };
            RegisterDashboardTranslation(heading, captionEn, captionFa);
            value.Dock = DockStyle.Top;
            value.Height = 34;
            value.Font = new Font("Segoe UI", 12F, FontStyle.Bold);
            value.ForeColor = Color.FromArgb(26, 47, 70);
            var detail = new Label
            {
                Text = noteEn, Dock = DockStyle.Fill, ForeColor = Color.FromArgb(127, 141, 160),
                Font = new Font("Segoe UI", 7.5F), Padding = new Padding(0, 3, 0, 0)
            };
            RegisterDashboardTranslation(detail, noteEn, noteFa);
            card.Controls.Add(detail);
            card.Controls.Add(value);
            card.Controls.Add(heading);
            card.Controls.Add(stripe);
            return card;
        }
        cards.Controls.Add(CreateSummaryCard("MATERIAL", "متریال", dashboardMaterialValue, "Saved job profile", "پروفایل کاری ذخیره‌شده", Color.FromArgb(42, 103, 216)));
        cards.Controls.Add(CreateSummaryCard("SHEET SIZE", "اندازهٔ صفحه", dashboardSheetValue, "Custom dimensions", "ابعاد سفارشی", Color.FromArgb(21, 143, 151)));
        cards.Controls.Add(CreateSummaryCard("OUTPUT MODE", "حالت خروجی", dashboardMirrorValue, "Default for new jobs", "پیش‌فرض کارهای جدید", Color.FromArgb(126, 87, 194)));
        cards.Controls.Add(CreateSummaryCard("DEVICE PORT", "پورت دستگاه", dashboardPortValue, "Serial connection", "اتصال سریال", Color.FromArgb(194, 110, 30)));
        void ResizeSummaryCards()
        {
            var cardWidth = Math.Clamp((cards.ClientSize.Width - 48) / 4, 150, 205);
            foreach (Control card in cards.Controls)
                card.Width = cardWidth;
        }
        cards.SizeChanged += (_, _) => ResizeSummaryCards();
        ResizeSummaryCards();

        var lower = new TableLayoutPanel
        {
            Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1, BackColor = overviewContent.BackColor,
            Padding = new Padding(0, 4, 0, 0), Margin = new Padding(0)
        };
        lower.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 52F));
        lower.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 48F));
        var quickPanel = CreateWhitePanel("Quick actions", "اقدام‌های سریع");
        var quickStack = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false,
            Padding = new Padding(12), BackColor = Color.White
        };
        ConfigureActionButton(quickMaterialAction);
        ConfigureActionButton(quickPreviewAction);
        ConfigureActionButton(quickDeviceAction);
        quickMaterialAction.Click += (_, _) => SetWizardPage(1);
        quickPreviewAction.Click += (_, _) => SetWizardPage(2);
        quickDeviceAction.Click += (_, _) => SetWizardPage(3);
        quickStack.Controls.Add(quickMaterialAction);
        quickStack.Controls.Add(quickPreviewAction);
        quickStack.Controls.Add(quickDeviceAction);
        void ResizeQuickActions()
        {
            var actionWidth = Math.Max(220, quickStack.ClientSize.Width - quickStack.Padding.Horizontal - 4);
            foreach (var button in new[] { quickMaterialAction, quickPreviewAction, quickDeviceAction })
                button.Width = actionWidth;
        }
        quickStack.SizeChanged += (_, _) => ResizeQuickActions();
        ResizeQuickActions();
        quickPanel.Controls.Add(quickStack);
        var releasePanel = CreateWhitePanel("Release information", "اطلاعات نسخه");
        const string releaseTextEn = "HOSACO HC-630 Independent V1.6.6\nWindows 10/11 x64  •  English interface by default\n\nSafety\nExisting printer queues and ports are not modified. Hardware output is enabled only after selecting the device port.";
        const string releaseTextFa = "HOSACO HC-630 Independent V1.6.6\nWindows 10/11 x64  •  زبان پیش‌فرض رابط انگلیسی است\n\nایمنی\nصف‌های چاپگر و پورت‌های موجود تغییر داده نمی‌شوند. خروجی سخت‌افزاری فقط پس از انتخاب پورت دستگاه فعال می‌شود.";
        var releaseText = new Label
        {
            Dock = DockStyle.Fill, AutoSize = false, Padding = new Padding(14),
            Font = new Font("Segoe UI", 9F), ForeColor = Color.FromArgb(63, 81, 102),
            Text = releaseTextEn
        };
        RegisterDashboardTranslation(releaseText, releaseTextEn, releaseTextFa);
        releasePanel.Controls.Add(releaseText);
        lower.Controls.Add(quickPanel, 0, 0);
        lower.Controls.Add(releasePanel, 1, 0);
        overviewContent.Controls.Add(lower);
        overviewContent.Controls.Add(cards);
        overviewContent.Controls.Add(overviewQueueStatus);

        // MATERIAL & SIZE
        pageSetupGroup.Dock = DockStyle.Fill;
        pageSetupGroup.Margin = new Padding(0);
        pageSetupGroup.Font = new Font("Segoe UI", 9.5F, FontStyle.Bold);
        if (pageSetupGroup.Controls.Count > 0 && pageSetupGroup.Controls[0] is FlowLayoutPanel materialControls)
        {
            materialControls.Dock = DockStyle.Fill;
            materialControls.AutoScroll = true;
            materialControls.Padding = new Padding(14);
            materialProfile.Width = 240;
            materialWidth.Width = 150;
            materialLength.Width = 150;
            foreach (var row in materialControls.Controls.OfType<FlowLayoutPanel>())
            {
                row.Width = 900;
                row.WrapContents = true;
                row.AutoSize = true;
                row.AutoSizeMode = AutoSizeMode.GrowAndShrink;
            }

            // Put the two print axes in a dedicated, side-by-side card. This is
            // the Control Center's reusable default profile; per-job media is
            // committed in the native HOSACO Paper/Quality dialog.
            var widthRow = materialControls.Controls.OfType<FlowLayoutPanel>()
                .FirstOrDefault(row => row.Controls.Contains(materialWidth));
            var lengthRow = materialControls.Controls.OfType<FlowLayoutPanel>()
                .FirstOrDefault(row => row.Controls.Contains(materialLength));
            if (widthRow != null && lengthRow != null)
            {
                var widthIndex = materialControls.Controls.IndexOf(widthRow);
                var lengthIndex = materialControls.Controls.IndexOf(lengthRow);
                var insertIndex = Math.Min(widthIndex, lengthIndex);
                materialControls.Controls.Remove(widthRow);
                materialControls.Controls.Remove(lengthRow);

                foreach (var row in new[] { widthRow, lengthRow })
                {
                    row.Dock = DockStyle.Fill;
                    row.AutoSize = false;
                    row.AutoSizeMode = AutoSizeMode.GrowAndShrink;
                    row.WrapContents = false;
                    row.Margin = new Padding(4);
                    row.Padding = new Padding(6, 4, 6, 4);
                    row.BackColor = Color.White;
                    foreach (Control child in row.Controls)
                    {
                        if (child is Label label)
                        {
                            label.AutoSize = false;
                            label.Width = 142;
                            label.Height = 42;
                            label.TextAlign = ContentAlignment.MiddleLeft;
                            label.ForeColor = Color.FromArgb(43, 67, 93);
                            label.Font = new Font("Segoe UI", 9F, FontStyle.Bold);
                        }
                        else if (child is NumericUpDown numeric)
                        {
                            numeric.Width = 138;
                            numeric.Height = 32;
                            numeric.Font = new Font("Segoe UI", 11F, FontStyle.Bold);
                            numeric.BackColor = Color.FromArgb(247, 250, 254);
                        }
                    }
                }

                var dimensionsGrid = new TableLayoutPanel
                {
                    Name = "mediaDimensionsGrid",
                    Dock = DockStyle.Fill,
                    ColumnCount = 2,
                    RowCount = 1,
                    Padding = new Padding(2, 6, 2, 2),
                    BackColor = Color.White,
                    Margin = new Padding(0)
                };
                dimensionsGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50F));
                dimensionsGrid.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 50F));
                dimensionsGrid.RowStyles.Add(new RowStyle(SizeType.Percent, 100F));
                dimensionsGrid.Controls.Add(widthRow, 0, 0);
                dimensionsGrid.Controls.Add(lengthRow, 1, 0);

                var dimensionsHeading = new Label
                {
                    Name = "mediaDimensionsHeading",
                    Text = "CUSTOM MEDIA DIMENSIONS · X / Y",
                    Dock = DockStyle.Top,
                    Height = 26,
                    Padding = new Padding(4, 4, 4, 0),
                    ForeColor = Color.FromArgb(24, 53, 82),
                    Font = new Font("Segoe UI", 9F, FontStyle.Bold),
                    BackColor = Color.White
                };
                RegisterDashboardTranslation(dimensionsHeading,
                    "CUSTOM MEDIA DIMENSIONS · X / Y",
                    "ابعاد سفارشی رسانه · محور X / Y");

                var dimensionsCard = new Panel
                {
                    Name = "mediaDimensionsCard",
                    Width = Math.Max(430, materialControls.ClientSize.Width - 24),
                    Height = 116,
                    MinimumSize = new Size(430, 116),
                    Margin = new Padding(6, 8, 6, 8),
                    Padding = new Padding(10),
                    BackColor = Color.White,
                    BorderStyle = BorderStyle.FixedSingle
                };
                dimensionsCard.Controls.Add(dimensionsGrid);
                dimensionsCard.Controls.Add(dimensionsHeading);
                materialControls.Controls.Add(dimensionsCard);
                materialControls.Controls.SetChildIndex(dimensionsCard,
                    Math.Clamp(insertIndex, 0, materialControls.Controls.Count - 1));
            }

            // The input rows can scroll, but the three primary actions stay docked
            // to the bottom of the group so short windows never clip the controls.
            var actionsFooter = materialControls.Controls
                .OfType<FlowLayoutPanel>()
                .FirstOrDefault(row => row.Name == "mediaActionsRow");
            if (actionsFooter != null)
            {
                materialControls.Controls.Remove(actionsFooter);
                actionsFooter.Dock = DockStyle.Bottom;
                actionsFooter.AutoSize = true;
                actionsFooter.AutoSizeMode = AutoSizeMode.GrowAndShrink;
                actionsFooter.Margin = new Padding(6, 3, 6, 4);
                actionsFooter.Padding = new Padding(4, 2, 4, 2);
                pageSetupGroup.Controls.Add(actionsFooter);
                pageSetupGroup.Controls.SetChildIndex(materialControls, 0);
                pageSetupGroup.Controls.SetChildIndex(actionsFooter, 1);
            }
        }
        materialContent.Controls.Add(pageSetupGroup);

        // PRINT PREVIEW — a layout reference, never a fake capture of a FreeHand document.
        var previewLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1,
            BackColor = previewContent.BackColor, Padding = new Padding(0, 3, 0, 0)
        };
        previewLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 64F));
        previewLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 36F));
        var artworkPanel = CreateWhitePanel("Artwork preview • layout reference", "پیش‌نمایش طرح • مرجع جای‌گذاری");
        previewSurface.Dock = DockStyle.Fill;
        previewSurface.BackColor = Color.FromArgb(234, 240, 248);
        previewSurface.Margin = new Padding(14);
        previewSurface.Paint -= PreviewSurfacePaint;
        previewSurface.Paint += PreviewSurfacePaint;
        previewCaption.Dock = DockStyle.Bottom;
        previewCaption.Height = 42;
        previewCaption.Padding = new Padding(12, 8, 12, 4);
        previewCaption.Text = "Schematic sample only — the actual artwork remains in FreeHand.";
        previewCaption.ForeColor = Color.FromArgb(106, 123, 145);
        previewCaption.Font = new Font("Segoe UI", 8.5F);
        RegisterDashboardTranslation(previewCaption,
            "Schematic sample only — the actual artwork remains in FreeHand.",
            "این فقط نمونه‌ای شماتیک است؛ طرح واقعی در FreeHand باقی می‌ماند.");
        artworkPanel.Controls.Add(previewSurface);
        artworkPanel.Controls.Add(previewCaption);

        var jobPanel = CreateWhitePanel("Job settings", "تنظیمات کار");
        var jobStack = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false,
            Padding = new Padding(18), BackColor = Color.White, AutoScroll = true
        };
        Label AddJobValue(string labelEn, string labelFa, Label value)
        {
            var header = new Label
            {
                Text = labelEn, AutoSize = true, ForeColor = Color.FromArgb(112, 128, 148),
                Font = new Font("Segoe UI", 8F, FontStyle.Bold), Margin = new Padding(0, 8, 0, 2)
            };
            RegisterDashboardTranslation(header, labelEn, labelFa);
            value.AutoSize = true;
            value.Font = new Font("Segoe UI", 11F, FontStyle.Bold);
            value.ForeColor = Color.FromArgb(28, 48, 72);
            value.Margin = new Padding(0, 0, 0, 8);
            jobStack.Controls.Add(header);
            jobStack.Controls.Add(value);
            return value;
        }
        AddJobValue("MEDIA SIZE", "اندازهٔ رسانه", previewSizeValue);
        AddJobValue("ORIENTATION", "جهت", previewOrientationValue);
        AddJobValue("MIRROR OUTPUT", "خروجی آینه‌ای", previewMirrorValue);
        AddJobValue("PAGE BOUNDS", "محدودهٔ صفحه", previewBoundsValue);
        previewBoundsValue.MaximumSize = new Size(300, 0);
        loadPlotPreview.AutoSize = false;
        loadPlotPreview.Height = 36;
        loadPlotPreview.Width = 300;
        loadPlotPreview.FlatStyle = FlatStyle.Flat;
        loadPlotPreview.FlatAppearance.BorderColor = Color.FromArgb(220, 228, 238);
        loadPlotPreview.BackColor = Color.FromArgb(238, 245, 253);
        loadPlotPreview.ForeColor = Color.FromArgb(31, 54, 80);
        loadPlotPreview.Font = new Font("Segoe UI", 8.5F, FontStyle.Bold);
        loadPlotPreview.Click += (_, _) => LoadPlotPreviewFile();
        jobStack.Controls.Add(loadPlotPreview);
        plotPreviewStatus.AutoSize = true;
        plotPreviewStatus.MaximumSize = new Size(300, 0);
        plotPreviewStatus.ForeColor = Color.FromArgb(92, 105, 121);
        plotPreviewStatus.Font = new Font("Segoe UI", 8F);
        jobStack.Controls.Add(plotPreviewStatus);

        ConfigurePreviewCaptureButton(createSafeCaptureQueue);
        ConfigurePreviewCaptureButton(refreshCapturedPreview);
        ConfigurePreviewCaptureButton(cleanupCaptureQueue);
        createSafeCaptureQueue.Click += async (_, _) => await CreateSafeCaptureQueueAsync();
        refreshCapturedPreview.Click += async (_, _) => await RefreshCapturedPreviewAsync();
        cleanupCaptureQueue.Click += async (_, _) => await CleanupSafeCaptureQueueAsync();
        jobStack.Controls.Add(createSafeCaptureQueue);
        jobStack.Controls.Add(refreshCapturedPreview);
        jobStack.Controls.Add(cleanupCaptureQueue);
        captureQueueStatus.AutoSize = true;
        captureQueueStatus.MaximumSize = new Size(300, 0);
        captureQueueStatus.ForeColor = Color.FromArgb(92, 105, 121);
        captureQueueStatus.Font = new Font("Segoe UI", 8F);
        jobStack.Controls.Add(captureQueueStatus);
        if (IsClipTestBuild)
        {
            createSafeCaptureQueue.Enabled = false;
            refreshCapturedPreview.Enabled = false;
            cleanupCaptureQueue.Enabled = false;
        }
        foreach (var action in new[] { previewPreferencesAction, previewGuideAction })
        {
            action.AutoSize = false;
            action.Height = 36;
            action.FlatStyle = FlatStyle.Flat;
            action.FlatAppearance.BorderColor = Color.FromArgb(220, 228, 238);
            action.BackColor = Color.FromArgb(248, 250, 253);
            action.ForeColor = Color.FromArgb(31, 54, 80);
            action.Font = new Font("Segoe UI", 8.5F, FontStyle.Bold);
        }
        previewPreferencesAction.Text = "Open Printer Preferences";
        previewPreferencesAction.Click += (_, _) => OpenPrintingPreferences();
        previewGuideAction.Text = "FreeHand Preview Guide";
        previewGuideAction.Click += (_, _) => ShowFreeHandPreviewGuide();
        void ResizeJobActions()
        {
            var actionWidth = Math.Max(170, jobStack.ClientSize.Width - jobStack.Padding.Horizontal - 4);
            previewPreferencesAction.Width = actionWidth;
            previewGuideAction.Width = actionWidth;
            createSafeCaptureQueue.Width = actionWidth;
            refreshCapturedPreview.Width = actionWidth;
            cleanupCaptureQueue.Width = actionWidth;
        }
        jobStack.SizeChanged += (_, _) => ResizeJobActions();
        ResizeJobActions();
        jobStack.Controls.Add(previewPreferencesAction);
        jobStack.Controls.Add(previewGuideAction);
        jobPanel.Controls.Add(jobStack);
        previewLayout.Controls.Add(artworkPanel, 0, 0);
        previewLayout.Controls.Add(jobPanel, 1, 0);
        previewContent.Controls.Add(previewLayout);

        // DEVICE & PORT
        packageGroup.Dock = DockStyle.Fill;
        connectionGroup.Dock = DockStyle.Fill;
        packageGroup.Margin = new Padding(0, 0, 8, 0);
        connectionGroup.Margin = new Padding(0, 0, 8, 0);
        var deviceLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1,
            BackColor = deviceContent.BackColor, Padding = new Padding(0, 4, 0, 0)
        };
        deviceLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 49F));
        deviceLayout.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 51F));
        deviceLayout.Controls.Add(connectionGroup, 0, 0);
        deviceLayout.Controls.Add(packageGroup, 1, 0);
        deviceContent.Controls.Add(deviceLayout);

        // ABOUT
        aboutInfo.AutoSize = false;
        aboutInfo.Dock = DockStyle.Top;
        aboutInfo.Height = 310;
        aboutInfo.Padding = new Padding(24);
        aboutInfo.BackColor = Color.White;
        aboutInfo.Font = new Font("Segoe UI", 10F);
        aboutInfo.ForeColor = Color.FromArgb(47, 66, 88);
        aboutInfo.Text =
            "HOSACO HC-630 Independent Printer Control Center\n\n" +
            "Windows x64 • V3 XPSDrv print queue\n" +
            "English is the default interface language. Persian is available from the language switch.\n\n" +
            "Developer: Ehsan Ahangar\n" +
            "Website: https://ashkghalam.ir\n\n" +
            "The Control Center saves optional workflow defaults. Per-document custom dimensions are entered in HOSACO Paper/Quality in Windows Printer Properties; no Windows paper form is required. " +
            "FreeHand remains responsible for previewing and positioning the actual artwork before printing.";
        aboutContent.Controls.Add(aboutInfo);

        // INSTALLATION PROGRESS
        progressHeading.Text = "Installation progress";
        progressHeading.AutoSize = true;
        progressHeading.Font = new Font("Segoe UI", 11F, FontStyle.Bold);
        progressHeading.ForeColor = Color.FromArgb(32, 54, 80);
        doneProperties.Visible = false;
        status.AutoSize = false;
        status.Dock = DockStyle.Top;
        status.Height = 54;
        status.Padding = new Padding(14);
        status.TextAlign = ContentAlignment.MiddleLeft;
        status.Font = new Font("Segoe UI", 10F, FontStyle.Bold);
        status.ForeColor = Color.FromArgb(31, 65, 98);
        status.BackColor = Color.FromArgb(228, 239, 249);
        installProgress.Dock = DockStyle.Top;
        installProgress.Height = 14;
        installProgress.Style = ProgressBarStyle.Blocks;
        installProgress.Margin = new Padding(6, 12, 6, 14);
        logGroup.Dock = DockStyle.Fill;
        logGroup.Margin = new Padding(0, 8, 0, 8);
        logPanel.Dock = DockStyle.Fill;
        completionInfo.AutoSize = false;
        completionInfo.Dock = DockStyle.Top;
        completionInfo.Height = 64;
        completionInfo.Font = new Font("Segoe UI", 11F, FontStyle.Bold);
        completionInfo.ForeColor = Color.FromArgb(32, 112, 78);
        doneProperties.AutoSize = true;
        doneProperties.Click += (_, _) => OpenPrinterProperties();
        var progressLayout = new TableLayoutPanel
        {
            Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 4, BackColor = progressContent.BackColor,
            Padding = new Padding(0)
        };
        progressLayout.RowStyles.Add(new RowStyle(SizeType.Absolute, 56));
        progressLayout.RowStyles.Add(new RowStyle(SizeType.Absolute, 34));
        progressLayout.RowStyles.Add(new RowStyle(SizeType.Absolute, 66));
        progressLayout.RowStyles.Add(new RowStyle(SizeType.Percent, 100F));
        progressLayout.Controls.Add(status, 0, 0);
        progressLayout.Controls.Add(installProgress, 0, 1);
        progressLayout.Controls.Add(completionInfo, 0, 2);
        progressLayout.Controls.Add(logGroup, 0, 3);
        progressContent.Controls.Add(progressLayout);
        var progressFooter = new Panel { Dock = DockStyle.Bottom, Height = 42, BackColor = progressContent.BackColor };
        progressFooter.Controls.Add(doneProperties);
        doneProperties.Location = new Point(4, 4);
        progressContent.Controls.Add(progressFooter);

        attribution.AutoSize = true;
        attribution.Margin = new Padding(20, 6, 20, 6);
        attribution.ForeColor = Color.FromArgb(92, 111, 133);
        dashboardWorkspace.Controls.Add(wizardTabs);
        root.Controls.Add(header);
        root.Controls.Add(dashboardBody);
        root.Controls.Add(attribution);

        wizardStepInfo.Visible = false;
        wizardProgress.Visible = false;
        wizardNavigation.Visible = false;
        wizardNavigation.Controls.Clear();
        root.SizeChanged += (_, _) => ResizeWizardLayout(root, header, logGroup, logPanel);
        root.ResumeLayout(true);
        ResizeWizardLayout(root, header, logGroup, logPanel);
        SetWizardPage(0);
        UpdateDashboardSummaries();
    }

    private static void ConfigureNavigationButton(Button button)
    {
        button.Width = 202;
        button.Height = 42;
        button.Margin = new Padding(0, 3, 0, 3);
        button.Padding = new Padding(12, 0, 8, 0);
        button.TextAlign = ContentAlignment.MiddleLeft;
        button.FlatStyle = FlatStyle.Flat;
        button.FlatAppearance.BorderSize = 0;
        button.BackColor = Color.FromArgb(20, 39, 62);
        button.ForeColor = Color.FromArgb(202, 214, 229);
        button.Font = new Font("Segoe UI", 9F);
        button.Cursor = Cursors.Hand;
    }

    private static void ConfigureActionButton(Button button)
    {
        button.Width = 370;
        button.Height = 54;
        button.Margin = new Padding(0, 4, 0, 5);
        button.TextAlign = ContentAlignment.MiddleLeft;
        button.Padding = new Padding(14, 0, 10, 0);
        button.FlatStyle = FlatStyle.Flat;
        button.FlatAppearance.BorderColor = Color.FromArgb(224, 231, 240);
        button.BackColor = Color.FromArgb(248, 250, 253);
        button.ForeColor = Color.FromArgb(31, 54, 80);
        button.Font = new Font("Segoe UI", 9.5F, FontStyle.Bold);
        button.Cursor = Cursors.Hand;
    }

    private void RegisterDashboardTranslation(Label control, string english, string persian)
    {
        dashboardTranslations.Add((control, english, persian));
        control.Text = fa ? persian : english;
    }

    private Panel CreateWhitePanel(string englishTitle, string persianTitle)
    {
        var panel = new Panel
        {
            Dock = DockStyle.Fill, BackColor = Color.White,
            BorderStyle = BorderStyle.FixedSingle, Margin = new Padding(0, 0, 10, 0),
            Padding = new Padding(12)
        };
        var heading = new Label
        {
            Text = englishTitle, Dock = DockStyle.Top, Height = 32,
            ForeColor = Color.FromArgb(30, 50, 74), Font = new Font("Segoe UI", 10F, FontStyle.Bold),
            Padding = new Padding(2, 2, 0, 0)
        };
        RegisterDashboardTranslation(heading, englishTitle, persianTitle);
        panel.Controls.Add(heading);
        return panel;
    }

    private sealed record SafeCaptureSession(
        string SessionFile, string OutputDirectory, string QueueName, string OutputFile, string PortName);

    private static bool IsPathInsideDirectory(string candidatePath, string directoryPath)
    {
        var fullCandidate = Path.GetFullPath(candidatePath);
        var fullDirectory = Path.GetFullPath(directoryPath)
            .TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
        return fullCandidate.StartsWith(fullDirectory, StringComparison.OrdinalIgnoreCase);
    }

    private static string ReadSessionString(JsonElement root, string propertyName)
    {
        return root.TryGetProperty(propertyName, out var value) && value.ValueKind == JsonValueKind.String
            ? value.GetString() ?? ""
            : "";
    }

    private static SafeCaptureSession ReadSafeCaptureSession(string sessionFile)
    {
        var fullSessionFile = Path.GetFullPath(sessionFile);
        if (!IsPathInsideDirectory(fullSessionFile, CaptureWorkspaceRoot))
            throw new InvalidDataException("The capture session file is outside the HOSACO PreviewCaptures folder.");

        using var json = JsonDocument.Parse(File.ReadAllText(fullSessionFile));
        var root = json.RootElement;
        var application = ReadSessionString(root, "ApplicationName");
        var queueName = ReadSessionString(root, "CaptureQueueName");
        var sourceQueue = ReadSessionString(root, "SourceQueueName");
        var driverName = ReadSessionString(root, "DriverName");
        var printProcessor = ReadSessionString(root, "PrintProcessor");
        var datatype = ReadSessionString(root, "Datatype");
        var outputFile = ReadSessionString(root, "OutputFile");
        var portName = ReadSessionString(root, "PortName");
        var keepJobs = root.TryGetProperty("KeepPrintedJobs", out var keepValue) &&
                       keepValue.ValueKind == JsonValueKind.True;

        if (!string.Equals(application, "FreeHand", StringComparison.OrdinalIgnoreCase) ||
            !string.Equals(sourceQueue, PrinterName, StringComparison.Ordinal) ||
            !string.Equals(driverName, DriverName, StringComparison.Ordinal) ||
            !string.Equals(printProcessor, "WinPrint", StringComparison.OrdinalIgnoreCase) ||
            !string.Equals(datatype, "NT EMF 1.008", StringComparison.OrdinalIgnoreCase) ||
            !keepJobs || string.IsNullOrWhiteSpace(queueName) ||
            string.IsNullOrWhiteSpace(outputFile) || string.IsNullOrWhiteSpace(portName))
        {
            throw new InvalidDataException("The saved capture session is not a valid HOSACO FreeHand / WinPrint / NT EMF session.");
        }

        var fullOutput = Path.GetFullPath(outputFile);
        var fullPort = Path.GetFullPath(portName);
        var outputDirectory = Path.GetDirectoryName(fullSessionFile)
            ?? throw new InvalidDataException("Capture session has no parent directory.");
        if (!string.Equals(fullOutput, fullPort, StringComparison.OrdinalIgnoreCase) ||
            !IsPathInsideDirectory(fullOutput, outputDirectory) ||
            !string.Equals(Path.GetExtension(fullOutput), ".prn", StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidDataException("The saved capture session output is not a local .PRN file inside its session folder.");
        }

        return new SafeCaptureSession(fullSessionFile, outputDirectory, queueName, fullOutput, fullPort);
    }

    private void ConfigurePreviewCaptureButton(Button button)
    {
        button.AutoSize = false;
        button.Height = 36;
        button.Width = 300;
        button.FlatStyle = FlatStyle.Flat;
        button.FlatAppearance.BorderColor = Color.FromArgb(220, 228, 238);
        button.BackColor = Color.FromArgb(238, 245, 253);
        button.ForeColor = Color.FromArgb(31, 54, 80);
        button.Font = new Font("Segoe UI", 8.5F, FontStyle.Bold);
        button.TextAlign = ContentAlignment.MiddleCenter;
        button.Enabled = !IsClipTestBuild;
    }

    private void SetCaptureStatus(string english, string persian)
    {
        captureStatusEnglish = english;
        captureStatusPersian = persian;
        captureQueueStatus.Text = fa ? persian : english;
    }

    private void UpdateCaptureButtons()
    {
        var hasSession = !string.IsNullOrWhiteSpace(captureSessionFile) && File.Exists(captureSessionFile);
        createSafeCaptureQueue.Enabled = !IsClipTestBuild && !captureOperationRunning && !hasSession;
        refreshCapturedPreview.Enabled = !IsClipTestBuild && !captureOperationRunning && hasSession;
        cleanupCaptureQueue.Enabled = !IsClipTestBuild && !captureOperationRunning && hasSession;
    }

    private string FindCaptureToolScript()
    {
        var candidates = new[]
        {
            Path.Combine(AppContext.BaseDirectory, "Capture-Tools", "New-FreeHandCaptureQueue.ps1"),
            Path.Combine(AppContext.BaseDirectory, "New-FreeHandCaptureQueue.ps1"),
            Path.Combine(PackageRoot, "Capture-Tools", "New-FreeHandCaptureQueue.ps1"),
            Path.Combine(Path.GetDirectoryName(Environment.ProcessPath ?? AppContext.BaseDirectory) ?? AppContext.BaseDirectory,
                "Capture-Tools", "New-FreeHandCaptureQueue.ps1")
        };
        return candidates.FirstOrDefault(candidate => File.Exists(candidate)) ?? "";
    }

    private async Task<int> RunCaptureToolAsync(string scriptPath, params string[] arguments)
    {
        var startInfo = new ProcessStartInfo
        {
            FileName = "powershell.exe",
            UseShellExecute = true,
            Verb = "runas",
            WindowStyle = ProcessWindowStyle.Normal,
            WorkingDirectory = AppContext.BaseDirectory
        };
        startInfo.ArgumentList.Add("-NoProfile");
        startInfo.ArgumentList.Add("-ExecutionPolicy");
        startInfo.ArgumentList.Add("Bypass");
        startInfo.ArgumentList.Add("-File");
        startInfo.ArgumentList.Add(scriptPath);
        foreach (var argument in arguments)
            startInfo.ArgumentList.Add(argument);

        using var process = Process.Start(startInfo)
            ?? throw new InvalidOperationException("Windows PowerShell could not be started.");
        await process.WaitForExitAsync();
        return process.ExitCode;
    }

    private void RestoreCaptureSessionState()
    {
        try
        {
            if (!File.Exists(CaptureSessionIndexPath))
            {
                SetCaptureStatus(
                    "No safe capture queue is active.",
                    "صف امن ضبط خروجی فعال نیست.");
                UpdateCaptureButtons();
                return;
            }

            var sessionPath = File.ReadAllText(CaptureSessionIndexPath).Trim();
            var session = ReadSafeCaptureSession(sessionPath);
            captureSessionFile = session.SessionFile;
            captureOutputDirectory = session.OutputDirectory;
            captureQueueName = session.QueueName;
            captureOutputFile = session.OutputFile;
            SetCaptureStatus(
                "Saved capture queue: " + captureQueueName + ". Submit a FreeHand job there, then refresh the captured preview.",
                "صف ضبط ذخیره‌شده: " + captureQueueName + ". از FreeHand به همین صف چاپ کنید و سپس پیش‌نمایش را تازه کنید.");
        }
        catch (Exception ex)
        {
            SetCaptureStatus(
                "A previous capture session could not be restored: " + ex.Message,
                "بازیابی صف ضبط قبلی ممکن نشد: " + ex.Message);
        }
        UpdateCaptureButtons();
    }

    private async Task CreateSafeCaptureQueueAsync()
    {
        if (captureOperationRunning || IsClipTestBuild) return;
        if (!string.IsNullOrWhiteSpace(captureSessionFile) && File.Exists(captureSessionFile))
        {
            SetCaptureStatus(
                "A capture queue already exists. Refresh its job or remove it before creating another.",
                "یک صف ضبط از قبل وجود دارد؛ ابتدا پیش‌نمایش را تازه کنید یا صف قبلی را حذف کنید.");
            return;
        }

        var script = FindCaptureToolScript();
        if (string.IsNullOrWhiteSpace(script))
        {
            SetCaptureStatus(
                "Capture-Tools/New-FreeHandCaptureQueue.ps1 is missing from this Control Center package.",
                "فایل Capture-Tools/New-FreeHandCaptureQueue.ps1 در بستهٔ Control Center پیدا نشد.");
            return;
        }

        captureOperationRunning = true;
        UpdateCaptureButtons();
        SetCaptureStatus(
            "Requesting Windows administrator permission to create a file-only capture queue...",
            "برای ساخت صف ضبطِ فایل‌محور، مجوز مدیر Windows درخواست می‌شود...");
        try
        {
            Directory.CreateDirectory(CaptureWorkspaceRoot);
            var sessionFolder = Path.Combine(
                CaptureWorkspaceRoot,
                "FreeHand-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) +
                "-" + Guid.NewGuid().ToString("N")[..6]);
            Directory.CreateDirectory(sessionFolder);

            var exitCode = await RunCaptureToolAsync(
                script,
                "-Action", "Setup",
                "-SourceQueueName", PrinterName,
                "-OutputDirectory", sessionFolder,
                "-ApplicationName", "FreeHand");
            var sessionFile = Path.Combine(sessionFolder, "FreeHand-Capture-Session.json");
            if (exitCode != 0 || !File.Exists(sessionFile))
            {
                throw new InvalidOperationException(
                    "The capture queue setup did not finish successfully. Exit code: " + exitCode +
                    ". Check the PowerShell diagnostics window and Windows PrintService log.");
            }

            var session = ReadSafeCaptureSession(sessionFile);
            captureSessionFile = session.SessionFile;
            captureOutputDirectory = session.OutputDirectory;
            captureQueueName = session.QueueName;
            captureOutputFile = session.OutputFile;

            File.WriteAllText(CaptureSessionIndexPath, captureSessionFile, Encoding.UTF8);
            SetCaptureStatus(
                "Safe queue ready: " + captureQueueName +
                ". In FreeHand choose this queue, set the job's X/Y size, print once, then refresh here. No COM port is used.",
                "صف امن آماده است: " + captureQueueName +
                ". در FreeHand همین صف را انتخاب کنید، اندازهٔ X/Y همان Job را تنظیم و یک‌بار چاپ کنید؛ سپس اینجا پیش‌نمایش را تازه کنید. هیچ COMی استفاده نمی‌شود.");
        }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            SetCaptureStatus(
                "Windows administrator permission was cancelled; no capture queue was created.",
                "درخواست مجوز مدیر لغو شد؛ صف ضبطی ساخته نشد.");
        }
        catch (Exception ex)
        {
            SetCaptureStatus(
                "Safe capture queue setup failed: " + ex.Message,
                "ساخت صف امن ناموفق بود: " + ex.Message);
            MessageBox.Show(this, ex.Message,
                fa ? "صف ضبط امن FreeHand" : "Safe FreeHand capture queue",
                MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
        finally
        {
            captureOperationRunning = false;
            UpdateCaptureButtons();
        }
    }

    private async Task RefreshCapturedPreviewAsync()
    {
        if (captureOperationRunning || string.IsNullOrWhiteSpace(captureSessionFile)) return;
        var script = FindCaptureToolScript();
        if (string.IsNullOrWhiteSpace(script))
        {
            SetCaptureStatus(
                "Capture helper script is missing; the saved PDL file remains in " + captureOutputDirectory,
                "اسکریپت ضبط پیدا نشد؛ فایل PDL ذخیره‌شده در این مسیر باقی است: " + captureOutputDirectory);
            return;
        }

        captureOperationRunning = true;
        UpdateCaptureButtons();
        SetCaptureStatus(
            "Checking the real Windows spool job and copying its raw SPL/SHD diagnostics...",
            "در حال بررسی Job واقعی Windows و کپی شواهد خام SPL/SHD...");
        try
        {
            var exitCode = await RunCaptureToolAsync(
                script, "-Action", "Check", "-SessionFile", captureSessionFile);
            if (exitCode != 0)
                throw new InvalidOperationException("Capture Check returned exit code " + exitCode + ".");
            if (!File.Exists(captureOutputFile) || new FileInfo(captureOutputFile).Length == 0)
            {
                SetCaptureStatus(
                    "No rendered PRN exists yet. Submit one FreeHand job to " + captureQueueName +
                    " and refresh again. Raw spool diagnostics are kept in " + captureOutputDirectory,
                    "هنوز فایل PRN تولید نشده است. یک Job از FreeHand به " + captureQueueName +
                    " بفرستید و دوباره تازه‌سازی کنید. شواهد خام در این مسیر ذخیره شده: " + captureOutputDirectory);
                return;
            }

            var loaded = LoadPlotPreviewFilePath(captureOutputFile, isCapture: true, showErrorDialog: true);
            if (!loaded) return;
            if (plotPreviewJobMetadata != null)
            {
                SetCaptureStatus(
                    "Actual driver output loaded. Preview uses this spool job's DEVMODE media size (" +
                    plotPreviewJobMetadata.MediaWidthMm.ToString(CultureInfo.InvariantCulture) + " x " +
                    plotPreviewJobMetadata.MediaLengthMm.ToString(CultureInfo.InvariantCulture) +
                    " mm) and captured offsets X=" + plotPreviewJobMetadata.OffsetXmm +
                    ", Y=" + plotPreviewJobMetadata.OffsetYmm + " mm.",
                    "خروجی واقعی درایور بارگذاری شد. پیش‌نمایش از ابعاد DEVMODE همان Job (" +
                    plotPreviewJobMetadata.MediaWidthMm.ToString(CultureInfo.InvariantCulture) + " × " +
                    plotPreviewJobMetadata.MediaLengthMm.ToString(CultureInfo.InvariantCulture) +
                    " میلی‌متر) و آفست ثبت‌شدهٔ X=" + plotPreviewJobMetadata.OffsetXmm +
                    " و Y=" + plotPreviewJobMetadata.OffsetYmm + " میلی‌متر استفاده می‌کند.");
            }
            else
            {
                SetCaptureStatus(
                    "Actual driver output loaded, but its job DEVMODE sidecar is unavailable. Preview is using the current Control Center X/Y reference.",
                    "خروجی واقعی درایور بارگذاری شد، اما فرادادهٔ DEVMODE همان Job موجود نیست؛ مقیاس پیش‌نمایش از X/Y فعلی Control Center استفاده می‌کند.");
            }
        }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            SetCaptureStatus(
                "Windows administrator permission was cancelled; the capture queue was left unchanged.",
                "درخواست مجوز مدیر لغو شد؛ صف ضبط تغییری نکرد.");
        }
        catch (Exception ex)
        {
            SetCaptureStatus(
                "Could not refresh the captured print job: " + ex.Message,
                "تازه‌سازی Job ضبط‌شده ناموفق بود: " + ex.Message);
        }
        finally
        {
            captureOperationRunning = false;
            UpdateCaptureButtons();
        }
    }

    private async Task CleanupSafeCaptureQueueAsync()
    {
        if (captureOperationRunning || string.IsNullOrWhiteSpace(captureSessionFile)) return;
        if (MessageBox.Show(this,
                fa
                    ? "صف موقت FreeHand و پورت فایل محلی آن حذف شوند؟ فایل PRN و شواهد خام حفظ می‌شوند."
                    : "Remove the temporary FreeHand queue and its Local File Port? The PRN and raw spool evidence will be preserved.",
                fa ? "حذف صف ضبط" : "Remove capture queue",
                MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
            return;

        var script = FindCaptureToolScript();
        if (string.IsNullOrWhiteSpace(script))
        {
            SetCaptureStatus(
                "Capture helper script is missing. Use Capture-Tools manually to remove " + captureQueueName,
                "اسکریپت ضبط موجود نیست؛ برای حذف " + captureQueueName + " از Capture-Tools استفاده کنید.");
            return;
        }

        captureOperationRunning = true;
        UpdateCaptureButtons();
        SetCaptureStatus(
            "Requesting administrator permission to remove the temporary capture queue...",
            "برای حذف صف ضبط موقت، مجوز مدیر Windows درخواست می‌شود...");
        try
        {
            var exitCode = await RunCaptureToolAsync(
                script, "-Action", "Cleanup", "-SessionFile", captureSessionFile);
            if (exitCode != 0)
                throw new InvalidOperationException("Capture Cleanup returned exit code " + exitCode + ".");

            if (File.Exists(CaptureSessionIndexPath))
                File.Delete(CaptureSessionIndexPath);
            captureSessionFile = "";
            captureQueueName = "";
            captureOutputFile = "";
            captureOutputDirectory = "";
            SetCaptureStatus(
                "Temporary capture queue removed. Captured PRN and raw SPL/SHD files were preserved under PreviewCaptures.",
                "صف ضبط موقت حذف شد؛ فایل PRN و شواهد SPL/SHD در PreviewCaptures حفظ شدند.");
        }
        catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223)
        {
            SetCaptureStatus(
                "Windows administrator permission was cancelled; the capture queue was left unchanged.",
                "درخواست مجوز مدیر لغو شد؛ صف ضبط تغییری نکرد.");
        }
        catch (Exception ex)
        {
            SetCaptureStatus(
                "Capture queue cleanup failed: " + ex.Message,
                "حذف صف ضبط ناموفق بود: " + ex.Message);
        }
        finally
        {
            captureOperationRunning = false;
            UpdateCaptureButtons();
        }
    }

    private void LoadPlotPreviewFile()
    {
        using var picker = new OpenFileDialog
        {
            Title = fa ? "انتخاب فایل مسیر چاپ HOSACO" : "Open HOSACO plot-data file",
            Filter = "HOSACO plot data (*.prn;*.plt;*.hpgl;*.hgl;*.txt)|*.prn;*.plt;*.hpgl;*.hgl;*.txt|All files (*.*)|*.*",
            CheckFileExists = true,
            Multiselect = false
        };
        if (picker.ShowDialog(this) != DialogResult.OK) return;
        LoadPlotPreviewFilePath(picker.FileName, isCapture: false, showErrorDialog: true);
    }

    private bool LoadPlotPreviewFilePath(string filePath, bool isCapture, bool showErrorDialog)
    {
        try
        {
            var fullPath = Path.GetFullPath(filePath);
            var info = new FileInfo(fullPath);
            if (info.Length == 0 || info.Length > 64L * 1024 * 1024)
                throw new InvalidDataException("Plot-data file must be between 1 byte and 64 MB.");
            var source = File.ReadAllText(fullPath).TrimStart('\uFEFF');
            var document = DecodePlotPreview(source);
            PlotPreviewJobMetadata? capturedJobMetadata = null;
            string metadataWarning = "";
            if (isCapture)
            {
                try
                {
                    capturedJobMetadata = ReadPlotPreviewJobMetadata(fullPath);
                    if (capturedJobMetadata == null)
                        metadataWarning = fa
                            ? "ابعاد Job از DEVMODE ضبط‌شده در دسترس نبود؛ مقیاس از X/Y فعلی استفاده می‌شود."
                            : "Captured job DEVMODE metadata is missing; preview scale falls back to the current X/Y reference.";
                }
                catch (Exception metadataException)
                {
                    metadataWarning = (fa ? "فرادادهٔ Job نامعتبر است: " : "Invalid captured job metadata: ") +
                        metadataException.Message;
                }
            }
            if (document.Segments.Count == 0)
                throw new InvalidDataException("No supported HOSACO plot segments were found. The file may use a different command set.");

            plotPreviewSegments.Clear();
            plotPreviewSegments.AddRange(document.Segments);
            plotPreviewFileName = Path.GetFileName(fullPath);
            plotPreviewIsCapture = isCapture;
            plotPreviewJobMetadata = capturedJobMetadata;
            var warnings = new List<string>();
            if (!string.IsNullOrWhiteSpace(metadataWarning)) warnings.Add(metadataWarning);
            if (!document.Completed) warnings.Add(fa ? "پایان !PG یافت نشد" : "missing !PG terminator");
            if (document.InvalidCommands > 0) warnings.Add((fa ? "فرمان نامعتبر: " : "invalid commands: ") + document.InvalidCommands);
            if (document.UnsupportedCommands.Count > 0)
                warnings.Add((fa ? "فرمان‌های پشتیبانی‌نشده: " : "unsupported: ") +
                    string.Join(", ", document.UnsupportedCommands.OrderBy(x => x).Take(8)));
            plotPreviewWarning = warnings.Count == 0
                ? (fa ? "پیش‌نمایش کامل فرمان‌های شناخته‌شده." : "All parsed plot commands are supported.")
                : (fa ? "پیش‌نمایش ناقص — " : "Partial preview — ") + string.Join("; ", warnings);
            UpdatePlotPreviewCaption();
            UpdateDashboardSummaries();
            previewSurface.Invalidate();
            SetWizardPage(2);
            SetStatus(fa
                ? $"فایل {plotPreviewFileName} بارگذاری شد؛ {plotPreviewSegments.Count:N0} قطعهٔ مسیر رسم شد."
                : $"Loaded {plotPreviewFileName}; rendered {plotPreviewSegments.Count:N0} plot segments.");
            return true;
        }
        catch (Exception ex)
        {
            if (showErrorDialog)
                MessageBox.Show(this, ex.Message,
                    fa ? "پیش‌نمایش فایل رسم" : "Plot-file preview",
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
            else
                SetStatus(fa ? "نمایش فایل ضبط‌شده ناموفق بود: " + ex.Message : "Captured plot preview failed: " + ex.Message);
            return false;
        }
    }

    private void UpdatePlotPreviewCaption()
    {
        previewCaption.Text = plotPreviewIsCapture && plotPreviewJobMetadata != null
            ? (fa
                ? "خروجی واقعی درایور • اندازهٔ صفحه از DEVMODE همان Job است؛ آفست در مختصات PDL اعمال شده است."
                : "Actual driver-output capture • sheet size comes from this job's DEVMODE; offsets are already applied in PDL coordinates.")
            : plotPreviewIsCapture
                ? (fa
                    ? "خروجی واقعی درایور • اندازهٔ Job خوانده نشد؛ مقیاس از X/Y فعلی Control Center است."
                    : "Actual driver-output capture • job media metadata unavailable; using the current Control Center X/Y reference.")
                : plotPreviewSegments.Count > 0
                ? (fa
                    ? "پیش‌نمایش فایل واقعی PLT/HPGL/PRN • سند ارسال‌نشدهٔ CAD را نشان نمی‌دهد."
                    : "Actual PLT/HPGL/PRN file preview • not a live view of an unsent CAD document.")
                : (fa
                    ? "نمونهٔ شماتیک فقط برای مرجع صفحه است؛ طرح واقعی هنوز در FreeHand قرار دارد."
                    : "Schematic sheet reference only — the actual artwork remains in FreeHand.");
    }

    private static PlotPreviewJobMetadata? ReadPlotPreviewJobMetadata(string plotFilePath)
    {
        var metadataPath = Path.GetFullPath(plotFilePath) + ".preview-metadata.json";
        if (!File.Exists(metadataPath)) return null;
        var info = new FileInfo(metadataPath);
        if (info.Length <= 0 || info.Length > 64 * 1024)
            throw new InvalidDataException("Captured job metadata must be between 1 byte and 64 KB.");

        using var metadataDocument = JsonDocument.Parse(File.ReadAllText(metadataPath));
        var root = metadataDocument.RootElement;
        if (root.ValueKind != JsonValueKind.Object ||
            !root.TryGetProperty("MediaWidthMm", out var widthValue) || !widthValue.TryGetDecimal(out var width) ||
            !root.TryGetProperty("MediaLengthMm", out var lengthValue) || !lengthValue.TryGetDecimal(out var length))
            throw new InvalidDataException("Captured job metadata does not contain numeric media width and length.");

        if (width < MinimumMediaMm || width > MaximumMediaWidthMm ||
            length < MinimumMediaMm || length > MaximumMediaLengthMm)
            throw new InvalidDataException("Captured job media dimensions are outside the HC-630 supported range.");

        int ReadInt(string propertyName)
        {
            return root.TryGetProperty(propertyName, out var value) && value.TryGetInt32(out var parsed)
                ? parsed : 0;
        }
        bool ReadBool(string propertyName)
        {
            return root.TryGetProperty(propertyName, out var value) &&
                (value.ValueKind == JsonValueKind.True ||
                 (value.ValueKind == JsonValueKind.String && bool.TryParse(value.GetString(), out var parsed) && parsed));
        }
        string mediaSource = root.TryGetProperty("MediaSource", out var sourceValue) &&
            sourceValue.ValueKind == JsonValueKind.String
            ? sourceValue.GetString() ?? "unknown" : "unknown";

        return new PlotPreviewJobMetadata(
            width, length,
            ReadInt("OffsetXmm"), ReadInt("OffsetYmm"),
            ReadInt("RotationDegrees"), ReadBool("OffsetsAvailable"),
            ReadBool("MirrorWidth"), mediaSource);
    }

    private static bool VerifyPlotPreviewDecoder()
    {
        const double tolerance = 0.0001;
        const string validSample = "IN;PA;PU0,0;PD400,0,4000,4000;PR;PU40,40;!PG;";
        var parsed = DecodePlotPreview(validSample);
        if (!parsed.Completed || parsed.InvalidCommands != 0 ||
            parsed.UnsupportedCommands.Count != 0 || parsed.Segments.Count != 4)
            return false;

        var firstDraw = parsed.Segments[1];
        var secondDraw = parsed.Segments[2];
        var finalTravel = parsed.Segments[3];
        if (!firstDraw.PenDown || !secondDraw.PenDown || finalTravel.PenDown ||
            Math.Abs(firstDraw.X2 - 10.0) >= tolerance ||
            Math.Abs(secondDraw.X2 - 100.0) >= tolerance ||
            Math.Abs(secondDraw.Y2 - 100.0) >= tolerance ||
            Math.Abs(finalTravel.X2 - 101.0) >= tolerance ||
            Math.Abs(finalTravel.Y2 - 101.0) >= tolerance)
            return false;

        // These compact captures are copied from the Windows Run #851
        // Local File Port artifacts. Keep the file preview decoder aligned
        // with the exact GDI/EMF offset, WPF/XPS offset and filled Clip PDL.
        const string gdiOffsetPdl = ";PR;PU;PU1216,1296;PD1016,0;PU;!PG;";
        const string xpsOffsetPdl = ";PR;PU;PU200,280;PD800,0;PU;!PG;";
        const string filledClipPdl = ";PR;PU;PU1200,2000;PD1600,0;PU;!PG;";

        var gdiOffset = DecodePlotPreview(gdiOffsetPdl);
        if (!gdiOffset.Completed || gdiOffset.InvalidCommands != 0 ||
            gdiOffset.UnsupportedCommands.Count != 0 || gdiOffset.Segments.Count != 2)
            return false;
        var gdiOffsetDraw = gdiOffset.Segments[1];
        if (!gdiOffsetDraw.PenDown ||
            Math.Abs(gdiOffsetDraw.X1 - 30.4) >= tolerance ||
            Math.Abs(gdiOffsetDraw.Y1 - 32.4) >= tolerance ||
            Math.Abs(gdiOffsetDraw.X2 - 55.8) >= tolerance ||
            Math.Abs(gdiOffsetDraw.Y2 - 32.4) >= tolerance)
            return false;

        var xpsOffset = DecodePlotPreview(xpsOffsetPdl);
        if (!xpsOffset.Completed || xpsOffset.InvalidCommands != 0 ||
            xpsOffset.UnsupportedCommands.Count != 0 || xpsOffset.Segments.Count != 2)
            return false;
        var xpsOffsetDraw = xpsOffset.Segments[1];
        if (!xpsOffsetDraw.PenDown ||
            Math.Abs(xpsOffsetDraw.X1 - 5.0) >= tolerance ||
            Math.Abs(xpsOffsetDraw.Y1 - 7.0) >= tolerance ||
            Math.Abs(xpsOffsetDraw.X2 - 25.0) >= tolerance ||
            Math.Abs(xpsOffsetDraw.Y2 - 7.0) >= tolerance)
            return false;

        var filledClip = DecodePlotPreview(filledClipPdl);
        if (!filledClip.Completed || filledClip.InvalidCommands != 0 ||
            filledClip.UnsupportedCommands.Count != 0 || filledClip.Segments.Count != 2)
            return false;
        var clippedDraw = filledClip.Segments[1];
        return clippedDraw.PenDown &&
            Math.Abs(clippedDraw.X1 - 30.0) < tolerance &&
            Math.Abs(clippedDraw.Y1 - 50.0) < tolerance &&
            Math.Abs(clippedDraw.X2 - 70.0) < tolerance &&
            Math.Abs(clippedDraw.Y2 - 50.0) < tolerance;
    }

    internal static int RunPlotPreviewFileVerification(string filePath)
    {
        var reportPath = Path.Combine(AppContext.BaseDirectory, "plot-preview-file-verification.txt");
        try
        {
            var report = VerifyPlotPreviewFile(filePath);
            File.WriteAllText(reportPath, report, Encoding.UTF8);
            return 0;
        }
        catch (Exception ex)
        {
            var report = "Captured PDL preview verification: FAIL" + Environment.NewLine + ex;
            try { File.WriteAllText(reportPath, report, Encoding.UTF8); } catch { }
            return 1;
        }
    }

    internal static int RunPlotPreviewFileRenderVerification(string filePath, string screenshotPath)
    {
        var reportPath = string.IsNullOrWhiteSpace(screenshotPath)
            ? Path.Combine(AppContext.BaseDirectory, "plot-preview-render-verification.txt")
            : Path.ChangeExtension(Path.GetFullPath(screenshotPath), ".txt");
        try
        {
            if (string.IsNullOrWhiteSpace(filePath) || string.IsNullOrWhiteSpace(screenshotPath))
                throw new ArgumentException("Pass both the captured .PRN path and output PNG path.");

            var fullScreenshotPath = Path.GetFullPath(screenshotPath);
            Directory.CreateDirectory(Path.GetDirectoryName(fullScreenshotPath)!);

            using var form = new MainForm(Array.Empty<string>());
            form.SetWizardPage(2);
            // Render through the same DrawPagePreview method used by the live
            // panel's Paint event, at a deterministic test-canvas size.
            form.previewSurface.Size = new Size(960, 720);
            if (!form.LoadPlotPreviewFilePath(filePath, isCapture: true, showErrorDialog: false))
                throw new InvalidDataException("The captured PDL could not be loaded into the actual preview surface.");

            if (form.plotPreviewSegments.Count < 4)
                throw new InvalidDataException("The rendered preview contains too few path segments.");
            if (form.plotPreviewJobMetadata == null || !form.plotPreviewJobMetadata.OffsetsAvailable)
                throw new InvalidDataException("The preview did not load the captured Job DEVMODE media and offsets.");
            if (!form.previewCaption.Text.Contains("Actual driver-output capture", StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("The preview caption does not identify an actual captured driver job.");

            var canvas = new Size(960, 720);
            using var bitmap = new Bitmap(canvas.Width, canvas.Height, System.Drawing.Imaging.PixelFormat.Format32bppArgb);
            using (var graphics = Graphics.FromImage(bitmap))
                form.DrawPagePreview(graphics, new Rectangle(Point.Empty, canvas));

            // The actual PDL pen-down paths use this distinctive ink colour.
            // Count solid interior pixels (not anti-aliased edges) so a blank
            // page or the idle schematic cannot satisfy this render check.
            long renderedInkPixels = 0;
            for (var y = 0; y < bitmap.Height; y++)
            for (var x = 0; x < bitmap.Width; x++)
            {
                var pixel = bitmap.GetPixel(x, y);
                if (pixel.R == 28 && pixel.G == 78 && pixel.B == 132)
                    renderedInkPixels++;
            }
            if (renderedInkPixels < 32)
                throw new InvalidDataException("The preview bitmap contains too few actual plot-ink pixels: " + renderedInkPixels + ".");

            bitmap.Save(fullScreenshotPath, System.Drawing.Imaging.ImageFormat.Png);
            using var sha = SHA256.Create();
            var screenshotHash = Convert.ToHexString(sha.ComputeHash(File.ReadAllBytes(fullScreenshotPath)));
            var report = new StringBuilder()
                .AppendLine("Captured PDL visible-preview render: PASS")
                .AppendLine("Source file: " + Path.GetFullPath(filePath))
                .AppendLine("Screenshot: " + fullScreenshotPath)
                .AppendLine("Screenshot SHA256: " + screenshotHash)
                .AppendLine("Canvas: " + canvas.Width + " x " + canvas.Height)
                .AppendLine("Segments loaded: " + form.plotPreviewSegments.Count)
                .AppendLine("Rendered plot-ink pixels: " + renderedInkPixels)
                .AppendLine(string.Format(CultureInfo.InvariantCulture,
                    "Job media: {0:0.###} x {1:0.###} mm; offsets X={2} mm, Y={3} mm; rotation={4} degrees; mirror={5}",
                    form.plotPreviewJobMetadata.MediaWidthMm, form.plotPreviewJobMetadata.MediaLengthMm,
                    form.plotPreviewJobMetadata.OffsetXmm, form.plotPreviewJobMetadata.OffsetYmm,
                    form.plotPreviewJobMetadata.RotationDegrees, form.plotPreviewJobMetadata.MirrorWidth ? "ON" : "OFF"))
                .AppendLine("Preview caption: " + form.previewCaption.Text)
                .ToString();
            File.WriteAllText(reportPath, report, Encoding.UTF8);
            WriteLog(report);
            return 0;
        }
        catch (Exception ex)
        {
            var report = "Captured PDL visible-preview render: FAIL" + Environment.NewLine + ex;
            try { File.WriteAllText(reportPath, report, Encoding.UTF8); } catch { }
            WriteLog(report);
            return 1;
        }
    }

    private static string VerifyPlotPreviewFile(string filePath)
    {
        if (string.IsNullOrWhiteSpace(filePath))
            throw new ArgumentException("Pass the captured .PRN path after --verify-plot-preview-file.");

        var fullPath = Path.GetFullPath(filePath);
        var info = new FileInfo(fullPath);
        if (!info.Exists || info.Length == 0 || info.Length > 64L * 1024 * 1024)
            throw new InvalidDataException("Captured PDL must be a non-empty file no larger than 64 MB.");

        var source = File.ReadAllText(fullPath).TrimStart('\uFEFF').Trim();
        var jobMetadata = ReadPlotPreviewJobMetadata(fullPath);
        var requiresJobMetadata = Path.GetFileName(fullPath).EndsWith("-Job.prn", StringComparison.OrdinalIgnoreCase);
        if (requiresJobMetadata && jobMetadata == null)
            throw new InvalidDataException("Captured application PRN has no matching job DEVMODE metadata sidecar.");
        if (requiresJobMetadata && jobMetadata != null && !jobMetadata.OffsetsAvailable)
            throw new InvalidDataException("Captured application PRN does not expose the HC-630 private DEVMODE offset values.");
        var hasFinalPageTerminator =
            source.EndsWith("!PG;", StringComparison.OrdinalIgnoreCase) ||
            source.EndsWith("!PG", StringComparison.OrdinalIgnoreCase);
        var parsed = DecodePlotPreview(source);
        var penDownCount = parsed.Segments.Count(segment => segment.PenDown);
        var penUpCount = parsed.Segments.Count - penDownCount;

        if (!hasFinalPageTerminator || !parsed.Completed ||
            parsed.InvalidCommands != 0 || parsed.UnsupportedCommands.Count != 0 ||
            parsed.Segments.Count == 0 || penDownCount == 0)
        {
            throw new InvalidDataException(
                "Captured PDL is not fully supported by the Control Center preview decoder. " +
                "Final !PG=" + hasFinalPageTerminator +
                "; segments=" + parsed.Segments.Count +
                "; pen-down=" + penDownCount +
                "; pen-up=" + penUpCount +
                "; invalid=" + parsed.InvalidCommands +
                "; unsupported=" + string.Join(",", parsed.UnsupportedCommands.OrderBy(value => value)) + ".");
        }

        var minX = double.PositiveInfinity;
        var minY = double.PositiveInfinity;
        var maxX = double.NegativeInfinity;
        var maxY = double.NegativeInfinity;
        foreach (var segment in parsed.Segments)
        {
            if (!double.IsFinite(segment.X1) || !double.IsFinite(segment.Y1) ||
                !double.IsFinite(segment.X2) || !double.IsFinite(segment.Y2))
                throw new InvalidDataException("Captured PDL produced a non-finite preview coordinate.");

            minX = Math.Min(minX, Math.Min(segment.X1, segment.X2));
            minY = Math.Min(minY, Math.Min(segment.Y1, segment.Y2));
            maxX = Math.Max(maxX, Math.Max(segment.X1, segment.X2));
            maxY = Math.Max(maxY, Math.Max(segment.Y1, segment.Y2));
        }

        using var sha = SHA256.Create();
        var hash = Convert.ToHexString(sha.ComputeHash(File.ReadAllBytes(fullPath)));
        return new StringBuilder()
            .AppendLine("Captured PDL preview verification: PASS")
            .AppendLine("File: " + fullPath)
            .AppendLine("Bytes: " + info.Length)
            .AppendLine("SHA256: " + hash)
            .AppendLine("Segments: " + parsed.Segments.Count)
            .AppendLine("Pen-down segments: " + penDownCount)
            .AppendLine("Pen-up segments: " + penUpCount)
            .AppendLine("Invalid commands: " + parsed.InvalidCommands)
            .AppendLine("Unsupported commands: " + parsed.UnsupportedCommands.Count)
            .AppendLine("Final !PG terminator: PASS")
            .AppendLine(jobMetadata == null
                ? "Captured job DEVMODE metadata: not present (manual plot-file verification)."
                : string.Format(CultureInfo.InvariantCulture,
                    "Captured job media: {0:0.###} x {1:0.###} mm; source={2}; offset X={3} mm, Y={4} mm; rotation={5} degrees; mirror={6}",
                    jobMetadata.MediaWidthMm, jobMetadata.MediaLengthMm, jobMetadata.MediaSource,
                    jobMetadata.OffsetXmm, jobMetadata.OffsetYmm, jobMetadata.RotationDegrees,
                    jobMetadata.MirrorWidth ? "ON" : "OFF"))
            .AppendLine(string.Format(CultureInfo.InvariantCulture,
                "Geometry bounds (mm): X={0:0.###}..{1:0.###}, Y={2:0.###}..{3:0.###}",
                minX, maxX, minY, maxY))
            .ToString();
    }

    private static PlotPreviewDocument DecodePlotPreview(string source)
    {
        const double UnitsPerMm = 40.0;
        const int MaximumSegments = 250_000;
        var result = new PlotPreviewDocument();
        double currentX = 0, currentY = 0;
        bool relative = false, penDown = false;
        int commandStart = 0, commandCount = 0;

        // Scan delimiters without String.Split so a malformed 64-MB input
        // cannot allocate millions of empty command strings at once.
        while (commandStart <= source.Length)
        {
            var separator = source.IndexOf(';', commandStart);
            var commandLength = separator < 0 ? source.Length - commandStart : separator - commandStart;
            var command = source.Substring(commandStart, commandLength).Trim();
            commandStart = separator < 0 ? source.Length + 1 : separator + 1;
            if (command.Length == 0) continue;
            if (++commandCount > 500_000)
                throw new InvalidDataException("Plot-data file exceeds the 500,000-command preview safety limit.");
            if (command.Equals("!PG", StringComparison.OrdinalIgnoreCase))
            {
                result.Completed = true;
                continue;
            }
            if (command.Length < 2)
            {
                result.InvalidCommands++;
                continue;
            }

            var opcode = command[..2].ToUpperInvariant();
            var arguments = command[2..].Trim();
            switch (opcode)
            {
                case "IN":
                    currentX = currentY = 0;
                    relative = false;
                    penDown = false;
                    continue;
                case "PA":
                    relative = false;
                    break;
                case "PR":
                    relative = true;
                    break;
                case "PU":
                    penDown = false;
                    break;
                case "PD":
                    penDown = true;
                    break;
                case "SP":
                case "VS":
                case "FS":
                case "LT":
                case "WU":
                case "PW":
                case "CO":
                    continue; // Non-geometric state commands do not alter preview geometry.
                default:
                    result.UnsupportedCommands.Add(opcode);
                    continue;
            }

            if (arguments.Length == 0) continue;
            var values = arguments.Split(',');
            if ((values.Length & 1) != 0)
            {
                result.InvalidCommands++;
                continue;
            }
            var parsed = new int[values.Length];
            var valid = true;
            for (var i = 0; i < values.Length; i++)
            {
                if (!int.TryParse(values[i].Trim(), NumberStyles.Integer,
                    CultureInfo.InvariantCulture, out parsed[i]))
                {
                    valid = false;
                    break;
                }
            }
            if (!valid)
            {
                result.InvalidCommands++;
                continue;
            }

            for (var i = 0; i < parsed.Length; i += 2)
            {
                var nextX = parsed[i] / UnitsPerMm;
                var nextY = parsed[i + 1] / UnitsPerMm;
                if (relative)
                {
                    nextX += currentX;
                    nextY += currentY;
                }
                result.Segments.Add(new PlotPreviewSegment(currentX, currentY, nextX, nextY, penDown));
                if (result.Segments.Count > MaximumSegments)
                    throw new InvalidDataException("Plot-data file exceeds the 250,000-segment preview safety limit.");
                currentX = nextX;
                currentY = nextY;
            }
        }
        return result;
    }

    private void PreviewSurfacePaint(object? sender, PaintEventArgs e)
    {
        DrawPagePreview(e.Graphics, previewSurface.ClientRectangle);
    }

    private void DrawPagePreview(Graphics graphics, Rectangle bounds)
    {
        graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
        graphics.Clear(Color.FromArgb(234, 240, 248));
        if (bounds.Width < 100 || bounds.Height < 100) return;

        var width = Math.Max(1m, plotPreviewJobMetadata?.MediaWidthMm ?? materialWidth.Value);
        var length = Math.Max(1m, plotPreviewJobMetadata?.MediaLengthMm ?? materialLength.Value);
        var aspect = (float)(width / length);
        var maxWidth = Math.Max(80, bounds.Width - 100);
        var maxHeight = Math.Max(100, bounds.Height - 84);
        var sheetHeight = Math.Min(maxHeight, maxWidth / Math.Max(0.08f, aspect));
        var sheetWidth = sheetHeight * aspect;
        if (sheetWidth > maxWidth)
        {
            sheetWidth = maxWidth;
            sheetHeight = sheetWidth / Math.Max(0.08f, aspect);
        }
        var sheet = new RectangleF(
            bounds.Left + (bounds.Width - sheetWidth) / 2f,
            bounds.Top + (bounds.Height - sheetHeight) / 2f,
            sheetWidth, sheetHeight);

        using var paperBrush = new SolidBrush(Color.White);
        using var paperPen = new Pen(Color.FromArgb(158, 177, 201), 1.4F);
        graphics.FillRectangle(paperBrush, sheet);
        graphics.DrawRectangle(paperPen, sheet.X, sheet.Y, sheet.Width, sheet.Height);

        var inner = RectangleF.Inflate(sheet, -sheet.Width * 0.045F, -sheet.Height * 0.035F);
        using var boundaryPen = new Pen(Color.FromArgb(133, 166, 215), 1.1F)
        {
            DashStyle = System.Drawing.Drawing2D.DashStyle.Dash
        };
        graphics.DrawRectangle(boundaryPen, inner.X, inner.Y, inner.Width, inner.Height);

        var centerX = sheet.X + sheet.Width / 2f;
        var centerY = sheet.Y + sheet.Height / 2f;
        var unit = Math.Min(sheet.Width, sheet.Height);
        var state = graphics.Save();
        // Captured driver PDL already contains the configured mirror transform.
        // Applying the Control Center checkbox again would mirror the same job twice.
        if (mirrorOutput.Checked && !plotPreviewIsCapture)
        {
            graphics.TranslateTransform(centerX * 2f, 0);
            graphics.ScaleTransform(-1f, 1f);
        }
        if (plotPreviewSegments.Count > 0)
        {
            using var drawPen = new Pen(Color.FromArgb(28, 78, 132), Math.Max(1.3F, unit * 0.012F));
            using var travelPen = new Pen(Color.FromArgb(145, 157, 172), Math.Max(1.0F, unit * 0.008F))
            {
                DashStyle = System.Drawing.Drawing2D.DashStyle.Dash
            };
            using var warningPen = new Pen(Color.FromArgb(190, 45, 35), Math.Max(1.5F, unit * 0.012F));
            graphics.SetClip(sheet);
            foreach (var segment in plotPreviewSegments)
            {
                var outside = segment.X1 < 0 || segment.Y1 < 0 ||
                              segment.X2 < 0 || segment.Y2 < 0 ||
                              segment.X1 > (double)width || segment.X2 > (double)width ||
                              segment.Y1 > (double)length || segment.Y2 > (double)length;
                var pen = outside ? warningPen : segment.PenDown ? drawPen : travelPen;
                var x1 = sheet.Left + (float)(segment.X1 / (double)width * sheet.Width);
                var y1 = sheet.Top + (float)(segment.Y1 / (double)length * sheet.Height);
                var x2 = sheet.Left + (float)(segment.X2 / (double)width * sheet.Width);
                var y2 = sheet.Top + (float)(segment.Y2 / (double)length * sheet.Height);
                graphics.DrawLine(pen, x1, y1, x2, y2);
            }
        }
        else
        {
            using (var bluePen = new Pen(Color.FromArgb(42, 103, 216), Math.Max(2.2F, unit * 0.018F)))
            using (var tealPen = new Pen(Color.FromArgb(20, 145, 151), Math.Max(2.0F, unit * 0.014F)))
            using (var violetBrush = new SolidBrush(Color.FromArgb(126, 87, 194)))
            using (var orangeBrush = new SolidBrush(Color.FromArgb(194, 110, 30)))
            using (var blueBrush = new SolidBrush(Color.FromArgb(42, 103, 216)))
            {
                var circle = new RectangleF(centerX - unit * 0.31F, centerY - unit * 0.32F, unit * 0.40F, unit * 0.40F);
                graphics.DrawArc(bluePen, circle, 28, 292);
                var smallCircle = new RectangleF(centerX + unit * 0.08F, centerY - unit * 0.23F, unit * 0.25F, unit * 0.25F);
                graphics.DrawArc(tealPen, smallCircle, 35, 285);
                graphics.FillRectangle(violetBrush, centerX - unit * 0.28F, centerY + unit * 0.19F, unit * 0.24F, unit * 0.22F);
                graphics.FillEllipse(orangeBrush, centerX + unit * 0.20F, centerY + unit * 0.13F, unit * 0.07F, unit * 0.07F);
                graphics.FillEllipse(blueBrush, centerX + unit * 0.25F, centerY + unit * 0.26F, unit * 0.04F, unit * 0.04F);
            }
        }
        graphics.Restore(state);

        using var labelFont = new Font("Segoe UI", Math.Max(7F, Math.Min(9F, unit * 0.025F)), FontStyle.Bold);
        using var labelBrush = new SolidBrush(Color.FromArgb(92, 112, 137));
        var label = plotPreviewSegments.Count > 0
            ? (fa ? $"فایل واقعی: {plotPreviewFileName} • {plotPreviewSegments.Count:N0} قطعه" : $"PLOT FILE: {plotPreviewFileName} • {plotPreviewSegments.Count:N0} segments")
            : (fa ? "نمونهٔ شماتیک • فایل یا سند فعال بارگذاری نشده" : "SCHEMATIC ONLY • NO PLOT FILE LOADED");
        var size = graphics.MeasureString(label, labelFont);
        graphics.DrawString(label, labelFont, labelBrush,
            bounds.Left + Math.Max(8, (bounds.Width - size.Width) / 2f),
            bounds.Bottom - size.Height - 8);
    }

    private void ResizeWizardLayout(
        FlowLayoutPanel root, FlowLayoutPanel header, GroupBox logGroup, FlowLayoutPanel logPanel)
    {
        var rootScrollAnchor = CaptureScrollAnchor(root);
        var materialScrollPanel = pageSetupGroup.Controls.OfType<FlowLayoutPanel>()
            .FirstOrDefault(panel => panel.Name != "mediaActionsRow");
        var materialScrollAnchor = materialScrollPanel == null
            ? default
            : CaptureScrollAnchor(materialScrollPanel);

        var availableWidth = Math.Max(680,
            root.ClientSize.Width - root.Padding.Horizontal - SystemInformation.VerticalScrollBarWidth - 8);
        var availableHeight = Math.Max(420,
            root.ClientSize.Height - root.Padding.Vertical - header.Height - attribution.Height - 20);
        var compactNavigation = availableWidth < 1120;
        var sidebarWidth = compactNavigation ? 64 : 224;

        header.Width = availableWidth;
        dashboardBody.Width = availableWidth;
        dashboardBody.Height = availableHeight;
        dashboardSidebar.Width = sidebarWidth;
        dashboardSidebar.Height = availableHeight;
        dashboardWorkspace.Width = Math.Max(480, availableWidth - sidebarWidth);
        dashboardWorkspace.Height = availableHeight;
        wizardTabs.Width = dashboardWorkspace.ClientSize.Width;
        wizardTabs.Height = dashboardWorkspace.ClientSize.Height;

        dashboardSideStack.Padding = compactNavigation ? new Padding(4, 18, 4, 12) : new Padding(12, 24, 12, 16);
        dashboardSidebarHeading.Visible = !compactNavigation;
        dashboardSidebarDivider.Visible = !compactNavigation;
        dashboardSidebarDeveloper.Visible = !compactNavigation;
        sidebarDeviceTitle.Visible = !compactNavigation;
        sidebarDeviceStatus.Visible = !compactNavigation;
        var navButtons = new[] { navOverview, navMaterial, navPreview, navDevice, navAbout };
        var fullLabels = fa
            ? new[] { "  ۰۱   نمای کلی", "  ۰۲   متریال و اندازه", "  ۰۳   پیش‌نمایش چاپ", "  ۰۴   دستگاه و پورت", "  ۰۵   درباره" }
            : new[] { "  01   Overview", "  02   Material & Size", "  03   Print Preview", "  04   Device & Port", "  05   About" };
        for (var i = 0; i < navButtons.Length; i++)
        {
            navButtons[i].Width = compactNavigation ? 46 : 194;
            navButtons[i].Padding = compactNavigation ? new Padding(0) : new Padding(12, 0, 8, 0);
            navButtons[i].TextAlign = compactNavigation ? ContentAlignment.MiddleCenter : (fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft);
            navButtons[i].Text = compactNavigation ? (i + 1).ToString("00", CultureInfo.InvariantCulture) : fullLabels[i];
            navButtons[i].Font = new Font("Segoe UI", compactNavigation ? 8F : 9F);
        }
        designBadge.Visible = !compactNavigation;

        var pageWidth = Math.Max(460, wizardTabs.ClientSize.Width - 36);
        foreach (var group in new[] { packageGroup, connectionGroup, pageSetupGroup, reviewGroup, logGroup })
        {
            var splitDeviceColumn = group == packageGroup || group == connectionGroup;
            if (!splitDeviceColumn) group.Width = pageWidth;
            var hostWidth = splitDeviceColumn
                ? (group.ClientSize.Width > 0 ? group.ClientSize.Width : Math.Max(220, (pageWidth - 12) / 2))
                : pageWidth;
            var content = group.Controls.OfType<FlowLayoutPanel>()
                .FirstOrDefault(panel => panel.Name != "mediaActionsRow");
            if (content != null)
            {
                content.Width = Math.Max(splitDeviceColumn ? 190 : 420, hostWidth - 28);
                foreach (Control child in content.Controls)
                {
                    if (child is FlowLayoutPanel row)
                        row.Width = Math.Max(splitDeviceColumn ? 180 : 400, content.ClientSize.Width - 18);
                    else if (child is Panel card && card.Name == "mediaDimensionsCard")
                        card.Width = Math.Max(430, content.ClientSize.Width - 18);
                    else if (child is Label label && label.AutoSize)
                        label.MaximumSize = new Size(Math.Max(splitDeviceColumn ? 170 : 260, content.ClientSize.Width - 34), 0);
                }
            }
        }

        foreach (var panel in new[] { packageGroup, connectionGroup, pageSetupGroup })
            if (panel.Controls.Count > 0 && panel.Controls[0] is FlowLayoutPanel contentPanel)
                contentPanel.AutoScroll = true;

        var mainWidth = Math.Max(440, dashboardWorkspace.ClientSize.Width - 36);
        overviewQueueStatus.Width = mainWidth;
        dashboardPortValue.MaximumSize = new Size(170, 0);
        previewBoundsValue.MaximumSize = new Size(Math.Max(150, mainWidth * 3 / 10), 0);
        previewSurface.MinimumSize = new Size(180, 220);
        savedMediaPresets.Width = Math.Clamp(mainWidth - 240, 170, 300);
        mediaPresetName.Width = Math.Clamp(mainWidth - 360, 130, 230);
        materialWidth.Width = Math.Clamp(mainWidth / 4, 110, 160);
        materialLength.Width = Math.Clamp(mainWidth / 4, 110, 160);

        logGroup.Height = Math.Max(160, wizardTabs.ClientSize.Height - 210);
        logPanel.Width = Math.Max(420, pageWidth - 28);
        foreach (Control child in logPanel.Controls)
            if (child is TextBox textBox)
                textBox.Width = Math.Max(380, logPanel.ClientSize.Width - 20);

        materialScrollPanel?.PerformLayout();
        if (materialScrollPanel != null)
            RestoreScrollAnchor(materialScrollPanel, materialScrollAnchor);
        root.PerformLayout();
        RestoreScrollAnchor(root, rootScrollAnchor);
    }

    private readonly record struct ScrollAnchor(int OffsetFromTop, bool WasAtBottom);

    private static ScrollAnchor CaptureScrollAnchor(ScrollableControl control)
    {
        var maxOffset = Math.Max(0, control.DisplayRectangle.Height - control.ClientSize.Height);
        var offset = Math.Clamp(-control.AutoScrollPosition.Y, 0, maxOffset);
        return new ScrollAnchor(offset, maxOffset - offset <= 3);
    }

    private static void RestoreScrollAnchor(ScrollableControl control, ScrollAnchor anchor)
    {
        var maxOffset = Math.Max(0, control.DisplayRectangle.Height - control.ClientSize.Height);
        var offset = anchor.WasAtBottom
            ? maxOffset
            : Math.Clamp(anchor.OffsetFromTop, 0, maxOffset);
        control.AutoScrollPosition = new Point(0, offset);
    }

    private void SetWizardPage(int page)
    {
        if (wizardTabs.TabPages.Count != 6) return;
        wizardPageIndex = Math.Clamp(page, 0, 5);
        wizardTabs.SelectedIndex = wizardPageIndex;
        wizardProgress.Value = Math.Clamp(wizardPageIndex < 4 ? wizardPageIndex + 1 : 4, 1, 4);
        var isDashboardPage = wizardPageIndex <= 4;
        foreach (var button in new[] { navOverview, navMaterial, navPreview, navDevice, navAbout })
        {
            button.Enabled = isDashboardPage;
            button.BackColor = Color.FromArgb(20, 39, 62);
            button.ForeColor = Color.FromArgb(202, 214, 229);
        }
        var active = wizardPageIndex switch
        {
            0 => navOverview,
            1 => navMaterial,
            2 => navPreview,
            3 => navDevice,
            4 => navAbout,
            _ => null
        };
        if (active != null)
        {
            active.BackColor = Color.FromArgb(45, 83, 133);
            active.ForeColor = Color.White;
        }
        wizardStepInfo.Text = wizardPageIndex == 5
            ? (fa ? "وضعیت نصب" : "Installation status")
            : (fa ? "فضای کاری HOSACO" : "HOSACO workspace");
        if (wizardPageIndex == 5)
            progressHeading.Text = fa ? "نصب درایور و آماده‌سازی صف چاپ" : "Driver installation and printer queue setup";
        wizardNavigation.Visible = false;
        backStep.Visible = false;
        nextStep.Visible = false;
        cancelStep.Visible = false;
        UpdateDashboardSummaries();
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
                var selectedPort = GetSelectedPortName();
                if (!IsValidPort(selectedPort))
                {
                    MessageBox.Show(this, fa
                        ? "پورت COM متصل به HC-630 را انتخاب کنید یا تشخیص خودکار را اجرا کنید."
                        : "Select the COM port connected to the HC-630, or use Auto-detect.",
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
        var selectedPort = GetSelectedPortName();
        if (string.IsNullOrWhiteSpace(selectedPort)) selectedPort = fa ? "انتخاب نشده" : "Not selected";
        reviewSummary.Text = fa
            ? $"درایور: HOSACO HC-630 Independent V1.6.6\nصف چاپ: {PrinterName}\nپورت انتخابی: {selectedPort}\n\nوضعیت صف فعلی:\n{queueInfo.Text}\n\nاقدام نصب: ثبت بستهٔ V3 در Driver Store و ایجاد صف مستقل فقط در صورت نبود صف سازگار."
            : $"Driver: HOSACO HC-630 Independent V1.6.6\nPrinter queue: {PrinterName}\nSelected port: {selectedPort}\n\nCurrent queue status:\n{queueInfo.Text}\n\nInstallation action: stage the V3 package in the Driver Store and create a separate queue only when no matching queue exists.";
        reviewSafety.Text = fa
            ? "نصب فرمان حرکتی ارسال نمی‌کند؛ چاپ روی پورت COM واقعی می‌تواند هد را حرکت دهد."
            : "Installation sends no motion command. Printing to a real COM port may move the plotter head.";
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
            // Queue status is display-only. Never overwrite the user's current selection here:
            // AutoDetectPort may have just selected a newly enumerated COM port after USB renumbering.
            queueInfo.ForeColor = foundPort == null
                ? Color.FromArgb(92, 105, 121)
                : matches ? Color.FromArgb(32, 112, 78) : Color.FromArgb(160, 92, 35);
            queueInfo.Text = foundPort == null
                ? (fa
                    ? "صف HOSACO هنوز نصب نشده است. هنگام نصب، یک صف مستقل ایجاد می‌شود؛ چاپگرها و پورت‌های دیگر دست‌نخورده می‌مانند."
                    : "No HOSACO queue is installed yet. Installation will create a separate queue; other printers and ports will remain untouched.")
                : (fa
                    ? $"صف موجود: {PrinterName}   |   پورت: {foundPort}   |   درایور: {(matches ? DriverName : foundDriver ?? "نامشخص")}. تنظیمات موجود حفظ می‌شود."
                    : $"Existing queue: {PrinterName}   |   Port: {foundPort}   |   Driver: {(matches ? DriverName : foundDriver ?? "Unknown")}. Existing settings will be preserved.");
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
        UpdateDashboardSummaries();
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

    private void CaptureDashboardScreenshots(string directory)
    {
        if (wizardTabs.TabPages.Count != 6)
            throw new InvalidOperationException("The Control Center dashboard is not fully initialized.");

        Directory.CreateDirectory(directory);
        var originalLanguage = fa;
        var originalPage = wizardPageIndex;
        var originalSize = Size;
        var pages = new (int Index, string Name)[]
        {
            (0, "overview"),
            (1, "material-size"),
            (2, "print-preview"),
            (3, "device-port"),
            (4, "about"),
            (5, "installation-status")
        };

        try
        {
            foreach (var languageState in new[] { (Persian: false, Prefix: "en"), (Persian: true, Prefix: "fa") })
            {
                if (fa != languageState.Persian)
                    language.PerformClick();

                foreach (var page in pages)
                {
                    SetWizardPage(page.Index);
                    PerformLayout();
                    wizardTabs.PerformLayout();
                    Application.DoEvents();
                    Refresh();
                    Application.DoEvents();

                    var filePath = Path.Combine(directory, languageState.Prefix + "-" + page.Name + ".png");
                    using var bitmap = new Bitmap(Width, Height);
                    DrawToBitmap(bitmap, new Rectangle(Point.Empty, Size));
                    bitmap.Save(filePath, System.Drawing.Imaging.ImageFormat.Png);

                    var info = new FileInfo(filePath);
                    if (!info.Exists || info.Length < 10000)
                        throw new IOException("The rendered Control Center screenshot is missing or unexpectedly small: " + filePath);
                }
            }

            // Add compact-window captures in both languages so the responsive layout is
            // covered by visual evidence as well as the automated 820x640 assertion.
            Size = new Size(820, 640);
            foreach (var languageState in new[] { (Persian: false, Prefix: "en"), (Persian: true, Prefix: "fa") })
            {
                if (fa != languageState.Persian)
                    language.PerformClick();
                foreach (var page in new[] { (Index: 0, Name: "overview"), (Index: 1, Name: "material-size") })
                {
                    SetWizardPage(page.Index);
                    PerformLayout();
                    wizardTabs.PerformLayout();
                    Application.DoEvents();
                    Refresh();
                    Application.DoEvents();
                    var filePath = Path.Combine(directory, languageState.Prefix + "-" + page.Name + "-compact.png");
                    using var bitmap = new Bitmap(Width, Height);
                    DrawToBitmap(bitmap, new Rectangle(Point.Empty, Size));
                    bitmap.Save(filePath, System.Drawing.Imaging.ImageFormat.Png);
                    var info = new FileInfo(filePath);
                    if (!info.Exists || info.Length < 10000)
                        throw new IOException("The compact Control Center screenshot is missing or unexpectedly small: " + filePath);
                }
            }
        }
        finally
        {
            Size = originalSize;
            if (fa != originalLanguage)
                language.PerformClick();
            SetWizardPage(originalPage);
        }
    }

    private void Translate()
    {
        RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        RightToLeftLayout = false;
        headerlessRightToLeftUpdate();
        void headerlessRightToLeftUpdate()
        {
            dashboardSidebar.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
            dashboardWorkspace.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
            foreach (var button in new[] { navOverview, navMaterial, navPreview, navDevice, navAbout })
            {
                button.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
                button.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
            }
        }

        appTitle.Text = "HOSACO HC-630";
        appSubtitle.Text = fa ? "مرکز کنترل پلاتر" : "PLOTTER CONTROL CENTER";
        designBadge.Text = fa ? "ابعاد چاپ · X / Y" : "JOB MEDIA · X / Y";
        language.Text = fa ? "English" : "فارسی";
        foreach (var translation in dashboardTranslations)
            translation.Control.Text = fa ? translation.Persian : translation.English;
        diagnosticsGroup.Text = fa ? "گزارش تشخیصی" : "Diagnostics";
        RefreshLogLanguage();
        navOverview.Text = fa ? "  ۰۱   نمای کلی" : "  01   Overview";
        navMaterial.Text = fa ? "  ۰۲   متریال و اندازه" : "  02   Material & Size";
        navPreview.Text = fa ? "  ۰۳   پیش‌نمایش چاپ" : "  03   Print Preview";
        navDevice.Text = fa ? "  ۰۴   دستگاه و پورت" : "  04   Device & Port";
        navAbout.Text = fa ? "  ۰۵   درباره" : "  05   About";
        sidebarDeviceTitle.Text = "HOSACO HC-630";
        sidebarDeviceStatus.Text = fa ? "آمادهٔ پیکربندی" : "READY TO CONFIGURE";
        foreach (var heading in pageHeadings)
        {
            heading.Title.Text = fa ? heading.FaTitle : heading.EnTitle;
            heading.Subtitle.Text = fa ? heading.FaSubtitle : heading.EnSubtitle;
            heading.Title.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
            heading.Subtitle.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        }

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
        if (pageSetupGroup.Controls.Count > 0 && pageSetupGroup.Controls[0] is FlowLayoutPanel materialPanel)
        {
            var dimensionGrid = materialPanel.Controls.Find("mediaDimensionsGrid", true)
                .OfType<TableLayoutPanel>().FirstOrDefault();
            if (dimensionGrid != null)
            {
                dimensionGrid.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
                foreach (var row in dimensionGrid.Controls.OfType<FlowLayoutPanel>())
                {
                    row.RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
                    row.FlowDirection = fa ? FlowDirection.RightToLeft : FlowDirection.LeftToRight;
                }
            }
        }

        packageGroup.Text = fa ? "نصب و بستهٔ درایور" : "Driver package and installation";
        connectionGroup.Text = fa ? "اتصال چاپگر" : "Printer connection";
        pageSetupGroup.Text = fa ? "تنظیمات متریال و صفحه" : "Material and sheet settings";
        reviewGroup.Text = fa ? "مرور نهایی نصب" : "Review and install";
        doneProperties.Text = fa ? "ویژگی‌های چاپگر و پورت سریال" : "Printer properties and serial port";
        pageSetupInfo.Text = fa
            ? "این صفحه فقط پروفایل پیش‌فرض و پروفایل‌های ذخیره‌شده را نگه می‌دارد. برای اعمال ابعاد به همین سند، «تنظیمات چاپ HOSACO» را باز کنید؛ در Paper/Quality گزینهٔ Custom Size را بزنید، عرض X و طول تغذیه Y را وارد کنید، Apply را در پنجرهٔ اندازه و سپس Apply/OK را در پنجرهٔ اصلی چاپ بزنید."
            : "This page stores reusable defaults and named presets. To apply dimensions to the current document, open HOSACO Printer Preferences, choose Custom Size on Paper/Quality, enter Width X and Feed Length Y, click Apply in the size dialog, then Apply/OK in the main Windows print-properties window.";
        mirrorOutput.Text = fa ? "خروجی آینه‌ای" : "Mirror output";
        materialLabel.Text = fa ? "نوع متریال:" : "Material profile:";
        savedMediaPresetLabel.Text = fa ? "کاغذهای ذخیره‌شده:" : "Saved paper presets:";
        mediaPresetNameLabel.Text = fa ? "نام کاغذ:" : "Paper name:";
        saveNamedMediaPreset.Text = fa ? "ذخیرهٔ کاغذ" : "Save paper";
        deleteNamedMediaPreset.Text = fa ? "حذف" : "Delete";
        widthLabel.Text = fa ? "عرض X · امتداد عرضی مدیا (میلی‌متر):" : "Width X · Across media (mm):";
        lengthLabel.Text = fa ? "طول Y · جهت تغذیه (میلی‌متر):" : "Feed length Y · Feed direction (mm):";
        var selectedMaterialIndex = Math.Max(0, materialProfile.SelectedIndex);
        materialProfile.Items.Clear();
        materialProfile.Items.AddRange(fa
            ? new object[] { "عمومی", "وینیل", "کاغذ", "ترانسفر حرارتی", "سایر" }
            : new object[] { "General", "Vinyl", "Paper", "Heat transfer", "Other" });
        materialProfile.SelectedIndex = Math.Min(selectedMaterialIndex, materialProfile.Items.Count - 1);
        materialNote.Text = fa
            ? "پروفایل متریال فقط برچسب کاری است. عرض و طول سفارشی در HOSACO Paper/Quality برای همان سند اعمال می‌شود؛ حاشیه، جابه‌جایی، چرخش و جای‌گذاری در تنظیمات اختصاصی HOSACO قرار دارند. حالت عمودی یا افقی در صفحه‌آرایی استاندارد ویندوز تعیین می‌شود."
            : "Material is a workflow label only. Custom width and feed length in HOSACO Paper/Quality apply to the current document; margin, offsets, rotation and placement remain HOSACO job settings. Portrait/Landscape is the standard Windows Layout setting.";
        saveMediaProfile.Text = fa ? "ذخیرهٔ پروفایل پایهٔ Control Center" : "Save Control Center defaults";
        previewGuide.Text = fa ? "راهنمای پیش‌نمایش و جای‌گذاری در FreeHand" : "FreeHand preview and placement guide";
        openPreferences.Text = fa ? "تنظیمات پیشرفتهٔ چاپ HOSACO" : "Advanced HOSACO Preferences";
        previewPreferencesAction.Text = fa ? "باز کردن تنظیمات چاپگر" : "Open Printer Preferences";
        previewGuideAction.Text = fa ? "راهنمای پیش‌نمایش FreeHand" : "FreeHand Preview Guide";
        loadPlotPreview.Text = fa ? "بارگذاری فایل رسم PLT / HPGL / PRN" : "Load plot file (PLT / HPGL / PRN)";
        createSafeCaptureQueue.Text = fa ? "ساخت صف امن ضبط FreeHand (بدون دستگاه)" : "Create safe FreeHand capture queue (no hardware)";
        refreshCapturedPreview.Text = fa ? "بررسی Job و نمایش پیش‌نمایش واقعی" : "Check captured job and show actual preview";
        cleanupCaptureQueue.Text = fa ? "حذف صف موقت ضبط" : "Remove temporary capture queue";
        captureQueueStatus.Text = fa ? captureStatusPersian : captureStatusEnglish;
        UpdatePlotPreviewCaption();
        quickMaterialAction.Text = fa ? "  متریال و اندازهٔ صفحه     ←" : "  Material & Size                 OPEN";
        quickPreviewAction.Text = fa ? "  پیش‌نمایش چاپ               ←" : "  Print Preview                    OPEN";
        quickDeviceAction.Text = fa ? "  دستگاه و پورت               ←" : "  Device & Port                    OPEN";
        aboutInfo.Text = fa
            ? "HOSACO HC-630 Control Center V1.6.7 — نسخهٔ بازطراحی‌شدهٔ رابط و پیش‌نمایش خروجی Job\n\nWindows 10/11 x64 • پلاگین تنظیمات چاپ 1.6.6.0\nورودی‌های X/Y در دو ستون مستقل و پنجرهٔ سفارشی قابل تغییر اندازه\n\nزبان پیش‌فرض انگلیسی است و رابط فارسی نیز در دسترس است.\n\nتوسعه‌دهنده: احسان آهنگر\nوب‌سایت: https://ashkghalam.ir\n\nپروفایل‌های این صفحه پیش‌فرض‌های Control Center هستند. برای اعمال ابعاد به سند جاری، در HOSACO Paper/Quality پنجرهٔ Custom Size را باز کنید و پس از Apply در آن پنجره، Apply/OK پنجرهٔ اصلی تنظیمات چاپ را نیز بزنید. پیش‌نمایش Job ارسال‌شده در Control Center از PDL واقعی و ابعاد DEVMODE همان Job استفاده می‌کند؛ پیش‌نمایش سند CAD پیش از ارسال همچنان در FreeHand یا HyCAD است."
            : "HOSACO HC-630 Control Center V1.6.7 — refreshed interface and captured-job preview\n\nWindows 10/11 x64 • OEM per-document preferences 1.6.6.0\nSide-by-side X/Y media controls and resizable Custom Media dialog\n\nEnglish is the default interface language. Persian is available from the language switch.\n\nDeveloper: Ehsan Ahangar\nWebsite: https://ashkghalam.ir\n\nValues on this page are Control Center defaults. To apply dimensions to the active document, open Custom Size on HOSACO Paper/Quality, click Apply in that dialog, then Apply/OK in the main printer-properties window. The Control Center previews submitted jobs from captured PDL using that job's DEVMODE media size and offsets; live preview of an unsent CAD document remains in FreeHand or HyCAD.";
        attribution.Text = fa
            ? "توسعه‌دهنده: احسان آهنگر | وب‌سایت: https://ashkghalam.ir"
            : "Developer: Ehsan Ahangar | Website: https://ashkghalam.ir";
        attribution.Links.Clear();
        const string website = "https://ashkghalam.ir";
        var websiteStart = attribution.Text.IndexOf(website, StringComparison.OrdinalIgnoreCase);
        if (websiteStart >= 0)
            attribution.Links.Add(websiteStart, website.Length, website);

        inspect.Text = fa ? "بررسی بستهٔ درایور" : "Inspect driver package";
        install.Text = safeFileOutput.Checked
            ? (fa ? "ایجاد صف خروجی فایل" : "Create offline file-output queue")
            : (fa ? "نصب / استفاده از صف HOSACO" : "Install / use HOSACO queue");
        trust.Text = fa
            ? "اعتماد به گواهی امضای محلی برای نصب در این ویندوز"
            : "Trust the local driver-signing certificate on this Windows PC";
        certificateInfo.Text = fa
            ? "بسته با گواهی امضای محلی صادر شده است. Windows برای نصب درایور نیازمند اعتماد به این گواهی در همین رایانه است؛ این گواهی WHQL مایکروسافت نیست."
            : "This package uses a locally issued self-signed driver certificate. Windows must trust it on this PC; it is not a Microsoft WHQL signature.";
        safeFileOutput.Text = fa
            ? "ذخیرهٔ خروجی چاپ در فایل (بدون اتصال دستگاه)"
            : "Save print output to a file (no physical device connection)";
        portLabel.Text = fa ? "پورت COM (انتخاب COM1 تا COM256 یا ورود دستی):" : "Serial COM port (COM1–COM256 or type manually):";
        portLabel.Enabled = !safeFileOutput.Checked;
        ports.Enabled = !safeFileOutput.Checked;
        refresh.Enabled = !safeFileOutput.Checked;
        autoDetect.Enabled = !safeFileOutput.Checked;
        refresh.Text = fa ? "بازخوانی پورت‌ها" : "Refresh ports";
        autoDetect.Text = fa ? "تشخیص خودکار" : "Auto-detect";
        updatePort.Enabled = !safeFileOutput.Checked;
        openProperties.Enabled = !safeFileOutput.Checked;
        portHelp.Enabled = !safeFileOutput.Checked;
        updatePort.Text = fa ? "راهنمای تنظیم دستی پورت صف مستقل" : "Manual port setup guide for standalone queue";
        openProperties.Text = fa ? "ویژگی‌های چاپگر و تنظیمات سریال" : "Printer properties and serial settings";
        portHelp.Text = fa ? "راهنمای تغییر COM و تنظیمات سریال" : "COM change and serial settings guide";
        status.Text = fa ? "آماده — برای نصب به بخش Device & Port بروید." : "Ready — open Device & Port to install or configure the queue.";
        status.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        overviewQueueStatus.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        progressHeading.Text = fa ? "نصب درایور و آماده‌سازی صف چاپ" : "Driver installation and printer queue setup";
        completionInfo.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        aboutInfo.TextAlign = fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft;
        if (packageReady) CheckPackage(false);
        packageInfo.Text = packageText;
        SetWizardPage(wizardPageIndex);
        UpdateDashboardSummaries();
        RefreshPrinterQueueStatus();
        UpdateResponsiveNavigation();
    }

    private void UpdateDashboardSummaries()
    {
        if (wizardTabs.TabPages.Count != 6) return;
        var materialIndex = Math.Clamp(materialProfile.SelectedIndex, 0, MaterialKeys.Length - 1);
        var materialEn = MaterialKeys[materialIndex] switch
        {
            "Vinyl" => "Vinyl",
            "Paper" => "Paper",
            "HeatTransfer" => "Heat transfer",
            "Other" => "Other",
            _ => "General"
        };
        var materialFa = MaterialKeys[materialIndex] switch
        {
            "Vinyl" => "وینیل",
            "Paper" => "کاغذ",
            "HeatTransfer" => "ترانسفر حرارتی",
            "Other" => "سایر",
            _ => "عمومی"
        };
        dashboardMaterialValue.Text = fa ? materialFa : materialEn;
        dashboardSheetValue.Text = materialWidth.Value.ToString("0") + " × " + materialLength.Value.ToString("0") + " mm";
        dashboardMirrorValue.Text = mirrorOutput.Checked ? (fa ? "روشن" : "Mirror ON") : (fa ? "خاموش" : "Mirror OFF");
        var selectedPort = GetSelectedPortName();
        dashboardPortValue.Text = string.IsNullOrWhiteSpace(selectedPort) ? (fa ? "تنظیم نشده" : "Not set") : selectedPort;
        var previewWidth = plotPreviewJobMetadata?.MediaWidthMm ?? materialWidth.Value;
        var previewLength = plotPreviewJobMetadata?.MediaLengthMm ?? materialLength.Value;
        previewSizeValue.Text = previewWidth.ToString("0.###", CultureInfo.InvariantCulture) +
            " × " + previewLength.ToString("0.###", CultureInfo.InvariantCulture) + " mm";
        previewOrientationValue.Text = plotPreviewJobMetadata != null
            ? plotPreviewJobMetadata.RotationDegrees.ToString(CultureInfo.InvariantCulture) + "°"
            : (fa ? "چیدمان ویندوز" : "Windows Layout");
        previewMirrorValue.Text = plotPreviewJobMetadata != null
            ? (plotPreviewJobMetadata.MirrorWidth ? (fa ? "اعمال‌شده در PDL" : "Already in PDL") : (fa ? "خاموش" : "OFF"))
            : dashboardMirrorValue.Text;
        previewBoundsValue.Text = plotPreviewSegments.Count > 0
            ? (fa
                ? $"فایل: {plotPreviewFileName}؛ قطعات: {plotPreviewSegments.Count:N0}" +
                    (plotPreviewJobMetadata != null
                        ? $"؛ آفست X={plotPreviewJobMetadata.OffsetXmm}، Y={plotPreviewJobMetadata.OffsetYmm} mm"
                        : "")
                : $"File: {plotPreviewFileName}; segments: {plotPreviewSegments.Count:N0}" +
                    (plotPreviewJobMetadata != null
                        ? $"; Job offset X={plotPreviewJobMetadata.OffsetXmm}, Y={plotPreviewJobMetadata.OffsetYmm} mm"
                        : ""))
            : (fa ? "شماتیک؛ فایل PLT/HPGL را برای پیش‌نمایش واقعی بارگذاری کنید."
                  : "Schematic only; load a PLT/HPGL/PRN file for a real plot preview.");
        plotPreviewStatus.Text = plotPreviewSegments.Count == 0
            ? (fa ? "فایلی بارگذاری نشده است." : "No plot file loaded.")
            : (fa ? plotPreviewWarning : plotPreviewWarning);
        overviewQueueStatus.Text = queueInfo.Text;
        overviewQueueStatus.ForeColor = queueInfo.ForeColor;
        sidebarDeviceStatus.Text = string.IsNullOrWhiteSpace(selectedPort)
            ? (fa ? "آمادهٔ پیکربندی" : "READY TO CONFIGURE")
            : (fa ? "پورت شناسایی شد" : "PORT DETECTED");
        previewSurface.Invalidate();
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
        UpdateDashboardSummaries();
    }

    private static (bool Mirror, string Material, decimal Width, decimal Length, string FormName) ReadSettingsValues()
    {
        var mirror = false;
        var material = "General";
        decimal width = 630m, length = 1000m;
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

    private static bool VerifyMediaSettingsFileRoundTrip()
    {
        byte[]? original = null;
        var hadOriginal = File.Exists(SettingsFile);
        try
        {
            if (hadOriginal)
                original = File.ReadAllBytes(SettingsFile);

            // Exercise the same atomic writer and parser used by the visible
            // Save Control Center defaults action with both release-test sizes.
            WriteSettingsFile(true, "Vinyl", 123m, 4567m, "CI-Asymmetric-123x4567");
            var first = ReadSettingsValues();
            var firstPassed = first.Mirror &&
                first.Material == "Vinyl" &&
                first.Width == 123m &&
                first.Length == 4567m &&
                first.FormName == "CI-Asymmetric-123x4567";

            WriteSettingsFile(false, "Paper", 321m, 4000m, "CI-Updated-321x4000");
            var second = ReadSettingsValues();
            var secondPassed = !second.Mirror &&
                second.Material == "Paper" &&
                second.Width == 321m &&
                second.Length == 4000m &&
                second.FormName == "CI-Updated-321x4000";

            return firstPassed && secondPassed;
        }
        catch
        {
            return false;
        }
        finally
        {
            try
            {
                if (hadOriginal && original != null)
                {
                    var restorePath = SettingsFile + ".ci-restore.tmp";
                    File.WriteAllBytes(restorePath, original);
                    File.Move(restorePath, SettingsFile, true);
                }
                else if (File.Exists(SettingsFile))
                {
                    File.Delete(SettingsFile);
                }
            }
            catch { /* Preserve the original test result; cleanup is best effort. */ }
            try { if (File.Exists(SettingsFile + ".tmp")) File.Delete(SettingsFile + ".tmp"); } catch { }
            try { if (File.Exists(SettingsFile + ".ci-restore.tmp")) File.Delete(SettingsFile + ".ci-restore.tmp"); } catch { }
        }
    }

    private void SaveMirrorPreference()
    {
        try
        {
            if (!File.Exists(SettingsFile))
                throw new InvalidOperationException(fa ? "ابتدا درایور را نصب کنید تا فایل تنظیمات ایجاد شود." : "Install the driver first so its shared settings file can be created.");
            var values = ReadSettingsValues();
            WriteSettingsFile(mirrorOutput.Checked, values.Material, values.Width, values.Length, values.FormName);
            UpdateDashboardSummaries();
            SetStatus(fa
                ? (mirrorOutput.Checked ? "آینه‌سازی برای چاپ‌های بعدی روشن شد." : "آینه‌سازی برای چاپ‌های بعدی خاموش شد.")
                : (mirrorOutput.Checked ? "Mirror is enabled for subsequent print jobs." : "Mirror is disabled for subsequent print jobs."));
        }
        catch (Exception ex)
        {
            suppressSettingsEvents = true;
            mirrorOutput.Checked = false;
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

    private Task SaveMediaProfile()
    {
        if (busy) return Task.CompletedTask;
        try
        {
            if (!File.Exists(SettingsFile))
                throw new InvalidOperationException(fa
                    ? "ابتدا درایور HOSACO را نصب کنید؛ ذخیرهٔ پروفایل پایه به مجوز مدیر ویندوز نیاز ندارد."
                    : "Install the HOSACO driver first. Saving Control Center defaults does not require administrator rights.");
            var width = materialWidth.Value;
            var length = materialLength.Value;
            var material = MaterialKeys[Math.Max(0, materialProfile.SelectedIndex)];
            WriteSettingsFile(mirrorOutput.Checked, material, width, length, "");
            UpdateDashboardSummaries();
            SetStatus(fa
                ? "پروفایل پایه ذخیره شد؛ از این پس عرض X و طول تغذیه Y در HOSACO Paper/Quality به‌عنوان اندازهٔ اولیه بارگذاری می‌شوند و برای هر کار چاپ قابل تغییرند."
                : "Control Center defaults saved. HOSACO Paper/Quality will load Width X and Feed Length Y as the starting size; you can override them for each print job.");
        }
        catch (Exception ex) { ShowError(ex); }
        return Task.CompletedTask;
    }

    private void UpdateResponsiveNavigation()
    {
        if (dashboardSideNav.Controls.Count == 0) return;
        var compact = dashboardSidebar.Width < 120;
        var buttons = new[] { navOverview, navMaterial, navPreview, navDevice, navAbout };
        var labels = fa
            ? new[] { "  ۰۱   نمای کلی", "  ۰۲   متریال و اندازه", "  ۰۳   پیش‌نمایش چاپ", "  ۰۴   دستگاه و پورت", "  ۰۵   درباره" }
            : new[] { "  01   Overview", "  02   Material & Size", "  03   Print Preview", "  04   Device & Port", "  05   About" };
        for (var i = 0; i < buttons.Length; i++)
        {
            buttons[i].Text = compact ? (i + 1).ToString("00", CultureInfo.InvariantCulture) : labels[i];
            buttons[i].Width = compact ? 46 : 194;
            buttons[i].TextAlign = compact ? ContentAlignment.MiddleCenter : (fa ? ContentAlignment.MiddleRight : ContentAlignment.MiddleLeft);
            navigationToolTip.SetToolTip(buttons[i], labels[i].Trim());
        }
        dashboardSidebarHeading.Visible = !compact;
        dashboardSidebarDivider.Visible = !compact;
        dashboardSidebarDeveloper.Visible = !compact;
        sidebarDeviceTitle.Visible = !compact;
        sidebarDeviceStatus.Visible = !compact;
        dashboardSideStack.Padding = compact ? new Padding(4, 18, 4, 12) : new Padding(12, 24, 12, 16);
        designBadge.Visible = !compact;
    }

    private static bool IsInvalidMediaPresetNameCharacter(char ch) =>
        char.IsControl(ch) || ch == '\\' || ch == '/' || ch == ':' || ch == '*' ||
        ch == '?' || ch == '"' || ch == '<' || ch == '>' || ch == '|';

    private static Dictionary<string, (decimal WidthMm, decimal FeedLengthMm)> ReadSavedMediaPresets()
    {
        var result = new Dictionary<string, (decimal WidthMm, decimal FeedLengthMm)>(StringComparer.OrdinalIgnoreCase);
        using var key = Registry.CurrentUser.OpenSubKey(MediaPresetsRegistryPath, writable: false);
        if (key == null) return result;
        foreach (var name in key.GetValueNames().OrderBy(value => value, StringComparer.OrdinalIgnoreCase))
        {
            if (string.IsNullOrWhiteSpace(name) || name.Length > 48 || name.Any(IsInvalidMediaPresetNameCharacter))
                continue;
            try
            {
                if (key.GetValueKind(name) != RegistryValueKind.Binary) continue;
                if (key.GetValue(name, null, RegistryValueOptions.DoNotExpandEnvironmentNames) is not byte[] bytes ||
                    bytes.Length != sizeof(uint) * 2) continue;
                var width = BitConverter.ToUInt32(bytes, 0);
                var feedLength = BitConverter.ToUInt32(bytes, sizeof(uint));
                if (width < (uint)MinimumMediaMm || width > (uint)MaximumMediaWidthMm ||
                    feedLength < (uint)MinimumMediaMm || feedLength > (uint)MaximumMediaLengthMm)
                    continue;
                result[name] = (width, feedLength);
            }
            catch (ArgumentException) { }
        }
        return result;
    }

    private void RefreshSavedMediaPresets(string? preferredName = null)
    {
        var previous = preferredName ?? savedMediaPresets.SelectedItem as string;
        var values = ReadSavedMediaPresets();
        suppressMediaPresetSelection = true;
        try
        {
            savedMediaPresets.BeginUpdate();
            savedMediaPresets.Items.Clear();
            foreach (var name in values.Keys.OrderBy(value => value, StringComparer.OrdinalIgnoreCase))
                savedMediaPresets.Items.Add(name);
            if (!string.IsNullOrEmpty(previous) && savedMediaPresets.Items.Contains(previous))
                savedMediaPresets.SelectedItem = previous;
        }
        finally
        {
            savedMediaPresets.EndUpdate();
            suppressMediaPresetSelection = false;
        }
    }

    private void LoadSelectedMediaPreset()
    {
        if (suppressMediaPresetSelection || savedMediaPresets.SelectedItem is not string name) return;
        var values = ReadSavedMediaPresets();
        if (!values.TryGetValue(name, out var preset)) return;
        materialWidth.Value = Math.Clamp(preset.WidthMm, materialWidth.Minimum, materialWidth.Maximum);
        materialLength.Value = Math.Clamp(preset.FeedLengthMm, materialLength.Minimum, materialLength.Maximum);
        mediaPresetName.Text = name;
        UpdateDashboardSummaries();
        SetStatus(fa
            ? "ابعاد کاغذ ذخیره‌شده بارگذاری شد؛ عرض X و طول تغذیه Y جداگانه نگه داشته شده‌اند."
            : "Saved paper size loaded. Width X and feed length Y were restored separately.");
    }

    private void SaveNamedMediaPreset()
    {
        var name = mediaPresetName.Text.Trim();
        if (name.Length is < 1 or > 48 || name.Any(IsInvalidMediaPresetNameCharacter))
        {
            MessageBox.Show(this, fa
                ? "نام کاغذ باید ۱ تا ۴۸ نویسه باشد و شامل نشانه‌های ممنوع نباشد."
                : "Enter a paper name of 1–48 characters without reserved symbols.",
                "HOSACO HC-630", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            mediaPresetName.Focus();
            return;
        }
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(MediaPresetsRegistryPath, writable: true);
            if (key == null) throw new InvalidOperationException("Could not open the current user's HOSACO paper preset store.");
            var exists = key.GetValueNames().Contains(name, StringComparer.OrdinalIgnoreCase);
            if (!exists && key.GetValueNames().Length >= MaximumSavedMediaPresets)
                throw new InvalidOperationException(fa
                    ? "حداکثر ۳۲ پروفایل کاغذ قابل ذخیره است."
                    : "A maximum of 32 named paper presets can be saved.");
            var bytes = BitConverter.GetBytes((uint)materialWidth.Value)
                .Concat(BitConverter.GetBytes((uint)materialLength.Value)).ToArray();
            key.SetValue(name, bytes, RegistryValueKind.Binary);
            RefreshSavedMediaPresets(name);
            SetStatus(fa
                ? $"کاغذ «{name}» با عرض {materialWidth.Value} و طول تغذیه {materialLength.Value} میلی‌متر ذخیره شد."
                : $"Paper “{name}” saved: width {materialWidth.Value} mm × feed length {materialLength.Value} mm.");
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private void DeleteNamedMediaPreset()
    {
        if (savedMediaPresets.SelectedItem is not string name)
        {
            SetStatus(fa ? "ابتدا یک کاغذ ذخیره‌شده را انتخاب کنید." : "Select a saved paper preset first.");
            return;
        }
        var confirm = MessageBox.Show(this, fa
            ? $"کاغذ ذخیره‌شدهٔ «{name}» حذف شود؟"
            : $"Delete saved paper preset “{name}”?",
            "HOSACO HC-630", MessageBoxButtons.YesNo, MessageBoxIcon.Question);
        if (confirm != DialogResult.Yes) return;
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(MediaPresetsRegistryPath, writable: true);
            key?.DeleteValue(name, throwOnMissingValue: false);
            RefreshSavedMediaPresets();
            mediaPresetName.Clear();
            SetStatus(fa ? "پروفایل کاغذ حذف شد." : "Paper preset deleted.");
        }
        catch (Exception ex) { ShowError(ex); }
    }

    private static bool VerifyMediaPresetStorageRoundTrip()
    {
        const string testPath = @"Software\HOSACO\HC-630\__CI_TestMediaPresets";
        try
        {
            Registry.CurrentUser.DeleteSubKeyTree(testPath, throwOnMissingSubKey: false);
            using (var key = Registry.CurrentUser.CreateSubKey(testPath, writable: true))
            {
                if (key == null) return false;
                var raw = BitConverter.GetBytes(123u).Concat(BitConverter.GetBytes(4567u)).ToArray();
                key.SetValue("CI-Asymmetric-Width-Feed", raw, RegistryValueKind.Binary);
            }
            using var verify = Registry.CurrentUser.OpenSubKey(testPath, writable: false);
            if (verify?.GetValue("CI-Asymmetric-Width-Feed") is not byte[] bytes || bytes.Length != 8)
                return false;
            return BitConverter.ToUInt32(bytes, 0) == 123u &&
                   BitConverter.ToUInt32(bytes, 4) == 4567u;
        }
        catch { return false; }
        finally
        {
            try { Registry.CurrentUser.DeleteSubKeyTree(testPath, throwOnMissingSubKey: false); } catch { }
        }
    }

    private void ShowFreeHandPreviewGuide()
    {
        var message = fa
            ? "در FreeHand ویندوز: ابتدا File > Print را باز کنید و چاپگر HOSACO HC-630 را انتخاب کنید. روی Properties کلیک کنید و در تب HOSACO Paper/Quality عرض کاغذ (X) و طول تغذیه (Y) را برحسب میلی‌متر برای همین سند وارد کنید؛ این ابعاد فقط به همین کار چاپ منتقل می‌شوند و فرم دائمی Windows ساخته نمی‌شود. پس از تأیید Properties به پنجرهٔ Print برگردید و Preview چاپگر غیر PostScript را باز کنید (حالت Preview، نه X-Box یا Keyline). کادر کاغذ و محدودهٔ نقطه‌چین را بررسی کنید و با نشانگر Hand طرح را در همان جلسه جابه‌جا کنید. آینه‌سازی را در درایور روشن/خاموش کنید؛ پیش‌نمایش FreeHand ممکن است جهت آینه‌ای نهایی را نشان ندهد."
            : "In FreeHand for Windows: open File > Print and select HOSACO HC-630. Click Properties, open HOSACO Paper/Quality, and enter the paper width (X) and feed length (Y) in millimetres for this document. These dimensions are sent with this print job only; no permanent Windows form is created. Confirm Properties to return to the Print dialog, then open the non-PostScript printer Preview (choose Preview, not X-Box or Keyline). Check the paper outline and dotted printable boundary; use the Hand cursor to position the artwork for this print session. Mirror is applied by the driver and may not be reflected in FreeHand's preview.";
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
            var expectedUiFile = UiPackageFileName;
            foreach (var staleUiFile in Directory.EnumerateFiles(PackageRoot, "HOSACOUI-V166-*.dll"))
            {
                if (!string.Equals(Path.GetFileName(staleUiFile), expectedUiFile, StringComparison.OrdinalIgnoreCase))
                    File.Delete(staleUiFile);
            }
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
            WriteLog("Embedded package files extracted: " + extracted, "فایل‌های تعبیه‌شدهٔ بسته استخراج شدند: " + extracted);
            return extracted == PackageFiles.Length;
        }
        catch (Exception ex)
        {
            WriteLog("Package extraction failed: " + ex.Message, "استخراج بسته ناموفق بود: " + ex.Message);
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
        var previous = GetSelectedPortName();
        var detected = GetAvailableComPorts().ToList();
        var selectable = Enumerable.Range(1, 256)
            .Select(number => "COM" + number.ToString(CultureInfo.InvariantCulture))
            .Concat(detected)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();
        var usbSerial = FindUsbSerialAdapterPorts()
            .Where(port => detected.Contains(port, StringComparer.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();

        ports.BeginUpdate();
        try
        {
            ports.Items.Clear();
            foreach (var port in usbSerial.Concat(selectable).Distinct(StringComparer.OrdinalIgnoreCase))
                ports.Items.Add(port);

            // Preserve the existing queue/manual value even when Windows is not currently
            // enumerating it. The user may select a COM number before attaching the adapter.
            if (!string.IsNullOrWhiteSpace(previous))
            {
                var matchingPort = ports.Items.Cast<string>()
                    .FirstOrDefault(port => string.Equals(port, previous, StringComparison.OrdinalIgnoreCase));
                if (matchingPort != null) ports.SelectedItem = matchingPort;
                else if (IsComPortName(previous)) ports.Text = previous.ToUpperInvariant();
            }
        }
        finally
        {
            ports.EndUpdate();
        }

        var detectedList = detected.Count == 0 ? "none" : string.Join(", ", detected);
        WriteLog("Windows-detected COM ports: " + detectedList,
            "پورت‌های COM شناسایی‌شده توسط ویندوز: " + (detected.Count == 0 ? "هیچ‌کدام" : string.Join(", ", detected)));
        WriteLog("Selectable COM ports: COM1-COM256 plus all Windows-reported COM names.",
            "پورت‌های قابل انتخاب: COM1 تا COM256 به‌علاوهٔ تمام نام‌های COM گزارش‌شده توسط ویندوز.");

        if (usbSerial.Count > 0)
            WriteLog("USB-to-serial adapter candidate(s): " + string.Join(", ", usbSerial),
                "مبدل(های) USB به سریال شناسایی‌شده: " + string.Join(", ", usbSerial));
        UpdateDashboardSummaries();
    }

    private void AutoDetectPort(bool showFeedback)
    {
        var previous = GetSelectedPortName();
        RefreshPorts();

        var available = GetAvailableComPorts().ToList();
        var usbCandidates = FindUsbSerialAdapterPorts()
            .Where(port => available.Contains(port, StringComparer.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();

        string? selectedPort = null;
        string message;

        var queuePort = FindExistingHosacoComPort();
        // A stale queue assignment must not mask a newly enumerated USB serial port.
        // Prefer the existing queue only while Windows still reports that port as present.
        if (queuePort != null && available.Contains(queuePort, StringComparer.OrdinalIgnoreCase))
        {
            selectedPort = queuePort;
            if (ports.Items.Contains(queuePort)) ports.SelectedItem = queuePort;
            else ports.Text = queuePort;
            message = available.Contains(queuePort, StringComparer.OrdinalIgnoreCase)
                ? (fa
                    ? "پورت تخصیص‌یافته به صف فعلی HOSACO انتخاب شد: " + queuePort + "."
                    : "Selected the COM port currently assigned to the HOSACO queue: " + queuePort + ".")
                : (fa
                    ? "پورت ذخیره‌شده در صف HOSACO حفظ شد: " + queuePort + ". ویندوز فعلاً آن را شناسایی نمی‌کند؛ اتصال و درایور مبدل را پیش از چاپ بررسی کنید."
                    : "Preserved the COM port assigned to the HOSACO queue: " + queuePort + ". Windows does not currently enumerate it; check the adapter connection/driver before printing.");
        }
        else if (usbCandidates.Count == 1)
        {
            selectedPort = usbCandidates[0];
            message = fa
                ? "یک مبدل USB به سریال شناسایی شد و انتخاب شد: " + selectedPort +
                  ". هویت خود پلاتر بدون ارتباط پروتکلی تأیید نشده است."
                : "One USB-to-serial adapter was detected and selected: " + selectedPort +
                  ". The plotter itself is not protocol-verified.";
        }
        else if (usbCandidates.Count > 1)
        {
            message = fa
                ? "چند مبدل USB به سریال پیدا شد: " + string.Join(", ", usbCandidates) +
                  ". برای جلوگیری از انتخاب اشتباه، پورت به‌صورت خودکار تغییر نکرد؛ پورت متصل به HC-630 را انتخاب کنید."
                : "Multiple USB-to-serial adapters were found: " + string.Join(", ", usbCandidates) +
                  ". No port was selected automatically; choose the one connected to the HC-630.";
            if (previous != null && available.Contains(previous, StringComparer.OrdinalIgnoreCase))
                ports.SelectedItem = previous;
            else
                ports.SelectedIndex = -1;
        }
        else if (available.Count == 1)
        {
            selectedPort = available[0];
            message = fa
                ? "تنها پورت سریال موجود انتخاب شد: " + selectedPort +
                  ". اتصال واقعی پلاتر هنوز تأیید نشده است."
                : "The only available serial port was selected: " + selectedPort +
                  ". The physical plotter connection is not yet verified.";
        }
        else if (previous != null && available.Contains(previous, StringComparer.OrdinalIgnoreCase))
        {
            ports.SelectedItem = previous;
            message = fa
                ? "مبدل اختصاصی یا صف فعال به‌طور یکتا شناسایی نشد؛ انتخاب قبلی حفظ شد: " + previous + "."
                : "No unique adapter or active queue was identified; the previous selection was kept: " + previous + ".";
        }
        else if (available.Count == 0)
        {
            message = fa
                ? "هیچ پورت COM در ویندوز شناسایی نشد. اتصال USB، درایور مبدل و Device Manager را بررسی کنید."
                : "Windows did not report any COM ports. Check the USB connection, adapter driver and Device Manager.";
        }
        else
        {
            message = fa
                ? "چند پورت COM موجود است، اما آداپتور اختصاصی یا صف فعال HOSACO به‌طور یکتا شناسایی نشد. لطفاً پورت صحیح را دستی انتخاب کنید."
                : "Several COM ports are available, but no unique HOSACO queue or USB serial adapter was identified. Select the correct port manually.";
            ports.SelectedIndex = -1;
        }

        if (!string.IsNullOrWhiteSpace(selectedPort))
        {
            var matchingPort = ports.Items.Cast<string>()
                .FirstOrDefault(port => string.Equals(port, selectedPort, StringComparison.OrdinalIgnoreCase));
            if (matchingPort != null) ports.SelectedItem = matchingPort;
            else ports.Text = selectedPort;
        }

        RefreshPrinterQueueStatus();
        UpdateDashboardSummaries();
        if (showFeedback)
            MessageBox.Show(this, message, fa ? "تشخیص خودکار پورت" : "Automatic port detection",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
        WriteLog(message);
    }

    private static string? FindExistingHosacoComPort()
    {
        try
        {
            using var searcher = new ManagementObjectSearcher(
                "SELECT Name, PortName FROM Win32_Printer");
            foreach (ManagementObject printer in searcher.Get())
            {
                try
                {
                    if (!string.Equals(printer["Name"]?.ToString(), PrinterName,
                        StringComparison.OrdinalIgnoreCase))
                        continue;

                    var port = printer["PortName"]?.ToString()?.Trim().TrimEnd(':');
                    return IsComPortName(port) ? port!.ToUpperInvariant() : null;
                }
                finally
                {
                    printer.Dispose();
                }
            }
        }
        catch { }
        return null;
    }

    private static List<string> FindUsbSerialAdapterPorts()
    {
        var found = new List<string>();
        try
        {
            using var searcher = new ManagementObjectSearcher(
                "SELECT Name, PNPDeviceID FROM Win32_PnPEntity WHERE " +
                "Name LIKE '%CH341%' OR Name LIKE '%CH340%' OR " +
                "Name LIKE '%USB Serial%' OR Name LIKE '%USB-SERIAL%' OR " +
                "Name LIKE '%FTDI%' OR Name LIKE '%Prolific%' OR " +
                "Name LIKE '%CP210%' OR Name LIKE '%Silicon Labs%' OR " +
                "PNPDeviceID LIKE '%VID_1A86&PID_7523%' OR " +
                "PNPDeviceID LIKE '%VID_1A86&PID_5523%' OR " +
                "PNPDeviceID LIKE '%VID_4348&PID_5523%' OR " +
                "PNPDeviceID LIKE '%VID_0403%' OR " +
                "PNPDeviceID LIKE '%VID_067B%' OR " +
                "PNPDeviceID LIKE '%VID_10C4%'");
            foreach (ManagementObject device in searcher.Get())
            {
                try
                {
                    var name = device["Name"]?.ToString() ?? "";
                    var match = Regex.Match(name, @"\((COM\d+)\)", RegexOptions.IgnoreCase);
                    if (match.Success)
                        found.Add(match.Groups[1].Value.ToUpperInvariant());
                }
                finally
                {
                    device.Dispose();
                }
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
        var selected = fileCaptureTest ? CreateUserCaptureFilePath() : GetSelectedPortName();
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
        var portDetected = fileCaptureTest || GetAvailableComPorts()
            .Contains(selected, StringComparer.OrdinalIgnoreCase);
        var portDetectionNote = !fileCaptureTest && !portDetected
            ? (fa
                ? "توجه: این شمارهٔ COM برای صف قابل انتخاب است، اما فعلاً در فهرست دستگاه‌های شناسایی‌شدهٔ Windows نیست. تا اتصال/شناسایی مبدل، ارتباط با پلاتر برقرار نخواهد شد.\n\n"
                : "Note: this COM number can be assigned to the queue, but Windows is not currently enumerating it. Communication will not be available until the adapter is connected/detected.\n\n")
            : "";
        var prompt = fileCaptureTest
            ? (fa
                ? $"صف مستقل «{FileTestPrinterName}» برای آزمون خروجی فایل ساخته می‌شود. خروجی چاپ فقط در این فایل ذخیره می‌شود:\n{selected}\nهیچ پورت COM یا دستگاه فیزیکی استفاده نمی‌شود. صف‌های قبلی تغییر نمی‌کنند. ادامه؟"
                : $"A separate '{FileTestPrinterName}' queue will be created for file-output testing. Print output will be saved only to:\n{selected}\nNo COM port or physical device will be used. Existing queues will not be changed. Continue?")
            : (fa
                ? portDetectionNote + $"صف هدف «{PrinterName}» با پورت {selected} بررسی و آماده می‌شود. اگر صف فعلی پورت دیگری داشته باشد، با تأیید شما فقط پورت آن به {selected} تغییر می‌کند و پردازشگر و نوع داده حفظ می‌شوند. در صورت مغایرت درایور یا تنظیمات دیگر، نصب متوقف می‌شود. نصب هیچ فرمانی به دستگاه نمی‌فرستد و پورت COM را برای آزمون باز نمی‌کند. چاپ بعدی از این صف روی پورت واقعی ممکن است هد را حرکت دهد. صف‌های دیگر دست‌نخورده می‌مانند. ادامه؟"
                : portDetectionNote + $"The '{PrinterName}' queue will be checked and prepared for {selected}. If the existing queue uses another port, clicking Yes explicitly changes only its port to {selected}; its processor and datatype are preserved. A driver or other queue-settings conflict still stops installation. Setup sends no device command and does not open the COM port for testing. A later print to this queue on a real serial port may move the plotter head. Other queues remain untouched. Continue?");
        if (!skipHardwareConfirmation &&
            MessageBox.Show(this, prompt, "HOSACO HC-630", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes)
            return;

        if (!IsAdmin())
        {
            if (LaunchElevated(fileCaptureTest ? "--install-file-test" : "--install",
                selected!, trustConsentConfirmed: true, captureFile: fileCaptureTest,
                widthMm: materialWidth.Value, lengthMm: materialLength.Value,
                material: MaterialKeys[Math.Max(0, materialProfile.SelectedIndex)],
                mirror: mirrorOutput.Checked))
                Close();
            return;
        }

        installFailed = false;
        SetWizardPage(5);
        doneProperties.Visible = false;
        completionInfo.Text = "";
        var installed = await InstallPackage(selected!, fileCaptureTest: fileCaptureTest);
        if (installed)
        {
            completionInfo.Text = (fa
                ? "نصب با موفقیت کامل شد.\n\n"
                : "Installation completed successfully.\n\n") + completionMessage;
            doneProperties.Visible = true;
            SetWizardPage(5);
        }
        else
        {
            installFailed = true;
            doneProperties.Visible = false;
            completionInfo.Text = fa ? "نصب کامل نشد. جزئیات در گزارش زیر ثبت شده است." : "Installation did not complete. Review the log below.";
            SetWizardPage(5);
        }
    }

    private async Task<bool> InstallPackage(string selected, bool ciTest = false, bool fileCaptureTest = false, bool ciForcePackageFallback = false, bool ciSelectedPortTest = false)
    {
        if (IsClipTestBuild && !fileCaptureTest)
            throw new InvalidOperationException("The PathClip Test build cannot install a hardware/COM queue.");
        if (ciForcePackageFallback && (!ciTest || !fileCaptureTest || !string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase)))
            throw new InvalidOperationException("Forced package-install fallback is restricted to CI file-capture tests.");
        if (busy) return false;
        if (!CheckPackage(false))
        {
            var packageDiagnostic = string.IsNullOrWhiteSpace(packageText)
                ? "No package diagnostic is available."
                : packageText;
            throw new FileNotFoundException("The embedded driver package is incomplete. " + packageDiagnostic);
        }
        if (ciTest && !fileCaptureTest)
        {
            var isSelectedPortTest = ciSelectedPortTest &&
                string.Equals(Environment.GetEnvironmentVariable("GITHUB_ACTIONS"), "true", StringComparison.OrdinalIgnoreCase) &&
                IsComPortName(selected) && GetAvailableComPorts().Contains(selected, StringComparer.OrdinalIgnoreCase);
            if (!isSelectedPortTest && !string.Equals(selected, "NUL", StringComparison.OrdinalIgnoreCase))
                throw new ArgumentException("NUL CI install test is restricted to the NUL port.");
        }
        if (ciSelectedPortTest && (!ciTest || fileCaptureTest))
            throw new InvalidOperationException("The selected-COM queue test is restricted to GitHub Actions and never prints to the port.");
        else if (fileCaptureTest)
        {
            if (!IsAllowedCaptureFilePath(selected, ciTest))
                throw new ArgumentException("Invalid print-capture file path.");
            Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(selected))!);
        }
        else if (!IsValidPort(selected))
        {
            throw new ArgumentException("Invalid COM port name; expected COM followed by a positive number.");
        }
        if (!IsAdmin()) throw new InvalidOperationException("Administrator rights are required.");

        busy = true; install.Enabled = false;
        if (!ciTest)
        {
            installProgress.Style = ProgressBarStyle.Marquee;
            installProgress.MarqueeAnimationSpeed = 24;
            SetWizardPage(5);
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
            var publishedInfPath = Path.GetFullPath(Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.Windows), "INF", publishedInf));
            if (!File.Exists(publishedInfPath))
                throw new FileNotFoundException("The normalized published Driver Store INF does not exist.", publishedInfPath);
            WriteLog("Published INF resolved by SHA-256: " + publishedInf);
            WriteLog("Normalized InstallPrinterDriverFromPackage INF path: " + publishedInfPath);

            // The OEM UI reads settings.ini while Windows initializes the new queue's
            // default DEVMODE. Persist the selected media BEFORE Add-Printer creates
            // that queue; writing the file after queue creation leaves the saved
            // DEVMODE at its stale/default dimensions until the user applies a job.
            installStage = fa
                ? "ذخیرهٔ ابعاد پیش‌فرض پیش از ایجاد صف چاپگر"
                : "persisting media defaults before creating the printer queue";
            await EnsureSettingsAccessAsync();
            var installMaterial = MaterialKeys[Math.Max(0, materialProfile.SelectedIndex)];
            WriteSettingsFile(mirrorOutput.Checked, installMaterial,
                materialWidth.Value, materialLength.Value, "");
            WriteLog(fa
                ? "ابعاد X/Y پیش از ساخت صف چاپگر ذخیره شد."
                : "Selected media X/Y defaults were persisted before printer queue initialization.");

            SetStatus(fa ? "در حال ثبت درایور V3 و ایجاد صف مستقل..." : "Registering V3 driver and creating a separate queue...");
            var portName = ciTest && !fileCaptureTest
                ? (ciSelectedPortTest ? selected.ToUpperInvariant() + ":" : "NUL:")
                : fileCaptureTest ? Path.GetFullPath(selected) : selected.ToUpperInvariant() + ":";
            var queueName = fileCaptureTest ? FileTestPrinterName : PrinterName;
            // FreeHand is a GDI application. Use the standard EMF spool datatype
            // for the real device queue so WinPrint replays GDI records through
            // the driver renderer. The offline file-capture queue is deliberately
            // RAW because it captures an already-rendered test payload.
            var queueDatatype = fileCaptureTest ? "RAW" : "NT EMF 1.008";
            var script =
                "$ErrorActionPreference='Stop'; $driver='" + PsQuote(DriverName) + "'; $printer='" + PsQuote(queueName) + "'; $port='" + PsQuote(portName) + "'; $datatype='" + PsQuote(queueDatatype) + "'; " +
                "$sourceInf='" + PsQuote(inf) + "'; $publishedInfPath='" + PsQuote(publishedInfPath) + "'; $forcePackageFallback = " + (ciForcePackageFallback ? "$true" : "$false") + "; " +
                "if (!(Test-Path -LiteralPath $sourceInf -PathType Leaf)) { throw ('Original package INF missing: ' + $sourceInf) }; " +
                "if (!(Test-Path -LiteralPath $publishedInfPath -PathType Leaf)) { throw ('Published PnP INF missing: ' + $publishedInfPath) }; " +
                "$existingQueue = Get-Printer -Name $printer -ErrorAction SilentlyContinue; " +
                "$queuePortChanged = $false; " +
                "if ($existingQueue) { " +
                "  if ($existingQueue.DriverName -ne $driver) { throw ('A printer with the HOSACO queue name already exists but uses another driver: ' + $existingQueue.DriverName + '. No changes were made.') }; " +
                "  if ($existingQueue.PortName -ne $port) { " +
                "    Write-Output ('User-approved port change: ' + $existingQueue.PortName + ' -> ' + $port); " +
                "    Set-Printer -Name $printer -PortName $port -ErrorAction Stop; " +
                "    $existingQueue = Get-Printer -Name $printer -ErrorAction Stop; " +
                "    if ($existingQueue.PortName -ne $port) { throw ('Windows did not apply the selected port. Current=' + $existingQueue.PortName + '; selected=' + $port) }; " +
                "    $queuePortChanged = $true; " +
                "  }; " +
                "  if ($existingQueue.PrintProcessor -ne 'WinPrint' -or $existingQueue.Datatype -ne $datatype) { throw ('The existing HOSACO queue datatype does not match this mode. Expected=' + $datatype + '; current=' + $existingQueue.Datatype + '. Queue was left unchanged.'); }; " +
                "}; " +
                "$existingDriver = Get-PrinterDriver -Name $driver -ErrorAction SilentlyContinue; " +
                "if (-not ('HOSACOInstallerPackage' -as [type])) { Add-Type -TypeDefinition 'using System; using System.Text; using System.Runtime.InteropServices; public static class HOSACOInstallerPackage { [DllImport(\"spoolss.dll\", EntryPoint=\"UploadPrinterDriverPackageW\", CharSet=CharSet.Unicode, ExactSpelling=true)] public static extern int UploadFromSpoolss(string server, string inf, string environment, uint flags, IntPtr hwnd, StringBuilder destInf, ref uint cchDestInf); [DllImport(\"winspool.drv\", EntryPoint=\"UploadPrinterDriverPackageW\", CharSet=CharSet.Unicode, ExactSpelling=true)] public static extern int UploadFromWinspool(string server, string inf, string environment, uint flags, IntPtr hwnd, StringBuilder destInf, ref uint cchDestInf); [DllImport(\"winspool.drv\", EntryPoint=\"InstallPrinterDriverFromPackageW\", CharSet=CharSet.Unicode, ExactSpelling=true)] public static extern int InstallPrinterDriverFromPackage(string server, string inf, string driver, string environment, uint flags); }' }; " +
                "$destInfBuilder = [System.Text.StringBuilder]::new(32768); [uint32]$destInfChars = 32768; " +
                "try { $uploadHResult = [HOSACOInstallerPackage]::UploadFromSpoolss($null, $sourceInf, $null, [uint32]3, [IntPtr]::Zero, $destInfBuilder, [ref]$destInfChars); $uploadModule = 'spoolss.dll' } " +
                "catch [System.EntryPointNotFoundException] { $uploadHResult = [HOSACOInstallerPackage]::UploadFromWinspool($null, $sourceInf, $null, [uint32]3, [IntPtr]::Zero, $destInfBuilder, [ref]$destInfChars); $uploadModule = 'winspool.drv' } " +
                "catch [System.DllNotFoundException] { $uploadHResult = [HOSACOInstallerPackage]::UploadFromWinspool($null, $sourceInf, $null, [uint32]3, [IntPtr]::Zero, $destInfBuilder, [ref]$destInfChars); $uploadModule = 'winspool.drv' }; " +
                "if ($uploadHResult -ne 0) { $nativeError = $uploadHResult -band 0xFFFF; $nativeMessage = [System.ComponentModel.Win32Exception]::new([int]$nativeError).Message; throw ('UploadPrinterDriverPackage failed with HRESULT 0x' + $uploadHResult.ToString('X8') + ' (Win32 ' + $nativeError + ': ' + $nativeMessage + '). Source INF=' + $sourceInf + '; API module=' + $uploadModule + '; Flags=3.') }; " +
                "$driverStoreInfPath = $destInfBuilder.ToString(); if ([string]::IsNullOrWhiteSpace($driverStoreInfPath)) { throw 'UploadPrinterDriverPackage returned an empty destination INF path.' }; " +
                "if (!(Test-Path -LiteralPath $driverStoreInfPath -PathType Leaf)) { throw ('UploadPrinterDriverPackage destination INF does not exist: ' + $driverStoreInfPath) }; " +
                "Write-Output ('Upload API module: ' + $uploadModule); Write-Output ('Upload API destination INF: ' + $driverStoreInfPath); " +
                "if ($forcePackageFallback) { Write-Output 'CI_INJECTED_ERROR_INVALID_NAME: forcing the Driver Store INF fallback path'; $driverInstallHResult = -2147024773 } else { $driverInstallHResult = [HOSACOInstallerPackage]::InstallPrinterDriverFromPackage($null, $driverStoreInfPath, $driver, $null, [uint32]1) }; " +
                "if ($driverInstallHResult -ne 0) { " +
                "  $nativeError = $driverInstallHResult -band 0xFFFF; $nativeMessage = [System.ComponentModel.Win32Exception]::new([int]$nativeError).Message; " +
                "  if ($nativeError -eq 123) { " +
                "    Write-Output ('InstallPrinterDriverFromPackage returned ERROR_INVALID_NAME for ' + $driverStoreInfPath + '; retrying with the published oem INF path.'); " +
                "    if ($forcePackageFallback) { Write-Output 'CI_INJECTED_ERROR_INVALID_NAME: forcing the published-INF retry fallback path'; $publishedInstallHResult = -2147024773 } else { $publishedInstallHResult = [HOSACOInstallerPackage]::InstallPrinterDriverFromPackage($null, $publishedInfPath, $driver, 'Windows x64', [uint32]1) }; " +
                "    if ($publishedInstallHResult -eq 0) { Write-Output ('InstallPrinterDriverFromPackage returned S_OK after published-INF retry: ' + $publishedInfPath); } " +
                "    else { " +
                "      $publishedNativeError = $publishedInstallHResult -band 0xFFFF; " +
                "      if ($publishedNativeError -ne 123) { throw ('InstallPrinterDriverFromPackage retry with published INF failed: HRESULT 0x' + $publishedInstallHResult.ToString('X8') + '; INF=' + $publishedInfPath) }; " +
                "      Write-Output ('Published INF retry also returned ERROR_INVALID_NAME; using Add-PrinterDriver package refresh: ' + $publishedInfPath); " +
                "      Import-Module PrintManagement -ErrorAction Stop; " +
                "      $driverBeforeFallback = Get-PrinterDriver -Name $driver -PrinterEnvironment 'Windows x64' -ErrorAction SilentlyContinue; " +
                "      $fallbackMode = if ($driverBeforeFallback) { 'UPDATE_EXISTING' } else { 'REGISTER_NEW' }; " +
                "      Write-Output ('Add-PrinterDriver fallback mode: ' + $fallbackMode + '; driver presence does not skip the fallback invocation.'); " +
                "      Add-PrinterDriver -Name $driver -InfPath $publishedInfPath -PrinterEnvironment 'Windows x64' -ErrorAction Stop; " +
                "      $driverAfterFallback = Get-PrinterDriver -Name $driver -PrinterEnvironment 'Windows x64' -ErrorAction Stop; " +
                "      if (-not $driverAfterFallback) { throw 'Add-PrinterDriver returned but the HOSACO driver is not registered.'; }; " +
                "      Write-Output ('Add-PrinterDriver fallback succeeded; mode=' + $fallbackMode + '; package file hashes will be verified for ' + $driver); " +
                "    }; " +
                "  } else { throw ('InstallPrinterDriverFromPackage failed with HRESULT 0x' + $driverInstallHResult.ToString('X8') + ' (Win32 ' + $nativeError + ': ' + $nativeMessage + '). INF=' + $driverStoreInfPath + '; Driver=' + $driver + '; Environment=NULL (local default); Flags=1.') }; " +
                "} else { Write-Output ('InstallPrinterDriverFromPackage returned S_OK; registered driver: ' + $driver) }; " +
                "$registeredDriver = Get-PrinterDriver -Name $driver -PrinterEnvironment 'Windows x64' -ErrorAction Stop; " +
                "$sourcePackageDir = Split-Path -Parent $sourceInf; " +
                "function Get-HosacoSha256([string]$Path) { if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw ('Hash input is missing: ' + $Path) }; $bytes = [System.IO.File]::ReadAllBytes($Path); $sha = [System.Security.Cryptography.SHA256]::Create(); try { [System.BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') } finally { $sha.Dispose() } }; " +
                "$expectedGpdHash = Get-HosacoSha256 (Join-Path $sourcePackageDir 'HOSACO-HC630-V3.gpd'); " +
                "$uiPackageFiles = @(Get-ChildItem -LiteralPath $sourcePackageDir -Filter 'HOSACOUI-V166-*.dll' -File); " +
                "if ($uiPackageFiles.Count -ne 1) { throw ('Expected exactly one build-unique HOSACO OEM UI DLL; found ' + $uiPackageFiles.Count) }; " +
                "$uiPackageFile = $uiPackageFiles[0]; " +
                "$expectedUiHash = Get-HosacoSha256 $uiPackageFile.FullName; " +
                "if (-not (Test-Path -LiteralPath $registeredDriver.DataFile -PathType Leaf)) { throw ('Registered HOSACO GPD is missing: ' + $registeredDriver.DataFile) }; " +
                "$actualGpdHash = Get-HosacoSha256 $registeredDriver.DataFile; " +
                "if ($actualGpdHash -ne $expectedGpdHash) { throw ('Installed HOSACO GPD is stale. Expected SHA256=' + $expectedGpdHash + '; actual=' + $actualGpdHash + '; path=' + $registeredDriver.DataFile) }; " +
                "$installedUiPath = @($registeredDriver.DependentFiles | Where-Object { [System.IO.Path]::GetFileName([string]$_) -ieq $uiPackageFile.Name } | Select-Object -First 1); " +
                "if ($installedUiPath.Count -ne 1 -or -not (Test-Path -LiteralPath $installedUiPath[0] -PathType Leaf)) { throw ('Registered OEM UI dependency could not be resolved: ' + $uiPackageFile.Name) }; " +
                "$actualUiHash = Get-HosacoSha256 $installedUiPath[0]; " +
                "if ($actualUiHash -ne $expectedUiHash) { throw ('Installed ' + $uiPackageFile.Name + ' is stale. Expected SHA256=' + $expectedUiHash + '; actual=' + $actualUiHash + '; path=' + $installedUiPath[0]) }; " +
                "Write-Output ('Verified installed package files. GPD SHA256=' + $actualGpdHash + '; ' + $uiPackageFile.Name + ' SHA256=' + $actualUiHash); " +
                "if ($existingDriver) { Write-Output ('Existing HOSACO driver package refreshed and file hashes verified: ' + $driver) } else { Write-Output ('New HOSACO driver package installed and file hashes verified: ' + $driver) }; " +
                "if ($existingQueue) { " +
                "  $q = $existingQueue; " +
                "  if ($queuePortChanged) { Write-Output ('Existing HOSACO queue reused; selected port explicitly applied and verified: ' + $printer + ' [' + $port + ']. Processor and datatype preserved.') } else { Write-Output ('Existing HOSACO queue reused with its name, port, processor and datatype preserved: ' + $printer + ' [' + $port + ']') }; " +
                "} else { " +
                "  if (!(Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $port -ErrorAction Stop }; " +
                "  Add-Printer -Name $printer -DriverName $driver -PortName $port -PrintProcessor 'WinPrint' -Datatype $datatype -ErrorAction Stop; " +
                "  $q=Get-Printer -Name $printer -ErrorAction Stop; " +
                "  Write-Output ('New independent HOSACO queue created: ' + $printer + ' [' + $port + ']'); " +
                "}; " +
                "if ($q.DriverName -ne $driver -or $q.PortName -ne $port -or $q.PrintProcessor -ne 'WinPrint' -or $q.Datatype -ne $datatype) { throw ('Queue verification failed. Expected datatype=' + $datatype + '; actual=' + $q.Datatype); }; " +
                "$q | Format-List Name,DriverName,PortName,PrintProcessor,Datatype | Out-String | Write-Output";
            installStage = fa ? "ثبت درایور چاپ و ایجاد یا شناسایی صف HOSACO" : "registering the printer driver and creating or verifying the HOSACO queue";
            var registered = await RunPowerShell(script);
            if (registered.ExitCode != 0)
                throw new InvalidOperationException(CleanCommandOutput(registered.Output, fa));
            if (ciForcePackageFallback)
            {
                var injectedErrors = new[]
                {
                    "CI_INJECTED_ERROR_INVALID_NAME: forcing the Driver Store INF fallback path",
                    "CI_INJECTED_ERROR_INVALID_NAME: forcing the published-INF retry fallback path"
                };
                foreach (var marker in injectedErrors)
                {
                    if (!registered.Output.Contains(marker, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("The forced CI fallback did not emit the expected injected-error marker: " + marker);
                    WriteLog(marker);
                }
            }
            if (registered.Output.Contains("Add-PrinterDriver fallback mode: UPDATE_EXISTING", StringComparison.OrdinalIgnoreCase))
                WriteLog(fa
                    ? "Add-PrinterDriver fallback mode: UPDATE_EXISTING — درایور قدیمی HOSACO بدون حذف صف به‌روزرسانی شد و فایل‌های ثبت‌شده کنترل شدند."
                    : "Add-PrinterDriver fallback mode: UPDATE_EXISTING — an existing HOSACO driver was refreshed without removing its queue; registered files were verified.");
            if (registered.Output.Contains("Add-PrinterDriver fallback succeeded", StringComparison.OrdinalIgnoreCase))
                WriteLog(fa
                    ? "مسیر جایگزین Add-PrinterDriver اجرا شد؛ تطبیق SHA-256 فایل‌های درایور نیز موفق بود."
                    : "Add-PrinterDriver fallback registered and verified; installed driver-file SHA-256 checks passed.");
            else if (registered.Output.Contains("InstallPrinterDriverFromPackage returned S_OK", StringComparison.OrdinalIgnoreCase))
                WriteLog(fa ? "ثبت مستقیم بستهٔ درایور توسط Windows موفق شد." : "Windows InstallPrinterDriverFromPackage registered the driver successfully.");
            var reusedQueue = registered.Output.Contains("Existing HOSACO queue reused", StringComparison.OrdinalIgnoreCase);
            var selectedPortApplied = registered.Output.Contains("selected port explicitly applied and verified", StringComparison.OrdinalIgnoreCase);
            WriteLog(reusedQueue
                ? selectedPortApplied
                    ? (fa ? "پورت انتخاب‌شدهٔ شما روی صف HOSACO اعمال و دوباره بررسی شد؛ سایر تنظیمات صف حفظ شدند." : "The explicitly selected port was applied and verified on the existing HOSACO queue; other queue settings were preserved.")
                    : (fa ? "صف موجود HOSACO با نام، پورت و تنظیمات صف حفظ شد؛ بستهٔ درایور به‌روزرسانی شد." : "Existing HOSACO queue reused; its name, port and queue settings were preserved while the driver package was updated.")
                : (fa ? "صف مستقل HOSACO ایجاد شد." : "Independent HOSACO queue created."));

            installStage = fa ? "بازخوانی تنظیمات پایهٔ Control Center" : "reloading Control Center defaults";
            LoadSettings();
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
              "1) همهٔ پورت‌های COM شناسایی‌شده در فهرست قابل انتخاب هستند.\n" +
              "2) برای تشخیص خودکار، دکمهٔ «تشخیص خودکار» را بزنید؛ برنامه ابتدا پورت صف HOSACO و سپس مبدل‌های USB به سریال شناخته‌شده را بررسی می‌کند.\n" +
              "3) اگر چند مبدل یا چند پورت مشابه وجود داشته باشد، پورت صحیح را دستی انتخاب کنید.\n" +
              "4) برای تنظیم سرعت و Flow Control، از Printer Properties > Ports > Configure Port استفاده کنید.\n\n" +
              "تشخیص خودکار فقط از اطلاعات ویندوز و شناسهٔ مبدل استفاده می‌کند؛ پورت را باز نمی‌کند و فرمانی به دستگاه نمی‌فرستد. بنابراین شناسایی مبدل به‌تنهایی اثبات ارتباط با خود پلاتر نیست."
            : "HC-630 serial connection:\n\n" +
              "1) Every COM port reported by Windows is listed and selectable.\n" +
              "2) Select Auto-detect to check the existing HOSACO queue first, then known USB-to-serial adapters.\n" +
              "3) When multiple adapters or ports are present, choose the one connected to the plotter manually.\n" +
              "4) Configure baud rate and flow control in Printer Properties > Ports > Configure Port.\n\n" +
              "Auto-detection uses Windows device and adapter metadata only. It does not open the port or send commands, so detecting an adapter does not prove communication with the plotter.";
        MessageBox.Show(this, message, fa ? "راهنمای پورت سریال" : "Serial port guide",
            MessageBoxButtons.OK, MessageBoxIcon.Information);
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

    private static bool IsComPortName(string? port)
    {
        var value = port?.Trim() ?? "";
        return value.StartsWith("COM", StringComparison.OrdinalIgnoreCase) &&
               int.TryParse(value.AsSpan(3), NumberStyles.None, CultureInfo.InvariantCulture, out var number) &&
               number > 0;
    }

    private string GetSelectedPortName() =>
        (ports.Text ?? ports.SelectedItem?.ToString() ?? "").Trim().ToUpperInvariant();

    private static string[] NormalizeComPortCandidates(IEnumerable<string?> candidates)
    {
        var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var raw in candidates)
        {
            if (string.IsNullOrWhiteSpace(raw)) continue;
            var value = raw.Trim().TrimEnd(':').ToUpperInvariant();
            if (IsComPortName(value))
            {
                found.Add(value);
                continue;
            }

            var match = Regex.Match(value, @"\((COM\d+)\)", RegexOptions.IgnoreCase);
            if (match.Success) found.Add(match.Groups[1].Value.ToUpperInvariant());
        }

        return found
            .OrderBy(port => int.TryParse(port.AsSpan(3), NumberStyles.None, CultureInfo.InvariantCulture, out var number) ? number : int.MaxValue)
            .ThenBy(port => port, StringComparer.OrdinalIgnoreCase)
            .ToArray();
    }

    private static string[] GetAvailableComPorts()
    {
        var candidates = new List<string>();

        try { candidates.AddRange(SerialPort.GetPortNames()); }
        catch { }

        try
        {
            using var serialMap = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DEVICEMAP\SERIALCOMM", writable: false);
            if (serialMap != null)
                foreach (var valueName in serialMap.GetValueNames())
                    candidates.Add(serialMap.GetValue(valueName)?.ToString() ?? "");
        }
        catch { }

        try
        {
            using var searcher = new ManagementObjectSearcher("SELECT DeviceID FROM Win32_SerialPort");
            foreach (ManagementObject device in searcher.Get())
            {
                try { candidates.Add(device["DeviceID"]?.ToString() ?? ""); }
                finally { device.Dispose(); }
            }
        }
        catch { }

        try
        {
            using var searcher = new ManagementObjectSearcher(
                "SELECT Name FROM Win32_PnPEntity WHERE Name LIKE '%(COM%'");
            foreach (ManagementObject device in searcher.Get())
            {
                try { candidates.Add(device["Name"]?.ToString() ?? ""); }
                finally { device.Dispose(); }
            }
        }
        catch { }

        return NormalizeComPortCandidates(candidates);
    }

    private static bool IsValidPort(string? port)
    {
        // Do not make Windows enumeration a gate for selecting a COM number.
        // Auto-detect still uses GetAvailableComPorts() and PnP metadata only.
        // The selected COM port is opened by the print pipeline only when a job is sent.
        return IsComPortName(port);
    }

    private static void AddCertificate(StoreName name, X509Certificate2 cert)
    {
        using var store = new X509Store(name, StoreLocation.LocalMachine);
        store.Open(OpenFlags.ReadWrite);
        if (store.Certificates.Find(X509FindType.FindByThumbprint, cert.Thumbprint, false).Count == 0)
            store.Add(cert);
    }

    private bool LaunchElevated(string mode, string port, bool trustConsentConfirmed = false, bool captureFile = false,
        decimal? widthMm = null, decimal? lengthMm = null, string? material = null, bool? mirror = null)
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
            if (widthMm.HasValue && lengthMm.HasValue && material != null && mirror.HasValue)
            {
                start.ArgumentList.Add("--media-width");
                start.ArgumentList.Add(widthMm.Value.ToString("0", CultureInfo.InvariantCulture));
                start.ArgumentList.Add("--media-length");
                start.ArgumentList.Add(lengthMm.Value.ToString("0", CultureInfo.InvariantCulture));
                start.ArgumentList.Add("--material");
                start.ArgumentList.Add(material);
                start.ArgumentList.Add("--mirror");
                start.ArgumentList.Add(mirror.Value ? "1" : "0");
            }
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

    private void WriteLog(string value) => WriteLog(value, value);

    private void WriteLog(string english, string persian)
    {
        if (InvokeRequired)
        {
            BeginInvoke(new Action(() => WriteLog(english, persian)));
            return;
        }

        english = english?.Trim() ?? string.Empty;
        persian = persian?.Trim() ?? string.Empty;
        if (string.IsNullOrWhiteSpace(english) && string.IsNullOrWhiteSpace(persian))
            return;

        var timestamp = DateTime.Now;
        logHistory.Add((timestamp, english, persian));
        if (logHistory.Count > 500)
            logHistory.RemoveAt(0);

        var line = $"[{timestamp:HH:mm:ss}] {(fa ? persian : english)}{Environment.NewLine}";
        log.AppendText(line);
        if (ciInstallTestMode)
        {
            try { File.AppendAllText(Path.Combine(AppContext.BaseDirectory, "ci-install-test.log"), line); }
            catch { }
        }
    }

    private void RefreshLogLanguage()
    {
        if (InvokeRequired)
        {
            BeginInvoke(new Action(RefreshLogLanguage));
            return;
        }

        log.SuspendLayout();
        try
        {
            log.Clear();
            foreach (var entry in logHistory)
            {
                var message = fa ? entry.Persian : entry.English;
                log.AppendText($"[{entry.Timestamp:HH:mm:ss}] {message}{Environment.NewLine}");
            }
        }
        finally
        {
            log.ResumeLayout();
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

