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
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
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
    // PRINTER_ALL_ACCESS = STANDARD_RIGHTS_REQUIRED |
    // PRINTER_ACCESS_ADMINISTER | PRINTER_ACCESS_USE.
    public const UInt32 PRINTER_ALL_ACCESS = 0x000F000C;

    [DllImport("winspool.drv", EntryPoint="OpenPrinterW", CharSet=CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool OpenPrinter(string printerName, out IntPtr printerHandle, ref HOSACOPRINTERDEFAULTS defaults);

    [DllImport("winspool.drv", EntryPoint="PrinterProperties", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool PrinterProperties(IntPtr ownerWindow, IntPtr printerHandle);

    [DllImport("winspool.drv", EntryPoint="ClosePrinter", ExactSpelling=true, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool ClosePrinter(IntPtr printerHandle);
}
'@
    }
    Write-Diagnostic 'P/Invoke declarations loaded.'
    $defaults = [HOSACOPRINTERDEFAULTS]::new()
    $defaults.DesiredAccess = [HOSACONativePrinterProperties]::PRINTER_ALL_ACCESS
    $printerHandle = [IntPtr]::Zero
    $opened = [HOSACONativePrinterProperties]::OpenPrinter($QueueName, [ref]$printerHandle, [ref]$defaults)
    if (-not $opened) {
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        throw "OpenPrinterW(PRINTER_ALL_ACCESS) failed (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
    }
    Write-Diagnostic ('OpenPrinterW(PRINTER_ALL_ACCESS) succeeded. Handle=0x{0:X}' -f $printerHandle.ToInt64())

    $ownerForm = $null
    try {
        # PrinterProperties expects an application window to own the modal sheet.
        # Create a real WinForms top-level HWND (rather than HWND_DESKTOP) on this
        # STA thread, then keep its handle alive for the complete API call.
        $ownerForm = [System.Windows.Forms.Form]::new()
        $ownerForm.Text = 'HOSACO Printer Properties Test Owner'
        $ownerForm.ShowInTaskbar = $false
        $ownerForm.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedToolWindow
        $ownerForm.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $ownerForm.Location = [System.Drawing.Point]::new(0,0)
        $ownerForm.Size = [System.Drawing.Size]::new(2,2)
        $ownerForm.Opacity = 0
        $ownerForm.Show()
        [System.Windows.Forms.Application]::DoEvents()
        $owner = $ownerForm.Handle
        Write-Diagnostic ('Created WinForms owner HWND=0x{0:X}; visible={1}' -f $owner.ToInt64(),$ownerForm.Visible)
        if ($owner -eq [IntPtr]::Zero) {
            throw 'WinForms owner form returned a null HWND.'
        }

        $shown = [HOSACONativePrinterProperties]::PrinterProperties($owner, $printerHandle)
        $errorCode = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
        Write-Diagnostic ('PrinterProperties return={0}; immediate Win32LastError={1}' -f $shown,$errorCode)
        if (-not $shown) {
            throw "PrinterProperties returned FALSE (Win32 $errorCode): $([ComponentModel.Win32Exception]::new($errorCode).Message)"
        }
        Write-Diagnostic 'PrinterProperties returned TRUE after the modal property sheet was closed.'
    } finally {
        if ($null -ne $ownerForm) {
            try { $ownerForm.Close() } catch {}
            try { $ownerForm.Dispose() } catch {}
            Write-Diagnostic 'WinForms owner form closed and disposed.'
        }
        [void][HOSACONativePrinterProperties]::ClosePrinter($printerHandle)
        Write-Diagnostic 'ClosePrinter completed.'
    }
} catch {
    Write-Diagnostic ('ERROR: ' + $_.Exception.ToString())
    exit 1
}
