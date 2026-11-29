using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Ports;
using System.Linq;
using System.Security.Cryptography.X509Certificates;
using System.Security.Principal;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace Hosaco.ControlCenter;

internal sealed class MainForm : Form
{
    private const string PenCommand = "\r\n;IN;PA0,0;PU1000,1000;PD2600,1000,2600,2600,1000,2600,1000,1000;PU0,0;!PG;";
    private readonly Label packageInfo = new(), status = new(), portLabel = new();
    private readonly TextBox log = new();
    private readonly ComboBox ports = new();
    private readonly CheckBox trust = new(), blade = new(), paper = new(), online = new();
    private readonly Button language = new(), inspect = new(), stage = new(), refresh = new(), send = new();
    private readonly GroupBox packageGroup = new(), testGroup = new();
    private bool fa, busy;
    private string packageText = "";

    public MainForm(string[] args)
    {
        Text = "HOSACO HC-630 Control Center";
        StartPosition = FormStartPosition.CenterScreen;
        MinimumSize = new Size(740, 620);
        Size = new Size(860, 700);
        Font = new Font("Segoe UI", 9F);
        var root = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoScroll = true, Padding = new Padding(16) };
        Controls.Add(root);

        var header = new FlowLayoutPanel { Width = 800, Height = 55, WrapContents = false };
        header.Controls.Add(new Label { Text = "HOSACO HC-630", Font = new Font("Segoe UI", 19, FontStyle.Bold), AutoSize = true, ForeColor = Color.FromArgb(24, 53, 82), Margin = new Padding(0, 5, 28, 0) });
        language.AutoSize = true; language.Click += (_, _) => { fa = !fa; Translate(); }; header.Controls.Add(language); root.Controls.Add(header);

        status.AutoSize = true; status.Width = 780; status.Padding = new Padding(10); status.BackColor = Color.FromArgb(231, 240, 248); root.Controls.Add(status);
        SetupGroup(packageGroup, "Driver package", 800, 150, root);
        packageInfo.AutoSize = true; packageInfo.Width = 760; Add(packageGroup, packageInfo);
        trust.AutoSize = true; Add(packageGroup, trust);
        inspect.AutoSize = true; inspect.Click += (_, _) => CheckPackage(true); Add(packageGroup, inspect);
        stage.AutoSize = true; stage.Click += async (_, _) => await RequestStage(); Add(packageGroup, stage);

        SetupGroup(testGroup, "Hardware pen test", 800, 235, root);
        portLabel.AutoSize = true; Add(testGroup, portLabel);
        ports.DropDownStyle = ComboBoxStyle.DropDownList; ports.Width = 150; Add(testGroup, ports);
        refresh.AutoSize = true; refresh.Click += (_, _) => RefreshPorts(); Add(testGroup, refresh);
        foreach (var check in new[] { blade, paper, online }) { check.AutoSize = true; Add(testGroup, check); }
        send.AutoSize = true; send.Click += async (_, _) => await SendTest(); Add(testGroup, send);

        var logGroup = new GroupBox { Text = "Activity log", Width = 800, Height = 170, Padding = new Padding(10), Margin = new Padding(0, 10, 0, 0) };
        var logPanel = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false, Padding = new Padding(5) };
        log.Size = new Size(760, 125); log.Multiline = true; log.ReadOnly = true; log.ScrollBars = ScrollBars.Vertical; log.Font = new Font("Consolas", 9F);
        logPanel.Controls.Add(log); logGroup.Controls.Add(logPanel); root.Controls.Add(logGroup);

        var note = new Label { Name = "limitations", AutoSize = true, MaximumSize = new Size(790, 0), ForeColor = Color.FromArgb(105, 83, 54), Padding = new Padding(4, 10, 4, 8) };
        root.Controls.Add(note);
        Translate(); RefreshPorts(); CheckPackage(false);
        Shown += async (_, _) => { if (args.Contains("--stage", StringComparer.OrdinalIgnoreCase)) await StagePackage(); };
    }

    private static void SetupGroup(GroupBox group, string title, int width, int height, FlowLayoutPanel root)
    {
        group.Text = title; group.Width = width; group.Height = height; group.Padding = new Padding(10); group.Margin = new Padding(0, 10, 0, 0);
        group.Controls.Clear();
        group.Controls.Add(new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoScroll = true, Padding = new Padding(5) });
        root.Controls.Add(group);
    }

    private static void Add(GroupBox group, Control control) => ((FlowLayoutPanel)group.Controls[0]).Controls.Add(control);

    private void Translate()
    {
        RightToLeft = fa ? RightToLeft.Yes : RightToLeft.No;
        RightToLeftLayout = fa;
        packageGroup.Text = fa ? "بسته درایور" : "Driver package";
        testGroup.Text = fa ? "آزمون قلم دستگاه" : "Hardware pen test";
        language.Text = fa ? "English" : "فارسی";
        inspect.Text = fa ? "بررسی بسته" : "Inspect package";
        stage.Text = fa ? "نصب درایور و ایجاد صف چاپگر" : "Install driver and create printer queue";
        trust.Text = fa ? "اعتماد به گواهی آزمایشی خودامضا (فقط تست؛ غیر WHQL)" : "Trust self-signed test certificate (test only; not WHQL)";
        portLabel.Text = fa ? "پورت دستگاه:" : "Device COM port:";
        refresh.Text = fa ? "به‌روزرسانی پورت‌ها" : "Refresh ports";
        blade.Text = fa ? "تیغه خارج شده و قلم نصب است" : "Blade removed; pen installed";
        paper.Text = fa ? "کاغذ ثابت و مسیر حرکت هد خالی است" : "Paper secured; head travel area clear";
        online.Text = fa ? "دستگاه روشن و ONLINE است" : "Plotter powered on and ONLINE";
        send.Text = fa ? "ارسال تست قلم ۴۰×۴۰ میلی‌متر" : "Send 40 x 40 mm pen test";
        status.Text = fa ? "آماده — هنوز فرمانی ارسال نشده است." : "Ready — no plotter command has been sent.";
        packageInfo.Text = packageText;
        var note = Controls.Find("limitations", true).FirstOrDefault();
        if (note != null) note.Text = fa
            ? "این برنامه بسته را ثبت می‌کند، درایور چاپ را به ویندوز معرفی و صف چاپگر را روی پورت COM انتخابی می‌سازد. فیلتر فعلی فقط مسیرهای برداری XPS را پردازش می‌کند؛ متن و تصاویر رستری هنوز پشتیبانی نمی‌شوند."
            : "This utility stages the package, registers the printer driver with Windows, and creates a queue on the selected COM port. The current filter supports vector XPS paths only; text and raster images are not yet supported.";
    }

    private void RefreshPorts()
    {
        var previous = ports.SelectedItem?.ToString();
        var found = SerialPort.GetPortNames().OrderBy(x => x, StringComparer.OrdinalIgnoreCase).ToArray();
        ports.Items.Clear(); foreach (var value in found) ports.Items.Add(value);
        if (previous != null && ports.Items.Contains(previous)) ports.SelectedItem = previous;
        else if (ports.Items.Contains("COM7")) ports.SelectedItem = "COM7";
        else if (ports.Items.Count > 0) ports.SelectedIndex = 0;
        WriteLog((fa ? "پورت‌ها: " : "COM ports: ") + (found.Length == 0 ? "none" : string.Join(", ", found)));
    }

    private bool CheckPackage(bool showLog)
    {
        var dir = AppContext.BaseDirectory;
        var names = new[] { "HOSACO-HC630.inf", "HOSACO-HC630.cat", "HOSACO-HC630-TestSigning.cer", "HOSACO-HC630.gpd", "HOSACO-HC630-manifest.ini", "HOSACO-HC630-pipelineconfig.xml" };
        var missing = names.Where(x => !File.Exists(Path.Combine(dir, x))).ToList();
        if (!File.Exists(Path.Combine(dir, "amd64", "HOSACOFilter.dll"))) missing.Add("amd64/HOSACOFilter.dll");
        if (missing.Count != 0)
        {
            packageInfo.ForeColor = Color.Firebrick;
            packageText = (fa ? "فایل‌های مفقود: " : "Missing files: ") + string.Join(", ", missing);
            packageInfo.Text = packageText; stage.Enabled = false;
            if (showLog) WriteLog(packageText);
            return false;
        }
        var inf = File.ReadAllText(Path.Combine(dir, "HOSACO-HC630.inf"));
        var match = Regex.Match(inf, @"DriverVer\s*=\s*[^,]+,\s*([0-9.]+)", RegexOptions.IgnoreCase);
        packageInfo.ForeColor = Color.DarkGreen;
        packageText = (fa ? "بسته کامل است · نسخه " : "Package complete · version ") + (match.Success ? match.Groups[1].Value : "unknown");
        packageInfo.Text = packageText; stage.Enabled = true;
        if (showLog) WriteLog(packageText);
        return true;
    }

    private async Task RequestStage()
    {
        if (busy || !CheckPackage(true)) return;
        if (ports.SelectedItem == null)
        {
            MessageBox.Show(this, fa ? "ابتدا پورت COM دستگاه را انتخاب کنید." : "Select the plotter COM port first.");
            return;
        }
        if (!trust.Checked)
        {
            MessageBox.Show(this, fa ? "برای اعتماد به گواهی آزمایشی، ابتدا کادر مربوط را علامت بزنید." : "Check the test-certificate consent box first.");
            return;
        }
        var prompt = fa
            ? "گواهی تست مورد اعتماد می‌شود، درایور در ویندوز ثبت و صف چاپگر روی پورت انتخابی ساخته می‌شود. هنوز فرمانی به دستگاه ارسال نمی‌شود. ادامه؟"
            : "The test certificate will be trusted, the driver registered in Windows, and a printer queue created on the selected COM port. No plotter command will be sent.";
        if (MessageBox.Show(this, prompt, "Test package", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) return;
        if (!IsAdmin())
        {
            try
            {
                var start = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = true, Verb = "runas" };
                start.ArgumentList.Add("--stage"); Process.Start(start);
                SetStatus(fa ? "درخواست دسترسی مدیر ارسال شد." : "Administrator approval requested.");
            }
            catch (System.ComponentModel.Win32Exception ex) when (ex.NativeErrorCode == 1223) { SetStatus(fa ? "درخواست لغو شد." : "Elevation cancelled."); }
            catch (Exception ex) { ShowError(ex); }
            return;
        }
        await StagePackage();
    }

    private async Task StagePackage()
    {
        if (busy) return;
        busy = true; stage.Enabled = false;
        try
        {
            if (!CheckPackage(false)) throw new FileNotFoundException("Driver package is incomplete.");
            if (!IsAdmin()) throw new InvalidOperationException("Administrator rights are required.");
            using var cert = new X509Certificate2(Path.Combine(AppContext.BaseDirectory, "HOSACO-HC630-TestSigning.cer"));
            if (cert.HasPrivateKey || cert.Subject != cert.Issuer) throw new InvalidDataException("Unexpected public test certificate.");
            AddCertificate(StoreName.Root, cert); AddCertificate(StoreName.TrustedPublisher, cert);
            WriteLog(fa ? "گواهی تست به مخازن محلی اضافه شد." : "Test certificate added to local trust stores.");
            SetStatus(fa ? "در حال ثبت بسته در Driver Store..." : "Staging package in Driver Store...");
            using var proc = new Process();
            proc.StartInfo = new ProcessStartInfo("pnputil.exe") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            proc.StartInfo.ArgumentList.Add("/add-driver");
            proc.StartInfo.ArgumentList.Add(Path.Combine(AppContext.BaseDirectory, "HOSACO-HC630.inf"));
            proc.StartInfo.ArgumentList.Add("/install");
            if (!proc.Start()) throw new InvalidOperationException("Could not start pnputil.");
            var stdout = proc.StandardOutput.ReadToEndAsync(); var stderr = proc.StandardError.ReadToEndAsync();
            await proc.WaitForExitAsync();
            var output = (await stdout) + Environment.NewLine + (await stderr);
            WriteLog(output);
            if (proc.ExitCode != 0) throw new InvalidOperationException("pnputil failed: " + output);
            var published = Regex.Match(output, @"Published Name:\s*(oem\d+\.inf)", RegexOptions.IgnoreCase);
            if (!published.Success)
                throw new InvalidOperationException("Package was staged, but pnputil did not return its published oem INF name. Driver registration was not attempted. Output: " + output);
            var com = ports.SelectedItem?.ToString() ?? throw new InvalidOperationException("No COM port selected.");
            if (!Regex.IsMatch(com, @"^COM\d+$", RegexOptions.IgnoreCase)) throw new InvalidOperationException("Invalid COM port name.");
            var portName = com + ":";
            var ps = "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue'; " +
                "$driver='HOSACO HC-630 Plotter'; " +
                "$inf=Join-Path $env:windir ('INF\\' + '" + published.Groups[1].Value + "'); " +
                "$port='" + portName + "'; " +
                "if (!(Test-Path -LiteralPath $inf)) { throw ('Driver Store INF not found: ' + $inf) }; " +
                "if (!(Get-PrinterDriver -Name $driver -ErrorAction SilentlyContinue)) { Add-PrinterDriver -Name $driver -InfPath $inf -PrinterEnvironment 'Windows x64' -ErrorAction Stop }; " +
                "Write-Output '=== DRIVER DETAILS ==='; Get-PrinterDriver -Name $driver | Format-List * | Out-String | Write-Output; " +
                "if (!(Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $port -ErrorAction Stop }; " +
                "Write-Output '=== PORT DETAILS ==='; Get-PrinterPort -Name $port | Format-List * | Out-String | Write-Output; " +
                "try { if (!(Get-Printer -Name 'HOSACO HC-630' -ErrorAction SilentlyContinue)) { Add-Printer -Name 'HOSACO HC-630' -DriverName $driver -PortName $port -ErrorAction Stop }; Get-Printer -Name 'HOSACO HC-630' | Format-List Name,DriverName,PortName | Out-String | Write-Output } " +
                "catch { Write-Output '=== ADD-PRINTER EXCEPTION ==='; ($_ | Format-List * -Force | Out-String) | Write-Output; " +
                "foreach ($ln in @('Microsoft-Windows-PrintService/Admin','Microsoft-Windows-PrintService/Operational')) { " +
                "Write-Output ('=== EVENT LOG: ' + $ln + ' ==='); try { Get-WinEvent -FilterHashtable @{LogName=$ln; StartTime=(Get-Date).AddMinutes(-15)} -MaxEvents 30 -ErrorAction Stop | Where-Object {$_.LevelDisplayName -in @('Error','Warning')} | Select-Object TimeCreated,Id,LevelDisplayName,Message | Format-List | Out-String | Write-Output } catch { Write-Output ('Event log unavailable: ' + $_.Exception.Message) } }; " +
                "Write-Output '=== SETUPAPI DRIVER INSTALL ENTRIES ==='; try { Select-String -Path (Join-Path $env:windir 'INF\\setupapi.dev.log') -SimpleMatch -Pattern '" + published.Groups[1].Value + "' -Context 2,5 | Select-Object -Last 12 | Out-String | Write-Output } catch { Write-Output $_.Exception.Message }; throw }";
            var encoded = Convert.ToBase64String(System.Text.Encoding.Unicode.GetBytes(ps));
            using var reg = new Process();
            reg.StartInfo = new ProcessStartInfo("powershell.exe") { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            reg.StartInfo.ArgumentList.Add("-NoLogo"); reg.StartInfo.ArgumentList.Add("-NoProfile"); reg.StartInfo.ArgumentList.Add("-NonInteractive"); reg.StartInfo.ArgumentList.Add("-OutputFormat"); reg.StartInfo.ArgumentList.Add("Text");
            reg.StartInfo.ArgumentList.Add("-ExecutionPolicy"); reg.StartInfo.ArgumentList.Add("Bypass");
            reg.StartInfo.ArgumentList.Add("-EncodedCommand"); reg.StartInfo.ArgumentList.Add(encoded);
            if (!reg.Start()) throw new InvalidOperationException("Could not start printer registration.");
            var regOut = reg.StandardOutput.ReadToEndAsync(); var regErr = reg.StandardError.ReadToEndAsync();
            await reg.WaitForExitAsync();
            var regText = (await regOut) + Environment.NewLine + (await regErr);
            WriteLog(regText);
            if (reg.ExitCode != 0) throw new InvalidOperationException("Driver registration / printer queue creation failed. " + regText);
            SetStatus(fa ? "درایور ثبت و صف چاپگر ایجاد شد. آماده تست چاپ واقعی است." : "Driver registered and printer queue created. Ready for a real print test.");
            MessageBox.Show(this, fa ? "صف چاپگر HOSACO HC-630 ایجاد شد. هنوز یک طرح آزمایشی کوچک ارسال کنید." : "HOSACO HC-630 queue created. Send a small vector test job next.", "Completed");
        }
        catch (Exception ex) { ShowError(ex); }
        finally { busy = false; stage.Enabled = true; }
    }

    private static void AddCertificate(StoreName name, X509Certificate2 cert)
    {
        using var store = new X509Store(name, StoreLocation.LocalMachine);
        store.Open(OpenFlags.ReadWrite);
        if (store.Certificates.Find(X509FindType.FindByThumbprint, cert.Thumbprint, false).Count == 0) store.Add(cert);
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
        if (string.IsNullOrWhiteSpace(selected)) { MessageBox.Show(this, fa ? "ابتدا پورت COM را انتخاب کنید." : "Select a COM port first."); return; }
        var prompt = fa
            ? $"مربع ۴۰×۴۰ میلی‌متر از مبدأ ۲۵،۲۵ روی {selected} فرستاده می‌شود. فقط با قلم نصب‌شده ادامه دهید. ارسال؟"
            : $"Send the 40 x 40 mm square from 25,25 mm to {selected}? Continue only with a pen installed.";
        if (MessageBox.Show(this, prompt, "Final send confirmation", MessageBoxButtons.YesNo, MessageBoxIcon.Warning) != DialogResult.Yes) return;
        busy = true; send.Enabled = false;
        try
        {
            SetStatus(fa ? "در حال ارسال فرمان..." : "Sending command...");
            await Task.Run(() =>
            {
                using var serial = new SerialPort(selected, 9600, Parity.None, 8, StopBits.One)
                {
                    Handshake = Handshake.XOnXOff, DtrEnable = false, RtsEnable = false, WriteTimeout = 5000
                };
                serial.Open(); serial.Write(PenCommand); serial.BaseStream.Flush();
            });
            SetStatus(fa ? "فرمان ارسال شد؛ حرکت دستگاه را زیر نظر بگیرید." : "Command sent; supervise plotter movement.");
        }
        catch (Exception ex) { ShowError(ex); }
        finally { busy = false; send.Enabled = true; }
    }

    private static bool IsAdmin()
    {
        using var id = WindowsIdentity.GetCurrent();
        return new WindowsPrincipal(id).IsInRole(WindowsBuiltInRole.Administrator);
    }
    private void WriteLog(string value)
    {
        if (InvokeRequired) { BeginInvoke(new Action(() => WriteLog(value))); return; }
        if (!string.IsNullOrWhiteSpace(value)) log.AppendText($"[{DateTime.Now:HH:mm:ss}] {value.Trim()}{Environment.NewLine}");
    }
    private void SetStatus(string value) { status.Text = value; WriteLog(value); }
    private void ShowError(Exception ex)
    {
        SetStatus((fa ? "خطا: " : "Error: ") + ex.Message);
        WriteLog(ex.ToString()); MessageBox.Show(this, ex.Message, "Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}