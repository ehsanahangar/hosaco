using System.Printing;
using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Markup;
using System.Windows.Shapes;
using System.Windows.Xps;

if (args.Length != 2)
{
    Console.Error.WriteLine("Usage: HOSACO-XpsPipelineSmoke.exe <printer-queue> <captured-output-file>");
    return 2;
}

var printerName = args[0];
var outputPath = Path.GetFullPath(args[1]);

try
{
    if (File.Exists(outputPath))
        File.Delete(outputPath);

    using var server = new LocalPrintServer();
    using var queue = server.GetPrintQueue(printerName);
    queue.Refresh();

    if (!string.Equals(queue.Name, printerName, StringComparison.Ordinal))
        throw new InvalidOperationException("The selected print queue could not be opened.");

    // A one-page vector-only FixedDocument. This is a normal WPF/XPS print job,
    // not RAW, XPS_PASS, or a direct call to the plotter COM port.
    const double pageDip = 480.0;
    var document = new FixedDocument();
    document.DocumentPaginator.PageSize = new Size(pageDip, pageDip);

    var page = new FixedPage
    {
        Width = pageDip,
        Height = pageDip
    };

    var outline = new System.Windows.Shapes.Path
    {
        Data = Geometry.Parse("M 96,96 L 192,96 L 192,192 L 96,192 Z"),
        Stroke = Brushes.Black,
        StrokeThickness = 1.0,
        Fill = Brushes.Transparent
    };
    page.Children.Add(outline);

    var pageContent = new PageContent();
    ((IAddChild)pageContent).AddChild(page);
    document.Pages.Add(pageContent);

    var writer = PrintQueue.CreateXpsDocumentWriter(queue);
    writer.Write(document);

    // Local Port monitor writes the rendered device PDL to this path after the
    // filter pipeline completes. Wait briefly for the file length to stabilize.
    long previousLength = -1;
    var stableReads = 0;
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
        throw new IOException("The XPS print pipeline did not create the local-port capture file.");

    var bytes = File.ReadAllBytes(outputPath);
    if (bytes.Length == 0)
        throw new IOException("The local-port capture file is empty.");

    var pdl = Encoding.ASCII.GetString(bytes);
    var required = new[]
    {
        ";IN;PA0,0",
        ";PU",
        ";PD",
        ";PU0,0;!PG;"
    };

    foreach (var marker in required)
    {
        if (!pdl.Contains(marker, StringComparison.Ordinal))
            throw new InvalidDataException("Rendered device PDL is missing marker: " + marker);
    }

    // Ensure the captured output is the plotter PDL emitted by HOSACOFilter,
    // not an XPS/XML document that bypassed the render pipeline.
    if (pdl.Contains("<FixedPage", StringComparison.Ordinal) ||
        pdl.Contains("<?xml", StringComparison.Ordinal))
        throw new InvalidDataException("Captured output is still XPS/XML; the HOSACO render filter did not produce device PDL.");

    Console.WriteLine("PASS: normal WPF/XPS vector job passed through the HOSACO V4 render filter.");
    Console.WriteLine("Queue: " + printerName);
    Console.WriteLine("Captured bytes: " + bytes.Length);
    Console.WriteLine("Verified markers: " + string.Join(", ", required));
    Console.WriteLine("No COM port was opened and no plotter movement was sent.");
    return 0;
}
catch (Exception ex)
{
    Console.Error.WriteLine("FAIL: XPS-to-HC630 PDL pipeline smoke test.");
    Console.Error.WriteLine(ex);
    return 1;
}
