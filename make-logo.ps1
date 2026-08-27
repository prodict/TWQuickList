# Erzeugt logo.png fuer die CurseForge-Projektseite.
# Bewusst simpel gehalten: das Bild wird in Listen auf 32 Pixel herunterskaliert,
# da ueberlebt nur eine einzige klare Form.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$size = 512
$out  = Join-Path $PSScriptRoot 'logo.png'

$bmp = New-Object System.Drawing.Bitmap($size, $size)
$g   = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode     = 'AntiAlias'
$g.InterpolationMode = 'HighQualityBicubic'
$g.PixelOffsetMode   = 'HighQuality'

function New-RoundedPath {
    param($x, $y, $w, $h, $r)
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x,           $y,           $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y,           $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d,   0, 90)
    $p.AddArc($x,           $y + $h - $d, $d, $d,  90, 90)
    $p.CloseFigure()
    return $p
}

# --- Hintergrund: dunkles Rechteck mit weichen Ecken ---------------------------
$bgPath = New-RoundedPath 0 0 $size $size 96
$bg1 = [System.Drawing.Color]::FromArgb(255, 30, 36, 48)
$bg2 = [System.Drawing.Color]::FromArgb(255, 18, 22, 31)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.Point(0, 0)),
    (New-Object System.Drawing.Point($size, $size)), $bg1, $bg2)
$g.FillPath($bgBrush, $bgPath)

# --- Drei Balken als Andeutung einer Liste, dezent im Hintergrund --------------
$barBrush = New-Object System.Drawing.SolidBrush(
    [System.Drawing.Color]::FromArgb(46, 255, 255, 255))
foreach ($y in 168, 246, 324) {
    $p = New-RoundedPath 104 $y 304 44 22
    $g.FillPath($barBrush, $p)
    $p.Dispose()
}

# --- Blitz: die eigentliche Form, bernsteinfarben ------------------------------
$bolt = @(
    (New-Object System.Drawing.PointF(300, 74)),
    (New-Object System.Drawing.PointF(168, 286)),
    (New-Object System.Drawing.PointF(246, 286)),
    (New-Object System.Drawing.PointF(206, 442)),
    (New-Object System.Drawing.PointF(348, 224)),
    (New-Object System.Drawing.PointF(266, 224))
)

# Dunkle Kontur, damit der Blitz sich von den Balken abhebt.
$outlinePen = New-Object System.Drawing.Pen(
    [System.Drawing.Color]::FromArgb(255, 18, 22, 31), 26)
$outlinePen.LineJoin = 'Round'
$g.DrawPolygon($outlinePen, $bolt)

$boltBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    (New-Object System.Drawing.Point(160, 60)),
    (New-Object System.Drawing.Point(360, 450)),
    [System.Drawing.Color]::FromArgb(255, 255, 209, 102),
    [System.Drawing.Color]::FromArgb(255, 240, 160, 32))
$g.FillPolygon($boltBrush, $bolt)

$bmp.Save($out, [System.Drawing.Imaging.ImageFormat]::Png)

$g.Dispose(); $bmp.Dispose()
Write-Host "Logo geschrieben: $out" -ForegroundColor Green
