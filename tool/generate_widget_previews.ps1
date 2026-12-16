# Anteprime dimostrative originali: nessun poster remoto o dato personale.
# Rigenera su Windows: powershell -NoProfile -File tool/generate_widget_previews.ps1
param([string]$OutputDirectory = "$PSScriptRoot/../android/app/src/main/res/drawable-nodpi")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
[System.IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null

function Color([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }
function Brush([string]$hex) { [System.Drawing.SolidBrush]::new((Color $hex)) }
function RoundPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$radius) {
    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $d = $radius * 2
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc(($x + $w - $d), $y, $d, $d, 270, 90)
    $p.AddArc(($x + $w - $d), ($y + $h - $d), $d, $d, 0, 90)
    $p.AddArc($x, ($y + $h - $d), $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}
function Rounded($g, [string]$hex, $x, $y, $w, $h, $radius) {
    $p = RoundPath $x $y $w $h $radius
    $b = Brush $hex
    try { $g.FillPath($b, $p) } finally { $p.Dispose(); $b.Dispose() }
}
function Text($g, [string]$value, [float]$size, [string]$hex, $x, $y, [bool]$bold = $false) {
    $style = [System.Drawing.FontStyle]::Regular
    if ($bold) { $style = [System.Drawing.FontStyle]::Bold }
    $font = [System.Drawing.Font]::new('Segoe UI', $size, $style, [System.Drawing.GraphicsUnit]::Pixel)
    $b = Brush $hex
    try { $g.DrawString($value, $font, $b, [float]$x, [float]$y) }
    finally { $font.Dispose(); $b.Dispose() }
}
function Scene([bool]$alternate) {
    $bmp = [System.Drawing.Bitmap]::new(720, 720)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $top = '#182944'; $bottom = '#66404F'; $moon = '#F2C783'
    if ($alternate) { $top = '#162C35'; $bottom = '#3E6965'; $moon = '#F0D9AE' }
    $gradient = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.Rectangle]::new(0, 0, 720, 720), (Color $top), (Color $bottom), 90.0)
    $g.FillRectangle($gradient, 0, 0, 720, 720)
    $gradient.Dispose()
    $light = Brush $moon
    $g.FillEllipse($light, 438, 104, 124, 124)
    $light.Dispose()
    $star = Brush '#C9D1DD'
    foreach ($pos in @(@(88,112), @(182,62), @(310,164), @(610,82), @(646,258), @(246,240))) {
        $g.FillEllipse($star, [float]$pos[0], [float]$pos[1], 4.0, 4.0)
    }
    $star.Dispose()
    $far = Brush '#293349'; $near = Brush '#172133'; $front = Brush '#101722'
    $g.FillPolygon($far, [System.Drawing.Point[]]@(
        [System.Drawing.Point]::new(0,430), [System.Drawing.Point]::new(210,235),
        [System.Drawing.Point]::new(450,455), [System.Drawing.Point]::new(625,290),
        [System.Drawing.Point]::new(720,405), [System.Drawing.Point]::new(720,720),
        [System.Drawing.Point]::new(0,720)))
    $g.FillPolygon($near, [System.Drawing.Point[]]@(
        [System.Drawing.Point]::new(0,500), [System.Drawing.Point]::new(328,330),
        [System.Drawing.Point]::new(720,575), [System.Drawing.Point]::new(720,720),
        [System.Drawing.Point]::new(0,720)))
    $g.FillPolygon($front, [System.Drawing.Point[]]@(
        [System.Drawing.Point]::new(0,630), [System.Drawing.Point]::new(155,525),
        [System.Drawing.Point]::new(530,620), [System.Drawing.Point]::new(720,500),
        [System.Drawing.Point]::new(720,720), [System.Drawing.Point]::new(0,720)))
    $far.Dispose(); $near.Dispose(); $front.Dispose()
    $g.Dispose()
    return $bmp
}
function SavePng($image, [string]$name) {
    $image.Save([System.IO.Path]::GetFullPath("$OutputDirectory/$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
}

$scene = Scene $false
$alternate = Scene $true
try {
    SavePng $scene 'widget_preview_scene'
    SavePng $alternate 'widget_preview_scene_alt'

    # Colori: AppColors / risorse widget in values-night (tema scuro).
    $watching = [System.Drawing.Bitmap]::new(480, 480)
    $g = [System.Drawing.Graphics]::FromImage($watching)
    try {
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $clip = RoundPath 0 0 480 480 44
        $g.SetClip($clip); $clip.Dispose()
        $g.DrawImage($scene, 0, 0, 480, 480)
        $fade = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
            [System.Drawing.Rectangle]::new(0, 200, 480, 281), [System.Drawing.Color]::FromArgb(0, 16, 16, 25),
            [System.Drawing.Color]::FromArgb(242, 16, 16, 25), 90.0)
        $g.FillRectangle($fade, 0, 200, 480, 280)
        $fade.Dispose()
        Rounded $g '#B3101019' 36 36 178 44 22
        $icon = [System.Drawing.Pen]::new((Color '#FFA623'), 3)
        $g.DrawRectangle($icon, 52, 49, 22, 15); $g.DrawLine($icon, 58, 68, 68, 68); $icon.Dispose()
        Text $g 'Da Vedere' 23 '#FFFFFF' 82 44 $true
        Text $g 'Serie di esempio' 34 '#FFFFFF' 40 354 $true
        Text $g 'S01 E03' 25 '#FFA623' 42 404 $true
        Rounded $g '#E68A00' 368 368 80 80 40
        $pen = [System.Drawing.Pen]::new((Color '#101019'), 5)
        $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
        $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
        $g.DrawLine($pen, 400, 392, 416, 408)
        $g.DrawLine($pen, 416, 408, 400, 424)
        $pen.Dispose()
        SavePng $watching 'widget_maratona_preview'
    } finally { $g.Dispose(); $watching.Dispose() }

    $upcoming = [System.Drawing.Bitmap]::new(840, 420)
    $g = [System.Drawing.Graphics]::FromImage($upcoming)
    try {
        $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        Rounded $g '#2C2C3E' 0 0 840 420 44
        Rounded $g '#1E1E2E' 2 2 836 416 42
        # Due card affiancate: immagine, capsula del tempo, titolo e codice.
        for ($i = 0; $i -lt 2; $i++) {
            $x = 30 + $i * 400
            $clip = RoundPath $x 30 380 250 24
            $g.SetClip($clip); $clip.Dispose()
            $art = $scene
            if ($i -eq 1) { $art = $alternate }
            $g.DrawImage($art, [System.Drawing.Rectangle]::new($x, 30, 380, 250),
                [System.Drawing.Rectangle]::new(0, 60, 720, 474), [System.Drawing.GraphicsUnit]::Pixel)
            $g.ResetClip()
            $date = '12 nov'; $title = 'Serie di esempio'; $episode = 'S01 E04'; $countdown = 'Domani'; $pill = 112
            if ($i -eq 1) { $date = '14 nov'; $title = 'Una nuova avventura'; $episode = 'S02 E01'; $countdown = 'Tra 3 giorni'; $pill = 166 }
            Rounded $g '#E68A00' ($x + 12) 226 $pill 42 21
            Text $g $countdown 23 '#101019' ($x + 28) 232 $true
            Text $g $title 30 '#FFFFFF' ($x - 2) 296 $true
            Text $g $episode 25 '#FFA623' $x 344 $true
            Text $g ([string][char]0x00B7 + "  $date") 25 '#9A9AB0' ($x + 104) 344
        }
        SavePng $upcoming 'widget_prossimamente_preview'
    } finally { $g.Dispose(); $upcoming.Dispose() }
} finally { $scene.Dispose(); $alternate.Dispose() }
