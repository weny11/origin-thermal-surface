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
$null=Get-OriginBudget $o 9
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
 if($power -eq 200){$hot=15+181*(1-[math]::Exp(-$t/5.4));$cold=15+174*(1-[math]::Exp(-$t/7.5))}
 else{$hot=15+184*(1-[math]::Exp(-$t/38));$cold=15+153*(1-[math]::Exp(-$t/54))}
 if($power -eq 200){return $hot*(1-$v)+$cold*$v}
 return $cold*(1-$v)+$hot*$v
}
foreach($power in 60,200,0){
 $end=if($power -eq 60){87}elseif($power -eq 200){23}else{90}
 $depth=if($power -eq 200){0.39}else{1}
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
Run-Lab 'win -a Graph1; layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;layer.x.showlabels=0;layer.y.showlabels=0;layer.z.showlabels=0;label -r xb;label -r yl;label -r zf;label -r legend;'
Run-Lab 'label -r SPECTRUM1;layer.camera.azimuth=297;layer.camera.inclination=18;'
foreach($k in 0,1,2){
 $end=@(23,23,87)[$k]
 $tau=@(6.5,9.5,42)[$k]
 $name=$o.CreatePage(2,"Edge$k",'Origin',2)
 $data=[double[,]]::new(13,3)
 for($i=0;$i -le 12;$i++){
 $t=$end*$i/12
 $data[$i,0]=$t
 $data[$i,1]=@(.0,0.39,.0)[$k]
 $data[$i,2]=(Get-Heat @(200,200,60)[$k] $t @(0,1,0)[$k])+.5
 }
 $o.PutWorksheet($name,$data,0,0)
 Run-Lab 'wks.col3.type=6;'

}
Run-Lab 'win -a Graph1;label -r legend;layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;'
foreach($k in 0,1,2){
 $ds="Edge${k}_C"
 $color=@('1','color(200,49,46)','color(32,75,142)')[$k]
 $symbol=@(1,2,4)[$k]
 foreach($cmd in "-i240 $ds"){Run-Lab "layer $cmd;"}
 foreach($opt in '-lo 0','-lv 0','-lh 0',"-c $color","-k $symbol",'-z 9','-l 1','-w 1200'){Run-Lab "set $ds $opt;"}
}
Run-Lab 'label -r legend;layer.z.to=213;layer.x.to=90;doc -uw;'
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
foreach($opt in '-lo 0','-lv 0','-lh 0','-c color(105,111,119)','-k 0','-z 0.1','-l 1','-w 580','-d 2'){Run-Lab "set TargetGrid_C $opt;"}
Run-Lab 'label -r legend;doc -uw;'
foreach($power in 60,200){
 $end=if($power -eq 60){87}else{23}
 $depth=if($power -eq 60){1}else{0.39}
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
 foreach($opt in '-lo 0','-lv 0','-lh 0','-c color(95,101,111)','-k 0','-z 0.1','-l 1','-w 850'){Run-Lab "set $ds $opt;"}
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
$o.Execute("expGraph type:=png path:=`"$folder`" filename:=ThermalDemo overwrite:=replace;")
$null=Get-OriginBudget $o
if(!$o.Save("$folder\ThermalDemo.opju")){throw 'Origin save failed'}
$o.Exit()


