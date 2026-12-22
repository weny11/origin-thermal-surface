function Write-SurfaceVector {
    $outputWidth=if ($VectorWidthMm) { $VectorWidthMm } else { 165 }
    $scene=[ordered]@{
        widthMm=$outputWidth;seriesColors=$SeriesColors;linked=($LegendMode -eq 'Linked')
        legend=$layout;powers=$Powers;callouts=[bool]$Callouts
        low=$groups[$Powers[0]];high=$groups[$Powers[1]]
        min=$limits.Minimum;max=$limits.Maximum
        xmax=$xmax;xtick=$xtick;zmin=$zmin;zmax=$zmax;ztick=$ztick
    }
    $scene | ConvertTo-Json -Depth 8 -Compress | Set-Content "$work/scene.json" -Encoding utf8
    & "$PSScriptRoot/Write-Glyphs.ps1" $work
    & python -I -S "$PSScriptRoot/Render-Vector.py" $work
    if ($LASTEXITCODE -ne 0) { throw '矢量绘制失败' }
    $pdf=[Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$work/Surface-vector.pdf"))
    [xml]$svg=Get-Content -Raw -LiteralPath "$work/Surface-vector.svg"
    $paths=$svg.GetElementsByTagName('path').Count
    if (!$pdf.StartsWith('%PDF-') -or $pdf -match '/Image|/XObject' -or $paths -lt 50 -or
        $svg.GetElementsByTagName('image').Count -gt 0 -or $paths -ne $svg.DocumentElement.ChildNodes.Count) {
        throw 'PDF 或 SVG 含非预期对象'
    }
    $preview=$false
    if (Get-Command pdftoppm -ErrorAction SilentlyContinue) {
        & pdftoppm -singlefile -scale-to 3200 -png "$work/Surface-vector.pdf" "$work/Surface-vector"
        $preview=$LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath "$work/Surface-vector.png")
        if (!$preview) { Write-Warning 'PDF 预览未生成，请检查 pdftoppm' }
    }
    [ordered]@{Method='Projected from measured pairs, separate from Origin OpenGL';Width_mm=$outputWidth
        Text='SimSun and Times New Roman outlines';SvgPaths=$paths;PdfImageXObjects=0;PngPreview=$preview}
}
