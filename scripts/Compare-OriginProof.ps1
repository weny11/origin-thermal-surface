#requires -Version 7.0
# Compare full page exports without touching the originating project.
param(
    [Parameter(Mandatory=$true)][string]$ReferencePath,
    [Parameter(Mandatory=$true)][string]$CandidatePath,
    [string]$OutputDirectory = (Join-Path (Get-Location) 'visual-checks'),
    [string[]]$IgnoreBox = @(),
    [ValidateRange(0,6000)][int]$LongEdge = 0,
    [ValidateRange(1,255)][int]$Threshold = 24,
    [switch]$Review
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (!('OriginProofMetrics' -as [type])) { Add-Type -Path "$PSScriptRoot/ProofMetrics.cs" }
$ref = (Resolve-Path -LiteralPath $ReferencePath).Path
$trial = (Resolve-Path -LiteralPath $CandidatePath).Path
$dir = Join-Path ([IO.Path]::GetFullPath($OutputDirectory)) ('check-' + [guid]::NewGuid().ToString('N').Substring(0,10))
$null = [IO.Directory]::CreateDirectory($dir)
$format = [Drawing.Imaging.PixelFormat]::Format32bppArgb

function Get-ProofPath([string]$file,[int]$edge,[string]$tag) {
    if ([IO.Path]::GetExtension($file) -ne '.pdf') { return $file }
    $tool = Get-Command pdftoppm.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$tool) { throw 'PDF comparison needs pdftoppm on PATH. Or use full-page PNG files.' }
    if (!$edge) { $edge = 2000 }
    $prefix = Join-Path $dir $tag
    & $tool.Source -f 1 -l 1 -singlefile -scale-to $edge -png $file $prefix
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath "$prefix.png")) { throw "Cannot render PDF: $file" }
    return "$prefix.png"
}

function Read-Proof([string]$file,[int]$edge,[string]$tag,[int]$targetW=0,[int]$targetH=0) {
    $source = [Drawing.Image]::FromFile((Get-ProofPath $file $edge $tag))
    try {
        $sw=$source.Width
        $sh=$source.Height
        if (!$targetW) {
            if (!$edge) { $edge = [math]::Min(3500,[math]::Max($sw,$sh)) }
            $ratio = $edge / [math]::Max($sw,$sh)
            $targetW = [math]::Max(1,[int]($ratio*$sw))
            $targetH = [math]::Max(1,[int]($ratio*$sh))
        }
        # Allow PDF rasterization rounding only. A cropped screenshot needs a matching reference.
        $factor = [math]::Min($targetW/$sw,$targetH/$sh)
        if ([math]::Abs($sw*$factor-$targetW) -gt 1.6 -or [math]::Abs($sh*$factor-$targetH) -gt 1.6) {
            throw "Different page proportions ($sw x $sh vs $targetW x $targetH). Match the page or crop first."
        }
        $bmp = [Drawing.Bitmap]::new($targetW,$targetH,$format)
        try {
            $g = [Drawing.Graphics]::FromImage($bmp)
            try {
                $g.Clear([Drawing.Color]::White)
                if ([math]::Abs($sw-$targetW) -le 1 -and [math]::Abs($sh-$targetH) -le 1) {
                    # Poppler rounds the short edge up. Preserve the original pixel grid.
                    # DrawImageUnscaled can apply the file's DPI despite its name.
                    $g.DrawImage($source,[Drawing.Rectangle]::new(0,0,$sw,$sh),0,0,$sw,$sh,[Drawing.GraphicsUnit]::Pixel)
                } else {
                    $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                    $g.DrawImage($source,[Drawing.Rectangle]::new(0,0,$targetW,$targetH),0,0,$sw,$sh,[Drawing.GraphicsUnit]::Pixel)
                }
            } finally { $g.Dispose() }
            $pixels = [byte[]]::new(4*$targetW*$targetH)
            $data = $bmp.LockBits([Drawing.Rectangle]::new(0,0,$targetW,$targetH),'ReadOnly',$format)
            try { [Runtime.InteropServices.Marshal]::Copy($data.Scan0,$pixels,0,$pixels.Length) }
            finally { $bmp.UnlockBits($data) }
            [pscustomobject]@{w=$targetW;h=$targetH;sourceSize=@($sw,$sh);bytes=$pixels}
        } finally { $bmp.Dispose() }
    } finally { $source.Dispose() }
}

$a = Read-Proof $ref $LongEdge reference
$w=$a.w
$h=$a.h
$b = Read-Proof $trial ([math]::Max($w,$h)) candidate $w $h
function Convert-ProofBox([double[]]$box) {
    if ($box.Count -ne 4 -or $box[0] -lt 0 -or $box[1] -lt 0 -or $box[2] -le 0 -or $box[3] -le 0 -or
        ($box[0]+$box[2]) -gt $w+0.0001 -or ($box[1]+$box[3]) -gt $h+0.0001) {
        throw "Expected x,y,width,height inside the page: $box"
    }
    $x0=[int]($box[0])
    $y0=[int]($box[1])
    $x1=[math]::Min($w,[int](($box[0]+$box[2])))
    $y1=[math]::Min($h,[int](($box[1]+$box[3])))
    if ($x1 -le $x0 -or $y1 -le $y0) { throw "Box smaller than one pixel: $box" }
    @($x0,$y0,($x1-$x0),($y1-$y0))
}

$mask=[byte[]]::new($w*$h)
foreach ($item in $IgnoreBox) {
    $x,$y,$bw,$bh = Convert-ProofBox ($item -split ',')
    $row=[byte[]]::new($bw)
    for ($i=0;$i -lt $bw;$i++) { $row[$i]=1 }
    for ($i=$y;$i -lt $y+$bh;$i++) { [Array]::Copy($row,0,$mask,($i*$w+$x),$bw) }
}

$tile = [math]::Max(32,[int][math]::Ceiling([math]::Max($w,$h)/16))
$cols = [int][math]::Ceiling($w/$tile)
$d = [OriginProofMetrics]::Compare($a.bytes,$b.bytes,$mask,$w,$h,$Threshold,$tile)
if (!$d.pixels) { throw 'The mask covers the full page.' }
$hotspots = for ($i=0;$i -lt $d.tiles.Length;$i++) {
    if (!$d.tiles[$i]) { continue }
    $x = ($i%$cols)*$tile
    $y = [int][math]::Floor($i/$cols)*$tile
    [pscustomobject]@{boxPx=@($x,$y,[math]::Min($tile,($w-$x)),[math]::Min($tile,($h-$y)));changed=$d.tiles[$i]}
}

$overlay = Join-Path $dir 'difference.png'
$bmp = [Drawing.Bitmap]::new($w,$h,$format)
try {
    $data = $bmp.LockBits([Drawing.Rectangle]::new(0,0,$w,$h),'WriteOnly',$format)
    try { [Runtime.InteropServices.Marshal]::Copy($d.overlay,0,$data.Scan0,$d.overlay.Length) }
    finally { $bmp.UnlockBits($data) }
    $bmp.Save($overlay,[Drawing.Imaging.ImageFormat]::Png)
} finally { $bmp.Dispose() }
$report=[pscustomobject]@{
    reference=$ref;candidate=$trial;referenceRaster=$a.sourceSize;candidateRaster=$b.sourceSize
    canvasPx=@($w,$h);threshold=$Threshold;ignoreBox=$IgnoreBox
    compared=$d.pixels;changed=$d.changed;changedPercent=[math]::Round(100*$d.changed/$d.pixels,6)
    absoluteError=$d.absoluteError;meanError=[math]::Round($d.absoluteError/(3*$d.pixels),7)
    hotspots=@($hotspots | Sort-Object changed -Descending | Select-Object -First 8)
    overlay=$overlay;reportPath=(Join-Path $dir 'comparison.json')
}
if ($Review) {
    function New-ProofUrl([byte[]]$pixels) {
        $canvas=[Drawing.Bitmap]::new($w,$h,$format)
        $buf=[IO.MemoryStream]::new()
        try {
            $locked=$canvas.LockBits([Drawing.Rectangle]::new(0,0,$w,$h),'WriteOnly',$format)
            try { [Runtime.InteropServices.Marshal]::Copy($pixels,0,$locked.Scan0,$pixels.Length) }
            finally { $canvas.UnlockBits($locked) }
            $canvas.Save($buf,[Drawing.Imaging.ImageFormat]::Png)
            'data:image/png;base64,'+[Convert]::ToBase64String($buf.ToArray())
        } finally { $buf.Dispose();$canvas.Dispose() }
    }
    $payload=@{
        w=$w;h=$h;threshold=$Threshold;ref=New-ProofUrl $a.bytes
        layer=@{image=New-ProofUrl $b.bytes;diff=New-ProofUrl $d.overlay;count=$d.changed;masked=($IgnoreBox.Count -gt 0)
            focus=@($report.hotspots | Select-Object -First 4 | ForEach-Object { ,$_.boxPx })}
    }
    $template=Get-Content -LiteralPath "$PSScriptRoot/../assets/proof.html" -Raw -Encoding UTF8
    $html=$template.Replace('/*REPORT*/null',($payload | ConvertTo-Json -Depth 8 -Compress))
    $report | Add-Member -NotePropertyName review -NotePropertyValue (Join-Path $dir 'review.html')
    [IO.File]::WriteAllText($report.review,$html,[Text.UTF8Encoding]::new($false))
}
$report | ConvertTo-Json -Depth 8 | Set-Content -Encoding UTF8 -LiteralPath $report.reportPath
$report
