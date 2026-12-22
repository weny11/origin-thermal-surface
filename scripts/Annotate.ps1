param([Parameter(Mandatory)][string]$OutputDir)
Add-Type -AssemblyName System.Drawing
$dir=(Resolve-Path $OutputDir).Path
$src=[Drawing.Image]::FromFile("$dir\Base.png")
$img=[Drawing.Bitmap]::new(3200,2400)
$g=[Drawing.Graphics]::FromImage($img)
$g.Clear([Drawing.Color]::White)
$g.ScaleTransform(4,4)
$g.SmoothingMode='AntiAlias'
$g.TextRenderingHint='AntiAliasGridFit'
$g.DrawImage($src,0,0,780,597)
$red='#b73728';$blue='#204b8e';$ink='#203444';$gray='#556879';$teal='#147e84'
function InkBrush($c){[Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($c))}
function Note($x,$y,$s,$sz=12,$c=$ink,$angle=0,$family='Microsoft YaHei'){
 $style=if($sz -ge 15){'Bold'}else{'Regular'}
 $f=[Drawing.Font]::new($family,$sz,[Drawing.FontStyle]$style,[Drawing.GraphicsUnit]::Pixel)
 $b=InkBrush $c
 $state=$g.Save();$g.TranslateTransform($x,$y);$g.RotateTransform($angle)
 $g.DrawString($s,$f,$b,[single]0,[single]0)
 $g.Restore($state);$f.Dispose();$b.Dispose()
}
function Stroke($x,$y,$xx,$yy,$c=$gray,$w=1,$arr=$false){
 $pen=[Drawing.Pen]::new([Drawing.ColorTranslator]::FromHtml($c),$w)
 if($arr){$pen.CustomEndCap=[Drawing.Drawing2D.AdjustableArrowCap]::new(5,6)}
 $g.DrawLine($pen,[single]$x,[single]$y,[single]$xx,[single]$yy);$pen.Dispose()
}
function Dot($x,$y,$c,$r=3){$b=InkBrush $c;$g.FillEllipse($b,[single]($x-$r),[single]($y-$r),[single](2*$r),[single](2*$r));$b.Dispose()}
$g.FillRectangle([Drawing.Brushes]::White,100,444,15,14)
Note 103 442 '0' 14 $ink 0 'Times New Roman'
Note 13 7 '200 W 快速加热' 16 $red
Note 13 31 '23 s   ·   ΔT = 8.0 °C' 12
Stroke 124 49 179 149 $ink 1.2 $true
Note 387 5 '目标温度 Target: 180 °C' 15
Stroke 466 30 445 81 $ink 1.2 $true
Note 612 99 '60 W 缓慢加热' 16 $blue
Note 612 123 '87 s   ·   ΔT = 18.0 °C'
Stroke 612 145 435 194 $ink 1.2 $true
Note 27 304 '温度' 13 $ink -90
Note 239 514 '时间' 12 $ink 14
Note 548 492 '归一化位置' 12 $ink -55
Stroke 614 165 781 165 '#bac6ce'
Note 613 172 '测点 1   ·   T₁  (x/L = 0)'
$g.FillRectangle([Drawing.Brushes]::Black,617,196,7,7)
Note 629 190 '200 W'
$g.FillPolygon((InkBrush $blue),[Drawing.Point[]]@([Drawing.Point]::new(701,203),[Drawing.Point]::new(706,194),[Drawing.Point]::new(711,203)))
Note 714 190 '60 W'
Note 613 212 '测点 2   ·   T₂  (x/L = 1)'
Dot 620 240 $red 4
Dot 706 240 $teal 4
Note 629 231 '200 W'
Note 714 231 '60 W'
Stroke 614 256 781 256 '#bac6ce'
Note 612 266 '测点温差 ΔT = T₁ − T₂' 15
Note 610 289 '°C' 10
foreach($v in 0,25,50){
 $y=403-1.82*$v
 Stroke 636 $y 777 $y '#d5dde4' .65
 Note 615 ($y-8) "$v" 11
}
Stroke 636 312 636 403
Stroke 636 403 777 403
foreach($v in 0,30,60,90){Note (629+141*$v/90) 405 "$v" 10}
Note 682 420 'Time (s)' 11
foreach($w in 200,60){
 if($w -eq 200){$end=23;$r=3.353398;$peak=25.1;$c=$red}
 else{$end=87;$r=3.005592;$peak=44.5;$c=$blue}
 $px=636;$py=403
 for($i=1;$i -le 180;$i++){
 $u=$i*$r/180
 $x=636+141*$end*$i/180/90
 $y=403-1.82*$peak*$u*[math]::Exp(1-$u)
 Stroke $px $py $x $y $c 1.6
 $px=$x;$py=$y
 }
 Dot $px $py $c 2.5
 Dot (636+141*$end/90/$r) (403-1.82*$peak) $c 2.5
}
Note 688 296 '44.5 °C' 11 $blue
Note 655 338 '25.1 °C' 11 $red
Note 613 448 '200 W  ·  峰值 25.1 °C' 12 $red
Note 613 469 '60 W    ·  峰值 44.5 °C' 12 $blue
Note 613 497 '达标条件为 T₁ = 180 °C' 11 $gray
Stroke 20 548 780 548 '#b7c5ce'
Note 262 554 '两种加热功率下的温度演化与测点温差' 16
Note 196 578 '模拟数据  ·  底面色带仅作示意   /   Simulated response and schematic floor contours' 11 $gray
$img.SetResolution(400,400)
$img.Save("$dir\Annotated.png",[Drawing.Imaging.ImageFormat]::Png)
$g.Dispose();$src.Dispose();$img.Dispose()
