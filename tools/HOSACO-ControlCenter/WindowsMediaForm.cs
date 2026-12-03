using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Hosaco.ControlCenter;

internal static class WindowsMediaForm
{
    private const int ErrorAlreadyExists = 183;
    private const int MarginMicrometres = 10000;

    [StructLayout(LayoutKind.Sequential)]
    private struct SizeL { public int Width; public int Height; }

    [StructLayout(LayoutKind.Sequential)]
    private struct RectL { public int Left; public int Top; public int Right; public int Bottom; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct FormInfo1
    {
        public uint Flags;
        [MarshalAs(UnmanagedType.LPWStr)] public string Name;
        public SizeL Size;
        public RectL ImageableArea;
    }

    [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool OpenPrinter(string? printerName, out IntPtr printer, IntPtr defaults);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    private static extern bool ClosePrinter(IntPtr printer);

    [DllImport("winspool.drv", EntryPoint = "AddFormW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool AddForm(IntPtr printer, uint level, ref FormInfo1 form);

    public static string Register(decimal widthMm, decimal lengthMm)
    {
        if (widthMm < 30m || widthMm > 610m || lengthMm < 30m || lengthMm > 4980m ||
            decimal.Truncate(widthMm) != widthMm || decimal.Truncate(lengthMm) != lengthMm)
            throw new ArgumentOutOfRangeException(nameof(widthMm), "Paper dimensions must be whole millimetres: width 30–610 mm, length 30–4980 mm.");

        var width = checked((int)(widthMm * 1000m));
        var height = checked((int)(lengthMm * 1000m));
        var name = $"HC630_{widthMm:0}x{lengthMm:0}";
        var form = new FormInfo1
        {
            Flags = 0,
            Name = name,
            Size = new SizeL { Width = width, Height = height },
            ImageableArea = new RectL
            {
                Left = MarginMicrometres, Top = MarginMicrometres,
                Right = width - MarginMicrometres, Bottom = height - MarginMicrometres
            }
        };

        if (!OpenPrinter(null, out var printer, IntPtr.Zero))
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not open the local Windows print server to register a paper form.");

        try
        {
            if (AddForm(printer, 1, ref form)) return name;
            var error = Marshal.GetLastWin32Error();
            if (error == ErrorAlreadyExists) return name;
            throw new Win32Exception(error, "Windows could not register the custom HOSACO paper form.");
        }
        finally { ClosePrinter(printer); }
    }
}