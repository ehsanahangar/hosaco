using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace Hosaco.ControlCenter;

internal static class WindowsMediaForm
{
    private const int ErrorAlreadyExists = 183;
    private const int ErrorFileExists = 80;
    private const int ErrorInsufficientBuffer = 122;
    private const int ErrorInvalidPrinterName = 1801;
    private const uint PrinterAccessAdminister = 0x00000004;
    private const int MarginMicrometres = 10000;
    private static readonly string[] HosacoQueueNames =
    {
        "HOSACO HC-630 (Independent V1.2)",
        "HOSACO HC-630 (File Output Test V1.2)"
    };

    [StructLayout(LayoutKind.Sequential)]
    private struct SizeL { public int Width; public int Height; }

    [StructLayout(LayoutKind.Sequential)]
    private struct RectL { public int Left; public int Top; public int Right; public int Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct PrinterDefaults
    {
        public IntPtr pDatatype;
        public IntPtr pDevMode;
        public uint DesiredAccess;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct FormInfo1
    {
        public uint Flags;
        [MarshalAs(UnmanagedType.LPWStr)] public string Name;
        public SizeL Size;
        public RectL ImageableArea;
    }

    [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool OpenPrinter(string printerName, out IntPtr printer, ref PrinterDefaults defaults);

    [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
    private static extern bool ClosePrinter(IntPtr printer);

    [DllImport("winspool.drv", EntryPoint = "AddFormW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool AddForm(IntPtr printer, uint level, ref FormInfo1 form);

    [DllImport("winspool.drv", EntryPoint = "GetFormW", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool GetForm(IntPtr printer, string formName, uint level,
        IntPtr formBuffer, uint bufferSize, out uint bytesNeeded);

    public static string Register(decimal widthMm, decimal lengthMm)
    {
        var name = BuildForm(widthMm, lengthMm).Name;
        var registered = 0;
        foreach (var queueName in HosacoQueueNames)
        {
            try
            {
                Register(widthMm, lengthMm, queueName);
                registered++;
            }
            catch (Win32Exception ex) when (ex.NativeErrorCode == ErrorInvalidPrinterName)
            {
                // It is normal for only one of the hardware/file-output queues to exist.
            }
        }

        if (registered == 0)
            throw new InvalidOperationException("Install a HOSACO HC-630 V1.2 queue before registering a custom paper size.");
        return name;
    }

    public static string Register(decimal widthMm, decimal lengthMm, string printerName)
    {
        if (string.IsNullOrWhiteSpace(printerName))
            throw new ArgumentException("A HOSACO printer queue name is required.", nameof(printerName));

        var form = BuildForm(widthMm, lengthMm);
        var defaults = new PrinterDefaults { DesiredAccess = PrinterAccessAdminister };
        if (!OpenPrinter(printerName, out var printer, ref defaults))
            throw new Win32Exception(Marshal.GetLastWin32Error(),
                "Could not open the HOSACO queue with administrator access: " + printerName);

        try
        {
            if (AddForm(printer, 1, ref form)) return form.Name;
            var error = Marshal.GetLastWin32Error();
            if (error == ErrorAlreadyExists || error == ErrorFileExists)
            {
                if (ExistingFormMatches(printer, form))
                    return form.Name; // Reuse only an existing form with identical physical dimensions and imageable area.

                throw new InvalidOperationException(
                    "A Windows paper form named " + form.Name +
                    " already exists with different dimensions or printable margins. It was not overwritten.");
            }
            throw new Win32Exception(error, "Windows could not register the custom paper form for " + printerName + ".");
        }
        finally { ClosePrinter(printer); }
    }


    private static bool ExistingFormMatches(IntPtr printer, FormInfo1 requested)
    {
        _ = GetForm(printer, requested.Name, 1, IntPtr.Zero, 0, out var requiredBytes);
        var queryError = Marshal.GetLastWin32Error();
        if (requiredBytes < Marshal.SizeOf<FormInfo1>() ||
            (queryError != ErrorInsufficientBuffer && requiredBytes == 0))
            return false;

        var buffer = Marshal.AllocHGlobal(checked((int)requiredBytes));
        try
        {
            if (!GetForm(printer, requested.Name, 1, buffer, requiredBytes, out _))
                return false;

            var existing = Marshal.PtrToStructure<FormInfo1>(buffer);
            return string.Equals(existing.Name, requested.Name, StringComparison.OrdinalIgnoreCase) &&
                   existing.Size.Width == requested.Size.Width &&
                   existing.Size.Height == requested.Size.Height &&
                   existing.ImageableArea.Left == requested.ImageableArea.Left &&
                   existing.ImageableArea.Top == requested.ImageableArea.Top &&
                   existing.ImageableArea.Right == requested.ImageableArea.Right &&
                   existing.ImageableArea.Bottom == requested.ImageableArea.Bottom;
        }
        finally
        {
            Marshal.FreeHGlobal(buffer);
        }
    }

    private static FormInfo1 BuildForm(decimal widthMm, decimal lengthMm)
    {
        if (widthMm < 30m || widthMm > 630m || lengthMm < 30m || lengthMm > 4980m ||
            decimal.Truncate(widthMm) != widthMm || decimal.Truncate(lengthMm) != lengthMm)
            throw new ArgumentOutOfRangeException(nameof(widthMm),
                "Paper dimensions must be whole millimetres: width 30–630 mm, length 30–4980 mm.");

        var width = checked((int)(widthMm * 1000m));
        var height = checked((int)(lengthMm * 1000m));
        return new FormInfo1
        {
            Flags = 0,
            Name = $"HC630_{widthMm:0}x{lengthMm:0}",
            Size = new SizeL { Width = width, Height = height },
            ImageableArea = new RectL
            {
                Left = MarginMicrometres, Top = MarginMicrometres,
                Right = width - MarginMicrometres, Bottom = height - MarginMicrometres
            }
        };
    }
}