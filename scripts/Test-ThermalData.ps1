#requires -Version 7.0
# Offline smoke tests. Does not start Origin.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/ThermalData.ps1"
$csv=Join-Path ([IO.Path]::GetTempPath()) ('CheckThermal'+[guid]::NewGuid().ToString('N')+'.csv')
function Confirm-Rejection($content,$match) {
    Set-Content -LiteralPath $csv -Value $content
    try { $null=Read-ThermalPairs $csv Book1 @(60,200) '' }
    catch { if ($_.Exception.Message -notmatch $match) { throw }; return }
    throw "未拒绝无效输入 $match"
}
try {
    $long=@('Power_W,Time_s,T1_C,T2_C','50,1.1,60,60','75,0,60,60','50,1.25,78,73','50,1.3,80,77','75,1,96,80')
    Set-Content -LiteralPath $csv -Value $long
    $result=& "$PSScriptRoot/Build-ThermalSurface.ps1" -Source $csv -Powers 50,75 -CheckOnly
    if ($result.Count -ne 2 -or $result[0].PeakTime_s -ne 1.25 -or $result[1].Peak_T1_minus_T2_C -ne 16) { throw '峰值计算错误' }
    $g=Read-ThermalPairs $csv Book1 @(50,75) ''
    $grid=New-ThermalGrid $g[50]
    if ($grid.Step -ne .01 -or $grid.Matrix[0,15] -ne 73 -or $grid.Matrix[6,15] -ne 78 -or
        $grid.Matrix[3,15] -ne 75.5 -or [math]::Abs($grid.Matrix[6,5]-66) -gt 1e-7) { throw '插值错误' }
    $first='0,60,0,60,0,60,0,60'
    $second='1,80,1,70,1,90,1,85'
    Set-Content -LiteralPath $csv -Value @($first,$second,'2,92,2,82,,,,')
    $g=Read-ThermalPairs $csv Book1 @(60,200) ''
    if ($g[60].Count -ne 3 -or $g[200].Count -ne 2) { throw '尾部空白判定错误' }
    Confirm-Rejection @($first,$first) '严格递增'
    Confirm-Rejection @($first,'1,61,2,60,1,80,1,75') '不一致'
    Confirm-Rejection @($first,'1,61,1,,1,80,1,75') '缺失'
    Confirm-Rejection @($first,'1,61,1,NaN,1,80,1,75') '缺失'
    Confirm-Rejection @($first,',,,,1,80,1,75',$second) '中间空行'
    Confirm-Rejection @($first,'1,2,3,4') '8 列'
    'PASS: two layouts, interpolation, peak timing, unequal lengths and invalid inputs'
} finally {
    if (Test-Path -LiteralPath $csv) { Remove-Item -LiteralPath $csv }
}
