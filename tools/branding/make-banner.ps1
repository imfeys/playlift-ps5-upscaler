# Draws the README / social-preview banner (1280 x 640): the mark, name and tagline on
# the left, a screenshot of the Play page on the right.
#   powershell -File tools/branding/make-banner.ps1 -Screenshot site/img/play-upscale.png -Out site/img/banner.png
param(
    [Parameter(Mandatory = $true)][string]$Screenshot,
    [Parameter(Mandatory = $true)][string]$Out
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

function Round-Rect([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); return $p
}

$W = 1280; $H = 640
$bmp = New-Object System.Drawing.Bitmap $W, $H
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'; $g.InterpolationMode = 'HighQualityBicubic'; $g.TextRenderingHint = 'AntiAliasGridFit'
$g.Clear([System.Drawing.Color]::FromArgb(0x0B, 0x0F, 0x19))
$lime = [System.Drawing.Color]::FromArgb(0xB4, 0xF3, 0x4D)
$ink = [System.Drawing.Color]::FromArgb(0x0E, 0x1A, 0x00)
$t1 = [System.Drawing.Color]::FromArgb(0xEE, 0xF2, 0xFA)
$t2 = [System.Drawing.Color]::FromArgb(0xA9, 0xB4, 0xC8)

# Soft rings behind the screenshot.
foreach ($i in 0..3) {
    $s = 420 + $i * 150
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb([int](40 - $i * 9), 0xB4, 0xF3, 0x4D)), 2
    $g.DrawEllipse($pen, 960 - $s / 2, 330 - $s / 2, $s, $s)
}

# Mark.
$tile = Round-Rect 80 150 96 96 28
$g.FillPath((New-Object System.Drawing.SolidBrush $lime), $tile)
$sc = 96 / 64.0
$pts = [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF (80 + 23 * $sc), (150 + 19.5 * $sc)),
    (New-Object System.Drawing.PointF (80 + 44.6 * $sc), (150 + 32 * $sc)),
    (New-Object System.Drawing.PointF (80 + 23 * $sc), (150 + 44.5 * $sc)))
$g.FillPolygon((New-Object System.Drawing.SolidBrush $ink), $pts)
$pen = New-Object System.Drawing.Pen $ink, (3.2 * $sc); $pen.LineJoin = 'Round'; $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
$g.DrawPolygon($pen, $pts)
$g.DrawLines($pen, [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF (80 + 44 * $sc), (150 + 17 * $sc)),
    (New-Object System.Drawing.PointF (80 + 49 * $sc), (150 + 12 * $sc)),
    (New-Object System.Drawing.PointF (80 + 54 * $sc), (150 + 17 * $sc))))

# Words.
$g.DrawString("PlayLift", (New-Object System.Drawing.Font "Segoe UI", 64, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)),
    (New-Object System.Drawing.SolidBrush $t1), 72, 262)
$g.DrawString("PS5 Remote Play & capture card`nupscaler for Windows", (New-Object System.Drawing.Font "Segoe UI", 28, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)),
    (New-Object System.Drawing.SolidBrush $t2), 78, 352)
$chipFont = New-Object System.Drawing.Font "Segoe UI Semibold", 17, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
$x = 80
foreach ($chip in 'AI upscaling', 'Denoise', 'HDR', 'Frame gen') {
    $size = $g.MeasureString($chip, $chipFont)
    $w = [Math]::Ceiling($size.Width) + 26
    $path = Round-Rect $x 452 $w 36 18
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(36, 0xB4, 0xF3, 0x4D))), $path)
    $g.DrawString($chip, $chipFont, (New-Object System.Drawing.SolidBrush $lime), $x + 13, 459)
    $x += $w + 10
}

# Screenshot, rounded, with a hairline border.
$shot = [System.Drawing.Image]::FromFile((Resolve-Path $Screenshot))
$sw = 620; $sh = [int]($shot.Height * $sw / $shot.Width)
$sx = 600; $sy = [int](($H - $sh) / 2)
$clip = Round-Rect $sx $sy $sw $sh 16
$g.SetClip($clip)
$g.DrawImage($shot, $sx, $sy, $sw, $sh)
$g.ResetClip()
$g.DrawPath((New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(60, 0x99, 0xB8, 0xFF)), 1.5), $clip)
$shot.Dispose()

$g.Dispose()
$bmp.Save($Out, [System.Drawing.Imaging.ImageFormat]::Png)
"wrote $Out"
