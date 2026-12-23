# Corrections are confined to disposable export sessions. Never save these to OPJU.
function Get-ProofLegend {
    if ($o.LTVar('@V') -lt 10.1 -or $o.LTVar('@V') -ge 10.15 -or
        $o.LTVar('Legend.show') -ne 1 -or $o.LTVar('Legend.rotate') -ne 0 -or
        $o.LTVar('Legend.attach') -ne 1 -or $o.LTVar('Legend.frame') -ne 0) {return}
    Invoke-Lab 'string proofLegendText$=Legend.text$;'
    $text=$o.LTStr('proofLegendText')
    if ($text -notmatch '\\l\(\d+\)' -or $text -match '\\(?:ab|o|bar)\(') {return}
    $rgb=[int]$o.LTVar('Legend.color')
    if ($rgb -eq 1) { $rgb=0 }
    elseif ($rgb -lt 16777216 -and $o.LTVar('layer.is3D')) {return}
    [pscustomobject]@{
        Text=$text; Left=$o.LTVar('Legend.left'); Top=$o.LTVar('Legend.top')
        Width=$o.LTVar('Legend.width'); Height=$o.LTVar('Legend.height')
        PageW=$o.LTVar('page.width'); PageH=$o.LTVar('page.height')
        Size=$o.LTVar('Legend.fsize'); Is3D=[bool]$o.LTVar('layer.is3D')
        Color=[Drawing.Color]::FromArgb(($rgb -band 255),(($rgb -shr 8) -band 255),(($rgb -shr 16) -band 255))
    }
}

function Get-InkRuns($image,$x1,$x2,$y,$minWidth) {
    $start=-1
    for ($x=$x1;$x -le $x2;$x++) {
        $p=$image.GetPixel($x,$y)
        if ($p.A -gt 100 -and ($p.R+$p.G+$p.B) -lt 705) {
            if ($start -lt 0) {$start=$x}
        } elseif ($start -ge 0) {
            if ($x-$start -ge $minWidth) { [pscustomobject]@{X=$start;Width=$x-$start;Y=$y} }
            $start=-1
        }
    }
}
function Get-KeyGeometry($im,$key) {
    $sx=$im.Width/$key.PageW; $sy=$im.Height/$key.PageH
    $em=$key.Size*$sx*600/72
    $rows=$key.Text.Replace([string][char]13,'').Split([char]10)
    $pitch=($key.Height*$sy+.105*$em)/$rows.Count
    $x=[int]($key.Left*$sx);$y=[int]($key.Top*$sy)
    $end=[int]($x+$key.Width*$sx+.5*$em)
    if ($x -lt 4 -or $y -lt .15*$em -or $end -ge $im.Width -or $y+$rows.Count*$pitch -ge $im.Height) {
        throw '图例接近页面裁切边界，无法安全识别。'
    }
    $bars=0
    $cells=foreach ($i in 0..($rows.Count-1)) {
        $top=$y+$i*$pitch
        for ($j=[int]($top-.12*$em);$j -lt $top+.21*$em;$j++) {
            if (Get-InkRuns $im ($x-3) $end $j (1.35*$em)) { $bars++;break }
        }
        $parts=[regex]::Split($rows[$i],'\\l\(\d+\)')
        if ($parts[0].Trim() -or $parts.Count -lt 2) {throw '需要以原生样例开头的图例行。'}
        # Locate the actual line samples, including changed colors, instead of guessing column widths.
        $runs=@()
        foreach ($offset in 0,-.04,.04,-.08,.08,-.12,.12) {
            $j=[int]($top+(.59+$offset)*$em)
            $runs=@(Get-InkRuns $im ($x-3) $end $j (1.65*$em))
            if ($runs.Count -eq $parts.Count-1) {break}
        }
        if ($runs.Count -ne $parts.Count-1) {throw '样例与文字数量不匹配，未替换原生图例。'}
        for ($k=0;$k -lt $runs.Count;$k++) {
            $run=$runs[$k]
            $right=if ($k+1 -lt $runs.Count) {$runs[$k+1].X-.12*$em} else {$end-.12*$em}
            [pscustomobject]@{X=$run.X;Y=$run.Y;Width=$run.Width;Right=$right;Text=$parts[$k+1].Trim()}
        }
    }
    [pscustomobject]@{Bars=$bars;Cells=@($cells);Em=$em;X=$x;Y=$y;Sx=$sx;Sy=$sy}
}

function Write-KeyTile($im,$geo,$key,$file) {
    # GL already flattens the legend. Keep Origin's sample pixels, typeset only its
    # literal captions at double resolution. No pixel eraser or persistent cover.
    $em=$geo.Em
    $w=[int]($key.Width*$geo.Sx);$h=[int]($key.Height*$geo.Sy)
    $tile=[Drawing.Bitmap]::new(2*$w,2*$h)
    $g=[Drawing.Graphics]::FromImage($tile)
    $brush=[Drawing.SolidBrush]::new($key.Color)
    $fmt=[Drawing.StringFormat]::GenericTypographic
    $fmt.FormatFlags=$fmt.FormatFlags -bor [Drawing.StringFormatFlags]::MeasureTrailingSpaces
    try {
        $g.Clear([Drawing.Color]::White)
        $g.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAlias
        $g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        foreach ($cell in $geo.Cells) {
            $t=$cell.Text -replace '\\f:(?:宋体|SimSun|Times New Roman)\(([^()]*)\)','$1'
            $runs=[regex]::Matches($t,'\\-\(([^()]*)\)|[\u3000-\u9fff，。；：（）]+|[^\u3000-\u9fff，。；：（）\\]+')
            if (!$t -or ($runs.Value -join '') -cne $t -or $t -match '%\(|\$\(') {throw "未支持的图例语法 $t"}
            $pad=[int](.57*$em)
            $source=[Drawing.Rectangle]::new($cell.X-1,$cell.Y-$pad,$cell.Width+2,2*$pad)
            $target=[Drawing.Rectangle]::new(2*($source.X-$geo.X),2*($source.Y-$geo.Y),2*$source.Width,2*$source.Height)
            # The extremities of the line can touch the next text run's overbar.
            # Leave the symbol's central region tall enough for triangle tips.
            $clip=[Drawing.Rectangle]::new($target.X,($target.Y+$pad),$target.Width,(2*$pad))
            $g.SetClip($clip)
            $margin=[int](.2*$target.Width)
            $clip=[Drawing.Rectangle]::new(($target.X+$margin),$target.Y,($target.Width-2*$margin),$target.Height)
            $g.SetClip($clip,[Drawing.Drawing2D.CombineMode]::Union)
            $g.DrawImage($im,$target,$source,[Drawing.GraphicsUnit]::Pixel)
            $g.ResetClip()
            $x=$target.Right+.38*$em
            $width=2*([math]::Min($cell.Right-$geo.X,$w)-.10*$em)-$x
            $state=$g.Save()
            $g.TranslateTransform($x,2*($cell.Y-$geo.Y))
            $advance=0
            $fonts=@()
            try {
                $spans=foreach ($r in $runs) {
                    $sub=$r.Groups[1].Success
                    $word=if ($sub) {$r.Groups[1].Value} else {$r.Value}
                    $family=if ($word -match '[\u3000-\u9fff，。；：（）]') {'SimSun'} else {'Times New Roman'}
                    $size=if ($sub) {1.4*$em} else {2*$em}
                    $font=[Drawing.Font]::new($family,$size,[Drawing.GraphicsUnit]::Pixel)
                    $fonts+=$font
                    $ff=$font.FontFamily
                    $dy=.64*$em-$size*$ff.GetCellAscent(0)/$ff.GetEmHeight(0)
                    if ($sub) {$dy+=.52*$em}
                    [pscustomobject]@{Font=$font;Text=$word;Point=[Drawing.PointF]::new($advance,$dy)}
                    $advance+=$g.MeasureString($word,$font,[Drawing.PointF]::Empty,$fmt).Width
                }
                if ($advance -gt 1.15*$width) {throw '文字超出图例区域。'}
                if ($advance -gt $width) {$g.ScaleTransform($width/$advance,1)}
                foreach ($sp in $spans) {$g.DrawString($sp.Text,$sp.Font,$brush,$sp.Point,$fmt)}
            } finally {foreach ($f in $fonts) {$f.Dispose()}; $g.Restore($state)}
        }
        $tile.Save($file,[Drawing.Imaging.ImageFormat]::Png)
    } finally {$fmt.Dispose();$brush.Dispose();$g.Dispose();$tile.Dispose()}
}

function Export-LinkedGL($key,$base,[string[]]$extensions) {
    $id='Key'+[guid]::NewGuid().ToString('N').Substring(0,10)
    $tile=Join-Path $work "$id.png"
    $png=Join-Path $work "$base.png"
    $im=[Drawing.Bitmap]::new($png)
    try {
        $geo=Get-KeyGeometry $im $key
        if (!$geo.Bars) {return 'No bars detected'}
        Write-KeyTile $im $geo $key $tile
    } finally {$im.Dispose()}
    $inserted=$false
    try {
        Invoke-Lab 'Legend.show=0;doc -uw;'
        Write-OriginGraph png ($id+'Bg')
        $bounds=@{X=$key.Left/$key.PageW;Y=$key.Top/$key.PageH;W=$key.Width/$key.PageW;H=$key.Height/$key.PageH}
        $null=Test-LegendSpace "$work\$($id)Bg.png" $bounds
        Invoke-Lab "insertImg2g fname:=""$tile"" type:=bmp xyp:=page x:=10 y:=10;"
        $inserted=$true
        Invoke-Lab "BMP.attach=1;BMP.width=$($key.Width);BMP.height=$($key.Height);BMP.left=$($key.Left);BMP.top=$($key.Top);doc -uw;"
        Write-OriginGraph png ($id+'After')
        $after=[Drawing.Bitmap]::new("$work\$($id)After.png")
        try {
            $proof=Get-KeyGeometry $after $key
            if ($proof.Bars -or $proof.Cells.Count -ne $geo.Cells.Count) {throw '图例复检未通过。'}
        } finally {$after.Dispose()}
        if ('pdf' -in $extensions) {Write-OriginGraph pdf ($id+'After')}
        foreach ($ext in $extensions) {[IO.File]::Copy("$work\$($id)After.$ext","$work\$base.$ext",$true)}
        return "GL: $($geo.Bars) affected rows, $($geo.Cells.Count) live samples, 0 residual rows"
    } finally {
        if ($inserted) {$null=$o.Execute('label -r BMP;')}
        Invoke-Lab 'Legend.show=1;doc -uw;'
    }
}

function Export-LinkedXY($key,$base,[string[]]$extensions) {
    $pdf=Join-Path $work "$base.pdf"
    if ('pdf' -notin $extensions) {Write-OriginGraph pdf $base}
    $temp=Join-Path $work ('Proof'+[guid]::NewGuid().ToString('N'))
    $box=@($key.Left,$key.Top,($key.Left+$key.Width),($key.Top+$key.Height)) |
        ForEach-Object {($_/2).ToString([cultureinfo]::InvariantCulture)}
    $titles=@(foreach ($axis in 'xb','yl') {
        if ($o.Execute("string proofAxis$=$axis.text$;")) {
            $title=$o.LTStr('proofAxis')
            if ($title -match '^[\w .°%()/+-]{2,120}$') {$title}
        }
    })
    $count=& python -I -S "$PSScriptRoot/Clean-LegendPdf.py" $pdf "$temp.pdf" @box @titles
    if ($LASTEXITCODE -ne 0) {throw '无法识别此版本的 PDF 结构。'}
    if (!$count -or [int]$count -eq 0) {return 'No matching PDF strokes'}
    if ('png' -in $extensions) {
        $png=Join-Path $work "$base.png"
        $im=[Drawing.Bitmap]::new($png)
        try {$w=$im.Width;$h=$im.Height} finally {$im.Dispose()}
        $log=& pdftoppm -scale-to-x $w -scale-to-y $h -singlefile -png "$temp.pdf" $temp 2>&1
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath "$temp.png")) {throw "PDF 转换失败 $log"}
        [IO.File]::Copy("$temp.png",$png,$true)
    }
    if ('pdf' -in $extensions) {[IO.File]::Copy("$temp.pdf",$pdf,$true)}
    return "XY: removed $count text-adjacent strokes in legend and titles, 0 residual matches"
}

function Invoke-LegendProof($pageInfo,[string[]]$extensions) {
    if ($pageInfo.Layers.Count -ne 1 -or 'Legend' -notin $pageInfo.Layers[0].Objects -or
        'BMP' -in $pageInfo.Layers[0].Objects) {return 'Native'}
    try {
        $key=Get-ProofLegend
        if (!$key) {return 'Native'}
        if ($key.Is3D) {
            if ('png' -notin $extensions) {Write-OriginGraph png $pageInfo.Name}
            return Export-LinkedGL $key $pageInfo.Name $extensions
        }
        return Export-LinkedXY $key $pageInfo.Name $extensions
    } catch {
        Write-Warning "未完成图例清理，保留原始导出，请复核。$($_.Exception.Message)"
        return "Review: $($_.Exception.Message)"
    }
}
