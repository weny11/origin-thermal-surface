# Keep COM activation local to this process. Never change the system's registration.
function New-OriginSession {
    $app=New-Object -ComObject Origin.Application
    try {
        $v=[double]$app.LTVar('@V')
        if ($v -le 0 -or ![double]::IsFinite($v)) {throw '无法确认 Origin 版本'}
        if ($v -lt 10.4 -and (Test-Path 'HKLM:\SOFTWARE\OriginLab\Origin 10.4')) {
            throw "本机有 2027，但 Origin.Application 启动了 $v。请先核对 COM 注册，未写入工程。"
        }
        return $app
    } catch {
        try {$null=$app.Exit()} finally {[void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($app)}
        throw
    }
}

function Assert-OriginBudget([int]$Used,[ValidateRange(0,2147483647)][int]$Additional=0) {
    if ($Used -lt 0 -or $Used+$Additional -gt 12) {
        throw "学习版每个工程最多 12 个窗口。当前 $Used，预计新增 $Additional。请合并工作表或拆分工程。"
    }
}

function Get-OriginBudget($app,[int]$Reserve=0) {
    # PowerShell's $app.Pages.Count can silently be zero. PageBases also includes Notes.
    $all=$app.GetType().InvokeMember('PageBases','GetProperty',$null,$app,$null)
    if ($null -eq $all) {throw '无法读取 Origin 工程窗口'}
    $items=@(foreach ($item in $all) {
        [pscustomobject]@{Name=[string]$item.Name;Type=[int]$item.Type}
    })
    if ($items.Count -ne $all.Count) {throw '窗口枚举不完整'}
    Assert-OriginBudget $items.Count $Reserve
    [pscustomobject]@{Version=$app.LTVar('@V');Limit=12;Used=$items.Count;Remaining=12-$items.Count;Windows=$items}
}

function Get-OriginPdfInfo($file) {
    $bytes=[Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($file))
    if (!$bytes.StartsWith('%PDF-') -or $bytes -notmatch '%%EOF\s*$') {throw "PDF 不完整 $file"}
    $count=[regex]::Matches($bytes,'/Subtype\s*/Image\b').Count
    $method='Image object markers'
    $tool=Get-Command pdfimages -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($tool) {
        $lines=& $tool.Source -list $file 2>$null
        if ($LASTEXITCODE -eq 0 -and ($lines -match 'page\s+num\s+type')) {
            $count=@($lines -match '^\s*\d+\s+\d+\s+').Count
            $method='pdfimages -list'
        }
    }
    $status=if ($count) {'ContainsRaster'} else {'NoImagesDetected'}
    [ordered]@{ImageCount=$count;Status=$status;Method=$method}
}
