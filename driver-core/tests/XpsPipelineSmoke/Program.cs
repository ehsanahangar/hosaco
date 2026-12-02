using System;
using System.IO;
using System.Threading;
using System.Drawing.Printing;
using DrawingColor = System.Drawing.Color;
using DrawingPen = System.Drawing.Pen;
using System.Printing;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Xps;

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

    var pageContent = new PageContent();
    pageContent.Child = page;
    document.Pages.Add(pageContent);

    var writer = PrintQueue.CreateXpsDocumentWriter(queue);
    writer.Write(document);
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

static void PrintGdiVector(string printerName)
{
    using var document = new PrintDocument();
    document.PrinterSettings.PrinterName = printerName;
    if (!document.PrinterSettings.IsValid)
        throw new InvalidOperationException("The selected GDI print queue is unavailable: " + printerName);

    document.DocumentName = "HOSACO HC-630 GDI vector pipeline smoke";
    document.PrintController = new StandardPrintController();
    document.DefaultPageSettings.Margins = new Margins(0, 0, 0, 0);
    document.PrintPage += (_, e) =>
    {
        using var pen = new DrawingPen(DrawingColor.Black, 1.5f);
        e.Graphics.DrawRectangle(pen, 96, 96, 96, 96);
        e.HasMorePages = false;
    };

    // This uses the ordinary Win32 GDI printing API. The selected XPSDrv
    // print queue is expected to route the resulting job through its filter pipeline.
    document.Print();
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

static void VerifyPdl(string path, string pipelineName)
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
    var required = new[]
    {
        ";IN;",
        ";PA0,0",
        ";PU",
        ";PD",
        ";PU0,0;!PG;"
    };

    foreach (var marker in required)
    {
        if (!pdl.Contains(marker, StringComparison.Ordinal))
            throw new InvalidDataException(pipelineName + " output is missing HC-630 PDL marker: " + marker);
    }

    if (!pdl.TrimEnd().EndsWith("!PG;", StringComparison.Ordinal))
        throw new InvalidDataException(pipelineName + " output does not terminate with the HC-630 end-of-page command !PG;.");

    if (pdl.Contains("<FixedPage", StringComparison.Ordinal) ||
        pdl.Contains("<?xml", StringComparison.Ordinal))
        throw new InvalidDataException(pipelineName + " output is still XPS/XML; the HOSACO render filter did not produce device PDL.");

    Console.WriteLine("PASS: " + pipelineName + " vector print became HC-630 PDL (" + bytes.Length + " bytes).");
}
