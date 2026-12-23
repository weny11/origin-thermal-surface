# 双功率三维温度曲面

## 从实测数据开始

专用模板在 Windows OriginPro 2027 学习版验证。使用 PowerShell 7 和 Origin.Application COM。独立矢量稿使用 Python 3 标准库、宋体和 Times New Roman，若有 pdftoppm 则附 PDF 预览。默认低功率 60 W、高功率 200 W，序列 1 为孔壁参考温度，序列 2 为 P1、P2 平均温度。先核对实测列含义、顺序和时间单位，必要时同时调整映射和图例。

新工程使用 4 个窗口。Thermal 工作簿含 8 张表，每档功率各有 Raw 原始记录、两张 P…S… 实测曲线表和一张 Grid 显示网格表。两张 Band 矩阵簿提供曲面，Graph1 保留原生图和图例。双击曲线可改样式，编辑对应 XYZ 表可改变该曲线。只改 Raw 表不会联动重算矩阵和网格，更换数据请从输入重新生成。旧版多窗口工程可直接用通用脚本编辑副本，重新生成会丢失未写入脚本的手调样式。

```powershell
$source = 'D:\实验数据\温度补偿.opju'
& ./scripts/Build-ThermalSurface.ps1 -Source $source -CheckOnly
& ./scripts/Build-ThermalSurface.ps1 -Source $source -OutputDir 'D:\绘图\图例下置' -Callouts
& ./scripts/Build-ThermalSurface.ps1 -Source $source -OutputDir 'D:\绘图\图例右置' -Callouts -LegendPosition Right -LegendScale 0.95
```

- OPJU 默认读取 Book1 的活动表。用 `-Worksheet` 指定其他工作表引用。脚本复制输入文件并创建独立 Origin 实例，不接管用户窗口。输出目录须为新路径。
- OPJU 和无表头 CSV 接受 8 列数值，按低功率和高功率各 4 列排列。每组依次为时间、序列 1、时间、序列 2。配对时间必须一致，较短组的末尾 4 列同时留空。
- CSV 也可用表头 `Power_W,Time_s,T1_C,T2_C`，每行给出一对温度。使用 UTF-8、逗号分隔、十进制小数点，时间为秒，温度为摄氏度。用 `-Powers 80,160` 指定其他两档正整数功率，按低、高顺序传入。
- `-CheckOnly` 读取并检查数据，报告采样对数、时间范围、矩阵步长和最大采样差 T1 − T2 及对应时刻。拒绝缺值、非有限数字、非递增时间和错位数据。时间网格按原始时刻选择十进制步长，最多 30001 列。超限先核实时间精度，避免静默舍入。

## 论文排版

- 用 `-Palette '#6274CF','#57B4E5','#7ED3C1','#FFDD8E','#EB7862'` 指定曲面渐变。自选色标在调色板上等距分布，省略时沿用旧配色。用 `-SeriesColors '#156064','#24559B','#222A35','#C94236'` 设置低功率 1、低功率 2、高功率 1、高功率 2。参数传入同一次构建的 OPJU 和矢量稿。用 `-VectorWidthMm 180` 设置独立 PDF 与 SVG 的物理宽度。原生图页尺寸不随此参数改变。

- 默认用 `-LegendPosition Bottom`，也支持 Top、Left、Right。上下布局适合正文，左右布局适合横向排版。用 `-LegendScale` 统一缩放图例，范围 0.85 至 1.05，默认 1。脚本调整画布及图层，先渲染无图例版本，检查图例矩形及四周各 1% 页面留白。若碰撞，改位置或缩小后重试。
- 坐标文字使用图层 Axis 主题 RotateLabels=1。刻度和时间、温度序列标题水平显示，温度标题旋转 90°。两轴原点各保留 0，分别向下和向左错开。默认相机方位 294°、倾角 17°、X 轴相对长度 130。更改模板、大幅转动或换用长数值后，要复查刻度、标签和图层是否超出页面。
- `-Callouts` 把功率文字绑定在各功率序列 2 的最后一个实测点，旋转时跟随。原生 XYZ 标签使用自定义格式 7、行号 0、自动朝向。在其他 Origin 版本检查是否发生格式变化。省略该参数时仅用图例区分功率。
- 图例按绘图索引关联四条曲线，保持次序为低功率 1、低功率 2、高功率 1、高功率 2。中文宋体、拉丁字符 Times New Roman。白底，无底面色带和目标温度面。

## 图例移动和编辑

- 默认使用 `-LegendMode Linked`。在 Surface.opju 中拖动整个 Legend，双击编辑文字。保留 `\l(5)` 等四个符号引用，样例会随对应曲线变色，功率和序列文字需手动改。上下放置为两行，左右放置为四行。重开工程后脚本检查位置并试改、恢复文字。
- 在 Origin 2024 的白底图中，若检测到上划线，脚本会在临时导出副本里取出当前样例，依照实际图例位置重排宋体、Times New Roman 文字及下标，复查后导出 Surface.png 和 Surface.pdf。此 PDF 含 OpenGL 位图。查看 Check.json 的 LegendObject.Export 和 OverbarsRemaining。手改工程后保存并用[通用导出脚本](workflows.md)重新导出。直接从 Origin 复制或导出仍可能出现横线。

- 需要旧版整张位图表格时指定 `-LegendMode Movable`。在 Surface.opju 里拖动表格即可整体移动。图例为内嵌 BMP，不能单独改字或跟随曲线变色。
- 需要逐项修改文字、符号或线条时，用同一目录的 Surface-editable.opju。该副本保留图例与曲线的关联。两个工程之间不会同步。只需逐项编辑版时传入 `-LegendMode Editable`，该模式下 Surface.opju 即逐项编辑版。
- 本机 Origin 2024 的三维 OpenGL 图即使给所有对象指定同一 GroupID，拖动一个标签时也可能只移动该标签。Movable 模式在删除临时图片后重开检查，Check.json 的 LegendObject 记录对象尺寸、平移测试和九格核验结果。
- 若需更换功率、曲线样式或图例位置并同步出矢量版，调整源数据或脚本参数后生成新目录。手动拖动仅对该 OPJU 有效，另存过的 PNG、PDF、SVG 不会自动更新。

## 图形和交付核验

1. 给用户标明同目录中的 Surface.opju 和 Surface.png。PNG 来自重新打开的工程。在原生预览中检查曲面遮挡、坐标标题、两个零点、图例和标记。保留 Thermal.pal 和 Check.json。核对报告中的输入哈希、测量记录、相机、图例位置和重开检查。
2. 论文矢量版为 Surface-vector.pdf 和 Surface-vector.svg，默认宽 165 mm。用 Surface-vector.png 核对 PDF 实际渲染。脚本读取相同的温度对和调色板，按固定视角拟合的透视投影另绘矢量面片、网格、符号和文字轮廓。PDF 无图像对象，SVG 仅含路径。明确告诉用户两种版本的透视、遮挡、字体和符号可能略有差异。OPJU 里的手动修改、旋转不会同步到矢量文件。若只需原生输出，用 `-NativeOnly`。
3. 工作表 Raw 与四条 XYZ 曲线保留采样点。Band 矩阵在时间和两序列之间线性插值，不能解释成中间位置的实测值。Grid 工作表仅用于显示，具有报告中注明的微小高度偏移。修改输入后重新生成，工作表之间没有自动重算链接。
4. 本机 Origin 2024 导出可能产生上划线。Movable 和 Editable 模式会检测并用白色原生线对象 Fix… 遮挡。逐项编辑版中移动文字需同时选中对应修正线，位图图例已合并修正效果。用 `-DisableExportGuards` 禁用。检测只覆盖特定标签，OverbarsRemaining 非空时检查实际输出并告知用户。
5. 运行 `& ./scripts/Test-ThermalData.ps1` 检查数据和插值，运行 `& ./scripts/Test-SurfaceLayout.ps1` 检查布局边界、重叠拦截、图例缺格、调色板和矢量导出。两项测试均不启动 Origin。改动模板后再跑真实 OPJU 并目视对照，特别检查是否需要重新校准 Render-Vector.py 中的投影。

## 旧模拟图

仅在明确要求复现旧模拟示例时使用 scripts/ThermalV6.ps1 和 scripts/Annotate.ps1。V5、render.ps1 也使用模拟数据。旧脚本可能依赖本机调色板路径，并包含人为指定的时间、目标温度及装饰底色。不要将其用作实测流程的回退。
