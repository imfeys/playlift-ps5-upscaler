# Draws the PlayLift mark (qml/Veyra/logo-mark.svg) with System.Drawing at every
# Windows icon size and writes a multi-size .ico with PNG-compressed entries.
#   powershell -File tools/branding/make-icon.ps1 -Out assets/playlift.ico [-PngDir out]
param(
    [Parameter(Mandatory = $true)][string]$Out,
    [string]$PngDir = ""
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function New-Mark([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $s = $size / 64.0
    # Rounded tile: x 2..62, radius 18 (on the 64 grid).
    $tile = New-Object System.Drawing.Drawing2D.GraphicsPath
    $r = 18 * $s * 2; $x = 2 * $s; $w = 60 * $s
    $tile.AddArc($x, $x, $r, $r, 180, 90)
    $tile.AddArc($x + $w - $r, $x, $r, $r, 270, 90)
    $tile.AddArc($x + $w - $r, $x + $w - $r, $r, $r, 0, 90)
    $tile.AddArc($x, $x + $w - $r, $r, $r, 90, 90)
    $tile.CloseFigure()
    $lime = [System.Drawing.Color]::FromArgb(255, 0xB4, 0xF3, 0x4D)
    $ink = [System.Drawing.Color]::FromArgb(255, 0x0E, 0x1A, 0x00)
    $g.FillPath((New-Object System.Drawing.SolidBrush $lime), $tile)
    # Play triangle with softened corners.
    $tri = New-Object System.Drawing.Drawing2D.GraphicsPath
    $pts = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF (23 * $s), (19.5 * $s)),
        (New-Object System.Drawing.PointF (44.6 * $s), (32 * $s)),
        (New-Object System.Drawing.PointF (23 * $s), (44.5 * $s)))
    $tri.AddPolygon($pts)
    $g.FillPath((New-Object System.Drawing.SolidBrush $ink), $tri)
    $pen = New-Object System.Drawing.Pen $ink, ([Math]::Max(1.0, 3.2 * $s))
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawPolygon($pen, $pts)
    # The lift: an up chevron at the top right (hidden below 24 px, where it would blur).
    if ($size -ge 24) {
        $g.DrawLines($pen, [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF (44 * $s), (17 * $s)),
            (New-Object System.Drawing.PointF (49 * $s), (12 * $s)),
            (New-Object System.Drawing.PointF (54 * $s), (17 * $s))))
    }
    $g.Dispose()
    return $bmp
}

$sizes = 16, 20, 24, 32, 40, 48, 64, 96, 128, 256
$images = foreach ($size in $sizes) {
    $bmp = New-Mark $size
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    if ($PngDir) {
        New-Item -ItemType Directory -Force $PngDir | Out-Null
        $bmp.Save((Join-Path $PngDir "playlift-$size.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    }
    $bmp.Dispose()
    , @($size, $ms.ToArray())
}

$fs = [System.IO.File]::Create($Out)
$bw = New-Object System.IO.BinaryWriter $fs
$bw.Write([UInt16]0); $bw.Write([UInt16]1); $bw.Write([UInt16]$images.Count)
$offset = 6 + 16 * $images.Count
foreach ($img in $images) {
    $size = $img[0]; $data = $img[1]
    $dim = if ($size -ge 256) { 0 } else { $size }
    $bw.Write([byte]$dim); $bw.Write([byte]$dim); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([UInt16]1); $bw.Write([UInt16]32)
    $bw.Write([UInt32]$data.Length); $bw.Write([UInt32]$offset)
    $offset += $data.Length
}
foreach ($img in $images) { $bw.Write([byte[]]$img[1]) }
$bw.Close()
"wrote $Out ($($images.Count) sizes)"
