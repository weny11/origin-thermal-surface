# Origin 2024 GL does not move objects together when only GroupID is set.
# Capture just the native key. The data, axes and all plotted surfaces stay live.
function New-MovableLegend {
    Add-Type -AssemblyName System.Drawing
    $img=[Drawing.Bitmap]::new("$work/Surface-editable.png")
    try {
        $sx=$img.Width/$layout.PageW
        $sy=$img.Height/$layout.PageH
        # Allow for antialiasing at the ends of the table rules. The surrounding
        # 1% margin was checked before the key was drawn.
        $box=[Drawing.Rectangle]::new(
            [int](($layout.X-.003)*$img.Width),[int](($layout.Y-.003)*$img.Height),
            [int](($layout.W+.006)*$img.Width),[int](($layout.H+.006)*$img.Height))
        $part=$img.Clone($box,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
        try { $part.Save("$work/Key.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $part.Dispose() }
    } finally { $img.Dispose() }
    $info=[ordered]@{Mode='Movable';Object='BMP';Embedded=$true;PixelWidth=$box.Width;PixelHeight=$box.Height
        Left=[int]($box.Left/$sx);Top=[int]($box.Top/$sy);Width=[int]($box.Width/$sx);Height=[int]($box.Height/$sy)
        EditableProject='Surface-editable.opju'}
    foreach ($n in @($labels.Keys)+@('RuleTop','RuleMiddle','RuleEnd')+@($checkNames|ForEach-Object {"Fix$_"})) {
        Invoke-Lab "label -r $n;"
    }
    Invoke-Lab "insertImg2g fname:=""$work\Key.png"" type:=bmp xyp:=page x:=10 y:=10;"
    Invoke-Lab "BMP.attach=1;BMP.width=$($info.Width);BMP.height=$($info.Height);BMP.left=$($info.Left);BMP.top=$($info.Top);doc -uw;"
    return $info
}

function Test-MovableLegend($info) {
    Invoke-Lab 'win -a Graph1;'
    $gl=$o.FindGraphLayer('[Graph1]1')
    $names=@(foreach ($obj in $gl.GraphObjects) { $obj.Name })
    $old=@($labels.Keys)+@('RuleTop','RuleMiddle','RuleEnd')+@($checkNames|ForEach-Object {"Fix$_"})
    if (@($names|Where-Object {$_ -eq 'BMP'}).Count -ne 1 -or
        @($names|Where-Object {$_ -in $old}).Count -or !$o.LTVar('BMP.show') -or $o.LTVar('BMP.attach') -ne 1) {
        throw '重开后未找到唯一完整图例，或有散落的图例对象'
    }
    foreach ($key in 'Left','Top','Width','Height') {
        if ([math]::Abs($o.LTVar("BMP.$key")-$info[$key]) -gt 6) { throw "图例边界变化：$key" }
    }
    foreach ($key in $axes.Keys) {
        if ([math]::Abs($o.LTVar("layer.$key")-$axes[$key]) -gt .01) { throw "坐标或相机发生变化：$key" }
    }
    # This is a reopened, disposable session. Do not save the test displacement.
    $x=$o.LTVar('BMP.left');$y=$o.LTVar('BMP.top')
    $dx=if ($x -gt 400) {-180} else {180}
    $dy=if ($y -gt 400) {-120} else {120}
    Invoke-Lab "BMP.left=$($x+$dx);BMP.top=$($y+$dy);doc -uw;"
    if ([math]::Abs($o.LTVar('BMP.left')-$x-$dx) -gt 2 -or [math]::Abs($o.LTVar('BMP.top')-$y-$dy) -gt 2) {
        throw '图例平移失败'
    }
    Invoke-Lab "BMP.left=$x;BMP.top=$y;doc -uw;"
    $info.MoveTest='Object translation passed after reopening'
}

function Test-KeyRender {
    $ref=[Drawing.Bitmap]::new("$work/Surface-editable.png")
    try {
        $actual=[Drawing.Bitmap]::new("$work/Surface.png")
        try {
            if ($actual.Size -ne $ref.Size) { throw '图像尺寸变化' }
            # Compare ink per cell, tolerating a few pixels of GL interpolation.
            $ys=0,.31,.65,1
            $xs=0,.21,.415,1
            foreach ($row in 0..2) {
                foreach ($col in 0..2) {
                    $x1=[int](($layout.X+$xs[$col]*$layout.W)*$ref.Width)
                    $x2=[int](($layout.X+$xs[$col+1]*$layout.W)*$ref.Width)
                    $y1=[int](($layout.Y+($ys[$row]+.034)*$layout.H)*$ref.Height)
                    $y2=[int](($layout.Y+($ys[$row+1]-.034)*$layout.H)*$ref.Height)
                    $before=0.0; $after=0.0
                    for($y=$y1;$y -lt $y2;$y+=2){
                        for($x=$x1;$x -lt $x2;$x+=2) {
                            $before+=255-$ref.GetPixel($x,$y).G
                            $after+=255-$actual.GetPixel($x,$y).G
                        }
                    }
                    if ($before -lt 500 -or [math]::Abs($after/$before-1) -gt .23) {
                        throw "图例内容核验失败，行 $row 列 $col ($before/$after)"
                    }
                }
            }
        } finally { $actual.Dispose() }
    } finally { $ref.Dispose() }
}
