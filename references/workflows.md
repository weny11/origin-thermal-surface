# 选择绘图与核验方式

以下 PowerShell 7 示例在技能目录执行。桌面 Origin 的 COM 接口负责绘制与重开，图像校对可单独运行。复杂多层图、误差棒、非等距时间序列和特殊图例按数据与原稿设计，工具可以独立选用。

## 已有工程

```powershell
$src = 'D:\data\study.opju'
& ./scripts/Export-OriginProject.ps1 -Source $src -ListOnly
$p = & ./scripts/Export-OriginProject.ps1 -Source $src -Graph Paired,Grouped -OutputDir ./proof
$p.Pages
```

省略 `-Graph` 导出全部图页，选页使用短名称。可指定 `-Format png` 或 `-Format pdf`，默认两者都导出。报告 Proof.json 含工程哈希、每层绘图数量、对象名称、文件哈希和 PDF 图像标记计数。计数只作初筛，不能证明纯矢量。已有输出目录时另建子目录。

局部修改可直接用 Origin，也可在可信工程的临时副本中操作。以下例子假定图页名为 Graph1，第一层第二条曲线是目标。换成实际查到的名称和索引。

```powershell
$change = {
    param($app)
    if (!$app.Execute('win -a Graph1;page.active=1;layer.plot=2;set %C -c color(20,118,121);doc -uw;')) {
        throw '未完成样式修改'
    }
}
$r = & ./scripts/Export-OriginProject.ps1 -Source $src -Graph Graph1 -OutputDir ./revision -Edit $change
$r.Project
```

只有 `-Edit` 会另存 Revised.opju，导出从重开后的副本生成。可用 `-Verify { param($app) … }` 读取导出会话的数据并在不符时抛错。两个回调都接收 Origin 应用对象，核验应只读，修改不要另行保存或退出应用。依赖外部数据文件的工程要核对副本解析到的链接。人工移动图例后需要重新导出。

## 从 CSV 建二维图

```powershell
$xy = @{
  Source = 'D:\data\series.csv'
  OutputDir = './xy'
  X = 'Time'
  Y = 'Reference','Mean'
  XTitle = 'Time (s)'
  YTitle = 'Temperature (°C)'
  Colors = '#205C86','#C25336'
}
& ./scripts/New-OriginXY.ps1 @xy -CheckOnly
& ./scripts/New-OriginXY.ps1 @xy -Style LineSymbol
```

适合带列名的 UTF-8 数值 CSV，多条曲线共用 X。省略列名时用第一列作 X、其余列作 Y。按原行序绘制，重复的 X 也会保留。空值、非数值或非有限值需要先核实，脚本不自动估补。支持 Line、Scatter、LineSymbol，色值按序循环。可用 `-Customize { param($app) … }` 在保存前调整坐标、图例和版式。

输出 Figure.opju、Input.json 和 Proof 子目录。重开后逐项核对数据与绘图数量。编辑 Data 工作表可更新曲线，图例文字取创建时的列名，后续改名需要同步修改图例。若图例过长或字体改变，复查边界。此工具不向图面添加遮挡上划线的固定对象。

## 图稿校对

```powershell
$check = & ./scripts/Compare-OriginProof.ps1 -ReferencePath ./approved.png -CandidatePath ./proof/Paired.png -OutputDirectory ./checks -Review
$check.review
```

支持 PNG、JPEG 和 PDF 首页，PDF 需要 PATH 内的 pdftoppm。相同取景和页面比例才适合像素比较。长边按 `-LongEdge` 统一，默认参考位图最长 3500 像素，参考 PDF 为 2000 像素。可用 `-IgnoreBox '0,0,600,80','120,240,180,30'` 排除有意改动，单位是比较画布像素，按左、上、宽、高排列。

差异图用玫红、青绿、橙色分别表示参考图更深、待校图更深和明度接近的颜色变化。默认任一通道差值达到 24 标记为差异，可调整 `-Threshold`。离线校对页可拖动分界线、放大差异区。HTML 内含两幅完整图，排除区也可见。

先查图层边界、轴限、刻度和数据映射，再改装饰。图例的 `\l(n)` 跟踪对应图层的绘图项；同一条件在另一层的柱、线或标记需要分别核对。整体调整时抽查对应图例、其他图页、派生值和联动关系。不要为了减少像素差改变实测数据或隐藏异常。

关于图例和输出的版本差异，可查 [Origin 图例关联](https://docs.originlab.com/origin-help/legend-colorscale/) 和 [OpenGL 导出说明](https://docs.originlab.com/quick-help/export-pdf-prob/)。

## 脚本回归

运行 `& ./scripts/Test-OriginWorkflow.ps1` 检查 CSV 映射、错误输入、色标、差异位置与排除区。附加 `-WithOrigin` 会在独立测试工程中修改一个数据点和一条曲线，重开检查数据和图像是否变化。默认在临时目录保留测试输出，可用 `-OutputDir` 指定路径。
