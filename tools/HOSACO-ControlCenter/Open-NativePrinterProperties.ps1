param(
    [Parameter(Mandatory=$true)]
    [string]$QueueName,
    [Parameter(Mandatory=$true)]
    [string]$DiagnosticPath
)

$ErrorActionPreference = 'Stop'
$diagnosticDirectory = Split-Path -Parent $DiagnosticPath
New-Item -ItemType Directory -Force -Path $diagnosticDirectory | Out-Null
Set-Content -LiteralPath $DiagnosticPath -Value ('Queue: ' + $QueueName) -Encoding UTF8

function Write-Diagnostic([string]$message) {
    Add-Content -LiteralPath $DiagnosticPath -Value $message -Encoding UTF8
}

try {
    if (-not ('HOSACONativePrinterProperties' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

[StructLayout(LayoutKind.Sequential)]
public struct HOSACOPRINTERDEFAULTS {
    public IntPtr pDatatype;
    public IntPtr pDevMode;
    public UInt32 DesiredAccess;
}

public static class HOSACONativePrinterProperties
{
    // PRINTER_ACCESS_ADMINISTER is required for the native device-property call.
    private const UInt32 PRINTER_ACCESS_ADMINISTER = 0x00000004;

    [DllImport("winspool.drv", EntryPoint="OpenPrinterW", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool OpenPrinter(string printerName, out IntPtr printerHandle, ref HOSACOPRINTERDEFAULTS defaults);

    [DllImport("winspool.drv", EntryPoint="PrinterProperties", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool PrinterProperties(IntPtr ownerWindow, IntPtr printerHandle);

    [DllImport("winspool.drv", EntryPoint="ClosePrinter", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ClosePrinter(IntPtr printerHandle);

    public static HOSACOPRINTERDEFAULTS CreateAdminDefaults() {
        return new HOSACOPRINTERDEFAULTS {
            pDatatype = IntPtr.Zero,
            pDevMode = IntPtr.Zero,
            DesiredAccess = PRINTER_ACCESS_ADMINISTER
        };
    }
}
'@
    }
    Write-Diagnostic 'P/Invoke declarations loaded.'
    $defaults = [HOSACOPRINTERDEFAULTS]::new()
    $defaults.DesiredAccess = 4
    $printerHandle = [IntPtr]::Zero
    $opened = [HOSACONativePrinterProperties]::OpenPrinter($QueueName, [ref]$printerHandle, [ref]$defaults)
    if (-not $opened) {
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "OpenPrinterW failed (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
    }
    Write-Diagnostic ('OpenPrinterW succeeded. Handle=0x{0:X}' -f $printerHandle.ToInt64())

    try {
        Write-Diagnostic 'Calling winspool.drv!PrinterProperties(HWND=NULL, hPrinter)...'
        $shown = [HOSACONativePrinterProperties]::PrinterProperties([IntPtr]::Zero, $printerHandle)
        if (-not $shown) {
            $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw "PrinterProperties returned FALSE (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
        }
        Write-Diagnostic 'PrinterProperties returned TRUE after the modal property sheet was closed.'
    } finally {
        [void][HOSACONativePrinterProperties]::ClosePrinter($printerHandle)
        Write-Diagnostic 'ClosePrinter completed.'
    }
} catch {
    Write-Diagnostic ('ERROR: ' + $_.Exception.ToString())
    exit 1
}
