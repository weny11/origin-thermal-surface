#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$OutputDir,
    [string]$Worksheet='Book1',
    [int[]]$Powers=@(60,200),
    [ValidateSet('Bottom','Top','Left','Right')][string]$LegendPosition='Bottom',
    [ValidateRange(0.85,1.05)][double]$LegendScale=1,
    [ValidateSet('Movable','Editable','Linked')][string]$LegendMode='Linked',
    [switch]$Callouts,
    [switch]$CheckOnly,
    [switch]$NativeOnly,
    [switch]$DisableExportGuards,
    [string[]]$Palette,
    [string[]]$SeriesColors,
    [ValidateRange(1,2000)][double]$VectorWidthMm=165
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/ThermalData.ps1"
. "$PSScriptRoot/OriginGraph.ps1"
. "$PSScriptRoot/VerifyGraph.ps1"
. "$PSScriptRoot/VectorExport.ps1"
. "$PSScriptRoot/MovableLegend.ps1"
. "$PSScriptRoot/LegendProof.ps1"
$nativeName=if ($LegendMode -eq 'Movable') {'Surface-editable'} else {'Surface'}
$legendInfo=[ordered]@{Mode='Editable';Embedded=$false}
if ($SeriesColors -and $SeriesColors.Count -ne 4) {throw '请按低功率 1、2 和高功率 1、2 的顺序提供四个曲线色。'}
if ($Palette -and $Palette.Count -notin 2..256) {throw '渐变需要 2 至 256 个颜色。'}
foreach ($hex in (@($Palette)+@($SeriesColors))) { if ($null -ne $hex) { $null=Convert-OriginRgb $hex } }

if ($Powers.Count -ne 2 -or $Powers[0] -le 0 -or $Powers[0] -ge $Powers[1] -or $Powers[1] -gt 9999) {
    throw '请按低、高顺序提供两个正整数功率（W，最多四位）'
}
if (!$CheckOnly -and (!$OutputDir -or (Test-Path -LiteralPath $OutputDir))) {
    throw '请指定新的输出目录，不覆盖已有目录或文件'
}
$sourcePath=(Get-Item -LiteralPath $Source).FullName
$sourceHash=(Get-FileHash -LiteralPath $sourcePath).Hash
$work=(New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('OriginPlot'+[guid]::NewGuid().ToString('N')))).FullName
$previousCulture=[Threading.Thread]::CurrentThread.CurrentCulture
try {
    [Threading.Thread]::CurrentThread.CurrentCulture=[Globalization.CultureInfo]::InvariantCulture
    $groups=Read-ThermalPairs $sourcePath $Worksheet $Powers $work
    $grids=@{}
    $stats=foreach ($p in $Powers) {
        $pairs=$groups[$p]
        $grids[$p]=New-ThermalGrid $pairs
        $peak=$pairs | Sort-Object {$_[1]-$_[2]} -Descending | Select-Object -First 1
        [pscustomobject]@{Power_W=$p;Pairs=$pairs.Count;Start_s=$pairs[0][0];End_s=$pairs[-1][0]
            Step_s=$grids[$p].Step;Peak_T1_minus_T2_C=[math]::Round(($peak[1]-$peak[2]),8);PeakTime_s=$peak[0]}
    }
    if ($CheckOnly) { return $stats }
    $allValues=foreach ($p in $Powers) { foreach ($r in $groups[$p]) { $r[1];$r[2] } }
    $limits=$allValues | Measure-Object -Minimum -Maximum
    $maxtime=($stats.End_s | Measure-Object -Maximum).Maximum
    function Get-TickInterval($target) {
        $base=[math]::Pow(10,[math]::Floor([math]::Log10($target)))
        foreach ($v in 1,2,5,10) { if ($v*$base -ge $target) { return ($v*$base) } }
    }
    $xtick=Get-TickInterval ($maxtime/7)
    $xmax=[math]::Ceiling($maxtime/($xtick/2))*($xtick/2)
    $zmin=[math]::Min(0.0,[double]$limits.Minimum)
    $span=[math]::Max(1.0,($limits.Maximum-$zmin))
    $ztick=Get-TickInterval ($span/6)
    $zmin=[math]::Floor($zmin/$ztick)*$ztick
    $zmax=[math]::Ceiling(($limits.Maximum+0.035*$span)/($ztick/5))*($ztick/5)
    $lift=0.0007*$span
    $axes=@{'x.from'=0;'x.to'=$xmax;'z.from'=$zmin;'z.to'=$zmax;'camera.azimuth'=294;'camera.inclination'=17}
    $labels=[ordered]@{}
    $checkNames=@('KeyHigh','KeyLow','KeyType','RefText','ValueText')
    $layout=Get-SurfaceLayout $LegendPosition $LegendScale
    if ($work -match '\s') { $work=(New-Object -ComObject Scripting.FileSystemObject).GetFolder($work).ShortPath }
    if ($work -match '[\s;%"]') { throw '当前 TEMP 不适用于 LabTalk 调色板命令，请指定不含空格和特殊字符的临时路径' }
    New-ThermalPalette "$work\Thermal.pal" $Palette
    $o=New-OriginSession
    try {
        if (!$o.NewProject()) { throw '新建独立工程失败' }
        $null=Get-OriginBudget $o 4
        Add-TemperaturePlots
        Write-OriginGraph png Frame
        if ($LegendMode -eq 'Linked') {
            $legendInfo=Add-LinkedKey
            $gap=Test-LegendSpace "$work\Frame.png" $legendInfo.Bounds
            $checkNames=@('Legend')
        } else {
            $gap=Test-LegendSpace "$work\Frame.png" $layout
            Add-GraphKey
        }
        Write-OriginGraph png Probe
        $bars=@(Get-ExportBars "$work\Probe.png")
        $guarded=(!$DisableExportGuards -and $bars.Count -gt 0 -and $LegendMode -ne 'Linked' -and $o.LTVar('@V') -lt 10.15)
        if ($guarded) { Set-ExportGuards $bars }
        $before=Get-OriginBudget $o
        if ($before.Used -ne 4) {throw "三维工程应有 4 个窗口，检测到 $($before.Used)"}
        if (!$o.Save("$work\$nativeName.opju")) { throw '工程保存失败' }
    } finally {
        $null=$o.Exit()
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($o)
    }
    $o=New-OriginSession
    try {
        if (!$o.Load("$work\$nativeName.opju")) { throw '工程重开失败' }
        $budget=Get-OriginBudget $o
        if ($budget.Used -ne 4) {throw '重开后窗口数量发生变化'}
        Test-ReopenedGraph
        if ($LegendMode -eq 'Linked') { Test-LinkedKey $legendInfo }
        if ($LegendMode -eq 'Movable') {
            Write-OriginGraph png Editable
            [IO.File]::Move("$work/Editable.png","$work/Surface-editable.png")
        } else { Write-OriginGraph png Surface }
        if ($LegendMode -eq 'Linked') {
            Write-OriginGraph pdf Surface
            $legendInfo.Export='Native'
            if (!$DisableExportGuards) {
                $pageInfo=@{Name='Surface';Layers=@(@{Objects=@('Legend')})}
                $legendInfo.Export=Invoke-LegendProof $pageInfo @('png','pdf')
                $guarded=$legendInfo.Export -like 'GL:*'
            }
            $legendInfo.Pdf=Get-OriginPdfInfo "$work\Surface.pdf"
        }
        $remaining=@(Get-ExportBars "$work\$nativeName.png")
        if ($LegendMode -eq 'Movable') {
            $legendInfo=New-MovableLegend
            if (!$o.Save("$work\Surface.opju")) { throw '整图例工程保存失败' }
        }
    } finally {
        $null=$o.Exit()
        [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($o)
    }
    if ($LegendMode -eq 'Movable') {
        # Removing the private scratch image first proves that the project is self-contained.
        Remove-Item -LiteralPath "$work/Key.png"
        $o=New-OriginSession
        try {
            if (!$o.Load("$work\Surface.opju")) { throw '整图例工程重开失败' }
            $budget=Get-OriginBudget $o
            Write-OriginGraph png Surface
            Test-MovableLegend $legendInfo
            Test-KeyRender
            $legendInfo.CellsVerified=9
        } finally {
            $null=$o.Exit()
            [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($o)
        }
    }
    if ((Get-FileHash -LiteralPath $sourcePath).Hash -ne $sourceHash) { throw '执行过程中输入文件发生变化，请重新核实数据' }
    if ($remaining.Count) { Write-Warning "导出仍检测到疑似上划线：$($remaining.Name -join ', ')" }
    $vector=if (!$NativeOnly) { Write-SurfaceVector }
    $report=[ordered]@{SourceSHA256=$sourceHash;Measurements=$stats;Axes=$axes;Labels=$labels;GridDisplayOffset_C=$lift
        Legend=$layout;LegendObject=$legendInfo;LegendGapCheck=$gap;ScreenAligned=$true;EndpointLabels=[bool]$Callouts
        WindowBudget=$budget;DataBook='Thermal';Sheets=8
        Vector=$vector;PaletteStops=$Palette;SeriesColors=$SeriesColors
        OverbarsDetected=@($bars | ForEach-Object Name);GuardsEnabled=$guarded
        OverbarsRemaining=@($remaining | ForEach-Object Name);Reopened=$true;Checked='Raw, XYZ, matrix boundaries, axes, label text'}
    $report | ConvertTo-Json -Depth 6 | Set-Content "$work\Check.json" -Encoding utf8
    $destination=(New-Item -ItemType Directory -Path $OutputDir).FullName
    $files=@('Surface.opju','Surface.png','Thermal.pal','Check.json')
    if ($LegendMode -eq 'Linked') { $files+='Surface.pdf' }
    if ($LegendMode -eq 'Movable') { $files+=@('Surface-editable.opju','Surface-editable.png') }
    if ($vector) {
        $files+=@('Surface-vector.pdf','Surface-vector.svg')
        if ($vector.PngPreview) { $files+='Surface-vector.png' }
    }
    foreach ($file in $files) { [IO.File]::Copy((Join-Path $work $file),(Join-Path $destination $file),$false) }
    $stats
    Write-Output $destination
} finally {
    [Threading.Thread]::CurrentThread.CurrentCulture=$previousCulture
    # Only remove our own known scratch files.
    foreach ($file in 'Input.opju','Thermal.pal','Surface.opju','Surface.png','Surface-vector.pdf','Surface-vector.svg','Surface-vector.png','glyphs.json','scene.json','Editable.png','Key.png','Surface-editable.opju','Surface-editable.png','Frame.png','Probe.png','Check.json') {
        $path=Join-Path $work $file
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path -Force -ErrorAction Continue }
    }
    foreach ($f in Get-ChildItem -LiteralPath $work -File) {
        if ($f.Name -match '^(?:Surface\.pdf|Key[a-f0-9]{10}(?:After|Bg)?\.(?:png|pdf))$') {
            Remove-Item -LiteralPath $f.FullName -ErrorAction Continue
        }
    }
    if (!(Get-ChildItem -LiteralPath $work -Force)) { [IO.Directory]::Delete($work) }
}
