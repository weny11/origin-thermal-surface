# Preserve Origin's verified PNG bitstream, including its own fonts and the 3D scene.
function Write-PreviewPdf([string]$png,[string]$pdf) {
    $bytes=[IO.File]::ReadAllBytes($png)
    if ($bytes[24] -ne 8 -or $bytes[25] -ne 2 -or $bytes[28] -ne 0) {
        Write-Warning '本机导出的 PNG 不是非交错 RGB8，已跳过匹配版 PDF。'
        return
    }
    function Read-UInt32BE($offset) {
        [Net.IPAddress]::NetworkToHostOrder([BitConverter]::ToInt32($bytes,$offset))
    }
    $w=Read-UInt32BE 16
    $h=Read-UInt32BE 20
    $pw=[math]::Round(165*72/25.4,4)
    $ph=[math]::Round($pw*$h/$w,4)
    $image=[IO.MemoryStream]::new()
    for ($i=8; $i+12 -le $bytes.Length; $i+=12+$length) {
        $length=Read-UInt32BE $i
        if ($length -lt 0 -or $i+12+$length -gt $bytes.Length) { throw 'PNG chunk 损坏' }
        if ([Text.Encoding]::ASCII.GetString($bytes,$i+4,4) -eq 'IDAT') {
            $image.Write($bytes,$i+8,$length)
        }
    }
    $stream=[IO.MemoryStream]::new()
    function Write-Ascii($s) {
        $buf=[Text.Encoding]::ASCII.GetBytes($s+[char]10)
        $stream.Write($buf,0,$buf.Length)
    }
    $refs=[Collections.Generic.List[long]]::new()
    function Start-PdfObject {
        $refs.Add($stream.Position)
        Write-Ascii "$($refs.Count) 0 obj"
    }
    Write-Ascii '%PDF-1.4'
    Start-PdfObject
    Write-Ascii '<</Type/Catalog/Pages 2 0 R>> endobj'
    Start-PdfObject
    Write-Ascii '<</Type/Pages/Count 1/Kids[3 0 R]>> endobj'
    Start-PdfObject
    Write-Ascii "<</Type/Page/Parent 2 0 R/MediaBox[0 0 $pw $ph]/Resources<</XObject<</Plot 4 0 R>>>>/Contents 5 0 R>> endobj"
    Start-PdfObject
    Write-Ascii "<</Type/XObject/Subtype/Image/Width $w/Height $h/ColorSpace/DeviceRGB/BitsPerComponent 8/Filter/FlateDecode/DecodeParms<</Predictor 15/Colors 3/BitsPerComponent 8/Columns $w>>/Length $($image.Length)>>"
    Write-Ascii 'stream'
    $image.WriteTo($stream)
    Write-Ascii ''
    Write-Ascii 'endstream endobj'
    Start-PdfObject
    $content="q $pw 0 0 $ph 0 0 cm /Plot Do Q"
    Write-Ascii "<</Length $($content.Length)>>"
    Write-Ascii 'stream'
    Write-Ascii $content
    Write-Ascii 'endstream endobj'
    $xref=$stream.Position
    Write-Ascii 'xref'
    Write-Ascii '0 6'
    Write-Ascii '0000000000 65535 f '
    foreach ($pos in $refs) { Write-Ascii ('{0:D10} 00000 n ' -f $pos) }
    Write-Ascii 'trailer <</Size 6/Root 1 0 R>>'
    Write-Ascii 'startxref'
    Write-Ascii $xref
    Write-Ascii '%%EOF'
    [IO.File]::WriteAllBytes($pdf,$stream.ToArray())
    $image.Dispose()
    $stream.Dispose()
}
