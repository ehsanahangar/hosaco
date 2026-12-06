param(
    [Parameter(Mandatory=$true)][string]$QueueName,
    [Parameter(Mandatory=$true)][string]$OutputDirectory,
    [string]$DriverName = 'HOSACO HC-630 Independent V1.2'
)

$ErrorActionPreference = 'Stop'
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

    if ($null -eq $Window) { return $true }
    $handle = [IntPtr]::Zero
    try { $handle = [IntPtr]::new([long]$Window.Current.NativeWindowHandle) } catch {}
    if ($handle -eq [IntPtr]::Zero) { return $true }

    $waitForDestroy = {
        param([IntPtr]$Hwnd, [int]$TimeoutMs)
        $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
        do {
            if (-not [HOSACO.NativeClick]::IsWindow($Hwnd)) { return $true }
            Start-Sleep -Milliseconds 100
        } while ((Get-Date) -lt $deadline)
        return (-not [HOSACO.NativeClick]::IsWindow($Hwnd))
    }

    # Dismiss modal OEM dialogs with their explicit Cancel button first.
    # WindowPattern.Close may return without closing DialogBoxParam windows.
    try {
        $buttonCondition = [System.Windows.Automation.PropertyCondition]::new(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::Button)
        $buttons = $Window.FindAll([System.Windows.Automation.TreeScope]::Descendants, $buttonCondition)
        $closeButton = $null
        foreach ($button in $buttons) {
            try {
                if ([string]$button.Current.Name -match '^(?i:Cancel|Close)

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
        if (-not $installedGpd.Contains('*Feature: HOSACOControllerProfile') -or
            -not $installedGpd.Contains('*FeatureType: PRINTER_PROPERTY')) {
            throw 'The installed GPD does not contain the signed printer-sticky HOSACO controller feature.'
        }
        Add-Content -LiteralPath $reportPath -Value ('[Device] Installed GPD verified: ' + $driver.DataFile)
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
            $widthLabelElement = $null
            $feedLabelElement = $null
            foreach ($control in $customControls) {
                try {
                    if ([string]$control.Current.Name -eq 'Media Width (X — across media)') { $widthLabelElement = $control }
                    if ([string]$control.Current.Name -eq 'Feed Length (Y — feed direction)') { $feedLabelElement = $control }
                } catch {}
            }
            $axisOrderValid = $null -ne $widthLabelElement -and $null -ne $feedLabelElement -and
                $widthLabelElement.Current.BoundingRectangle.Top -lt $feedLabelElement.Current.BoundingRectangle.Top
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
            $requestedWidth = $originalWidth + 96
            # The hosted Windows runner's vertical desktop is shorter than the
            # native dialog (788 px); prove the horizontal resize independently
            # and leave height unchanged rather than asking Windows off-screen.
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine and the child controls must
                # remain within the expanded client window.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight)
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
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top))
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisOrderValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete width-before-length=$axisOrderValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: real HWND resize/restore, save/delete controls and width X before feed length Y.'
            if (-not (Close-PropertyDialog -Window $customSizeWindow)) {
                throw 'Custom Media Size modal did not close after Cancel; refusing to continue with a stale modal window.'
            }
            $customSizeWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: modal HWND destroyed before subsequent Device-page actions.'

            $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
            if (-not (Close-PropertyDialog -Window $preferencesWindow)) {
                throw 'Printing Preferences window did not close after Cancel; refusing to test the Device queue button behind a modal property sheet.'
            }
            $preferencesWindow = $null
            Add-Content -LiteralPath $reportPath -Value '[Device button] Preferences HWND destroyed before Open Print Queue test.'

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
) {
                    $closeButton = $button
                    break
                }
            } catch {}
        }
        if ($null -ne $closeButton) {
            $buttonHwnd = [IntPtr]::new([long]$closeButton.Current.NativeWindowHandle)
            if ($buttonHwnd -ne [IntPtr]::Zero) {
                [void][HOSACO.NativeClick]::PostMessage($buttonHwnd, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
                if (& $waitForDestroy $handle 2200) { return $true }
            }
        }
    } catch {}

    try {
        $pattern = $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
        $pattern.Close()
        if (& $waitForDestroy $handle 1800) { return $true }
    } catch {}

    [void][HOSACO.NativeClick]::PostMessage($handle, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) # WM_CLOSE
    if (& $waitForDestroy $handle 2500) { return $true }
    return $false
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
        if (-not $installedGpd.Contains('*Feature: HOSACOControllerProfile') -or
            -not $installedGpd.Contains('*FeatureType: PRINTER_PROPERTY')) {
            throw 'The installed GPD does not contain the signed printer-sticky HOSACO controller feature.'
        }
        Add-Content -LiteralPath $reportPath -Value ('[Device] Installed GPD verified: ' + $driver.DataFile)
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
            $widthLabelElement = $null
            $feedLabelElement = $null
            foreach ($control in $customControls) {
                try {
                    if ([string]$control.Current.Name -eq 'Media Width (X — across media)') { $widthLabelElement = $control }
                    if ([string]$control.Current.Name -eq 'Feed Length (Y — feed direction)') { $feedLabelElement = $control }
                } catch {}
            }
            $axisOrderValid = $null -ne $widthLabelElement -and $null -ne $feedLabelElement -and
                $widthLabelElement.Current.BoundingRectangle.Top -lt $feedLabelElement.Current.BoundingRectangle.Top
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
            $requestedWidth = $originalWidth + 96
            # The hosted Windows runner's vertical desktop is shorter than the
            # native dialog (788 px); prove the horizontal resize independently
            # and leave height unchanged rather than asking Windows off-screen.
            $requestedHeight = $originalHeight
            $resizeCall = $false
            $actualResize = $false
            $restoreCall = $false
            $actualRestore = $false
            if ($rectRead -and $originalWidth -gt 0 -and $originalHeight -gt 0 -and $hasThickFrame) {
                # Exercise the actual HWND size path. WM_SIZE must run the native
                # dialog's responsive layout routine and the child controls must
                # remain within the expanded client window.
                $resizeCall = [HOSACO.NativeClick]::SetWindowPos($customHwnd, [IntPtr]::Zero,
                    $beforeRect.Left, $beforeRect.Top, $requestedWidth, $requestedHeight, 0x0014)
                Start-Sleep -Milliseconds 350
                $resizeRead = [HOSACO.NativeClick]::GetWindowRect($customHwnd, [ref]$afterRect)
                $actualResize = $resizeCall -and $resizeRead -and
                    (($afterRect.Right - $afterRect.Left) -eq $requestedWidth) -and
                    (($afterRect.Bottom - $afterRect.Top) -eq $originalHeight)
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
                '; resized=' + ($afterRect.Right - $afterRect.Left) + 'x' + ($afterRect.Bottom - $afterRect.Top))
            $customImage = Join-Path $OutputDirectory 'Custom-Media-Size-Presets.png'
            Save-WindowScreenshot -Window $customSizeWindow -Path $customImage
            Add-Content -LiteralPath $reportPath -Value ('[Custom media] Screenshot: ' + $customImage)
            if (-not $hasPresetUi -or -not $hasSaveDelete -or -not $axisOrderValid -or
                -not $hasThickFrame -or -not $actualResize -or -not $actualRestore) {
                throw "Custom media dialog regression: presets=$hasPresetUi save/delete=$hasSaveDelete width-before-length=$axisOrderValid WS-THICKFRAME=$hasThickFrame Win32-resize=$actualResize restore=$actualRestore; UIA-CanResize=$uiaCanResize; controls=$($customNames -join ' | ')"
            }
            Add-Content -LiteralPath $reportPath -Value '[Custom media] PASS: real HWND resize/restore, save/delete controls and width X before feed length Y.'
            Close-PropertyDialog -Window $customSizeWindow
            $customSizeWindow = $null

            $buttonImage = Join-Path $OutputDirectory 'Device-Button-Opened-Printing-Preferences.png'
            Save-WindowScreenshot -Window $preferencesWindow -Path $buttonImage
            $script:preferencesOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Printing Preferences opened from HOSACO Device; screenshot: ' + $buttonImage)
            Close-PropertyDialog -Window $preferencesWindow
            $preferencesWindow = $null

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
            $queueWindow = Find-WindowWithTitle -TitleFragment $QueueName -Deadline (Get-Date).AddSeconds(25) -ExcludeWindow $window
            if ($null -eq $queueWindow) {
                throw 'Clicking Open Print Queue did not show a separate Windows print-queue window with the expected queue name.'
            }
            Add-Content -LiteralPath $reportPath -Value ('[Device button] Opened print queue window: ' + $queueWindow.Current.Name)
            $queueImage = Join-Path $OutputDirectory 'Device-Button-Opened-Print-Queue.png'
            Save-WindowScreenshot -Window $queueWindow -Path $queueImage
            $script:printQueueOpenedFromDevice = $true
            Add-Content -LiteralPath $reportPath -Value ('[Device button] PASS: Open Print Queue displayed a separate Windows queue window; screenshot: ' + $queueImage)
            Close-PropertyDialog -Window $queueWindow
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
