# HANDOFF · 工程交接

数据截至 2026-12-08。本篇面向接手者（人或 AI），给出工程入口、进度快照、强制工作流、验证命令、Git 使用、Godot 编辑器关联导览、已知缺口与下一步建议。事实来源为 `tools/validate_defs.py`、`tools/check_file_registry.py`、`scenes/main.gd` 自检、`git status` 与源码核对。**本篇是唯一交接文档**；工作区根旧副本已移入工程外归档。

---

## 1 开工前必读

按顺序读取，不得跳过前置项。

| 序 | 对象 | 作用 |
|---|---|---|
| 1 | 项目级 skill `ringcosmo-godot-workflow` | 强制六步工作流、授权矩阵、调查取证规则、验收标准 |
| 2 | `README_AI.md` | 规则权威源：全文件职责、变更流程、故障对照、未实现与禁区 |
| 3 | [`00-进度与路线.md`](00-进度与路线.md) | 全局快照、系统成熟度、已做待做、下一步优先级与开工顺序 |

流程与循环的逐步落点按需查阅 [`15-系统流程与循环.md`](15-系统流程与循环.md)，不列入开工前必读。

**强制规则**：参与本工程的 Godot 相关工作时，先加载 skill `ringcosmo-godot-workflow`，再按六步工作流执行。未获审批不得写代码。规则冲突时以用户当次指令为准，并声明冲突条款。

skill 位置：`C:/dshharness-workarea/.workbuddy/skills/ringcosmo-godot-workflow/`。只含 `SKILL.md`（约束条款、工作流、验收命令、架构红线）与 `references/workflow.md`（工作流细则与模板）。工程规则全文只有项目内 `README_AI.md` 一份，skill 不保存副本；条款与项目现状冲突时以项目现状为准，并修订 skill 条款。

Git 使用见 §9；Godot 编辑器内哪些关联能看懂、哪些无法实现见 §10。

---

## 2 工程入口

| 项 | 值 |
|---|---|
| 工作目录 | `C:/dshharness-workarea/RingCosmo/ring-cosmo` |
| 引擎 | Godot 4.7.2 stable（Steam 版） |
| Godot 可执行文件 | `C:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe` |
| Python | `C:/Python314/python.exe`（含 Pillow） |
| 分辨率与拉伸 | 1600×900，`canvas_items` |
| 启动链 | `project.godot` → `scenes/title.tscn` → 新游戏 → `scenes/game.tscn` |
| 自检场景 | `scenes/main.tscn`，跑完 `quit()` |
| 主循环 | `view/game_screen.gd`，30 Hz 固定步长累加器 |

场景分三层：`BG`(CanvasLayer −1) 背景、世界层根下的 `Camera` + 各视图、`UI`(CanvasLayer 2) 全部 Control。新增 UI 必须挂 `UI` 层，挂在世界根节点下的 Control 会跟随摄像机缩放平移。

---

## 3 进度快照

| 指标 | 实测值 |
|---|---|
| 工程脚本（`.gd`） | 94（含 `addons/` 2 个；不含 `build/godot/` 下 2 个构建产物） |
| 场景（`.tscn`） | 11（`scenes/` 9 + `art/rigs/` 2） |
| Def | 150 个，34 种类型，校验通过 |
| 文件登记 | 201 个受管文件，未登记 0（含 `addons/`、`art/rigs/`、`assets/config/`） |
| 版本控制 | git，分支 `main`，首次基线提交；`.gitignore` 排除 `.godot/`、`build/`、临时日志与截图 |
| 编辑器可跳转脚本 | 89 / 94 有 `class_name`（+ `SceneRefs`）；4 个 autoload 与 1 个构建产物脚本不注册 |
| 自检 | 6 个 `*_SMOKE_PASS`，退出码 0 |
| 本地化 | `zh_CN.json` 162 键、`en.json` 152 键（递归叶子） |
| 美术 | 占位图，PIL 生成；正式美术未开始 |
| 验收截图 | `_screenshots/` 46 张，非运行时资产 |

系统成熟度分三档：

- **已做**：Def 管道与校验、船体六层网格、基架/地板选块、墙与门、设施形状与缓存、建造经济、寻路与舱室、Pawn 四层、权限三分支、工作优先级、状态效果、属性管道、需求自助闭环、作息管制、氧气供给、选择与下令、信息面板、建造结构层、Architect 建筑栏、拆除、资源 Def 化、悬浮卡与详情大窗、温度模型、消息与右键菜单、设置与日志、快捷键与 Esc、小人语音、舰船布局、布局调试、相机。
- **部分**：三阶段帧（`Simulation` 未接主场景）、建造队列（暂停/优先级/指派未做）、管线与跨层伤害（无布线 UI）、质量与船体运动（无推进输入）、残骸与打捞（无表现）、Pawn AI 闭环（`plan/apply` 未接主场景）、叙事者/事件、星域/采集、烹饪/物流/炮塔。
- **未做**：存档、Mod 扫描、正式多线程。

---

## 4 强制工作流

| 步 | 名称 | 放行条件 |
|---|---|---|
| 1 | 明确用户要求 | 指令逐条编号；无自行扩大项；模糊项已列出 |
| 2 | 阅读文档参考 | 读 `docs/README.md` → 对应篇目 → `README_AI.md` §4 → 涉及源码；改动生效点定位到具体文件与行 |
| 3 | 复核方向并审批 | 提交改动对象、做法、参数、风险、不做的项；收到明确批准 |
| 4 | 执行与沟通 | 实施获批方案；遇困难、不理解、重复劳动立即停手并报告 |
| 5 | 完成文档 | 同步 `docs/` 对应篇目与 `README_AI.md` §4；数值改动重跑 `balance_report.py` |
| 6 | 交付 | 全量自检通过；汇报证据、未达成项、下一步 |

细则与模板见 skill 的 `references/workflow.md`。禁止跳步情形、授权矩阵、文风要求见 `SKILL.md` §2–§3。

---

## 5 验证命令

工作目录：`C:/dshharness-workarea/RingCosmo/ring-cosmo`

| 用途 | 命令 | 通过标准 |
|---|---|---|
| 全量自检 | `godot --headless --path . res://scenes/main.tscn` | 6 个 `SMOKE_PASS`、退出码 0 |
| 注册新 `class_name` | `godot --headless --path . --editor --quit` | 退出码 0 |
| 单文件语法检查 | `godot --headless --path . --check-only --script res://<path>.gd` | 退出码 0 |
| 进入游戏 | `godot --path . --resolution 1600x900 res://scenes/game.tscn` | 可停留演示船 |
| 场景截图 | `godot --path . --resolution 1600x900 res://scenes/<x>.tscn -- --shot out.png --shot-delay 1.4` | 产出 png |
| Def 校验 | `python tools/validate_defs.py` | 退出码 0 |
| 文件登记校验 | `python tools/check_file_registry.py` | 退出码 0 |
| 选块逻辑自检 | `python tools/autotile.py --selftest` | 退出码 0 |
| 选块对拍 | `godot --headless --path . --script res://tools/parity_check.gd` | 无 diff |
| 数值总览重生成 | `python tools/balance_report.py` | 生成 `docs/11-数值总览.md` |
| 详日志进游戏 | `godot --path . --resolution 1600x900 res://scenes/game.tscn -- --verbose` | 打印布局 ASCII 与舱室表 |

新建 `.gd`、`.tscn`、`.py`、`.json`、`.md` 文件必须在 `README_AI.md` §4 登记职责，登记校验退出码 0 方可交付。`docs/11-数值总览.md` 由脚本生成，禁止手改。

---

## 6 已知缺口与缺陷

### 6.1 交互缺口

- 选择器缺双击同格全选、中键点击；`float_menu` 禁用项尚无实际用例。
- 建造队列的暂停、优先级、手动指定建造工已接；施工动画未做（P2-3）。
- `crew` 页签已出名册（头像 / 名字 / 性别 / 种族 / 芯片 / 工作 / 心情 / 健康）；多选给汇总与「命令」待命，批量指令只此一种。
- 工作矩阵仅「建造」参与派工；搬运 / 烹饪 / 医疗改动不生效。
- 设施行为仅到「用一段时间回需求」；供电、储物、烹饪产出的物品链未接。
- 右键菜单仅有「前往交互」与「拆除（返还 50%）」。

### 6.2 表现缺口

- 管线仍为 16 mask 占位线；5 形态素材已按指令删除。
- 墙无圆角、无破损态、无受击反馈；设施无工作动画，无音效层。
- 残骸漂离、殉爆、泄漏、战斗无视觉表现。

### 6.3 系统缺口

- 存档、Mod 扫描、正式多线程仅留接口。
- 质量/船体运动、叙事者、星域未接主循环；无推进输入，船默认静止。
- `core/simulation.gd` 的三阶段帧未被主场景采用，两套 30 Hz 累加器并存。
- 事件系统无 UI 通知层。

### 6.4 工程卫生

- `view/frame_preview.gd`、`view/demo_panel.gd`、`view/pipe_menu.gd` 为调试遗留；删除前须改 `main.gd` 的自检引用。
- ~~拆除逻辑重复~~ 已合并为 `_demolish_at`；30 Hz 频率常量已统一，`Simulation.advance()` 未接入。
- 自检仅覆盖 headless 数值，不含 UI 交互回归。
- `view/status_corner.gd` 第 82 行注释残留「季节天气占位」，实际显示已为深空真空。
- 工程根 17 个 `_*.log` 待逐项确认归档；`docs/13-工程总盘点.md` 等已归档到工程外；`docs/12-脚本与算法总盘点.md` 于 2026-12-08 归档，价值内容并入 `README_AI.md` §4.12 / §4.13。

---

## 7 下一步建议

按「先补闭环，再上表现」排序。代价为相对量级，非工期。

| 方向 | 内容 | 代价 |
|---|---|---|
| 拆除逻辑合并 | 抽出 `_demolish_at(cell, layer)`，统一返还/作废/播报 | 小 |
| 建造闭环收口 | 暂停 / 优先级 / 施工动画 / 建造工指派 | 小 |
| 统一步进入口 | 游戏场景改走 `Simulation.advance`，合并两套累加器 | 小，须先补自检 |
| 任务注册表 | `FrameGrid` 设施 → `PawnAI` 任务表，去硬编码 | 中 |
| 设施组件化 | 抄 RimWorld `ThingComp`，生命周期钩子由 `FrameGrid` 触发 | 中 |
| 管线交互 | 布线模式复用 `BuildGhost` 形状预览 | 中 |
| 事件可见化 | 通知条 + 事件卡 + 强度可读化 | 中 |
| 战斗与损伤表现 | 炮塔瞄准、命中闪白、泄漏雾、爆炸火光，可先假数据 | 中 |
| 存档 | `game/` 全 RefCounted，序列化条件有利；需版本号与迁移函数 | 中 |
| 正式美术替换 | 按 `art/白模规格基准.md` 逐组覆盖同名 png | 大，外部依赖 |

---

## 8 注意事项

1. 世界观为宇宙船：无天气；温度分舱内 20°C / 失压 −40°C / 舱外 −270°C，船外即标准宇宙温度。禁止硬抄地表天气文案。
2. 建筑栏、工作面板、底栏、头像条、资源列按 RimWorld 形态实现；新增 UI 先读 04 篇「挂在哪个层」。
3. 改数值：改 `defs/` → `python tools/balance_report.py` → `validate_defs.py`；禁止手改 11 篇。
4. 改选块：改 `tools/autotile.py` → 同步 GDScript → `parity_check.gd` 对拍。
5. 删除、移动、重命名、归档须逐次确认并给回退方式；优先移动归档而非删除。
6. 事实与文档冲突时以代码与命令输出为准，并当次修正文档。
7. 唯一交接文档为项目内 `docs/HANDOFF.md`；工作区根 `HANDOFF.md` 已移入 `C:/dshharness-workarea/RingCosmo/_docs_archive/workspace/`，不再维护，回退=移回原绝对路径。

---

## 9 Git 使用

| 项 | 值 |
|---|---|
| 仓库根 | `C:/dshharness-workarea/RingCosmo/ring-cosmo`（= Godot 项目根） |
| 分支 | `main`；首次提交为基线，未配置远端 |
| 提交身份 | `Chaos_Florence` <38845163+luo2f@users.noreply.github.com>（全局配置） |
| 排除 | `.godot/`（18 MB 导入缓存）、`build/`（Def→`.tres` 构建产物）、`_*.log`、`_debug/`、`_screenshots/`、`/*.png` 临时截图、`export_presets.cfg` |
| 必须提交 | `project.godot`、101 个 `.gd`（工程 99 + `addons/` 2，不含 `build/godot/` 下 2 个构建产物）、11 个 `.tscn`、45 个 JSON、627 张 `.png`、629 个 `.import`、104 个 `.gd.uid`、28 篇 `.md` |
| 工程外不入库 | `RingCosmo/_docs_archive/`、`_ref-*`、外层 `_source` 与 `_screenshots/` |

常用命令（工作目录 = 仓库根）：

| 用途 | 命令 |
|---|---|
| 查看状态 | `git status --short` |
| 提交改动 | `git add -A && git commit -m "<条文式说明>"` |
| 查看基线 | `git log --oneline` |
| 确认忽略 | `git status --short --ignored` |

1. `.godot/` 由 Godot 首次打开自动重建，不提交；`.import` 与 `.gd.uid` 必须提交，否则贴图引用与脚本 UID 丢失。
2. `build/` 是生成物，`README_AI.md` §4.8 标注不手改；不直接编辑其中文件。
3. 归档目录在工程外，不受版本控制；合并/删除文档的可逆方式为「从 `_docs_archive/` 移回原绝对路径」。
4. 提交说明按 skill §3.5：一句一事、祈使句、不写过程与评价。
5. 本机 `core.autocrlf=true`：checkout 时文本文件转 CRLF；如需全库统一 LF，另加 `.gitattributes`（本轮未做，避免扩大范围）。

---

## 10 Godot 编辑器关联导览

### 10.1 打开工程

1. Godot 4.7.2 → 导入 `project.godot`；或命令行 `godot --path . --editor`。
2. 首次打开重建 `.godot/`；`godot --headless --path . --editor --quit` 退出码 0，无脚本错误。
3. `main_scene = res://scenes/title.tscn`；F5 进标题 → 新游戏 → `res://scenes/game.tscn`。

### 10.2 编辑器内能看懂的关联

| 手段 | 落点 | 编辑器内效果 |
|---|---|---|
| `class_name` | 95 / 101 个脚本 | 跳转定义、查找引用、自动补全、类型检查 |

口径：95 / 101 为工程内全部 `.gd`（工程 99 + `addons/` 2，不含 `build/godot/` 2 个构建产物）。未注册的 6 个：4 个 autoload（`DebugLog`、`GameSettings`、`VoicePlayer`、`ShotOnArg`）避免与单例名冲突，另 2 个为 `addons/pawn_rig_editor/` 插件内脚本。
| `##` 文档注释 | 101 / 101 个脚本 | 鼠标悬停提示、脚本编辑器类参考 |
| 〔关联导览〕注释块 | 9 个入口脚本头部 | 悬停即见「读取 → 产出 → 调用方 → 扩展点」 |
| `.tscn` + `ExtResource` | 11 个场景 | 场景树可视化节点结构与脚本挂载 |
| `signal` / 类型标注 | 21 处声明、`var db: DefDatabase` | 编辑器推断连线与类型 |
| `project.godot` | 4 个 autoload、`main_scene` | 项目设置面板可见 |

9 个带导览的入口脚本：`view/game_screen.gd`、`core/def_database.gd`、`game/ship/ship_layout.gd`、`game/pawn/pawn_factory.gd`、`game/pawn/work_queue.gd`、`game/ship/build_queue.gd`、`game/pawn/pawn_ai.gd`、`core/simulation.gd`、`scenes/main.gd`。

### 10.3 编辑器内无法实现的关联（架构本质）

| # | 关联 | 为何做不到 |
|---|---|---|
| 1 | Def JSON ↔ 脚本 | `db.get_def("Rest")`、`Loc.def_label(str(room["def_name"]), db)` 是运行时字符串查表；编辑器无法跳转定义、查找引用、补全 `def_name`；44 个 JSON 只是文本 |
| 2 | 场景动态加载 | 8 处场景 `load` 已收敛为 `core/scene_refs.gd` 的 4 个 `preload` 常量，编辑器可跳转；`TITLE_SCENE` 与 `change_scene_to_file` 仍为字符串（API 只收路径） |
| 3 | Markdown 文档 | Godot 4 把 `.md` 当文本资源列出，不渲染富文本、不提供链接导航；21 篇 docs（`docs/` 15 + `docs/design/` 6）须用外部阅读器 |
| 4 | `build/godot/*.tres` | 92 个历史构建产物，内部指向 `res://defs/DefResource.gd` 与实际路径不符，运行时不读；接回来等于放弃 JSON 单一数据源，违反架构红线 §6.5 |
| 5 | 运行期才成立的调用边 | `Simulation` 三阶段帧未接主场景、`PawnAI.plan/apply` 仅自检驱动、`WorkQueue` 主循环仅接 `SOURCE_PLAYER`；编辑器里本就没有这些边 |
| 6 | 校验与自检 | Def 校验、文件登记、Python 工具链、自检场景不随编辑器启动执行，须按 §5 命令行跑 |

**根因**：彻底实现「在编辑器里跳转全部关联」需要把 Def 驱动改成 typed `Resource` 并全量静态化，涉及 44 个 JSON、全部加载代码与架构红线 §6.5（Def 驱动），不做。2026-12-08 已完成第 2 类（场景加载）收敛；依赖全图见 `docs/16-工程导航.md`。

### 10.4 会编写：加一个 Def 的最短路径

| 步 | 动作 | 落点 |
|---|---|---|
| A | 新增字段先登记 schema | `defs/_schema.json` |
| B | 写 Def 条目 | `defs/<域>/<文件>.json` |
| C | 校验 | `python tools/validate_defs.py` |
| D | 数值改动重生成总览 | `python tools/balance_report.py`（禁手改 `docs/11-数值总览.md`） |
| E | 代码取用 | `db.get_def("<defName>")`（字符串，编辑器不补全） |
| F | 回归 | §5 表中全量自检 + 编辑器导入 |

改哪个文件、走哪条流程见 [`15-系统流程与循环.md`](15-系统流程与循环.md) 的「文件 → 流程反查表」；挂哪个 UI 层见 `docs/04-界面与交互.md`。


---

*交接结束。进度与代码不一致时以代码为准；需求以用户当次指令为准。*
