param([Parameter(Mandatory)][string]$OutputDir)
# Synthetic demo only. No measured temperature data.
$ErrorActionPreference='Stop'
$folder=(New-Item -ItemType Directory -Path $OutputDir -Force).FullName
if(Test-Path "$folder\ThermalDemo.opju"){throw 'Choose an empty destination'}
. "$PSScriptRoot/OriginSession.ps1"
$o=New-OriginSession
$o.Visible=1
function Run-Lab([string]$line){if(!$o.Execute($line)){Write-Output "Failed $line"}}
if(!$o.NewProject()){throw 'Origin startup failed'}
$null=Get-OriginBudget $o 10
$pal=[IO.File]::ReadAllBytes('F:\Software\origin2024\Palettes\Blue.PAL')
$ramp=@(@(112,104,211),@(102,168,246),@(111,226,225),@(178,237,177),@(255,235,132),@(255,174,112),@(238,118,96))
for($i=0;$i -lt 256;$i++){
 $p=$i/255*5.999
 $k=[int][math]::Floor($p)
 for($c=0;$c -lt 3;$c++){
 $pal[24+$i*4+$c]=[byte]($ramp[$k][$c]*(1-($p-$k))+$ramp[$k+1][$c]*($p-$k))
 }}
[IO.File]::WriteAllBytes("$folder\Thermal.pal",$pal)
function Get-Heat($power,$t,$v){
 if($power -eq 200){$end=23;$tau=5.6;$peak=25.1;$ratio=3.353398}
 else{$end=87;$tau=39;$peak=44.5;$ratio=3.005592}
 $u=$ratio*$t/$end
 $hot=15+165*(1-[math]::Exp(-$t/$tau))/(1-[math]::Exp(-$end/$tau))

 return $hot-$v*$peak*$u*[math]::Exp(1-$u)
}
foreach($power in 60,200,0){
 $end=if($power -eq 60){87}elseif($power -eq 200){23}else{90}
 $depth=1
 $name="Heat$power"
 $nx=if($power -eq 0){96}else{24}
 $ny=if($power -eq 0){36}elseif($power -eq 60){10}else{6}
 $m=[double[,]]::new(($ny+1),($nx+1))
 for($j=0;$j -le $ny;$j++){
 for($i=0;$i -le $nx;$i++){
 $t=$end*$i/$nx
 $v=$j/$ny
 if($power -eq 0){

 $z=30+80*($i/96)+12*$v+73*[math]::Exp(-[math]::Pow(($t-81)/24,2)-[math]::Pow(($v-.63)/.46,2))+142*[math]::Exp(-[math]::Pow(($t-14)/9,2)-[math]::Pow(($v-.42)/.48,2))
 $m[$j,$i]=$z/1000
 }else{
 $z=Get-Heat $power $t $v
 $m[$j,$i]=$z
 
 }
 }}
 foreach($book in $name){
 $null=$o.CreatePage(1,$book,'Origin',2)
 $o.PutMatrix($book,$m)
 Run-Lab "mdim cols:=$($nx+1) rows:=$($ny+1) x1:=0 x2:=$end y1:=0 y2:=$depth;"
 }
 Run-Lab 'wks.x.longname$="​";wks.y.longname$="​";wks.col1.lname$="​";'
 if($power -eq 60){Run-Lab 'plotm im:=<active> plot:=103 ogl:=<new template:=glCMAP>;'}
 else{Run-Lab 'plotm im:=<active> plot:=103 ogl:=[Graph1]1;'}
}
Run-Lab 'win -a Graph1; layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;label -r legend;'
Run-Lab 'label -r SPECTRUM1;layer.camera.azimuth=297;layer.camera.inclination=21;'
foreach($k in 0,1,2,3){
 $end=@(23,23,87,87)[$k]

 $name=$o.CreatePage(2,"Edge$k",'Origin',2)
 $data=[double[,]]::new(13,3)
 for($i=0;$i -le 12;$i++){
 $t=$end*$i/12
 $data[$i,0]=$t
 $data[$i,1]=@(0,1,0,1)[$k]
 $data[$i,2]=(Get-Heat @(200,200,60,60)[$k] $t @(0,1,0,1)[$k])+0
 }
 $o.PutWorksheet($name,$data,0,0)
 Run-Lab 'wks.col3.type=6;'

}
Run-Lab 'win -a Graph1;label -r legend;layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;'
foreach($k in 0,1,2,3){
 $ds="Edge${k}_C"
 $color=@('1','color(200,49,46)','color(32,75,142)','color(20,126,132)')[$k]
 $symbol=@(1,2,4,2)[$k]
 foreach($cmd in "-i240 $ds"){Run-Lab "layer $cmd;"}
 foreach($opt in '-lo 0','-lv 0','-lh 0',"-c $color","-k $symbol",'-z 9','-l 1','-w 1700'){Run-Lab "set $ds $opt;"}
}
Run-Lab 'label -r legend;layer.z.to=200;layer.x.to=90;doc -uw;'
$mesh=$o.CreatePage(2,'TargetGrid','Origin',2)
$grid=[double[,]]::new(100,3)
$row=0
foreach($axis in 0,1){
 $count=if($axis -eq 0){30}else{18}
 for($i=0;$i -le $count;$i++){
 foreach($j in 0,1){
 $grid[$row,$axis]=$i/$count
 $grid[$row,(1-$axis)]=($j+$i)%2
 $grid[$row,0]*=90
 $grid[$row,2]=180
 $row++
 }}}
$o.PutWorksheet($mesh,$grid,0,0)
Run-Lab 'wks.col3.type=6;win -a Graph1;layer -i240 TargetGrid_C;'
foreach($opt in '-lo 0','-lv 0','-lh 0','-c color(153,159,164)','-k 0','-z 0.1','-l 1','-w 510','-d 2'){Run-Lab "set TargetGrid_C $opt;"}
Run-Lab 'label -r legend;doc -uw;'
foreach($power in 60,200){
 $end=if($power -eq 60){87}else{23}
 $depth=1
 $ny=if($power -eq 60){5}else{3}
 $points=[Collections.Generic.List[object]]::new()
 for($j=0;$j -le $ny;$j++){
 for($i=0;$i -le 24;$i++){
 $t=if($j%2){$end*(24-$i)/24}else{$end*$i/24}
 $v=$j/$ny
 $points.Add(@($t,($v*$depth),((Get-Heat $power $t $v)+.38)))
 }}
 for($i=0;$i -le 12;$i++){
 for($j=0;$j -le $ny;$j++){
 $v=if($i%2){$j/$ny}else{1-$j/$ny}
 $t=$i*$end/12
 $points.Add(@($t,($v*$depth),((Get-Heat $power $t $v)+.38)))
 }}
 $arr=[double[,]]::new($points.Count,3)
 for($k=0;$k -lt $points.Count;$k++){for($c=0;$c -lt 3;$c++){$arr[$k,$c]=$points[$k][$c]}}
 $book=$o.CreatePage(2,"Grid$power",'Origin',2)
 $o.PutWorksheet($book,$arr,0,0)
 $ds=$book+'_C'
 Run-Lab "wks.col3.type=6;win -a Graph1;layer -i240 $ds;"
 foreach($opt in '-lo 0','-lv 0','-lh 0','-c color(117,122,129)','-k 0','-z 0.1','-l 1','-w 850'){Run-Lab "set $ds $opt;"}
}
foreach($pass in 1,2){
 foreach($i in 1,2,3){
 Run-Lab "layer.plot=$i;"
 Run-Lab "set %C -cpal $folder\Thermal.pal;"
 if($i -eq 3){Run-Lab 'set %C -b3m 0;'}else{Run-Lab 'set %C -b3m 0;'}
 }
}
for($i=24;$i -lt 1048;$i++){if(($i%4) -ne 3){$pal[$i]=[byte]($pal[$i]*.55+114)}}
[IO.File]::WriteAllBytes("$folder\Floor.pal",$pal)
Run-Lab "layer.plot=3;set %C -cpal $folder\Floor.pal;"
Run-Lab 'label -r legend;layer.x.inc=10;layer.y.inc=0.25;layer.z.inc=50;layer.plot=1;'
Run-Lab 'layer.unit=1;layer.left=0;layer.top=8;layer.width=90;layer.height=82;layer.maxpts=0;layer.z.to=200;layer.y.inc=0.5;layer.x.inc=10;layer.z.inc=50;'
foreach($a in 'x','y','z'){Run-Lab "layer.$a.showlabels=1;layer.$a.showlabel=1;layer.$a.label.pt=17;layer.$a.label.font=font(Times New Roman);layer.$a.minorticks=0;"}
Run-Lab 'xb.text$="Time (s)";yl.text$="Position x/L";zf.text$="Temperature (°C)";'
foreach($a in 'xb','yl','zf'){Run-Lab "$a.show=1;$a.fsize=20;$a.font=font(Times New Roman);"}
function Add-Note($n,$x,$y,$size,$txt,$color){
 Run-Lab "label -n $n note;"
 Run-Lab ($n+'.text$="'+$txt+'";')
 Run-Lab "$n.attach=1;$n.font=font(Times New Roman);$n.fsize=$size;$n.color=$color;$n.left=page.width*$x;$n.top=page.height*$y;"
}
$o.Execute("expGraph type:=png path:=""$folder"" filename:=Base overwrite:=replace;")
Add-Note Fast .014 .02 17 '\b(200 W)    23 s' 'color(176,54,39)'
Add-Note Slow .786 .23 17 '\b(60 W)    87 s' 'color(32,75,142)'
Add-Note Target .61 .018 16 'Target plane   180 °C' 'color(71,80,89)'
Add-Note Profile .786 .27 14 'ΔT at 87 s   18.0 °C%(CRLF)Peak ΔT      44.5 °C' 1
Add-Note Rapid .014 .06 14 'ΔT at 23 s   8.0 °C%(CRLF)Peak ΔT    25.1 °C' 1
Add-Note Keynote .786 .49 15 'x/L = 0    T\-(1)%(CRLF)x/L = 1    T\-(2)%(CRLF)ΔT = T\-(1) − T\-(2)' 1
Add-Note Footnote .145 .933 15 'Simulated heating    /    T\-(1) = 180 °C at target    /    Schematic floor contours' 'color(71,80,89)'
Run-Lab 'doc -uw;'
$o.Execute("expGraph type:=png path:=`"$folder`" filename:=ThermalDemo overwrite:=replace;")
$null=Get-OriginBudget $o
if(!$o.Save("$folder\ThermalDemo.opju")){throw 'Origin save failed'}
$o.Exit()







