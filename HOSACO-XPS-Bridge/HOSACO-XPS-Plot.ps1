[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$InputFile,

    [string]$PortName = 'COM7',
    [double]$UnitsPerMm = 40.0,
    [double]$MarginMm = 10.0,
    [double]$MaxDeviceWidthMm = 630.0,
    [double]$MaxPageLengthMm = 5000.0,
    [switch]$Send
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-DistanceMm {
    param([System.Windows.Point]$A, [System.Windows.Point]$B)
    $dx = $A.X - $B.X
    $dy = $A.Y - $B.Y
    return [Math]::Sqrt(($dx * $dx) + ($dy * $dy))
}

function Clip-Segment {
    param(
        [System.Windows.Point]$A,
        [System.Windows.Point]$B,
        [double]$XMin,
        [double]$YMin,
        [double]$XMax,
        [double]$YMax
    )

    $x0 = $A.X; $y0 = $A.Y
    $dx = $B.X - $A.X; $dy = $B.Y - $A.Y
    $u1 = 0.0; $u2 = 1.0
    $pValues = @(-$dx, $dx, -$dy, $dy)
    $qValues = @($x0 - $XMin, $XMax - $x0, $y0 - $YMin, $YMax - $y0)

    for ($i = 0; $i -lt 4; $i++) {
        $p = [double]$pValues[$i]
        $q = [double]$qValues[$i]
        if ([Math]::Abs($p) -lt 1e-12) {
            if ($q -lt 0) { return $null }
            continue
        }
        $r = $q / $p
        if ($p -lt 0) {
            if ($r -gt $u2) { return $null }
            if ($r -gt $u1) { $u1 = $r }
        } else {
            if ($r -lt $u1) { return $null }
            if ($r -lt $u2) { $u2 = $r }
        }
    }

    $p1 = [System.Windows.Point]::new(($x0 + ($u1 * $dx)), ($y0 + ($u1 * $dy)))
    $p2 = [System.Windows.Point]::new(($x0 + ($u2 * $dx)), ($y0 + ($u2 * $dy)))
    return [pscustomobject]@{ P1 = $p1; P2 = $p2 }
}

function Add-GeometryFigures {
    param(
        [System.Windows.Media.Geometry]$Geometry,
        [System.Windows.Media.GeneralTransform]$Transform,
        [System.Collections.Generic.List[object]]$Destination
    )

    if ($null -eq $Geometry) { return }
    try {
        $flat = $Geometry.GetFlattenedPathGeometry(0.25, [System.Windows.Media.ToleranceType]::Absolute)
    } catch {
        return
    }

    foreach ($figure in $flat.Figures) {
        $points = New-Object 'System.Collections.Generic.List[System.Windows.Point]'
        $start = $figure.StartPoint
        if ($null -ne $Transform) { $start = $Transform.Transform($start) }
        [void]$points.Add($start)

        foreach ($segment in $figure.Segments) {
            if ($segment -is [System.Windows.Media.LineSegment]) {
                $pt = $segment.Point
                if ($null -ne $Transform) { $pt = $Transform.Transform($pt) }
                [void]$points.Add($pt)
            }
            elseif ($segment -is [System.Windows.Media.PolyLineSegment]) {
                foreach ($pt0 in $segment.Points) {
                    $pt = $pt0
                    if ($null -ne $Transform) { $pt = $Transform.Transform($pt) }
                    [void]$points.Add($pt)
                }
            }
        }

        if ($figure.IsClosed -and $points.Count -gt 2) {
            if ((Get-DistanceMm $points[$points.Count - 1] $points[0]) -gt 0.0001) {
                [void]$points.Add($points[0])
            }
        }
        if ($points.Count -gt 1) { [void]$Destination.Add($points) }
    }
}

function Visit-Visual {
    param(
        [System.Windows.Media.Visual]$Visual,
        [System.Windows.Media.Visual]$RootVisual,
        [System.Collections.Generic.List[object]]$Destination,
        [ref]$ShapeCount,
        [ref]$GlyphCount
    )

    $geometry = $null
    if ($Visual -is [System.Windows.Shapes.Path]) {
        $geometry = $Visual.RenderedGeometry
        $ShapeCount.Value++
    }
    elseif ($Visual -is [System.Windows.Shapes.Shape]) {
        $geometry = $Visual.RenderedGeometry
        $ShapeCount.Value++
    }
    elseif ($Visual -is [System.Windows.Documents.Glyphs]) {
        try {
            $glyphRun = $Visual.ToGlyphRun()
            if ($null -ne $glyphRun) { $geometry = $glyphRun.BuildGeometry() }
            $GlyphCount.Value++
        } catch {
            $GlyphCount.Value++
        }
    }

    if ($null -ne $geometry) {
        try {
            $visualTransform = $null
            if ($Visual -ne $RootVisual) {
                $visualTransform = $Visual.TransformToAncestor($RootVisual)
            }
            Add-GeometryFigures -Geometry $geometry -Transform $visualTransform -Destination $Destination
        } catch {
            # A visual outside the page root is ignored rather than emitted with uncertain coordinates.
        }
    }

    $children = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($Visual)
    for ($i = 0; $i -lt $children; $i++) {
        $child = [System.Windows.Media.VisualTreeHelper]::GetChild($Visual, $i)
        if ($child -is [System.Windows.Media.Visual]) {
            Visit-Visual -Visual $child -RootVisual $RootVisual -Destination $Destination -ShapeCount $ShapeCount -GlyphCount $GlyphCount
        }
    }
}

function Flush-Run {
    param(
        [System.Collections.Generic.List[System.Windows.Point]]$Run,
        [System.Text.StringBuilder]$Builder,
        [double]$Scale
    )
    if ($Run.Count -lt 2) { $Run.Clear(); return }

    $coords = New-Object 'System.Collections.Generic.List[string]'
    foreach ($point in $Run) {
        $x = [int][Math]::Round($point.X * $Scale, 0, [MidpointRounding]::AwayFromZero)
        $y = [int][Math]::Round($point.Y * $Scale, 0, [MidpointRounding]::AwayFromZero)
        [void]$coords.Add(($x.ToString([Globalization.CultureInfo]::InvariantCulture) + ',' + $y.ToString([Globalization.CultureInfo]::InvariantCulture)))
    }
    [void]$Builder.Append(';PU')
    [void]$Builder.Append($coords[0])
    [void]$Builder.Append(';PD')
    if ($coords.Count -gt 1) { [void]$Builder.Append(($coords.GetRange(1, $coords.Count - 1) -join ',')) }
    [void]$Builder.Append(';')
    $Run.Clear()
}

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA) {
    throw 'Run this script in Windows PowerShell 5.1 STA: powershell.exe -STA -File .\HOSACO-XPS-Plot.ps1 -InputFile .\job.xps'
}
if (-not (Test-Path -LiteralPath $InputFile -PathType Leaf)) { throw "Input file not found: $InputFile" }
if ($UnitsPerMm -le 0 -or $MarginMm -lt 0 -or $MaxDeviceWidthMm -le 0 -or $MaxPageLengthMm -le 0) {
    throw 'Invalid page or scale settings.'
}

Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase, ReachFramework
Add-Type -AssemblyName System.IO.Ports

$fullPath = (Resolve-Path -LiteralPath $InputFile).Path
$xps = $null
$allCommands = New-Object System.Text.StringBuilder
$totalFigures = 0
$totalVertices = 0
$totalShapes = 0
$totalGlyphRuns = 0
$pageSummaries = New-Object 'System.Collections.Generic.List[string]'

try {
    $xps = [System.Windows.Xps.Packaging.XpsDocument]::new($fullPath, [System.IO.FileAccess]::Read)
    $sequence = $xps.GetFixedDocumentSequence()
    $paginator = $sequence.DocumentPaginator
    if (-not $paginator.IsPageCountValid) { $paginator.ComputePageCount() | Out-Null }
    $pageCount = $paginator.PageCount
    if ($pageCount -lt 1 -or $pageCount -gt 500) { throw "Unsupported page count: $pageCount" }

    for ($pageIndex = 0; $pageIndex -lt $pageCount; $pageIndex++) {
        $page = $paginator.GetPage($pageIndex)
        $root = [System.Windows.Media.Visual]$page.Visual
        $pageWidthMm = $page.Size.Width * 25.4 / 96.0
        $pageHeightMm = $page.Size.Height * 25.4 / 96.0
        if ($pageWidthMm + (2 * $MarginMm) -gt $MaxDeviceWidthMm) {
            throw ("Page {0}: width {1:N2} mm plus margins exceeds device limit {2:N2} mm." -f ($pageIndex + 1), $pageWidthMm, $MaxDeviceWidthMm)
        }
        if ($pageHeightMm + (2 * $MarginMm) -gt $MaxPageLengthMm) {
            throw ("Page {0}: length {1:N2} mm plus margins exceeds configured limit {2:N2} mm." -f ($pageIndex + 1), $pageHeightMm, $MaxPageLengthMm)
        }

        $figures = New-Object 'System.Collections.Generic.List[object]'
        $shapeRef = 0; $glyphRef = 0
        Visit-Visual -Visual $root -RootVisual $root -Destination $figures -ShapeCount ([ref]$shapeRef) -GlyphCount ([ref]$glyphRef)

        $pageBuilder = New-Object System.Text.StringBuilder
        [void]$pageBuilder.Append("`r`n;IN;PA0,0")
        $pageVertexCount = 0
        $xmin = $MarginMm; $ymin = $MarginMm
        $xmax = $MarginMm + $pageWidthMm; $ymax = $MarginMm + $pageHeightMm

        foreach ($figurePoints in $figures) {
            if ($figurePoints.Count -lt 2) { continue }
            $run = New-Object 'System.Collections.Generic.List[System.Windows.Point]'
            for ($j = 0; $j -lt ($figurePoints.Count - 1); $j++) {
                $a0 = $figurePoints[$j]
                $b0 = $figurePoints[$j + 1]
                $a = [System.Windows.Point]::new((($a0.X * 25.4 / 96.0) + $MarginMm), (($a0.Y * 25.4 / 96.0) + $MarginMm))
                $b = [System.Windows.Point]::new((($b0.X * 25.4 / 96.0) + $MarginMm), (($b0.Y * 25.4 / 96.0) + $MarginMm))
                $clipped = Clip-Segment -A $a -B $b -XMin $xmin -YMin $ymin -XMax $xmax -YMax $ymax
                if ($null -eq $clipped) {
                    Flush-Run -Run $run -Builder $pageBuilder -Scale $UnitsPerMm
                    continue
                }
                if ($run.Count -eq 0) {
                    [void]$run.Add($clipped.P1); [void]$run.Add($clipped.P2)
                }
                elseif ((Get-DistanceMm $run[$run.Count - 1] $clipped.P1) -le 0.01) {
                    if ((Get-DistanceMm $run[$run.Count - 1] $clipped.P2) -gt 0.001) { [void]$run.Add($clipped.P2) }
                }
                else {
                    Flush-Run -Run $run -Builder $pageBuilder -Scale $UnitsPerMm
                    [void]$run.Add($clipped.P1); [void]$run.Add($clipped.P2)
                }
            }
            Flush-Run -Run $run -Builder $pageBuilder -Scale $UnitsPerMm
        }

        if ($pageBuilder.Length -gt 0 -and $pageBuilder.ToString() -ne "`r`n;IN;PA0,0") {
            [void]$pageBuilder.Append(';PU0,0;!PG;')
            [void]$allCommands.Append($pageBuilder.ToString())
            $totalFigures += $figures.Count
            $totalShapes += $shapeRef
            $totalGlyphRuns += $glyphRef
            $pageVertexCount = [Math]::Max(0, ([regex]::Matches($pageBuilder.ToString(), ';PD').Count))
            $totalVertices += $pageVertexCount
            [void]$pageSummaries.Add(("Page {0}: {1:N1} x {2:N1} mm | vector shapes={3} | glyph objects={4} | pen-down runs={5}" -f ($pageIndex + 1), $pageWidthMm, $pageHeightMm, $shapeRef, $glyphRef, $pageVertexCount))
        } else {
            [void]$pageSummaries.Add(("Page {0}: no plot paths found | {1:N1} x {2:N1} mm" -f ($pageIndex + 1), $pageWidthMm, $pageHeightMm))
        }
    }
}
finally {
    if ($null -ne $xps) { $xps.Close() }
}

$commandText = $allCommands.ToString()
if ([string]::IsNullOrWhiteSpace($commandText)) { throw 'No vector paths were found in the XPS document. Nothing was sent.' }
if ($commandText.Length -gt 20MB) { throw 'Converted job exceeds 20 MB. Split the artwork into smaller jobs.' }

Write-Host ''
Write-Host 'HOSACO HC-630 | XPS vector job preview' -ForegroundColor Cyan
Write-Host "Input: $fullPath"
Write-Host "Port: $PortName | 9600, 8, N, 1 | XON/XOFF"
Write-Host "Scale: $UnitsPerMm units/mm | margin: $MarginMm mm"
$pageSummaries | ForEach-Object { Write-Host $_ }
Write-Host ("Total pages: {0} | shapes: {1} | glyph objects: {2} | command bytes: {3:N0}" -f $pageCount, $totalShapes, $totalGlyphRuns, [Text.Encoding]::ASCII.GetByteCount($commandText))
Write-Host 'Preview only. Nothing has been sent.' -ForegroundColor Yellow

if (-not $Send) {
    Write-Host 'To transmit, add -Send after checking the preview.'
    exit 0
}

$ports = [System.IO.Ports.SerialPort]::GetPortNames()
if ($ports -notcontains $PortName) { throw "Port $PortName is unavailable. Detected: $($ports -join ', ')" }
Write-Host ''
Write-Host 'REMOVE THE BLADE. Install the pen, secure paper, set the plotter ONLINE, and clear the travel area.' -ForegroundColor Yellow
$approval = Read-Host 'Type SEND to transmit this XPS job'
if ($approval -cne 'SEND') { Write-Host 'Cancelled. Nothing was sent.' -ForegroundColor Yellow; exit 0 }

$serial = New-Object System.IO.Ports.SerialPort
$serial.PortName = $PortName
$serial.BaudRate = 9600
$serial.DataBits = 8
$serial.Parity = [System.IO.Ports.Parity]::None
$serial.StopBits = [System.IO.Ports.StopBits]::One
$serial.Handshake = [System.IO.Ports.Handshake]::XOnXOff
$serial.DtrEnable = $false
$serial.RtsEnable = $false
$serial.WriteTimeout = 30000
$serial.ReadTimeout = 1000
$serial.Encoding = [System.Text.Encoding]::ASCII

try {
    $serial.Open()
    Start-Sleep -Milliseconds 300
    $serial.Write($commandText)
    $serial.BaseStream.Flush()
    Write-Host 'XPS job sent to HC-630.' -ForegroundColor Green
}
finally {
    if ($serial.IsOpen) { $serial.Close() }
    $serial.Dispose()
    $log = @(
        'HOSACO HC-630 XPS Bridge'
        ('Time: ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
        ('Input: ' + $fullPath)
        ('Port: ' + $PortName)
        ('Bytes: ' + [Text.Encoding]::ASCII.GetByteCount($commandText))
        ('Pages: ' + $pageCount)
    )
    $log | Set-Content -LiteralPath (Join-Path $PSScriptRoot 'HOSACO-XPS-Plot.log') -Encoding UTF8
}
