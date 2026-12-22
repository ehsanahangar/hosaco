using System;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Threading;
using System.Xml;
using System.Xml.Linq;
using System.Drawing.Printing;
using DrawingColor = System.Drawing.Color;
using DrawingPen = System.Drawing.Pen;
using System.Printing;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Xps;
using System.Windows.Xps.Packaging;


if (args.Length == 3 && args[0].Equals("--printticket-core-api-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => RunPrintTicketCoreApiSmoke(args[1], args[2]));
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("PrintTicket core API A/B smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if ((args.Length == 3 || args.Length == 4) && args[0].Equals("--printticket-api-diagnostics", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        var scopePrefix = args.Length == 4 ? args[3] : "Job";
        if (scopePrefix != "Job" && scopePrefix != "Page")
            throw new ArgumentException("Optional scope prefix must be 'Job' or 'Page'.");
        RunSta(() => RunPrintTicketApiDiagnostics(args[1], args[2], scopePrefix));
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("PrintTicket API diagnostics: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 2 && args[0].Equals("--gdi-control-only", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        PrintGdiStartDocControl(args[1]);
        Console.WriteLine("GDI control-only: PASS");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("GDI control-only: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if ((args.Length == 3 || args.Length == 5) &&
    args[0].Equals("--gdi-vector-smoke", StringComparison.OrdinalIgnoreCase))
{
    int? customWidth = null;
    int? customHeight = null;
    if (args.Length == 5)
    {
        if (!int.TryParse(args[3], out var width) ||
            !int.TryParse(args[4], out var height) ||
            width <= 0 || height <= 0)
        {
            Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-vector-smoke <printer-queue> <capture-file> [width-hundredths-inch height-hundredths-inch]");
            return 2;
        }
        customWidth = width;
        customHeight = height;
    }

    try
    {
        RunGdiVectorFilePortSmoke(args[1], args[2], customWidth, customHeight);
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("GDI vector File-Port diagnostic: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if ((args.Length == 3 || args.Length == 5) &&
    (args[0].Equals("--gdi-native-pdl-smoke", StringComparison.OrdinalIgnoreCase) ||
     args[0].Equals("--gdi-native-pdl-smoke-legacy", StringComparison.OrdinalIgnoreCase)))
{
    // The legacy switch is used only by the V1.3.1.x UI-upgrade regression.
    // Current driver-package tests require the relative current-head PDL contract.
    var requireCurrentHeadOrigin =
        !args[0].Equals("--gdi-native-pdl-smoke-legacy", StringComparison.OrdinalIgnoreCase);
    int? customWidth = null;
    int? customHeight = null;
    if (args.Length == 5)
    {
        if (!int.TryParse(args[3], out var width) ||
            !int.TryParse(args[4], out var height) ||
            width <= 0 || height <= 0)
        {
            Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-native-pdl-smoke <queue> <capture> [width-hundredths-inch height-hundredths-inch]");
            return 2;
        }
        customWidth = width;
        customHeight = height;
    }
    try
    {
        RunNativeGdiVectorFilePortSmoke(args[1], args[2], requireCurrentHeadOrigin, customWidth, customHeight);
        Console.WriteLine("Native Win32 GDI HC-630 PDL: PASS (" +
            new FileInfo(args[2]).Length + " bytes; " +
            (customWidth.HasValue ? customWidth.Value + " x " + customHeight!.Value + " hundredths-inch; " : "") +
            (requireCurrentHeadOrigin ? "current-head relative" : "legacy absolute") +
            " HP-GL contract verified).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("Native Win32 GDI HC-630 PDL: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 7 && args[0].Equals("--gdi-native-offset-smoke", StringComparison.OrdinalIgnoreCase))
{
    if (!int.TryParse(args[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out var mediaWidthMm) ||
        !int.TryParse(args[4], NumberStyles.Integer, CultureInfo.InvariantCulture, out var mediaLengthMm) ||
        !int.TryParse(args[5], NumberStyles.Integer, CultureInfo.InvariantCulture, out var offsetXmm) ||
        !int.TryParse(args[6], NumberStyles.Integer, CultureInfo.InvariantCulture, out var offsetYmm) ||
        mediaWidthMm < 30 || mediaWidthMm > 630 ||
        mediaLengthMm < 30 || mediaLengthMm > 4980 ||
        offsetXmm < -1000 || offsetXmm > 1000 ||
        offsetYmm < -1000 || offsetYmm > 1000)
    {
        Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-native-offset-smoke <queue> <capture-file> <media-width-mm> <feed-length-mm> <offset-x-mm> <offset-y-mm>");
        return 2;
    }

    try
    {
        RunNativeGdiOffsetFilePortSmoke(args[1], args[2], mediaWidthMm, mediaLengthMm, offsetXmm, offsetYmm);
        Console.WriteLine("Native Win32 GDI Job DEVMODE offsets: PASS (" +
            mediaWidthMm + "x" + mediaLengthMm + " mm; offset " +
            offsetXmm + "," + offsetYmm + " mm; exact PDL translation verified).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("Native Win32 GDI Job DEVMODE offsets: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--wpf-xps-only-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => PrintWpfVector(args[1], args[2]));
        VerifyPdl(args[2], "WPF/XPS");
        VerifyWpfXpsShapeCoverage(args[2]);
        Console.WriteLine("WPF/XPS vector HC-630 PDL: PASS (" + new FileInfo(args[2]).Length + " bytes; XPS-only RAW queue).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("WPF/XPS vector HC-630 PDL: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--wpf-xps-shapes-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => PrintWpfXpsShapes(args[1], args[2]));
        VerifyPdl(args[2], "WPF/XPS square and ellipse geometry");
        VerifyWpfXpsShapeCoverage(args[2]);
        Console.WriteLine("PASS: native XPS Path ellipse, square and split duplicate edge produced a unique HP-GL contour.");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("WPF/XPS square/ellipse geometry smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 7 && args[0].Equals("--wpf-printticket-layout-smoke", StringComparison.OrdinalIgnoreCase))
{
    if (!int.TryParse(args[3], NumberStyles.Integer, CultureInfo.InvariantCulture, out var mediaWidthMm) ||
        !int.TryParse(args[4], NumberStyles.Integer, CultureInfo.InvariantCulture, out var mediaLengthMm) ||
        !int.TryParse(args[5], NumberStyles.Integer, CultureInfo.InvariantCulture, out var offsetXmm) ||
        !int.TryParse(args[6], NumberStyles.Integer, CultureInfo.InvariantCulture, out var offsetYmm) ||
        mediaWidthMm < 30 || mediaWidthMm > 630 ||
        mediaLengthMm < 30 || mediaLengthMm > 4980 ||
        offsetXmm < -1000 || offsetXmm > 1000 ||
        offsetYmm < -1000 || offsetYmm > 1000)
    {
        Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --wpf-printticket-layout-smoke <queue> <capture-file> <media-width-mm> <feed-length-mm> <offset-x-mm> <offset-y-mm>");
        return 2;
    }

    try
    {
        RunSta(() => PrintWpfPrintTicketLayoutSmoke(
            args[1], args[2], mediaWidthMm, mediaLengthMm, offsetXmm, offsetYmm));
        VerifyPdl(args[2], "WPF/XPS Job PrintTicket media and offsets");
        Console.WriteLine("WPF/XPS Job PrintTicket layout: PASS (" +
            mediaWidthMm + "x" + mediaLengthMm + " mm; offset " +
            offsetXmm + "," + offsetYmm + " mm; exact HP-GL translation verified).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("WPF/XPS Job PrintTicket layout: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--wpf-filled-clip-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => PrintWpfFilledClipSmoke(args[1], args[2]));
        VerifyPdl(args[2], "WPF/XPS filled-outline Path.Clip");
        Console.WriteLine("WPF/XPS filled-outline Path.Clip: PASS (clip-boundary caps preserved; one 40 mm centerline asserted).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("WPF/XPS filled-outline Path.Clip: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 5 && args[0].Equals("--gdi-native-pdl-mm", StringComparison.OrdinalIgnoreCase))
{
    if (!int.TryParse(args[3], out var customWidthMm) ||
        !int.TryParse(args[4], out var customLengthMm) ||
        customWidthMm < 30 || customWidthMm > 630 ||
        customLengthMm < 30 || customLengthMm > 4980)
    {
        Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-native-pdl-mm <queue> <capture> <width-mm> <feed-length-mm>");
        return 2;
    }
    try
    {
        RunNativeGdiVectorFilePortSmoke(args[1], args[2], true,
            customWidthMm: customWidthMm, customLengthMm: customLengthMm);
        Console.WriteLine("Native Win32 GDI HC-630 custom media: PASS (" +
            customWidthMm + "x" + customLengthMm + " mm; " +
            new FileInfo(args[2]).Length + " bytes; private HOSACO DEVMODE X/Y verified; relative HP-GL contract verified).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("Native Win32 GDI HC-630 custom media: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if ((args.Length == 3 || args.Length == 5) &&
    args[0].Equals("--gdi-pdl-smoke", StringComparison.OrdinalIgnoreCase))
{
    int? customWidth = null;
    int? customHeight = null;
    if (args.Length == 5)
    {
        if (!int.TryParse(args[3], out var width) ||
            !int.TryParse(args[4], out var height) ||
            width <= 0 || height <= 0)
        {
            Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-pdl-smoke <printer-queue> <capture-file> [width-hundredths-inch height-hundredths-inch]");
            return 2;
        }
        customWidth = width;
        customHeight = height;
    }

    try
    {
        RunGdiVectorFilePortSmoke(args[1], args[2], customWidth, customHeight);
        VerifyPdl(args[2], "Win32 GDI HC-630");
        Console.WriteLine("GDI vector HC-630 PDL: PASS (" +
            (customWidth.HasValue ? customWidth.Value + " x " + customHeight!.Value + " hundredths-inch" : "default media") +
            "; " + new FileInfo(args[2]).Length + " bytes; HP-GL markers verified).");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("GDI vector HC-630 PDL: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 4 && args[0].Equals("--gdi-custom-control", StringComparison.OrdinalIgnoreCase))
{
    if (!int.TryParse(args[2], out var customWidth) ||
        !int.TryParse(args[3], out var customHeight) ||
        customWidth <= 0 ||
        customHeight <= 0)
    {
        Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe --gdi-custom-control <printer-queue> <width-hundredths-inch> <height-hundredths-inch>");
        return 2;
    }

    try
    {
        PrintGdiCustomSizeControl(args[1], customWidth, customHeight);
        Console.WriteLine("GDI CUSTOMSIZE control: PASS (" + customWidth + " x " + customHeight + " hundredths of an inch)");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("GDI CUSTOMSIZE control: FAIL (" + customWidth + " x " + customHeight + " hundredths of an inch)");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--pathfigure-segments-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => PrintPathFigureSegmentsSmoke(args[1], args[2]));
        VerifyPdl(args[2], "XPS PathFigure segment collection");
        Console.WriteLine("PASS: direct XPS PathGeometry.Figures/PathFigure/Segments fixture reached the native filter and produced HC-630 PDL.");
        Console.WriteLine("Fixture: " + args[2] + ".pathfigure-fixture.xps");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("XPS PathFigure segment-collection smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--glyphs-embedded-font-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        var glyphJobId = 0;
        RunSta(() => glyphJobId = PrintEmbeddedGlyphsSmoke(args[1], args[2]));
        VerifyGlyphsPdl(args[2], args[1], glyphJobId);
        Console.WriteLine("PASS: embedded-font XPS Glyphs reached the native filter and produced multiple HP-GL vector contours.");
        Console.WriteLine("Fixture: " + args[2] + ".glyphs-fixture.xps");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("XPS embedded-font Glyphs smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--persian-rtl-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        var rtlJobId = 0;
        RunSta(() => rtlJobId = PrintPersianRtlSmoke(args[1], args[2]));
        VerifyPersianRtlPdl(args[2], args[1], rtlJobId);
        Console.WriteLine("PASS: Persian RTL WPF/XPS text reached the native filter and produced horizontal HC-630 PDL.");
        Console.WriteLine("Fixture: " + args[2] + ".persian-rtl-fixture.xps");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("Persian RTL XPS Glyphs smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 && args[0].Equals("--duplicate-lines-smoke", StringComparison.OrdinalIgnoreCase))
{
    try
    {
        RunSta(() => PrintDuplicateLinesSmoke(args[1], args[2]));
        VerifyPdl(args[2], "XPS duplicate Path line");
        VerifyDuplicateLinePdl(args[2]);
        Console.WriteLine("PASS: two separate identical XPS Path elements reached the native filter and produced exactly one HP-GL pen-down segment.");
        Console.WriteLine("Fixture: " + args[2] + ".duplicate-lines-fixture.xps");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("XPS duplicate-line filter regression: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length == 3 &&
    (args[0].Equals("--pathgeometry-property-smoke", StringComparison.OrdinalIgnoreCase) ||
     args[0].Equals("--pathgeometry-property-smoke-legacy", StringComparison.OrdinalIgnoreCase)))
{
    try
    {
        RunSta(() => PrintPathGeometryPropertySmoke(args[1], args[2]));
        VerifyPdl(args[2], "XPS Path.Data/PathGeometry property-element",
            !args[0].Equals("--pathgeometry-property-smoke-legacy", StringComparison.OrdinalIgnoreCase));
        Console.WriteLine("PASS: direct Path.Data/PathGeometry XPS fixture reached the native filter and produced HC-630 PDL.");
        Console.WriteLine("Fixture: " + args[2] + ".property-fixture.xps");
        return 0;
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("XPS Path.Data/PathGeometry property-element smoke: FAIL");
        Console.Error.WriteLine(ex);
        return 1;
    }
}

if (args.Length != 2 && args.Length != 3 && args.Length != 4)
{
    Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe <hosaco-queue> <capture-file> [generic-gdi-control] [hc630-unidrv-gdi-control] OR --gdi-control-only <printer-queue>");
    return 2;
}

var gdiPassed = false;
var wpfPassed = false;
var genericGdiControlPassed = false;
var hc630UnidrvGdiControlPassed = false;

if (args.Length >= 3 && args[2] != "-")
{
    try
    {
        PrintGdiStartDocControl(args[2]);
        genericGdiControlPassed = true;
        Console.WriteLine("PASS: Win32 GDI control StartDoc on Generic / Text Only queue.");
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("FAIL: Win32 GDI control StartDoc on Generic / Text Only queue.");
        Console.Error.WriteLine(ex);
    }

    Console.WriteLine("Win32 GDI control (Generic / Text Only): " + (genericGdiControlPassed ? "PASS" : "FAIL"));
}
else
{
    Console.WriteLine("Win32 GDI control (Generic / Text Only): NOT RUN");
}

if (args.Length == 4 && args[3] != "-")
{
    try
    {
        PrintGdiStartDocControl(args[3]);
        hc630UnidrvGdiControlPassed = true;
        Console.WriteLine("PASS: Win32 GDI control StartDoc on HC-630 CUSTOMSIZE Unidrv queue.");
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("FAIL: Win32 GDI control StartDoc on HC-630 CUSTOMSIZE Unidrv queue.");
        Console.Error.WriteLine(ex);
    }

    Console.WriteLine("Win32 GDI control (HC-630 CUSTOMSIZE / Unidrv): " + (hc630UnidrvGdiControlPassed ? "PASS" : "FAIL"));
}
else
{
    Console.WriteLine("Win32 GDI control (HC-630 CUSTOMSIZE / Unidrv): NOT RUN");
}

try
{
    // Run Win32 GDI first so that a PrintTicket-provider failure in the
    // separate WPF probe cannot hide the GDI compatibility result.
    PrepareCapturePath(args[1]);
    PrintGdiVector(args[0]);
    VerifyPdl(args[1], "Win32 GDI");
    gdiPassed = true;
}
catch (Exception ex)
{
    Console.Error.WriteLine("FAIL: Win32 GDI vector print pipeline.");
    Console.Error.WriteLine(ex);
}
finally
{
    PreserveCapture(args[1], args[1] + ".gdi.pdl", "Win32 GDI");
}

try
{
    RunSta(() => PrintWpfVector(args[0], args[1]));
    VerifyPdl(args[1], "WPF/XPS");
    VerifyWpfXpsShapeCoverage(args[1]);
    wpfPassed = true;
}
catch (Exception ex)
{
    Console.Error.WriteLine("FAIL: WPF/XPS vector print pipeline.");
    Console.Error.WriteLine(ex);
}
finally
{
    PreserveCapture(args[1], args[1] + ".wpf.pdl", "WPF/XPS");
}

Console.WriteLine("Pipeline results:");
Console.WriteLine("  Win32 GDI: " + (gdiPassed ? "PASS" : "FAIL"));
Console.WriteLine("  WPF/XPS:   " + (wpfPassed ? "PASS" : "FAIL"));

if (!gdiPassed || !wpfPassed)
    return 1;

Console.WriteLine("PASS: WPF/XPS and Win32 GDI vector print jobs both passed through the selected HOSACO print queue.");
Console.WriteLine("Queue: " + args[0]);
Console.WriteLine("No COM port was opened and no plotter movement was sent.");
return 0;


static void RunPrintTicketCoreApiSmoke(string printerName, string outputDirectory)
{
    Directory.CreateDirectory(outputDirectory);
    var report = new StringBuilder();
    IntPtr provider = IntPtr.Zero;
    report.AppendLine("PrintTicket core API smoke (no HOSACO feature assumptions)");
    report.AppendLine("Queue: " + printerName);
    report.AppendLine("Managed thread ID: " + Environment.CurrentManagedThreadId);

    try
    {
        using var server = new LocalPrintServer();
        using var queue = server.GetPrintQueue(printerName);
        queue.Refresh();
        if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
            throw new InvalidOperationException("The selected print queue could not be opened: " + printerName);

        var openHr = NativePrintTicket.PTOpenProvider(printerName, 1, out provider);
        report.AppendLine("PTOpenProvider HRESULT: " + FormatHresult(openHr));
        if (openHr < 0 || provider == IntPtr.Zero)
            throw new COMException("PTOpenProvider failed.", openHr);

        var capabilityStream = CreatePrintTicketComStream(Array.Empty<byte>());
        try
        {
            IntPtr capabilityError = IntPtr.Zero;
            var capabilityHr = NativePrintTicket.PTGetPrintCapabilities(
                provider, null, capabilityStream, out capabilityError);
            var capabilityErrorText = ConsumePrintTicketBstr(capabilityError);
            report.AppendLine("PTGetPrintCapabilities HRESULT: " + FormatHresult(capabilityHr));
            report.AppendLine("PTGetPrintCapabilities error: " + (capabilityErrorText ?? "(null)"));
            var capabilityBytes = ReadPrintTicketComStream(capabilityStream);
            report.AppendLine("PrintCapabilities bytes: " + capabilityBytes.Length);
            if (capabilityBytes.Length > 0)
                File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Core-PrintCapabilities.xml"), capabilityBytes);
            if (capabilityHr < 0 || capabilityBytes.Length == 0)
                throw new COMException("PTGetPrintCapabilities failed or returned an empty stream.", capabilityHr);
        }
        finally
        {
            ReleasePrintTicketComStream(capabilityStream);
        }

        byte[] queueDefaultBytes;
        using (var defaultXml = (queue.DefaultPrintTicket ?? new PrintTicket()).GetXmlStream())
            queueDefaultBytes = defaultXml.ToArray();
        byte[] genericBytes;
        using (var genericXml = new PrintTicket().GetXmlStream())
            genericBytes = genericXml.ToArray();

        File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Core-Queue-Default-PrintTicket.xml"), queueDefaultBytes);
        File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Core-Generic-PrintTicket.xml"), genericBytes);
        report.AppendLine("Queue default ticket bytes: " + queueDefaultBytes.Length);
        report.AppendLine("Generic empty ticket bytes: " + genericBytes.Length);
        report.AppendLine();
        report.AppendLine("Native PTMergeAndValidatePrintTicket matrix; successful HRESULTs are non-negative:");

        var genericJob = RunPrintTicketMergeProbe(
            provider, "Core-Generic-Job-NullDelta", genericBytes, null, 2,
            outputDirectory, report, "Core-Generic-Job-NullDelta-Merged.xml", out _);
        var queueJob = RunPrintTicketMergeProbe(
            provider, "Core-Queue-Default-Job-NullDelta", queueDefaultBytes, null, 2,
            outputDirectory, report, "Core-Queue-Default-Job-NullDelta-Merged.xml", out _);
        var queuePage = RunPrintTicketMergeProbe(
            provider, "Core-Queue-Default-Page-NullDelta", queueDefaultBytes, null, 0,
            outputDirectory, report, "Core-Queue-Default-Page-NullDelta-Merged.xml", out _);
        var genericExplicitEmptyDelta = RunPrintTicketMergeProbe(
            provider, "Core-Generic-Job-Explicit-Empty-Delta", genericBytes, genericBytes, 2,
            outputDirectory, report, "Core-Generic-Job-Explicit-Empty-Delta-Merged.xml", out _);
        var queueExplicitEmptyDelta = RunPrintTicketMergeProbe(
            provider, "Core-Queue-Default-Job-Explicit-Empty-Delta", queueDefaultBytes, genericBytes, 2,
            outputDirectory, report, "Core-Queue-Default-Job-Explicit-Empty-Delta-Merged.xml", out _);

        report.AppendLine();
        report.AppendLine("CORE A/B SUMMARY:");
        report.AppendLine("  Generic job / null delta: " + FormatHresult(genericJob) + " (" + (genericJob >= 0 ? "PASS" : "FAIL") + ")");
        report.AppendLine("  Queue default job / null delta: " + FormatHresult(queueJob) + " (" + (queueJob >= 0 ? "PASS" : "FAIL") + ")");
        report.AppendLine("  Queue default page / null delta: " + FormatHresult(queuePage) + " (" + (queuePage >= 0 ? "PASS" : "FAIL") + ")");
        report.AppendLine("  Generic job / explicit empty delta: " + FormatHresult(genericExplicitEmptyDelta) + " (" + (genericExplicitEmptyDelta >= 0 ? "PASS" : "FAIL") + ")");
        report.AppendLine("  Queue default job / explicit empty delta: " + FormatHresult(queueExplicitEmptyDelta) + " (" + (queueExplicitEmptyDelta >= 0 ? "PASS" : "FAIL") + ")");
        report.AppendLine("Interpretation: compare PT-IID-ON with PT-IID-OFF on equivalent isolated queues; this smoke does not require HOSACO private capabilities.");

        var failedCoreCases = new List<string>();
        if (genericJob < 0) failedCoreCases.Add("Generic job / null delta=" + FormatHresult(genericJob));
        if (queueJob < 0) failedCoreCases.Add("Queue default job / null delta=" + FormatHresult(queueJob));
        if (queuePage < 0) failedCoreCases.Add("Queue default page / null delta=" + FormatHresult(queuePage));
        if (genericExplicitEmptyDelta < 0) failedCoreCases.Add("Generic job / explicit empty delta=" + FormatHresult(genericExplicitEmptyDelta));
        if (queueExplicitEmptyDelta < 0) failedCoreCases.Add("Queue default job / explicit empty delta=" + FormatHresult(queueExplicitEmptyDelta));
        if (failedCoreCases.Count > 0)
        {
            report.AppendLine("CORE A/B RESULT: FAIL (" + string.Join("; ", failedCoreCases) + ")");
            throw new InvalidOperationException("One or more required provider-independent PTMergeAndValidatePrintTicket cases failed: " +
                string.Join("; ", failedCoreCases));
        }
        report.AppendLine("CORE A/B RESULT: PASS (all five required HRESULTs are non-negative).");
    }
    catch (Exception ex)
    {
        report.AppendLine();
        report.AppendLine("Core API smoke exception:");
        report.AppendLine(ex.ToString());
        throw;
    }
    finally
    {
        if (provider != IntPtr.Zero)
            report.AppendLine("PTCloseProvider HRESULT: " + FormatHresult(NativePrintTicket.PTCloseProvider(provider)));
        File.WriteAllText(System.IO.Path.Combine(outputDirectory, "PrintTicket-Core-API-Smoke.txt"), report.ToString(), Encoding.UTF8);
        Console.WriteLine(report.ToString());
    }
}

static void RunPrintTicketApiDiagnostics(string printerName, string outputDirectory, string scopePrefix)
{
    Directory.CreateDirectory(outputDirectory);
    var report = new StringBuilder();
    var provider = IntPtr.Zero;
    var apiFailure = false;
    uint ticketScope = scopePrefix.Equals("Page", StringComparison.Ordinal) ? 0u : 2u;
    report.AppendLine("HOSACO PrintTicket API diagnostic");
    report.AppendLine("Queue: " + printerName);
    report.AppendLine("Managed thread ID: " + Environment.CurrentManagedThreadId);
    report.AppendLine("Scope: " + (ticketScope == 0 ? "kPTPageScope (0)" : "kPTJobScope (2)") +
        "; private name prefix: " + (scopePrefix.Length == 0 ? "legacy" : scopePrefix));
    report.AppendLine();

    try
    {
        using var server = new LocalPrintServer();
        using var queue = server.GetPrintQueue(printerName);
        queue.Refresh();
        if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
            throw new InvalidOperationException("The selected print queue could not be opened: " + printerName);

        var openHr = NativePrintTicket.PTOpenProvider(printerName, 1, out provider);
        report.AppendLine("PTOpenProvider HRESULT: " + FormatHresult(openHr));
        if (openHr < 0 || provider == IntPtr.Zero)
            throw new COMException("PTOpenProvider failed for queue " + printerName, openHr);

        // PTOpenProvider, PTGetPrintCapabilities, PTMergeAndValidatePrintTicket and
        // PTCloseProvider all run synchronously on this same STA thread.
        var capabilityStream = CreatePrintTicketComStream(Array.Empty<byte>());
        try
        {
            IntPtr capabilityError = IntPtr.Zero;
            var capabilityHr = NativePrintTicket.PTGetPrintCapabilities(
                provider, null, capabilityStream, out capabilityError);
            var capabilityErrorText = ConsumePrintTicketBstr(capabilityError);
            report.AppendLine("PTGetPrintCapabilities HRESULT: " + FormatHresult(capabilityHr));
            report.AppendLine("PTGetPrintCapabilities error: " + (capabilityErrorText ?? "(null)"));
            if (capabilityHr < 0)
                apiFailure = true;

            var capabilityBytes = ReadPrintTicketComStream(capabilityStream);
            if (capabilityBytes.Length > 0)
            {
                var capabilityPath = System.IO.Path.Combine(outputDirectory, "PrintCapabilities.xml");
                File.WriteAllBytes(capabilityPath, capabilityBytes);
                report.AppendLine("PrintCapabilities bytes: " + capabilityBytes.Length);
                report.AppendLine("PrintCapabilities file: " + capabilityPath);
                if (!AppendPrintCapabilitiesInventory(report, capabilityBytes, scopePrefix))
                    apiFailure = true;
            }
            else
            {
                report.AppendLine("PrintCapabilities output stream is empty.");
                apiFailure = true;
            }

            byte[] queueDefaultTicketBytes;
            try
            {
                var defaultTicket = queue.DefaultPrintTicket ?? new PrintTicket();
                using var defaultTicketXml = defaultTicket.GetXmlStream();
                queueDefaultTicketBytes = defaultTicketXml.ToArray();
                report.AppendLine("Queue default PrintTicket retrieval: PASS");
            }
            catch (Exception ex)
            {
                report.AppendLine("Queue default PrintTicket retrieval: FAIL");
                report.AppendLine(ex.ToString());
                using var genericFallbackXml = new PrintTicket().GetXmlStream();
                queueDefaultTicketBytes = genericFallbackXml.ToArray();
                report.AppendLine("Using a generic empty PrintTicket as fallback base.");
            }
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Queue-Default-PrintTicket.xml"), queueDefaultTicketBytes);
            report.AppendLine("Queue default PrintTicket XML (for schema diagnosis):");
            report.AppendLine(Encoding.UTF8.GetString(queueDefaultTicketBytes));

            byte[] emptyTicketBytes;
            using (var genericTicketXml = new PrintTicket().GetXmlStream())
                emptyTicketBytes = genericTicketXml.ToArray();
            var defaultTicketBytes = ticketScope == 0 ? emptyTicketBytes : queueDefaultTicketBytes;
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Default-PrintTicket.xml"), defaultTicketBytes);
            report.AppendLine("Base PrintTicket bytes: " + defaultTicketBytes.Length +
                (ticketScope == 0 ? " (generic empty page-scope base)" : " (queue default job-scope base)"));

            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Generic-Base-PrintTicket.xml"), emptyTicketBytes);
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Queue-Default-PrintTicket.xml"), queueDefaultTicketBytes);
            report.AppendLine();
            report.AppendLine("PTMergeAndValidatePrintTicket isolated A/B matrix (fresh IStreams per case):");

            var genericJobNoDeltaHr = RunPrintTicketMergeProbe(
                provider, "Generic-Job-Base-NullDelta", emptyTicketBytes, null, 2, outputDirectory, report,
                "Generic-Job-Base-NullDelta-Merged.xml", out _);
            var genericPageNoDeltaHr = RunPrintTicketMergeProbe(
                provider, "Generic-Page-Base-NullDelta", emptyTicketBytes, null, 0, outputDirectory, report,
                "Generic-Page-Base-NullDelta-Merged.xml", out _);
            var queueJobNoDeltaHr = RunPrintTicketMergeProbe(
                provider, "Queue-Default-Job-Base-NullDelta", queueDefaultTicketBytes, null, 2, outputDirectory, report,
                "Queue-Default-Job-Base-NullDelta-Merged.xml", out _);

            var parameterOnlyBytes = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
                scopePrefix, includeParameterInits: true, includeFeature: false, includePageMediaSize: false));
            var featureOnlyBytes = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
                scopePrefix, includeParameterInits: false, includeFeature: true, includePageMediaSize: false));
            var pageMediaOnlyBytes = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
                scopePrefix, includeParameterInits: false, includeFeature: false, includePageMediaSize: true));
            var privateDeltaBytes = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
                scopePrefix, includeParameterInits: true, includeFeature: true, includePageMediaSize: true));

            report.AppendLine();
            report.AppendLine("Managed PrintQueue.MergeAndValidatePrintTicket differential probes:");
            var managedDefaultValidationPassed = false;
            var managedCustomValidationPassed = false;
            try
            {
                var managedBaseTicket = new PrintTicket(new MemoryStream(queueDefaultTicketBytes, writable: false));
                var managedDefaultResult = queue.MergeAndValidatePrintTicket(
                    managedBaseTicket, null, PrintTicketScope.JobScope);
                var managedDefaultBytes = SerializePrintTicket(managedDefaultResult.ValidatedPrintTicket);
                File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Managed-Validated-Queue-Default-PrintTicket.xml"), managedDefaultBytes);
                report.AppendLine("Managed queue-default / null-delta: PASS; conflict=" + managedDefaultResult.ConflictStatus +
                    "; outputBytes=" + managedDefaultBytes.Length);
                managedDefaultValidationPassed = managedDefaultBytes.Length > 0;

                var managedCustomBase = new PrintTicket(new MemoryStream(queueDefaultTicketBytes, writable: false));
                var managedCustomDelta = new PrintTicket(new MemoryStream(privateDeltaBytes, writable: false));
                var managedCustomResult = queue.MergeAndValidatePrintTicket(
                    managedCustomBase, managedCustomDelta, PrintTicketScope.JobScope);
                var managedCustomBytes = SerializePrintTicket(managedCustomResult.ValidatedPrintTicket);
                File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Managed-Validated-Custom-PrintTicket.xml"), managedCustomBytes);
                var managedCustomXml = XDocument.Load(new MemoryStream(managedCustomBytes, writable: false));
                var managedMediaWidth = ReadPrintTicketParameter(managedCustomXml, "PageMediaSizeMediaSizeWidth");
                var managedMediaHeight = ReadPrintTicketParameter(managedCustomXml, "PageMediaSizeMediaSizeHeight");
                var managedPrivateWidth = ReadPrintTicketParameter(managedCustomXml, scopePrefix + "HC630MediaWidthMm");
                var managedPrivateLength = ReadPrintTicketParameter(managedCustomXml, scopePrefix + "HC630MediaLengthMm");
                managedCustomValidationPassed =
                    managedMediaWidth == "300000" && managedMediaHeight == "400000" &&
                    managedPrivateWidth == "300" && managedPrivateLength == "400";
                report.AppendLine("Managed custom 300 x 400 mm merge: " + (managedCustomValidationPassed ? "PASS" : "FAIL") +
                    "; conflict=" + managedCustomResult.ConflictStatus +
                    "; pageWidthMicrons=" + (managedMediaWidth ?? "missing") +
                    "; pageLengthMicrons=" + (managedMediaHeight ?? "missing") +
                    "; privateWidthMm=" + (managedPrivateWidth ?? "missing") +
                    "; privateLengthMm=" + (managedPrivateLength ?? "missing") +
                    "; outputBytes=" + managedCustomBytes.Length);
            }
            catch (Exception managedException)
            {
                report.AppendLine("Managed PrintQueue merge: FAIL");
                report.AppendLine(managedException.ToString());
            }

            if (!managedDefaultValidationPassed || !managedCustomValidationPassed)
                apiFailure = true;

            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Private-ParameterInit-Only-Delta.xml"), parameterOnlyBytes);
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Private-Feature-Only-Delta.xml"), featureOnlyBytes);
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "PageMediaSize-Only-Delta.xml"), pageMediaOnlyBytes);
            File.WriteAllBytes(System.IO.Path.Combine(outputDirectory, "Private-Feature-Delta-PrintTicket.xml"), privateDeltaBytes);

            var parameterOnlyHr = RunPrintTicketMergeProbe(
                provider, scopePrefix + "-ParameterInit-Only-Delta", emptyTicketBytes, parameterOnlyBytes, ticketScope, outputDirectory, report,
                scopePrefix + "-ParameterInit-Only-Merged.xml", out _);
            var featureOnlyHr = RunPrintTicketMergeProbe(
                provider, scopePrefix + "-Feature-Only-Delta", emptyTicketBytes, featureOnlyBytes, ticketScope, outputDirectory, report,
                scopePrefix + "-Feature-Only-Merged.xml", out _);
            var pageMediaOnlyHr = RunPrintTicketMergeProbe(
                provider, "Page-PageMediaSize-Only-Delta", emptyTicketBytes, pageMediaOnlyBytes, 0, outputDirectory, report,
                "Page-PageMediaSize-Only-Merged.xml", out _);
            var genericPrivateHr = RunPrintTicketMergeProbe(
                provider, scopePrefix + "-Full-Private-Delta", defaultTicketBytes, privateDeltaBytes, ticketScope, outputDirectory, report,
                scopePrefix + "-Private-Feature-Merged-PrintTicket.xml", out var mergedPrivateBytes);
            var queuePrivateHr = RunPrintTicketMergeProbe(
                provider, scopePrefix + "-Default-Full-Private-Delta", defaultTicketBytes, privateDeltaBytes, ticketScope, outputDirectory, report,
                scopePrefix + "-Default-Full-Private-Delta-Merged.xml", out _);

            // A Feature containing ParameterRef nodes but no matching ParameterInit
            // definitions is intentionally malformed. The provider must reject it.
            var incompleteFeatureRejected = featureOnlyHr < 0;
            report.AppendLine("Incomplete private Feature rejected: " +
                (incompleteFeatureRejected ? "PASS" : "FAIL") +
                " (HRESULT=" + FormatHresult(featureOnlyHr) + ")");
            if (genericJobNoDeltaHr < 0 || genericPageNoDeltaHr < 0 || queueJobNoDeltaHr < 0 ||
                genericPrivateHr < 0 || queuePrivateHr < 0 ||
                parameterOnlyHr < 0 || pageMediaOnlyHr < 0 || !incompleteFeatureRejected)
                apiFailure = true;

            if (mergedPrivateBytes.Length > 0)
            {
                var mergedPrivateTicket = XDocument.Load(new MemoryStream(mergedPrivateBytes, writable: false));
                var mergedWidth = ReadPrintTicketParameter(mergedPrivateTicket, "PageMediaSizeMediaSizeWidth");
                var mergedHeight = ReadPrintTicketParameter(mergedPrivateTicket, "PageMediaSizeMediaSizeHeight");
                var customMediaRoundTrip = mergedWidth == "300000" && mergedHeight == "400000";
                report.AppendLine("Custom PageMediaSize round-trip (300 x 400 mm): " +
                    (customMediaRoundTrip ? "PASS" : "FAIL") +
                    " (widthMicrons=" + (mergedWidth ?? "missing") +
                    ", heightMicrons=" + (mergedHeight ?? "missing") + ")");
                if (!customMediaRoundTrip) apiFailure = true;
            }
            else
            {
                report.AppendLine("Custom PageMediaSize round-trip (300 x 400 mm): NOT RUN; merged PrintTicket output is empty.");
                apiFailure = true;
            }

            // Exercise the two HC-630 release sizes through the native PrintTicket
            // provider and the real queue's MergeAndValidate entry point. Width and
            // long-roll length remain exact in the private schema even where the
            // public DEVMODE dmPaperLength field cannot represent the full value.
            foreach (var testSize in new[] { (WidthMm: 63, LengthMm: 100), (WidthMm: 123, LengthMm: 4567) })
            {
                var sizeName = testSize.WidthMm + "x" + testSize.LengthMm;
                var sizeDelta = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
                    scopePrefix, includeParameterInits: true, includeFeature: true, includePageMediaSize: true,
                    mediaWidthMm: testSize.WidthMm, mediaLengthMm: testSize.LengthMm));
                var sizeHr = RunPrintTicketMergeProbe(
                    provider, scopePrefix + "-Release-Size-" + sizeName, defaultTicketBytes, sizeDelta,
                    ticketScope, outputDirectory, report,
                    scopePrefix + "-Release-Size-" + sizeName + "-Merged.xml", out var sizeMergedBytes);

                var sizeRoundTripPassed = false;
                if (sizeHr >= 0 && sizeMergedBytes.Length > 0)
                {
                    var mergedSizeTicket = XDocument.Load(new MemoryStream(sizeMergedBytes, writable: false));
                    var widthMicrons = ReadPrintTicketParameter(mergedSizeTicket, "PageMediaSizeMediaSizeWidth");
                    var lengthMicrons = ReadPrintTicketParameter(mergedSizeTicket, "PageMediaSizeMediaSizeHeight");
                    var privateWidth = ReadPrintTicketParameter(mergedSizeTicket, scopePrefix + "HC630MediaWidthMm");
                    var privateLength = ReadPrintTicketParameter(mergedSizeTicket, scopePrefix + "HC630MediaLengthMm");
                    sizeRoundTripPassed =
                        widthMicrons == (testSize.WidthMm * 1000).ToString(System.Globalization.CultureInfo.InvariantCulture) &&
                        lengthMicrons == (testSize.LengthMm * 1000).ToString(System.Globalization.CultureInfo.InvariantCulture) &&
                        privateWidth == testSize.WidthMm.ToString(System.Globalization.CultureInfo.InvariantCulture) &&
                        privateLength == testSize.LengthMm.ToString(System.Globalization.CultureInfo.InvariantCulture);
                    report.AppendLine("HC-630 release-size PrintTicket round-trip " + sizeName + " mm: " +
                        (sizeRoundTripPassed ? "PASS" : "FAIL") +
                        " (pageMicrons=" + (widthMicrons ?? "missing") + "x" + (lengthMicrons ?? "missing") +
                        "; privateMm=" + (privateWidth ?? "missing") + "x" + (privateLength ?? "missing") + ")");
                }
                else
                {
                    report.AppendLine("HC-630 release-size PrintTicket round-trip " + sizeName +
                        " mm: FAIL (HRESULT=" + FormatHresult(sizeHr) + "; mergedBytes=" + sizeMergedBytes.Length + ")");
                }
                if (!sizeRoundTripPassed) apiFailure = true;
            }

            report.AppendLine("A/B summary: generic-job-null-delta=" + FormatHresult(genericJobNoDeltaHr) +
                "; generic-page-null-delta=" + FormatHresult(genericPageNoDeltaHr) +
                "; queue-job-null-delta=" + FormatHresult(queueJobNoDeltaHr) +
                "; parameter-init-only=" + FormatHresult(parameterOnlyHr) +
                "; feature-only=" + FormatHresult(featureOnlyHr) +
                "; page-media-only=" + FormatHresult(pageMediaOnlyHr) +
                "; generic-full-private-delta=" + FormatHresult(genericPrivateHr) +
                "; queue-full-private-delta=" + FormatHresult(queuePrivateHr));
        }
        finally
        {
            ReleasePrintTicketComStream(capabilityStream);
        }

        if (apiFailure)
            throw new InvalidOperationException("One or more PrintTicket API calls failed validation; inspect PrintTicket-API-Report.txt and XML artifacts.");
    }
    catch (Exception ex)
    {
        report.AppendLine();
        report.AppendLine("Diagnostic exception:");
        report.AppendLine(ex.ToString());
        File.WriteAllText(System.IO.Path.Combine(outputDirectory, "PrintTicket-API-Report.txt"), report.ToString(), Encoding.UTF8);
        throw;
    }
    finally
    {
        if (provider != IntPtr.Zero)
        {
            var closeHr = NativePrintTicket.PTCloseProvider(provider);
            report.AppendLine("PTCloseProvider HRESULT: " + FormatHresult(closeHr));
        }
        File.WriteAllText(System.IO.Path.Combine(outputDirectory, "PrintTicket-API-Report.txt"), report.ToString(), Encoding.UTF8);
    }
}

static string FormatHresult(int hresult) => "0x" + unchecked((uint)hresult).ToString("X8");

static byte[] SerializePrintTicket(PrintTicket ticket)
{
    if (ticket == null) throw new ArgumentNullException(nameof(ticket));
    using var stream = ticket.GetXmlStream();
    return stream.ToArray();
}

static string? ReadPrintTicketParameter(XDocument ticket, string localName)
{
    var parameter = ticket.Descendants().FirstOrDefault(element =>
        element.Name.LocalName == "ParameterInit" &&
        ((string?)element.Attribute("name") ?? "").EndsWith(":" + localName, StringComparison.Ordinal));
    return parameter?.Descendants().FirstOrDefault(element => element.Name.LocalName == "Value")?.Value.Trim();
}

static System.Runtime.InteropServices.ComTypes.IStream CreatePrintTicketComStream(byte[] bytes)
{
    var hr = NativePrintTicket.CreateStreamOnHGlobal(IntPtr.Zero, true, out var stream);
    if (hr < 0)
        Marshal.ThrowExceptionForHR(hr);
    if (bytes.Length > 0)
        WritePrintTicketComStream(stream, bytes);
    else
        stream.Seek(0, 0, IntPtr.Zero);
    return stream;
}

static void WritePrintTicketComStream(System.Runtime.InteropServices.ComTypes.IStream stream, byte[] bytes)
{
    var writtenPtr = Marshal.AllocHGlobal(sizeof(int));
    try
    {
        Marshal.WriteInt32(writtenPtr, 0);
        stream.Write(bytes, bytes.Length, writtenPtr);
        var written = Marshal.ReadInt32(writtenPtr);
        if (written != bytes.Length)
            throw new IOException("IStream.Write wrote " + written + " of " + bytes.Length + " bytes.");
        stream.Seek(0, 0, IntPtr.Zero);
    }
    finally
    {
        Marshal.FreeHGlobal(writtenPtr);
    }
}

static byte[] ReadPrintTicketComStream(System.Runtime.InteropServices.ComTypes.IStream stream)
{
    stream.Stat(out var stat, 1);
    if (stat.cbSize < 0 || stat.cbSize > 16 * 1024 * 1024)
        throw new InvalidDataException("PrintTicket IStream size is outside the diagnostic limit: " + stat.cbSize);
    stream.Seek(0, 0, IntPtr.Zero);
    var bytes = new byte[(int)stat.cbSize];
    if (bytes.Length == 0)
        return bytes;

    var readPtr = Marshal.AllocHGlobal(sizeof(int));
    try
    {
        Marshal.WriteInt32(readPtr, 0);
        stream.Read(bytes, bytes.Length, readPtr);
        var read = Marshal.ReadInt32(readPtr);
        if (read != bytes.Length)
            throw new IOException("IStream.Read returned " + read + " of " + bytes.Length + " bytes.");
        return bytes;
    }
    finally
    {
        Marshal.FreeHGlobal(readPtr);
    }
}

static void ReleasePrintTicketComStream(System.Runtime.InteropServices.ComTypes.IStream? stream)
{
    if (stream != null && Marshal.IsComObject(stream))
        Marshal.ReleaseComObject(stream);
}

static string? ConsumePrintTicketBstr(IntPtr bstr)
{
    if (bstr == IntPtr.Zero)
        return null;
    try
    {
        return Marshal.PtrToStringBSTR(bstr);
    }
    finally
    {
        NativePrintTicket.SysFreeString(bstr);
    }
}

static bool AppendPrintCapabilitiesInventory(StringBuilder report, byte[] capabilityBytes, string scopePrefix)
{
    using var stream = new MemoryStream(capabilityBytes, writable: false);
    var document = XDocument.Load(stream);
    var definitions = document.Descendants().Where(element => element.Name.LocalName == "ParameterDef").ToArray();
    var references = document.Descendants().Where(element => element.Name.LocalName == "ParameterRef").ToArray();
    var inits = document.Descendants().Where(element => element.Name.LocalName == "ParameterInit").ToArray();

    report.AppendLine("PrintCapabilities ParameterDef count: " + definitions.Length);
    report.AppendLine("PrintCapabilities ParameterRef count: " + references.Length);
    report.AppendLine("PrintCapabilities ParameterInit count: " + inits.Length);
    report.AppendLine("PrintCapabilities ParameterDef names:");
    foreach (var definition in definitions)
        report.AppendLine("  " + (string?)definition.Attribute("name"));

    var pageMediaSizeFeature = document.Descendants().FirstOrDefault(element =>
        element.Name.LocalName == "Feature" &&
        ((string?)element.Attribute("name") ?? "").EndsWith(":PageMediaSize", StringComparison.Ordinal));
    report.AppendLine("PageMediaSize capability XML:");
    report.AppendLine(pageMediaSizeFeature?.ToString(SaveOptions.DisableFormatting) ?? "(feature missing)");

    var privateSettingsFeature = document.Descendants().FirstOrDefault(element =>
        element.Name.LocalName == "Feature" &&
        ((string?)element.Attribute("name") ?? "").EndsWith(":" + scopePrefix + "HC630Settings", StringComparison.Ordinal));
    var privateSettingsOption = privateSettingsFeature?.Elements().FirstOrDefault(element =>
        element.Name.LocalName == "Option");
    var privateOptionConstraint = (string?)privateSettingsOption?.Attribute("constrained");
    var privateOptionConstraintValid = string.Equals(privateOptionConstraint, "psk:None", StringComparison.Ordinal);
    report.AppendLine("Private HC-630 Feature option constrained attribute: " +
        (privateOptionConstraint ?? "(missing)") + " (" + (privateOptionConstraintValid ? "PASS" : "FAIL") + ")");
    if (privateSettingsFeature == null || privateSettingsOption == null)
        report.AppendLine("Private HC-630 capability Feature/Option: FAIL (missing)");
    else
        report.AppendLine("Private HC-630 capability Feature/Option XML: " +
            privateSettingsFeature.ToString(SaveOptions.DisableFormatting));

    var expected = new[]
    {
        scopePrefix + "HC630MediaWidthMm", scopePrefix + "HC630MediaLengthMm", scopePrefix + "HC630MarginMm",
        scopePrefix + "HC630OffsetXmm", scopePrefix + "HC630OffsetYmm", scopePrefix + "HC630RotationDegrees",
        scopePrefix + "HC630PlacementMode", scopePrefix + "HC630MaterialProfile", scopePrefix + "HC630MirrorWidth"
    };
    var actualNames = definitions.Select(definition => (string?)definition.Attribute("name") ?? "").ToArray();
    var expectedPresent = expected.Count(name => actualNames.Any(actual => actual.EndsWith(":" + name, StringComparison.Ordinal) || actual == name));
    var expectedPrivateDefinitionCount = actualNames.Count(actual => expected.Any(name =>
        actual.EndsWith(":" + name, StringComparison.Ordinal) || actual == name));
    report.AppendLine("Expected private ParameterDef names present: " + expectedPresent + " / " + expected.Length);
    report.AppendLine("Expected private ParameterDef count (unrelated schema definitions excluded): " + expectedPrivateDefinitionCount);
    var valid = expectedPresent == expected.Length &&
        expectedPrivateDefinitionCount == expected.Length &&
        privateOptionConstraintValid &&
        privateSettingsFeature != null &&
        privateSettingsOption != null;
    report.AppendLine("Exactly nine expected private ParameterDefs and a constrained private Option: " +
        (valid ? "PASS" : "FAIL"));
    return valid;
}

static string BuildHc630PrivateDeltaTicketXml(
    string scopePrefix,
    bool includeParameterInits = true,
    bool includeFeature = true,
    bool includePageMediaSize = true,
    int mediaWidthMm = 300,
    int mediaLengthMm = 400,
    int marginMm = 0,
    int offsetXmm = 0,
    int offsetYmm = 0)
{
    if (mediaWidthMm < 30 || mediaWidthMm > 630)
        throw new ArgumentOutOfRangeException(nameof(mediaWidthMm));
    if (mediaLengthMm < 30 || mediaLengthMm > 4980)
        throw new ArgumentOutOfRangeException(nameof(mediaLengthMm));
    if (marginMm < 0 || marginMm > 100)
        throw new ArgumentOutOfRangeException(nameof(marginMm));
    if (offsetXmm < -1000 || offsetXmm > 1000)
        throw new ArgumentOutOfRangeException(nameof(offsetXmm));
    if (offsetYmm < -1000 || offsetYmm > 1000)
        throw new ArgumentOutOfRangeException(nameof(offsetYmm));

    const string psf = "http://schemas.microsoft.com/windows/2003/08/printing/printschemaframework";
    const string psk = "http://schemas.microsoft.com/windows/2003/08/printing/printschemakeywords";
    const string privateNs = "https://ashkghalam.ir/printschema/hc630/1";
    var parameters = new (string Property, long Value)[]
    {
        ("MediaWidthMm", mediaWidthMm),
        ("MediaLengthMm", mediaLengthMm),
        ("MarginMm", marginMm),
        ("OffsetXmm", offsetXmm),
        ("OffsetYmm", offsetYmm),
        ("RotationDegrees", 0),
        ("PlacementMode", 0),
        ("MaterialProfile", 0),
        ("MirrorWidth", 0)
    };

    var xml = new StringBuilder();
    xml.AppendLine("<?xml version=\"1.0\" encoding=\"utf-8\"?>");
    xml.AppendLine("<psf:PrintTicket version=\"1\" xmlns:psf=\"" + psf + "\" xmlns:psk=\"" + psk +
        "\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xmlns:xsd=\"http://www.w3.org/2001/XMLSchema\" xmlns:hc630=\"" + privateNs + "\">");
    if (includeParameterInits)
    {
        foreach (var parameter in parameters)
        {
            xml.AppendLine("  <psf:ParameterInit name=\"hc630:" + scopePrefix + "HC630" + parameter.Property + "\">");
            xml.AppendLine("    <psf:Value xsi:type=\"xsd:integer\">" + parameter.Value + "</psf:Value>");
            xml.AppendLine("  </psf:ParameterInit>");
        }
    }
    if (includePageMediaSize)
    {
        xml.AppendLine("  <psf:ParameterInit name=\"psk:PageMediaSizeMediaSizeWidth\">");
        xml.AppendLine("    <psf:Value xsi:type=\"xsd:integer\">" + (mediaWidthMm * 1000L) + "</psf:Value>");
        xml.AppendLine("  </psf:ParameterInit>");
        xml.AppendLine("  <psf:ParameterInit name=\"psk:PageMediaSizeMediaSizeHeight\">");
        xml.AppendLine("    <psf:Value xsi:type=\"xsd:integer\">" + (mediaLengthMm * 1000L) + "</psf:Value>");
        xml.AppendLine("  </psf:ParameterInit>");
    }
    if (includeFeature)
    {
        xml.AppendLine("  <psf:Feature name=\"hc630:" + scopePrefix + "HC630Settings\">");
    xml.AppendLine("    <psf:Option name=\"hc630:Default\">");
    foreach (var parameter in parameters)
    {
        xml.AppendLine("      <psf:ScoredProperty name=\"hc630:" + parameter.Property + "\">");
        xml.AppendLine("        <psf:ParameterRef name=\"hc630:" + scopePrefix + "HC630" + parameter.Property + "\"/>");
        xml.AppendLine("      </psf:ScoredProperty>");
    }
        xml.AppendLine("    </psf:Option>");
        xml.AppendLine("  </psf:Feature>");
    }
    if (includePageMediaSize)
    {
        xml.AppendLine("  <psf:Feature name=\"psk:PageMediaSize\">");
        xml.AppendLine("    <psf:Option name=\"psk:CustomMediaSize\">");
        xml.AppendLine("      <psf:ScoredProperty name=\"psk:MediaSizeWidth\">");
        xml.AppendLine("        <psf:ParameterRef name=\"psk:PageMediaSizeMediaSizeWidth\"/>");
        xml.AppendLine("      </psf:ScoredProperty>");
        xml.AppendLine("      <psf:ScoredProperty name=\"psk:MediaSizeHeight\">");
        xml.AppendLine("        <psf:ParameterRef name=\"psk:PageMediaSizeMediaSizeHeight\"/>");
        xml.AppendLine("      </psf:ScoredProperty>");
        xml.AppendLine("    </psf:Option>");
        xml.AppendLine("  </psf:Feature>");
    }
    xml.AppendLine("</psf:PrintTicket>");
    return xml.ToString();
}

static int RunPrintTicketMergeProbe(
    IntPtr provider,
    string caseName,
    byte[] baseTicketBytes,
    byte[]? deltaTicketBytes,
    uint scope,
    string outputDirectory,
    StringBuilder report,
    string outputFileName,
    out byte[] mergedBytes)
{
    var baseStream = CreatePrintTicketComStream(baseTicketBytes);
    var deltaStream = deltaTicketBytes == null ? null : CreatePrintTicketComStream(deltaTicketBytes);
    var resultStream = CreatePrintTicketComStream(Array.Empty<byte>());
    mergedBytes = Array.Empty<byte>();
    try
    {
        baseStream.Seek(0, 0, IntPtr.Zero);
        if (deltaStream != null) deltaStream.Seek(0, 0, IntPtr.Zero);
        resultStream.Seek(0, 0, IntPtr.Zero);
        IntPtr errorPointer = IntPtr.Zero;
        var hr = NativePrintTicket.PTMergeAndValidatePrintTicket(
            provider, baseStream, deltaStream, scope, resultStream, out errorPointer);
        var errorText = ConsumePrintTicketBstr(errorPointer);
        mergedBytes = ReadPrintTicketComStream(resultStream);
        report.AppendLine();
        report.AppendLine("PTMergeAndValidatePrintTicket [" + caseName + "] scope=" + scope +
            " deltaBytes=" + (deltaTicketBytes?.Length ?? 0) + " HRESULT: " + FormatHresult(hr));
        report.AppendLine("  Error: " + (errorText ?? "(null)"));
        report.AppendLine("  Result bytes: " + mergedBytes.Length);
        if (mergedBytes.Length > 0)
        {
            var outputPath = System.IO.Path.Combine(outputDirectory, outputFileName);
            File.WriteAllBytes(outputPath, mergedBytes);
            report.AppendLine("  Result file: " + outputPath);
        }
        return hr;
    }
    finally
    {
        ReleasePrintTicketComStream(baseStream);
        ReleasePrintTicketComStream(deltaStream);
        ReleasePrintTicketComStream(resultStream);
    }
}

static void RunSta(Action action)
{
    Exception? failure = null;
    var thread = new Thread(() =>
    {
        try
        {
            action();
        }
        catch (Exception ex)
        {
            failure = ex;
        }
    });

    thread.SetApartmentState(ApartmentState.STA);
    thread.Start();
    thread.Join();

    if (failure != null)
        throw new InvalidOperationException("WPF print probe failed on its STA thread.", failure);
}

static void PrintWpfXpsShapes(string printerName, string outputPath)
{
    PrepareCapturePath(outputPath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected WPF/XPS shape queue could not be opened: " + printerName);

    // Isolated FixedPage: the ellipse is the only source of curved geometry.
    // The square's top edge is also emitted a second time as two line segments,
    // forcing the de-duplicator to split the original edge at an inserted vertex.
    const double pageWidthDip = 400.0;
    const double pageHeightDip = 300.0;
    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };

    page.Children.Add(new System.Windows.Shapes.Path
    {
        Data = System.Windows.Media.Geometry.Parse("M 50,60 L 170,60 L 170,170 L 50,170 Z"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    });

    page.Children.Add(new System.Windows.Shapes.Path
    {
        Data = new EllipseGeometry(new Rect(230, 60, 120, 120)),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    });

    page.Children.Add(new System.Windows.Shapes.Path
    {
        Data = System.Windows.Media.Geometry.Parse("M 50,60 L 110,60 L 170,60"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    });

    document.Pages.Add(new PageContent { Child = page });
    PrintQueue.CreateXpsDocumentWriter(queue).Write(document);
}


static void PrintWpfFilledClipSmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected filled-outline Clip queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The filled-outline Clip capture path must match the queue's existing Local File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    const double dipPerMm = 96.0 / 25.4;
    double Dip(double mm) => mm * dipPerMm;
    var pageDip = Dip(100.0);
    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageDip, pageDip);
    var page = new FixedPage { Width = pageDip, Height = pageDip };

    // A 0.34 mm wide filled-only outline from X=10 to 90 mm. The rectangular
    // Path.Clip keeps only X=30..70 mm. The filter must retain the two clip
    // boundary caps, then recover the 40 mm centerline at Y=50 mm.
    var data = string.Format(
        CultureInfo.InvariantCulture,
        "M {0:R},{1:R} L {2:R},{3:R} {4:R},{5:R} {6:R},{7:R} Z",
        Dip(10.0), Dip(49.83), Dip(10.0), Dip(50.17),
        Dip(90.0), Dip(50.17), Dip(90.0), Dip(49.83));
    var clip = string.Format(
        CultureInfo.InvariantCulture,
        "M {0:R},0 L {1:R},0 {1:R},{2:R} {0:R},{2:R} Z",
        Dip(30.0), Dip(70.0), pageDip);
    page.Children.Add(new System.Windows.Shapes.Path
    {
        Data = System.Windows.Media.Geometry.Parse(data),
        Fill = System.Windows.Media.Brushes.Black,
        Clip = System.Windows.Media.Geometry.Parse(clip)
        // No Stroke attribute: the source is an actual filled-only outline.
    });
    document.Pages.Add(new PageContent { Child = page });

    PrintQueue.CreateXpsDocumentWriter(queue).Write(document);

    long previousLength = -1;
    var stableReads = 0;
    for (var attempt = 0; attempt < 100; attempt++)
    {
        if (File.Exists(capturePath))
        {
            var length = new FileInfo(capturePath).Length;
            if (length > 0 && length == previousLength) stableReads++;
            else stableReads = 0;
            if (stableReads >= 3) break;
            previousLength = length;
        }
        Thread.Sleep(200);
    }
    if (!File.Exists(capturePath) || stableReads < 3)
        throw new IOException("WPF/XPS filled-outline Clip did not produce stable output on the selected Local File Port.");

    var pdl = File.ReadAllText(capturePath, Encoding.ASCII);
    const string expected = "PU1200,2000;PD1600,0;";
    if (!pdl.Contains(expected, StringComparison.Ordinal) ||
        !pdl.Contains("!PG;", StringComparison.Ordinal))
    {
        throw new InvalidDataException(
            "The XPS filter did not preserve the clipped fill polygon caps and centerline. " +
            "Expected [" + expected + "]; actual PDL: " + pdl);
    }

    Console.WriteLine(
        "PASS: WPF/XPS filled-only Path.Clip produced the exact clipped centerline PDL " + expected);
}


static void PrintWpfPrintTicketLayoutSmoke(
    string printerName, string outputPath, int mediaWidthMm, int mediaLengthMm,
    int offsetXmm, int offsetYmm)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected Job PrintTicket queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The Job PrintTicket capture path must match the queue's existing Local File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    // Submit the settings as a genuine Job-scoped PrintTicket through WPF/XPS.
    // This forces Windows to pass the merged JobPrintTicket to HOSACOFilter;
    // it does not call XpsJobConverter directly and does not bypass the spooler.
    var deltaBytes = Encoding.UTF8.GetBytes(BuildHc630PrivateDeltaTicketXml(
        "Job",
        includeParameterInits: true,
        includeFeature: true,
        includePageMediaSize: true,
        mediaWidthMm: mediaWidthMm,
        mediaLengthMm: mediaLengthMm,
        marginMm: 0,
        offsetXmm: offsetXmm,
        offsetYmm: offsetYmm));
    var deltaTicket = new PrintTicket(new MemoryStream(deltaBytes, writable: false));
    var baseTicket = queue.DefaultPrintTicket ?? new PrintTicket();
    var validation = queue.MergeAndValidatePrintTicket(
        baseTicket, deltaTicket, PrintTicketScope.JobScope);
    var jobTicket = validation.ValidatedPrintTicket ??
        throw new InvalidOperationException("Windows returned no validated Job PrintTicket.");

    var mergedBytes = SerializePrintTicket(jobTicket);
    var mergedXml = XDocument.Load(new MemoryStream(mergedBytes, writable: false));
    var mergedWidth = ReadPrintTicketParameter(mergedXml, "PageMediaSizeMediaSizeWidth");
    var mergedLength = ReadPrintTicketParameter(mergedXml, "PageMediaSizeMediaSizeHeight");
    var mergedPrivateWidth = ReadPrintTicketParameter(mergedXml, "JobHC630MediaWidthMm");
    var mergedPrivateLength = ReadPrintTicketParameter(mergedXml, "JobHC630MediaLengthMm");
    var mergedOffsetX = ReadPrintTicketParameter(mergedXml, "JobHC630OffsetXmm");
    var mergedOffsetY = ReadPrintTicketParameter(mergedXml, "JobHC630OffsetYmm");
    if (mergedWidth != (mediaWidthMm * 1000L).ToString(CultureInfo.InvariantCulture) ||
        mergedLength != (mediaLengthMm * 1000L).ToString(CultureInfo.InvariantCulture) ||
        mergedPrivateWidth != mediaWidthMm.ToString(CultureInfo.InvariantCulture) ||
        mergedPrivateLength != mediaLengthMm.ToString(CultureInfo.InvariantCulture) ||
        mergedOffsetX != offsetXmm.ToString(CultureInfo.InvariantCulture) ||
        mergedOffsetY != offsetYmm.ToString(CultureInfo.InvariantCulture))
    {
        throw new InvalidOperationException(
            "Windows did not preserve the exact media/offset values in the merged Job PrintTicket. " +
            "Expected media=" + mediaWidthMm + "x" + mediaLengthMm + " mm, offset=" +
            offsetXmm + "," + offsetYmm + " mm; actual page=" + (mergedWidth ?? "missing") +
            "x" + (mergedLength ?? "missing") + " microns, private=" +
            (mergedPrivateWidth ?? "missing") + "x" + (mergedPrivateLength ?? "missing") +
            " mm, offset=" + (mergedOffsetX ?? "missing") + "," + (mergedOffsetY ?? "missing") + " mm.");
    }

    const double dipPerMm = 96.0 / 25.4;
    var pageWidthDip = mediaWidthMm * dipPerMm;
    var pageLengthDip = mediaLengthMm * dipPerMm;
    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageLengthDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageLengthDip };
    page.Children.Add(new System.Windows.Shapes.Path
    {
        // 75.590551... DIPs = 20 mm. With offsets 5,7 the first PDL pen-up
        // must be exactly PU200,280 and the line must remain exactly 800 units.
        Data = System.Windows.Media.Geometry.Parse("M 0,0 L 75.5905511811,0"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    });
    document.Pages.Add(new PageContent { Child = page });

    Console.WriteLine(
        "Submitting WPF/XPS Job PrintTicket: media=" + mediaWidthMm + "x" + mediaLengthMm +
        " mm; offset=" + offsetXmm + "," + offsetYmm + " mm; mergedTicketBytes=" + mergedBytes.Length + ".");
    PrintQueue.CreateXpsDocumentWriter(queue).Write(document, jobTicket);

    long previousLength = -1;
    var stableReads = 0;
    for (var attempt = 0; attempt < 100; attempt++)
    {
        if (File.Exists(capturePath))
        {
            var length = new FileInfo(capturePath).Length;
            if (length > 0 && length == previousLength) stableReads++;
            else stableReads = 0;
            if (stableReads >= 3) break;
            previousLength = length;
        }
        Thread.Sleep(200);
    }
    if (!File.Exists(capturePath) || stableReads < 3)
        throw new IOException("WPF/XPS Job PrintTicket did not produce stable output on the selected Local File Port.");

    var pdl = File.ReadAllText(capturePath, Encoding.ASCII);
    var expectedPenUp = "PU" +
        (offsetXmm * 40).ToString(CultureInfo.InvariantCulture) + "," +
        (offsetYmm * 40).ToString(CultureInfo.InvariantCulture) + ";";
    const string expectedPenDown = "PD800,0;";
    if (!pdl.Contains(expectedPenUp, StringComparison.Ordinal) ||
        !pdl.Contains(expectedPenDown, StringComparison.Ordinal) ||
        !pdl.Contains("!PG;", StringComparison.Ordinal))
    {
        throw new InvalidDataException(
            "The XPS filter did not apply the Job PrintTicket offsets to the final HC-630 PDL. " +
            "Expected [" + expectedPenUp + expectedPenDown + "]; actual PDL: " + pdl);
    }

    Console.WriteLine(
        "PASS: Job PrintTicket media and offset reached final HC-630 PDL exactly. " +
        "Expected translation=" + expectedPenUp + "; line=" + expectedPenDown + ".");
}


static void PrintWpfVector(string printerName, string outputPath)
{
    PrepareCapturePath(outputPath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();

    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected WPF print queue could not be opened: " + printerName);

    // Direct WPF printing creates a normal XPS spool job. It is not RAW or XPS_PASS.
    // Mirror the real LibreCAD/MXDC page that exposed the user-PC failure:
    // one cubic Path, an explicit rectangular Path.Clip, and a translated
    // element coordinate system. The native filter must emit PDL for this
    // normal WPF/XPS job instead of rejecting Path.Clip as unsupported.
    const double pageWidthDip = 816.0;
    const double pageHeightDip = 1056.0;
    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);

    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };
    var propertyGeometry = PathGeometry.CreateFromGeometry(
        System.Windows.Media.Geometry.Parse(
            "F1 M 0,0 C 0,225.44 -182.88,408.16 -408.32,408.16 " +
            "-633.76,408.16 -816.48,225.44 -816.48,0 " +
            "-816.48,-225.44 -633.76,-408.16 -408.32,-408.16 " +
            "-182.88,-408.16 0,-225.44 0,0 z"));
    var outline = new System.Windows.Shapes.Path
    {
        // Use PathGeometry rather than a StreamGeometry so the XPS producer
        // exercises the verbose Path.Data representation where it chooses it.
        Data = propertyGeometry,
        RenderTransform = new TranslateTransform(816.48, 527.84),
        Clip = System.Windows.Media.Geometry.Parse(
            "M -816.48,-408.8 L -0.48,-408.8 -0.48,408.96 -816.48,408.96 z"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    };
    page.Children.Add(outline);

    // Exercise the XPS vector representation used by managed print pipelines:
    // a closed rectangle, a true ellipse, and a second path that retraces the
    // rectangle's top edge with different segment subdivision.
    var square = new System.Windows.Shapes.Path
    {
        Data = System.Windows.Media.Geometry.Parse("M 70,70 L 190,70 L 190,180 L 70,180 Z"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    };
    page.Children.Add(square);

    var circle = new System.Windows.Shapes.Path
    {
        Data = new EllipseGeometry(new Rect(260, 70, 120, 120)),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    };
    page.Children.Add(circle);

    var splitRetrace = new System.Windows.Shapes.Path
    {
        Data = System.Windows.Media.Geometry.Parse("M 70,70 L 130,70 L 190,70"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    };
    page.Children.Add(splitRetrace);

    var pageContent = new PageContent();
    pageContent.Child = page;
    document.Pages.Add(pageContent);

    var writer = PrintQueue.CreateXpsDocumentWriter(queue);
    writer.Write(document);
}

static void PrintPathGeometryPropertySmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);

    var fixturePath = capturePath + ".property-fixture.xps";
    if (File.Exists(fixturePath))
        File.Delete(fixturePath);

    CreatePathGeometryXpsPackage(fixturePath);
    RewritePathDataAsPathGeometryProperty(fixturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected XPS property-element print queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The XPS property-element capture path must match the selected queue's existing File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    // false requests validation of the XPS package before it is submitted.
    // This is a normal XPS print job through the Windows queue and native filter.
    var job = queue.AddJob("HOSACO XPS Path.Data PathGeometry property fixture", fixturePath, false);
    Console.WriteLine("Submitted direct Path.Data/PathGeometry XPS job. Job ID: " + job.JobIdentifier);
}

static void PrintDuplicateLinesSmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);
    var fixturePath = capturePath + ".duplicate-lines-fixture.xps";
    if (File.Exists(fixturePath))
        File.Delete(fixturePath);

    CreateDuplicateLinesXpsPackage(fixturePath);
    VerifyDuplicatePathFixture(fixturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The duplicate-line XPS test queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The duplicate-line capture path must match the selected queue's existing File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    var job = queue.AddJob("HOSACO duplicate XPS Path segment fixture", fixturePath, false);
    Console.WriteLine("Submitted two-identical-Path XPS job. Job ID: " + job.JobIdentifier);
}

static void CreateDuplicateLinesXpsPackage(string xpsPath)
{
    const double pageWidthDip = 151.1811023622;  // 40 mm at 96 DPI
    const double pageHeightDip = 151.1811023622;
    const string lineData = "M 0,0 L 151.1811023622,0";

    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };

    for (var index = 0; index < 2; index++)
    {
        var path = new System.Windows.Shapes.Path
        {
            Data = System.Windows.Media.Geometry.Parse(lineData),
            Stroke = System.Windows.Media.Brushes.Black,
            StrokeThickness = 0.96,
            Fill = System.Windows.Media.Brushes.Transparent
        };
        page.Children.Add(path);
    }

    document.Pages.Add(new PageContent { Child = page });
    var xpsDocument = new XpsDocument(xpsPath, FileAccess.ReadWrite);
    try
    {
        XpsDocument.CreateXpsDocumentWriter(xpsDocument).Write(document);
    }
    finally
    {
        xpsDocument.Close();
    }
}

static void VerifyDuplicatePathFixture(string xpsPath)
{
    using var archive = ZipFile.OpenRead(xpsPath);
    var pageEntries = archive.Entries
        .Where(entry => entry.FullName.EndsWith(".fpage", StringComparison.OrdinalIgnoreCase))
        .ToArray();
    if (pageEntries.Length != 1)
        throw new InvalidDataException(
            "The duplicate-line XPS fixture must contain one FixedPage part; found " + pageEntries.Length + ".");

    XDocument pageDocument;
    using (var stream = pageEntries[0].Open())
        pageDocument = XDocument.Load(stream, LoadOptions.PreserveWhitespace);

    var paths = (pageDocument.Root?.DescendantsAndSelf() ?? Enumerable.Empty<XElement>())
        .Where(element => element.Name.LocalName == "Path")
        .ToArray();
    if (paths.Length != 2)
        throw new InvalidDataException(
            "The duplicate-line fixture must contain exactly two independent Path elements; found " + paths.Length + ".");

    string ReadPathData(XElement element)
    {
        var dataAttribute = element.Attributes().FirstOrDefault(attribute => attribute.Name.LocalName == "Data");
        if (dataAttribute != null && !string.IsNullOrWhiteSpace(dataAttribute.Value))
            return dataAttribute.Value.Trim();

        var geometry = element.Descendants().FirstOrDefault(child => child.Name.LocalName == "PathGeometry");
        var figures = geometry?.Attributes().FirstOrDefault(attribute => attribute.Name.LocalName == "Figures");
        if (figures != null && !string.IsNullOrWhiteSpace(figures.Value))
            return figures.Value.Trim();

        throw new InvalidDataException("A duplicate-line Path element does not expose explicit geometry data.");
    }

    var first = ReadPathData(paths[0]);
    var second = ReadPathData(paths[1]);
    if (!string.Equals(first, second, StringComparison.Ordinal))
        throw new InvalidDataException("The two XPS Path elements do not contain identical geometry data.");

    Console.WriteLine("PASS: XPS fixture contains two independent Path elements with identical geometry.");
    Console.WriteLine("Duplicate Path data: " + first);
}

static void VerifyDuplicateLinePdl(string capturePath)
{
    var pdl = Encoding.ASCII.GetString(File.ReadAllBytes(System.IO.Path.GetFullPath(capturePath)));
    var count = 0;
    var cursor = 0;
    while ((cursor = pdl.IndexOf(";PD", cursor, StringComparison.Ordinal)) >= 0)
    {
        count++;
        cursor += 3;
    }

    if (count != 1)
        throw new InvalidDataException(
            "The duplicate-line XPS fixture must produce exactly one pen-down command after native filtering; found " +
            count + ". PDL: " + pdl);

    Console.WriteLine("PASS: exactly one HP-GL PD command remains after filtering the two identical XPS Path elements.");
}

static void PrintPathFigureSegmentsSmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);
    var fixturePath = capturePath + ".pathfigure-fixture.xps";
    if (File.Exists(fixturePath))
        File.Delete(fixturePath);

    CreatePathGeometryXpsPackage(fixturePath);
    RewritePathDataAsPathFigureSegmentsProperty(fixturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected PathFigure segment test queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The PathFigure capture path must match the selected queue's existing File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    var job = queue.AddJob("HOSACO XPS PathFigure segment collection fixture", fixturePath, false);
    Console.WriteLine("Submitted direct PathFigure segment-collection XPS job. Job ID: " + job.JobIdentifier);
}


static int PrintEmbeddedGlyphsSmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);

    var fixturePath = capturePath + ".glyphs-fixture.xps";
    if (File.Exists(fixturePath))
        File.Delete(fixturePath);

    CreateEmbeddedGlyphsXpsPackage(fixturePath);
    VerifyEmbeddedGlyphsPackage(fixturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The embedded Glyphs test queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The embedded Glyphs capture path must match the selected queue's existing File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    var job = queue.AddJob("HOSACO embedded XPS font Glyphs fixture", fixturePath, false);
    Console.WriteLine("Submitted embedded-font XPS Glyphs job. Job ID: " + job.JobIdentifier);
    Console.WriteLine("Glyphs queue: " + queue.Name);
    Console.WriteLine("Glyphs queue port: " + queue.QueuePort.Name);
    return job.JobIdentifier;
}

static void CreateEmbeddedGlyphsXpsPackage(string xpsPath)
{
    const double pageWidthDip = 816.0;
    const double pageHeightDip = 1056.0;

    var fontPath = System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.Windows),
        "Fonts",
        "arial.ttf");
    if (!File.Exists(fontPath))
        throw new FileNotFoundException("The Windows Arial test font required for the embedded XPS fixture is missing.", fontPath);

    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };

    var glyphs = new Glyphs
    {
        FontUri = new Uri(fontPath, UriKind.Absolute),
        FontRenderingEmSize = 48.0,
        OriginX = 96.0,
        OriginY = 180.0,
        UnicodeString = "HOSACO",
        Fill = System.Windows.Media.Brushes.Black,
        BidiLevel = 0,
        IsSideways = false
    };
    page.Children.Add(glyphs);
    document.Pages.Add(new PageContent { Child = page });

    var xpsDocument = new XpsDocument(xpsPath, FileAccess.ReadWrite);
    try
    {
        var writer = XpsDocument.CreateXpsDocumentWriter(xpsDocument);
        writer.Write(document);
    }
    finally
    {
        xpsDocument.Close();
    }

    Console.WriteLine("Created normal WPF/XPS fixture with Glyphs UnicodeString=HOSACO and embedded Arial source.");
}

static void VerifyEmbeddedGlyphsPackage(string xpsPath)
{
    using var archive = ZipFile.OpenRead(xpsPath);
    var pageEntries = archive.Entries
        .Where(entry => entry.FullName.EndsWith(".fpage", StringComparison.OrdinalIgnoreCase))
        .ToArray();
    if (pageEntries.Length != 1)
        throw new InvalidDataException("The embedded Glyphs fixture must contain exactly one FixedPage part.");

    var pagePartName = pageEntries[0].FullName;
    XDocument pageDocument;
    using (var pageStream = pageEntries[0].Open())
        pageDocument = XDocument.Load(pageStream);
    var pageRoot = pageDocument.Root
        ?? throw new InvalidDataException("The embedded Glyphs FixedPage has no XML root.");
    var glyphElements = pageRoot.DescendantsAndSelf()
        .Where(element => element.Name.LocalName == "Glyphs")
        .ToArray();
    if (glyphElements.Length != 1)
        throw new InvalidDataException("The embedded Glyphs fixture must contain exactly one Glyphs element.");

    var glyphElement = glyphElements[0];
    var fontUriText = (string?)glyphElement.Attribute("FontUri");
    if (string.IsNullOrWhiteSpace(fontUriText))
        throw new InvalidDataException("The XPS Glyphs element did not retain its FontUri attribute.");
    if ((string?)glyphElement.Attribute("UnicodeString") != "HOSACO")
        throw new InvalidDataException("The XPS Glyphs fixture UnicodeString changed unexpectedly.");

    var pageBaseUri = new Uri("http://xps.local/" + pagePartName.TrimStart('/'), UriKind.Absolute);
    if (!Uri.TryCreate(pageBaseUri, fontUriText, out var fontPartUri) ||
        !string.Equals(fontPartUri.Host, "xps.local", StringComparison.OrdinalIgnoreCase) ||
        !string.Equals(fontPartUri.Scheme, Uri.UriSchemeHttp, StringComparison.OrdinalIgnoreCase)) {
        throw new InvalidDataException("The XPS Glyphs FontUri is not an internal package part URI: " + fontUriText);
    }
    var fontPartName = Uri.UnescapeDataString(fontPartUri.AbsolutePath.TrimStart('/'));
    var fontEntry = archive.GetEntry(fontPartName);
    if (fontEntry == null || fontEntry.Length == 0)
        throw new InvalidDataException("The embedded XPS FontUri part is missing or empty: " + fontPartName);

    var lastSlash = pagePartName.LastIndexOf('/');
    var pageDirectory = lastSlash >= 0 ? pagePartName.Substring(0, lastSlash + 1) : string.Empty;
    var pageFileName = lastSlash >= 0 ? pagePartName.Substring(lastSlash + 1) : pagePartName;
    var relationshipsPart = pageDirectory + "_rels/" + pageFileName + ".rels";
    var relationshipsEntry = archive.GetEntry(relationshipsPart)
        ?? throw new InvalidDataException("The FixedPage relationships part is missing: " + relationshipsPart);

    XDocument relationshipsDocument;
    using (var relationshipsStream = relationshipsEntry.Open())
        relationshipsDocument = XDocument.Load(relationshipsStream);
    var relationshipRoot = relationshipsDocument.Root
        ?? throw new InvalidDataException("The FixedPage relationships XML has no root.");

    var hasRequiredFontRelationship = relationshipRoot.Elements()
        .Where(element => element.Name.LocalName == "Relationship")
        .Any(element =>
        {
            var type = (string?)element.Attribute("Type") ?? string.Empty;
            var target = (string?)element.Attribute("Target") ?? string.Empty;
            if (!type.Contains("required-resource", StringComparison.OrdinalIgnoreCase) ||
                string.IsNullOrWhiteSpace(target))
                return false;
            if (!Uri.TryCreate(pageBaseUri, target, out var targetUri) ||
                !string.Equals(targetUri.Host, "xps.local", StringComparison.OrdinalIgnoreCase))
                return false;
            var resolvedTarget = Uri.UnescapeDataString(targetUri.AbsolutePath.TrimStart('/'));
            return string.Equals(resolvedTarget, fontPartName, StringComparison.OrdinalIgnoreCase);
        });
    if (!hasRequiredFontRelationship)
        throw new InvalidDataException("The FixedPage does not contain a required-resource relationship to its embedded Glyphs FontUri.");

    var contentTypesEntry = archive.GetEntry("[Content_Types].xml")
        ?? throw new InvalidDataException("The XPS package has no [Content_Types].xml part.");
    XDocument contentTypesDocument;
    using (var contentTypesStream = contentTypesEntry.Open())
        contentTypesDocument = XDocument.Load(contentTypesStream);
    var contentTypesRoot = contentTypesDocument.Root
        ?? throw new InvalidDataException("The XPS content-types XML has no root.");

    var extension = System.IO.Path.GetExtension(fontPartName).TrimStart('.');
    var partNameWithSlash = "/" + fontPartName;
    var contentType = contentTypesRoot.Elements()
        .Where(element => element.Name.LocalName == "Override")
        .Where(element => string.Equals((string?)element.Attribute("PartName"), partNameWithSlash, StringComparison.OrdinalIgnoreCase))
        .Select(element => (string?)element.Attribute("ContentType"))
        .FirstOrDefault();
    if (string.IsNullOrWhiteSpace(contentType))
    {
        contentType = contentTypesRoot.Elements()
            .Where(element => element.Name.LocalName == "Default")
            .Where(element => string.Equals((string?)element.Attribute("Extension"), extension, StringComparison.OrdinalIgnoreCase))
            .Select(element => (string?)element.Attribute("ContentType"))
            .FirstOrDefault();
    }
    if (contentType != "application/vnd.ms-package.obfuscated-opentype" &&
        contentType != "application/vnd.ms-opentype")
        throw new InvalidDataException("The embedded XPS font has an unsupported or missing OpenType Content Type: " + (contentType ?? "<missing>"));

    // Independently validate the XPS package's embedded-font obfuscation before
    // submitting it to the native filter. This uses the documented XPS/WPF GUID
    // byte order and records only signature booleans; licensed font bytes remain
    // in memory and are never exported to diagnostic artifacts.
    if (fontEntry.Length > 64 * 1024 * 1024)
        throw new InvalidDataException("The embedded XPS font exceeds the diagnostic size limit.");
    byte[] rawFontBytes;
    using (var rawFontStream = fontEntry.Open())
    using (var rawFontBuffer = new MemoryStream())
    {
        rawFontStream.CopyTo(rawFontBuffer);
        rawFontBytes = rawFontBuffer.ToArray();
    }

    static bool HasOpenTypeSignature(byte[] bytes)
    {
        if (bytes.Length < 4) return false;
        return (bytes[0] == 0x00 && bytes[1] == 0x01 && bytes[2] == 0x00 && bytes[3] == 0x00) ||
               (bytes[0] == (byte)'O' && bytes[1] == (byte)'T' && bytes[2] == (byte)'T' && bytes[3] == (byte)'O') ||
               (bytes[0] == (byte)'t' && bytes[1] == (byte)'r' && bytes[2] == (byte)'u' && bytes[3] == (byte)'e') ||
               (bytes[0] == (byte)'t' && bytes[1] == (byte)'y' && bytes[2] == (byte)'p' && bytes[3] == (byte)'1') ||
               (bytes[0] == (byte)'t' && bytes[1] == (byte)'t' && bytes[2] == (byte)'c' && bytes[3] == (byte)'f');
    }

    var rawFontHasSfntSignature = HasOpenTypeSignature(rawFontBytes);
    var xpsDeobfuscatedFontHasSfntSignature = rawFontHasSfntSignature;
    if (contentType == "application/vnd.ms-package.obfuscated-opentype")
    {
        var fontGuidText = System.IO.Path.GetFileNameWithoutExtension(fontPartName);
        var canonicalGuidHex = Guid.Parse(fontGuidText).ToString("N");
        var guidBytes = Convert.FromHexString(canonicalGuidHex);
        var deobfuscatedBytes = (byte[])rawFontBytes.Clone();
        for (var index = 0; index < Math.Min(32, deobfuscatedBytes.Length); ++index)
            deobfuscatedBytes[index] ^= guidBytes[15 - (index % 16)];
        xpsDeobfuscatedFontHasSfntSignature = HasOpenTypeSignature(deobfuscatedBytes);
        Array.Clear(deobfuscatedBytes);
    }

    // Preserve markup and relationship evidence without exporting the embedded font bytes.
    // The system font is licensed test input; diagnostics retain only the part metadata and hash.
    var diagnosticDirectory = System.IO.Path.Combine(
        Environment.CurrentDirectory, "artifacts", "HOSACO-XPS-Glyphs-Diagnostics");
    Directory.CreateDirectory(diagnosticDirectory);

    File.WriteAllText(
        System.IO.Path.Combine(diagnosticDirectory, "Glyphs-element.xml"),
        glyphElement.ToString(SaveOptions.DisableFormatting),
        Encoding.UTF8);
    File.WriteAllText(
        System.IO.Path.Combine(diagnosticDirectory, "FixedPage.xml"),
        pageRoot.ToString(SaveOptions.DisableFormatting),
        Encoding.UTF8);

    var relationshipsDiagnosticPath = System.IO.Path.Combine(diagnosticDirectory, "FixedPage.rels");
    using (var relationshipsDiagnostic = File.Create(relationshipsDiagnosticPath))
    using (var relationshipsSource = relationshipsEntry.Open())
        relationshipsSource.CopyTo(relationshipsDiagnostic);

    var contentTypesDiagnosticPath = System.IO.Path.Combine(diagnosticDirectory, "Content_Types.xml");
    using (var contentTypesDiagnostic = File.Create(contentTypesDiagnosticPath))
    using (var contentTypesSource = contentTypesEntry.Open())
        contentTypesSource.CopyTo(contentTypesDiagnostic);

    string fontSha256;
    using (var fontHashStream = fontEntry.Open())
    using (var sha256 = SHA256.Create())
        fontSha256 = Convert.ToHexString(sha256.ComputeHash(fontHashStream));

    var manifest = new StringBuilder()
        .AppendLine("XPS embedded Glyphs fixture diagnostics")
        .AppendLine("FixedPage part: " + pagePartName)
        .AppendLine("Glyphs XML: " + glyphElement.ToString(SaveOptions.DisableFormatting))
        .AppendLine("FontUri attribute: " + fontUriText)
        .AppendLine("Resolved font part: " + fontPartName)
        .AppendLine("Font Content Type: " + contentType)
        .AppendLine("Font part bytes: " + fontEntry.Length)
        .AppendLine("Raw font has SFNT signature: " + rawFontHasSfntSignature)
        .AppendLine("XPS GUID-deobfuscated font has SFNT signature: " + xpsDeobfuscatedFontHasSfntSignature)
        .AppendLine("Font part SHA-256 (bytes not exported): " + fontSha256)
        .AppendLine("FixedPage relationship part: " + relationshipsPart)
        .ToString();
    File.WriteAllText(
        System.IO.Path.Combine(diagnosticDirectory, "manifest.txt"),
        manifest,
        Encoding.UTF8);

    Console.WriteLine("PASS: XPS package contains one Glyphs element, an internal embedded FontUri part, and its FixedPage required-resource relationship.");
    Console.WriteLine("Glyphs XML: " + glyphElement.ToString(SaveOptions.DisableFormatting));
    Console.WriteLine("Embedded FontUri part: " + fontPartName);
    Console.WriteLine("Embedded Font Content Type: " + contentType);
    Console.WriteLine("Embedded Font bytes: " + fontEntry.Length);
    Console.WriteLine("Raw font SFNT signature: " + rawFontHasSfntSignature);
    Console.WriteLine("XPS GUID-deobfuscated font SFNT signature: " + xpsDeobfuscatedFontHasSfntSignature);
    Console.WriteLine("Embedded Font SHA-256 (not exported): " + fontSha256);
    Console.WriteLine("Glyphs diagnostic markup/evidence: " + diagnosticDirectory);
}


static void DumpGlyphsPrintJobState(string printerName, int jobIdentifier)
{
    try
    {
        using var server = new LocalPrintServer();
        using var queue = server.GetPrintQueue(printerName);
        queue.Refresh();
        Console.Error.WriteLine("Glyphs diagnostic queue: " + queue.Name);
        Console.Error.WriteLine("Glyphs diagnostic port: " + queue.QueuePort.Name);

        var matchingJob = queue.GetPrintJobInfoCollection()
            .Cast<PrintSystemJobInfo>()
            .FirstOrDefault(item => item.JobIdentifier == jobIdentifier);
        if (matchingJob == null)
        {
            Console.Error.WriteLine("Glyphs diagnostic job is no longer present in the queue: " + jobIdentifier);
            return;
        }

        matchingJob.Refresh();
        Console.Error.WriteLine("Glyphs job identifier: " + matchingJob.JobIdentifier);
        Console.Error.WriteLine("Glyphs job name: " + matchingJob.JobName);
        Console.Error.WriteLine("Glyphs job status: " + matchingJob.JobStatus);
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("Could not query the failed Glyphs print job state: " + ex);
    }
}

static void VerifyGlyphsPdl(string path, string printerName, int jobIdentifier)
{
    try
    {
        VerifyPdl(path, "XPS embedded-font Glyphs");
    }
    catch
    {
        DumpGlyphsPrintJobState(printerName, jobIdentifier);
        throw;
    }

    var pdl = Encoding.ASCII.GetString(File.ReadAllBytes(System.IO.Path.GetFullPath(path)));
    var contourCount = 0;
    var coordinatePairCount = 0;
    var cursor = 0;

    while (true)
    {
        var command = pdl.IndexOf(";PD", cursor, StringComparison.Ordinal);
        if (command < 0) break;
        var end = pdl.IndexOf(';', command + 3);
        if (end < 0)
            throw new InvalidDataException("A Glyphs PDL pen-down contour is not terminated.");

        var coordinateText = pdl.Substring(command + 3, end - command - 3);
        var values = coordinateText.Split(',');
        if (values.Length < 2 || values.Length % 2 != 0)
            throw new InvalidDataException("A Glyphs PDL pen-down contour has malformed coordinate pairs.");

        contourCount++;
        coordinatePairCount += values.Length / 2;
        cursor = end;
    }

    if (contourCount < 6 || coordinatePairCount < 60)
        throw new InvalidDataException(
            "The Glyphs PDL did not contain enough font-outline contours/points. Contours=" +
            contourCount + "; coordinate pairs=" + coordinatePairCount + ".");

    Console.WriteLine("PASS: Glyphs PDL contains " + contourCount +
                      " pen-down contours and " + coordinatePairCount +
                      " coordinate pairs (not merely a non-empty capture).");
}

static int PrintPersianRtlSmoke(string printerName, string outputPath)
{
    var capturePath = System.IO.Path.GetFullPath(outputPath);
    PrepareCapturePath(capturePath);

    var fixturePath = capturePath + ".persian-rtl-fixture.xps";
    if (File.Exists(fixturePath))
        File.Delete(fixturePath);

    CreatePersianRtlXpsPackage(fixturePath);
    VerifyPersianRtlXpsPackage(fixturePath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();
    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The Persian RTL test queue could not be opened: " + printerName);

    var queuePort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
    if (!string.Equals(queuePort, capturePath, StringComparison.OrdinalIgnoreCase))
        throw new InvalidOperationException(
            "The Persian RTL capture path must match the selected queue's existing File Port. Queue port: " +
            queuePort + "; requested capture: " + capturePath);

    var job = queue.AddJob("HOSACO Persian RTL horizontal Glyphs fixture", fixturePath, false);
    Console.WriteLine("Submitted Persian RTL WPF/XPS Glyphs job. Job ID: " + job.JobIdentifier);
    Console.WriteLine("Persian RTL queue: " + queue.Name);
    Console.WriteLine("Persian RTL queue port: " + queue.QueuePort.Name);
    return job.JobIdentifier;
}

static void CreatePersianRtlXpsPackage(string xpsPath)
{
    const double pageWidthDip = 816.0;
    const double pageHeightDip = 1056.0;

    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };

    // Use WPF text layout rather than a hand-authored Glyphs record: this asks
    // the Windows text stack to shape a real Persian phrase and serialize its
    // visual result as XPS Glyphs with explicit glyph indices and RTL metadata.
    var text = new TextBlock
    {
        Text = "\u0633\u0644\u0627\u0645 \u062F\u0646\u06CC\u0627",
        FontFamily = new System.Windows.Media.FontFamily("Segoe UI"),
        FontSize = 72.0,
        FlowDirection = System.Windows.FlowDirection.RightToLeft,
        Language = System.Windows.Markup.XmlLanguage.GetLanguage("fa-IR"),
        TextAlignment = TextAlignment.Right,
        TextWrapping = TextWrapping.NoWrap,
        Foreground = System.Windows.Media.Brushes.Black,
        Width = 620.0,
        Height = 128.0
    };
    FixedPage.SetLeft(text, 96.0);
    FixedPage.SetTop(text, 220.0);
    page.Children.Add(text);
    document.Pages.Add(new PageContent { Child = page });

    var xpsDocument = new XpsDocument(xpsPath, FileAccess.ReadWrite);
    try
    {
        var writer = XpsDocument.CreateXpsDocumentWriter(xpsDocument);
        writer.Write(document);
    }
    finally
    {
        xpsDocument.Close();
    }

    Console.WriteLine("Created WPF/XPS Persian text fixture: سلام دنیا (fa-IR, FlowDirection=RightToLeft).");
}

static void VerifyPersianRtlXpsPackage(string xpsPath)
{
    using var archive = ZipFile.OpenRead(xpsPath);
    var pageEntries = archive.Entries
        .Where(entry => entry.FullName.EndsWith(".fpage", StringComparison.OrdinalIgnoreCase))
        .ToArray();
    if (pageEntries.Length != 1)
        throw new InvalidDataException(
            "The Persian RTL fixture must contain exactly one FixedPage part; found " + pageEntries.Length + ".");

    XDocument pageDocument;
    using (var pageStream = pageEntries[0].Open())
        pageDocument = XDocument.Load(pageStream);

    var pageRoot = pageDocument.Root
        ?? throw new InvalidDataException("The Persian RTL FixedPage has no XML root.");
    var glyphElements = pageRoot.DescendantsAndSelf()
        .Where(element => element.Name.LocalName == "Glyphs")
        .ToArray();
    if (glyphElements.Length == 0)
        throw new InvalidDataException("The WPF Persian text fixture was not serialized as XPS Glyphs.");

    var rtlGlyphRuns = glyphElements.Where(element =>
    {
        var bidiText = (string?)element.Attribute("BidiLevel");
        return int.TryParse(bidiText, out var bidiLevel) && (bidiLevel & 1) == 1;
    }).ToArray();

    if (rtlGlyphRuns.Length == 0)
        throw new InvalidDataException(
            "The XPS fixture contains no odd-BidiLevel Glyphs run; it does not prove right-to-left shaping.");

    foreach (var glyph in rtlGlyphRuns)
    {
        var indices = (string?)glyph.Attribute("Indices");
        if (string.IsNullOrWhiteSpace(indices))
            throw new InvalidDataException(
                "An RTL Glyphs run has no explicit Indices mapping; the native filter cannot shape it safely.");

        var sideways = (string?)glyph.Attribute("IsSideways");
        if (string.Equals(sideways, "true", StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException(
                "The Persian RTL fixture unexpectedly serializes IsSideways=true instead of horizontal text.");
    }

    var hasPersianUnicode = rtlGlyphRuns.Any(glyph =>
    {
        var value = (string?)glyph.Attribute("UnicodeString") ?? string.Empty;
        return value.Any(ch => ch >= '\u0600' && ch <= '\u06FF');
    });
    if (!hasPersianUnicode)
        throw new InvalidDataException(
            "Odd-BidiLevel Glyphs were found, but none retains the expected Arabic/Persian Unicode text.");

    Console.WriteLine("PASS: XPS package contains " + rtlGlyphRuns.Length +
        " shaped Persian RTL Glyphs run(s), odd BidiLevel, explicit Indices and IsSideways=false.");
}

static void VerifyPersianRtlPdl(string path, string printerName, int jobIdentifier)
{
    try
    {
        VerifyPdl(path, "XPS Persian RTL Glyphs");
    }
    catch
    {
        DumpGlyphsPrintJobState(printerName, jobIdentifier);
        throw;
    }

    var pdl = Encoding.ASCII.GetString(File.ReadAllBytes(System.IO.Path.GetFullPath(path)));
    long currentX = 0;
    long currentY = 0;
    long minX = long.MaxValue;
    long minY = long.MaxValue;
    long maxX = long.MinValue;
    long maxY = long.MinValue;
    var penDownPointCount = 0;

    // The production protocol is in PR mode, so integrate each coordinate pair
    // as a delta. Bounds are measured only while the pen is down; PU travel to
    // the current-head-relative page position is not part of the text outline.
    foreach (var rawCommand in pdl.Split(';'))
    {
        var command = rawCommand.Trim();
        var penDown = false;
        string coordinates;

        if (command.StartsWith("PD", StringComparison.Ordinal))
        {
            penDown = true;
            coordinates = command.Substring(2);
        }
        else if (command.StartsWith("PU", StringComparison.Ordinal))
        {
            coordinates = command.Substring(2);
        }
        else
        {
            continue;
        }

        if (string.IsNullOrWhiteSpace(coordinates))
            continue;

        var values = coordinates.Split(',');
        if (values.Length == 0 || values.Length % 2 != 0)
            throw new InvalidDataException("Persian RTL PDL contains an incomplete relative coordinate pair.");

        for (var index = 0; index < values.Length; index += 2)
        {
            if (!long.TryParse(values[index], System.Globalization.NumberStyles.Integer,
                    System.Globalization.CultureInfo.InvariantCulture, out var deltaX) ||
                !long.TryParse(values[index + 1], System.Globalization.NumberStyles.Integer,
                    System.Globalization.CultureInfo.InvariantCulture, out var deltaY))
                throw new InvalidDataException("Persian RTL PDL contains a non-integer device coordinate.");

            currentX = checked(currentX + deltaX);
            currentY = checked(currentY + deltaY);
            if (!penDown)
                continue;

            penDownPointCount++;
            minX = Math.Min(minX, currentX);
            minY = Math.Min(minY, currentY);
            maxX = Math.Max(maxX, currentX);
            maxY = Math.Max(maxY, currentY);
        }
    }

    if (penDownPointCount < 60 || minX == long.MaxValue || minY == long.MaxValue)
        throw new InvalidDataException(
            "Persian RTL Glyphs did not produce enough pen-down outline coordinates. Points=" +
            penDownPointCount + ".");

    var horizontalSpan = maxX - minX;
    var verticalSpan = maxY - minY;
    if (horizontalSpan <= verticalSpan * 1.25)
        throw new InvalidDataException(
            "Persian RTL text outline is not demonstrably horizontal. X span=" + horizontalSpan +
            "; Y span=" + verticalSpan + "; required X/Y ratio > 1.25.");

    var ratio = ((double)horizontalSpan / Math.Max(1L, verticalSpan))
        .ToString("F2", System.Globalization.CultureInfo.InvariantCulture);
    Console.WriteLine("PASS: Persian RTL outline remains horizontal in HC-630 PDL. " +
        "X span=" + horizontalSpan + "; Y span=" + verticalSpan +
        "; X/Y=" + ratio + "; pen-down points=" + penDownPointCount + ".");
}

static void CreatePathGeometryXpsPackage(string xpsPath)
{
    const double pageWidthDip = 816.0;
    const double pageHeightDip = 1056.0;

    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new System.Windows.Size(pageWidthDip, pageHeightDip);
    var page = new FixedPage { Width = pageWidthDip, Height = pageHeightDip };

    var geometry = PathGeometry.CreateFromGeometry(
        System.Windows.Media.Geometry.Parse(
            "F1 M 0,0 C 0,225.44 -182.88,408.16 -408.32,408.16 " +
            "-633.76,408.16 -816.48,225.44 -816.48,0 " +
            "-816.48,-225.44 -633.76,-408.16 -408.32,-408.16 " +
            "-182.88,-408.16 0,-225.44 0,0 z"));

    var outline = new System.Windows.Shapes.Path
    {
        Data = geometry,
        RenderTransform = new TranslateTransform(816.48, 527.84),
        Clip = System.Windows.Media.Geometry.Parse(
            "M -816.48,-408.8 L -0.48,-408.8 -0.48,408.96 -816.48,408.96 z"),
        Stroke = System.Windows.Media.Brushes.Black,
        StrokeThickness = 0.96,
        Fill = System.Windows.Media.Brushes.Transparent
    };

    page.Children.Add(outline);
    var pageContent = new PageContent { Child = page };
    document.Pages.Add(pageContent);

    // Create a real OPC/XPS package first. The next step rewrites only the
    // FixedPage markup so the filter receives the exact verbose property form.
    var xpsDocument = new XpsDocument(xpsPath, FileAccess.ReadWrite);
    try
    {
        var writer = XpsDocument.CreateXpsDocumentWriter(xpsDocument);
        writer.Write(document);
    }
    finally
    {
        xpsDocument.Close();
    }
}

static void RewritePathDataAsPathGeometryProperty(string xpsPath)
{
    string pagePartName;
    byte[] rewrittenPageBytes;

    using (var archive = ZipFile.Open(xpsPath, ZipArchiveMode.Update))
    {
        var pageEntries = archive.Entries
            .Where(entry => entry.FullName.EndsWith(".fpage", StringComparison.OrdinalIgnoreCase))
            .ToArray();
        if (pageEntries.Length != 1)
            throw new InvalidDataException("The direct PathGeometry fixture must contain exactly one FixedPage part; found " + pageEntries.Length + ".");

        var pageEntry = pageEntries[0];
        pagePartName = pageEntry.FullName;
        XDocument pageDocument;
        using (var pageStream = pageEntry.Open())
            pageDocument = XDocument.Load(pageStream, LoadOptions.PreserveWhitespace);

        var pageRoot = pageDocument.Root ?? throw new InvalidDataException("FixedPage XML has no document element.");
        XNamespace pageNamespace = pageRoot.Name.Namespace;
        var pathElements = pageRoot.DescendantsAndSelf()
            .Where(element => element.Name.LocalName == "Path")
            .ToArray();
        if (pathElements.Length != 1)
            throw new InvalidDataException("The direct PathGeometry fixture must contain exactly one Path element; found " + pathElements.Length + ".");

        var pathElement = pathElements[0];
        var dataAttribute = pathElement.Attribute("Data");
        var dataProperty = pathElement.Elements()
            .SingleOrDefault(element => element.Name.LocalName == "Path.Data");

        string figures;
        string fillRule = "NonZero";
        XElement geometryElement;

        if (dataAttribute != null)
        {
            figures = dataAttribute.Value.Trim();
            dataAttribute.Remove();
            if (dataProperty != null)
                throw new InvalidDataException("The generated XPS Path contains both Data attribute and Path.Data property sources.");

            figures = NormalizeFiguresAndFillRule(figures, ref fillRule);
            geometryElement = new XElement(
                pageNamespace + "PathGeometry",
                new XAttribute("Figures", figures),
                new XAttribute("FillRule", fillRule));
            dataProperty = new XElement(pageNamespace + "Path.Data", geometryElement);
            pathElement.Add(dataProperty);
        }
        else
        {
            if (dataProperty == null)
                throw new InvalidDataException("The generated XPS Path has neither a Data attribute nor a Path.Data property element.");

            geometryElement = dataProperty.Elements()
                .SingleOrDefault(element => element.Name.LocalName == "PathGeometry")
                ?? throw new InvalidDataException("The generated Path.Data property does not contain one direct PathGeometry element.");

            var figuresAttribute = geometryElement.Attribute("Figures");
            if (figuresAttribute == null || string.IsNullOrWhiteSpace(figuresAttribute.Value))
                throw new InvalidDataException("The generated PathGeometry does not have a non-empty Figures attribute.");

            figures = NormalizeFiguresAndFillRule(figuresAttribute.Value, ref fillRule);
            figuresAttribute.Value = figures;
            geometryElement.SetAttributeValue("FillRule", fillRule);
        }

        // Exercise the Geometry-local transform as well. This must transform
        // Path.Data only; Path.Clip remains in the Path element's coordinate space.
        geometryElement.SetAttributeValue("Transform", "1,0,0,1,1,2");

        using (var memory = new MemoryStream())
        {
            var settings = new XmlWriterSettings
            {
                Encoding = new UTF8Encoding(false),
                Indent = false,
                CloseOutput = false
            };
            using (var xmlWriter = XmlWriter.Create(memory, settings))
                pageDocument.Save(xmlWriter);
            rewrittenPageBytes = memory.ToArray();
        }

        pageEntry.Delete();
        var replacement = archive.CreateEntry(pagePartName, CompressionLevel.Optimal);
        using var target = replacement.Open();
        target.Write(rewrittenPageBytes, 0, rewrittenPageBytes.Length);
    }

    // Re-open the XPS package and verify the literal markup passed to AddJob.
    using (var archive = ZipFile.OpenRead(xpsPath))
    {
        var pageEntry = archive.GetEntry(pagePartName)
            ?? throw new InvalidDataException("Rewritten FixedPage part is missing from the XPS package.");
        using var pageStream = pageEntry.Open();
        var pageDocument = XDocument.Load(pageStream);
        var pageRoot = pageDocument.Root ?? throw new InvalidDataException("Rewritten FixedPage XML has no document element.");
        var pathElement = pageRoot.DescendantsAndSelf().Single(element => element.Name.LocalName == "Path");
        var dataProperty = pathElement.Elements().Single(element => element.Name.LocalName == "Path.Data");
        var geometryElement = dataProperty.Elements().Single(element => element.Name.LocalName == "PathGeometry");
        var figures = (string?)geometryElement.Attribute("Figures");
        var transform = (string?)geometryElement.Attribute("Transform");
        if (string.IsNullOrWhiteSpace(figures) || transform != "1,0,0,1,1,2")
            throw new InvalidDataException("The fixed XPS fixture did not retain the expected PathGeometry Figures/Transform attributes.");

        Console.WriteLine("PASS: exact XPS markup verified: <Path.Data><PathGeometry Figures=... FillRule=NonZero Transform=1,0,0,1,1,2 /></Path.Data>.");
        Console.WriteLine("FixedPage part: " + pagePartName);
    }
}

static void RewritePathDataAsPathFigureSegmentsProperty(string xpsPath)
{
    string pagePartName;
    using (var archive = ZipFile.Open(xpsPath, ZipArchiveMode.Update))
    {
        var pageEntries = archive.Entries
            .Where(entry => entry.FullName.EndsWith(".fpage", StringComparison.OrdinalIgnoreCase))
            .ToArray();
        if (pageEntries.Length != 1)
            throw new InvalidDataException("The PathFigure fixture must contain exactly one FixedPage part.");

        var pageEntry = pageEntries[0];
        pagePartName = pageEntry.FullName;
        XDocument pageDocument;
        using (var pageStream = pageEntry.Open())
            pageDocument = XDocument.Load(pageStream, LoadOptions.PreserveWhitespace);

        var pageRoot = pageDocument.Root ?? throw new InvalidDataException("FixedPage XML has no document element.");
        XNamespace ns = pageRoot.Name.Namespace;
        var pathElement = pageRoot.DescendantsAndSelf()
            .Single(element => element.Name.LocalName == "Path");
        pathElement.Attribute("Data")?.Remove();
        pathElement.Elements().Where(element => element.Name.LocalName == "Path.Data").Remove();
        pathElement.SetAttributeValue("RenderTransform", "1,0,0,1,100,100");
        pathElement.Attribute("Clip")?.Remove();

        var segments = new XElement(ns + "PathFigure.Segments",
            new XElement(ns + "LineSegment", new XAttribute("Point", "100,0")),
            new XElement(ns + "PolyLineSegment", new XAttribute("Points", "100,100 0,100")),
            new XElement(ns + "BezierSegment",
                new XAttribute("Point1", "0,80"),
                new XAttribute("Point2", "20,80"),
                new XAttribute("Point3", "20,100")),
            new XElement(ns + "PolyBezierSegment",
                new XAttribute("Points", "30,100 30,80 40,80 50,80 50,100 60,100")),
            new XElement(ns + "QuadraticBezierSegment",
                new XAttribute("Point1", "70,100"),
                new XAttribute("Point2", "70,80")),
            new XElement(ns + "PolyQuadraticBezierSegment",
                new XAttribute("Points", "70,60 80,60 80,40 90,40")),
            new XElement(ns + "ArcSegment",
                new XAttribute("Size", "10,10"),
                new XAttribute("RotationAngle", "0"),
                new XAttribute("IsLargeArc", "False"),
                new XAttribute("SweepDirection", "Clockwise"),
                new XAttribute("Point", "100,40")),
            new XElement(ns + "LineSegment", new XAttribute("Point", "0,0")));

        var figure = new XElement(ns + "PathFigure",
            new XAttribute("StartPoint", "0,0"),
            new XAttribute("IsClosed", "True"),
            new XAttribute("IsFilled", "False"),
            segments);
        var geometry = new XElement(ns + "PathGeometry",
            new XAttribute("FillRule", "NonZero"),
            new XAttribute("Transform", "1,0,0,1,2,3"),
            new XElement(ns + "PathGeometry.Figures", figure));
        pathElement.Add(new XElement(ns + "Path.Data", geometry));

        using var memory = new MemoryStream();
        var settings = new XmlWriterSettings
        {
            Encoding = new UTF8Encoding(false),
            Indent = false,
            CloseOutput = false
        };
        using (var writer = XmlWriter.Create(memory, settings))
            pageDocument.Save(writer);
        var bytes = memory.ToArray();

        pageEntry.Delete();
        var replacement = archive.CreateEntry(pagePartName, CompressionLevel.Optimal);
        using var target = replacement.Open();
        target.Write(bytes, 0, bytes.Length);
    }

    using (var archive = ZipFile.OpenRead(xpsPath))
    {
        var pageEntry = archive.GetEntry(pagePartName)
            ?? throw new InvalidDataException("Rewritten PathFigure FixedPage part is missing.");
        using var pageStream = pageEntry.Open();
        var pageDocument = XDocument.Load(pageStream);
        var pageRoot = pageDocument.Root ?? throw new InvalidDataException("Rewritten FixedPage has no root.");
        var pathElement = pageRoot.DescendantsAndSelf().Single(element => element.Name.LocalName == "Path");
        var geometry = pathElement.Descendants().Single(element => element.Name.LocalName == "PathGeometry");
        var figure = geometry.Descendants().Single(element => element.Name.LocalName == "PathFigure");
        var actualSegments = figure.Descendants()
            .Where(element => element.Parent?.Name.LocalName == "PathFigure.Segments")
            .Select(element => element.Name.LocalName)
            .ToArray();
        var expectedSegments = new[]
        {
            "LineSegment", "PolyLineSegment", "BezierSegment", "PolyBezierSegment",
            "QuadraticBezierSegment", "PolyQuadraticBezierSegment", "ArcSegment", "LineSegment"
        };
        if (!actualSegments.SequenceEqual(expectedSegments) ||
            (string?)figure.Attribute("StartPoint") != "0,0" ||
            (string?)geometry.Attribute("Transform") != "1,0,0,1,2,3")
            throw new InvalidDataException("The rewritten XPS PathFigure segment fixture did not retain the expected explicit child markup.");

        Console.WriteLine("PASS: exact XPS markup verified: Path.Data/PathGeometry.Figures/PathFigure with line, polyline, cubic, polycubic, quadratic, polyquadratic, and arc segments.");
    }
}

static string NormalizeFiguresAndFillRule(string data, ref string fillRule)
{
    var figures = data.Trim();

    // WPF's abbreviated geometry serialization may attach the fill-rule
    // marker directly to the first Move command (for example, "F1M0,0...").
    // In OpenXPS, FillRule is a separate PathGeometry attribute and Figures
    // must contain only the PathFigure collection text.
    bool HasMarkerPayload() =>
        figures.Length == 2 || char.IsWhiteSpace(figures[2]) ||
        figures[2] == 'M' || figures[2] == 'm';

    if (figures.StartsWith("F1", StringComparison.Ordinal) && HasMarkerPayload())
    {
        fillRule = "NonZero";
        figures = figures.Length == 2 ? string.Empty : figures[2..].TrimStart();
    }
    else if (figures.StartsWith("F0", StringComparison.Ordinal) && HasMarkerPayload())
    {
        fillRule = "EvenOdd";
        figures = figures.Length == 2 ? string.Empty : figures[2..].TrimStart();
    }

    if (string.IsNullOrWhiteSpace(figures))
        throw new InvalidDataException("PathGeometry Figures data is empty after fill-rule normalization.");
    if (figures[0] != 'M' && figures[0] != 'm')
        throw new InvalidDataException("PathGeometry Figures must start with an explicit Move command after fill-rule normalization.");
    if (figures.StartsWith("F0", StringComparison.Ordinal) ||
        figures.StartsWith("F1", StringComparison.Ordinal))
        throw new InvalidDataException("PathGeometry Figures still contains an embedded fill-rule marker.");
    return figures;
}

static void PrintGdiCustomSizeControl(string printerName, int widthHundredthsInch, int heightHundredthsInch)
{
    using var document = new PrintDocument();
    document.PrinterSettings.PrinterName = printerName;
    if (!document.PrinterSettings.IsValid)
        throw new InvalidOperationException("The selected GDI custom-size queue is unavailable: " + printerName);

    document.DocumentName = "HOSACO CI GDI CUSTOMSIZE control";
    document.PrintController = new StandardPrintController();
    document.DefaultPageSettings.Margins = new Margins(0, 0, 0, 0);
    document.DefaultPageSettings.PaperSize = new PaperSize(
        "HC-630 CUSTOMSIZE control",
        widthHundredthsInch,
        heightHundredthsInch);

    var pageEventReached = false;
    document.PrintPage += (_, e) =>
    {
        // Explicit dimensions exercise the driver's DEVMODE/custom-form path.
        // This control does not draw geometry or target a physical plotter.
        pageEventReached = true;
        e.HasMorePages = false;
    };

    document.Print();

    if (!pageEventReached)
        throw new InvalidOperationException("GDI CUSTOMSIZE control returned without reaching PrintPage.");
}

static void RunNativeGdiVectorFilePortSmoke(
    string printerName,
    string capturePath,
    bool requireCurrentHeadOrigin = true,
    int? widthHundredthsInch = null,
    int? heightHundredthsInch = null,
    int? customWidthMm = null,
    int? customLengthMm = null)
{
    var fullCapturePath = System.IO.Path.GetFullPath(capturePath);
    using (var server = new LocalPrintServer())
    using (var queue = server.GetPrintQueue(printerName))
    {
        queue.Refresh();
        var configuredPort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
        if (!string.Equals(configuredPort, fullCapturePath, StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidOperationException(
                "Refusing native GDI test because the selected queue does not target the requested Local File Port. Queue port: " +
                configuredPort + "; requested capture: " + fullCapturePath);
        }
    }

    PrepareCapturePath(fullCapturePath);
    PrintNativeGdiVector(printerName, widthHundredthsInch, heightHundredthsInch, customWidthMm, customLengthMm);
    VerifyPdl(fullCapturePath, "Native Win32 GDI", requireCurrentHeadOrigin);
    VerifyNativeGdiShapeCoverage(fullCapturePath);
}

static void RunNativeGdiOffsetFilePortSmoke(
    string printerName, string capturePath, int mediaWidthMm, int mediaLengthMm,
    int offsetXmm, int offsetYmm)
{
    var fullCapturePath = System.IO.Path.GetFullPath(capturePath);
    using (var server = new LocalPrintServer())
    using (var queue = server.GetPrintQueue(printerName))
    {
        queue.Refresh();
        var configuredPort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
        if (!string.Equals(configuredPort, fullCapturePath, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException(
                "Refusing GDI offset probe because the selected queue does not target the requested Local File Port. Queue port: " +
                configuredPort + "; requested capture: " + fullCapturePath);
    }

    PrepareCapturePath(fullCapturePath);
    PrintNativeGdiOffsetProbe(printerName, fullCapturePath, mediaWidthMm, mediaLengthMm, offsetXmm, offsetYmm);
    VerifyPdl(fullCapturePath, "Native GDI Job Offset", requireCurrentHeadOrigin: true);
}

static IntPtr CreatePrinterDeviceContext(
    string printerName,
    int? widthHundredthsInch = null,
    int? heightHundredthsInch = null,
    int? customWidthMm = null,
    int? customLengthMm = null,
    int? offsetXmm = null,
    int? offsetYmm = null)
{
    IntPtr printer = IntPtr.Zero;
    IntPtr devMode = IntPtr.Zero;
    try
    {
        if (!NativeGdi.OpenPrinterW(printerName, out printer, IntPtr.Zero))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error,
                "OpenPrinterW failed before native GDI CreateDC for '" + printerName + "'.");
        }

        // Always request the queue's complete public + private DEVMODE from
        // the spooler. Several Unidrv builds reject a null DEVMODE in CreateDC
        // with ERROR_INSUFFICIENT_BUFFER (122), even when the queue is valid.
        var requiredBytes = NativeGdi.DocumentPropertiesW(
            IntPtr.Zero, printer, printerName, IntPtr.Zero, IntPtr.Zero, 0);
        if (requiredBytes <= 0 || requiredBytes > 1024 * 1024)
        {
            throw new InvalidOperationException(
                "DocumentPropertiesW size query returned " + requiredBytes +
                " for queue '" + printerName + "'.");
        }

        devMode = Marshal.AllocHGlobal(requiredBytes);
        var result = NativeGdi.DocumentPropertiesW(
            IntPtr.Zero, printer, printerName, devMode, IntPtr.Zero, NativeGdi.DM_OUT_BUFFER);
        if (result != NativeGdi.IDOK)
        {
            throw new InvalidOperationException(
                "DocumentPropertiesW(DM_OUT_BUFFER) returned " + result +
                " for queue '" + printerName + "'.");
        }

        // DEVMODEW.dmSize and dmDriverExtra are WORDs at byte offsets 68 and 70.
        var publicSize = unchecked((ushort)Marshal.ReadInt16(devMode, 68));
        var privateSize = unchecked((ushort)Marshal.ReadInt16(devMode, 70));
        if (publicSize < 72 || publicSize + privateSize > requiredBytes)
        {
            throw new InvalidOperationException(
                "DocumentPropertiesW returned inconsistent DEVMODE sizes: buffer=" +
                requiredBytes + ", dmSize=" + publicSize + ", dmDriverExtra=" + privateSize + ".");
        }
        Console.WriteLine("Printer DEVMODE: buffer=" + requiredBytes +
            "; dmSize=" + publicSize + "; dmDriverExtra=" + privateSize + ".");

        var hasHundredthsInchMedia = widthHundredthsInch.HasValue || heightHundredthsInch.HasValue;
        var hasMillimetreMedia = customWidthMm.HasValue || customLengthMm.HasValue;
        var hasOffsetSettings = offsetXmm.HasValue || offsetYmm.HasValue;
        if (hasOffsetSettings && (!offsetXmm.HasValue || !offsetYmm.HasValue))
            throw new ArgumentException("Both GDI Job Offset X and Y values must be supplied together.");
        if (hasOffsetSettings && !hasMillimetreMedia)
            throw new ArgumentException("The GDI Job Offset probe requires explicit millimetre media dimensions.");
        if (hasHundredthsInchMedia || hasMillimetreMedia || hasOffsetSettings)
        {
            if (hasHundredthsInchMedia && (!widthHundredthsInch.HasValue || !heightHundredthsInch.HasValue))
                throw new ArgumentException("Both custom GDI hundredths-inch axes must be supplied.");
            if (hasMillimetreMedia && (!customWidthMm.HasValue || !customLengthMm.HasValue))
                throw new ArgumentException("Both custom GDI millimetre axes must be supplied.");
            if (hasHundredthsInchMedia && hasMillimetreMedia)
                throw new ArgumentException("Use either hundredths-inch or millimetre DEVMODE dimensions, not both.");

            // DEVMODEW stores representable public paper axes as signed SHORTs
            // in tenths of a millimetre. For roll lengths above 3276 mm the
            // public Y field must be cleared while HOSACO's private DEVMODE
            // retains the exact full feed length.
            var widthMm = hasMillimetreMedia
                ? customWidthMm!.Value
                : (int)Math.Round(widthHundredthsInch!.Value * 0.254, MidpointRounding.AwayFromZero);
            var heightMm = hasMillimetreMedia
                ? customLengthMm!.Value
                : (int)Math.Round(heightHundredthsInch!.Value * 0.254, MidpointRounding.AwayFromZero);
            if (widthMm < 30 || widthMm > 630 || heightMm < 30 || heightMm > 4980)
                throw new ArgumentOutOfRangeException(nameof(customWidthMm),
                    "Custom GDI media is outside the HC-630 X/Y range.");

            const int dmPaperLength = 0x00000004;
            const int dmPaperWidth = 0x00000008;
            const int dmPaperSize = 0x00000002;
            const int dmFormName = 0x00010000;
            const short dmPaperUser = 256;
            var fields = Marshal.ReadInt32(devMode, 72);
            string? customFormName = null;
            if (heightMm > 3276)
            {
                // A long roll cannot be expressed by DEVMODEW's SHORT axes.
                // Register a per-user Windows form in thousandths of a mm and
                // select it by DM_FORMNAME so GDI obtains the real page size.
                customFormName = $"HC630_{widthMm}x{heightMm}_V166";
                var form = new NativeGdi.FORM_INFO_1W
                {
                    Flags = 0x00000001, // FORM_USER
                    Name = customFormName,
                    Size = new NativeGdi.SIZEL
                    {
                        cx = checked(widthMm * 1000),
                        cy = checked(heightMm * 1000)
                    },
                    ImageableArea = new NativeGdi.RECTL
                    {
                        left = 0,
                        top = 0,
                        right = checked(widthMm * 1000),
                        bottom = checked(heightMm * 1000)
                    }
                };
                if (!NativeGdi.AddFormW(printer, 1, ref form))
                {
                    var addFormError = Marshal.GetLastWin32Error();
                    if (addFormError != 80 && addFormError != 183)
                        throw new System.ComponentModel.Win32Exception(addFormError,
                            "AddFormW failed for the HC-630 long-roll form " + customFormName + ".");
                }
                fields &= ~(dmPaperSize | dmPaperWidth | dmPaperLength);
                fields |= dmFormName;
                Marshal.WriteInt32(devMode, 72, fields);
                Marshal.WriteInt16(devMode, 78, 0);
                Marshal.WriteInt16(devMode, 80, 0);
                Marshal.WriteInt16(devMode, 82, 0);
                var formNameBytes = Encoding.Unicode.GetBytes(customFormName + "\0");
                if (formNameBytes.Length > 64)
                    throw new InvalidDataException("HC-630 custom form name exceeds DEVMODEW.dmFormName.");
                Marshal.Copy(formNameBytes, 0, IntPtr.Add(devMode, 102), formNameBytes.Length);
                Console.WriteLine("AddFormW registered/selected long-roll form: " + customFormName +
                    " (" + widthMm + "x" + heightMm + " mm).");
            }
            else
            {
                fields &= ~dmFormName;
                fields |= dmPaperWidth | dmPaperLength;
                Marshal.WriteInt32(devMode, 72, fields);
                Marshal.WriteInt16(devMode, 78, dmPaperUser);
                Marshal.WriteInt16(devMode, 82, checked((short)(widthMm * 10)));
                Marshal.WriteInt16(devMode, 80, checked((short)(heightMm * 10)));
            }

            // Unidrv stores its own private DEVMODE first, followed by the
            // OEM_DMEXTRA blocks supplied by UI plug-ins. The HOSACO OEM header
            // is therefore NOT necessarily at publicSize. Match Microsoft's
            // GET_UNIDRV_PRIVATE_DEVMODE_SIZE macro: UNIDRV_PRIVATE_DEVMODE has
            // four reserved WORDs followed by wSize at byte offset 8.
            const int unidrvPrivateSizeFieldOffset = 8;
            if (privateSize <= unidrvPrivateSizeFieldOffset + sizeof(ushort))
                throw new InvalidOperationException(
                    "The selected Unidrv queue returned no room for its UNIDRV_PRIVATE_DEVMODE size field: dmDriverExtra=" +
                    privateSize + " bytes.");
            var unidrvPrivateSize = unchecked((ushort)Marshal.ReadInt16(
                devMode, publicSize + unidrvPrivateSizeFieldOffset));
            if (unidrvPrivateSize < unidrvPrivateSizeFieldOffset + sizeof(ushort) ||
                unidrvPrivateSize > privateSize)
                throw new InvalidOperationException(
                    "Unidrv returned an invalid private DEVMODE size: wSize=" + unidrvPrivateSize +
                    "; dmDriverExtra=" + privateSize + ".");
            var hosacoPrivateSize = privateSize - unidrvPrivateSize;
            if (hosacoPrivateSize < 48)
                throw new InvalidOperationException(
                    "The Unidrv OEM private area is too small for HOSACO: Unidrv=" +
                    unidrvPrivateSize + " bytes; remaining OEM area=" + hosacoPrivateSize +
                    " bytes; expected at least 48.");
            var privateOffset = publicSize + unidrvPrivateSize;
            if (privateOffset + 48 > requiredBytes)
                throw new InvalidOperationException(
                    "The computed HOSACO OEM DEVMODE offset exceeds the returned buffer: offset=" +
                    privateOffset + "; buffer=" + requiredBytes + ".");
            Console.WriteLine("Unidrv DEVMODE layout: Unidrv private=" + unidrvPrivateSize +
                " bytes; HOSACO OEM private=" + hosacoPrivateSize +
                " bytes; HOSACO offset=" + privateOffset + ".");
            var signature = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 4));
            var version = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 8));
            var privateHeaderSize = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset));
            if (signature != 0x41434F48 || version != 1 || privateHeaderSize != 48)
            {
                var headerBytes = string.Join(" ", Enumerable.Range(0, Math.Min(48, (int)privateSize))
                    .Select(index => Marshal.ReadByte(devMode, privateOffset + index).ToString("X2")));
                throw new InvalidOperationException(
                    "The selected queue did not return a valid HOSACO private DEVMODE header. " +
                    "Expected size=48/signature=0x41434F48/version=1; actual size=0x" +
                    privateHeaderSize.ToString("X8") + "/signature=0x" + signature.ToString("X8") +
                    "/version=0x" + version.ToString("X8") + "; dmSize=" + publicSize +
                    "; dmDriverExtra=" + privateSize + "; privateOffset=" + privateOffset +
                    "; first private bytes=[" + headerBytes + "].");
            }
            Marshal.WriteInt32(devMode, privateOffset + 12, widthMm);
            Marshal.WriteInt32(devMode, privateOffset + 16, heightMm);
            if (hasOffsetSettings)
            {
                if (offsetXmm!.Value < -1000 || offsetXmm.Value > 1000 ||
                    offsetYmm!.Value < -1000 || offsetYmm.Value > 1000)
                    throw new ArgumentOutOfRangeException(nameof(offsetXmm), "GDI Job Offsets must be within -1000..1000 mm.");
                // OEM_DMEXTRAHEADER is 12 bytes; media X/Y occupy +12/+16,
                // margin +20, and the independent Job offsets occupy +24/+28.
                Marshal.WriteInt32(devMode, privateOffset + 24, offsetXmm.Value);
                Marshal.WriteInt32(devMode, privateOffset + 28, offsetYmm.Value);
            }

            Console.WriteLine("Native GDI custom private media before validation: X=" + widthMm + " mm; Y=" + heightMm +
                " mm; offsets=" + (hasOffsetSettings ? offsetXmm + "," + offsetYmm + " mm" : "preserved") +
                "; publicY=" + (heightMm <= 3276 ? (heightMm * 10).ToString() : "omitted (over SHORT range)") + ".");

            // Ask the driver to validate and canonicalize the modified DEVMODE.
            result = NativeGdi.DocumentPropertiesW(
                IntPtr.Zero, printer, printerName, devMode, devMode,
                NativeGdi.DM_IN_BUFFER | NativeGdi.DM_OUT_BUFFER);
            if (result != NativeGdi.IDOK)
                throw new InvalidOperationException("DocumentPropertiesW(DM_IN_BUFFER|DM_OUT_BUFFER) rejected custom GDI media: " + result);

            var validatedFields = Marshal.ReadInt32(devMode, 72);
            var validatedPaperSize = Marshal.ReadInt16(devMode, 78);
            var validatedWidth = Marshal.ReadInt16(devMode, 82);
            var validatedHeight = Marshal.ReadInt16(devMode, 80);
            var validatedPrivateHeaderSize = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset));
            var validatedSignature = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 4));
            var validatedVersion = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 8));
            var validatedPrivateWidth = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 12));
            var validatedPrivateLength = unchecked((uint)Marshal.ReadInt32(devMode, privateOffset + 16));
            var validatedOffsetX = Marshal.ReadInt32(devMode, privateOffset + 24);
            var validatedOffsetY = Marshal.ReadInt32(devMode, privateOffset + 28);
            var publicWidthSpecified = (validatedFields & dmPaperWidth) != 0;
            var publicLengthSpecified = (validatedFields & dmPaperLength) != 0;
            var namedFormSpecified = (validatedFields & dmFormName) != 0;
            var formNameMatches = customFormName == null
                ? !namedFormSpecified
                : namedFormSpecified &&
                  string.Equals(Marshal.PtrToStringUni(IntPtr.Add(devMode, 102), 32)?.TrimEnd('\0'),
                      customFormName, StringComparison.OrdinalIgnoreCase);
            var publicWidthValid = heightMm <= 3276
                ? publicWidthSpecified && validatedWidth == widthMm * 10
                : !publicWidthSpecified;
            var publicLengthValid = heightMm <= 3276
                ? (publicLengthSpecified && validatedHeight == heightMm * 10)
                : !publicLengthSpecified;
            var publicPaperSizeSpecified = (validatedFields & dmPaperSize) != 0;
            // Unidrv can leave stale dmPaperSize/dmPaperWidth/dmPaperLength
            // values (commonly Letter) in the buffer for named long-roll forms
            // while clearing their DM_* validity flags. Such values are
            // unspecified and must not be required to equal zero.
            var paperSizeValid = heightMm <= 3276
                ? validatedPaperSize == dmPaperUser
                : !publicPaperSizeSpecified;
            if (!paperSizeValid || !formNameMatches ||
                !publicWidthValid || !publicLengthValid ||
                validatedPrivateHeaderSize != 48 || validatedSignature != 0x41434F48 ||
                validatedVersion != 1 || validatedPrivateWidth != widthMm ||
                validatedPrivateLength != heightMm ||
                (hasOffsetSettings && (validatedOffsetX != offsetXmm!.Value ||
                    validatedOffsetY != offsetYmm!.Value)))
                throw new InvalidOperationException("The driver changed the requested custom GDI DEVMODE. Expected private " +
                    widthMm + "x" + heightMm + " mm; actual private " + validatedPrivateWidth + "x" +
                    validatedPrivateLength + " mm; public fields=0x" + validatedFields.ToString("X8") +
                    ", paperSize=" + validatedPaperSize + ", width/length=" + validatedWidth + "/" + validatedHeight +
                    "; offsets=" + validatedOffsetX + "," + validatedOffsetY +
                    "; formName=" + (customFormName ?? "(not required)") +
                    "; dmFormName=" + (Marshal.PtrToStringUni(IntPtr.Add(devMode, 102), 32)?.TrimEnd('\0') ?? "(null)") + ".");

            Console.WriteLine("Native GDI custom DEVMODE validated: exact private X/Y=" + widthMm + "x" + heightMm +
                " mm; offsets=" + validatedOffsetX + "," + validatedOffsetY +
                "; form=" + (customFormName ?? "(public USER size)") +
                "; public X=" + (publicWidthSpecified ? validatedWidth + " tenths-mm" : "omitted by Unidrv") +
                "; public Y=" + (publicLengthSpecified ? validatedHeight + " tenths-mm" : "omitted (over SHORT range)") + ".");

            // Verify both custom media and, when requested, the non-zero private
            // Job offsets survive DEVMODE -> Job PrintTicket conversion.
            VerifyNativeGdiPrintTicketMedia(printerName, requiredBytes, devMode, widthMm, heightMm,
                hasOffsetSettings ? offsetXmm : null, hasOffsetSettings ? offsetYmm : null);
        }

        // Microsoft recommends NULL for pwszDriver because
        // GDI ignores that parameter for printer devices. Retain the documented
        // WINSPOOL form as a fallback and clear last-error before each call so
        // a previous DocumentPropertiesW status cannot masquerade as error 122.
        Marshal.SetLastPInvokeError(0);
        var context = NativeGdi.CreateDCW(null, printerName, null, devMode);
        var nullDriverError = Marshal.GetLastPInvokeError();
        if (context == IntPtr.Zero)
        {
            Marshal.SetLastPInvokeError(0);
            context = NativeGdi.CreateDCW("WINSPOOL", printerName, null, devMode);
            var winspoolError = Marshal.GetLastPInvokeError();
            if (context == IntPtr.Zero)
            {
                throw new InvalidOperationException(
                    "CreateDCW failed for queue '" + printerName +
                    "' with both documented printer-driver forms. " +
                    "NULL driver last error=" + nullDriverError +
                    "; WINSPOOL last error=" + winspoolError +
                    "; DEVMODE buffer=" + requiredBytes +
                    "; dmSize=" + publicSize + "; dmDriverExtra=" + privateSize + ".");
            }
            Console.WriteLine("CreateDCW(WINSPOOL) fallback succeeded after NULL driver returned " + nullDriverError + ".");
        }
        else
        {
            Console.WriteLine("CreateDCW(NULL) initialized the native GDI device context.");
        }

        return context;
    }
    finally
    {
        if (devMode != IntPtr.Zero) Marshal.FreeHGlobal(devMode);
        if (printer != IntPtr.Zero) NativeGdi.ClosePrinter(printer);
    }
}

static void VerifyNativeGdiPrintTicketMedia(string printerName, int devModeBytes,
    IntPtr devMode, int expectedWidthMm, int expectedLengthMm,
    int? expectedOffsetXmm = null, int? expectedOffsetYmm = null)
{
    IntPtr provider = IntPtr.Zero;
    System.Runtime.InteropServices.ComTypes.IStream? ticketStream = null;
    try
    {
        var openHr = NativePrintTicket.PTOpenProvider(printerName, 1, out provider);
        if (openHr < 0 || provider == IntPtr.Zero)
            throw new COMException("PTOpenProvider failed before DEVMODE-to-PrintTicket verification.", openHr);

        ticketStream = CreatePrintTicketComStream(Array.Empty<byte>());
        // EPrintTicketScope: kPTPageScope=0, kPTDocumentScope=1, kPTJobScope=2.
        var convertHr = NativePrintTicket.PTConvertDevModeToPrintTicket(
            provider, checked((uint)devModeBytes), devMode, 2, ticketStream);
        if (convertHr < 0)
            throw new COMException(
                "PTConvertDevModeToPrintTicket rejected the validated HOSACO DEVMODE.",
                convertHr);

        var xmlBytes = ReadPrintTicketComStream(ticketStream);
        if (xmlBytes.Length == 0)
            throw new InvalidDataException("PTConvertDevModeToPrintTicket returned an empty PrintTicket.");
        using var xmlStream = new MemoryStream(xmlBytes, writable: false);
        var ticket = XDocument.Load(xmlStream, LoadOptions.None);
        var widthText = ReadPrintTicketParameter(ticket, "PageMediaSizeMediaSizeWidth");
        var lengthText = ReadPrintTicketParameter(ticket, "PageMediaSizeMediaSizeHeight");
        if (!ulong.TryParse(widthText, NumberStyles.Integer, CultureInfo.InvariantCulture, out var widthMicrons) ||
            !ulong.TryParse(lengthText, NumberStyles.Integer, CultureInfo.InvariantCulture, out var lengthMicrons))
        {
            throw new InvalidDataException(
                "Converted PrintTicket does not contain numeric PageMediaSize parameters. Width=" +
                (widthText ?? "(missing)") + "; Length=" + (lengthText ?? "(missing)") + ".");
        }

        var expectedWidthMicrons = checked((ulong)expectedWidthMm * 1000UL);
        var expectedLengthMicrons = checked((ulong)expectedLengthMm * 1000UL);
        if (widthMicrons != expectedWidthMicrons || lengthMicrons != expectedLengthMicrons)
        {
            throw new InvalidOperationException(
                "PTConvertDevModeToPrintTicket lost the requested roll dimensions. Expected=" +
                expectedWidthMicrons + "x" + expectedLengthMicrons + " microns; actual=" +
                widthMicrons + "x" + lengthMicrons + " microns.");
        }

        if (expectedOffsetXmm.HasValue || expectedOffsetYmm.HasValue)
        {
            if (!expectedOffsetXmm.HasValue || !expectedOffsetYmm.HasValue)
                throw new ArgumentException("Both expected GDI offset axes must be supplied.");
            var convertedOffsetX = ReadPrintTicketParameter(ticket, "JobHC630OffsetXmm");
            var convertedOffsetY = ReadPrintTicketParameter(ticket, "JobHC630OffsetYmm");
            if (convertedOffsetX != expectedOffsetXmm.Value.ToString(CultureInfo.InvariantCulture) ||
                convertedOffsetY != expectedOffsetYmm.Value.ToString(CultureInfo.InvariantCulture))
            {
                throw new InvalidOperationException(
                    "PTConvertDevModeToPrintTicket lost the GDI Job offsets. Expected=" +
                    expectedOffsetXmm + "," + expectedOffsetYmm + " mm; actual=" +
                    (convertedOffsetX ?? "missing") + "," + (convertedOffsetY ?? "missing") + " mm.");
            }
            Console.WriteLine("PTConvertDevModeToPrintTicket: exact Job offsets=" +
                expectedOffsetXmm + "," + expectedOffsetYmm + " mm.");
        }

        Console.WriteLine("PTConvertDevModeToPrintTicket: exact PageMediaSize=" +
            expectedWidthMm + "x" + expectedLengthMm + " mm; ticket bytes=" + xmlBytes.Length + ".");
    }
    finally
    {
        ReleasePrintTicketComStream(ticketStream);
        if (provider != IntPtr.Zero)
            NativePrintTicket.PTCloseProvider(provider);
    }
}

static void PrintNativeGdiOffsetProbe(
    string printerName, string capturePath, int mediaWidthMm, int mediaLengthMm,
    int offsetXmm, int offsetYmm)
{
    IntPtr hdc = IntPtr.Zero;
    var documentStarted = false;
    var pageStarted = false;
    try
    {
        // This is a real GDI/HDC job on the NT EMF queue, not WPF/XPS.
        // Private DEVMODE Job offsets must survive the same Windows spooler path
        // that FreeHand uses before the driver emits the final plotter PDL.
        hdc = CreatePrinterDeviceContext(
            printerName, customWidthMm: mediaWidthMm, customLengthMm: mediaLengthMm,
            offsetXmm: offsetXmm, offsetYmm: offsetYmm);
        var dpiX = NativeGdi.GetDeviceCaps(hdc, NativeGdi.LOGPIXELSX);
        var dpiY = NativeGdi.GetDeviceCaps(hdc, NativeGdi.LOGPIXELSY);
        if (dpiX <= 0 || dpiY <= 0)
            throw new InvalidOperationException("GDI returned invalid resolution for the Job Offset probe.");

        var docInfo = new NativeGdi.DOCINFOW
        {
            cbSize = Marshal.SizeOf<NativeGdi.DOCINFOW>(),
            lpszDocName = "HOSACO HC-630 GDI Job Offset end-to-end diagnostic",
            lpszOutput = null,
            lpszDatatype = null,
            fwType = 0
        };
        var jobId = NativeGdi.StartDocW(hdc, ref docInfo);
        if (jobId <= 0)
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(), "GDI StartDocW failed for the Job Offset probe.");
        documentStarted = true;
        if (NativeGdi.StartPage(hdc) <= 0)
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(), "GDI StartPage failed for the Job Offset probe.");
        pageStarted = true;

        // In MM_TEXT, dpiX device units are exactly one inch (25.4 mm).
        // Starting one inch from the page origin and drawing one inch gives
        // integer HC-630 coordinates: 1016 units in X. Offsets 5,7 mm must
        // shift the initial point to (1216,1296) without changing the line.
        if (!NativeGdi.MoveToEx(hdc, dpiX, dpiY, out _) ||
            !NativeGdi.LineTo(hdc, dpiX * 2, dpiY))
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(), "GDI MoveToEx/LineTo failed for the Job Offset probe.");

        if (NativeGdi.EndPage(hdc) <= 0)
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(), "GDI EndPage failed for the Job Offset probe.");
        pageStarted = false;
        if (NativeGdi.EndDoc(hdc) <= 0)
            throw new System.ComponentModel.Win32Exception(
                Marshal.GetLastWin32Error(), "GDI EndDoc failed for the Job Offset probe.");
        documentStarted = false;
    }
    finally
    {
        if (hdc != IntPtr.Zero)
        {
            if (pageStarted) NativeGdi.EndPage(hdc);
            if (documentStarted) NativeGdi.AbortDoc(hdc);
            NativeGdi.DeleteDC(hdc);
        }
    }

    long previousLength = -1;
    var stableReads = 0;
    for (var attempt = 0; attempt < 100; attempt++)
    {
        if (File.Exists(capturePath))
        {
            var length = new FileInfo(capturePath).Length;
            if (length > 0 && length == previousLength) stableReads++;
            else stableReads = 0;
            if (stableReads >= 3) break;
            previousLength = length;
        }
        Thread.Sleep(200);
    }
    if (!File.Exists(capturePath) || stableReads < 3)
        throw new IOException("Native GDI Job Offset probe did not produce stable Local File Port output.");

    var pdl = File.ReadAllText(capturePath, Encoding.ASCII);
    const int kDeviceUnitsPerMm = 40;
    const int kUnitsPerInch = 1016;
    var startX = checked(kUnitsPerInch + offsetXmm * kDeviceUnitsPerMm);
    var startY = checked(kUnitsPerInch + offsetYmm * kDeviceUnitsPerMm);
    var expected = "PU" + startX.ToString(CultureInfo.InvariantCulture) + "," +
        startY.ToString(CultureInfo.InvariantCulture) + ";PD1016,0;";
    if (!pdl.Contains(expected, StringComparison.Ordinal) || !pdl.Contains("!PG;", StringComparison.Ordinal))
        throw new InvalidDataException(
            "GDI Job Offset was not applied to final HC-630 PDL. Expected [" + expected +
            "]; actual PDL: " + pdl);

    Console.WriteLine("PASS: native GDI Job DEVMODE offsets reached final PDL exactly: " + expected);
}

static void PrintNativeGdiVector(
    string printerName,
    int? widthHundredthsInch = null,
    int? heightHundredthsInch = null,
    int? customWidthMm = null,
    int? customLengthMm = null)
{
    IntPtr hdc = IntPtr.Zero;
    IntPtr pen = IntPtr.Zero;
    IntPtr originalPen = IntPtr.Zero;
    var documentStarted = false;
    var pageStarted = false;

    try
    {
        // Use the documented WINSPOOL GDI device driver directly. This bypasses
        // System.Drawing.Printing.StandardPrintController so Win32 LastError is
        // captured at the exact CreateDC/StartDoc boundary.
        hdc = CreatePrinterDeviceContext(printerName, widthHundredthsInch, heightHundredthsInch, customWidthMm, customLengthMm);

        var width = NativeGdi.GetDeviceCaps(hdc, NativeGdi.HORZRES);
        var height = NativeGdi.GetDeviceCaps(hdc, NativeGdi.VERTRES);
        var dpiX = NativeGdi.GetDeviceCaps(hdc, NativeGdi.LOGPIXELSX);
        var dpiY = NativeGdi.GetDeviceCaps(hdc, NativeGdi.LOGPIXELSY);
        Console.WriteLine("Native GDI device context: queue=" + printerName +
            "; HORZRES=" + width + "; VERTRES=" + height +
            "; DPI=" + dpiX + "x" + dpiY);

        if (width <= 0 || height <= 0)
            throw new InvalidOperationException("The GDI device context returned invalid printable dimensions.");

        var docInfo = new NativeGdi.DOCINFOW
        {
            cbSize = Marshal.SizeOf<NativeGdi.DOCINFOW>(),
            lpszDocName = "HOSACO HC-630 native Win32 GDI vector diagnostic",
            lpszOutput = null,
            lpszDatatype = null,
            fwType = 0
        };

        var jobId = NativeGdi.StartDocW(hdc, ref docInfo);
        if (jobId <= 0)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error,
                "StartDocW failed for queue '" + printerName + "'.");
        }
        documentStarted = true;
        Console.WriteLine("Native GDI StartDocW job id: " + jobId);

        if (NativeGdi.StartPage(hdc) <= 0)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "StartPage failed for native GDI job " + jobId + ".");
        }
        pageStarted = true;

        pen = NativeGdi.CreatePen(NativeGdi.PS_SOLID, Math.Max(1, dpiX / 96), 0x00000000);
        if (pen == IntPtr.Zero)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "CreatePen failed for native GDI job " + jobId + ".");
        }
        originalPen = NativeGdi.SelectObject(hdc, pen);
        if (originalPen == IntPtr.Zero || originalPen == new IntPtr(-1))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "SelectObject failed for native GDI job " + jobId + ".");
        }

        var left = Math.Max(20, width / 10);
        var top = Math.Max(20, height / 10);
        var right = Math.Max(left + 40, width / 2);
        var bottom = Math.Max(top + 40, height / 2);
        if (!NativeGdi.MoveToEx(hdc, left, top, out _))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "MoveToEx failed in native GDI job " + jobId + ".");
        }
        if (!NativeGdi.LineTo(hdc, right, top) ||
            !NativeGdi.LineTo(hdc, right, bottom) ||
            !NativeGdi.LineTo(hdc, left, bottom) ||
            !NativeGdi.LineTo(hdc, left, top) ||
            !NativeGdi.MoveToEx(hdc, left, top, out _) ||
            !NativeGdi.LineTo(hdc, right, bottom))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "LineTo failed in native GDI job " + jobId + ".");
        }

        // FreeHand and Illustrator create circles/ellipses through the GDI
        // vector path. Exercise that real primitive in CI; the old smoke only
        // drew straight lines and therefore could pass while circles vanished.
        var ellipseLeft = width * 62 / 100;
        var ellipseTop = height * 14 / 100;
        var ellipseRight = width * 86 / 100;
        var ellipseBottom = height * 40 / 100;
        if (!NativeGdi.Ellipse(hdc, ellipseLeft, ellipseTop, ellipseRight, ellipseBottom))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "Ellipse failed in native GDI job " + jobId + ".");
        }

        // FreeHand-style vector exporters can emit a circle as four cubic
        // Bezier segments inside a GDI path rather than calling Ellipse().
        // Exercise that route independently so one working GDI primitive cannot
        // mask a missing PolyBezierTo/StrokePath conversion.
        var bezierCenterX = width * 74 / 100;
        var bezierCenterY = height * 70 / 100;
        var bezierRadius = Math.Max(24, Math.Min(width, height) * 8 / 100);
        const double circleControlScale = 0.5522847498307936;
        var control = (int)Math.Round(bezierRadius * circleControlScale);
        var startX = bezierCenterX + bezierRadius;
        var startY = bezierCenterY;
        var bezierPoints = new[]
        {
            new NativeGdi.POINT { X = bezierCenterX + bezierRadius, Y = bezierCenterY + control },
            new NativeGdi.POINT { X = bezierCenterX + control, Y = bezierCenterY + bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX, Y = bezierCenterY + bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX - control, Y = bezierCenterY + bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX - bezierRadius, Y = bezierCenterY + control },
            new NativeGdi.POINT { X = bezierCenterX - bezierRadius, Y = bezierCenterY },
            new NativeGdi.POINT { X = bezierCenterX - bezierRadius, Y = bezierCenterY - control },
            new NativeGdi.POINT { X = bezierCenterX - control, Y = bezierCenterY - bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX, Y = bezierCenterY - bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX + control, Y = bezierCenterY - bezierRadius },
            new NativeGdi.POINT { X = bezierCenterX + bezierRadius, Y = bezierCenterY - control },
            new NativeGdi.POINT { X = startX, Y = startY }
        };
        if (!NativeGdi.BeginPath(hdc))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),
                "BeginPath failed for the GDI Bezier circle in job " + jobId + ".");
        if (!NativeGdi.MoveToEx(hdc, startX, startY, out _) ||
            !NativeGdi.PolyBezierTo(hdc, bezierPoints, (uint)bezierPoints.Length) ||
            !NativeGdi.EndPath(hdc) ||
            !NativeGdi.StrokePath(hdc))
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.AbortPath(hdc);
            throw new System.ComponentModel.Win32Exception(error,
                "PolyBezierTo/StrokePath failed for the GDI Bezier circle in job " + jobId + ".");
        }

        // Also exercise PolyDraw, another Win32 path API used by legacy vector
        // applications. Its PT_BEZIERTO triplets encode a separate four-cubic
        // circle; the final endpoint closes the contour.
        var polyDrawCenterX = width * 38 / 100;
        var polyDrawCenterY = height * 72 / 100;
        var polyDrawRadius = Math.Max(24, Math.Min(width, height) * 6 / 100);
        var polyDrawControl = (int)Math.Round(polyDrawRadius * circleControlScale);
        var polyDrawStartX = polyDrawCenterX + polyDrawRadius;
        var polyDrawStartY = polyDrawCenterY;
        var polyDrawPoints = new[]
        {
            new NativeGdi.POINT { X = polyDrawStartX, Y = polyDrawStartY },
            new NativeGdi.POINT { X = polyDrawCenterX + polyDrawRadius, Y = polyDrawCenterY + polyDrawControl },
            new NativeGdi.POINT { X = polyDrawCenterX + polyDrawControl, Y = polyDrawCenterY + polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX, Y = polyDrawCenterY + polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX - polyDrawControl, Y = polyDrawCenterY + polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX - polyDrawRadius, Y = polyDrawCenterY + polyDrawControl },
            new NativeGdi.POINT { X = polyDrawCenterX - polyDrawRadius, Y = polyDrawCenterY },
            new NativeGdi.POINT { X = polyDrawCenterX - polyDrawRadius, Y = polyDrawCenterY - polyDrawControl },
            new NativeGdi.POINT { X = polyDrawCenterX - polyDrawControl, Y = polyDrawCenterY - polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX, Y = polyDrawCenterY - polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX + polyDrawControl, Y = polyDrawCenterY - polyDrawRadius },
            new NativeGdi.POINT { X = polyDrawCenterX + polyDrawRadius, Y = polyDrawCenterY - polyDrawControl },
            new NativeGdi.POINT { X = polyDrawStartX, Y = polyDrawStartY }
        };
        var polyDrawTypes = new byte[]
        {
            0x06, // PT_MOVETO
            0x04, 0x04, 0x04, // first cubic
            0x04, 0x04, 0x04, // second cubic
            0x04, 0x04, 0x04, // third cubic
            0x04, 0x04, 0x05  // fourth cubic + PT_CLOSEFIGURE
        };
        if (!NativeGdi.BeginPath(hdc))
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),
                "BeginPath failed for the GDI PolyDraw circle in job " + jobId + ".");
        if (!NativeGdi.PolyDraw(hdc, polyDrawPoints, polyDrawTypes, polyDrawPoints.Length) ||
            !NativeGdi.EndPath(hdc) ||
            !NativeGdi.StrokePath(hdc))
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.AbortPath(hdc);
            throw new System.ComponentModel.Win32Exception(error,
                "PolyDraw/StrokePath failed for the GDI PolyDraw circle in job " + jobId + ".");
        }

        // Retrace the square's top edge as two shorter GDI segments. This mimics
        // exporters that encode one physical line once as A->D and again as
        // A->B->D; the driver must not make the plotter draw that edge twice.
        var midpoint = left + ((right - left) / 2);
        if (!NativeGdi.MoveToEx(hdc, left, top, out _) ||
            !NativeGdi.LineTo(hdc, midpoint, top) ||
            !NativeGdi.LineTo(hdc, right, top))
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error,
                "Split duplicate-edge GDI path failed in native GDI job " + jobId + ".");
        }

        // Reproduce the width seen in the uploaded FreeHand job: at 600 DPI,
        // an 8-logical-pixel geometric GDI pen maps to about 13.5 HC-630 units
        // (0.34 mm), matching the user's 13-14 unit narrow closed outlines.
        var geometricBrush = new NativeGdi.LOGBRUSH
        {
            lbStyle = NativeGdi.BS_SOLID,
            lbColor = 0,
            lbHatch = IntPtr.Zero
        };
        const uint geometricPenWidthPixels = 8;
        var geometricPenStyle = NativeGdi.PS_GEOMETRIC |
            NativeGdi.PS_SOLID |
            NativeGdi.PS_ENDCAP_FLAT |
            NativeGdi.PS_JOIN_MITER;
        var geometricPen = NativeGdi.ExtCreatePen(
            geometricPenStyle, geometricPenWidthPixels, ref geometricBrush, 0, IntPtr.Zero);
        if (geometricPen == IntPtr.Zero)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error,
                "ExtCreatePen failed for the 8-pixel geometric-pen outline probe in job " + jobId + ".");
        }

        var previousPen = NativeGdi.SelectObject(hdc, geometricPen);
        if (previousPen == IntPtr.Zero || previousPen == new IntPtr(-1))
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.DeleteObject(geometricPen);
            throw new System.ComponentModel.Win32Exception(error,
                "SelectObject failed for the geometric-pen outline probe in job " + jobId + ".");
        }

        try
        {
            void DrawGeometricStroke(int x1, int y1, int x2, int y2)
            {
                if (!NativeGdi.MoveToEx(hdc, x1, y1, out _) ||
                    !NativeGdi.LineTo(hdc, x2, y2))
                {
                    var error = Marshal.GetLastWin32Error();
                    throw new System.ComponentModel.Win32Exception(error,
                        "Geometric-pen LineTo failed in native GDI job " + jobId + ".");
                }
            }

            var geoSide = Math.Max(120, Math.Min(width, height) * 15 / 100);
            var geoLeft = width * 10 / 100;
            var geoTop = height * 55 / 100;
            var geoRight = geoLeft + geoSide;
            var geoBottom = geoTop + geoSide;
            // Four independently stroked edges mimic FreeHand objects whose
            // individual GDI strokes may become filled narrow outlines.
            DrawGeometricStroke(geoLeft, geoTop, geoRight, geoTop);
            DrawGeometricStroke(geoRight, geoTop, geoRight, geoBottom);
            DrawGeometricStroke(geoRight, geoBottom, geoLeft, geoBottom);
            DrawGeometricStroke(geoLeft, geoBottom, geoLeft, geoTop);

            var diagonalStartX = width * 34 / 100;
            var diagonalEndX = width * 49 / 100;
            var diagonalStartY = height * 82 / 100;
            var diagonalEndY = height * 94 / 100;
            DrawGeometricStroke(diagonalStartX, diagonalStartY, diagonalEndX, diagonalEndY);
            DrawGeometricStroke(diagonalStartX, diagonalStartY + geoSide / 5,
                diagonalEndX, diagonalEndY + geoSide / 5);
            DrawGeometricStroke(diagonalStartX, diagonalStartY + geoSide * 2 / 5,
                diagonalEndX, diagonalEndY + geoSide * 2 / 5);
        }
        finally
        {
            NativeGdi.SelectObject(hdc, previousPen);
            NativeGdi.DeleteObject(geometricPen);
        }

        // FreeHand-like exporters may explicitly widen a geometric GDI path
        // and fill the resulting closed outline instead of leaving a stroked
        // centerline. Select a fresh 8-pixel geometric pen for this independent
        // route so WidenPath uses the same physical stroke width as the probe above.
        var widenedPen = NativeGdi.ExtCreatePen(
            geometricPenStyle, geometricPenWidthPixels, ref geometricBrush, 0, IntPtr.Zero);
        if (widenedPen == IntPtr.Zero)
            throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error(),
                "ExtCreatePen failed for the WidenPath outline probe.");
        var previousWidenedPen = NativeGdi.SelectObject(hdc, widenedPen);
        if (previousWidenedPen == IntPtr.Zero || previousWidenedPen == new IntPtr(-1))
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.DeleteObject(widenedPen);
            throw new System.ComponentModel.Win32Exception(error,
                "SelectObject failed for the WidenPath geometric pen.");
        }

        var outlineBrush = NativeGdi.CreateSolidBrush(0x00000000);
        if (outlineBrush == IntPtr.Zero)
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.SelectObject(hdc, previousWidenedPen);
            NativeGdi.DeleteObject(widenedPen);
            throw new System.ComponentModel.Win32Exception(error,
                "CreateSolidBrush failed for the widened-path outline probe.");
        }
        var previousBrush = NativeGdi.SelectObject(hdc, outlineBrush);
        if (previousBrush == IntPtr.Zero || previousBrush == new IntPtr(-1))
        {
            var error = Marshal.GetLastWin32Error();
            NativeGdi.DeleteObject(outlineBrush);
            NativeGdi.SelectObject(hdc, previousWidenedPen);
            NativeGdi.DeleteObject(widenedPen);
            throw new System.ComponentModel.Win32Exception(error,
                "SelectObject failed for the widened-path outline brush.");
        }

        try
        {
            void DrawWidenedLine(int x1, int y1, int x2, int y2)
            {
                if (!NativeGdi.BeginPath(hdc) ||
                    !NativeGdi.MoveToEx(hdc, x1, y1, out _) ||
                    !NativeGdi.LineTo(hdc, x2, y2) ||
                    !NativeGdi.EndPath(hdc) ||
                    !NativeGdi.WidenPath(hdc) ||
                    !NativeGdi.FillPath(hdc))
                {
                    var error = Marshal.GetLastWin32Error();
                    NativeGdi.AbortPath(hdc);
                    throw new System.ComponentModel.Win32Exception(error,
                        "WidenPath/FillPath failed for a geometric stroke outline.");
                }
            }

            var widenedSquareLeft = width * 55 / 100;
            var widenedSquareTop = height * 58 / 100;
            var widenedSquareSide = Math.Max(160, Math.Min(width, height) * 17 / 100);
            var widenedSquareRight = widenedSquareLeft + widenedSquareSide;
            var widenedSquareBottom = widenedSquareTop + widenedSquareSide;
            DrawWidenedLine(widenedSquareLeft, widenedSquareTop, widenedSquareRight, widenedSquareTop);
            DrawWidenedLine(widenedSquareRight, widenedSquareTop, widenedSquareRight, widenedSquareBottom);
            DrawWidenedLine(widenedSquareRight, widenedSquareBottom, widenedSquareLeft, widenedSquareBottom);
            DrawWidenedLine(widenedSquareLeft, widenedSquareBottom, widenedSquareLeft, widenedSquareTop);

            var widenedCircleLeft = width * 55 / 100;
            var widenedCircleTop = height * 12 / 100;
            var widenedCircleRight = widenedCircleLeft + widenedSquareSide;
            var widenedCircleBottom = widenedCircleTop + widenedSquareSide;
            if (!NativeGdi.BeginPath(hdc) ||
                !NativeGdi.Ellipse(hdc, widenedCircleLeft, widenedCircleTop,
                    widenedCircleRight, widenedCircleBottom) ||
                !NativeGdi.EndPath(hdc) ||
                !NativeGdi.WidenPath(hdc) ||
                !NativeGdi.FillPath(hdc))
            {
                var error = Marshal.GetLastWin32Error();
                NativeGdi.AbortPath(hdc);
                throw new System.ComponentModel.Win32Exception(error,
                    "WidenPath/FillPath failed for the widened ellipse outline.");
            }

            // Exercise a single multi-segment GDI path. WidenPath/FillPath
            // emits a closed, bevelled strip around this two-segment polyline;
            // it is the six-sided outline form measured in the user's FreeHand
            // job, not two independently widened straight lines.
            var widenedPolylineStartX = width * 15 / 100;
            var widenedPolylineStartY = height * 72 / 100;
            var widenedPolylineMidX = width * 28 / 100;
            var widenedPolylineMidY = height * 61 / 100;
            var widenedPolylineEndX = width * 42 / 100;
            var widenedPolylineEndY = height * 74 / 100;
            if (!NativeGdi.BeginPath(hdc) ||
                !NativeGdi.MoveToEx(hdc, widenedPolylineStartX, widenedPolylineStartY, out _) ||
                !NativeGdi.LineTo(hdc, widenedPolylineMidX, widenedPolylineMidY) ||
                !NativeGdi.LineTo(hdc, widenedPolylineEndX, widenedPolylineEndY) ||
                !NativeGdi.EndPath(hdc) ||
                !NativeGdi.WidenPath(hdc) ||
                !NativeGdi.FillPath(hdc))
            {
                var error = Marshal.GetLastWin32Error();
                NativeGdi.AbortPath(hdc);
                throw new System.ComponentModel.Win32Exception(error,
                    "WidenPath/FillPath failed for the bevelled multi-segment polyline outline.");
            }

            var widenedDiagonalStartX = width * 15 / 100;
            var widenedDiagonalEndX = width * 42 / 100;
            var widenedDiagonalStartY = height * 82 / 100;
            var widenedDiagonalEndY = height * 94 / 100;
            DrawWidenedLine(widenedDiagonalStartX, widenedDiagonalStartY,
                widenedDiagonalEndX, widenedDiagonalEndY);
            DrawWidenedLine(widenedDiagonalStartX, widenedDiagonalStartY + 120,
                widenedDiagonalEndX, widenedDiagonalEndY + 120);
            DrawWidenedLine(widenedDiagonalStartX, widenedDiagonalStartY + 240,
                widenedDiagonalEndX, widenedDiagonalEndY + 240);
        }
        finally
        {
            NativeGdi.SelectObject(hdc, previousBrush);
            NativeGdi.DeleteObject(outlineBrush);
            NativeGdi.SelectObject(hdc, previousWidenedPen);
            NativeGdi.DeleteObject(widenedPen);
        }

        if (originalPen != IntPtr.Zero && originalPen != new IntPtr(-1))
        {
            NativeGdi.SelectObject(hdc, originalPen);
            originalPen = IntPtr.Zero;
        }
        NativeGdi.DeleteObject(pen);
        pen = IntPtr.Zero;

        if (NativeGdi.EndPage(hdc) <= 0)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "EndPage failed in native GDI job " + jobId + ".");
        }
        pageStarted = false;

        if (NativeGdi.EndDoc(hdc) <= 0)
        {
            var error = Marshal.GetLastWin32Error();
            throw new System.ComponentModel.Win32Exception(error, "EndDoc failed in native GDI job " + jobId + ".");
        }
        documentStarted = false;
        Console.WriteLine("Native GDI EndDoc completed for job id: " + jobId);
    }
    finally
    {
        if (hdc != IntPtr.Zero)
        {
            if (pageStarted)
                NativeGdi.AbortDoc(hdc);
            else if (documentStarted)
                NativeGdi.AbortDoc(hdc);
            if (originalPen != IntPtr.Zero && originalPen != new IntPtr(-1) && pen != IntPtr.Zero)
                NativeGdi.SelectObject(hdc, originalPen);
        }
        if (pen != IntPtr.Zero)
            NativeGdi.DeleteObject(pen);
        if (hdc != IntPtr.Zero)
            NativeGdi.DeleteDC(hdc);
    }
}

static void PrintGdiStartDocControl(string printerName)
{
    using var document = new PrintDocument();
    document.PrinterSettings.PrinterName = printerName;
    if (!document.PrinterSettings.IsValid)
        throw new InvalidOperationException("The selected GDI control queue is unavailable: " + printerName);

    document.DocumentName = "HOSACO CI GDI StartDoc control";
    document.PrintController = new StandardPrintController();
    document.DefaultPageSettings.Margins = new Margins(0, 0, 0, 0);

    var pageEventReached = false;
    document.PrintPage += (_, e) =>
    {
        // An empty page is intentional: this control isolates the GDI StartDoc
        // path and does not draw geometry or target a physical plotter.
        pageEventReached = true;
        e.HasMorePages = false;
    };

    document.Print();

    if (!pageEventReached)
        throw new InvalidOperationException("GDI control returned without reaching PrintPage.");
}

static void PrintGdiVector(string printerName, int? widthHundredthsInch = null, int? heightHundredthsInch = null)
{
    if (widthHundredthsInch.HasValue != heightHundredthsInch.HasValue)
        throw new ArgumentException("Both custom GDI media dimensions must be supplied together.");

    using var document = new PrintDocument();
    document.PrinterSettings.PrinterName = printerName;
    if (!document.PrinterSettings.IsValid)
        throw new InvalidOperationException("The selected GDI print queue is unavailable: " + printerName);

    document.DocumentName = "HOSACO HC-630 GDI vector pipeline smoke";
    document.PrintController = new StandardPrintController();
    document.DefaultPageSettings.Margins = new Margins(0, 0, 0, 0);
    if (widthHundredthsInch.HasValue && heightHundredthsInch.HasValue)
    {
        document.DefaultPageSettings.PaperSize = new PaperSize(
            "HC-630 GDI vector diagnostic",
            widthHundredthsInch.Value,
            heightHundredthsInch.Value);
    }

    var pageEventReached = false;
    document.PrintPage += (_, e) =>
    {
        // PageBounds is expressed in hundredths of an inch. Check the dimensions
        // Windows actually passes into GDI, not just the requested PaperSize.
        // This catches jobs where the UI/PrintTicket retains a custom size but
        // GDI silently reverts to the queue default media.
        if (widthHundredthsInch.HasValue && heightHundredthsInch.HasValue)
        {
            var actualBounds = e.PageBounds;
            var actualPaper = e.PageSettings.PaperSize;
            Console.WriteLine(
                "GDI PrintPage media: requested=" + widthHundredthsInch.Value + "x" + heightHundredthsInch.Value +
                "; PageBounds=" + actualBounds.Width + "x" + actualBounds.Height +
                "; PaperSize=" + actualPaper.Width + "x" + actualPaper.Height + " hundredths-inch.");
            if (Math.Abs(actualBounds.Width - widthHundredthsInch.Value) > 1 ||
                Math.Abs(actualBounds.Height - heightHundredthsInch.Value) > 1 ||
                Math.Abs(actualPaper.Width - widthHundredthsInch.Value) > 1 ||
                Math.Abs(actualPaper.Height - heightHundredthsInch.Value) > 1)
            {
                throw new InvalidOperationException(
                    "GDI media-size mismatch. Requested=" + widthHundredthsInch.Value + "x" + heightHundredthsInch.Value +
                    "; PageBounds=" + actualBounds.Width + "x" + actualBounds.Height +
                    "; PaperSize=" + actualPaper.Width + "x" + actualPaper.Height + " hundredths-inch.");
            }
        }

        // A visible vector is intentionally drawn. For inbox TTY diagnostic queues,
        // output bytes prove only that GDI reached the Local File Port; they are not
        // interpreted as HC-630 HP-GL PDL.
        var graphics = e.Graphics ?? throw new InvalidOperationException(
            "GDI PrintPage was invoked without a graphics surface.");
        using var pen = new DrawingPen(DrawingColor.Black, 1.5f);
        graphics.DrawRectangle(pen, 96, 96, 96, 96);
        graphics.DrawLine(pen, 96, 96, 192, 192);
        pageEventReached = true;
        e.HasMorePages = false;
    };

    document.Print();
    if (!pageEventReached)
        throw new InvalidOperationException("GDI vector job completed without reaching PrintPage.");
}

static void RunGdiVectorFilePortSmoke(
    string printerName,
    string capturePath,
    int? widthHundredthsInch,
    int? heightHundredthsInch)
{
    var fullCapturePath = System.IO.Path.GetFullPath(capturePath);
    using (var server = new LocalPrintServer())
    using (var queue = server.GetPrintQueue(printerName))
    {
        queue.Refresh();
        var configuredPort = System.IO.Path.GetFullPath(queue.QueuePort.Name);
        if (!string.Equals(configuredPort, fullCapturePath, StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidOperationException(
                "Refusing GDI vector diagnostic because the queue does not target the requested Local File Port. Queue port: " +
                configuredPort + "; requested capture: " + fullCapturePath);
        }
    }

    PrepareCapturePath(fullCapturePath);
    PrintGdiVector(printerName, widthHundredthsInch, heightHundredthsInch);

    long previousLength = -1;
    var stableReads = 0;
    for (var attempt = 0; attempt < 100; attempt++)
    {
        if (File.Exists(fullCapturePath))
        {
            var length = new FileInfo(fullCapturePath).Length;
            if (length > 0 && length == previousLength)
                stableReads++;
            else
                stableReads = 0;
            if (stableReads >= 3)
                break;
            previousLength = length;
        }
        Thread.Sleep(200);
    }

    if (!File.Exists(fullCapturePath) || new FileInfo(fullCapturePath).Length == 0)
        throw new IOException("GDI vector diagnostic did not produce non-empty data on the selected Local File Port.");
    if (stableReads < 3)
        throw new IOException("GDI vector Local File Port capture did not become stable before the diagnostic timeout.");

    var capturedData = File.ReadAllBytes(fullCapturePath);
    var hasNonFormFeedPayload = false;
    for (var index = 0; index < capturedData.Length; index++)
    {
        if (capturedData[index] != 0x0C)
        {
            hasNonFormFeedPayload = true;
            break;
        }
    }

    // A one-byte FF (or a stream made only of FF bytes) merely ejects a page.
    // It does not prove that the GDI drawing reached the printer-language stream.
    if (!hasNonFormFeedPayload)
    {
        var previewLength = Math.Min(capturedData.Length, 32);
        var preview = Convert.ToHexString(capturedData.AsSpan(0, previewLength));
        throw new InvalidDataException(
            "GDI PrintPage ran, but the Local File Port captured only Form Feed bytes (0x0C); " +
            "no non-Form-Feed graphics payload was produced. Capture hex: " + preview);
    }

    var bytes = capturedData.Length;
    var mode = widthHundredthsInch.HasValue
        ? "CUSTOMSIZE " + widthHundredthsInch.Value + " x " + heightHundredthsInch!.Value + " hundredths-inch"
        : "default media";
    Console.WriteLine("GDI vector-job output: PASS (" + mode + "; " + bytes + " bytes; non-Form-Feed payload captured; geometry and HC-630 PDL are not inferred).");
}

static void PrepareCapturePath(string path)
{
    var fullPath = System.IO.Path.GetFullPath(path);
    Directory.CreateDirectory(System.IO.Path.GetDirectoryName(fullPath)!);
    if (File.Exists(fullPath))
        File.Delete(fullPath);
}

static void PreserveCapture(string sourcePath, string snapshotPath, string pipelineName)
{
    try
    {
        var source = System.IO.Path.GetFullPath(sourcePath);
        var destination = System.IO.Path.GetFullPath(snapshotPath);
        if (!File.Exists(source))
            return;

        File.Copy(source, destination, overwrite: true);
        Console.WriteLine("Saved " + pipelineName + " PDL evidence: " + destination);
    }
    catch (Exception ex)
    {
        Console.Error.WriteLine("WARNING: Could not preserve " + pipelineName + " PDL evidence: " + ex.Message);
    }
}

static void VerifyWpfXpsShapeCoverage(string path)
{
    var pdl = Encoding.ASCII.GetString(File.ReadAllBytes(System.IO.Path.GetFullPath(path)));
    long currentX = 0;
    long currentY = 0;
    var penDownSegments = 0;
    var currentPenDownRunSegments = 0;
    var maximumPenDownRunSegments = 0;
    var uniqueSegments = new HashSet<(long X1, long Y1, long X2, long Y2)>();

    void ClosePenDownRun()
    {
        maximumPenDownRunSegments = Math.Max(maximumPenDownRunSegments, currentPenDownRunSegments);
        currentPenDownRunSegments = 0;
    }

    foreach (var rawCommand in pdl.Split(';'))
    {
        var command = rawCommand.Trim();
        var penDown = command.StartsWith("PD", StringComparison.Ordinal);
        var penUp = command.StartsWith("PU", StringComparison.Ordinal);
        if (!penDown && !penUp)
            continue;

        // A subsequent PD continues the same physical stroke if no PU was
        // issued between commands. Chunked long paths must not be counted as
        // separate contours merely because the HP-GL parameter list was split.
        if (penUp)
            ClosePenDownRun();

        var coordinates = command.Length > 2 ? command[2..] : string.Empty;
        if (coordinates.Length == 0) continue;
        var values = coordinates.Split(',', StringSplitOptions.RemoveEmptyEntries);
        if ((values.Length % 2) != 0)
            throw new InvalidDataException("WPF/XPS square/ellipse fixture emitted an incomplete HP-GL coordinate pair.");

        for (var i = 0; i < values.Length; i += 2)
        {
            if (!long.TryParse(values[i], NumberStyles.Integer, CultureInfo.InvariantCulture, out var dx) ||
                !long.TryParse(values[i + 1], NumberStyles.Integer, CultureInfo.InvariantCulture, out var dy))
                throw new InvalidDataException("WPF/XPS square/ellipse fixture emitted a malformed HP-GL coordinate pair.");

            var nextX = checked(currentX + dx);
            var nextY = checked(currentY + dy);
            if (penDown && (nextX != currentX || nextY != currentY))
            {
                penDownSegments++;
                currentPenDownRunSegments++;
                var first = (X: currentX, Y: currentY);
                var second = (X: nextX, Y: nextY);
                var key = first.X < second.X ||
                    (first.X == second.X && first.Y <= second.Y)
                    ? (first.X, first.Y, second.X, second.Y)
                    : (second.X, second.Y, first.X, first.Y);
                if (!uniqueSegments.Add(key))
                    throw new InvalidDataException(
                        "WPF/XPS square/ellipse fixture retraced physical device segment " +
                        first.X + "," + first.Y + " -> " + second.X + "," + second.Y + ".");
            }

            currentX = nextX;
            currentY = nextY;
        }
    }
    ClosePenDownRun();

    // The WPF page includes a true EllipseGeometry plus a multi-edge square.
    // Measure a complete pen-down contour across adjacent PD chunks until PU.
    if (penDownSegments < 24 || maximumPenDownRunSegments < 16)
        throw new InvalidDataException(
            "WPF/XPS square/ellipse fixture emitted " + penDownSegments +
            " pen-down segments and a maximum continuous pen-down run of " + maximumPenDownRunSegments +
            "; the EllipseGeometry contour may have been lost.");

    Console.WriteLine("PASS: WPF/XPS square + EllipseGeometry + split retraced edge produced " +
        penDownSegments + " pen-down segments (longest continuous contour " + maximumPenDownRunSegments +
        "); all physical segments were unique.");
}

static void VerifyNativeGdiShapeCoverage(string path)
{
    var pdl = Encoding.ASCII.GetString(File.ReadAllBytes(System.IO.Path.GetFullPath(path)));
    long currentX = 0;
    long currentY = 0;
    var penDownPairs = 0;
    var curvedPenDownRuns = 0;
    var currentPenDownRunSegments = 0;
    var uniqueSegments = new HashSet<(long X1, long Y1, long X2, long Y2)>();

    void ClosePenDownRun()
    {
        if (currentPenDownRunSegments >= 8)
            curvedPenDownRuns++;
        currentPenDownRunSegments = 0;
    }

    // The HOSACO stream is in PR mode. Integrate every PU/PD coordinate pair
    // and reject a second physical traversal of the same undirected device edge.
    // Adjacent PD commands remain one pen-down run until a PU is issued.
    foreach (var rawCommand in pdl.Split(';'))
    {
        var command = rawCommand.Trim();
        var penDown = command.StartsWith("PD", StringComparison.Ordinal);
        var penUp = command.StartsWith("PU", StringComparison.Ordinal);
        if (!penDown && !penUp)
            continue;
        if (penUp)
            ClosePenDownRun();

        var coordinates = command.Length > 2 ? command[2..] : string.Empty;
        if (coordinates.Length == 0) continue;
        var values = coordinates.Split(',', StringSplitOptions.RemoveEmptyEntries);
        if ((values.Length % 2) != 0)
            throw new InvalidDataException("Native GDI shape fixture emitted an incomplete HP-GL coordinate pair.");

        for (var i = 0; i < values.Length; i += 2)
        {
            if (!long.TryParse(values[i], NumberStyles.Integer, CultureInfo.InvariantCulture, out var dx) ||
                !long.TryParse(values[i + 1], NumberStyles.Integer, CultureInfo.InvariantCulture, out var dy))
                throw new InvalidDataException("Native GDI shape fixture emitted a malformed HP-GL coordinate pair.");

            var nextX = checked(currentX + dx);
            var nextY = checked(currentY + dy);
            if (penDown && (nextX != currentX || nextY != currentY))
            {
                penDownPairs++;
                currentPenDownRunSegments++;
                var first = (X: currentX, Y: currentY);
                var second = (X: nextX, Y: nextY);
                var key = first.X < second.X ||
                    (first.X == second.X && first.Y <= second.Y)
                    ? (first.X, first.Y, second.X, second.Y)
                    : (second.X, second.Y, first.X, first.Y);
                if (!uniqueSegments.Add(key))
                    throw new InvalidDataException(
                        "Native GDI square/ellipse fixture retraced physical device segment " +
                        first.X + "," + first.Y + " -> " + second.X + "," + second.Y + ".");
            }

            currentX = nextX;
            currentY = nextY;
        }
    }
    ClosePenDownRun();

    // Three independent smooth contours prove GDI Ellipse, PolyBezierTo and
    // PolyDraw circles all survived conversion, even when each is chunked into PD commands.
    if (penDownPairs < 48 || curvedPenDownRuns < 3)
        throw new InvalidDataException(
            "Native GDI square/ellipse/Bezier fixture emitted " + penDownPairs +
            " pen-down segments and only " + curvedPenDownRuns +
            " continuous curved contours; an ellipse, PolyBezierTo circle or PolyDraw circle may have been lost.");

    var thinOutlineCount = CountThinClosedWidenedPathOutlines(pdl);
    Console.WriteLine("WidenPath/FillPath 8-pixel regression: " + thinOutlineCount +
        " narrow closed four-, six-, or eight-sided outlines remain; expected zero after centerline normalization.");
    if (thinOutlineCount != 0 || curvedPenDownRuns < 10)
        throw new InvalidDataException(
            "WidenPath/FillPath regression failed: residual narrow closed quadrilateral/bevelled outlines=" + thinOutlineCount +
            ", continuous curved contours=" + curvedPenDownRuns +
            "; expected zero residual strip outlines and at least ten curves including the widened ellipse.");
    Console.WriteLine("PASS: WidenPath/FillPath quadrilateral and bevelled polyline strips were reduced to centerlines; ellipse and circle contours survived conversion.");
    Console.WriteLine("PASS: native GDI square + Ellipse + PolyBezierTo circle + PolyDraw circle + split duplicate-edge fixture produced " +
        penDownPairs + " pen-down segments and " + curvedPenDownRuns +
        " continuous curved contours; all " + uniqueSegments.Count +
        " physical segments were unique (no repeated strokes).");
}

static int CountThinClosedWidenedPathOutlines(string pdl)
{
    long currentX = 0;
    long currentY = 0;
    var run = new List<(long X, long Y)>();
    var count = 0;

    static double SegmentLength((long X, long Y) a, (long X, long Y) b)
    {
        var dx = (double)b.X - a.X;
        var dy = (double)b.Y - a.Y;
        return Math.Sqrt(dx * dx + dy * dy);
    }

    static double ParallelError(
        (long X, long Y) a,
        (long X, long Y) b)
    {
        var ax = (double)a.X;
        var ay = (double)a.Y;
        var bx = (double)b.X;
        var by = (double)b.Y;
        var denominator = Math.Sqrt((ax * ax + ay * ay) * (bx * bx + by * by));
        return denominator <= 0.0 ? 1.0 : Math.Abs(ax * by - ay * bx) / denominator;
    }

    static bool SimilarLength(double a, double b, double tolerance)
    {
        var scale = Math.Max(a, b);
        return scale > 0.0 && Math.Abs(a - b) <= scale * tolerance;
    }

    void CloseRun()
    {
        if (run.Count >= 5 && run.Count <= 9 &&
            ((run.Count - 1) % 2) == 0 && run[0] == run[^1])
        {
            var vertexCount = run.Count - 1;
            var sideSegments = vertexCount / 2;
            for (var capA = 0; capA < vertexCount; capA++)
            {
                var capB = (capA + sideSegments) % vertexCount;
                var capWidth = (SegmentLength(run[capA], run[(capA + 1) % vertexCount]) +
                    SegmentLength(run[capB], run[(capB + 1) % vertexCount])) * 0.5;
                if (capWidth < 9.0 || capWidth > 18.0)
                    continue;

                var sideLengthA = 0.0;
                var sideLengthB = 0.0;
                var matchingSides = true;
                for (var k = 0; k + 1 < sideSegments; k++)
                {
                    var edgeA = (capA + 1 + k) % vertexCount;
                    var edgeB = (capA + vertexCount - 1 - k) % vertexCount;
                    var edgeANext = (edgeA + 1) % vertexCount;
                    var edgeBNext = (edgeB + 1) % vertexCount;
                    var lengthA = SegmentLength(run[edgeA], run[edgeANext]);
                    var lengthB = SegmentLength(run[edgeB], run[edgeBNext]);
                    sideLengthA += lengthA;
                    sideLengthB += lengthB;

                    var vectorA = (X: run[edgeANext].X - run[edgeA].X,
                                   Y: run[edgeANext].Y - run[edgeA].Y);
                    var vectorB = (X: run[edgeB].X - run[edgeBNext].X,
                                   Y: run[edgeB].Y - run[edgeBNext].Y);
                    if (!SimilarLength(lengthA, lengthB, 0.25) ||
                        ParallelError(vectorA, vectorB) > 0.12)
                    {
                        matchingSides = false;
                        break;
                    }
                }

                if (matchingSides && sideLengthA >= 100.0 &&
                    sideLengthA / capWidth >= 10.0 &&
                    SimilarLength(sideLengthA, sideLengthB, 0.15))
                {
                    count++;
                    break;
                }
            }
        }
        run.Clear();
    }

    foreach (var rawCommand in pdl.Split(';'))
    {
        var command = rawCommand.Trim();
        var penDown = command.StartsWith("PD", StringComparison.Ordinal);
        var penUp = command.StartsWith("PU", StringComparison.Ordinal);
        if (!penDown && !penUp) continue;
        if (penUp) CloseRun();

        var coordinates = command.Length > 2 ? command[2..] : string.Empty;
        if (coordinates.Length == 0) continue;
        var values = coordinates.Split(',', StringSplitOptions.RemoveEmptyEntries);
        for (var i = 0; i + 1 < values.Length; i += 2)
        {
            var dx = long.Parse(values[i], NumberStyles.Integer, CultureInfo.InvariantCulture);
            var dy = long.Parse(values[i + 1], NumberStyles.Integer, CultureInfo.InvariantCulture);
            var next = (X: checked(currentX + dx), Y: checked(currentY + dy));
            if (penDown)
            {
                if (run.Count == 0) run.Add((currentX, currentY));
                run.Add(next);
            }
            currentX = next.X;
            currentY = next.Y;
        }
    }
    CloseRun();
    return count;
}

static void VerifyPdl(string path, string pipelineName, bool requireCurrentHeadOrigin = true)
{
    var outputPath = System.IO.Path.GetFullPath(path);
    long previousLength = -1;
    var stableReads = 0;

    // A Local Port captures the final device byte stream after the filter pipeline.
    for (var attempt = 0; attempt < 100; attempt++)
    {
        if (File.Exists(outputPath))
        {
            var currentLength = new FileInfo(outputPath).Length;
            if (currentLength > 0 && currentLength == previousLength)
                stableReads++;
            else
                stableReads = 0;

            if (stableReads >= 3)
                break;

            previousLength = currentLength;
        }

        Thread.Sleep(200);
    }

    if (!File.Exists(outputPath))
        throw new IOException(pipelineName + " print pipeline did not create its capture file.");

    var bytes = File.ReadAllBytes(outputPath);
    if (bytes.Length == 0)
        throw new IOException(pipelineName + " capture file is empty.");

    var pdl = Encoding.ASCII.GetString(bytes);
    if (requireCurrentHeadOrigin)
    {
        // Current XPS/GDI jobs use the operator-set current head as their local
        // origin. Require the relative-coordinate stream and explicitly reject
        // legacy initialize/absolute-home commands.
        if (!pdl.StartsWith("\r\n;PR;PU", StringComparison.Ordinal))
            throw new InvalidDataException(pipelineName + " output must begin in current-head relative mode (CR/LF;PR;PU).");

        var requiredRelative = new[]
        {
            ";PR;",
            ";PU",
            ";PD",
            ";PU;!PG;"
        };
        foreach (var marker in requiredRelative)
        {
            if (!pdl.Contains(marker, StringComparison.Ordinal))
                throw new InvalidDataException(pipelineName + " output is missing current-head relative PDL marker: " + marker);
        }

        if (pdl.Contains(";IN;", StringComparison.Ordinal) ||
            pdl.Contains(";PA0,0", StringComparison.Ordinal) ||
            pdl.Contains(";PU0,0;!PG;", StringComparison.Ordinal))
            throw new InvalidDataException(pipelineName + " output unexpectedly initializes or returns to absolute device origin.");
    }
    else
    {
        // The isolated V1.3.1.1 upgrade fixture deliberately retains the old
        // filter DLL; this mode validates its known absolute-coordinate output
        // without weakening the current-driver tests.
        if (!pdl.StartsWith("\r\n;IN;PA0,0", StringComparison.Ordinal))
            throw new InvalidDataException(pipelineName + " legacy-upgrade fixture must retain the original absolute PDL prefix (CR/LF;IN;PA0,0).");

        var requiredLegacy = new[]
        {
            ";IN;",
            ";PA0,0",
            ";PU",
            ";PD",
            ";PU0,0;!PG;"
        };
        foreach (var marker in requiredLegacy)
        {
            if (!pdl.Contains(marker, StringComparison.Ordinal))
                throw new InvalidDataException(pipelineName + " legacy-upgrade fixture is missing the original absolute PDL marker: " + marker);
        }
    }

    if (!pdl.TrimEnd().EndsWith("!PG;", StringComparison.Ordinal))
        throw new InvalidDataException(pipelineName + " output does not terminate with the HC-630 end-of-page command !PG;.");

    if (pdl.Contains("<FixedPage", StringComparison.Ordinal) ||
        pdl.Contains("<?xml", StringComparison.Ordinal))
        throw new InvalidDataException(pipelineName + " output is still XPS/XML; the HOSACO render filter did not produce device PDL.");

    Console.WriteLine("PASS: " + pipelineName + " vector print became HC-630 PDL (" + bytes.Length + " bytes).");
}



static class NativePrintTicket
{
    [DllImport("prntvpt.dll", EntryPoint = "PTOpenProvider", CharSet = CharSet.Unicode, PreserveSig = true)]
    internal static extern int PTOpenProvider(string printerName, uint version, out IntPtr provider);

    [DllImport("prntvpt.dll", EntryPoint = "PTGetPrintCapabilities", PreserveSig = true)]
    internal static extern int PTGetPrintCapabilities(
        IntPtr provider,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream? printTicket,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream capabilities,
        out IntPtr errorMessage);

    [DllImport("prntvpt.dll", EntryPoint = "PTConvertDevModeToPrintTicket", PreserveSig = true)]
    internal static extern int PTConvertDevModeToPrintTicket(
        IntPtr provider,
        uint devModeBytes,
        IntPtr devMode,
        int scope,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream printTicket);

    [DllImport("prntvpt.dll", EntryPoint = "PTMergeAndValidatePrintTicket", PreserveSig = true)]
    internal static extern int PTMergeAndValidatePrintTicket(
        IntPtr provider,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream baseTicket,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream? deltaTicket,
        uint scope,
        [MarshalAs(UnmanagedType.Interface)] System.Runtime.InteropServices.ComTypes.IStream resultTicket,
        out IntPtr errorMessage);

    [DllImport("prntvpt.dll", EntryPoint = "PTCloseProvider", PreserveSig = true)]
    internal static extern int PTCloseProvider(IntPtr provider);

    [DllImport("ole32.dll", EntryPoint = "CreateStreamOnHGlobal", PreserveSig = true)]
    internal static extern int CreateStreamOnHGlobal(
        IntPtr globalMemory,
        [MarshalAs(UnmanagedType.Bool)] bool deleteOnRelease,
        out System.Runtime.InteropServices.ComTypes.IStream stream);

    [DllImport("oleaut32.dll", EntryPoint = "SysFreeString")]
    internal static extern void SysFreeString(IntPtr bstr);
}

static class NativeGdi
{
    internal const int HORZRES = 8;
    internal const int VERTRES = 10;
    internal const int LOGPIXELSX = 88;
    internal const int LOGPIXELSY = 90;
    internal const int PS_SOLID = 0;
    internal const int BS_SOLID = 0;
    internal const uint PS_GEOMETRIC = 0x00010000;
    internal const uint PS_ENDCAP_FLAT = 0x00000200;
    internal const uint PS_JOIN_MITER = 0x00002000;
    internal const int DM_OUT_BUFFER = 0x00000002;
    internal const int DM_IN_BUFFER = 0x00000008;
    internal const int IDOK = 1;

    [StructLayout(LayoutKind.Sequential)]
    internal struct SIZEL
    {
        public int cx;
        public int cy;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct RECTL
    {
        public int left;
        public int top;
        public int right;
        public int bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct LOGBRUSH
    {
        public uint lbStyle;
        public uint lbColor;
        public IntPtr lbHatch;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    internal struct FORM_INFO_1W
    {
        public uint Flags;
        [MarshalAs(UnmanagedType.LPWStr)] public string Name;
        public SIZEL Size;
        public RECTL ImageableArea;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    internal struct DOCINFOW
    {
        public int cbSize;
        [MarshalAs(UnmanagedType.LPWStr)] public string lpszDocName;
        [MarshalAs(UnmanagedType.LPWStr)] public string? lpszOutput;
        [MarshalAs(UnmanagedType.LPWStr)] public string? lpszDatatype;
        public uint fwType;
    }

    [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool OpenPrinterW(string printerName, out IntPtr printerHandle, IntPtr defaults);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool ClosePrinter(IntPtr printerHandle);

    [DllImport("winspool.drv", EntryPoint = "AddFormW", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool AddFormW(IntPtr printerHandle, uint level, ref FORM_INFO_1W form);

    [DllImport("winspool.drv", EntryPoint = "DocumentPropertiesW", CharSet = CharSet.Unicode, SetLastError = true)]
    internal static extern int DocumentPropertiesW(IntPtr hwnd, IntPtr printerHandle, string printerName,
        IntPtr outputDevMode, IntPtr inputDevMode, int mode);

    [DllImport("gdi32.dll", EntryPoint = "CreateDCW", CharSet = CharSet.Unicode, SetLastError = true)]
    internal static extern IntPtr CreateDCW(string? pwszDriver, string pwszDevice, string? pwszOutput, IntPtr pdm);

    [DllImport("gdi32.dll", EntryPoint = "StartDocW", CharSet = CharSet.Unicode, SetLastError = true)]
    internal static extern int StartDocW(IntPtr hdc, ref DOCINFOW lpdi);

    [DllImport("gdi32.dll", EntryPoint = "StartPage", SetLastError = true)]
    internal static extern int StartPage(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "EndPage", SetLastError = true)]
    internal static extern int EndPage(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "EndDoc", SetLastError = true)]
    internal static extern int EndDoc(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "AbortDoc", SetLastError = true)]
    internal static extern int AbortDoc(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "DeleteDC", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool DeleteDC(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "GetDeviceCaps", SetLastError = true)]
    internal static extern int GetDeviceCaps(IntPtr hdc, int index);

    [DllImport("gdi32.dll", EntryPoint = "CreatePen", SetLastError = true)]
    internal static extern IntPtr CreatePen(int style, int width, uint color);

    [DllImport("gdi32.dll", EntryPoint = "ExtCreatePen", SetLastError = true)]
    internal static extern IntPtr ExtCreatePen(
        uint penStyle, uint width, ref LOGBRUSH brush, uint styleCount, IntPtr styleEntries);

    [DllImport("gdi32.dll", EntryPoint = "SelectObject", SetLastError = true)]
    internal static extern IntPtr SelectObject(IntPtr hdc, IntPtr obj);

    [DllImport("gdi32.dll", EntryPoint = "DeleteObject", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool DeleteObject(IntPtr obj);

    [DllImport("gdi32.dll", EntryPoint = "CreateSolidBrush", SetLastError = true)]
    internal static extern IntPtr CreateSolidBrush(uint color);

    [DllImport("gdi32.dll", EntryPoint = "MoveToEx", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool MoveToEx(IntPtr hdc, int x, int y, out POINT oldPoint);

    [DllImport("gdi32.dll", EntryPoint = "LineTo", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool LineTo(IntPtr hdc, int x, int y);

    [DllImport("gdi32.dll", EntryPoint = "Ellipse", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool Ellipse(IntPtr hdc, int left, int top, int right, int bottom);

    [DllImport("gdi32.dll", EntryPoint = "BeginPath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool BeginPath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "EndPath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool EndPath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "AbortPath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool AbortPath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "StrokePath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool StrokePath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "WidenPath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool WidenPath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "FillPath", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool FillPath(IntPtr hdc);

    [DllImport("gdi32.dll", EntryPoint = "PolyBezierTo", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool PolyBezierTo(IntPtr hdc, [In] POINT[] points, uint count);

    [DllImport("gdi32.dll", EntryPoint = "PolyDraw", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    internal static extern bool PolyDraw(IntPtr hdc, [In] POINT[] points, [In] byte[] types, int count);

    [StructLayout(LayoutKind.Sequential)]
    internal struct POINT
    {
        public int X;
        public int Y;
    }
}

