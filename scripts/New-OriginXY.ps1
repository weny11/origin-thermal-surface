#requires -Version 7.0
# Optional shared-X starter. The Origin project retains the worksheet and native plots.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$OutputDir,
    [string]$X,[string[]]$Y,
    [ValidateSet('Line','Scatter','LineSymbol')][string]$Style='LineSymbol',
    [string]$XTitle,[string]$YTitle,
    [string[]]$Colors=@('#205C86','#C25336','#147D70','#85569B'),
    [scriptblock]$Customize,
    [ValidateRange(0,12)][int]$AdditionalWindows=0,
    [switch]$CheckOnly
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/ThermalData.ps1"
. "$PSScriptRoot/OriginGraph.ps1"
$path=(Get-Item -LiteralPath $Source).FullName
$csvHash=(Get-FileHash -LiteralPath $path).Hash
$rows=@(Import-Csv -LiteralPath $path -Encoding utf8)
if (!$rows.Count) { throw '请使用带列名的非空 CSV。' }
$fields=@($rows[0].PSObject.Properties.Name)
if (!$X) { $X=$fields[0] }
if (!$Y) { $Y=@($fields | Where-Object {$_ -ne $X}) }
$columns=@($X)+@($Y)
if (!$Y.Count -or ($columns | Sort-Object -Unique).Count -ne $columns.Count) {throw '请选择一个 X 和至少一个不同的 Y。'}
foreach ($key in $columns) { if ($key -notin $fields) {throw "找不到列 $key"} }
if (!$Colors.Count) {throw '请提供曲线色。'}
$inks=@(foreach ($hex in $Colors) {'color('+((Convert-OriginRgb $hex) -join ',')+')'})
$values=[double[,]]::new($rows.Count,$columns.Count)
for ($i=0;$i -lt $rows.Count;$i++) {
    for ($j=0;$j -lt $columns.Count;$j++) {
        $values[$i,$j]=Convert-ThermalNumber $rows[$i].($columns[$j]) "第 $($i+1) 行 $($columns[$j])"
    }
}
if ($CheckOnly) {return [pscustomobject]@{X=$X;Y=$Y;Rows=$rows.Count;SourceSHA256=$csvHash}}
if (!$OutputDir) { $OutputDir=Join-Path (Split-Path $path) ([IO.Path]::GetFileNameWithoutExtension($path)+'-Origin') }
if (!$XTitle) { $XTitle=$X }
if (!$YTitle -and $Y.Count -eq 1) { $YTitle=$Y[0] }
if (Test-Path -LiteralPath $OutputDir) { $OutputDir=Join-Path $OutputDir ('XY-'+[guid]::NewGuid().ToString('N').Substring(0,10)) }
$root=(New-Item -ItemType Directory -Path $OutputDir).FullName
$project=Join-Path $root 'Figure.opju'
$plotCode=@{Line=200;Scatter=201;LineSymbol=202}[$Style]
$o=New-OriginSession
try {
    if (!$o.NewProject()) {throw '新建 Origin 工程失败。'}
    $null=Get-OriginBudget $o (2+$AdditionalWindows)
    $book=$o.CreatePage(2,'Data','Origin',2)
    if (!$book -or !$o.PutWorksheet($book,$values,0,0)) { throw '写入原始数据失败。' }
    for ($k=0;$k -lt $columns.Count;$k++) {
        $o.LTStr('columntext')=$columns[$k]
        Invoke-Lab ('wks.col'+($k+1)+'.lname$=columntext$;')
    }
    $chart=$o.CreatePage(3,'Figure','Origin',2)
    if (!$chart) {throw '新建图页失败。'}
    for ($k=0;$k -lt $Y.Count;$k++) {
        $ix=$k+1; $ink=$inks[$k%$inks.Count]
        Invoke-Lab "plotxy iy:=[$book]1!(1,$($ix+1)) plot:=$plotCode ogl:=<active>;"
        Invoke-Lab "layer.plot=$ix;set %C -c $ink;"
        if ($Style -ne 'Scatter') {Invoke-Lab "set %C -cl $ink;set %C -w 1500;"}
        if ($Style -ne 'Line') {Invoke-Lab "set %C -k $(1+$ix%5);set %C -z 8;"}
    }
    Invoke-Lab 'layer -a;'
    foreach ($axis in 'x','y') {Invoke-Lab "layer.$axis.label.font=font(Times New Roman);layer.$axis.label.pt=17;layer.$axis.showaxes=1;"}
    $o.LTStr('xtext')=$XTitle
    $o.LTStr('ytext')=[string]$YTitle
    Invoke-Lab 'xb.text$=xtext$;yl.text$=ytext$;xb.font=font(Times New Roman);yl.font=font(Times New Roman);xb.fsize=21;yl.fsize=21;'
    $legendRows=foreach ($k in 1..$Y.Count) { "\l($k) "+$Y[$k-1] }
    $o.LTStr('xykey')=$legendRows -join '      '
    $null=$o.Execute('label -r legend;')
    Invoke-Lab 'label -n Legend Key;Legend.text$=xykey$;Legend.attach=1;'
    Invoke-Lab 'Legend.font=font(Times New Roman);Legend.fsize=16;doc -uw;'
    if ($o.LTVar('Legend.width') -gt $o.LTVar('page.width')*.93) {
        $o.LTStr('xykey')=$legendRows -join [char]10
        Invoke-Lab 'Legend.text$=xykey$;doc -uw;'
    }
    $space=100*$o.LTVar('Legend.height')/$o.LTVar('page.height')+8
    if ($space -gt 45) {throw '图例过高，建议缩短列名或拆分图页。'}
    Invoke-Lab "layer.unit=1;layer.left=17;layer.width=76;layer.top=$([int]$space);layer.height=$([int](80-$space));"
    Invoke-Lab 'legend.left=(page.width-legend.width)/2;legend.top=page.height*0.025;doc -uw;'
    if ($Customize) { $null=& $Customize $o }
    $null=Get-OriginBudget $o
    if (!$o.Save($project)) {throw '保存 Figure.opju 失败。'}
} finally {try {$null=$o.Exit()} finally {[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($o)}}
$verify={
    param($app)
    $read=$app.GetWorksheet($book,0,0,-1,-1,0)
    if ($read.GetLength(0) -ne $values.GetLength(0) -or $read.GetLength(1) -ne $values.GetLength(1)) {throw '保存后数据维度变化。'}
    for ($r=0;$r -lt $values.GetLength(0);$r++) {
        for ($c=0;$c -lt $values.GetLength(1);$c++) {
            if ($read[($r+$read.GetLowerBound(0)),($c+$read.GetLowerBound(1))] -ne $values[$r,$c]) {throw '保存后数据不一致。'}
        }
    }
    if ($app.FindGraphLayer("[$chart]1").DataPlots.Count -lt $Y.Count) {throw '重开后曲线数量不足。'}
}.GetNewClosure()
$result=& "$PSScriptRoot/Export-OriginProject.ps1" -Source $project -OutputDir "$root/Proof" -Graph $chart -Verify $verify
if ((Get-FileHash -LiteralPath $path).Hash -ne $csvHash) {throw 'CSV 在绘图过程中有变动。'}
[ordered]@{SourceSHA256=$csvHash;Columns=$columns;Rows=$rows.Count;Style=$Style;Colors=$Colors;Customized=[bool]$Customize} |
    ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$root/Input.json" -Encoding utf8
$result
