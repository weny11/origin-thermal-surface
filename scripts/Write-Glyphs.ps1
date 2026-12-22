param([string]$Work)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$map=@{}
foreach($key in 'cn','en'){
 $family=if($key -eq 'cn'){'SimSun'}else{'Times New Roman'}
 $style=0
 $font=[Drawing.FontFamily]::new($family)

 $map[$key]=[System.Collections.Hashtable]::new([StringComparer]::Ordinal)
 $chars=if($key -eq 'cn'){'孔壁参考温度序列平均时间、'}else{'0123456789AB.°CsPWTteE=()−/,+-'}
 foreach($ch in $chars.ToCharArray()){
  $path=[Drawing.Drawing2D.GraphicsPath]::new()
  $path.AddString([string]$ch,$font,$style,1000,[Drawing.PointF]::Empty,[Drawing.StringFormat]::GenericTypographic)
  $base=1000*$font.GetCellAscent($style)/$font.GetEmHeight($style)
  $d=@()
  for($i=0;$i -lt $path.PointCount;$i++){
    $point=$path.PathPoints[$i]
    $d+=,@([int]$path.PathTypes[$i],[math]::Round($point.X,1),[math]::Round(($point.Y-$base),1))
  }
  $map[$key][[string]$ch]=$d
  $path.Dispose()
 }
 $font.Dispose()
}
$map|ConvertTo-Json -Depth 7 -Compress|Set-Content "$Work/glyphs.json"
