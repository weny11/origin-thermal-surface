#requires -Version 7.0
# Offline checks for Windows. No Origin project is opened.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/OriginGraph.ps1"
. "$PSScriptRoot/ThermalData.ps1"
. "$PSScriptRoot/VerifyGraph.ps1"
. "$PSScriptRoot/VectorExport.ps1"
. "$PSScriptRoot/MovableLegend.ps1"
. "$PSScriptRoot/LegendProof.ps1"
Add-Type -AssemblyName System.Drawing
$work=(New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('LayoutTest'+[guid]::NewGuid().ToString('N')))).FullName
try {
    $im=[Drawing.Bitmap]::new(1000,750)
    $g=[Drawing.Graphics]::FromImage($im)
    try {
        $g.Clear([Drawing.Color]::White)
        $im.Save("$work/empty.png",[Drawing.Imaging.ImageFormat]::Png)
        $g.FillRectangle([Drawing.Brushes]::Black,430,660,100,6)
        $im.Save("$work/collision.png",[Drawing.Imaging.ImageFormat]::Png)
    } finally { $g.Dispose();$im.Dispose() }
    foreach ($position in 'Bottom','Top','Left','Right') {
        foreach ($s in .85,1,1.05) {
            $layout=Get-SurfaceLayout $position $s
            $null=Test-LegendSpace "$work/empty.png" $layout
        }
    }
    $layout=Get-SurfaceLayout Bottom 1
    try {
        $null=Test-LegendSpace "$work/collision.png" $layout
        throw '应拦截图例压线'
    } catch { if ($_.Exception.Message -notmatch '预留区已有图形') { throw } }

    # A missing legend cell must fail even if the other eight are still present.
    $img=[Drawing.Bitmap]::new(1400,1050)
    $g=[Drawing.Graphics]::FromImage($img)
    try {
        $g.Clear([Drawing.Color]::White)
        foreach ($u in .1,.31,.65) {
            foreach ($v in .15,.48,.81) {
                $x=[int](($layout.X+$u*$layout.W)*$img.Width)
                $y=[int](($layout.Y+$v*$layout.H)*$img.Height)
                $g.FillRectangle([Drawing.Brushes]::Black,$x,$y,20,10)
            }
        }
        $img.Save("$work/Surface-editable.png",[Drawing.Imaging.ImageFormat]::Png)
        $img.Save("$work/Surface.png",[Drawing.Imaging.ImageFormat]::Png)
        Test-KeyRender
        $g.FillRectangle([Drawing.Brushes]::White,$x,$y,20,10)
        $img.Save("$work/Surface.png",[Drawing.Imaging.ImageFormat]::Png)
        try { Test-KeyRender;throw '应检测到缺少图例单元格' }
        catch { if ($_.Exception.Message -notmatch '图例内容核验失败') { throw } }
    } finally { $g.Dispose();$img.Dispose() }

    $Powers=45,160
    $groups=@{45=@(@(0,15,15),@(40,15,15),@(83,155,142));160=@(@(0,15,15),@(20,175,143))}
    $Callouts=$true
    $limits=@{Minimum=15;Maximum=175}
    $xmax=90;$xtick=20;$zmin=0;$zmax=200;$ztick=50
    New-ThermalPalette "$work/Thermal.pal"
    $result=Write-SurfaceVector
    if ($result.SvgPaths -le 100 -or $result.PdfImageXObjects -ne 0) { throw '矢量输出检查失败' }
    $svg=Get-Content -LiteralPath "$work/Surface-vector.svg" -Raw
    if ($svg -match 'NaN|Infinity|<image|data:image' -or $svg -notmatch '#756cd9' -or $svg -notmatch '#214a91') {
        throw '调色板或 SVG 路径异常'
    }
    'PASS: four positions, scales, frame collision, missing cell, flat segment, alternate powers, palette and vector output'
    $LegendMode='Linked'
    $VectorWidthMm=180
    $SeriesColors='#156064','#24559b','#222a35','#c94236'
    New-ThermalPalette "$work/Thermal.pal" @('#123456','#ffeedd')
    $updated=Write-SurfaceVector
    $svg=Get-Content -LiteralPath "$work/Surface-vector.svg" -Raw
    if ($updated.Width_mm -ne 180 -or $svg -notmatch 'width="180mm"' -or $updated.PdfImageXObjects -ne 0) {
        throw '自定义矢量尺寸或 PDF 校验失败'
    }
    foreach ($tone in $SeriesColors) {if (!$svg.Contains($tone)) {throw "矢量稿遗漏曲线色 $tone"}}
    'PASS: linked legend, custom series colors and physical SVG width'
    # A colored sample and a separate text decoration deliberately touch at the edges.
    $key=@{Text='\l(5) 200 W  P\-(1) \f:宋体(温度)';Left=120;Top=100;Width=1320;Height=180
        PageW=1800;PageH=600;Size=16;Color=[Drawing.Color]::Black}
    $test=[Drawing.Bitmap]::new(900,300)
    $g=[Drawing.Graphics]::FromImage($test)
    try {
        $g.Clear([Drawing.Color]::White)
        $g.FillRectangle([Drawing.Brushes]::Purple,60,84,160,11)
        $g.FillRectangle([Drawing.Brushes]::Purple,137,55,6,52)
        $g.FillRectangle([Drawing.Brushes]::Black,210,53,395,5)
        $geo=Get-KeyGeometry $test $key
        if ($geo.Bars -ne 1 -or $geo.Cells.Count -ne 1) {throw '图例行识别失败'}
        Write-KeyTile $test $geo $key "$work/check-key.png"
        $tile=[Drawing.Bitmap]::new("$work/check-key.png")
        try {
            if ($tile.GetPixel(160,15).G -gt 30 -or $tile.GetPixel(307,10).G -lt 245 -or
                $tile.GetPixel(75,78).R -ne 128) {throw '标记顶点、横线残留或颜色异常'}
        } finally {$tile.Dispose()}
        $g.FillRectangle([Drawing.Brushes]::White,210,53,395,5)
        if ((Get-KeyGeometry $test $key).Bars) {throw '干净图例误报'}
    } finally {$g.Dispose();$test.Dispose()}
    'PASS: live legend marker tip, sample color, no overbar or false positive'
} finally {
    foreach ($name in 'Surface-editable.png','Surface.png','empty.png','collision.png','Thermal.pal','glyphs.json','scene.json','Surface-vector.pdf','Surface-vector.svg','Surface-vector.png','check-key.png') {
        $path=Join-Path $work $name
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
    }
    if (!(Get-ChildItem -LiteralPath $work -Force)) { [IO.Directory]::Delete($work) }
}
