param(
    [Parameter(Mandatory=$true)]
    [string]$QueueName
)

$ErrorActionPreference = 'Stop'

if (-not ('HOSACONativePrinterProperties' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class HOSACONativePrinterProperties
{
    [DllImport("winspool.drv", EntryPoint="OpenPrinterW", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool OpenPrinter(string printerName, out IntPtr printerHandle, IntPtr defaults);

    [DllImport("winspool.drv", EntryPoint="PrinterProperties", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool PrinterProperties(IntPtr ownerWindow, IntPtr printerHandle);

    [DllImport("winspool.drv", EntryPoint="ClosePrinter", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ClosePrinter(IntPtr printerHandle);
}
'@
}

$printerHandle = [IntPtr]::Zero
if (-not [HOSACONativePrinterProperties]::OpenPrinter($QueueName, [ref]$printerHandle, [IntPtr]::Zero)) {
    $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    throw "OpenPrinterW failed for '$QueueName' (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
}

try {
    # The native PrinterProperties API is documented to open printer device Properties.
    # This should trigger the Unidrv IPrintOemUI DevicePropertySheets callback.
    if (-not [HOSACONativePrinterProperties]::PrinterProperties([IntPtr]::Zero, $printerHandle)) {
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "PrinterProperties failed (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
    }
} finally {
    [void][HOSACONativePrinterProperties]::ClosePrinter($printerHandle)
}
