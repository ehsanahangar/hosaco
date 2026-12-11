param(
    [string]$QueueName = 'HOSACO HC-630 (Preview Evidence V1.6.1)',
    [string]$DriverName = 'HOSACO HC-630 Independent V1.6.1',
    [Parameter(Mandatory=$true)][string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class HosacoPreviewNative {
  public delegate bool EnumProc(IntPtr hwnd, IntPtr lParam);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr lParam);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, StringBuilder value, int length);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);
}
'@

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$proofPath = Join-Path $OutputDirectory 'live-preview-runtime-proof.txt'
$diagnosticPath = Join-Path $OutputDirectory 'live-preview-failure-diagnostics.txt'
$portPath = Join-Path $env:RUNNER_TEMP 'HOSACO-LivePreview-Evidence.prn'
$portName = [IO.Path]::GetFullPath($portPath)
if (-not (Get-PrinterPort -Name $portName -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $portName }
if (Get-Printer -Name $QueueName -ErrorAction SilentlyContinue) { Remove-Printer -Name $QueueName -Confirm:$false }
Add-Printer -Name $QueueName -DriverName $DriverName -PortName $portName -PrintProcessor WinPrint -Datatype RAW

function Get-Windows {
  $condition = [System.Windows.Automation.PropertyCondition]::new(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Window)
  [System.Windows.Automation.AutomationElement]::RootElement.FindAll(
    [System.Windows.Automation.TreeScope]::Children, $condition)
}
function Get-TabNames($window) {
  $condition = [System.Windows.Automation.PropertyCondition]::new(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::TabItem)
  $names = @()
  foreach ($tab in $window.FindAll([System.Windows.Automation.TreeScope]::Descendants,$condition)) {
    try { if ($tab.Current.Name) { $names += [string]$tab.Current.Name } } catch {}
  }
  return @($names | Select-Object -Unique)
}
function Get-ChildClasses($window) {
  $classes = New-Object System.Collections.Generic.List[string]
  if (-not $window) { return @() }
  $callback = [HosacoPreviewNative+EnumProc]{ param($hwnd,$unused)
    $builder = New-Object Text.StringBuilder 256
    [void][HosacoPreviewNative]::GetClassName($hwnd,$builder,$builder.Capacity)
    if ($builder.Length) { $classes.Add($builder.ToString()) }
    return $true
  }
  [void][HosacoPreviewNative]::EnumChildWindows([IntPtr]::new([long]$window.Current.NativeWindowHandle),$callback,[IntPtr]::Zero)
  return @($classes)
}
function Find-PreferencesWindow([datetime]$deadline) {
  do {
    foreach ($window in (Get-Windows)) {
      try {
        $tabs = @(Get-TabNames $window)
        if (($tabs -contains 'HOSACO Paper/Quality') -and
            ($tabs -contains 'HOSACO Layout') -and
            ($tabs -contains 'HOSACO Advanced')) { return $window }
      } catch {}
    }
    Start-Sleep -Milliseconds 300
  } while ((Get-Date) -lt $deadline)
  return $null
}
function Find-Exact($root, [string]$name) {
  foreach ($element in $root.FindAll([System.Windows.Automation.TreeScope]::Descendants,
      [System.Windows.Automation.Condition]::TrueCondition)) {
    try { if ([string]::Equals([string]$element.Current.Name,$name,[StringComparison]::OrdinalIgnoreCase) -and -not $element.Current.IsOffscreen) { return $element } } catch {}
  }
  return $null
}
function Select-Tab($window,[string]$name) {
  $tab = Find-Exact $window $name
  if (-not $tab) { throw "Required installed property tab is missing: $name" }
  $pattern = $tab.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
  $pattern.Select()
  Start-Sleep -Milliseconds 800
}
function Assert-Canvas($window,[string]$page,[string]$expectedTitle) {
  $title = Find-Exact $window $expectedTitle
  if (-not $title) { throw "[$page] expected schematic-preview section label '$expectedTitle' is absent." }
  $classes = @(Get-ChildClasses $window)
  if (-not ($classes -contains 'HOSACO.HC630.PdlPreviewCanvas.v1')) {
    throw "[$page] native PDL preview canvas class was not instantiated. Loaded child classes: $($classes -join ', ')"
  }
}
function Save-Shot($window,[string]$name,[int]$minimumBytes = 4096) {
  $bounds = $window.Current.BoundingRectangle
  if ($bounds.IsEmpty -or $bounds.Width -lt 200 -or $bounds.Height -lt 120) { throw "Property window has unusable bounds: $bounds" }
  $bitmap = New-Object Drawing.Bitmap ([int][Math]::Ceiling($bounds.Width)),([int][Math]::Ceiling($bounds.Height))
  $graphics = [Drawing.Graphics]::FromImage($bitmap)
  try {
    $graphics.CopyFromScreen([int]$bounds.X,[int]$bounds.Y,0,0,$bitmap.Size,[Drawing.CopyPixelOperation]::SourceCopy)
    $path = Join-Path $OutputDirectory $name
    $bitmap.Save($path,[Drawing.Imaging.ImageFormat]::Png)
  } finally { $graphics.Dispose(); $bitmap.Dispose() }
  if ((Get-Item $path).Length -lt $minimumBytes) { throw "Preview screenshot is unexpectedly small: $path" }
}
function Write-FailureDiagnostics([string]$message,$window) {
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add('FAIL: ' + $message)
  $lines.Add('UTC: ' + [DateTime]::UtcNow.ToString('o'))
  $lines.Add('Queue: ' + $QueueName)
  $lines.Add('Driver: ' + $DriverName)
  try {
    $driver = Get-PrinterDriver -Name $DriverName -ErrorAction Stop
    $lines.Add('Driver data file: ' + $driver.DataFile)
    if (Test-Path -LiteralPath $driver.DataFile) {
      $lines.Add('Driver data SHA256: ' + (Get-FileHash -LiteralPath $driver.DataFile -Algorithm SHA256).Hash)
    }
  } catch { $lines.Add('Driver query failed: ' + $_.Exception.Message) }
  foreach ($candidate in (Get-Windows)) {
    try {
      $lines.Add(('Window: title="{0}" hwnd={1} pid={2} tabs="{3}"' -f
        $candidate.Current.Name,$candidate.Current.NativeWindowHandle,$candidate.Current.ProcessId,((Get-TabNames $candidate) -join ' | ')))
    } catch {}
  }
  if ($window) {
    try { $lines.Add('Selected window child classes: ' + ((Get-ChildClasses $window) -join ', ')) } catch {}
    try { Save-Shot $window 'Installed-Live-Preview-FAILED.png' 2048 } catch { $lines.Add('Failure screenshot failed: ' + $_.Exception.Message) }
  }
  $oemTrace = Join-Path $env:ProgramData 'HOSACO\HC-630\Logs\OEMUI-runtime.log'
  if (Test-Path -LiteralPath $oemTrace) {
    $lines.Add('OEM UI trace tail:')
    foreach ($line in (Get-Content -LiteralPath $oemTrace -Tail 80 -Encoding Unicode)) { $lines.Add($line) }
  } else { $lines.Add('OEM UI trace was not created.') }
  $lines | Set-Content -LiteralPath $diagnosticPath -Encoding UTF8
}

$process = Start-Process (Join-Path $env:WINDIR 'System32\rundll32.exe') -ArgumentList ('printui.dll,PrintUIEntry /e /n "' + $QueueName + '"') -PassThru
$window = $null
try {
  $window = Find-PreferencesWindow ((Get-Date).AddSeconds(35))
  if (-not $window) {
    $observed = @()
    foreach ($candidate in (Get-Windows)) {
      try { $observed += ('Title="{0}" Tabs="{1}"' -f $candidate.Current.Name, ((Get-TabNames $candidate) -join ' | ')) } catch {}
    }
    throw ('Installed Printing Preferences with all HOSACO document tabs did not open. Observed windows: ' + ($observed -join '; '))
  }
  Select-Tab $window 'HOSACO Paper/Quality'
  Assert-Canvas $window 'Paper/Quality' 'SCHEMATIC MEDIA PREVIEW'
  Save-Shot $window 'Installed-Paper-Quality-Schematic-Media.png'
  Select-Tab $window 'HOSACO Layout'
  Assert-Canvas $window 'Layout' 'MEDIA BOUNDS'
  Save-Shot $window 'Installed-Layout-Media-Bounds.png'
  @(
    'PASS: installed content-versioned OEM UI loaded.'
    'PASS: SCHEMATIC MEDIA PREVIEW section label is visible on Paper/Quality.'
    'PASS: HOSACO.HC630.PdlPreviewCanvas.v1 native child window exists on Paper/Quality.'
    'PASS: MEDIA BOUNDS section label is visible on Layout.'
    'PASS: HOSACO.HC630.PdlPreviewCanvas.v1 native child window exists on Layout.'
    'SCOPE: this canvas decodes generated media-boundary PDL; it is not an artwork preview of a submitted application job.'
    'SCOPE: actual artwork remains visible in the source CAD application; this OEM UI canvas confirms media geometry only.'
  ) | Set-Content $proofPath -Encoding UTF8
} catch {
  Write-FailureDiagnostics -message $_.Exception.Message -window $window
  throw
} finally {
  if ($window) { [void][HosacoPreviewNative]::PostMessage([IntPtr]::new([long]$window.Current.NativeWindowHandle),0x0010,[IntPtr]::Zero,[IntPtr]::Zero) }
  Start-Sleep -Milliseconds 500
  if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
  Remove-Printer -Name $QueueName -Confirm:$false -ErrorAction SilentlyContinue
  Remove-PrinterPort -Name $portName -ErrorAction SilentlyContinue
}
