# Input and interpolation only. All time/temperature values use invariant decimals.
. "$PSScriptRoot/OriginSession.ps1"
function Convert-ThermalNumber($value, $where) {
    $v = 0.0
    if (![double]::TryParse([string]$value,[Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture,[ref]$v) -or
            ![double]::IsFinite($v) -or [math]::Abs($v) -ge 1e100) {
        throw "$where 缺失或不是有限数字：$value"
    }
    return $v
}

function Read-ThermalPairs($source, $worksheet, $powers, $work) {
    $long = $false
    $groups = @{}
    foreach ($p in $powers) { $groups[$p] = [Collections.Generic.List[object]]::new() }
    if ([IO.Path]::GetExtension($source) -eq '.opju') {
        $copy = Join-Path $work 'Input.opju'
        [IO.File]::Copy($source,$copy,$false)
        $reader = New-OriginSession
        try {
            if (!$reader.Load($copy)) { throw '无法打开 OPJU 副本' }
            $null=Get-OriginBudget $reader
            $matrix = $reader.GetWorksheet($worksheet,0,0,-1,-1,0)
            if ($null -eq $matrix -or $matrix.Rank -ne 2 -or $matrix.GetLength(1) -ne 8) {
                throw "未找到八列数据工作表 $worksheet"
            }
        } finally {
            $null = $reader.Exit()
            [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($reader)
        }
        $rows = foreach ($i in $matrix.GetLowerBound(0)..$matrix.GetUpperBound(0)) {
            ,@(foreach ($j in $matrix.GetLowerBound(1)..$matrix.GetUpperBound(1)) {
                [string]$matrix[$i,$j]
            })
        }
    } elseif ([IO.Path]::GetExtension($source) -eq '.csv') {
        $lines = @(Get-Content -LiteralPath $source -Encoding utf8)
        if (!$lines.Count) { throw 'CSV 为空' }
        $long = $lines[0].Trim() -eq 'Power_W,Time_s,T1_C,T2_C'
        $rows = for ($idx=[int]$long; $idx -lt $lines.Count; $idx++) {
            $line = $lines[$idx]
            if ($line.Trim()) { ,$line.Split(',') }
        }
    } else { throw '仅支持 OPJU 和 CSV' }

    $ended = @{}
    $rowNo = 0
    foreach ($row in $rows) {
        $rowNo++
        if ($long) {
            if ($row.Count -ne 4) { throw "数据行 $rowNo 需要 4 列" }
            $power = Convert-ThermalNumber $row[0] "行 $rowNo 功率"
            if ($power -notin $powers) { throw "行 $rowNo 功率不匹配" }
            $power = [int]$power
            $t = Convert-ThermalNumber $row[1] "行 $rowNo 时间"
            $a = Convert-ThermalNumber $row[2] "行 $rowNo T1"
            $b = Convert-ThermalNumber $row[3] "行 $rowNo T2"
            $groups[$power].Add([double[]]@($t,$a,$b))
            continue
        }
        if ($row.Count -ne 8) { throw "行 $rowNo 需要 8 列；长表请检查表头" }
        foreach ($offset in 0,4) {
            $power = $powers[$offset/4]
            $cells = $row[$offset..($offset+3)]
            if (!($cells -join '').Trim()) { $ended[$power]=$true; continue }
            if ($ended[$power]) { throw "$power W 存在中间空行" }
            $v = @(foreach ($cell in $cells) { Convert-ThermalNumber $cell "$power W 行 $rowNo" })
            if ($v[0] -ne $v[2]) { throw "$power W 行 $rowNo 两个采样时间不一致" }
            $groups[$power].Add([double[]]@($v[0],$v[1],$v[3]))
        }
    }
    foreach ($p in $powers) {
        $g = $groups[$p]
        if ($g.Count -lt 2) { throw "$p W 至少需要两对数据" }
        for ($k=0; $k -lt $g.Count; $k++) {
            if ($g[$k][0] -lt 0 -or ($k -gt 0 -and $g[$k][0] -le $g[$k-1][0])) {
                throw "$p W 时间必须非负且严格递增，检查第 $($k+1) 对记录"
            }
        }
    }
    return $groups
}

function New-ThermalGrid($pairs) {
    # Select the coarsest decimal grid containing ALL samples, including irregular times.
    $start = $pairs[0][0]
    $step = 1.0
    for ($q=0; $q -le 6; $q++) {
        $ok = $true
        foreach ($r in $pairs) {
            $i = ($r[0]-$start)/$step
            if ([math]::Abs($i-[math]::Round($i)) -gt 1e-7) { $ok=$false;break }
        }
        if ($ok) { break }
        $step /= 10
    }
    $nx = [math]::Round(($pairs[-1][0]-$start)/$step)
    if (!$ok -or $nx -gt 30000 -or $nx -lt 1) {
        throw '时间精度超出当前矩阵范围；请检查时间单位或指定重采样策略。'
    }
    $m = [double[,]]::new(7,([int]$nx+1))
    $k = 1
    for ($i=0;$i -le $nx;$i++) {
        $t=$start+$i*$step
        while ($k -lt $pairs.Count-1 -and $t -gt $pairs[$k][0]) { $k++ }
        $a=$pairs[$k-1]; $b=$pairs[$k]
        $f=($t-$a[0])/($b[0]-$a[0])
        $ref=$a[1]*(1-$f)+$b[1]*$f
        $avg=$a[2]*(1-$f)+$b[2]*$f
        foreach ($r in 0..6) { $m[$r,$i]=$avg+($ref-$avg)*$r/6 }
    }
    return @{Matrix=$m;Step=$step;Start=$start;End=$pairs[-1][0]}
}

function Convert-OriginRgb([string]$hex) {
    if ($hex -notmatch '^#[0-9a-f]{6}$') { throw "需要 #RRGGBB 色值，收到 $hex" }
    foreach ($offset in 1,3,5) { [Convert]::ToInt32($hex.Substring($offset,2),16) }
}

function New-ThermalPalette($file,[string[]]$Colors) {
    # RIFF PAL, 256 RGB entries. No dependency on an Origin installation path.
    $pal = [byte[]]::new(1048)
    [byte[]]$head=82,73,70,70,16,4,0,0,80,65,76,32,100,97,116,97,4,4,0,0,0,3,0,1
    $head.CopyTo($pal,0)
    $ramp=@(@(117,108,217),@(116,156,238),@(99,216,236),@(144,225,187),@(223,237,150),@(255,233,139),@(255,177,125),@(239,121,104))
    $stop=0,36,66,90,111,126,139,151
    if ($Colors) {
        if ($Colors.Count -lt 2 -or $Colors.Count -gt 256) {throw '渐变需要 2 至 256 个颜色。'}
        $ramp=@(foreach ($hex in $Colors) { ,@(Convert-OriginRgb $hex) })
        $stop=@(for ($i=0;$i -lt $Colors.Count;$i++) { 151.0*$i/($Colors.Count-1) })
    }
    $k=0
    for ($i=0;$i -lt 256;$i++) {
        $z=$i/255*151
        while ($stop[$k+1] -lt $z) { $k++ }
        $f=($z-$stop[$k])/($stop[$k+1]-$stop[$k])
        for ($c=0;$c -lt 3;$c++) {
            $pal[24+$i*4+$c]=[byte]($ramp[$k][$c]*(1-$f)+$ramp[$k+1][$c]*$f)
        }
    }
    [IO.File]::WriteAllBytes($file,$pal)
}
