function Invoke-Lab([string]$s) {
    if (!$o.Execute($s)) { throw "Origin 执行失败：$s" }
}
function Write-OriginGraph($type,$basename) {
    Invoke-Lab "expGraph type:=$type path:=""$work"" filename:=$basename overwrite:=replace;"
    $file=Join-Path $work "$basename.$type"
    if (!(Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -lt 1024) {
        throw "Origin 未导出有效文件 $file"
    }
}
function Add-ThermalSheet($sheet,$values) {
    Invoke-Lab 'win -a Thermal;'
    if (!$datasets.Count) {Invoke-Lab ('wks.name$="'+$sheet+'";')}
    else { Invoke-Lab "newsheet name:=$sheet cols:=$($values.GetLength(1));" }
    Invoke-Lab 'string thermalName$=wks.name$;'
    if ($o.LTStr('thermalName') -cne $sheet -or !$o.PutWorksheet("[Thermal]$sheet",$values,0,0)) {
        throw "无法写入 Thermal 工作表 $sheet"
    }
    $ix=[int]$o.LTVar('page.active')
    $datasets[$sheet]=if ($ix -eq 1) {'Thermal_C'} else {"Thermal_C@$ix"}
}
function Add-TemperaturePlots {
    $datasets=@{}
    if ($o.CreatePage(2,'Thermal','Origin',2) -ne 'Thermal') {throw '无法创建温度数据工作簿'}
    foreach ($power in $Powers) {
        $pairs=$groups[$power]
        $n=$pairs.Count
        $g=$grids[$power]
        $cols=$g.Matrix.GetLength(1)
        $book=$o.CreatePage(1,"Band$power",'Origin',2)
        if (!$o.PutMatrix($book,$g.Matrix)) { throw '写入温度矩阵失败' }
        Invoke-Lab "mdim cols:=$cols rows:=7 x1:=$($g.Start) x2:=$($g.End) y1:=2 y2:=1;"
        if ($power -eq $Powers[0]) {
            Invoke-Lab 'plotm im:=<active> plot:=103 ogl:=<new template:=glCMAP>;'
        } else {
            Invoke-Lab 'plotm im:=<active> plot:=103 ogl:=[Graph1]1;'
        }
        $d=[double[,]]::new($n,4)
        foreach($j in 1,2){
            $xyz=[double[,]]::new($n,3)
            for($i=0;$i -lt $n;$i++){
                $xyz[$i,0]=$pairs[$i][0];$xyz[$i,1]=$j;$xyz[$i,2]=$pairs[$i][$j]
                $d[$i,0]=$pairs[$i][0];$d[$i,$j]=$pairs[$i][$j];$d[$i,3]=($pairs[$i][1]-$pairs[$i][2])
            }
            Add-ThermalSheet "P$($power)S$j" $xyz
            Invoke-Lab 'wks.col3.type=6;wks.col1.lname$="Time";wks.col2.lname$="Series";wks.col3.lname$="Temperature";'
        }
        Add-ThermalSheet "Raw$power" $d
        Invoke-Lab ('wks.col1.lname$="Time";wks.col1.unit$="s";wks.col2.lname$="'+$power+' W-1";wks.col3.lname$="'+$power+' W-2";wks.col4.lname$="Difference";')
        Invoke-Lab 'wks.col2.unit$="°C";wks.col3.unit$="°C";wks.col4.unit$="°C";'
    }
    Invoke-Lab 'win -a Graph1;layer.camera.azimuth=294;layer.camera.inclination=17;'
    $null=$o.Execute('label -r SPECTRUM1;')
    $col='color(20,109,118)','color(33,74,145)','1','color(205,59,56)'
    if ($SeriesColors) {
        $col=@(foreach ($hex in $SeriesColors) { 'color('+((Convert-OriginRgb $hex) -join ',')+')' })
    }
    foreach($k in 0,1,2,3){
        $ds=$datasets['P'+$Powers[[int][math]::Floor($k/2)]+'S'+(1+$k%2)]
        Invoke-Lab "layer -i240 $ds;"
        foreach($opt in '-lo 0','-lv 0','-lh 0',("-c "+$col[$k]),("-cl "+$col[$k]),("-k "+@(5,4,1,2)[$k]),'-z 11','-l 1','-w 1700'){Invoke-Lab "set $ds $opt;"}
    }
    foreach($power in $Powers){
        $a=$o.GetWorksheet("[Thermal]Raw$power",0,0,-1,-1,0)
        $n=$a.GetLength(0)
        $points=[Collections.Generic.List[object]]::new()
        foreach($j in 1..5){
            for($k=1;$k -le $n;$k++){
                $i=if($j%2){$k}else{$n+1-$k}
                $points.Add(@($a[$i,1],(2-$j/6),($a[$i,3]+($a[$i,2]-$a[$i,3])*$j/6+$lift)))
            }
        }
        for($i=$n;$i -ge 1;$i--){
            foreach($j in 0,1){
                $ix=if(($n-$i+$j+1)%2){2}else{3}
                $points.Add(@($a[$i,1],($ix-1),($a[$i,$ix]+$lift)))
            }
        }
        $arr=[double[,]]::new($points.Count,3)
        for($k=0;$k -lt $points.Count;$k++){for($c=0;$c -lt 3;$c++){$arr[$k,$c]=$points[$k][$c]}}
        Add-ThermalSheet "Grid$power" $arr
        $ds=$datasets["Grid$power"]
        Invoke-Lab "wks.col3.type=6;win -a Graph1;layer -i240 $ds;"
        foreach($opt in '-lo 0','-lv 0','-lh 0','-c color(105,109,119)','-k 0','-z 0.1','-l 1','-w 680'){Invoke-Lab "set $ds $opt;"}
    }

    foreach ($i in 1,2) {
        Invoke-Lab "layer.plot=$i;set %C -cpal $work\Thermal.pal;set %C -b3m 0;"
    }
    Invoke-Lab "layer.maxpts=0;layer.x.from=0;layer.x.to=$xmax;layer.x.inc=$xtick;layer.y.from=2;layer.y.to=1;layer.y.inc=-1;layer.z.from=$zmin;layer.z.to=$zmax;layer.z.inc=$ztick;"
    $null=$o.Execute('label -r legend;')
    # Apply the layer theme before setting titles. No app-wide OpenGL flags.
    $gl=$o.FindGraphLayer('[Graph1]1')
    $theme=$gl.Theme
    $axis=$theme.Children.Item('Axis')
    $axis.Children.Item('RotateLabels').Value(0)=1
    $axis.Children.Item('XAxisLength').Value(0)=130
    $gl.Theme=$theme
    Invoke-Lab "page.kar=0;page.width=$($layout.PageW);page.height=$($layout.PageH);"
    Invoke-Lab "layer.unit=1;layer.left=$($layout.Left);layer.top=$($layout.Top);layer.width=$($layout.Width);layer.height=$($layout.Height);"
    # Leading/trailing blank lines add clearance while retaining native 3D titles.
    $o.LTStr('ttime')="`n\f:宋体(时间) (s)"
    $o.LTStr('ttemp')="\f:宋体(温度) (°C)`n`n"
    Invoke-Lab 'xb.text$=ttime$;yl.text$="              \f:宋体(温度序列)";zf.text$=ttemp$;'
    foreach ($a in 'x','y','z') { Invoke-Lab "layer.$a.label.pt=18;layer.$a.label.font=font(Times New Roman);layer.$a.minorticks=0;" }
    foreach ($a in 'xb','yl','zf') { Invoke-Lab "$a.show=1;$a.fsize=22;$a.font=font(Times New Roman);" }
    Invoke-Lab 'zf.rotate=90;xb.rotate=0;yl.rotate=0;'
    Invoke-Lab 'layer.x.label.offsetH=90;layer.x.label.offsetV=175;layer.z.label.offsetH=115;layer.z.label.offsetV=60;layer.y.label.offsetH=52;'
    if ($Callouts) {
        # In Origin 2024 XYZ scatter, form 7 is custom and index 0 follows the last sample.
        foreach ($p in $Powers) {
            $ds=$datasets["P$($p)S2"]
            $opts=if ($p -eq $Powers[1]) { '-qp 4','-qx -265','-qy 140' } else { '-qp 3','-qx 75','-qy -40' }
            foreach ($opt in (@('-q 1','-qm 7','-qmi 0','-qmie 1',"-qms $p W",'-qa 1','-qf font(Times New Roman)','-qs 21','-qc 1','-qw 1')+$opts)) {
                Invoke-Lab "set $ds $opt;"
            }
        }
    }
    Invoke-Lab 'doc -uw;'
}
function Get-SurfaceLayout($position,$scale) {
    $side=$position -in 'Left','Right'
    $pageW=if($side){9200}else{6432}
    $pageH=if($side){4350}else{4923}
    $left=if($position -eq 'Left'){32}elseif($side){0}else{5}
    $top=if($position -eq 'Top'){25}elseif($side){8}else{4}
    $width=if($side){68}else{94}
    $height=if($side){78}else{69}
    $w=2780*$scale/$pageW
    $h=915*$scale/$pageH
    $x=switch($position){'Left'{.17} 'Right'{.83} default{.5}}
    $y=switch($position){'Top'{.116} 'Bottom'{.88} default{.5}}
    [ordered]@{Position=$position;Scale=$scale;PageW=$pageW;PageH=$pageH
        Left=$left;Top=$top;Width=$width;Height=$height
        X=($x-$w/2);Y=($y-$h/2);W=$w;H=$h}
}
function Add-KeyEntry($n,$x,$y,$size,$txt) {
    $labels[$n]=$txt
    Invoke-Lab "label -n $n note;"
    Invoke-Lab ($n+'.text$="'+$txt+'";')
    Invoke-Lab "$n.attach=1;$n.font=font(Times New Roman);$n.fsize=$size;$n.color=color(21,41,53);"
    Invoke-Lab "$n.left=page.width*$x;$n.top=page.height*$y;"
}
function Add-PageLine($n,$u,$v,$x,$y,$color='color(21,41,53)',$weight=1.5) {
    Invoke-Lab "draw -n $n -w $weight -l {10,1.4,50,1.4};"
    Invoke-Lab "$n.attach=1;$n.x1=$u;$n.y1=$v;$n.x2=$x;$n.y2=$y;$n.color=$color;"
}
function Add-GraphKey {
    # Origin 2024 GL draws earlier page objects in front of later ones.
    foreach ($name in $checkNames) {
        Add-PageLine "Fix$name" .1 .1 .11 .1 'color(255,255,255)' 2.65
        Invoke-Lab "Fix$name.show=0;"
    }
    $x=$layout.X; $y=$layout.Y; $w=$layout.W; $h=$layout.H
    $size=[math]::Round(16*$layout.Scale,1)
    function Add-Cell($name,$u,$v,$content) {
        Add-KeyEntry $name ($x+$w*$u) ($y+$h*$v) $size $content
    }
    Add-Cell KeyHigh .039 .073 "$($Powers[1]) W"
    Add-Cell KeyLow .251 .073 "$($Powers[0]) W"
    Add-Cell KeyType .602 .073 '\f:宋体(温度序列)'
    Add-Cell RefHigh .053 .401 '\l(5)'
    Add-Cell RefLow .258 .401 '\l(3)'
    Add-Cell ValueHigh .053 .731 '\l(6)'
    Add-Cell ValueLow .258 .731 '\l(4)'
    Add-Cell RefText .474 .401 '1   \f:宋体(孔壁参考温度)'
    Add-Cell ValueText .474 .731 '2   P\-(1)\f:宋体(、)P\-(2) \f:宋体(平均温度)'
    Add-PageLine RuleTop $x $y ($x+$w) $y 'color(80,102,119)' 1
    Add-PageLine RuleMiddle $x ($y+.312*$h) ($x+$w) ($y+.312*$h) 'color(172,192,207)' 1
    Add-PageLine RuleEnd $x ($y+$h) ($x+$w) ($y+$h) 'color(80,102,119)' 1
    Invoke-Lab 'doc -uw;'
}

function Add-LinkedKey {
    # A single text object keeps the four sample references live when a series changes.
    $side=$layout.Position -in 'Left','Right'
    $lines=foreach ($k in 1,0) {
        $index=3+2*$k
        $power=$Powers[$k]
        $ref="\l($index) $power W  1 \f:宋体(孔壁参考温度)"
        $avg="\l($($index+1)) $power W  2 P\-(1)\f:宋体(、)P\-(2) \f:宋体(平均温度)"
        if ($side) { $ref; $avg } else { "$ref      $avg" }
    }
    $text=$lines -join [char]10
    $o.LTStr('linkedkey')=$text
    $size=[math]::Round(16*$layout.Scale,1)
    Invoke-Lab 'label -n Legend Key;Legend.text$=linkedkey$;Legend.attach=1;Legend.font=font(Times New Roman);'
    Invoke-Lab "Legend.fsize=$size;Legend.color=color(21,41,53);doc -uw;"
    $pw=$layout.PageW; $ph=$layout.PageH
    $cx=$layout.X+$layout.W/2; $cy=$layout.Y+$layout.H/2
    Invoke-Lab "Legend.left=$($pw*$cx)-Legend.width/2;Legend.top=$($ph*$cy)-Legend.height/2;doc -uw;"
    $labels.Legend=$text
    $bounds=[ordered]@{X=($o.LTVar('Legend.left')/$pw);Y=($o.LTVar('Legend.top')/$ph)
        W=($o.LTVar('Legend.width')/$pw);H=($o.LTVar('Legend.height')/$ph)}
    if ($bounds.W -le 0 -or $bounds.H -le 0) { throw '未能测得关联图例尺寸。' }
    [ordered]@{Mode='Linked';Object='Legend';Embedded=$false;Bounds=$bounds;PlotIndices=@(5,6,3,4)}
}

