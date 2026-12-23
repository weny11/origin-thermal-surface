# 选择绘图与核验方式

以下 PowerShell 7 示例在技能目录执行。桌面 Origin 的 COM 接口负责绘制与重开，图像校对可单独运行。复杂多层图、误差棒、非等距时间序列和特殊图例按数据与原稿设计，工具可以独立选用。

## 版本和窗口管理

本机优先用 OriginPro 2027 学习版。脚本通过 Origin.Application 新建独立实例，按实际 @V 判断版本。若检测到 2027 的安装记录但 COM 仍指向旧版，会在打开工程前停止并提示核对。脚本不修改注册表或接管已打开的工程。2027 默认直接导出原生 Legend。2024 的兼容处理见下文。

按每个工程 12 个窗口核算。工作簿内可以放多张表，矩阵簿、图页、布局和笔记等也要计入。使用 OriginSession.ps1 的 Get-OriginBudget 读取 PageBases，避免依赖本机可能返回 0 的 Pages.Count，或只统计可见窗口。报告 WindowBudget 含实际版本、窗口名、已用和剩余数量。检查已有文件只操作副本，超限时保留原稿，改用精简副本或分册。

二维模板预计新增 2 个窗口，双功率曲面预计新增 4 个。自定义 `-Edit` 或 `-Customize` 时用 `-AdditionalWindows` 声明额外峰值。自定义脚本可在每次开窗前用 `$null=Get-OriginBudget $app 1` 复核。脚本检查声明值和保存前实际数量，无法拦截任意代码内部的瞬时开窗。

## 已有工程

```powershell
$src = 'D:\data\study.opju'
& ./scripts/Export-OriginProject.ps1 -Source $src -ListOnly
$p = & ./scripts/Export-OriginProject.ps1 -Source $src -Graph Paired,Grouped -OutputDir ./proof
$p.Pages
$p.WindowBudget
```

省略 `-Graph` 导出全部图页，选页使用短名称。可指定 `-Format png` 或 `-Format pdf`，默认两者都导出。报告 Proof.json 含工程哈希、每层绘图数量、对象名称、文件哈希和 PDF 图像标记计数。计数只作初筛，不能证明纯矢量。已有输出目录时另建子目录。

PDF 报告的 Pdf.Status 为 ContainsRaster 时含图像，NoImagesDetected 表示未检出图像。优先用 pdfimages，缺少时检查 PDF 图像对象标记。交稿前核查文字、线型及三维遮挡，保留 OPJU 作为编辑源文件。

### 图例上方有横线时

先保存修改，再对最新 OPJU 运行上面的导出命令。Origin 2024 的单层、页面附着、无框、未旋转原生 Legend 可自动检查。拖动整个图例或双击改字时，保留 `\l(n)` 以便样例跟随曲线变色。脚本不会把临时图例写回 OPJU。

- 二维图用 Python 3 标准库分析本次 Origin 导出的单页 PDF，仅处理符合特征的图例上划线及匹配原文的简单轴标题上划线。PNG 由 pdftoppm 按原像素尺寸渲染。检查字体和符号是否正确。PDF 仍保留原文字和曲线。
- 三维曲面适用本技能的白底模板及带实线的样例。图例需位于足够大的空白区域。支持普通文字、宋体和 Times New Roman 字段及下标。任意复杂富文本、图内覆盖或特殊符号需要单独检查。
- 查看 Proof.json 的 Exports[].LegendProof。Native 表示未启用处理，Review 表示需要人工复核。使用 `-DisableExportGuards` 保留原始导出。检查图例中英文、上下标、样例尖端、参考线和留白。若是通过 Origin 直接嵌入 Word 的问题，可参考 [OriginLab 对 2024b 的说明](https://docs.originlab.com/quick-help/line-hovering-over-texts/)。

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
