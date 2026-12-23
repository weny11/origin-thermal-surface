# Origin 科研图复刻

用 Origin 或 OriginPro 制作可编辑的科研图。可以从 CSV 建立工作表和曲线，也可以从已有的 OPJU 选取图页，在副本上改图、重开核验并导出校样。

## OriginPro 2027 学习版

已在 Windows 版 OriginPro 2027 上验证。脚本会核对实际启动的 Origin 版本，按每个工程 12 个窗口检查余量。二维模板使用 2 个窗口，双功率温度曲面使用 4 个窗口，包括一个含 8 张工作表的工作簿、两个矩阵簿和一个图页。自定义脚本新增窗口时，请参阅[版本和窗口管理](references/workflows.md#版本和窗口管理)。

三维模板默认保留单个原生图例，可整体拖动和双击改字。保留 `\l(n)` 引用，图例样例就能跟随曲线变色。原生三维 PDF 可能包含位图，编辑请使用 OPJU。窗口数量和 PDF 检查结果记录在 Check.json 或 Proof.json 中。

## 作为 Codex Skill 使用

在项目根目录执行以下命令。若已有同名技能，请先保留本地修改。

```powershell
git clone https://github.com/weny11/origin-thermal-surface.git .agents/skills/origin-thermal-surface
```

附上参考图和数据后，可以这样描述任务。

> 用 $origin-thermal-surface 根据这份 CSV 和参考图生成 Origin 工程。保留可编辑的曲线和图例，检查图例是否遮挡边框，保存重开后导出 PNG 和 PDF。

## 直接使用脚本

绘图和工程编辑需要 Windows、PowerShell 7 和支持 COM 的 Origin 桌面版。以下命令在仓库根目录执行。

先列出已有工程的图页、图层和绘图项。将路径换成自己的工程。

```powershell
& ./scripts/Export-OriginProject.ps1 -Source ./study.opju -ListOnly
```

也可以从带列名的 UTF-8 数值 CSV 开始。下面的示例使用第一列作为 X，其余列作为 Y，先检查数据，再生成可编辑工程。

```powershell
& ./scripts/New-OriginXY.ps1 -Source ./series.csv -CheckOnly
& ./scripts/New-OriginXY.ps1 -Source ./series.csv -Style LineSymbol -OutputDir ./output
```

| 任务 | 使用说明 |
| --- | --- |
| 局部修改 OPJU、按图页导出、编辑后核验 | [已有工程](references/workflows.md#已有工程) |
| 选择数据列、曲线类型与颜色 | [从 CSV 建二维图](references/workflows.md#从-csv-建二维图) |
| 查看差异图、滑动比较原稿和校样 | [图稿校对](references/workflows.md#图稿校对) |
| 三维温度曲面、原生关联图例和矢量稿 | [热曲面专用说明](references/thermal.md) |

### 输出说明

- PDF 校对需要可通过 PATH 调用的 Poppler `pdftoppm`。离线 HTML 校对页内含两幅完整图像，分享前请检查内容。
- 热曲面的独立矢量稿使用 Python 3 标准库、宋体和 Times New Roman，从同一份数据另绘。Origin 内的手工调整不会自动更新到该文件。
- 旧版 ThermalV5、ThermalV6 脚本保留了模拟数据和固定调色板路径。使用实测数据时请参阅热曲面专用说明。

## 验证工具

```powershell
& ./scripts/Test-OriginWorkflow.ps1
& ./scripts/Test-ThermalData.ps1
& ./scripts/Test-SurfaceLayout.ps1
```

为第一条命令加上 `-WithOrigin` 可在独立测试工程中验证改数、改色、保存和重开。
