param(
    [Parameter(Mandatory=$true)][string]$QueueName,
    [Parameter(Mandatory=$true)][string]$OutputDirectory,
    [string]$DriverName = 'HOSACO HC-630 Independent V1.6.2',
    [ValidateRange(30,630)][int]$MediaWidthMm = 63,
    [ValidateRange(30,4980)][int]$FeedLengthMm = 100
)

$ErrorActionPreference = 'Stop'
if (-not ('HOSACO.PrinterDevModeReadback' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

namespace HOSACO
{
    public static class PrinterDevModeReadback
    {
        private const int DM_OUT_BUFFER = 2;
        private const int IDOK = 1;

        [DllImport("winspool.drv", EntryPoint = "OpenPrinterW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool OpenPrinter(string printerName, out IntPtr printer, IntPtr defaults);

        [DllImport("winspool.drv", EntryPoint = "ClosePrinter", SetLastError = true)]
        private static extern bool ClosePrinter(IntPtr printer);

        [DllImport("winspool.drv", EntryPoint = "GetPrinterW", SetLastError = true)]
        private static extern bool GetPrinter(IntPtr printer, uint level, IntPtr buffer, uint bufferSize, out uint needed);

        [DllImport("winspool.drv", EntryPoint = "DocumentPropertiesW", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern int DocumentProperties(IntPtr hwnd, IntPtr printer, string deviceName,
            IntPtr outputMode, IntPtr inputMode, int mode);

        private static IntPtr Open(string name)
        {
            if (!OpenPrinter(name, out var printer, IntPtr.Zero))
                throw new Win32Exception(Marshal.GetLastWin32Error(), "OpenPrinterW failed for " + name);
            return printer;
        }

        private static byte[] CopyMode(IntPtr mode)
        {
            if (mode == IntPtr.Zero) return Array.Empty<byte>();
            var publicSize = unchecked((ushort)Marshal.ReadInt16(mode, 68));
            var privateSize = unchecked((ushort)Marshal.ReadInt16(mode, 70));
            var total = (int)publicSize + privateSize;
            if (publicSize < 72 || total < publicSize || total > 1024 * 1024)
                throw new InvalidOperationException("Windows returned an invalid DEVMODE size: dmSize=" +
                    publicSize + ", dmDriverExtra=" + privateSize + ".");
            var bytes = new byte[total];
            Marshal.Copy(mode, bytes, 0, total);
            return bytes;
        }

        // PRINTER_INFO_8 and PRINTER_INFO_9 each begin with a DEVMODE pointer.
        // Level 9 is the current user's per-printer default; level 8 is the
        // machine-wide default. Both are read without changing the queue.
        public static byte[] GetPrinterDevMode(string printerName, uint level)
        {
            if (level != 2 && level != 8 && level != 9)
                throw new ArgumentOutOfRangeException(nameof(level), "Only PRINTER_INFO_2/8/9 are supported.");
            var printer = Open(printerName);
            try
            {
                var success = GetPrinter(printer, level, IntPtr.Zero, 0, out var needed);
                var firstError = Marshal.GetLastWin32Error();
                if (needed == 0) {
                    if (success || firstError == 0) return Array.Empty<byte>();
                    throw new Win32Exception(firstError, "GetPrinterW size query failed for level " + level);
                }
                var buffer = Marshal.AllocHGlobal(checked((int)needed));
                try
                {
                    if (!GetPrinter(printer, level, buffer, needed, out var returned))
                        throw new Win32Exception(Marshal.GetLastWin32Error(), "GetPrinterW failed for level " + level);
                    // PRINTER_INFO_2W begins with seven pointer fields before pDevMode.
                    // PRINTER_INFO_8/9 begin directly with pDevMode.
                    var pointerOffset = level == 2 ? checked(7 * IntPtr.Size) : 0;
                    var mode = Marshal.ReadIntPtr(buffer, pointerOffset);
                    return CopyMode(mode);
                }
                finally { Marshal.FreeHGlobal(buffer); }
            }
            finally { ClosePrinter(printer); }
        }

        // Without an input DEVMODE, DocumentProperties(DM_OUT_BUFFER) returns
        // driver/spooler defaults. It is a diagnostic baseline, not proof that
        // PSN_APPLY saved the current-user or queue DEVMODE.
        public static byte[] GetDocumentPropertiesDefaultDevMode(string printerName)
        {
            var printer = Open(printerName);
            try
            {
                var required = DocumentProperties(IntPtr.Zero, printer, printerName,
                    IntPtr.Zero, IntPtr.Zero, 0);
                if (required <= 0 || required > 1024 * 1024)
                    throw new InvalidOperationException("DocumentPropertiesW size query returned " + required + ".");
                var buffer = Marshal.AllocHGlobal(required);
                try
                {
                    var result = DocumentProperties(IntPtr.Zero, printer, printerName,
                        buffer, IntPtr.Zero, DM_OUT_BUFFER);
                    if (result != IDOK)
                        throw new InvalidOperationException("DocumentPropertiesW(DM_OUT_BUFFER) returned " + result + ".");
                    return CopyMode(buffer);
                }
                finally { Marshal.FreeHGlobal(buffer); }
            }
            finally { ClosePrinter(printer); }
        }
    }
}
'@
}
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$reportPath = Join-Path $OutputDirectory 'printer-properties-runtime-test.txt'
$script:captured = New-Object System.Collections.Generic.List[string]
$script:failures = New-Object System.Collections.Generic.List[string]
$script:openedProcesses = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
$script:preferencesOpenedFromDevice = $false
$script:printQueueOpenedFromDevice = $false

function Get-DesktopWindows {
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Window)
    return [System.Windows.Automation.AutomationElement]::RootElement.FindAll(
        [System.Windows.Automation.TreeScope]::Children, $condition)
}

function Get-WindowSnapshot {
    $items = @()
    try {
        foreach ($window in (Get-DesktopWindows)) {
            try {
                $items += ('Title="{0}" PID={1} Offscreen={2}' -f $window.Current.Name, $window.Current.ProcessId, $window.Current.IsOffscreen)
            } catch {}
        }
    } catch {
        $items += ('UI Automation desktop enumeration failed: ' + $_.Exception.Message)
    }
    return $items
}

function Find-PropertyDialog {
    param([string]$QueueName, [datetime]$Deadline)
    do {
        foreach ($window in (Get-DesktopWindows)) {
            try {
                $name = [string]$window.Current.Name
                if ($name -and ($name.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                    $name -match '(?i)printer properties|printing preferences')) {
                    return $window
                }
            } catch {}
        }
        Start-Sleep -Milliseconds 400
    } while ((Get-Date) -lt $Deadline)
    return $null
}

function Get-WindowTabNames {
    param([System.Windows.Automation.AutomationElement]$Window)
    $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::TabItem)
    $tabs = $Window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
    $names = @()
    foreach ($tab in $tabs) {
        try {
            $name = [string]$tab.Current.Name
            if (-not [string]::IsNullOrWhiteSpace($name)) { $names += $name }
        } catch {}
    }
    return @($names | Select-Object -Unique)
}

function Find-WindowWithTabs {
    param(
        [string[]]$ExpectedTabs,
        [datetime]$Deadline,
        [System.Windows.Automation.AutomationElement]$ExcludeWindow
    )
    do {
        foreach ($candidate in (Get-DesktopWindows)) {
            try {
                if ($null -ne $ExcludeWindow -and
                    $candidate.Current.NativeWindowHandle -eq $ExcludeWindow.Current.NativeWindowHandle) {
                    continue
                }
                $names = @(Get-WindowTabNames -Window $candidate)
                $allPresent = $true
                foreach ($expected in $ExpectedTabs) {
                    if (-not ($names | Where-Object {
                        [string]::Equals($_, $expected, [StringComparison]::OrdinalIgnoreCase)
                    })) {
                        $allPresent = $false
                        break
                    }
                }
                if ($allPresent) { return $candidate }
            } catch {}
        }
        Start-Sleep -Milliseconds 300
    } while ((Get-Date) -lt $Deadline)
    return $null
}

function Find-WindowWithTitle {
    param(
        [string]$TitleFragment,
        [datetime]$Deadline,
        [System.Windows.Automation.AutomationElement]$ExcludeWindow,
        [System.Windows.Automation.AutomationElement]$AlsoExcludeWindow
    )
    $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Window)
    do {
        $candidates = New-Object System.Collections.ArrayList
        foreach ($topLevel in (Get-DesktopWindows)) {
            [void]$candidates.Add($topLevel)
            try {
                # DialogBoxParam-owned modal windows may be exposed as descendants
                # of the PrintUI host instead of direct desktop children.
                $descendants = $topLevel.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)
                foreach ($descendant in $descendants) { [void]$candidates.Add($descendant) }
            } catch {}
        }
        foreach ($candidate in $candidates) {
            try {
                if ($null -ne $ExcludeWindow -and
                    $candidate.Current.NativeWindowHandle -eq $ExcludeWindow.Current.NativeWindowHandle) {
                    continue
                }
                if ($null -ne $AlsoExcludeWindow -and
                    $candidate.Current.NativeWindowHandle -eq $AlsoExcludeWindow.Current.NativeWindowHandle) {
                    continue
                }
                $name = [string]$candidate.Current.Name
                if ($name -and $name.IndexOf($TitleFragment, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    return $candidate
                }
            } catch {}
        }
        Start-Sleep -Milliseconds 300
    } while ((Get-Date) -lt $Deadline)
    return $null
}

function Save-WindowScreenshot {
    param(
        [System.Windows.Automation.AutomationElement]$Window,
        [string]$Path
    )
    $bounds = $Window.Current.BoundingRectangle
    if ($bounds.IsEmpty -or $bounds.Width -lt 200 -or $bounds.Height -lt 120) {
        throw "The Windows property sheet has no usable visible bounds: $bounds"
    }
    $bitmapWidth = [int][Math]::Ceiling($bounds.Width)
    $bitmapHeight = [int][Math]::Ceiling($bounds.Height)
    $bitmap = New-Object System.Drawing.Bitmap($bitmapWidth, $bitmapHeight)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.CopyFromScreen(
            [int][Math]::Floor($bounds.X), [int][Math]::Floor($bounds.Y),
            0, 0, $bitmap.Size, [System.Drawing.CopyPixelOperation]::SourceCopy)
        $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
    $imageInfo = Get-Item -LiteralPath $Path
    if ($imageInfo.Length -lt 2048) {
        throw "Screenshot appears empty or incomplete (under 2 KB): $Path"
    }
    $pngHeader = New-Object byte[] 8
    $pngStream = [IO.File]::OpenRead($Path)
    try {
        $headerBytes = $pngStream.Read($pngHeader, 0, $pngHeader.Length)
    } finally {
        $pngStream.Dispose()
    }
    $pngSignature = [BitConverter]::ToString($pngHeader)
    if ($headerBytes -ne 8 -or $pngSignature -ne '89-50-4E-47-0D-0A-1A-0A') {
        throw "Screenshot is not a valid PNG file: $Path"
    }
    $script:captured.Add($Path)
}

function Close-PropertyDialog {
    param($Window)

    if ($null -eq $Window) {
        return $true
    }

    $hwnd = [IntPtr]::Zero
    try {
        $hwnd = [IntPtr]::new([long]$Window.Current.NativeWindowHandle)
    } catch {
        return $true
    }
    if ($hwnd -eq [IntPtr]::Zero) {
        return $true
    }

    # Ask modal OEM dialogs to cancel through their real button.
    try {
        $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Button)
        $buttons = $Window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
        $cancelButton = $null
        foreach ($button in $buttons) {
            try {
                $buttonName = [string]$button.Current.Name
                if ($buttonName -match '^(?i:Cancel|Close)$') {
                    $cancelButton = $button
                    break
                }
            } catch {
            }
        }
        if ($null -ne $cancelButton) {
            $cancelHwnd = [IntPtr]::new([long]$cancelButton.Current.NativeWindowHandle)
            if ($cancelHwnd -ne [IntPtr]::Zero) {
                [void][HOSACO.NativeClick]::PostMessage($cancelHwnd, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
            }
        }
    } catch {
    }

    # Require the actual HWND to be destroyed before proceeding.
    $deadline = (Get-Date).AddSeconds(2)
    while ([HOSACO.NativeClick]::IsWindow($hwnd) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }
    if (-not [HOSACO.NativeClick]::IsWindow($hwnd)) {
        return $true
    }

    # Try the UI Automation close pattern, then a final native WM_CLOSE.
    try {
        $windowPattern = $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
        $windowPattern.Close()
    } catch {
    }

    $deadline = (Get-Date).AddSeconds(2)
    while ([HOSACO.NativeClick]::IsWindow($hwnd) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }
    if (-not [HOSACO.NativeClick]::IsWindow($hwnd)) {
        return $true
    }

    [void][HOSACO.NativeClick]::PostMessage($hwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero)
    $deadline = (Get-Date).AddSeconds(2)
    while ([HOSACO.NativeClick]::IsWindow($hwnd) -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 100
    }

    return (-not [HOSACO.NativeClick]::IsWindow($hwnd))
}


function Find-DescendantByExactName {
    param($Window, [string]$Name)
    if ($null -eq $Window) { return $null }
    $elements = $Window.FindAll(
        [System.Windows.Automation.TreeScope]::Descendants,
        [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($element in $elements) {
        try {
            if ([string]::Equals([string]$element.Current.Name, $Name, [StringComparison]::OrdinalIgnoreCase) -and
                -not $element.Current.IsOffscreen) {
                return $element
            }
        } catch {}
    }
    return $null
}

function Test-NativePropertyPageReflow {
    param(
        $Window,
        [string]$PageName,
        [string]$AnchorName,
        [string]$ProbeName,
        [ValidateSet('MoveRight','GrowWidth')][string]$ExpectedChange
    )

    $anchor = Find-DescendantByExactName -Window $Window -Name $AnchorName
    $probe = Find-DescendantByExactName -Window $Window -Name $ProbeName
    if ($null -eq $anchor -or $null -eq $probe) {
        throw "[$PageName] Responsive-layout probe elements were not found: anchor='$AnchorName' probe='$ProbeName'."
    }

    $anchorHwnd = [IntPtr]::new([long]$anchor.Current.NativeWindowHandle)
    if ($anchorHwnd -eq [IntPtr]::Zero) {
        throw "[$PageName] Anchor '$AnchorName' did not expose a native HWND."
    }
    $pageHwnd = [HOSACO.NativeClick]::GetParent($anchorHwnd)
    if ($pageHwnd -eq [IntPtr]::Zero -or -not [HOSACO.NativeClick]::IsWindow($pageHwnd)) {
        throw "[$PageName] Could not resolve the native page dialog HWND from '$AnchorName'."
    }

    $beforeClient = [HOSACO.NativeClick+RECT]::new()
    $afterClient = [HOSACO.NativeClick+RECT]::new()
    $restoredClient = [HOSACO.NativeClick+RECT]::new()
    $windowRect = [HOSACO.NativeClick+RECT]::new()
    if (-not [HOSACO.NativeClick]::GetClientRect($pageHwnd, [ref]$beforeClient)) {
        throw "[$PageName] GetClientRect failed for the native page HWND."
    }

    $originalWidth = $beforeClient.Right - $beforeClient.Left
    $originalHeight = $beforeClient.Bottom - $beforeClient.Top
    if ($originalWidth -lt 300 -or $originalHeight -lt 220) {
        throw "[$PageName] Native page client size is unexpectedly small: $($originalWidth)x$($originalHeight)."
    }

    $probeBefore = $probe.Current.BoundingRectangle
    $requestedWidth = $originalWidth + 120
    $requestedHeight = $originalHeight + 60
    $resizeCall = [HOSACO.NativeClick]::SetWindowPos(
        $pageHwnd, [IntPtr]::Zero, 0, 0, $requestedWidth, $requestedHeight, 0x0016)
    Start-Sleep -Milliseconds 300
    $resizeRead = [HOSACO.NativeClick]::GetClientRect($pageHwnd, [ref]$afterClient)
    $probeAfterElement = Find-DescendantByExactName -Window $Window -Name $ProbeName
    if ($null -eq $probeAfterElement) {
        $probeAfter = [System.Windows.Rect]::Empty
    } else {
        $probeAfter = $probeAfterElement.Current.BoundingRectangle
    }
    $actualResize = $resizeCall -and $resizeRead -and
        (($afterClient.Right - $afterClient.Left) -eq $requestedWidth) -and
        (($afterClient.Bottom - $afterClient.Top) -eq $requestedHeight)

    $probeChange = if ($ExpectedChange -eq 'MoveRight') {
        $probeAfter.Left - $probeBefore.Left
    } else {
        $probeAfter.Width - $probeBefore.Width
    }
    $probeThreshold = if ($ExpectedChange -eq 'MoveRight') { 60.0 } else { 45.0 }
    $reflowed = $null -ne $probeAfterElement -and $probeChange -ge $probeThreshold

    $withinPage = $false
    if ($resizeRead -and [HOSACO.NativeClick]::GetWindowRect($pageHwnd, [ref]$windowRect) -and
        $null -ne $probeAfterElement) {
        $withinPage = $probeAfter.Left -ge ($windowRect.Left - 3) -and
            $probeAfter.Top -ge ($windowRect.Top - 3) -and
            $probeAfter.Right -le ($windowRect.Right + 3) -and
            $probeAfter.Bottom -le ($windowRect.Bottom + 3)
    }

    $restoreCall = [HOSACO.NativeClick]::SetWindowPos(
        $pageHwnd, [IntPtr]::Zero, 0, 0, $originalWidth, $originalHeight, 0x0016)
    Start-Sleep -Milliseconds 200
    $restoreRead = [HOSACO.NativeClick]::GetClientRect($pageHwnd, [ref]$restoredClient)
    $actualRestore = $restoreCall -and $restoreRead -and
        (($restoredClient.Right - $restoredClient.Left) -eq $originalWidth) -and
        (($restoredClient.Bottom - $restoredClient.Top) -eq $originalHeight)

    Add-Content -LiteralPath $reportPath -Value (
        "[$PageName] Native page resize: before=$($originalWidth)x$($originalHeight); requested=$($requestedWidth)x$($requestedHeight); " +
        "actual=$actualResize; probe='$ProbeName'; expected=$ExpectedChange; probe delta=$([Math]::Round($probeChange,1))px; " +
        "reflow=$reflowed; probe within page=$withinPage; exact restore=$actualRestore.")

    if (-not $actualResize -or -not $reflowed -or -not $withinPage -or -not $actualRestore) {
        throw "[$PageName] Responsive-layout regression: resize=$actualResize reflow=$reflowed probeWithinPage=$withinPage restore=$actualRestore delta=$([Math]::Round($probeChange,1))px."
    }
    Add-Content -LiteralPath $reportPath -Value "[$PageName] PASS: native page controls reflowed with the resized page and the original size was restored."
}

function Test-PropertySheet {
    param(
        [ValidateSet('Device','Document')][string]$Mode,
        [string[]]$ExpectedTabs
    )
    if ($Mode -eq 'Device') {
        # Open the same printer-level Properties UI route used by Windows' own
        # Printers & scanners / PrintUI surface. PrinterProperties() returned
        # FALSE on Server 2022 despite a valid queue handle and HWND owner, so
        # it is not used as a release-gate launcher.
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        if (-not (Test-Path -LiteralPath $driver.DataFile -PathType Leaf)) {
            throw "Installed Unidrv GPD is missing: $($driver.DataFile)"
        }
        $installedGpd = Get-Content -LiteralPath $driver.DataFile -Raw
        # Production V3 deliberately uses the known-good inbox TTY Unidrv root.
        # It does not expose the retired HOSACOControllerProfile PRINTER_PROPERTY
        # GPD feature; the HOSACO device/document pages are provided by HOSACOUI.dll.
        # Verify the actual production GPD contract instead: TTY root and the
        # HC-630 CUSTOMSIZE PaperSize geometry used by the native print pipeline.
        $customOptionCount = ([regex]::Matches(
            $installedGpd,
            '(?im)^\\s*\\*Option\\s*:\\s*CUSTOMSIZE\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}

        )).Count
        $installedGpdValid = $installedGpd -match '(?im)^\\s*\\*PrinterType\\s*:\\s*TTY\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}
 -and
            $installedGpd -match '(?im)^\\s*\\*Feature\\s*:\\s*PaperSize\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}
 -and
            $customOptionCount -eq 1 -and
            $installedGpd -match '(?im)^\\s*\\*CustPrintableSizeX\\s*:\\s*%d\\{PhysPaperWidth\\}\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}
 -and
            $installedGpd -match '(?im)^\\s*\\*CustPrintableSizeY\\s*:\\s*%d\\{PhysPaperLength\\}\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}
 -and
            $installedGpd -match '(?im)^\\s*\\*MaxSize\\s*:\\s*PAIR\\(29764,\\s*235276\\)\\s*
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}

        if (-not $installedGpdValid) {
            throw 'The installed production GPD does not match the HC-630 TTY/PaperSize/CUSTOMSIZE contract.'
        }
        Add-Content -LiteralPath $reportPath -Value ('[Device] Installed production GPD verified: TTY root; one HC-630 CUSTOMSIZE option; X/Y physical media dimensions; ' + $driver.DataFile)
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
        $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    }
    $script:openedProcesses.Add($proc)
    $window = $null
    $preferencesWindow = $null
    $queueWindow = $null
    $customSizeWindow = $null
    $modeMissing = New-Object System.Collections.Generic.List[string]
    try {
        $deadline = (Get-Date).AddSeconds(35)
        do {
            foreach ($candidateWindow in (Get-DesktopWindows)) {
                try {
                    $candidateName = [string]$candidateWindow.Current.Name
                    if ($candidateName -and (
                        $candidateName.IndexOf($QueueName, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                        $candidateName -match '(?i)printer properties|printing preferences')) {
                        $window = $candidateWindow
                        break
                    }
                } catch {}
            }
            if ($null -ne $window) { break }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $deadline)

        if ($null -eq $window) {
            if ($Mode -eq 'Device') {
                $childState = if ($proc.HasExited) { 'exited; exit code=' + $proc.ExitCode } else { 'still running after 35 seconds' }
                $script:failures.Add("The native Device property sheet did not appear; helper process $childState.")
                Add-Content -LiteralPath $reportPath -Value 'Device Properties launch: rundll32.exe printui.dll,PrintUIEntry /p /n "<queue>".'
                Add-Content -LiteralPath $reportPath -Value 'PrintUIEntry did not expose a window containing HOSACO Device within the UI automation timeout.'
                Add-Content -LiteralPath $reportPath -Value ('Installed GPD: ' + (Get-PrinterDriver -Name $DriverName).DataFile)
            } else {
                $script:failures.Add("The real $Mode property sheet did not appear.")
            }
            return
        }

        $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::TabItem)
        $tabs = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)
        $tabNames = @()
        foreach ($tab in $tabs) {
            try { $tabNames += [string]$tab.Current.Name } catch {}
        }
        $tabNames = @($tabNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Window: " + $window.Current.Name)
        Add-Content -LiteralPath $reportPath -Value ("[$Mode] Tabs: " + ($tabNames -join ' | '))

        foreach ($expected in $ExpectedTabs) {
            $tab = $null
            foreach ($candidate in $tabs) {
                try {
                    if ([string]::Equals([string]$candidate.Current.Name, $expected, [StringComparison]::OrdinalIgnoreCase)) {
                        $tab = $candidate
                        break
                    }
                } catch {}
            }
            if ($null -eq $tab) {
                $modeMissing.Add($expected)
                continue
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 700
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
            if ($Mode -eq 'Device') {
                Test-NativePropertyPageReflow -Window $window -PageName 'Device' -AnchorName 'Open Print Queue' -ProbeName 'WINDOWS PRINT QUEUE' -ExpectedChange GrowWidth
            } elseif ($Mode -eq 'Document') {
                switch ($expected) {
                    'HOSACO Paper/Quality' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Paper/Quality' -AnchorName 'Custom Size...' -ProbeName 'SCHEMATIC MEDIA PREVIEW' -ExpectedChange MoveRight
                    }
                    'HOSACO Layout' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Layout' -AnchorName 'Orientation' -ProbeName 'MEDIA BOUNDS' -ExpectedChange MoveRight
                    }
                    'HOSACO Advanced' {
                        Test-NativePropertyPageReflow -Window $window -PageName 'Advanced' -AnchorName 'Copies' -ProbeName 'ADVANCED SETTINGS' -ExpectedChange GrowWidth
                    }
                }
            }
        }

        if ($modeMissing.Count -gt 0) {
            # Preserve one screenshot of the real, unmodified Windows property sheet
            # even when none of the HOSACO pages was exposed.
            $baseImage = Join-Path $OutputDirectory ($Mode + '-Observed-Windows-Tabs.png')
            Save-WindowScreenshot -Window $window -Path $baseImage
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Missing required tabs: " + ($modeMissing -join ' | '))
            $script:failures.Add("Missing $Mode tabs: " + ($modeMissing -join ' | '))
        }
        if ($Mode -eq 'Device' -and $modeMissing.Count -eq 0) {
            # Exercise the actual button on the HOSACO Device page. The previous
            # release gate opened Preferences separately and did not test this route.
            $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Button)
            $buttons = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
            $preferencesButton = $null
            foreach ($button in $buttons) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Printing Preferences') {
                        $preferencesButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesButton) {
                throw 'The HOSACO Device page does not expose an accessible Printing Preferences button.'
            }
            # Queue BM_CLICK rather than invoking the synchronous provider inline:
            # DocumentProperties(DM_PROMPT) is modal and may block until its dialog closes.
            $buttonHandle = [IntPtr]::new([long]$preferencesButton.Current.NativeWindowHandle)
            if ($buttonHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($buttonHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Device page Preferences button (Win32 $win32)."
            }

            $expectedPreferences = @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')
            $preferencesWindow = Find-WindowWithTabs -ExpectedTabs $expectedPreferences -Deadline (Get-Date).AddSeconds(35) -ExcludeWindow $window
            if ($null -eq $preferencesWindow) {
                throw 'Clicking Printing Preferences on HOSACO Device did not open a Windows dialog containing all three HOSACO document pages.'
            }
            $preferencesTabs = @(Get-WindowTabNames -Window $preferencesWindow)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened Preferences window: ' + $preferencesWindow.Current.Name)
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Verified Preferences tabs: ' + ($preferencesTabs -join ' | '))
            $paperTab = $null
            $tabCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::TabItem)
            foreach ($candidateTab in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $tabCondition)) {
                try {
                    if ([string]::Equals([string]$candidateTab.Current.Name, 'HOSACO Paper/Quality', [StringComparison]::OrdinalIgnoreCase)) {
                        $paperTab = $candidateTab
                        break
                    }
                } catch {}
            }
            if ($null -eq $paperTab) { throw 'Paper/Quality tab was not accessible after using the Device page button.' }
            $paperTab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            Start-Sleep -Milliseconds 600
            $paperPageImage = Join-Path $OutputDirectory 'Device-Paper-Quality-Before-Custom.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $paperPageImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Paper/Quality screenshot: ' + $paperPageImage)
            $customButton = $null
            $paperButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            foreach ($candidateButton in $paperButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -match '(?i)^Custom Size') {
                        $customButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customButton) {
                throw 'The HOSACO Paper/Quality page does not expose its Custom Size dialog button.'
            }
            $customHandle = [IntPtr]::new([long]$customButton.Current.NativeWindowHandle)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Button name=' + $customButton.Current.Name +
                '; AutomationId=' + $customButton.Current.AutomationId +
                '; HWND=' + $customButton.Current.NativeWindowHandle +
                '; PID=' + $customButton.Current.ProcessId)
            if ($customHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not open Custom Media Size dialog (Win32 $win32)."
            }
            $customSizeWindow = Find-WindowWithTitle -TitleFragment 'Custom Media Size' -Deadline (Get-Date).AddSeconds(15) -ExcludeWindow $preferencesWindow
            if ($null -eq $customSizeWindow) {
                $windowCondition = [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Window)
                $nestedNames = @()
                try {
                    foreach ($nested in $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $windowCondition)) {
                        try { $nestedNames += ('Title=' + $nested.Current.Name + '; HWND=' + $nested.Current.NativeWindowHandle) } catch {}
                    }
                } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Descendant windows: ' + ($nestedNames -join ' | '))
                $desktopScreenshot = Join-Path $OutputDirectory 'Device-Custom-Media-Dialog-NotFound.png'
                try { Save-WindowScreenshot -Window $preferencesWindow -Path $desktopScreenshot } catch {}
                Add-Content -LiteralPath $reportPath -Value ('[Custom media] Post-click parent screenshot: ' + $desktopScreenshot)
                $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTrace) {
                    $traceLines = @(Get-Content -LiteralPath $oemTrace -Tail 20)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media] OEM UI trace: ' + ($traceLines -join ' | '))
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media] OEM UI trace file was not created.'
                }
                throw 'Custom Media Size did not open or could not be discovered in the PrintUI window hierarchy.'
            }
            $customControls = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            $customNames = @()
            foreach ($control in $customControls) {
                try { if ($control.Current.Name) { $customNames += [string]$control.Current.Name } } catch {}
            }
            $hasPresetUi = ($customNames -contains 'Saved paper presets') -and
                           ($customNames -contains 'Preset name') -and
                           ($customNames -contains 'Media Width (X — across media)') -and
                           ($customNames -contains 'Feed Length (Y — feed direction)')
            $customButtons = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $customButtonNames = @()
            foreach ($control in $customButtons) {
                try { $customButtonNames += [string]$control.Current.Name } catch {}
            }
            $hasSaveDelete = ($customButtonNames -contains 'Save preset') -and ($customButtonNames -contains 'Delete')
            # Win32 static labels can appear more than once in the raw UIA
            # descendant tree (for example as a text node and its provider
            # wrapper). Select the actual ControlType.Text element with a
            # usable screen rectangle; do not let the last duplicate overwrite it.
            $textCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Text)
            $customTextElements = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $textCondition)
            $widthLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Media Width (X — across media)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $feedLabelCandidates = @($customTextElements | Where-Object {
                try {
                    $_.Current.Name -eq 'Feed Length (Y — feed direction)' -and
                    $_.Current.BoundingRectangle.Width -gt 0 -and $_.Current.BoundingRectangle.Height -gt 0
                } catch { $false }
            })
            $widthLabelElement = $widthLabelCandidates | Select-Object -First 1
            $feedLabelElement = $feedLabelCandidates | Select-Object -First 1
            $widthLabelRect = if ($null -ne $widthLabelElement) { $widthLabelElement.Current.BoundingRectangle } else { $null }
            $feedLabelRect = if ($null -ne $feedLabelElement) { $feedLabelElement.Current.BoundingRectangle } else { $null }
            $labelsShareRow = $null -ne $widthLabelRect -and $null -ne $feedLabelRect -and
                [Math]::Abs($widthLabelRect.Top - $feedLabelRect.Top) -le 12
            $xColumnCenter = if ($null -ne $widthLabelRect) { $widthLabelRect.Left + ($widthLabelRect.Width / 2) } else { 0 }
            $yColumnCenter = if ($null -ne $feedLabelRect) { $feedLabelRect.Left + ($feedLabelRect.Width / 2) } else { 0 }
            $editCondition = [System.Windows.Automation.PropertyCondition]::new(
                [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                [System.Windows.Automation.ControlType]::Edit)
            $customEdits = $customSizeWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCondition)
            $widthEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $widthLabelRect -and $bounds.Top -ge ($widthLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($widthLabelRect.Bottom + 55)
            })
            $feedEditCandidates = @($customEdits | Where-Object {
                $bounds = $_.Current.BoundingRectangle
                $null -ne $feedLabelRect -and $bounds.Top -ge ($feedLabelRect.Bottom - 2) -and
                    $bounds.Top -le ($feedLabelRect.Bottom + 55)
            })
            $widthEditElement = $widthEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $xColumnCenter)
            } | Select-Object -First 1
            $feedEditElement = $feedEditCandidates | Sort-Object {
                $bounds = $_.Current.BoundingRectangle
                [Math]::Abs(($bounds.Left + ($bounds.Width / 2)) - $yColumnCenter)
            } | Select-Object -First 1
            $widthEditPaired = $null -ne $widthEditElement -and
                [Math]::Abs(($widthEditElement.Current.BoundingRectangle.Left + ($widthEditElement.Current.BoundingRectangle.Width / 2)) - $xColumnCenter) -le 64
            $feedEditPaired = $null -ne $feedEditElement -and
                [Math]::Abs(($feedEditElement.Current.BoundingRectangle.Left + ($feedEditElement.Current.BoundingRectangle.Width / 2)) - $yColumnCenter) -le 64
            $axisColumnsValid = $labelsShareRow -and $xColumnCenter -lt $yColumnCenter -and
                $widthEditPaired -and $feedEditPaired
            $customWindowPattern = $customSizeWindow.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $uiaCanResize = [bool]$customWindowPattern.Current.CanResize
            $customHwnd = [IntPtr]::new([long]$customSizeWindow.Current.NativeWindowHandle)
            $customNativeStyle = [HOSACO.NativeClick]::GetWindowLongPtrW($customHwnd, -16).ToInt64()
            $hasThickFrame = ($customNativeStyle -band 0x00040000) -ne 0
            $beforeRect = [HOSACO.NativeClick+RECT]::new()
            $afterRect = [HOSACO.NativeClick+RECT]::new()
            $restoredRect = [HOSACO.NativeClick+RECT]::new()
            $rectRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$beforeRect)
            $originalWidth = $beforeRect.Right - $beforeRect.Left
            $originalHeight = $beforeRect.Bottom - $beforeRect.Top
            # The hosted Windows desktop is almost the same width as this
            # native dialog. Shrink the window by a known amount instead of
            # growing it beyond the monitor edge (which Windows clamps).
            $requestedWidth = [Math]::Max(640, $originalWidth - 96)
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine after a controlled shrink.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight) -and
                    ($requestedWidth -lt $originalWidth)
                $resizedImage = Join-Path $OutputDirectory 'Custom-Media-Size-Resized.png'
                Save-WindowScreenshot -Window $customSizeWindow -Path $resizedImage
                $restoreCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $originalWidth, $originalHeight, 0x0014)
                Start-Sleep -Milliseconds 250
                $restoreRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$restoredRect)
                $actualRestore = $restoreCall -and $restoreRead -and
                    (($restoredRect.Right - $restoredRect.Left) -eq $originalWidth) -and
                    (($restoredRect.Bottom - $restoredRect.Top) -eq $originalHeight)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] UIA CanResize (informational)=' + $uiaCanResize +
                '; HWND style=0x' + $customNativeStyle.ToString('X') + '; WS_THICKFRAME=' + $hasThickFrame +
                '; Win32 resize=' + $actualResize + '; restore=' + $actualRestore +
                '; original=' + $originalWidth + 'x' + $originalHeight +
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top) +
                '; X label UIA text candidates=' + $widthLabelCandidates.Count +
                '; Y label UIA text candidates=' + $feedLabelCandidates.Count)
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisColumnsValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete X-left/Y-right-and-fields-paired=$axisColumnsValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: native dialog resizes/restores; saved presets, X width and Y feed length fields are paired in distinct columns.'

            # Verify that a custom size moves beyond the modal editor into the
            # parent property page, and that Windows actually sends PSN_APPLY.
            $testWidthMm = $MediaWidthMm
            $testFeedLengthMm = $FeedLengthMm
            $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
            # OEMUI-runtime.log is written as UTF-16LE wchar_t data without a
            # BOM. Decode explicitly as Unicode so PowerShell does not read
            # alternating NUL bytes and silently miss the PSM_CHANGED/PSN_APPLY
            # records that are actually present in the file.
            $traceLineCountBeforeApply = 0
            if (Test-Path -LiteralPath $oemTracePath) {
                $traceBeforeText = [System.IO.File]::ReadAllText(
                    $oemTracePath, [System.Text.Encoding]::Unicode)
                $traceLineCountBeforeApply = @(
                    $traceBeforeText -split "\r?\n" | Where-Object { $_.Length -gt 0 }
                ).Count
            }
            $widthValue = $widthEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $feedValue = $feedEditElement.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
            $widthValue.SetValue([string]$testWidthMm)
            $feedValue.SetValue([string]$testFeedLengthMm)
            $customApplyButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply') {
                        $customApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customApplyButton) { throw 'Custom Media Size does not expose its Apply button.' }
            $customApplyHandle = [IntPtr]::new([long]$customApplyButton.Current.NativeWindowHandle)
            if ($customApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the custom media dialog.'
            }
            Start-Sleep -Milliseconds 300
            $customOkButton = $null
            foreach ($candidateButton in $customButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'OK') {
                        $customOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $customOkButton) { throw 'Custom Media Size does not expose its OK button.' }
            $customOkHandle = [IntPtr]::new([long]$customOkButton.Current.NativeWindowHandle)
            if ($customOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($customOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not close the custom media dialog after Apply.'
            }
            $customDeadline = (Get-Date).AddSeconds(3)
            while ([HOSACO.NativeClick]::IsWindow($customHwnd) -and (Get-Date) -lt $customDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($customHwnd)) {
                throw 'Custom Media Size HWND remained open after OK.'
            }
            $customSizeWindow = $null

            # DialogBoxParam returns to HOSACOPageProc only after the modal
            # closes. That handler refreshes the parent media summary from the
            # pending X/Y fields, so inspect it after OK, not while the parent
            # property page is disabled behind the modal window.
            Start-Sleep -Milliseconds 250
            $parentMediaSummaryFound = $false
            $parentControlsAfterCustom = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.Condition]::TrueCondition)
            foreach ($parentControl in $parentControlsAfterCustom) {
                try {
                    if ([string]$parentControl.Current.Name -eq ($testWidthMm.ToString() + ' × ' + $testFeedLengthMm.ToString() + ' mm')) {
                        $parentMediaSummaryFound = $true
                        break
                    }
                } catch {}
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary names after modal close: ' +
                (($parentControlsAfterCustom | ForEach-Object {
                    try { [string]$_.Current.Name } catch { '' }
                } | Where-Object { $_ -match ($testWidthMm.ToString() + '|' + $testFeedLengthMm.ToString() + '|media|Media|mm') } | Select-Object -Unique) -join ' | '))
            if (-not $parentMediaSummaryFound) {
                throw ('After closing Custom Media Size, the parent Paper/Quality page did not expose the pending ' + $testWidthMm + ' × ' + $testFeedLengthMm + ' mm summary.')
            }

            $sheetButtons = $preferencesWindow.FindAll([System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $sheetApplyButton = $null
            foreach ($candidateButton in $sheetButtons) {
                try {
                    if ([string]$candidateButton.Current.Name -eq 'Apply' -and $candidateButton.Current.IsEnabled) {
                        $sheetApplyButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $sheetApplyButton) {
                $oemTracePath = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
                if (Test-Path -LiteralPath $oemTracePath) {
                    $traceText = [System.IO.File]::ReadAllText(
                        $oemTracePath, [System.Text.Encoding]::Unicode)
                    $traceLines = @($traceText -split "\r?\n" | Where-Object { $_.Length -gt 0 } |
                        Select-Object -Last 80)
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace: ' + ($traceLines -join ' | '))
                    $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
                    Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
                } else {
                    Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] OEM UI runtime trace file was not created.'
                }
                throw 'The main Windows printer-properties sheet did not enable Apply after Custom Media Size was changed.'
            }
            $sheetApplyHandle = [IntPtr]::new([long]$sheetApplyButton.Current.NativeWindowHandle)
            if ($sheetApplyHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($sheetApplyHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not click Apply in the main Windows printer-properties sheet.'
            }
            Start-Sleep -Milliseconds 700
            if (-not (Test-Path -LiteralPath $oemTracePath)) {
                throw 'OEM UI runtime trace was not created while applying custom media.'
            }
            $traceTextAfterApply = [System.IO.File]::ReadAllText(
                $oemTracePath, [System.Text.Encoding]::Unicode)
            $traceLinesAfterApply = @(
                $traceTextAfterApply -split "\r?\n" | Where-Object { $_.Length -gt 0 }
            )
            $traceAfterApply = @($traceLinesAfterApply | Select-Object -Skip $traceLineCountBeforeApply)
            $dirtyTraceSeen = @($traceAfterApply | Where-Object { $_ -match 'Property page marked changed \(PSM_CHANGED\)' }).Count -gt 0
            $applyTraceSeen = @($traceAfterApply | Where-Object {
                $_ -match ('PSN_APPLY committed HOSACO paper media: X=' + $testWidthMm + ' mm, Y=' + $testFeedLengthMm + ' mm')
            }).Count -gt 0

            # Always retain the OEM trace, including when the main Apply button
            # looked enabled but the property-page notification never arrived.
            $traceCopy = Join-Path $OutputDirectory 'OEMUI-runtime.log'
            Copy-Item -LiteralPath $oemTracePath -Destination $traceCopy -Force
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] OEM UI trace copied: ' + $traceCopy)
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] recent OEM events: ' +
                (($traceAfterApply | Select-Object -Last 36) -join ' | '))
            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] parent summary updated=' + $parentMediaSummaryFound +
                '; PSM_CHANGED=' + $dirtyTraceSeen + '; PSN_APPLY with ' + $testWidthMm + 'x' + $testFeedLengthMm + '=' + $applyTraceSeen)
            if (-not $dirtyTraceSeen -or -not $applyTraceSeen) {
                throw 'The selected X/Y dimensions did not reach the native property page PSN_APPLY handler; inspect the attached OEMUI-runtime.log.'
            }

            # PSN_APPLY updates the DEVMODE buffer, but Windows persists the
            # user preference only when the Printing Preferences sheet is accepted.
            # Capture the applied sheet and close it with OK before querying the spooler.
            $preferencesAppliedImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $preferencesAppliedImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Printing Preferences screenshot captured before OK: ' + $preferencesAppliedImage)

            $preferencesButtons = $preferencesWindow.FindAll(
                [System.Windows.Automation.TreeScope]::Descendants,
                [System.Windows.Automation.PropertyCondition]::new(
                    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
                    [System.Windows.Automation.ControlType]::Button))
            $preferencesOkButton = $null
            foreach ($candidateButton in $preferencesButtons) {
                try {
                    if ([string]::Equals([string]$candidateButton.Current.Name, 'OK', [StringComparison]::OrdinalIgnoreCase) -and
                        $candidateButton.Current.IsEnabled) {
                        $preferencesOkButton = $candidateButton
                        break
                    }
                } catch {}
            }
            if ($null -eq $preferencesOkButton) {
                throw 'Printing Preferences did not expose an enabled OK button after applying custom media.'
            }
            $preferencesWindowHandle = [IntPtr]::new([long]$preferencesWindow.Current.NativeWindowHandle)
            $preferencesOkHandle = [IntPtr]::new([long]$preferencesOkButton.Current.NativeWindowHandle)
            if ($preferencesOkHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($preferencesOkHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                throw 'Could not accept the Printing Preferences sheet with OK after applying custom media.'
            }
            $preferencesCloseDeadline = (Get-Date).AddSeconds(10)
            while ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle) -and
                (Get-Date) -lt $preferencesCloseDeadline) {
                Start-Sleep -Milliseconds 100
            }
            if ([HOSACO.NativeClick]::IsWindow($preferencesWindowHandle)) {
                throw 'Printing Preferences did not close after OK; persisted DEVMODE readback is unsafe to attempt.'
            }
            $preferencesWindow = $null
            Start-Sleep -Milliseconds 900
            Add-Content -LiteralPath $reportPath -Value '[Custom media Apply] Printing Preferences accepted with OK; spooler readback begins after the property sheet closed.'

            # Read back the dimensions from the Windows spooler AFTER PSN_APPLY
            # and after the Printing Preferences sheet has committed and closed.
            # Check current-user (level 9), queue (level 2), and machine (level 8)
            # DEVMODEs. HOSACO's OEM private structure is embedded somewhere within
            # dmDriverExtra; locate the unique 48-byte OEM block by its signature.
            function Read-HosacoDevMode {
                param([byte[]]$Bytes, [string]$Source)
                if ($null -eq $Bytes -or $Bytes.Length -lt 72) { return $null }
                $publicSize = [BitConverter]::ToUInt16($Bytes, 68)
                $privateSize = [BitConverter]::ToUInt16($Bytes, 70)
                if ($publicSize -lt 72 -or ($publicSize + $privateSize) -gt $Bytes.Length) {
                    throw ($Source + ' returned truncated public/private DEVMODE data.')
                }
                $fields = [BitConverter]::ToUInt32($Bytes, 72)
                $paperSize = [BitConverter]::ToInt16($Bytes, 78)
                $paperLength = [BitConverter]::ToInt16($Bytes, 80)
                $paperWidth = [BitConverter]::ToInt16($Bytes, 82)
                if ($privateSize -lt 48) {
                    throw ($Source + ' has only ' + $privateSize + ' private DEVMODE bytes; HOSACO requires at least 48.')
                }
                $privateStart = [int]$publicSize
                $privateEnd = [int]$publicSize + [int]$privateSize
                $privateBlockOffsets = New-Object System.Collections.Generic.List[int]
                for ($offset = $privateStart; $offset -le ($privateEnd - 48); $offset += 4) {
                    $candidateHeaderSize = [BitConverter]::ToUInt32($Bytes, $offset)
                    $candidateSignature = [BitConverter]::ToUInt32($Bytes, $offset + 4)
                    $candidateVersion = [BitConverter]::ToUInt32($Bytes, $offset + 8)
                    if ($candidateHeaderSize -eq 48 -and
                        $candidateSignature -eq 0x41434F48 -and
                        $candidateVersion -eq 1) {
                        $privateBlockOffsets.Add($offset)
                    }
                }
                if ($privateBlockOffsets.Count -ne 1) {
                    throw ($Source + ' contains ' + $privateBlockOffsets.Count +
                        ' matching HOSACO private blocks in dmDriverExtra; expected exactly one.')
                }
                $privateOffset = $privateBlockOffsets[0]
                $headerSize = [BitConverter]::ToUInt32($Bytes, $privateOffset)
                $signature = [BitConverter]::ToUInt32($Bytes, $privateOffset + 4)
                $version = [BitConverter]::ToUInt32($Bytes, $privateOffset + 8)
                $privateWidth = [BitConverter]::ToUInt32($Bytes, $privateOffset + 12)
                $privateLength = [BitConverter]::ToUInt32($Bytes, $privateOffset + 16)
                [pscustomobject]@{
                    Source = $Source
                    PublicSize = $publicSize
                    PrivateSize = $privateSize
                    HOSACOPrivateOffset = $privateOffset
                    Fields = $fields
                    PaperSize = $paperSize
                    PaperWidthTenthMm = $paperWidth
                    PaperLengthTenthMm = $paperLength
                    HOSACOHeaderSize = $headerSize
                    HOSACOSignature = ('0x{0:X8}' -f $signature)
                    HOSACOVersion = $version
                    HOSACOWidthMm = $privateWidth
                    HOSACOLengthMm = $privateLength
                    ExactPrivateMatch = ($signature -eq 0x41434F48 -and $version -eq 1 -and
                        $headerSize -eq 48 -and $privateWidth -eq $testWidthMm -and
                        $privateLength -eq $testFeedLengthMm)
                    PublicWidthMatch = (($fields -band 0x00000008) -ne 0 -and
                        $paperSize -eq 256 -and $paperWidth -eq ($testWidthMm * 10))
                    PublicLengthMatch = if ($testFeedLengthMm -le 3276) {
                        (($fields -band 0x00000004) -ne 0 -and $paperLength -eq ($testFeedLengthMm * 10))
                    } else {
                        (($fields -band 0x00000004) -eq 0)
                    }
                }
            }

            $devModeReadbacks = New-Object System.Collections.Generic.List[object]
            foreach ($level in @(9, 2, 8)) {
                try {
                    $modeBytes = [HOSACO.PrinterDevModeReadback]::GetPrinterDevMode($QueueName, [uint32]$level)
                    if ($null -ne $modeBytes -and $modeBytes.Length -gt 0) {
                        $sourceName = switch ($level) {
                            9 { 'GetPrinter PRINTER_INFO_9 (current user)' }
                            2 { 'GetPrinter PRINTER_INFO_2 (queue DEVMODE)' }
                            8 { 'GetPrinter PRINTER_INFO_8 (machine default)' }
                        }
                        $devModeReadbacks.Add((Read-HosacoDevMode -Bytes $modeBytes -Source $sourceName))
                    } else {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ': no DEVMODE pointer returned.')
                    }
                } catch {
                    Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PRINTER_INFO_' + $level + ' unavailable: ' + $_.Exception.Message)
                }
            }
            try {
                $defaultBytes = [HOSACO.PrinterDevModeReadback]::GetDocumentPropertiesDefaultDevMode($QueueName)
                if ($null -ne $defaultBytes -and $defaultBytes.Length -gt 0) {
                    try {
                        $defaultMode = Read-HosacoDevMode -Bytes $defaultBytes -Source 'DocumentPropertiesW(DM_OUT_BUFFER defaults only)'
                        $devModeReadbacks.Add($defaultMode)
                    } catch {
                        Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline was not a valid HOSACO DEVMODE: ' + $_.Exception.Message)
                    }
                }
            } catch {
                Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] DocumentProperties default baseline unavailable: ' + $_.Exception.Message)
            }
            if ($devModeReadbacks.Count -eq 0) {
                throw 'Windows returned no readable default DEVMODE after Apply; dimensions cannot be independently verified.'
            }

            $devModeReadbacks | ForEach-Object {
                Add-Content -LiteralPath $reportPath -Value (
                    '[Custom media readback] ' + $_.Source +
                    ': dmSize=' + $_.PublicSize + '; dmDriverExtra=' + $_.PrivateSize +
                    '; HOSACO private offset=' + $_.HOSACOPrivateOffset +
                    '; private=' + $_.HOSACOWidthMm + 'x' + $_.HOSACOLengthMm +
                    ' mm; publicFlags=0x' + $_.Fields.ToString('X8') +
                    '; public=' + $_.PaperWidthTenthMm + 'x' + $_.PaperLengthTenthMm +
                    ' tenths-mm; signature=' + $_.HOSACOSignature +
                    '; version=' + $_.HOSACOVersion +
                    '; privateMatch=' + $_.ExactPrivateMatch +
                    '; publicWidthMatch=' + $_.PublicWidthMatch +
                    '; publicLengthMatch=' + $_.PublicLengthMatch)
            }
            $userMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_9*' } | Select-Object -First 1
            $queueMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_2*' } | Select-Object -First 1
            $machineMode = $devModeReadbacks | Where-Object { $_.Source -like 'GetPrinter PRINTER_INFO_8*' } | Select-Object -First 1
            # Machine-wide defaults are diagnostic only. They cannot prove that
            # the current user's Printing Preferences or the queue DEVMODE saved PSN_APPLY.
            $effectiveMode = if ($null -ne $userMode) { $userMode }
                elseif ($null -ne $queueMode) { $queueMode }
                else { $null }
            if ($null -eq $effectiveMode) {
                throw 'Windows returned no current-user PRINTER_INFO_9 or queue PRINTER_INFO_2 DEVMODE. Machine-wide defaults are not accepted as proof that PSN_APPLY persisted the custom media.'
            }
            if (-not $effectiveMode.ExactPrivateMatch -or
                -not $effectiveMode.PublicWidthMatch -or
                -not $effectiveMode.PublicLengthMatch) {
                throw ('Windows DEVMODE readback does not match the applied media ' +
                    $testWidthMm + 'x' + $testFeedLengthMm + ' mm. Effective source=' +
                    $effectiveMode.Source + '; private=' + $effectiveMode.HOSACOWidthMm + 'x' +
                    $effectiveMode.HOSACOLengthMm + '; public flags=0x' + $effectiveMode.Fields.ToString('X8') +
                    '; public width/length=' + $effectiveMode.PaperWidthTenthMm + '/' + $effectiveMode.PaperLengthTenthMm)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Custom media readback] PASS: Windows persisted and returned the exact HOSACO private X/Y dimensions ' +
                $testWidthMm + 'x' + $testFeedLengthMm + ' mm from ' + $effectiveMode.Source +
                '; public DEVMODE safely ' + $(if ($testFeedLengthMm -gt 3276) { 'omits over-range Y' } else { 'contains both X and Y' }) + '.')

            Add-Content -LiteralPath $reportPath -Value ('[Custom media Apply] PASS: ' + $testWidthMm + ' x ' + $testFeedLengthMm + ' mm reached PSN_APPLY and was read back from the Windows spooler DEVMODE.')

            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            if ($null -ne $preferencesWindow) {
                $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
                Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
                $script:preferencesOpenedFromDevice = $true
                Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
                if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                    throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
                }
                $preferencesWindow = $null
                Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'
            } else {
                Add-Content -LiteralPath $reportPath -Value '[Device button] Printing Preferences accepted with OK; HWND destroyed before Open Print Queue test.'
            }

            $queueButton = $null
            foreach ($button in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)) {
                try {
                    if ([string]$button.Current.Name -match '(?i)^Open Print Queue') {
                        $queueButton = $button
                        break
                    }
                } catch {}
            }
            if ($null -eq $queueButton) {
                throw 'The HOSACO Device page does not expose an accessible Open Print Queue button.'
            }
            $queueHandle = [IntPtr]::new([long]$queueButton.Current.NativeWindowHandle)
            if ($queueHandle -eq [IntPtr]::Zero -or
                -not [HOSACO.NativeClick]::PostMessage($queueHandle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)) {
                $win32 = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
                throw "Could not post BM_CLICK to the Open Print Queue button (Win32 $win32)."
            }
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window -AlsoExcludeWindow $preferencesWindow
            if ($null -eq $queueWindow) {
                $visibleTitles = @()
                foreach ($candidate in (Get-DesktopWindows)) {
                    try { $visibleTitles += ('"' + $candidate.Current.Name + '" HWND=' + $candidate.Current.NativeWindowHandle) } catch {}
                }
                Add-Content -LiteralPath $reportPath -Value ('[Device button] Windows after /o: ' + ($visibleTitles -join ' | '))
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window; Device Properties and Printing Preferences windows were excluded from matching.'
            }
            if ([string]$queueWindow.Current.Name -match '(?i)Printing Preferences|Custom Media Size|Printer Properties') {
                throw ('Open Print Queue matched a property dialog instead of the queue: ' + $queueWindow.Current.Name)
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened separate print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            if (-not (Close-PropertyDialog -Window $queueWindow)) {
                throw 'The Windows Print Queue window did not close after WM_CLOSE.'
            }
            $queueWindow = $null
        }
    } catch {
        $script:failures.Add("[$Mode] " + $_.Exception.Message)
    } finally {
        if ($null -ne $customSizeWindow) { Close-PropertyDialog -Window $customSizeWindow }
        if ($null -ne $preferencesWindow) { Close-PropertyDialog -Window $preferencesWindow }
        if ($null -ne $queueWindow) { Close-PropertyDialog -Window $queueWindow }
        Close-PropertyDialog -Window $window
        if ($proc -and -not $proc.HasExited) {
            try { $proc.CloseMainWindow() | Out-Null } catch {}
        }
    }
}

try {
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    Add-Type -AssemblyName System.Drawing
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -Namespace HOSACO -Name NativeClick -MemberDefinition @'
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool PostMessage(System.IntPtr hWnd, uint message, System.IntPtr wParam, System.IntPtr lParam);
        [System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint="GetWindowLongPtrW", SetLastError=true)]
        public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr hWnd, int index);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool IsWindow(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern System.IntPtr GetParent(System.IntPtr hWnd);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetClientRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        public struct RECT {
            public int Left;
            public int Top;
            public int Right;
            public int Bottom;
        }
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool GetWindowRect(System.IntPtr hWnd, out RECT rect);
        [System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)]
        public static extern bool SetWindowPos(System.IntPtr hWnd, System.IntPtr hWndInsertAfter,
            int x, int y, int cx, int cy, uint flags);
'@

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens native PrinterProperties API device Properties and PrintUIEntry Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    if (-not $script:preferencesOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Printing Preferences button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Printing Preferences button opened and exposed the native document property pages.'
    if (-not $script:printQueueOpenedFromDevice) {
        foreach ($failure in $script:failures) {
            Add-Content -LiteralPath $reportPath -Value ('DEVICE INTERACTION FAILURE: ' + $failure)
        }
        throw ('The Device page Open Print Queue button was not exercised successfully. Details: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'PASS: HOSACO Device Open Print Queue button displayed the separate Windows queue window.'
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    $pluginLog = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
    if (Test-Path -LiteralPath $pluginLog) {
        Add-Content -LiteralPath $reportPath -Value '--- OEM UI plug-in call trace ---'
        Get-Content -LiteralPath $pluginLog | Add-Content -LiteralPath $reportPath
        Copy-Item -LiteralPath $pluginLog -Destination (Join-Path $OutputDirectory 'OEMUI-runtime.log') -Force
    } else {
        Add-Content -LiteralPath $reportPath -Value 'OEM UI plug-in call trace: NO LOG FILE — the OEM UI DLL methods were not observed writing a trace.'
    }

    if ($script:failures.Count -gt 0) {
        foreach ($failure in $script:failures) { Add-Content -LiteralPath $reportPath -Value ('FAILURE: ' + $failure) }
        throw ('Required Windows property pages are missing: ' + ($script:failures -join '; '))
    }
    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -lt 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\' + $DriverName
        $diagnostic.Add('Driver registry path: ' + $regPath)
        $diagnostic.Add((Get-ItemProperty -LiteralPath $regPath -ErrorAction Stop | Format-List * | Out-String))
    } catch { $diagnostic.Add('Driver registry query failed: ' + $_.Exception.Message) }
    try {
        Get-WinEvent -LogName 'Microsoft-Windows-PrintService/Admin' -MaxEvents 30 -ErrorAction Stop |
            ForEach-Object { $diagnostic.Add(('{0:o} ID={1} {2}' -f $_.TimeCreated, $_.Id, $_.Message)) }
    } catch { $diagnostic.Add('PrintService event log unavailable: ' + $_.Exception.Message) }
    $diagnostic | Set-Content -LiteralPath (Join-Path $OutputDirectory 'printer-properties-runtime-failure.txt') -Encoding UTF8
    Add-Content -LiteralPath $reportPath -Value ('RESULT: FAIL — ' + $_.Exception.Message)
    throw
} finally {
    foreach ($proc in $script:openedProcesses) {
        try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
        try { $proc.Dispose() } catch {}
    }
}
