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
$null=Get-OriginBudget $o 7
foreach($power in 60,200){
 $end=if($power -eq 60){87}else{23}
 $tau=if($power -eq 60){42}else{6.5}
 $lag=if($power -eq 60){78}else{9.5}
 $depth=if($power -eq 60){1}else{0.46}
 $name="Heat$power"
 $name=$o.CreatePage(1,$name,'Origin',2)
 Write-Output $name
 $m=[double[,]]::new(13,25)
 for($j=0;$j -le 12;$j++){
 for($i=0;$i -le 24;$i++){
 $t=$end*$i/24
 $m[$j,$i]=15+190*(1-[math]::Exp(-$t/$tau))*(1-$j/12)+190*(1-[math]::Exp(-$t/$lag))*$j/12
 }}
 $o.PutMatrix($name,$m)
 Run-Lab "mdim cols:=25 rows:=13 x1:=0 x2:=$end y1:=0 y2:=$depth;"
 if($power -eq 60){Run-Lab 'plotm im:=<active> plot:=103 ogl:=<new template:=glCMAP>;'}
 else{Run-Lab 'plotm im:=<active> plot:=103 ogl:=[Graph1]1;'}
}
Run-Lab 'win -a Graph1; layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;layer.x.showlabels=0;layer.y.showlabels=0;layer.z.showlabels=0;label -r xb;label -r yl;label -r zf;label -r legend;'
Run-Lab 'label -r SPECTRUM1;layer.camera.azimuth=296;layer.camera.inclination=17;'
foreach($k in 0,1,2){
 $end=@(23,23,87)[$k]
 $tau=@(6.5,9.5,42)[$k]
 $name=$o.CreatePage(2,"Edge$k",'Origin',2)
 $data=[double[,]]::new(13,3)
 for($i=0;$i -le 12;$i++){
 $t=$end*$i/12
 $data[$i,0]=$t
 $data[$i,1]=@(.0,0.46,.0)[$k]
 $data[$i,2]=15+190*(1-[math]::Exp(-$t/$tau))
 }
 $o.PutWorksheet($name,$data,0,0)
 Run-Lab 'wks.col3.type=6;'

}
Run-Lab 'win -a Graph1;label -r legend;layer.x.from=0;layer.x.to=90;layer.y.from=0;layer.y.to=1;layer.z.from=0;layer.z.to=220;'
foreach($k in 0,1,2){
 $ds="Edge${k}_C"
 $color=@(1,2,4)[$k]
 $symbol=@(1,2,4)[$k]
 foreach($cmd in "-i240 $ds"){Run-Lab "layer $cmd;"}
 foreach($opt in '-lo 0','-lv 0','-lh 0',"-c $color","-k $symbol",'-z 7','-l 1','-w 1200'){Run-Lab "set $ds $opt;"}
}
Run-Lab 'label -r legend;layer.z.to=210;layer.x.to=90;doc -uw;'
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
foreach($opt in '-lo 0','-lv 0','-lh 0','-c 20','-k 0','-z 0','-l 1','-w 350','-d 2'){Run-Lab "set TargetGrid_C $opt;"}
Run-Lab 'label -r legend;doc -uw;'
$o.Execute("expGraph type:=png path:=`"$folder`" filename:=ThermalDemo overwrite:=replace;")
$null=Get-OriginBudget $o
if(!$o.Save("$folder\ThermalDemo.opju")){throw 'Origin save failed'}
$o.Exit()
