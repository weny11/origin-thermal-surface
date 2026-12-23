#requires -Version 7.0
# Offline checks plus an optional save/reopen/edit test in a separate Origin instance.
param([switch]$WithOrigin,[string]$OutputDir=(Join-Path ([IO.Path]::GetTempPath()) 'OriginWorkflow'))
$ErrorActionPreference='Stop'
$dir=Join-Path $OutputDir ([guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $dir
$xy=Join-Path $PSScriptRoot 'New-OriginXY.ps1'
$proof=Join-Path $PSScriptRoot 'Compare-OriginProof.ps1'
$src=Join-Path $dir 'measurements.csv'
@('x,y,z','0,1,5','1,2,4','3,3,1') | Set-Content -LiteralPath $src -Encoding utf8
$check=& $xy -Source $src -Y z,y -CheckOnly
if ($check.Rows -ne 3 -or $check.X -ne 'x' -or ($check.Y -join ',') -ne 'z,y') {throw 'Column mapping failed'}
@('x,y','0,1','1,NaN') | Set-Content -LiteralPath "$dir/bad.csv" -Encoding utf8
try { & $xy -Source "$dir/bad.csv" -CheckOnly; throw 'Bad CSV accepted' }
catch { if ($_.Exception.Message -notlike '*有限数字*') {throw} }
. "$PSScriptRoot/ThermalData.ps1"
Assert-OriginBudget 11 1
Assert-OriginBudget 12 0
foreach ($used in 11,12,13) {
    try {Assert-OriginBudget $used (13-$used);throw 'Window overflow accepted'}
    catch {if ($_.Exception.Message -notlike '学习版*') {throw}}
}
New-ThermalPalette "$dir/Custom.pal" @('#003366','#FFFFFF','#882244')
$pal=[IO.File]::ReadAllBytes("$dir/Custom.pal")
if (($pal[24..26] -join ',') -ne '0,51,102' -or ($pal[1044..1046] -join ',') -ne '136,34,68') {throw 'Palette endpoints failed'}
Add-Type -AssemblyName System.Drawing
$bmp=[Drawing.Bitmap]::new(300,200)
$g=[Drawing.Graphics]::FromImage($bmp)
try {
    $g.Clear([Drawing.Color]::White)
    $bmp.Save("$dir/A.png",[Drawing.Imaging.ImageFormat]::Png)
    $g.FillRectangle([Drawing.Brushes]::Black,110,80,30,20)
    $bmp.Save("$dir/B.png",[Drawing.Imaging.ImageFormat]::Png)
} finally { $g.Dispose();$bmp.Dispose() }
$opts=@{ReferencePath="$dir/A.png";CandidatePath="$dir/B.png";OutputDirectory=$dir}
$delta=& $proof @opts -Review
$ignored=& $proof @opts -IgnoreBox '110,80,30,20'
if ($delta.changed -ne 600 -or $ignored.changed -ne 0 -or $ignored.compared -ne 59400 -or
    !(Test-Path -LiteralPath $delta.review)) {throw 'Visual comparison or masking failed'}
if ($WithOrigin) {
    $first=& $xy -Source $src -OutputDir "$dir/xy" -Style LineSymbol -XTitle Time -YTitle Value
    $edit={
        param($app)
        if (!$app.Execute('win -a Data;col(B)[2]=2.6;doc -uw;win -a Figure;layer.plot=1;set %C -c color(10,120,60);doc -uw;')) {
            throw 'Change failed'
        }
    }
    $verify={
        param($app)
        $a=$app.GetWorksheet('Data',0,0,-1,-1,0)
        if ($a[2,2] -ne 2.6 -or $app.FindGraphLayer('[Figure]1').DataPlots.Count -ne 2) {throw 'Edited data or curves lost'}
    }
    $second=& "$PSScriptRoot/Export-OriginProject.ps1" -Source $first.Project -Graph Figure -OutputDir "$dir/edit" -Edit $edit -Verify $verify
    if ($first.ProjectSHA256 -ne (Get-FileHash -LiteralPath $first.Project).Hash) {throw 'Source changed'}
    foreach ($report in $first,$second) {
        if ($report.WindowBudget.Used -ne 2 -or $report.WindowBudget.Remaining -ne 10) {throw 'XY window count mismatch'}
        if (!($report.Exports | Where-Object {$_.Pdf.Status -eq 'NoImagesDetected'})) {throw 'Review XY PDF'}
    }
    $diff=& $proof -ReferencePath "$($first.OutputDir)/Figure.png" -CandidatePath "$($second.OutputDir)/Figure.png" -OutputDirectory $dir
    if (!$diff.changed) {throw 'No visible change after edit'}
}
"PASS: CSV mapping, invalid data, palette, pixel counts, masks, HTML. Origin edit test: $WithOrigin. Artifacts: $dir"
