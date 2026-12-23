function Get-ExportBars($file) {
    # Measure template labels only. Ignore grid lines and the three table rules.
    Add-Type -AssemblyName System.Drawing
    $im=[Drawing.Bitmap]::new($file)
    $pw=$o.LTVar('page.width')
    $ph=$o.LTVar('page.height')
    try {
        foreach ($n in $checkNames) {
            $left=[int]($im.Width*$o.LTVar("$n.left")/$pw)
            $top=[int]($im.Height*$o.LTVar("$n.top")/$ph)
            $width=[int]($im.Width*$o.LTVar("$n.width")/$pw)
            $height=[int]($im.Height*$o.LTVar("$n.height")/$ph)
            if ($width -lt 20 -or $height -lt 12 -or $left -lt 0 -or $top -lt 0 -or
                $left+$width -gt $im.Width -or $top+$height -gt $im.Height) {
                throw "标签越界或不可见：$n"
            }
            $first=-1; $last=-1
            for ($j=0; $j -lt $height*.18; $j++) {
                $count=0
                for ($k=0;$k -lt $width;$k++) {
                    if ($im.GetPixel($left+$k,$top+$j).G -lt 185) { $count++ }
                }
                if ($count -gt .54*$width) {
                    if ($first -lt 0) { $first=$j }
                    $last=$j
                }
            }
            if ($last -gt $first) {
                [pscustomobject]@{Name=$n;X1=($left-1)/$im.Width;X2=($left+$width+1)/$im.Width
                    Bottom=($top+$last+1)/$im.Height;Rows=$last-$first+1}
            }
        }
    } finally { $im.Dispose() }
}
function Set-ExportGuards($bars) {
    foreach ($bar in $bars) {
        $n='Fix'+$bar.Name
        $y=$bar.Bottom-0.00245
        Invoke-Lab "$n.x1=$($bar.X1);$n.x2=$($bar.X2);$n.y1=$y;$n.y2=$y;$n.show=1;"
    }
    Invoke-Lab 'doc -uw;'
}
function Test-LegendSpace($path,$rect) {
    # Inspect a render with no legend, so even a white legend cannot hide a collision.
    Add-Type -AssemblyName System.Drawing
    $im=[Drawing.Bitmap]::new($path)
    try {
        $preview=[Drawing.Bitmap]::new($im,1000,[int](1000*$im.Height/$im.Width))
        try {
            $x1=[math]::Floor($preview.Width*($rect.X-.01))
            $x2=[math]::Ceiling($preview.Width*($rect.X+$rect.W+.01))
            $y1=[math]::Floor($preview.Height*($rect.Y-.01))
            $y2=[math]::Ceiling($preview.Height*($rect.Y+$rect.H+.01))
            if ($x1 -lt 0 -or $y1 -lt 0 -or $x2 -ge $preview.Width -or $y2 -ge $preview.Height) { throw '图例超出页面' }
            for($y=$y1;$y -le $y2;$y++) {
                for($x=$x1;$x -le $x2;$x++) {
                    $pixel=$preview.GetPixel($x,$y)
                    if ($pixel.A -gt 24 -and $pixel.G -lt 245) {
                        throw "图例预留区已有图形 ($x,$y)，请缩小 LegendScale 或调整 LegendPosition"
                    }
                }
            }
            return 'Clear with 1% padding on all sides'
        } finally { $preview.Dispose() }
    } finally { $im.Dispose() }
}
function Test-ReopenedGraph {
    Invoke-Lab 'win -a Thermal;'
    if ($o.LTVar('page.nlayers') -ne 8) {throw 'Thermal 应含 8 张工作表'}
    Invoke-Lab 'win -a Graph1;'
    $plots=@(foreach ($plot in $o.FindGraphLayer('[Graph1]1').DataPlots) {$plot.Name})
    $expectedPlots=@("Band$($Powers[0])","Band$($Powers[1])",'Thermal_C','Thermal_C@2','Thermal_C@4','Thermal_C@5','Thermal_C@7','Thermal_C@8')
    if (($plots -join '|') -ne ($expectedPlots -join '|')) {throw "曲面、测量线或网格引用异常 $plots"}
    $legendInfo.PlotSources=$plots
    $theme=$o.FindGraphLayer('[Graph1]1').Theme
    if ($theme.Children.Item('Axis').Children.Item('RotateLabels').Value(0) -ne 1) { throw '坐标文字未保持正对屏幕' }
    $expected=@{'xb.rotate'=0;'yl.rotate'=0;'zf.rotate'=90;'layer.x.label.offsetH'=90;'layer.z.label.offsetH'=115;
                'page.width'=$layout.PageW;'page.height'=$layout.PageH}
    if ($LegendMode -ne 'Linked') { $expected['RuleTop.x1']=$layout.X; $expected['RuleTop.y1']=$layout.Y }
    foreach ($k in $expected.GetEnumerator()) {
        if ([math]::Abs($o.LTVar($k.Key)-$k.Value) -gt .003) { throw "图例或坐标位置变化：$($k.Key) $($o.LTVar($k.Key))" }
    }
    foreach ($n in $labels.Keys) {
        Invoke-Lab "string current$=$n.text$;"
        if ($o.LTStr('current').Replace("`r","") -cne $labels[$n].Replace("`r","")) { throw "标签未保留：$n" }
        if (!$o.LTVar("$n.show")) { throw "标签隐藏：$n" }
    }
    foreach ($key in $axes.Keys) {
        if ([math]::Abs($o.LTVar("layer.$key")-$axes[$key]) -gt 0.01) {
            throw "坐标或相机回读不符：$key"
        }
    }
    foreach ($power in $Powers) {
        $pairs=$groups[$power]
        $grid=$grids[$power]
        $m=$o.GetMatrix("Band$power")
        $raw=$o.GetWorksheet("[Thermal]Raw$power",0,0,-1,-1,0)
        $mesh=$o.GetWorksheet("[Thermal]Grid$power",0,0,-1,-1,0)
        if ($mesh.GetLength(0) -ne 7*$pairs.Count) {throw '网格行数异常'}
        if ($m.GetLength(0) -ne 7 -or $m.GetLength(1) -ne $grid.Matrix.GetLength(1)) { throw '矩阵大小不符' }
        foreach ($j in 1,2) {
            $a=$o.GetWorksheet("[Thermal]P$($power)S$j",0,0,-1,-1,0)
            if ($a.GetLength(0) -ne $pairs.Count) { throw "记录数不符：$power W" }
            for ($i=1;$i -le $pairs.Count;$i++) {
                $r=$pairs[$i-1]
                $col=[int](($r[0]-$grid.Start)/$grid.Step)
                $z=$m[($m.GetLowerBound(0)+(2-$j)*6),($m.GetLowerBound(1)+$col)]
                if ($a[$i,1] -ne $r[0] -or $a[$i,2] -ne $j -or $a[$i,3] -ne $r[$j] -or
                    $raw[$i,1] -ne $r[0] -or $raw[$i,($j+1)] -ne $r[$j] -or
                    [math]::Abs($raw[$i,4]-($r[1]-$r[2])) -gt 1e-7 -or
                    ![double]::IsFinite($z) -or [math]::Abs($z-$r[$j]) -gt .0002) {
                    throw "温度记录或矩阵边界不符：$power W 序列 $j 第 $i 行"
                }
            }
        }
    }
}

function Test-LinkedKey($info) {
    $layer=$o.FindGraphLayer('[Graph1]1')
    $ids=@(foreach ($obj in $layer.GraphObjects) { $obj.Name })
    if (@($ids | Where-Object {$_ -eq 'Legend'}).Count -ne 1 -or 'BMP' -in $ids -or $layer.DataPlots.Count -lt 6) {
        throw '关联图例或绘图项缺失。'
    }
    $x=$o.LTVar('Legend.left'); $y=$o.LTVar('Legend.top')
    if ([math]::Abs($x-$info.Bounds.X*$layout.PageW) -gt 3 -or [math]::Abs($y-$info.Bounds.Y*$layout.PageH) -gt 3) {
        throw '重开后图例位置发生变化。'
    }
    # Edit and shift only in the disposable reopened session. Restore before exporting.
    Invoke-Lab 'Legend.text$="Verify text";Legend.left=Legend.left+40;doc -uw;string vtext$=Legend.text$;'
    if ($o.LTStr('vtext') -cne 'Verify text' -or [math]::Abs($o.LTVar('Legend.left')-$x-40) -gt 2) {throw '原生图例改字或平移失败'}
    $o.LTStr('restorekey')=$labels.Legend
    Invoke-Lab "Legend.text$=restorekey$;Legend.left=$x;Legend.top=$y;doc -uw;vtext$=Legend.text$;"
    if ($o.LTStr('vtext').Replace("`r","") -cne $labels.Legend) {throw '图例文字恢复失败'}
    $info.MoveTest='Text and position changed and restored after reopening'
}
