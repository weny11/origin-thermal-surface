#requires -Version 7.0
# Reopen an isolated copy for export. Only an explicit edit block produces a revised OPJU.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [string]$OutputDir,
    [string[]]$Graph,
    [ValidateSet('png','pdf')][string[]]$Format=@('png','pdf'),
    [scriptblock]$Edit,
    [ValidateRange(0,12)][int]$AdditionalWindows=0,
    [scriptblock]$Verify,
    [switch]$ListOnly,
    [switch]$DisableExportGuards
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/OriginGraph.ps1"
. "$PSScriptRoot/OriginSession.ps1"
. "$PSScriptRoot/VerifyGraph.ps1"
. "$PSScriptRoot/LegendProof.ps1"
if ($ListOnly -and $Edit) { throw '列图模式不执行修改。' }
$src=(Get-Item -LiteralPath $Source).FullName
if ([IO.Path]::GetExtension($src) -ine '.opju') { throw '请提供 OPJU 工程。' }
$hash=(Get-FileHash -LiteralPath $src).Hash
$token=[guid]::NewGuid().ToString('N').Substring(0,12)
$work=Join-Path ([IO.Path]::GetTempPath()) "OriginProof$token"
if ($work -match '[;%"]') {throw 'TEMP 路径含 LabTalk 特殊字符。'}
$null=New-Item -ItemType Directory -Path $work
$inputCopy=Join-Path $work 'Copy.opju'
if (!$ListOnly) {
    if (!$OutputDir) { $OutputDir=Join-Path (Split-Path $src) ([IO.Path]::GetFileNameWithoutExtension($src)+'-proof') }
    if (Test-Path -LiteralPath $OutputDir) { $OutputDir=Join-Path $OutputDir "proof-$token" }
    $out=(New-Item -ItemType Directory -Path $OutputDir).FullName
}
function Read-GraphInventory {
    if (!$o.Execute('string proofnames$="";doc -e P {proofnames$=proofnames$+"%H|";};')) { throw '无法枚举工程图页。' }
    $names=@($o.LTStr('proofnames').Split('|',[StringSplitOptions]::RemoveEmptyEntries))
    if (!$names.Count) { throw '工程内未找到图页。' }
    foreach ($n in $Graph) { if ($n -notin $names) { throw "未找到 $n。图页有 $($names -join ', ')" } }
    foreach ($n in $names) {
        if ($Graph -and $n -notin $Graph) { continue }
        if ($n -notmatch '^[\p{L}][\p{L}\p{N}_]*$') { throw "无法按此短名称激活图页 $n" }
        if (!$o.Execute("win -a $n;") -or !$o.Execute('string proofactive$="%H";') -or $o.LTStr('proofactive') -cne $n) {
            throw "未切换到指定图页 $n"
        }
        $count=[int]$o.LTVar('page.nlayers')
        if ($count -lt 1) {throw "图页 $n 没有图层"}
        $layers=foreach ($i in 1..$count) {
            $gl=$o.FindGraphLayer("[$n]$i")
            if (!$gl) {throw "未找到图层 [$n]$i"}
            $objects=@(foreach ($obj in $gl.GraphObjects) { [string]$obj.Name })
            [pscustomobject]@{Index=$i;Plots=$gl.DataPlots.Count;Objects=$objects}
        }
        [pscustomobject]@{Name=$n;PageSize=@($o.LTVar('page.width'),$o.LTVar('page.height'));Layers=@($layers)}
    }
}
function Close-ProofSession($app) {
    try { $null=$app.Exit() } finally { [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($app) }
}
try {
    [IO.File]::Copy($src,$inputCopy)
    if ($Edit) {
        $o=New-OriginSession
        try {
            if (!$o.Load($inputCopy)) { throw '无法加载工程副本。' }
            $null=Get-OriginBudget $o $AdditionalWindows
            $null=& $Edit $o
            $null=Get-OriginBudget $o
            if (!$o.Save((Join-Path $work 'Revised.opju'))) { throw '修订副本保存失败。' }
        } finally { Close-ProofSession $o }
        $inputCopy=Join-Path $work 'Revised.opju'
    }
    $o=New-OriginSession
    try {
        if (!$o.Load($inputCopy)) { throw '重开工程副本失败。' }
        $budget=Get-OriginBudget $o
        $pages=@(Read-GraphInventory)
        foreach ($page in $pages) { $page | Add-Member -NotePropertyName WindowBudget -NotePropertyValue $budget }
        if ($ListOnly) { return $pages }
        $exports=foreach ($page in $pages) {
            $n=$page.Name
            if (!$o.Execute("win -a $n;doc -uw;") -or !$o.Execute('proofactive$="%H";') -or $o.LTStr('proofactive') -cne $n) {
                throw "导出时激活图页失败 $n"
            }
            $extensions=@($Format | ForEach-Object {$_.ToLowerInvariant()} | Select-Object -Unique)
            foreach ($ext in $extensions) {
                $file=Join-Path $work "$n.$ext"
                if (!$o.Execute("expGraph type:=$ext path:=""$work"" filename:=$n overwrite:=replace;") -or
                    !(Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -lt 128) { throw "导出失败 $file" }
            }
            $cleanup=if ($DisableExportGuards) {'Disabled'} else {Invoke-LegendProof $page $extensions}
            foreach ($ext in $extensions) {
                $file=Join-Path $work "$n.$ext"
                $images=$null;$pdfInfo=$null
                if ($ext -eq 'pdf') {
                    $pdfInfo=Get-OriginPdfInfo $file
                    $images=$pdfInfo.ImageCount
                }
                [pscustomobject]@{Graph=$n;File="$n.$ext";SHA256=(Get-FileHash -LiteralPath $file).Hash;PdfImageMarkers=$images;Pdf=$pdfInfo;LegendProof=$cleanup}
            }
        }
        if ($Verify) { $null=& $Verify $o }
    } finally { Close-ProofSession $o }
    if ((Get-FileHash -LiteralPath $src).Hash -ne $hash) {throw '原稿在导出期间发生变化，请核对最新工程。'}
    $delivered=$src
    if ($Edit) {
        $delivered=Join-Path $out 'Revised.opju'
        [IO.File]::Copy($inputCopy,$delivered)
    }
    foreach ($entry in $exports) { [IO.File]::Copy((Join-Path $work $entry.File),(Join-Path $out $entry.File)) }
    $result=[pscustomobject]@{
        SourceSHA256=$hash;Project=$delivered;ProjectSHA256=(Get-FileHash -LiteralPath $delivered).Hash
        WindowBudget=$budget;Edited=[bool]$Edit;Reopened=$true;CustomCheck=[bool]$Verify;Pages=$pages;Exports=@($exports);OutputDir=$out
    }
    $result | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath "$out/Proof.json" -Encoding utf8
    $result
} finally {
    foreach ($f in Get-ChildItem -LiteralPath $work -File) {
        if ($f.Name -in 'Copy.opju','Revised.opju' -or $f.Extension -in '.png','.pdf') {
            Remove-Item -LiteralPath $f.FullName -ErrorAction Continue
        }
    }
    if (!(Get-ChildItem -LiteralPath $work -Force)) { [IO.Directory]::Delete($work) }
}
