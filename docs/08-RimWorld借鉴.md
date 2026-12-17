# 08 · RimWorld 借鉴

本篇合并原 `08-RimWorld借鉴.md`（本机 Steam 版随包源码/反编译）与 `08-RimWorld借鉴.md`（开源 mod 库与公开架构文章）。只记结论、映射与借鉴状态，不转贴源码。

| 来源 | 记录重点 |
|---|---|
| 本机 Steam 版 `.cs` + `Assembly-CSharp.dll` | 概念对照、已抄/没抄、效率/功能/界面判定 |
| GitHub 开源 mod 库（HugsLib、Harmony） | mod 生命周期/持久化/错峰 tick 的库级封装 |
| 公开架构文章 | ThinkTree/Job-Toil/Scribe/分区/A*/四档速度等高层机制 |

**边界**：只借鉴设计思想与机制拆解，不照抄代码。条目按「RimWorld 做法 / RingCosmo 现状 / 可借鉴点 / 适配代价」四栏写。

## 1 可读范围

| 来源 | 路径 | 状态 |
|---|---|---|
| 官方随包源码 | `RimWorld/Source/**`（43 个 `.cs`） | 直接可读，Ludeon 面向 mod 作者放出 |
| 程序集 | `RimWorldWin64_Data/Managed/Assembly-CSharp.dll`（15.7 MB，15200 类型） | 需反编译 |
| Def 数据 | `RimWorld/Data/Core/Defs/**/*.xml`（550 个） | 直接可读，字段母本 |
| 中文语言包 | `Data/Core/Languages/ChineseSimplified (简体中文).tar` | 需解包；内容是 761 条 `DefInjected`，只有 Def 字段译文，不含 UI 的 Keyed 文案 |

反编译用本机已装的 `ilspycmd`（10.1.1.8388，`C:/Users/13758/.dotnet/tools/`）：

```
ilspycmd -t RimWorld.MainButtonDef Assembly-CSharp.dll > MainButtonDef.cs
ilspycmd -l c Assembly-CSharp.dll            # 列 15200 个类型
```

产物落在 `RingCosmo/_ref-rimworld/`（**工程外、不在 `res://`**，不参与构建，不外发），分 `ui/` 与 `framework/`。
只做本地阅读，代码按理解重写，不整段搬运——C#/Unity 源码搬进 Godot/GDScript 本来也跑不了。

## 2 概念对照

| RimWorld | 本项目 | 说明 |
|---|---|---|
| `Def` / `DefDatabase<T>` / `DefOf` | `RingDef` / `DefDatabase` | 同名同职责 |
| `defs/**/*.xml` | `defs/**/*.json` | 数据外置，schema 校验 |
| `ThingDef` + `BuildableDef` | `StructureDef` | 建造物的字段母本 |
| `DesignationCategoryDef` | `BuildCategoryDef`（新增） | 建筑面板分类 |
| `MainButtonDef` / `MainButtonWorker` | 底边栏按钮（待 Def 化） | 见 §5 待抄 |
| `ITab` / `MainTabWindow_Inspect` | `InfoPanel` 六维页签（属性/状态/需求/心情/健康/装备） | 架构同形，见 §3.3 |
| `Toil` / `JobDriver` | `PawnAI.plan/apply` | 未抄，见 §4.1 |
| `ThingComp` / `CompProperties` | 无 | 未抄，见 §4.2 |
| `ReservationManager` | 无 | 未抄，见 §4.3 |
| `Bill` / `BillStack` | 无 | 未抄，见 §4.4 |
| Tick 节拍 | 30 Hz 固定步长；1 游戏天 = 30000 ticks = 1000 现实秒（`world_clock.gd`） | 量级同，架构同 |

## 3 已抄

### 3.1 建筑分类（`DesignationCategoryDef` → `BuildCategoryDef`）

原实现：`MainTabWindow_Architect` 用 `DefDatabase<DesignationCategoryDef>.AllDefs.OrderByDescending(order)` 生成分类按钮，按钮 32 px 高、两列排布，点已选分类即取消选择，分类无可用设施时提示 `NothingAvailableInCategory`。

抄的部分：

| 项 | 原实现 | 本项目 |
|---|---|---|
| 分类数据 | `DesignationCategoryDef`（`order` + `label`） | `BuildCategoryDef`（`order` + `label`），`defs/ui/build_categories.json` 8 条 |
| 设施归类 | `BuildableDef.designationCategory` | `StructureDef.category`（ref，缺省落 `Misc`） |
| 类内排序 | `BuildableDef.uiOrder`，默认 `2999` | `StructureDef.uiOrder`，默认 `2999`（同值） |
| 空分类 | 灰显 | 不显示页签（本面板是唯一入口，灰页签没有意义） |
| 已选分类再点 | 取消选择、列表关闭 | 不取消（列表就是本面板，取消后无处挑设施） |
| 分类按钮排布 | 2 列 × 32 px | 单排 × 26 px（面板是横长大的，2 列反而窄） |
| 排序方向 | 降序 | 升序（`10/20/30` 递增好读） |

新建：`defs/ui/build_categories.json`、`defs/_schema.json::BuildCategoryDef`、`view/build_panel.gd` 的页签逻辑。
`grid` 固定 4 列，切分类时只改子节点 `visible`，`GridContainer` 自动重排——切页签不重建按钮，面板宽高不跳。

### 3.2 面板不透明

原实现所有面板都是 `Widgets.DrawWindowBackground` 不透明贴图。本项目建筑面板原先 alpha 0.98，背后 `TopLabel` 的字会透过来；已改 `1.0`。

### 3.3 检视面板与 ITab（本项目 InfoPanel 本来就同形）

原实现：`MainTabWindow_Inspect` 常驻屏幕底部，`InspectPaneUtility.PaneHeight = 165`；页签按钮 30 px 高，右对齐，从 `PaneWidth - 72` 往左排；页签内容画在 `PaneTopY` 之上——**按钮在下、内容往上长**。

本项目 `InfoPanel` 独立做成同一套：摘要面板在下、按钮行居中、详情弹框向上生长。尺寸取值不同（152 / 34），结构一致，因此本次不改。

一处可抄未抄：`ITab.StillValid` 每帧校验页签是否仍适用（换选中目标时自动切走无效页签）。本项目用「选中变化即清空当前维度」实现同等效果，代价是切回来要重新点。

### 3.4 其它取值

| 项 | 原值 | 用处 |
|---|---|---|
| `MainButtonDef.ButtonHeight` | 35 | 底边栏高度基准，抄进 §5 待抄项 |
| `MainButtonWorker.DoButton` | 标签宽度 > `0.85 × 按钮宽` 时换缩短标签 | 窄按钮防溢出 |
| 图标 | 32 px 居中，悬停偏移 `(2,-2)` | 按钮悬停反馈 |
| 悬停提示 | 标题染黄 + 空行 + 描述 | 与 `BuildPanel` 现有小窗一致，不改 |
| `BuildableDef.resourcesFractionWhenDeconstructed` | 0.5 | 拆除返还，已抄：`game_screen.DEMOLISH_REFUND = 0.5`，建筑栏命令与右键菜单双入口 |

### 3.5 第二轮抄入（效率/功能/界面评估后落地）

| 项 | 原实现 | 本项目落点 |
|---|---|---|
| 消息堆叠 | `Verse.Messages`：左上 `(140,16)`、行距 26、最多 12 条、同文本不新增而是 `ResetTimer`+`Flash` | `view/message_log.gd`；左上 (24,16)、宽 380、同样「重复即刷新+闪烁」 |
| Esc 分级 | `WindowStack.Notify_PressedCancel`：从栈顶往下找第一个 `closeOnCancel` 的窗口关掉 | `game_screen._cancel_layer()`：右键菜单 → 维度弹框 → 页签面板 → 回标题 |
| 快捷键表 | `KeyBindingDef`：动作 → 主/副键 + 显示文本 | `core/key_bindings.gd`；F1/F2/F3 切页签、P 管线、Q/E 旋转、Esc 取消；底边栏按钮带 `（F1）` 后缀 |
| 右键菜单 | `FloatMenu` + `FloatMenuOption`：选项、禁用原因、贴边处理 | `view/float_menu.gd`；点设施出「前往交互 / 拆除」，点空地仍是直接下令 |
| 拆除返还 | `BuildableDef.resourcesFractionWhenDeconstructed = 0.5` | `game_screen.DEMOLISH_REFUND = 0.5`，同格待建任务一并作废 |
| 工作优先级 | `Pawn_WorkSettings`：`0` 关、`1` 最高…`4` 最低、默认 3、初始最多激活 6 项 | `game/pawn/work_settings.gd` + `view/work_panel.gd`；建造派工按优先级取人，同级比距离 |
| 状态效果 | `Hediff`：绑部位、阶段、每 tick 生效 | `game/pawn/hediff.gd`；由需求阈值驱动（饥饿<0.2 → 饥饿耐难），不再是剧情硬塞 |
| 属性管道 | `StatWorker` + `StatPart`：`(base + offset) × factor` | `game/pawn/stat_block.gd`；建造速度走管道，面板「属性」维度显示拆解 |

实测（注入验证）：饥饿 0.24 → 2 秒内触发 `Malnourished` → 建造 `10.0 → 8.5` → 派工按优先级取人 → 完工消息 → 拆除返还「材料×1」。

## 4 没抄

### 4.1 Toil / JobDriver（AI 任务序列）

原实现：一个 Job = 一串 `Toil`，每个 Toil 带 `initAction` / `tickAction` / `endConditions` / `finishActions` / `atomicWithPrevious` / `defaultCompleteMode`，`JobDriver` 负责推进与收尾。

不抄的原因：**能看懂，但落地要重写 `PawnAI` 与建造派工**，属于行为替换而非新增。现在 `plan/apply` 只有四种硬编码站点，换成 Toil 序列收益在于「任务可组合」，代价是建造、交互、行走三条路径同时改，且没有自动化回归（自检只覆盖数据层）。

下一步条件：先给 `PawnAI` 补任务注册表（站点由设施 Def 推导），再抽 Toil。

### 4.2 ThingComp / CompProperties（组件化）

原实现：Def 里放 `comps: List<CompProperties>`，Thing 实例化时为每条 comp 建 `ThingComp`，生命周期钩子 `PostSpawnSetup` / `CompTick` / `PostDestroy` / `ReceiveCompSignal`，`SpecialDisplayStats` 往检视面板加行。

不抄的原因：**设施还没有任何行为**，加空钩子就是死代码。真要有消费方，第一个该抄的是 `CompForbiddable`（设施可禁用），但它需要右键上下文菜单（`FloatMenu`），而右键当前已绑定「下令前往」，冲突要先解决。

### 4.3 ReservationManager（目标预约）

原实现 22 KB，两乘员抢同一目标时用预约表互斥，带优先级抢占与失效清理。

不抄的原因：现在只有 2 个乘员、1 个建造队列，`BuildQueue.job_of(pawn)` 已经起到「一人一活」的作用，没有并发抢占场景。乘员数上到 8 以上再抄。

### 4.4 Bill / BillStack（工作台配方）

原实现：工作台的配方单，带重复模式（做 N 个 / 做到 N 个 / 无限）、材料、技能门槛、暂停。

不抄的原因：没有生产系统，炉灶与配餐机只是 Def 里的名字（`defs/meals/meals.json` 有餐食但无配方链）。要先有物品与配方 Def，再谈 Bill。

### 4.5 其它

| 项 | 为什么没抄 |
|---|---|
| Unity IMGUI（`GUI.*` / `Widgets.*` / `Listing_Standard`） | 引擎与绘制模型不同，Godot 用 `Control` + `draw_*` |
| `ContentFinder` / `ModContentPack` 资源路径 | 本项目贴图走 `res://art/` 直读 |
| DefInjection / PatchOperation | 本项目 Mod 扫描未实现，只有接口 |
| `PawnRenderTree`（分部件渲染树） | 已部分借鉴：`PawnViewLayers` 读配置按 z 序分层绘制（头/发前后/身体/预留饰品装备），各部位独立；见本篇 §7–§9 与 `assets/config/pawn/default.json`。未抄其动态节点树与条件层 |
| 地形/屋顶/温度/光照 | 超出 Demo 范围 |
| `ThinkTree` 决策树 | 现在需求→任务是一层 if，没有多层决策需求 |

## 5 下一步可抄（按代价升序）

| 项 | 内容 | 前置 | 代价 |
|---|---|---|---|
| ~~消息堆叠~~ | 已抄，见 §3.5 | — | 已完成 |
| ~~Esc 分级~~ | 已抄，见 §3.5 | — | 已完成 |
| ~~快捷键表~~ | 已抄，见 §3.5 | — | 已完成 |
| ~~右键菜单~~ | 已抄（前往/拆除），见 §3.5 | — | 已完成 |
| ~~工作优先级矩阵~~ | 已抄，建造派工已接，见 §3.5 | — | 已完成 |
| ~~状态效果~~ | 已抄（需求驱动），见 §3.5 | — | 已完成 |
| ~~属性管道~~ | 已抄（两段式），见 §3.5 | — | 已完成 |
| 底边栏 `MainButtonDef` 化 | 按钮由 Def 生成（`order` / `label` / `icon` / `hotKey`），宽度 = 屏宽 / 可见数，最后一个吃余量 | 无 | 小 |
| 页签 `StillValid` | 换选中目标时自动切到有效页签，而不是清空 | InfoPanel 有多个目标类型 | 小 |
| ~~`BuildableDef.resourcesFractionWhenDeconstructed`~~ | 已抄（拆除返还），见 §3.5 | — | 已完成 |
| `CompForbiddable` | 设施禁用 + 右键菜单 | `FloatMenu` | 中 |
| 任务注册表 + Toil | 设施 Def 声明任务点 → Toil 序列 | 设施行为需求 | 中 |
| `ReservationManager` | 目标互斥 | 乘员数 ≥ 8 | 中 |
| `Bill` / 配方链 | 生产系统 | 物品 Def | 大 |


## 6 二轮深挖（效率 / 功能 / 界面）

第二轮按「效率、功能、界面」三条线补扒。每条给出：原实现机制、本项目现状、**建议判定**。

### 6.1 效率

| 机制 | 原实现 | 本项目现状 | 判定 |
|---|---|---|---|
| 分块脏重绘 | `Section` 把地图切成 **17×17** 块，每块持有 `ulong dirtyFlags` 按层记脏；`DrawSection()` 只 `RegenerateDirtyLayers()` 再逐层 `DrawLayer()` | `ShipView._draw` 一次重画全船，约 156 次绘制（54 基架 + 54 地板 + 34 墙 + 1 门 + 13 设施）；只在世界变化时触发 | **不抄**。格数 ≥ 32×32 且每帧有变化（火/爆炸/破损）才值得 |
| 分桶 tick | `TickList` 三档：Normal=1、Rare=250、Long=2000，各一份列表；注册/注销先入暂存队列，遍历结束再合并 | 30 Hz 全量遍历所有实体 | **不抄**。实体数 ≥ 200（火、植物、状态效果）再抄 |
| 格索引数组化 | `CellIndices`：`index = x + z * sizeX`，格数据存 `uint[]`/`ushort[]` 等平面数组 | `FrameGrid.cells` 是 `Dictionary<Vector2i, Dictionary>`，每次取格两次哈希 | **可选微改**。无风险但触碰 `FrameGrid` 核心，收益在当前规模不明显 |
| 区域寻路 | `RegionMaker` / `Region`：先划 1 格宽连通区域，跨区走 region link，区内才跑 A* | `NavGrid` 直接 AStar2D 全图 | **不抄**。地图 ≥ 64×64 或每 tick 多次寻路再抄 |
| 绘制合并 | `GraphicMeshSet` 把同材质格合并成一次 `DrawMesh`，一个 section 一层一次调用 | 逐格 `draw_texture_rect_region` | **不抄**。Godot 对应解法是 `MultiMesh2D` 或把静态层烘焙成大图 |
| 容器池 | `ListPool` / `HashSetPool` / `ArrayPool`（`GenCollection`），避免每帧 new | GDScript 侧按需分配，无池 | **不抄**。GC 压力在 GDScript 里形态不同 |

结论：效率类全部属于「等规模上来再做」。当前 11×8 / 2 乘员，瓶颈在别处；硬抄会引入分块、脏位、池三层间接，反而难调。

### 6.2 功能

| 机制 | 原实现 | 本项目现状 | 判定 |
|---|---|---|---|
| 工作优先级矩阵 | `Pawn_WorkSettings.priorities` 是 `DefMap<WorkTypeDef,int>`：0=关，1 最高 … 4 最低，默认 3；`WorkGiversInOrderNormal` = 按优先级展开 `WorkGiver`，逐个 `ShouldSkip()` 过滤 | `PawnAI.plan()` 硬编码 4 个站点，无优先级、无工种 | **值得抄**，是「工作」页签的实质内容，也是 AI 从写死升级的入口 |
| 状态效果 | `Hediff`（868 行）：可叠加、绑部位、有 `severity` 与阶段、每 tick 生效、有免疫与治疗 | `PawnHealth` 只有血量 + 轻/重伤两级 | **值得抄**。中毒、感染、缺氧、止痛都要它 |
| 属性计算管道 | `StatWorker` + `StatPart`：`offset` / `factor` / 曲线 / 后处理多段修改器，`StatRequest` 携带上下文 | 心情与状态效果已作为 `StatBlock` 的 factor part，装备负重接在 `Locomotion.speed`；尚未做成带 key 的通用管道 | **值得抄**。做成 keyed 后才好让装备影响任意属性 |
| 存储区 | `Zone_Stockpile`：区域 + 允许物品类别 + 优先级 | `FrameGrid.add_item` 直接塞格 | 值得抄（中） |
| 配方单 | `Bill` / `BillStack`：做 N 个 / 做到 N 个 / 无限、材料、技能门槛、暂停 | 无 | 等生产系统 |
| 房间评分 | `RoomStat`（beauty / impressiveness / cleanliness / space）+ `RoomStatWorker` | `RoomDetector` 只判功能（Bedroom/Bridge） | 值得抄（中），心情系统要用 |
| 确定性随机 | `Rand` + `PushState/PopState` 种子栈 | `sector_gen` 用固定 seed，无统一封装 | 值得抄（小） |
| 决策树 | `ThinkTreeDef` 可配节点树 | `plan()` 单层 if | 等任务表成型 |
| 目标预约 | `ReservationManager` | 无 | 乘员 ≥ 8 再抄 |

### 6.3 界面

| 机制 | 原实现 | 本项目现状 | 判定 |
|---|---|---|---|
| 消息堆叠 | `Messages`：左上 `(140,16)`、行距 26、最多 12 条；同文本 + 同目标**不新增**，改为 `ResetTimer` + `Flash` + 响一声；`CollidesWithAnyMessage` 让其它 UI 避让；鼠标悬停变半透明 | 只有 `print` 与底部一行 hint | **最该抄**。建造完工、拒绝理由、事件全该走它 |
| 右键菜单 | `FloatMenu` + `FloatMenuOption`：选项带图标/禁用原因/排序 | 右键 = 前往 / 交互，类别固定 | **该抄**，但需先定义可交互项（拆、禁、优先、指派） |
| 窗口栈 | `WindowStack`：栈式窗口、点击外部关闭、`Notify_PressedCancel` 从栈顶往下找第一个 `closeOnCancel` 的窗口关掉、`MouseObscuredNow` / `AnyWindowAbsorbingAllInput` 判输入归属 | `Esc` 直接回标题 | **该抄最小版**：Esc 分级（取消建造 → 关面板 → 回标题） |
| 快捷键 | `KeyBindingDef`：可重绑、主/副键、按钮上显示热键 | 只有硬编码 `P` / `Esc` | 该抄（小） |
| 提示统一 | `TooltipHandler`：按 `uniqueId` 收集，按优先级排序，2 px 间距堆叠，边界夹取 | `BuildPanel` 自带一份，`InfoPanel` 没有 | 该抄（小） |
| 布局游标 | `Listing`：`curX`/`curY` 游标 + 超界自动换列 + `Indent` / `Gap` / `GapLine` | 手写像素坐标（`_layout()`） | 可选，Godot 容器已覆盖大半 |
| 快速搜索 | `QuickSearchWidget`：分类内搜索，无匹配分类灰显 | 无 | 设施上 30 种以后再抄 |
| 页签有效性 | `ITab.StillValid` 每帧校验 | 选中变化即清空当前维度 | 已用等价实现，不改 |

### 6.4 建议顺序（1–7 已完成，见 §3.5；8 仍搁置）

| 序 | 项 | 收益 | 代价 | 前置 |
|---|---|---|---|---|
| 1 | 消息堆叠（`Messages`） | 所有系统第一次有可见反馈 | 小 | 无 |
| 2 | Esc 分级（`WindowStack` 最小版） | 不再误触回标题 | 小 | 无 |
| 3 | 快捷键表（`KeyBindingDef` 简化版） | 建筑/工作/人员可直接按键 | 小 | 无 |
| 4 | 右键菜单（`FloatMenu`） | 右键从「只能前往」变成操作入口 | 中 | 先定可交互项 |
| 5 | 工作优先级矩阵（`WorkTypeDef`） | 「工作」页签落地 + AI 入口 | 中 | 任务注册表 |
| 6 | 状态效果（`Hediff`） | 伤势/中毒/缺氧可表达 | 中 | 无 |
| 7 | 属性管道（`StatWorker`） | 装备与心情影响属性 | 中 | 无 |
| 8 | 分块重绘 / 绘制合并 | 大船不卡 | 大 | 格数上来 |



## 7 库类 mod

### 7.1 HugsLib（UnlimitedHugs，v9.0.0）

RimWorld 社区的事实标准前置库，大量 mod 依赖它。可借鉴的是"库 mod 如何给上层提供稳定骨架"。

| 机制 | RimWorld / HugsLib 做法 | RingCosmo 现状 | 可借鉴点 | 适配代价 |
|---|---|---|---|---|
| Mod 基类生命周期 | `ModBase` 提供 `EarlyInitialize` → `Initialize` → `Loaded` → `WorldLoaded` → `Tick` 的分阶段钩子，mod 继承后挂各自逻辑，不由 mod 自己找时机 | 无 mod 系统；启动链在 `main.gd` 一次性跑完自检 | 若将来做 Mod 扫描，用分阶段生命周期替代"各 mod 自己 `_ready` 抢顺序" | 大（前置：Mod 扫描，08 §4.5 未实现） |
| 持久化设置 | `ModSettingsPack` 把设置按 mod 分命名空间，提供 `GetBool/GetInt/GetFloat` 带默认值与类型校验，统一落盘 | 无设置持久化；`GameSettings` 只有运行时内存 | 设置按系统分命名空间 + 带默认值读取，避免散落全局单例 | 中（前置：存档系统，HANDOFF 列为未做） |
| `UtilityWorldObject` | 需要每 tick 跑但不属于任何 Thing 的全局逻辑，继承 `UtilityWorldObject` 由库统一 `Tick` 调度、随存档序列化 | 全局 tick 走 `Simulation` 三阶段（`main.gd` M0 自检），无"世界级对象"抽象 | 给"叙事者/经济/时钟"这类无实体系统一个统一挂载与存档点 | 中 |
| 错峰 recurring tick | HugsLib `TickScheduler` 支持 `EveryNTicks(action, interval)` 与一次性 `AfterTicks`，集中管理错峰回调 | 固定 30 Hz 全量步进；无错峰回调注册 | 事件/日志清理/周期性经济结算用错峰注册，别塞进每 tick 主循环 | 小（可先做轻量版） |
| 更新新闻 | 版本升级时推送一次性 changelog 弹窗 | 无 | 低优先，Demo 单机不涉及版本迁移 | 大 |
| 日志/异常归集 | 统一 `HugsLib Logger`，按 mod 前缀分类，异常不炸主循环 | `print` / `push_error` 散落各脚本 | 若做 Mod 系统，统一日志前缀便于定位第三方 mod 错误 | 小 |

### 7.2 Harmony（0xTRrB 等，运行时 patch）

运行时修改 IL 方法的库，RimWorld mod 用它改官方行为而不改源码。

| 机制 | Harmony 做法 | RingCosmo 现状 | 可借鉴点 | 适配代价 |
|---|---|---|---|---|
| Prefix / Postfix / Transpiler | 三种 patch：方法前插、方法后插、IL 指令重写 | 无运行时 patch 需求；GDScript 不支持改已编译方法 | **不抄**：引擎语言形态不同 | —（排除） |
| Patch 冲突检测 | 多 mod patch 同一方法时的优先级与冲突告警 | 无 Mod 系统 | 若将来支持 Mod，需设计"修改点注册表"替代 Harmony 的 patch 冲突管理 | 大 |

**结论**：Harmony 整体不属于可借鉴范围（GDScript 无 IL patch），仅"多方修改同一逻辑的冲突管理"作为未来 Mod 系统设计参考记一笔。

---



## 8 机制类（官方高层机制，来自公开架构文章）

这些机制 Ludeon 未随包放出源码，描述来自公开技术文章与社区整理，**属文章级理解而非源码核对**，落地前需自行验证细节。

### 8.1 ThinkTree 决策树

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `ThinkTreeDef` 配一棵节点树：`ThinkNode_Priority`（子节点按优先级尝试）、`ThinkNode_PrioritySorter`、`ThinkNode_JobGiver`（产出 Job）。高优先级节点先 `TryGiveJob`，返回 null 才落到下一节点，短路剪枝 |
| RingCosmo 现状 | `PawnAI.plan()` 单层 if 硬编码 4 站点；R2 已建 `WorkQueue` 数据层但未接 AI（见 03 篇） |
| 可借鉴点 | "优先级 + 短路"结构：把现有四站点改写成有序节点列表，`Try` 返回任务即停。比一次性算完所有候选更省，也更好插新任务 |
| 适配代价 | 中；前置任务注册表（08 §4.1），与 WorkQueue 接入一并做 |

### 8.2 Job → JobDriver → Toil 三层

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `Job` 是意图（去哪、对谁、做什么）；`JobDriver` 把 Job 展开成 `Toil` 序列；每个 Toil 有 `initAction`/`tickAction`/`endConditions`/`finishActions`，`defaultCompleteMode` 决定完成条件。`atomicWithPrevious` 把多步当一个原子步，防中途插队 |
| RingCosmo 现状 | 建造是 `BuildQueue` 状态机（waiting→moving→working）；交互是 `current_task = "interact:..."`；无统一 Job 抽象 |
| 可借鉴点 | Toil 的"每步有 tick 与完成条件"正好补建造/交互/行走三条路径的统一收尾；`atomicWithPrevious` 对应排队任务不被插队（R4 已实现排队语义，可对齐） |
| 适配代价 | 中；08 §4.1 判定"先补任务注册表再抽 Toil"，本篇同判定 |
| 与本篇关系 | 08 §4.1 说"未抄"，本篇补的是"具体怎么抽"的拆解，不重复抄 vs 不抄的结论 |

### 8.3 工作队列 EnqueueFirst / EnqueueLast

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `JobQueue` 支持 `EnqueueJob`/`EnqueueFirst`，玩家 Shift 下令插队到当前 Job 之后；队列项带目标、优先级 |
| RingCosmo 现状 | R4 已实现 Shift+右键入 `WorkQueue` 队尾、空闲时顺序消费；无"插到当前之后"的 first 语义 |
| 可借鉴点 | 现有 WorkQueue 可加 `enqueue_first()`，让 Shift 下令插到 running 项之后而非绝对队尾，更贴近玩家直觉 |
| 适配代价 | 小；纯数据层扩展，不动主循环 |

### 8.4 错峰 tick：Normal / Rare / Long

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `TickManager` 三档：`Normal` 每 tick、`Rare` 每 250 tick、`Long` 每 2000 tick；实体按档注册到不同 `TickList`，错峰遍历避免单帧尖峰；注册/注销进暂存队列，遍历结束再合并，防止遍历中修改 |
| RingCosmo 现状 | 30 Hz 全量步进，`Simulation` 三阶段固定执行；08 §6.1 已判定"实体 ≥ 200 再抄" |
| 可借鉴点 | 若将来接 HugsLib 式错峰，三档间隔（1/250/2000）与"暂存队列延迟合并"是可直接用的参数与技巧；当前只用其"错峰"思想做轻量周期性事件（如日志清理） |
| 适配代价 | 大（完整）/ 小（只做周期事件注册）；判定同 08 §6.1 |

### 8.5 Scribe 反射存档

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `Scribe` 用反射按字段名把对象图序列化为 XML，跨引用用 `IExposable` + 引用表（`SaveLoadUtility`），加载时按名字回填对象 |
| RingCosmo 现状 | 无存档系统（HANDOFF 列为未做）；`DefDatabase` 只做 Def 加载不做实例存档 |
| 可借鉴点 | "按 Def 名 + 实例 ID 作稳定键"的跨引用思路：存档不存对象地址，存可重建的键；RingCosmo 可用 `def_name + 格坐标 + 序号` 作键 |
| 适配代价 | 大；前置存档系统。GDScript 无 C# 反射的等价物，需显式写 `serialize/deserialize`，不能照搬 |
| 可信度 | 文章级描述，未核对源码 |

### 8.6 Region / Room 分区

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `RegionMaker` 把地图划成 1 格宽连通区域，`Region` 间用 `RegionLink` 相连；跨区寻路先走 region 图再区内 A*；`Room` 由 Region 合并而来，供房间评分与温度用 |
| RingCosmo 现状 | `RoomDetector` 只按舱室预设判功能（Bedroom/Bridge），`NavGrid` 直接 AStar2D 全图；08 §6.1 判定"地图 ≥ 64×64 再抄分区寻路" |
| 可借鉴点 | `Room` 供评分用这点与 08 §6.2"房间评分值得抄（中）"衔接：RoomDetector 扩展时可按 Region 合并思路做"连通空间"判定，而非只按预设矩形 |
| 适配代价 | 大（完整分区寻路）/ 中（只做连通空间判定）；判定同 08 §6.1 |

### 8.7 A* + avoid grid

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `PathFinder` 用 A*，`avoid grid` 是一张与地图同尺寸的代价图，危险区（火、敌、塌陷）加权，寻路时叠加到移动成本；`Region` 先缩小搜索范围 |
| RingCosmo 现状 | `NavGrid` AStar2D 全图，无动态代价图；`FrameGrid.add_item` 会把格标记为阻挡 |
| 可借鉴点 | avoid grid 是"动态代价叠加"的通用做法：RingCosmo 可在 `NavGrid` 上加一层 `avoid_cost: Dictionary<Vector2i, float>`，路径权重 = 基础 + 代价，用于躲避火/危险格，不必等分区寻路 |
| 适配代价 | 中；AStar2D 自定义权重可行，但要先定义"危险"数据来源 |

### 8.8 移动四档速度

| 项 | 内容 |
|---|---|
| RimWorld 做法 | `Amble/Walk/Jog/Sprint` 四档倍率（约 0.66/1.0/1.66/2.0 量级），按当前 Job 与心情切换，移动速度 = 基础 × 倍率 × 地形成本 |
| RingCosmo 现状 | `Locomotion.speed` × `pawn.speed_scale` 单一倍率；`PawnViewLayers` 有 stride 相位跟位移走，速度变脚步自动同步 |
| 可借鉴点 | 若要做"赶路/工作慢走"的体感差异，加一个离散档位倍率即可；现有 stride 按位移推进，改速度不会滑步 |
| 适配代价 | 小；纯数值层，表现层已支持 |

---


## 9 借鉴优先级（增量）

| 项 | 收益 | 代价 | 前置 | 判定 |
|---|---|---|---|---|
| WorkQueue `enqueue_first()` | Shift 下令插到当前任务之后，更贴玩家直觉 | 小 | 无（R2 已建 WorkQueue） | 可做 |
| 错峰周期事件（HugsLib 思想轻量版） | 日志清理/经济结算不占每 tick | 小 | 无 | 可做 |
| 移动四档速度 | 赶路/慢走体感差异 | 小 | 无 | 可做 |
| ThinkTree 优先级+短路 | 任务可组合、AI 从写死升级 | 中 | 任务注册表 | 08 §4.1 前置 |
| Job→Toil 抽取 | 建造/交互/行走统一收尾 | 中 | 任务注册表 | 08 §4.1 前置 |
| avoid grid 动态代价 | 躲火/危险格 | 中 | 危险数据来源 | 规模上来再做 |
| UtilityWorldObject 抽象 | 无实体系统统一 tick/存档 | 中 | 存档系统 | 存档做后 |
| Region/Room 连通空间 | 房间评分/温度的地基 | 中~大 | RoomDetector 扩展 | 房间评分要做时 |
| HugsLib 生命周期/设置/Scribe | Mod 系统 + 存档的地基 | 大 | Mod 扫描 + 存档 | 远期 |
| Harmony patch 三型 | — | — | — | **排除**（GDScript 无对应） |

---


## 9.1 技能与品质（第 2 阶段落地，2026-12-10）

| RimWorld 机制 | 本工程落点 | 偏离 |
|---|---|---|
| `SkillRecord` 0–20 级 + 经验表 | 沿用 `AbilityDef` 五轴；`pawn.ability_xp` 存累计经验，`SkillGrowth.level_of` 查 `SkillRuleDef.xpTable` 反推等级 | 不新建 `SkillDef`；能力轴在本作同时是「属性」 |
| 学习兴趣（无 35% / 好奇 100% / 狂热 150%） | `pawn.ability_interest` 三档，`PawnFactory._randomize_interests` 按 60/30/10 抽，`Pawn.learn` 乘倍率 | 不做心情 +8 / +14，归第 3 阶段想法 |
| 建造每点工作量折算经验 | 逐 tick 按 `rate × dt × xpPerWork(16)` 给，取消任务只拿到已做部分 | 不抄 wiki 的「82 经验/工作量」：本作 `workAmount` 尺度小（墙 20，原作石墙 135），按等效结构数重标定 |
| 建造成功率 / 建筑品质 | 五档 `QualityGradeDef`，系数作用于 `restoreNeeds` 恢复速率 | 不做失败与返工；墙 / 门 / 基架无效果字段，不参与 |
| 10 级以上每日衰减、每日 4000 软上限 | 不做 | Demo 期无刷分动机，代码只增负担 |
| 技能影响建造速度 | `0.75 + 0.025 × 等级`；原实现错误地把等级直接当倍率（12 级 = 12 倍速） | 原作倍率区间不同，按本作工作量尺度重定 |

## 9.2 想法与温度（第 3 / 4 阶段落地，2026-12-12）

| RimWorld 机制 | 本工程落点 | 偏离 |
|---|---|---|
| `ThoughtDef` + 条件 / 记忆两类想法 | `defs/core/thoughts.json` 38 条；`ThoughtSystem.evaluate` 按显式条件枚举实时判定，`Pawn.thoughts` 存记忆实例 | 不造通用规则引擎；美观 / 社交 / 疼痛只做条件型，不做互动记忆事件（见 §9.3） |
| 想法叠加系数默认 0.75 | `ThoughtSystem.stacked_total`：同组取最强，组内按 `stackFactor^i` 求和，夹 `stackLimit` | 未按类别区分 0.5 / 0.6 / 0.8 / 0.9 |
| 心情条向目标平滑（约 20 秒） | `MOOD_SMOOTH_RATE=0.05`，`pawn.mood_target` / `pawn.mood` 分列 | 睡眠时锁定（见 §9.3） |
| 崩溃临界 35 / 20 / 5 | 0.35 / 0.20 / 0.05 文字提示 | 不触发精神崩溃事件、不做灵感事件 |
| 墙体每 2 秒换温，`J = 温差 × 隔墙格 × 2%` | 稳态目标模型：`conductionShare=0.18 × 邻舱温差 × (1−insulation)` | 不逐格计时、不按面积缩放；Demo 规模取稳态近似 |
| 加热器 / 篝火 / 发电机发热 | 结构 `heatOutput` 档数 × `heatPerSource=4°C` | 不做功率状态、不做目标温度钳制 |
| 双层墙保温（温差取半） | 墙 `insulation=0.9` / 门 `0.4`；`doubleWallFactor=0.5` 折半传导与暴露 | 只判「隔墙外侧仍为墙」，不做屋顶分类（见 §9.3） |

## 9.3 想法补全 / 睡眠 / 自燃 / 通风孔（第 5 阶段，2026-12-12）

| RimWorld 机制 | 本工程落点 | 偏离 |
|---|---|---|
| 美观 6 档（85/70/58/… 阈值） | `StructureDef.beauty` → `room_beauty` = 0.5 + 密度×0.5，6 条 `ThoughtDef` 同组取最强 | 无美观条，用设施密度线性映射；不做地板/艺术品/空间感 |
| 社交想法（滚床单、美言、羞辱、孤身入眠） | 按同舱其他乘员数做 3 条条件型：作伴 / 孤身入眠 / 拥挤 | 不做关系值、不做互动记忆事件；`social_relations` 仍为空 |
| 疼痛 4 档（1%/15%/40%/80%） | `HediffDef.pain` → `pain_total()` → 4 条 `ThoughtDef`；`moodOffset` 退出心情公式 | 不做受虐狂/戒律豁免；疼痛与状态效果心情分离，避免双重扣分 |
| 睡眠补正不计衣物加成 | `sleep_cold` / `sleep_hot` 改用 `felt_raw`（不含保暖） | 只影响睡眠冷热想法，不影响清醒时的体感 |
| 睡眠时心情条锁定 | `pawn.mood_locked`：mood / target / state 冻结，醒来恢复平滑 | 活跃想法仍刷新供面板查看 |
| ~235°C 物体自燃 | `ignitionC=60°C` + `StructureDef.flammable` + `_step_ignition()` 逐 tick 灼烧 | 阈值按本作量程下调（失压舱 −40°C、供氧 20°C、热源档数小，达不到 235°C）；不做火势蔓延、不点燃乘员、不改舱温 |
| 门系数 1 / 通风孔系数 14，每 6.25 秒换温 | `Vent` 结构 + `room_links.vent` + `ventShare=0.9` | 不逐格计时、不用 14 倍绝对值；用高交换比例近似「快速均温」 |
| 双层墙温差取半 | 隔墙外侧仍为墙 → `conduct × 0.5`，并把邻接外推改为两格 | 不做厚岩顶 / 露天区域分类 |

## 9.4 材质 / 造价 / 搬运 / 概率式火势（第 6 阶段，2026-12-12）

| RimWorld 机制 | 本工程落点 | 偏离 |
|---|---|---|
| 物品材质决定美观、价值、燃点、造价资源 | `MaterialDef` 5 条 → 设施与船体结构 `material`；美观乘数、有效造价、燃点三条链同源于材质 | 不做材质合成 / 配方、不做材质影响外观贴图、不做品质与材质双乘 |
| 建造需要小人把材料搬到工地（蓝图不消耗库存） | 入队验料(含预留)不扣料 → `STATE_HAULING` 逐趟 `manual_carry` → 完工从工地消耗；取消 / 作废 / 拆除不散地返还 | 不模拟逐单位往返动画，一趟 `HAUL_PER_TRIP=4`；不做搬运容量、仓储优先级、多容器调拨 |
| 拆除返还部分材料 | 不返还 | 完工时材料已消耗；返还即凭空生成（刷物品），用户明确要求取消 |
| 环境温度足够高时物体自燃（~235°C 固定阈值） | 概率式：`p/tick = clamp((舱温−建筑 ignitionC)×系数, 0, 上限)×步长`，燃点按材质落在 42~82°C | 阈值改为概率、写在建筑属性里；物理量程按本作温度模型压缩，达不到 235°C |
| 火势蔓延、逐级点燃 | 燃烧格产热 → 舱温上升 → 更高燃点材质点燃；邻舱传导与通风孔加速 | 不做格级火焰绘制、不做火跨真空格、不做乘员着火与灭火行为 |
| 舱体破损 → 失压 → 温度高速排出、供氧失效 | 墙 / 基架（金属）烧毁即 `room_breached` → 目标 −270°C + `breachCoolRate` + 供氧剔除 → 无氧灭火 | 破舱即终止阀，不设火势天花板；金属为「受热烧毁漏气」，非燃料守恒意义下的燃烧 |
| 金属墙不会燃烧 | 用户口径覆盖：墙 / 基架为 Steel、`flammable=true`，与金属设备同燃点 | 与 wiki 常识相反，按用户明确要求实现；门与地板仍不燃 |

## 10 来源与版权边界

| 来源 | 性质 | 用途 |
|---|---|---|
| HugsLib（GitHub `UnlimitedHugs/RimworldHugsLib` v9.0.0） | 开源 mod，面向 mod 作者放出源码 | 读机制设计（生命周期/设置/错峰 tick），不搬运代码 |
| Harmony 公开文档 | 开源库 | 判定不适用，仅记冲突管理作为 Mod 系统参考 |
| 公开架构文章（如 simstructures.com「RimWorld under the hood」、segmentfault NPC AI 解析） | 第三方技术博客 | 高层机制（Scribe/Region/ThinkTree/JobDriver/四档速度）的**文章级理解**，未核对源码，落地前自验 |
| 08 篇 `_ref-rimworld/` | 本机 Steam 版反编译产物，工程外 | 已核对源码的部分以 08 篇为准，本篇不重复 |

**红线**：借鉴设计，不转贴源码；文章级描述标注可信度，落地前用 08 篇的源码核对法（ilspycmd）复核。本篇不进 `res://` 之外的产物，`_ref-rimworld/` 仍属工程外本地阅读材料。

---


## 11 维护

- `_ref-rimworld/` 是本地阅读产物，不进 `res://`、不外发；重新生成用 §1 的两条命令。
- 升级 RimWorld 版本后反编译结果会变，结论按新版本复核。
- 抄进来的每条都要能指出「原文件 + 本项目落点」，落点在 §3 的表里。
- 新增扒到的开源 mod 库或文章，按 §7–§8 归位并更新 §9 优先级表。
- 文章级机制的数值是 RimWorld 侧参数，RingCosmo 落地值以本工程 defs 为准，不直接套用。
