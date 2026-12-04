param(
    [Parameter(Mandatory=$true)][string]$QueueName,
    [Parameter(Mandatory=$true)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$reportPath = Join-Path $OutputDirectory 'printer-properties-runtime-test.txt'
$script:captured = New-Object System.Collections.Generic.List[string]
$script:openedProcesses = New-Object System.Collections.Generic.List[System.Diagnostics.Process]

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
    if ((Get-Item -LiteralPath $Path).Length -lt 10000) {
        throw "Screenshot appears empty or incomplete: $Path"
    }
    $script:captured.Add($Path)
}

function Close-PropertyDialog {
    param($Window)
    if ($null -ne $Window) {
        try {
            $pattern = $Window.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $pattern.Close()
        } catch {
            try { [System.Windows.Forms.SendKeys]::SendWait('%{F4}') } catch {}
        }
        Start-Sleep -Milliseconds 500
    }
}

function Test-PropertySheet {
    param(
        [ValidateSet('Device','Document')][string]$Mode,
        [string[]]$ExpectedTabs
    )
    if ($Mode -eq 'Device') {
        $arguments = 'printui.dll,PrintUIEntry /p /n "' + $QueueName + '"'
    } else {
        $arguments = 'printui.dll,PrintUIEntry /e /n "' + $QueueName + '"'
    }
    $proc = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList $arguments -PassThru
    $script:openedProcesses.Add($proc)
    $window = $null
    try {
        $window = Find-PropertyDialog -QueueName $QueueName -Deadline (Get-Date).AddSeconds(35)
        if ($null -eq $window) {
            throw "The real $Mode property sheet did not appear. Desktop windows: $((Get-WindowSnapshot) -join ' | ')"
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
                throw "Missing real $Mode tab '$expected'. Tabs exposed by Windows UI Automation: $($tabNames -join ' | ')"
            }
            try {
                $selection = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
                $selection.Select()
            } catch {}
            Start-Sleep -Milliseconds 800
            $safeName = ($expected -replace '[^A-Za-z0-9]+','-').Trim('-')
            $imagePath = Join-Path $OutputDirectory ($Mode + '-' + $safeName + '.png')
            Save-WindowScreenshot -Window $window -Path $imagePath
            Add-Content -LiteralPath $reportPath -Value ("[$Mode] Screenshot: " + $imagePath)
        }
    } finally {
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

    @(
        'HOSACO HC-630 — actual Windows Printer Properties runtime test'
        ('Queue: ' + $QueueName)
        ('OS: ' + [Environment]::OSVersion.VersionString)
        ('UTC: ' + [DateTime]::UtcNow.ToString('o'))
        'The test opens PrintUIEntry device Properties and Printing Preferences.'
        'No physical printer port, COM port, or serial command is used.'
    ) | Set-Content -LiteralPath $reportPath -Encoding UTF8

    Test-PropertySheet -Mode Device -ExpectedTabs @('HOSACO Device')
    Test-PropertySheet -Mode Document -ExpectedTabs @('HOSACO Paper/Quality','HOSACO Layout','HOSACO Advanced')

    Add-Content -LiteralPath $reportPath -Value 'RESULT: PASS — Windows displayed all four native HOSACO property pages and real screenshots were captured.'
    Add-Content -LiteralPath $reportPath -Value ('Screenshot count: ' + $script:captured.Count)
    if ($script:captured.Count -ne 4) { throw "Expected four real property-page screenshots; captured $($script:captured.Count)." }
    Write-Host 'PASS: all native Printer Properties and Printing Preferences pages appeared in Windows.'
} catch {
    $diagnostic = New-Object System.Collections.Generic.List[string]
    $diagnostic.Add('RESULT: FAIL')
    $diagnostic.Add($_.Exception.ToString())
    $diagnostic.Add('--- Desktop windows ---')
    foreach ($line in (Get-WindowSnapshot)) { $diagnostic.Add($line) }
    $diagnostic.Add('--- Printer driver metadata ---')
    try {
        $driver = Get-PrinterDriver -Name 'HOSACO HC-630 Independent V1.2' -ErrorAction Stop
        $diagnostic.Add(($driver | Format-List * | Out-String))
    } catch { $diagnostic.Add('Get-PrinterDriver failed: ' + $_.Exception.Message) }
    $diagnostic.Add('--- Driver registry metadata ---')
    try {
        $regPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Print\Environments\Windows x64\Drivers\Version-3\HOSACO HC-630 Independent V1.2'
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
