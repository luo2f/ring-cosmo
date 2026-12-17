# RingCosmo · AI 必读

执行约束与文件索引。本文件对 AI 具强制效力；与用户当次指令冲突时以指令为准，并声明冲突条款。

**强制加载规则**：参与本工程的 Godot 相关工作时，必须先加载项目级 skill `ringcosmo-godot-workflow`（工作区根 `C:/dshharness-workarea/.workbuddy/skills/ringcosmo-godot-workflow/`），再按该 skill 的六步工作流执行：明确用户要求 → 阅读文档参考 → 与用户复核方向审批后开始执行 → 遇困难/不理解/出现重复性工作与用户沟通 → 完成文档 → 交付。未获审批不得写代码。

---

## 1 执行约束

### 1.1 授权矩阵

只读操作（读文件、列目录、grep、查状态、读配置）默认放行，不逐次询问。

| 操作 | 前提 |
|---|---|
| 新建、修改工程内文件 | 当次明确指令 |
| 删除、移动、重命名、归档 | 逐次确认 |
| 覆盖已有资产（贴图、Def） | 明确指令 + 说明回退方式 |
| 安装依赖、改环境、git 危险命令 | 逐次确认 |

- 提问不构成授权。「为什么 X」「这是什么」为查询：先查事实、给结论、停。
- 不得自行扩大范围。新增调试场景、替换素材集、增删参数或规则，均属扩大。
- 范围扩大、切换工作区、触及远端状态时，重新确认。

### 1.2 不可逆操作

删除前依次完成：打印绝对目标路径；确认对象为所指；给出回退方式。
单次删除超过一个文件，先列清单复确认。优先移动归档而非删除。
沙箱拒绝不得换路径重试，报告并请求批准。

### 1.3 调查与取证

1. 未下指令不通读源码、不全量检索日志。产出不改变下一步动作的调用，属无效调查。
2. 单一未知优先实跑。可被一次实跑回答的，不读实现。
3. 同一批日志只查一轮，首轮结论落盘。
4. 单文件 >50 MB、asar、zip 禁止整包正则。运行 60 秒无输出即判方式错误。
5. 输出「全部」「均」「无一处」前，先验证 N=1 样本。
6. **默认搜索，禁止无目的通读**。先用 Grep 按类名、函数名、字段名、报错信息或章节标题定位，再只读取命中处及必要上下文；禁止用整文件 Read 作为摸底手段。Read 必须带明确目的，优先用 `offset/limit` 缩小范围；确需通读时，先说明目的、预估篇幅与为何搜索不足，并获用户同意。已知路径不等于需要读全文。
7. 文档先查 `docs/README.md` 索引与章节标题，只读对应篇目的相关小节；禁止为了「了解背景」连续通读多篇文档。搜索无结果时先换关键词或限定目录，不扩大为全库通读。每轮调查只保留会改变下一步决策的信息。

### 1.4 执行与交付

1. 收到催促，当回合必须产生工具调用或交付物。
2. 需用户执行的动作只说明一次，附判定信号与 2–3 个互斥分支。
3. 改动前须指出「哪一行、何时机读取」，否则不得声称生效。
4. 每完成一项可验证进度即刻汇报：做了什么、产出在哪、下一步。禁止合并汇报。
5. 约每 10 分钟或每 3–5 次工具调用汇报一次：正在做什么、卡在哪、下一步。状态未变不重复。
6. 同一目标累计 3 分钟或失败 3 次，停手求助。格式：目标、已试方案及失败原因、2–3 个互斥方向、建议。未获回复不得继续试探或换方案。
7. 交付附证据：命令输出、日志行、截图路径。
8. 如实报缺陷与未达成项。

### 1.5 文件登记

新建 `.gd`、`.tscn`、`.py`、`.json`、`.md` 文件，必须在 §4 登记职责，登记一律写相对路径。

```
python tools/check_file_registry.py        # 校验，未登记返回 1
python tools/check_file_registry.py --fix  # 自动写入附录待补条目
python tools/gen_project_map.py            # 重生成 16 篇与 project_map.json
```

判定：正文命中相对路径，或文件名在全工程唯一且命中；同名文件不互相顶替。扫描含 `addons/`、`art/rigs/`、`assets/config/`。退出码 0 方可交付。

### 1.6 开工检查

1. 改动对象是否为指令点名，是否含自行扩大项。
2. 是否涉及删除、覆盖资产、装依赖、git 危险命令。
3. 未知项数量，能否一次实跑消除。
4. 是否在重复取证。
5. 是否触发大包禁忌。
6. 全称结论是否已验 N=1。
7. 改动生效点是否明确，距上次汇报时长。

### 1.7 文风

适用于本文件、代码注释、汇报、提交说明。

- 条文式：一句一事，祈使句。不用「我们」「或许」「可以考虑」。
- 禁情绪：不写道歉、自我评价、感叹、抱怨。
- 禁元叙事：不叙述过程、不解释动机、不复述用户原话。
- 禁冗余：已说过的结论不重复，显而易见的事不解释，不用形容词代替数字。
- 表格与清单优先于段落；同一概念只用一个名字。
- 缺陷与未达成项照实列，不修饰。

---

## 2 运行与验证

Godot：`"C:/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe"`
Python：`C:/Python314/python.exe`（含 Pillow）

| 用途 | 命令 |
|---|---|
| 全量自检 | `godot --headless --path . res://scenes/main.tscn`；通过标准：6 个 `SMOKE_PASS`、退出码 0 |
| 注册新 `class_name` | `godot --headless --path . --editor --quit` |
| 单文件语法检查 | `godot --headless --path . --check-only --script res://<path>.gd` |
| 进入游戏 | `godot --path . --resolution 1600x900 res://scenes/game.tscn` |
| 场景截图 | `godot --path . --resolution 1600x900 res://scenes/<x>.tscn -- --shot out.png --shot-delay 1.4` |
| Def 校验 | `python tools/validate_defs.py` |
| 选块逻辑自检 | `python tools/autotile.py --selftest` |
| 选块对拍 | `godot --headless --path . --script res://tools/parity_check.gd` |
| 文件登记校验 | `python tools/check_file_registry.py` |

---

## 3 架构约束

1. `game/` 纯数据：全部 `RefCounted`，不挂场景树、不碰 Node。引擎能力仅限 `AStar2D` 等 RefCounted 类。
2. 三阶段帧：决策、执行、收尾分函数。Demo 串行，正式期仅阶段一换线程池。
3. 固定步长 30 Hz，与渲染帧解耦；1 游戏天 = 30000 ticks（`game/ship/world_clock.gd`）。
4. Demo 单核。`thread_pool.gd` 为直通空壳，不启动线程。
5. Def 驱动：数值全部来自 `defs/**/*.json`。新增字段先改 `defs/_schema.json`。
6. 范围禁区：存档、Patch/mod 扫描、正式多线程仅留接口。

---

## 4 文件职责

### 4.1 根目录

| 文件 | 职责 |
|---|---|
| `project.godot` | 主场景 `title.tscn`；1600×900 / canvas_items；autoload `ShotOnArg` |
| `README_AI.md` | 本文件 |

### 4.2 core/

| 文件 | 职责 |
|---|---|
| `def_base.gd` | Def 基类，字段契约取自 `defs/_schema.json` |
| `def_database.gd` | 扫描 `defs/**/*.json`，按 `def_type` 分派；唯一性校验、`resolved_refs` 引用解析 |
| `simulation.gd` | 三阶段帧循环骨架 |
| `thread_pool.gd` | WorkerThreadPool 封装，Demo 期同步直通 |
| `save_manager.gd` | 存档接口签名，无实现 |
| `key_bindings.gd` | 快捷键表：动作 → 主/副键 + 按钮显示文本；RimWorld `KeyBindingDef` 的简化版（无重绑界面，故写成常量，换 JSON 表接口不变） |
| `bibi_voice.gd` | 哔哔啵啵语音合成（移植自 bibibobo，MIT）：`synth` 出采样、`to_stream` 出 `AudioStreamWAV`、`text_hash` / `syllables` 工具；纯静态，不碰节点 |
| `voice_player.gd` | 语音播放（autoload `Voice`）：3 个 `AudioStreamPlayer2D` 池、128 条合成缓存、同人打断、1.5 s 同句去重、距离衰减、总开关 |
| `voice_profile.gd` | 声线档案：读 `VoiceBaseDef` 男/女基础 + `VoiceRandomDef` 随机范围，在 `Pawn.create()` 时采样并固化到实例；种子可复现；旧 `voice`/`voiceDetune` 保留回退 |
| `game_settings.gd` | 运行时设置（autoload `GameSettings`）：`user://settings.cfg` 持久化；debug（详细日志 / 布局转储 / 写文件）、audio（语音）、display（窗口模式 windowed/fullscreen/borderless，`apply_display_mode()` 启动与切换时应用）；`--verbose` / `--no-verbose` 只改本次运行 |
| `debug_log.gd` | 调试日志（autoload `DebugLog`）：info 恒输出、detail 仅详细模式；详细模式写 `user://logs/run_*.log`；`dump_world()` 一次输出环境 / Def 统计 / 布局 ASCII / 舱室表 / 设施落位 / 敌舰抽样 |
| `loc.gd` | 运行时本地化：`lang/zh_CN.json` 读成字典（Godot 翻译文件只认 csv/po/mo/translation，json 需自查），再按 `EXTRA_PATHS` 合并 `lang/glossary/glossary.json`；`Loc.t(key)`、`Loc.def_label(defName, db)` |
| `core/scene_refs.gd` | 场景与贴图路径单一引用表：4 个 `preload` 场景常量 + 2 个贴图路径常量；调用方 `scenes/main.gd`、`view/game_screen.gd`、`view/pawn_preview.gd`、`view/ship_view.gd` |
| `core/grid_flood.gd` | 网格连通块（`GridFlood`）：4 邻域 flood fill 的唯一实现；`components(seeds, can_enter)` 返回连通块列表（种子顺序决定块顺序，结果可复现）、`reachable(seeds, can_enter)` 返回可达集合；`OFFSETS` 是唯一邻域定义。调用方 `frame_grid.frame_components()`、`room_detector.recompute()`、`pipe_network.recompute()`、`game_screen._refresh_oxygen_supply()` |

### 4.2.1 第 2 阶段新增（技能与工作质量）

| 文件 | 职责 |
|---|---|
| `defs/core/skill_rules.json` | `SkillRuleDef`：经验表 `xpTable`（RimWorld 21 级累计表）、`xpPerWork=16`、速度曲线 `speedBase/speedPerLevel`、品质公式参数、兴趣权重与倍率。技能数值的唯一来源 |
| `defs/core/quality_grades.json` | 5 条 `QualityGradeDef`：粗糙 0.0 / 普通 0.85 / 良好 0.95 / 优良 1.05 / 卓越 1.15；label 走 i18n |
| `game/pawn/skill_growth.gd` | `SkillGrowth`：纯静态换算 `level_of` / `progress` / `interest_multiplier` / `speed_mult` / `quality_of`；无 Node、无状态、不依赖 Def 对象 |
| `defs/core/thoughts.json` | 38 条 `ThoughtDef`：条件型（需求/舒适/温度四档/睡眠/兴趣/美观六档/社交三条/疼痛四档）与记忆型（建成品质、自燃 `OnFire`）；`moodOffset` 为 0–1 制，同 `group` 互斥，`stackFactor` 默认 0.75 |
| `defs/core/thermal_rules.json` | `ThermalRuleDef`：`heatPerSource` / `conductionShare` / `ventShare` / `doubleWallFactor` / `exteriorCoolPerWall` / `maxConductionC` / `minC` / `ignitionChancePerDegree` / `ignitionChanceMax` / `ignitionDamagePerSec` / `fireHeatPerStructure` / `breachCoolRate`；热量与火势的唯一数值来源。第 6 阶段删 `maxC` 与全局 `ignitionC`，改由建筑属性持有燃点 |
| `game/pawn/thought_system.gd` | `ThoughtSystem`：`evaluate()` 按条件枚举实时判定 + 读 `Pawn.thoughts` 记忆实例；`stacked_total()` 按组内叠加系数求和；纯静态，无 Node |

### 4.2.2 第 5 阶段字段扩充（美观 / 社交 / 疼痛 / 睡眠锁定 / 自燃 / 通风孔，2026-12-12）

本阶段不新建文件，全部在既有文件登记职责内扩充：

| 文件 | 新增职责 |
|---|---|
| `defs/_schema.json` | `StructureDef` 加 `beauty` / `flammable` / `vent`；`HediffDef` 加 `pain`；`ThermalRuleDef` 加 `ignitionC` / `ignitionDamagePerSec` / `ventShare` / `doubleWallFactor` |
| `defs/ship/structures.json` | 设施补 `beauty` / `flammable`；新增 `Vent`（通风孔，wall 层、`vent=true`） |
| `defs/pawns/hediffs.json` | 三条状态效果补 `pain`（0.25 / 0.50 / 0.25） |
| `game/pawn/hediff.gd` | `pain()` 读 `HediffDef.pain`；`moodOffset` 不再直接计入心情，避免与疼痛想法双重扣分 |
| `game/pawn/pawn.gd` | `mood_locked` 字段；`pain_total()` 汇总全身疼痛 |
| `game/pawn/thought_system.gd` | `_matches` 加 `beauty_high` / `beauty_low` / `social_company` / `social_alone` / `social_crowd` / `pain_high`；睡眠冷热想法改用 `felt_raw`（不计衣物） |
| `game/ship/room_detector.gd` | `room_beauty` 舱美观映射；`room_links` 带 `vent` 标记；双层墙温差折半并外推两格找邻舱 |
| `game/ship/temperature.gd` | `thermal_rules()` 公开、`hot_rooms()` 自燃判定；`_conduction_delta` 对通风孔换用 `ventShare` |
| `view/game_screen.gd` | `_step_ignition()` 逐 tick 灼烧可燃设施；`_thought_ctx` 补美观/疼痛/同舱人数/裸体感；`_refresh_mood` 睡眠锁定 |
| `view/info_panel.gd` / `view/bio_window.gd` / `view/build_panel.gd` | 心情锁定标识；建筑卡片显示美观 / 通风孔 / 可燃 / 自燃阈值 |

### 4.2.3 第 6 阶段新增（材质 / 四因子美观 / 有效造价 / 搬运守恒 / 概率式火势，2026-12-12）

| 文件 | 职责 |
|---|---|
| `defs/core/materials.json` | **新建**。5 条 `MaterialDef`（织物 / 聚合物 / 玻璃 / 钢 / 合金）：`beautyMult` / `costResource` / `costMult` / `ignitionC`。材质是美观乘数、造价资源与燃点的唯一来源 |
| `game/ship/structure_cost.gd` | **新建**。`StructureCost`：静态 `of()` 按材质算有效造价、`missing()` 验料（含队列预留）、`text()` 造价文案。建造扣料 / 消息 / 卡片 / 财富估算的唯一入口，杜绝「扣 materials 退 steel」口径分裂 |
| `defs/_schema.json` | 注册 `MaterialDef`；`StructureDef` 加 `material` / `ignitionC` / `hp` / `beautyAura`；船体四类 `WallDef` / `FrameDef` / `DoorDef` / `FloorDef` 加 `material` / `flammable` / `ignitionC`；`ThermalRuleDef` 删 `maxC` / `ignitionC`，加 `fireHeatPerStructure` / `breachCoolRate` / `ignitionChancePerDegree` / `ignitionChanceMax` |
| `defs/ship/structures.json` / `frames.json` / `surfaces.json` | 18 个设施与船体结构补 `material` / `ignitionC` / `hp` / `beautyAura`；墙与基架为 Steel、`flammable=true`（金属燃烧烧毁即漏气），门与地板不进点燃列表 |
| `game/ship/frame_grid.gd` | 格级 `fire` / `fire_layer` / `breached` 标记；`hp_ratio()` 耐久比例、`heat_damage()` 只打指定层的火损伤、`set_fire()` / `extinguish()` / `fire_cells()` / `breached_cells()` |
| `game/ship/room_detector.gd` | `room_breached` 破舱聚合（按格坐标迁移，重建不丢）；`room_fire_count` 火势产热计数；`room_index_for()` / `mark_breached_room()` / `refresh_fire_count()` / `refresh_beauty()`；`_build_beauty()` 换四因子公式（基础美观 × 材质乘数 × 耐久 × 同舱乘区） |
| `game/ship/temperature.gd` | 删 `maxC` 硬天花板；破舱舱目标 −270°C、速率 `breachCoolRate`；燃烧格按 `fireHeatPerStructure` 计入热源；`room_temperature()` 供逐建筑概率判定（删 `hot_rooms`） |
| `game/ship/build_queue.gd` | 新增 `STATE_HAULING`；job 带 `cost` / `delivered` / `source` |
| `game/economy/logistics.gd` | `manual_carry` 改静态，供主循环搬运直接调用（`remove_item` + `add_item` 实物守恒） |
| `game/narrative/wealth_calculator.gd` | 财富估算改走 `StructureCost.of` 有效造价 |
| `view/game_screen.gd` | `_step_fire()` 概率式点燃 + 火势蔓延 + 破舱灭火闭环（替换 `_step_ignition`）；`_refresh_oxygen_supply` 剔除破舱舱；`_on_world_changed` 重算供氧；`_advance_haul()` / `_find_stock_cell()` / `_find_item_cell()` 仓储→工地搬运守恒链；入队不扣料、完工消耗、取消/作废/拆除不散地返还；删 `DEMOLISH_REFUND`；`DEMO_STOCK` 补 `components` |
| `view/build_panel.gd` | 造价 / 材质 / 燃点 / 耐久 / 基础美观 / 同舱乘区显示，全部走有效口径 |
| `view/build_queue_panel.gd` | 搬运状态与「已搬/需求」进度 |
| `lang/zh_CN.json` / `lang/en.json` | 5 个材质 label |

### 4.3 game/

| 文件 | 职责 |
|---|---|
| `pawn/pawn.gd` | Pawn 四层：属性、健康、心情、装备；真实值与宣称值；`is_prisoner`；生成时固化 `gender` / `voice_params`，另存随机名字与外观，`label()` 统一显示名；装备接口 `equip` / `unequip` / `gear_in_slot`（同槽互斥）、`gear_mod(key)` / `insulation()` / `armor()`（多件护甲按 1−Π(1−aᵢ) 叠乘） |
| `pawn/pawn_factory.gd` | 开局乘员生成：固定 1 `CrewChipped` + 2 `CrewFree`；从 `pawn_pools.json` 抽名字/肤色/发色/发型/体型/兼容性格；属性整数浮动后校正到种族+身份基准总和（单项不限、总点数不增加）；同种子可复现 |
| `pawn/intent.gd` | 行动意图对象：kind、target、path、priority、reason |
| `pawn/health.gd` | 部位血量与损伤 |
| `pawn/permission.gd` | 指令裁决三分支：接受、打折、拒绝，附可见理由 |
| `pawn/pawn_ai.gd` | `plan()` 需求→任务→寻路；`apply()` 执行与打断；`issue_command()` 外部命令 |
| `pawn/nav_grid.gd` | AStar2D 格网寻路，支持增量连接与断开 |
| `pawn/need_seeker.gd` | 需求驱动：挑最缺的需求（`NeedDef.seekBelow`）→ 找最近可用设施 → 派过去 → 按 `restoreNeeds` 逐秒恢复 → 到 `satisfiedAt` 或 `useFor` 收工；`nearest_adjacent` 可通行设施站进占地格 |
| `pawn/speech.gd` | 台词取词：按情境 + 种族过滤 `SpeechLineDef`，权重随机，未命中退到 idle；`category_of` 由状态效果推导情境 |
| `pawn/work_settings.gd` | 工作优先级：工种 → 0 关 / 1 最高 / 4 最低，默认 3；初始化最多激活 6 个工种（抄 RimWorld `Pawn_WorkSettings`），`cycle()` 供面板点击循环 |
| `pawn/work_queue.gd` | 工作队列（纯数据，先不接入主循环）：按入队 tick 记录全部乘员排队项，含玩家指派 / 自维持 / 建造三来源；`enqueue/next/finish/cancel/cancel_all/entries_for/snapshot/dump`；`next()` 取队首并置 running，消费方执行后 `finish()`；不驱动行为 |
| `pawn/hediff.gd` | 状态效果：def、严重度、是否仍被需求触发；影响效率与心情（抄 RimWorld `Hediff` 的最小面） |
| `pawn/stat_block.gd` | 属性计算管道：`(base + Σoffset) × Πfactor`，part 来自状态效果与心情；`breakdown()` 给面板展示组成（抄 RimWorld `StatWorker` / `StatPart`） |
| `ship/frame_grid.gd` | 船体网格：基架、地板、墙、门、设施（按形状占地）、存货、hp；`is_walkable`、`is_room_cell`、`can_place_structure`、连通块 |
| `ship/structure_shape.gd` | 设施形状：字符网格解析（`$` 占据、其它为空）、归一到左上角、90° 步进旋转，凹形同样成立 |
| `ship/shape_cache.gd` | 启动预处理：把 13 个设施形状算成占据格 + 包围盒，写 `user://cache/structure_shapes.json` 并记 sha256；指纹相同直接读缓存，不重复解析 |
| `pawn/idle_behavior.gd` | 闲置行为：无命令无需求时随机小憩 / 散步（0.5 倍速）/ 发呆；娱乐设施待定，Def 出现 `restoreNeeds.Joy` 自动生效 |
| `pawn/locomotion.gd` | 连续位移：一格 = 一米，`step()` 按米/秒消费路径，`speed()` 走状态效果 × 装备负重（`statMods.moveSpeed`，−0.2 记作 ×0.8，夹在 0.2–2.0）；`cell` 只在到达格中心时更新 |
| `ship/world_clock.gd` | 世界时钟：30 ticks/秒、1 游戏天 30000 ticks；`label_clock()`（HH：MM）+ `label_run()`（本舰已安全运行x年x月x日，1月=30天、1年=12月） |
| `ship/temperature.gd` | 温度模型（世界观版）：**每间舱持有一个当前温度**，供氧舱向 20°C 回温（2.4 °C/s）、失氧舱向 −40°C 失温（1.2 °C/s），舱外恒为宇宙背景 −270°C；`update(delta, supplied)` 每 tick 推进，`reset_rooms()` 在舱室重建后清表；不做热传导与设备发热 |
| `core/behavior_log.gd` | 乘员行为日志：按 tick 记录各行为耗时，flush 落 user://logs/behavior_*.txt；设置面板开关控制 |
| `view/restrict_panel.gd` | 管制面板：列出乘员，芯片者可调作息（入睡/起床小时 −+），自由民只读；跨午夜窗口由 game_screen 判定；贴底栏上沿、左边线 x=24，`open()` 末尾 `_slide_in()` 自下向上滑入 24px / 160ms |
| `ship/build_queue.gd` | 建造任务队列：入队、找施工点（形状外沿最近可走格）、进度比值；分配与推进由 game_screen 的 30Hz 驱动 |
| `ship/ship_layout.gd` | 舰船布局生成：船头船尾四级收边轮廓、中央舰桥走廊、驾驶室在前/动力室在后、两侧舱室共用墙、每舱一门、舱内设施按形状摆位；`for_rule` 按 `ShipGenRuleDef` 生成敌舰；`debug_report` 输出 ASCII 图 + 舱室表 + 设施落位表 |
| `ship/room_detector.gd` | flood fill 识别舱室 |
| `ship/mass_calculator.gd` | 质量汇总 |
| `ship/ship_body.gd` | 船体整体状态 |
| `ship/pipe_grid.gd` | 管线格，5 种介质 × 16 邻接 |
| `ship/pipe_network.gd` | 管线连通网 |
| `ship/power_system.gd` | 电力 |
| `ship/leak_system.gd` | 泄漏 |
| `ship/explosion_system.gd` | 殉爆 |
| `ship/damage_system.gd` | 伤害分层 |
| `ship/fragment_system.gd` | 碎片 |
| `ship/salvage.gd` | 打捞 |
| `ship/turret.gd` | 炮塔 |
| `narrative/wealth_calculator.gd` | 财富值，驱动叙述者强度 |
| `narrative/storyteller.gd` | 事件挑选 |
| `narrative/event_executor.gd` | 事件落地 |
| `sector/sector_gen.gd` | 星域生成 |
| `sector/navigation.gd` | 星域跳转与采集 |
| `economy/cooking.gd` | 烹饪 |
| `economy/logistics.gd` | 物流 |

### 4.4 view/

| 文件 | 职责 |
|---|---|
| `ship_view.gd` | 船体渲染入口：基架 31 变体（`_frame_tile_name` 对齐 `tools/autotile.py`）、地板平铺、墙 16 邻接、门自动定向、设施按形状画斜线填充 + 只在外沿描边（第二趟绘制） |
| `pipe_view.gd` | 管线覆盖层，默认隐藏，P 键切换；按邻接掩码取 `art/placeholders/pipe/<Def>/mask_N.png` |
| `pawn_view_layers.gd` | 启用中的分层小人 `PawnViewLayers`：读 `assets/config/pawn/<style>.json`（默认 `default`）按 z 序分层绘制；鼠族原图（`art/placeholders/pawn_ratkin/` 431 张）+ Nals 式分层面部（眨眼/mood 情绪/状态映射五官形状），无四肢、双手两圆，west 全局镜像；sleep/nap 程序化姿态；位置平滑 |
| `select_view.gd` | 选择与指令：点选（单位 > 设施 > 墙）、拖动框选、右键下令、选框与选中环；多人移动走 `_move_selected_to`，一人一格就近分配（`_spots_around` 逐圈扩、按曼哈顿距离排序）；`set_command_hold` 收掉自动行为并锁原地；只发 `selection_changed`，文字汇报归 `info_panel.gd`；建造期 `enabled=false` 让位；抬起事件仅在收到过按下时才结算，免得「UI 上按下、世界里松开」清掉选中 |
| `info_panel.gd` | 左下选中信息面板：自下而上为摘要面板、六维按钮行（仅单选出）、按钮上方的详情弹框；摘要面板右侧挂 `ActionBar`（**顶边与面板顶边齐平**，面板长高时跟着上移），命令是其中第 1 个动作；页签面板打开时整块状态栏抬到该面板上沿之上（`set_bottom_inset` 走 160ms 上滑），关闭后落回底栏上沿；出现时自下向上滑入 24px；多选摘要给人数 / 平均心情 / 最缺需求 / 名单，有人待命时改为逐人睡眠·饮食·健康·装备；摘要高度随行数自适应；主面板与弹框 `mouse_filter=STOP`，点它不掉选中 |
| `action_bar.gd` | 动作按钮条（`ActionBar`）：按优先级追加，第 1 个贴摘要面板，从左向右排满一行（`COLUMNS=4`）后向上换行；容器 `IGNORE` 不吃输入，命中交给内部按钮；`set_action_active()` 切激活态 |
| `action_button.gd` | 正方形动作按钮（`ActionButton`）：56×56 自绘，图标 22px 在上、文字 12px 在下；`flag` 旗子 / `list` 列表两种图标；底框按「底色\|边框色」缓存 StyleBoxFlat；激活态转琥珀（命令待命中）；按下时 `pressed(action_id)` |
| `build_panel.gd` | 建筑面板（Architect）：左侧 **4 列图标分类网格**（`BuildCategoryDef` 按 order，每格 44×46：18px 几何图标在上、11px 名称在下）+ 底栏上方横排设施卡（64×66，上图下名、底部造价，按 `uiOrder` 排），全部贴底栏上沿、分类网格左边线与状态栏同一条 x=24；**卡条最左两张常驻命令卡**「取消」「拆除」（`command_picked` 信号，任何分类下都在）；悬停说明统一走 `UiTooltip`（设施：名称/工作量/占地/功能/电力/质量/管线/通行/容量/造价；分类：`glossary` 一句释义），由 `_process` 按鼠标事件坐标探测，不挂 `mouse_entered`；`panel_height()` 供状态栏让位、`slide_in()` 做自下向上弹出。根节点铺满视口但 `MOUSE_FILTER_IGNORE`，只有按钮吃点击 |
| `build_ghost.gd` | 建造预览：按形状逐格画半透明块，可建绿/不可建红；Q/E 旋转（凹形一起转）、左键入队列、右键或 Esc 取消。另有**拆除模式**（`select_demolish()`）：单格红框、`has_removable` 判命中、左键 emit `demolish_requested` |
| `build_queue_panel.gd` | 建造队列面板：右侧列出任务名称、坐标、状态（待派工/前往中/施工中）与进度百分比 |
| `work_panel.gd` | 工作优先级面板（RimWorld 图4 式，版式对齐 `crew_panel`）：列头=工种（上 16px 几何图标、下竖排两字，列宽 36）、行=乘员（行高 56）；标题 17px + 1px 分隔线、隔行叠白、行间 1px 线、悬停整行高亮；「精细」按钮切 0–4 模式，左键 +1 / 右键 −1；悬停 0.30 秒出说明（列头：工种释义；格：释义 + 当前优先级），文案取自 `lang/glossary/glossary.json`；自绘格子 + `_gui_input` 命中，与勾选模式共用 `WorkSettings` |
| `crew_panel.gd` | 人员页签名册：竖排一行一人，行内左→右为头像 / 名字 / 性别 / 种族 / 芯片 / 工作 / 心情 / 健康；点行 emit `pawn_clicked` 并居中镜头；自绘 + `_gui_input`，不建行节点。悬停 0.30 秒出说明：表头给字段释义、行内给当前值释义，文案取自 `lang/glossary/glossary.json`，缺键回退字段释义 |
| `pawn_portrait.gd` | 名册头像槽（`PawnPortrait`）：槽 56×56、头部本体 40×40 居中，四周 8px 留给附加组件；按 alpha 边界裁切头图（原图 512 中头部仅占 28%×34%）并等比填充。五官与附加组件未接入，挂载点在 `_draw_components()` |
| `pawn_icons.gd` | 名册小图标（`PawnIcons`）：16×16 程序化像素图 + `ImageTexture` 静态缓存；三列几何分工——性别圆环（♂ 加斜箭 / ♀ 加十字）、种族菱形环 + 中心徽记（形状按 `RACE_SHAPE` 映射，Human 圆点 / Ratkin 三角 / Android 方块）、芯片方框 + 引脚。不含文字，避免缺字形 |
| `ui_tooltip.gd` | 通用悬浮说明（`UiTooltip`）：标题 + 正文自绘，正文按 288px 宽断行（数字与英文粘连不断、禁则标点不落行首、断点回退到最近标点之后、末行不留 1–2 个孤字），贴光标右下、越界翻转；`z_index=100`、不吃输入；由 `game_screen` 建单例供各面板复用 |
| `ui_style.gd` | 面板样式工厂（`UiStyle`）：`panel(bg, border, radius)` 只封装「底色 + 1px 边框 + 圆角」三步，`content_margin` 等由调用方补；11 个面板、提示与按钮共用，避免同一段四行各抄一遍 |
| `ui_motion.gd` | 底部面板弹出动效（`UiMotion`）：`SLIDE_DIST=24` / `SLIDE_TIME=0.16` 是唯一参数来源；`slide_up(ctl)` 让 Control 下移再回位，`tween_value(host, setter, from, to)` 给自带偏移量的面板补间；工作 / 人员 / 建筑 / 管制 / 摘要面板共用 |
| `stat_bar.gd` | 百分比条（`StatBar`）：0 红 → 0.5 黄 → 1 绿，满格纯绿；`value` 属性供节点用法、`paint(ci, rect, v)` 静态函数供自绘面板复用；名册与人物大窗角色栏共用同一色阶 |
| `message_log.gd` | 消息堆叠：左下角（底栏上沿）、行距 26、最多 12 条、同文本刷新计时并闪烁、超时淡出、`occupied_height()` 供其它 UI 避让（抄 RimWorld `Messages`） |
| `bottom_bar.gd` | 底部全宽主标签栏（仿 RimWorld MainTab）：页签由 `TABS` 驱动、自左向右排；`panel_top()` 给弹出面板统一锚点；`set_hint()` 写右侧提示文字 |
| `crew_strip.gd` | 顶部乘员头像条（仿 RimWorld ColonistBar）：自绘头像+名字+状态/心情条，点头像 emit `pawn_clicked` 同步选中；中文状态措辞由 `static status_text()` 提供，人员名册复用同一套 |
| `resource_column.gd` | 左上资源竖列（仿 RimWorld ResourceCounter）：物资清单/配色/顺序由 `ItemDef` 驱动，`grid.total_items()` 取全船总量，数字变化才重绘 |
| `need_bars.gd` | 需求刻度条自绘：标签 + 分档色长条（青/黄/红）+ 25% 刻度 + 低于临界时的红三角，供 InfoPanel 需求维度内嵌 |
| `pawn_hover_card.gd` | 小人悬浮卡：鼠标停在小人 22px 内出卡（姓名/身份/健康/心情/饥饿/休息/娱乐/当前工作/装备），贴光标右下、贴边翻转，纯显示不吃输入 |
| `bio_window.gd` | 人物详情大窗：半透明遮罩 + 居中 880×600 + 页签（属性/角色/健康/记录）+ 左信息块 + 右内容；Tab 开关。角色栏顶部心情/健康两条 `StatBar`（与名册同色阶），正文下移 76。健康页复用 `HealthView`，记录页暂无埋点 |
| `status_corner.gd` | 右下状态角：自绘时刻/宇宙环境/运行天数/需求警告，托管倍速按钮定位（`resized` 时重排） |
| `cursor_temperature.gd` | 光标温度读数：跟随鼠标显示所在格「舱内 20°C / 舱内失压 / 舱外真空 -270°C」 |
| `health_view.gd` | 健康详情两栏自绘：左部位（名称/状态/HP 条）+ 右能力条（意识/移动/操作/呼吸/循环/整体），供 InfoPanel 健康维度内嵌 |
| `speech_layer.gd` | 对话气泡层：世界层、跟随 `PawnViewLayers`、按语音时长淡出、多人相交才上移；左侧色条区分芯片蓝 / 自由橙 |
| `settings_panel.gd` | 设置面板：调试三项开关 + 显示组（窗口模式三选一：窗口/全屏/无边框，单选互斥即时生效）+ 打开日志目录；点面板外或 Esc 关闭；根节点用 `_input` 拦点击（add_child 后立刻开时布局未完成，`_gui_input` 收不到） |
| `float_menu.gd` | 右键上下文菜单：选项带禁用与原因、贴边翻转、点外部关闭；根节点铺满屏幕挡输入（抄 RimWorld `FloatMenu`） |
| `camera_rig.gd` | 摄像机：滚轮以光标为锚缩放（0.35–3.0），**中键拖动平移**（右键留给下令）；中键状态与平移在 `_input` 里跟，滚轮留 `_unhandled_input`（面板上不缩放）；失焦复位 |
| `structure_labels.gd` | 设施名标签层：在**不缩放**的节点里按屏幕坐标写字（船体放大 2.6 倍，画在船体坐标系里会先小字号光栅化再放大，字必糊） |
| `sector_view.gd` | 星域小地图 |
| `game_screen.gd` | 游戏入口：建演示世界（11×8，左舱放 3×2 凹形引擎）、挂各视图、30 Hz 步进（含建造推进）、接选择器 / 信息面板 / 建筑面板 / 建造预览 / 队列面板 |
| `title_screen.gd` | 标题界面 |
| `pawn_preview.gd` | 角色六态预览板 |
| `frame_preview.gd` | 基架变体预览板，调试遗留 |
| `demo_panel.gd` | 侧栏文本框 |
| `pipe_menu.gd` | 管线菜单 |
| `view/README.md` | view/ 逻辑分组与命名规范；39 个脚本物理位置不变 |

### 4.5 scenes/

| 文件 | 职责 |
|---|---|
| `main.tscn` | 自检场景，跑完 `quit()`；改核心逻辑后必跑 |
| `main.gd` | 自检脚本：Def、AI、权限、管线、WorkQueue、PawnViewLayers 六组检查 |
| `title.tscn` | 主场景，启动入口 |
| `game.tscn` | 游戏入口。节点分三层：`BG`(CanvasLayer −1) 背景、世界层根下的 `Camera`(Camera2D) + 各视图、`UI`(CanvasLayer 2) 全部 Control。**新 UI 必须挂到 `UI` 层，否则会跟着摄像机缩放**。左下信息面板不在 tscn 里（由 `InfoPanel` 自绘），tscn 只留标题/提示/底边栏/返回 |
| `ship.tscn` | ShipView 薄封装 |
| `pawn.tscn` | PawnViewLayers 薄封装（`style = "default"`） |
| `pawn_preview.tscn` | 角色预览场景 |
| `frame_preview.tscn` | 基架预览场景 |
| `ui/demo_panel.tscn` | 侧栏面板 |
| `ui/pipe_menu.tscn` | 管线菜单 |

### 4.6 tools/

| 文件 | 职责 |
|---|---|
| `validate_defs.py` | Def 全量校验：必填、类型、enum、引用 |
| `autotile.py` | 选块逻辑原型：基架 31 变体、管线 5 形态。GDScript 侧须与之对齐 |
| `parity_check.gd` | 穷举打印 GDScript 选块结果，供与 `autotile.py` 逐条 diff |
| `gen_wall_tiles.py` | 墙占位生成：每格独立方块，连接侧不收边不描边，南侧暴露才出前脸 |
| `gen_frame_edges.py` | 基架 31 变体生成 |
| `gen_floor_tile.py` | 无缝地板贴图生成 |
| `gen_structures.py` | 管线 5 形态、门等结构贴图生成 |
| `gen_placeholder_art.py` | 早期占位图：管线 16 mask、门、旧版墙（门与墙已由专用生成器接管） |
| `gen_door_tile.py` | 门占位生成：64×64，门板锁定 x10..53 / y18..45（`DOOR_SRC` 依赖该 bbox）；与墙同分色，中缝读作双扇 |
| `gen_title_bg.py` | 标题背景生成 |
| `make_logo_transparent.py` | logo 去黑底、O/R 中空透明 |
| `def_to_godot.py` | Def 转 Godot 资源 |
| `validate_i18n.py` | 多语言键校验 |
| `migrate_i18n_keys.py` | 多语言键迁移 |
| `validate_wordbanks.py` | 词库校验 |
| `narrative.py` | 叙事文本生成 |
| `shipgen.py` | 船体随机生成 |
| `preview_pawn.py` | 角色部件预览拼图 |
| `check_file_registry.py` | 文件登记校验：扫描 `addons/art/rigs/assets/config`，相对路径优先判定，`--fix` 自动写入附录 |
| `tools/gen_project_map.py` | 工程导航生成器：静态扫描 autoload / signal / `res://` / Def 键 / `.tscn` 节点树，输出 `docs/16-工程导航.md` 与 `docs/project_map.json`（生成物，禁止手改） |
| `balance_report.py` | 数值总览生成器：从 `defs/` 与代码常量汇总，输出 `docs/11-数值总览.md`，改数值后重跑 |
| `voice_preview.gd` | 语音预览：合成六条固定样例，打印时长 / 峰值 / RMS，WAV 写 `_debug/voice/` 供外部验频谱 |
| `ship_preview.gd` | 敌舰布局预览：按三条 `ShipGenRuleDef` 各生成一艘，打印 ASCII 图、设施落位与统计 |
| `shot_on_arg.gd` | 截图 autoload，解析 `--shot` / `--shot-delay` / `--tab` / `--click` / `--click2` / `--rclick` / `--drag` / `--move` / `--key` / `--probe` |

### 4.7 defs/

| 文件 | 职责 |
|---|---|
| `_schema.json` | 26 种 Def 类型的必填、类型、enum 规则。新增字段先改此处（StructureDef 已加 `workAmount` / `size` / `shape`） |
| `core/abilities.json` | 能力条目 |
| `core/needs.json` | 需求条目 |
| `core/traits.json` | 特质 |
| `pawns/kinds.json` | 乘员种类，含 `isPrisoner`、`chipped` |
| `pawns/races.json` | 种族 |
| `pawns/bodies.json` | 身体模板 |
| `pawns/body_parts.json` | 身体部位与血量 |
| `pawns/chips.json` | 芯片型号，决定可见真实属性范围 |
| `pawns/speech_lines.json` | 台词 18 条：`kind` 限定种族、`category` 情境（greet/idle/hungry/tired/suffocate/working/done/alert）、`text` 为 i18n key、`weight` 权重 |
| `pawns/voice_bases.json` | 声线基础 2 条：`VoiceMale` / `VoiceFemale`，8 项合成参数 + `gender`；决定音区与音色基准 |
| `pawns/voice_random.json` | 个体随机范围 1 条：`HumanVoiceRandom.ranges` 给出 8 个字段的 `[min,max]`，生成时采样一次 |
| `pawns/work_types.json` | 工种 4 条（建造/搬运/烹饪/医疗），`naturalPriority` 决定面板与取活顺序 |
| `pawns/hediffs.json` | 状态效果 3 条（饥饿难耐/缺氧/力竭），`triggerNeed` + `triggerBelow` 驱动施加，`efficiency` 进属性管道 |
| `pawns/gear.json` | 服装 10 件（头 2 / 躯干 4 / 腿 2 / 脚 2，带 `insulation` 保暖与 `armor` 护甲）+ 武器 5 件 |
| `ship/frames.json` | 基架 |
| `ship/surfaces.json` | 地板材质 |
| `ship/structures.json` | 设施 13 种；`shape` 字符网格（`$` 占据）、`workAmount` 工时、`size` 包围盒、`passable`、`pipePorts`、`buildCost`、`category` 分类、`uiOrder` 类内排序 |
| `ui/build_categories.json` | 建筑面板分类 8 条（舰务/电力/维生/生产/存储/家具/防卫/其它），字段 `order` + `label` |
| `ship/pipes.json` | 管线介质 |
| `ship/room_functions.json` | 舱室功能判定 8 种：舰桥 / 驾驶室 / 动力室 / 维生 / 卧室 / 厨房 / 餐厅 / 仓库 |
| `ship/room_presets.json` | 舱室预设 8 条：`fullWidth` 整宽（驾驶室/动力室）、`ship_spine` 中央走廊（舰桥）、`tier` 前后偏好、`alwaysRequired` 敌舰必出、`wealthThreshold` 财富门槛、`fixtures` 舱内设施 |
| `ship/salvage.json` | 打捞产物 |
| `content/events.json` | 叙事事件 |
| `content/factions.json` | 派系 |
| `content/sectors.json` | 星域 |
| `content/ship_rules.json` | 船体规则参数 |
| `content/storytellers.json` | 叙述者难度曲线 |
| `meals/meals.json` | 餐食 |
| `modules/fire_programs.json` | 火灾程序 |

### 4.8 资产

`art/`、`assets/` 按组登记，明细见各目录 `README.md`。

| 路径 | 职责 |
|---|---|
| `art/floor_frame_tile.png` | 256×256 无缝地板 |
| `art/frame_edges/`（31 张） | 基架 31 变体：base、edge_*、corner_*、tip_*、corridor_*、isolated、inner_* |
| `art/frame_edges/README.md` | 基架变体规则 |
| `art/frame_edges/inner_square/`（16 张） | 内角形态定稿备份 |
| `art/placeholders/wall/`（16 张） | 墙 16 邻接 mask，位序 N=1 E=2 S=4 W=8 |
| `art/placeholders/pipe/<Def>/`（16 张） | 管线 16 mask 占位线，`pipe_view` 在用 |
| `art/placeholders/door.png` | 门贴图，64×64，门板位于 x10..53 / y18..45；关闭铺满整格、开启拆两扇回缩到墙根 |
| `art/placeholders/pawn_parts_sheet.png` | 角色部件图集 |
| `art/placeholders/pawn_preview.png` | 角色部件预览 |
| `art/placeholders/pawn_ratkin/`（431 张） | 鼠族 default pawn 贴图，ratkin 拓展 mod 原图：`face/` 428 张（头底图 Ratkinhead/Pointy × Male/Female × 三向 + 眼/眉/嘴/眼睑/情绪层，512×512 同坐标）+ `body/` 3 张（Naked_Thin 三向，256×256，仅躯干） |
| `art/rigs/pawn_default.tscn` | 用户在 Pawn Rig 编辑器装配的 default pawn 骨架：PawnRig 根 + AnimationPlayer + 三向身/头贴图父子（头为身子节点，偏移/缩放已调）；贴图引用为绝对 res:// 路径；尚未接入游戏渲染 |
| `art/rigs/pawn_rig_s.tscn` | 空骨架（根 + AnimationPlayer，无贴图），待定去留 |
| `art/placeholders/preview.png` | 占位图总览 |
| `art/structures/door_single_closed.png` | 门：关闭态 |
| `art/structures/door_single_open.png` | 门：打开态 |
| `art/structures/door_double_half.png` | 门：双开半幅 |
| `art/structures/pipe_preview_pa.png` 等 4 张 | 早期展示图（`preview_sheet.png`、`pipe_style_compare.png`、`wall.png`），非运行时资产 |
| `art/ref/` | 参考图与拐角示意，只读，不参与渲染 |
| `art/白模规格基准.md` | 角色部件坐标系、锚点、层序、命名规范 |
| `art/生图提示词.md` | 美术生图提示词记录 |
| `assets/config/pawn/default.json` | default 小人外观配置（原 rimworld.json 重命名）：`geometry`/`face`/`animation`/`palette`/`parts` 五段；`face` 定义五官层模板与形状，`animation` 定义眨眼/情绪/工作/睡眠映射；视图 `PawnViewLayers` 读它按 z 序绘制 |
| `assets/config/pawn/pawn_pools.json` | 开局随机池：名字、肤色/发色/发型/体型、属性整数浮动幅度；由 `PawnFactory` 读取，同局名字不重复 |
| `assets/ui/` | 标题 logo 与背景 |
| `build/godot/` | 构建产物，不手改 |

### 4.9 lang/ 与 mods/

| 文件 | 职责 |
|---|---|
| `lang/zh_CN.json` | 中文显示名，键对应 `defs` 的 `label` |
| `lang/glossary/glossary.json` | 界面术语解释库：名册表头字段释义 + 性别 / 芯片 / 种族的当前值释义；格式与主词典同构，`Loc.load_all` 经 `EXTRA_PATHS` 合并 |
| `lang/en.json` | 英文显示名 |
| `lang/README.md` | i18n 规范 |
| `lang/wordbanks/README.md` | 词库规范 |
| `lang/wordbanks/adjectives.json` | 形容词 |
| `lang/wordbanks/adverbs.json` | 副词 |
| `lang/wordbanks/nouns.json` | 名词 |
| `lang/wordbanks/verbs.json` | 动词 |
| `lang/wordbanks/narrative_templates.json` | 叙事句式模板 |
| `mods/README.md` | Mod 规范，扫描逻辑未实现 |
| `mods/example_mod/mod.json` | 示例 mod 元信息 |
| `mods/example_mod/defs/extra_traits.json` | 示例 mod 新增 Def |
| `mods/example_mod/patches/tweaks.json` | 示例 mod Patch 写法 |

### 4.10 docs/

人类检索用文档库。分两层：`docs/design/` 记设计意图与实现偏离（只在意图变化或出现新偏离时改），`docs/` 00–16 记当前实现（随代码同步）。三段（待做 / 已知缺陷 / 可发展方向）只写 00 篇，各系统篇只在文末留指针。

| 文件 | 职责 |
|---|---|
| `docs/README.md` | 文档库索引：篇目表、按问题找文档、维护规则 |
| `docs/00-进度与路线.md` | 全局快照、系统成熟度、已做、全部待做（§4.5 分系统）、已知缺陷（§4.6）、可发展方向（§9）、优先级与开工顺序；各系统篇的缺口只在此汇总（合并原 00 与 10） |
| `docs/01-架构与运行.md` | 目录分工与红线、运行时配置、三阶段帧、30 Hz、时间系统、Def 驱动、本地化、渲染分层、坐标换算 |
| `docs/02-船体与建造.md` | FrameGrid 六层、基架/地板/墙/门外观、形状系统与 sha256 缓存、寻路舱室、建造队列、管线与伤害 |
| `docs/03-乘员与AI.md` | Pawn 四层、真实/宣称属性、权限三分支与服从分、plan/apply 闭环、表现、主场景实际行为 |
| `docs/04-界面与交互.md` | UI 分层与坐标、底边栏、建筑面板、建造预览、队列面板、相机、选择器、信息面板、输入归属规则 |
| `docs/05-美术与资源管线.md` | 资源目录、生成器清单、与代码强耦合的常量表、贴图规格、角色分层外观配置 |
| `docs/06-叙事星域与经济.md` | 叙事者/事件/财富、星域生成与跳转、烹饪物流炮塔、主循环缺口 |
| `docs/07-工具链与验证.md` | 命令表与通过标准、自检覆盖范围、截图与注入输入、对拍、文件登记、交付清单 |
| `docs/08-RimWorld借鉴.md` | RimWorld 借鉴单一汇总：本机源码概念对照/已抄/没抄/深挖、开源 mod 库、公开文章机制、优先级与版权边界（合并原 08 与 14） |
| `docs/09-小人语音.md` | 哔哔啵啵：原理、参数表、移植对照与逐采样证据、男女基础/随机参数/固化、播放/气泡/台词、API 速查、扩展方向 |
| `docs/11-数值总览.md` | **脚本生成，不要手改**：需求衰减与阈值、设施造价/工时/恢复、单位属性、状态效果、工种、平衡观察 |
| `docs/15-系统流程与循环.md` | 全部流程/循环 A→B→C 逐步落点：读/调用文件:函数、作用行为、去向、回边；附文件→流程反查表 |
| `docs/16-工程导航.md` | **脚本生成，不要手改**：场景引用单一来源、节点树、signal / autoload / Def 字符串键、数据文件、接手路径（由 `tools/gen_project_map.py` 生成） |
| `docs/project_map.json` | **脚本生成，不要手改**：16 篇的机器可读依赖索引 |
| `docs/HANDOFF.md` | 工程交接：开工前必读、工程入口、进度快照、强制工作流、验证命令、Git 使用、Godot 编辑器关联导览、已知缺口、下一步建议、注意事项（唯一交接文档） |
| `docs/design/D1-游戏概念书.md` | 设计层：定位、三大体验支柱、七条卖点、实现对照、设计演进 |
| `docs/design/D2-核心循环设计.md` | 设计层：三层循环、七条资源链、危机咬合、循环实测 |
| `docs/design/D3-系统设计spec.md` | 设计层：Def 契约与各系统数据结构、算法；每章末附「实现落点与偏离」 |
| `docs/design/D4-Demo范围表.md` | 设计层：做 / 简化 / 不做边界、13 项验收清单、范围实测、漂移记录 |
| `docs/design/D5-技术方案.md` | 设计层：实际目录树、技术路线偏离、M0–M6 里程碑实测、文档体系 |
| `docs/design/D6-交接文档.md` | 设计层：现状快照、工具链命令、校验状态、未拍板决策、已知的坑 |

设计层口径：D1–D6 记录「原设计是什么、为什么改、改到哪」，不描述当前细节；与实现层矛盾时以实现层为准。原件（2026-11-28 v1.0）留存在工程外 `RingCosmo/_docs_archive/RingCosmo/` 作历史基线。

### 4.11 addons/

| 文件 | 职责 |
|---|---|
| `addons/README.md` | addons/ 目录职责与命名规范 |
| `addons/pawn_rig_editor/plugin.cfg` | 插件清单 |
| `addons/pawn_rig_editor/pawn_rig_editor.gd` | EditorPlugin：挂右侧停靠面板、转发画布输入 |
| `addons/pawn_rig_editor/editor_panel.gd` | 停靠面板 UI：贴图父子树、定点编辑、跨图点连接、AnimationPlayer、分类资源库 |

---

### 4.12 逐脚本边界与弊端

口径：一句边界或弊端。功能与职责见 §4.1–§4.11 各目录表，此处不重复。

#### 4.12.1 core/ 基础层

| 脚本 | 边界与弊端 |
|---|---|
| `def_base.gd` | `object` / `array` 内部不递归校验；未知 `def_type` 报错后仍注册进表 |
| `def_database.gd` | 全量加载无增量刷新；不扫 `mods/`（P3-3）；`object` 内的引用不解析 |
| `simulation.gd` | Demo 期串行直通；阶段间共享可变状态未清理，正式多线程前须重构 |
| `thread_pool.gd` | 空壳，未启动线程；正式多线程仅留接口 |
| `save_manager.gd` | 无实现；世界状态无序列化、版本号、迁移函数 |
| `key_bindings.gd` | 常量表，无重绑界面；设置面板不含键位项 |
| `loc.gd` | 运行时只接中文，`en.json` 未接入；缺键回退显示 key 本身 |
| `debug_log.gd` | 详细模式一次输出全量表格，开销大；只有 info / detail 两档，无分级过滤 |
| `game_settings.gd` | 无音量 / 语言；命令行覆盖不落盘 |
| `bibi_voice.gd` | 单一振荡器、无气声与情绪调制；详见 `docs/09-小人语音.md` §2 |
| `voice_player.gd` | 去重键为 `speaker + 原文`；池满抢最旧无优先级；详见 `docs/09-小人语音.md` §7 |
| `behavior_log.gd` | 默认关闭需手动开；分类键由 `game_screen` 传入，日志器不校验；无跨进程聚合 |
| `voice_profile.gd` | 男女固定 50% 无权重；`scale` 不参与随机；存档未实现故不跨重启复现；详见 `docs/09-小人语音.md` §6 |
| `grid_flood.gd` | 只有 4 邻域，未做 8 邻域与增量更新；`can_enter` 每格一次 `Callable` 调用，大网格（万格级）需改成内联判定 |
#### 4.12.2 game/pawn/ 乘员层

| 脚本 | 边界与弊端 |
|---|---|
| `pawn.gd` | 纯数据但语音种子与参数混入数据层；无序列化（存档禁区）；`voice_opts()` 返回字典引用 |
| `intent.gd` | 无过期 / 取消语义；priority 只在生成时用，无运行时重排 |
| `health.gd` | 只分轻伤 / 重伤两级；无治疗途径，无受伤 / 中毒 hediff |
| `permission.gd` | 右键下令未过它（README_AI §7）；芯片无条件接受，无信任动态 |
| `pawn_ai.gd` | 主循环未接 `plan/apply`（README_AI §7）；任务硬编码四处，P1-1 任务注册表未做 |
| `nav_grid.gd` | 无群体避让；格间换向走斜线抄近路；大规模需区域寻路（P3） |
| `need_seeker.gd` | 只按距离不排队；`occupied` 由 `game_screen` 每 tick 构建，耦合调用方；Social 无对应设施 |
| `speech.gd` | 同一句可连续抽到；`kind` 只按 PawnKind 名过滤；情境优先级写死；详见 `docs/09-小人语音.md` §5 |
| `work_settings.gd` | 只有「建造」参与派工；搬运 / 烹饪 / 医疗格子改了不生效 |
| `hediff.gd` | 只有饥饿 / 缺氧 / 力竭三个；无受伤 / 中毒 / 治疗类 |
| `stat_block.gd` | 装备 `statMods.moveSpeed` 未接入速度；`breakdown()` 只做展示不参与计算 |
| `idle_behavior.gd` | 娱乐设施钩子空转（无 Joy Def）；小憩不恢复需求；动作是占位 |
| `locomotion.gd` | 地形 `moveSpeedMultiplier` 未接入；无群体避让；换向走斜线；装备修正只覆盖 `moveSpeed` 一项 |
#### 4.12.3 game/ship/ 船体层

| 脚本 | 边界与弊端 |
|---|---|
| `frame_grid.gd` | 形状只支持单一材质层；无「必须靠墙 / 可叠放」特殊格；墙无圆角与破损态 |
| `structure_shape.gd` | 非 `$` 字符全按空处理；无多层材质 |
| `shape_cache.gd` | 指纹变化即全量重建，无增量；缓存文件损坏需手动删 |
| `ship_layout.gd` | 只支持矩形 + 整宽舱室，无真正多边形；不保证每舱都有功能设施（财富门槛过滤） |
| `room_detector.gd` | 按墙 / 门边界判定，门开合影响连通；无层级舱室概念 |
| `mass_calculator.gd` | 数值成立但未接主循环（§4.3） |
| `ship_body.gd` | 同上，未接主循环 |
| `pipe_grid.gd` | 按介质小写名（如 `"oxygen"`）存格而非 Def 名，易踩坑；贴图仍是 16 mask 占位线 |
| `pipe_network.gd` | 无玩家布线 UI（P1-3）；连通只按格邻接 |
| `power_system.gd` | 未接全船设备；无负载与优先级 |
| `leak_system.gd` | 无雾 / 视觉表现 |
| `explosion_system.gd` | 无火光表现 |
| `damage_system.gd` | 只做到 wall 层；无修复途径 |
| `fragment_system.gd` | 无视觉表现 |
| `salvage.gd` | 无 UI 与表现 |
| `turret.gd` | 无转向 / 开火 / 命中表现；未接战斗 |
| `build_queue.gd` | 无暂停、无优先级排序、无手动指定建造工 |
| `world_clock.gd` | 纯叙事刻度，不反推物理速度；无暂停与存档 |
| `temperature.gd` | 只有「供氧 / 失氧」两档目标温度，不做热传导、舱间传导、泄漏与设备发热；房间重建后温度表整体清空重来，不做保温插值；行星天气未实现 |
#### 4.12.4 narrative / sector / economy

| 脚本 | 边界与弊端 |
|---|---|
| `game/narrative/wealth_calculator.gd` | 只做数值汇总，无 UI 展示；未接事件产出变化 |
| `game/narrative/storyteller.gd` | 数值可跑，未接主循环（§4.3） |
| `game/narrative/event_executor.gd` | 同上；无事件卡 / 通知条（P1-4） |
| `game/sector/sector_gen.gd` | 无界面；形容词语气只反馈到财富 / 装备预算 |
| `game/sector/navigation.gd` | 无界面与表现（§2） |
| `game/economy/cooking.gd` | 无物品链与表现 |
| `game/economy/logistics.gd` | 无物品链与表现 |
#### 4.12.5 view/ 表现层

| 脚本 | 边界与弊端 |
|---|---|
| `ship_view.gd` | 全占位贴图；墙无圆角 / 破损；设施无工作动画 |
| `pipe_view.gd` | 16 mask 占位线；5 形态素材已按指令删除；无布线交互 |
| `pawn_view_layers.gd` | sleep/nap 为程序化姿态；新 shape 须补 `_draw_part` 分支 |
| `select_view.gd` | 无双击；右键移动按人分配落点，但只按距离贪心、不做人流避让；右键下令未过 `Permission.evaluate`（服从判定在 `game_screen` 的命令入口） |
| `info_panel.gd` | 动作条只有「命令」一个动作；批量指令仅此一种 |
| `action_bar.gd` | 一行固定 4 列，不做纵向自适应；未做拖动排序与快捷键提示 |
| `action_button.gd` | 无禁用态；图标只有 `flag` / `list` 两种 |
| `ui_style.gd` | 只覆盖「底色 + 1px 边框 + 圆角」，虚线、单边、圆角分角等仍要手写；不处理 `content_margin` |
| `ui_motion.gd` | 只有一种缓动（cubic ease-out）与一种位移方向（自下向上）；不做淡入、缩放、缓入 |
| `build_panel.gd` | 分类不能收起；卡条不换行，同类设施超过 10 个会超出屏幕右边界；无搜索与排序；悬停探测走 `_process` 每帧比对按钮矩形，按钮数上百时要换成索引 |
| `build_ghost.gd` | 只显示可建性，不就地显示材料是否够（材料在 `game_screen` 入队时校验）；拆除模式仅显示单格红框，但点任意格拆整件多格设施 |
| `build_queue_panel.gd` | 行数上限 6，超出只提示总数；无拖动排序 |
| `work_panel.gd` | 只有建造生效；勾选模式把优先级压成开/关两态，需精细模式才能设 1–4；行高 56 后面板随人数线性变高，超过 6 人会顶到屏幕上半，未做滚动 |
| `message_log.gd` | 最多 12 条；无点击展开；避让靠调用方读高度，不是自动布局 |
| `bottom_bar.gd` | 常量表未落 Def；`crew` 页签空 |
| `crew_strip.gd` | 头像为纯色几何占位，无真实肖像；状态取 `behavior_state`，不读心情阈值细分 |
| `cursor_temperature.gd` | 位置从 InputEvent 取（不读 get_mouse_position），不能反映真实光标瞬态；只显示该格，不显示热源/设备热量 |
| `health_view.gd` | 能力项是项目口径推导值，不是 RimWorld 的 12 项全套；只有轻/重伤两级，无逐条伤情列表 |
| `resource_column.gd` | 无资源上限 / 变化趋势；颜色只能写死十六进制，没有图标 |
| `need_bars.gd` | 只显示 `pawn.needs` 里存在的项；无悬停说明、无历史曲线 |
| `pawn_hover_card.gd` | 只认屏幕距离 22px，无延迟计时（RimWorld 是 0.35s）；不显示技能与关系 |
| `bio_window.gd` | 角色页栏位恒空（无部位映射）；记录页无数据（未埋点）；不能拖拽/缩放窗口 |
| `status_corner.gd` | 环境文本为常量「深空 · 真空 · 环境 -270°C」（世界观占位，接近行星的天气未实现）；警告只看 3 项需求，无点击展开。源码第 82 行注释仍残留「季节天气占位」字样 |
| `speech_layer.gd` | 超过 4 次避让仍重叠；每帧全量 `queue_redraw`；详见 `docs/09-小人语音.md` §8 |
| `settings_panel.gd` | 无音量 / 语言；点外部或 Esc 关闭 |
| `float_menu.gd` | 只有「前往 / 拆除」，无实际禁用用例；无指派 / 优先级项 |
| `camera_rig.gd` | 无旋转；平移键状态与掩码三重兜底，改动易回归 |
| `structure_labels.gd` | 只画名字，无状态 / 进度；每帧重绘 |
| `sector_view.gd` | 数值可跑，无交互界面 |
| `game_screen.gd` | 单核串行；逻辑集中在 `_step_*`；无 UI 交互回归自检 |
| `title_screen.gd` | 无「继续游戏」（存档禁区） |
| `pawn_preview.gd` | 调试用，不进游戏 |
| `frame_preview.gd` | 调试遗留，无场景引用（§4.4） |
| `demo_panel.gd` | 早期调试残留 |
| `pipe_menu.gd` | 占位菜单，无完整布线交互 |
| `restrict_panel.gd` | 只对芯片生效；跨午夜窗口在 `game_screen` 判定，面板不显示窗口有效性 |
#### 4.12.6 scenes/ 与 tools/

| 脚本 | 边界与弊端 |
|---|---|
| `scenes/main.gd` | 只做 headless 数值，不含 UI 交互回归；Def 规模断言写死 139/33，加 Def 要改；退出有 ObjectDB 泄漏警告 |
| `tools/shot_on_arg.gd` | 只截图，无交互自动化；用户参数须放 `--` 之后 |
| `tools/parity_check.gd` | 只打印，需人工 diff，无自动断言 |
| `tools/ship_preview.gd` | 只打印，无断言 |
| `tools/voice_preview.gd` | 样例仍用旧 `fish` / `lumo`，不覆盖男女新基础；峰值与 RMS 只打印，无阈值断言 |

### 4.13 关键算法与参数

按算法给出「落点 → 做法 → 关键参数」。这些常量散在代码里，不在 `defs/` 中，故 `docs/11` 不收录。


#### 4.13.1 数据管道与仿真


| 算法 | 落点 | 做法 | 关键参数 |
|---|---|---|---|
| Def 分派与引用解析 | `def_database.gd` | 按 `def_type` 实例化 `RingDef`，唯一性校验，引用字段延迟解析 | 34 类型，150 Def |
| 三阶段帧 | `simulation.gd` | 决策/执行/收尾分函数，固定步长累加 | 30 Hz，单次最多 8 步 |
| 世界时钟 | `world_clock.gd` | tick 累加换算日/月/年 | 30000 ticks/天，30 天/月 |
| 属性管道 | `stat_block.gd` | `(base + Σoffset) × Πfactor`，part 来自 hediff 与心情 | 心情 factor 夹 0.8–1.0 |
| 权限裁决 | `permission.gd` | 服从分阈值三分支 + 可见理由 | 接受 0.65 / 打折 0.40 |

#### 4.13.2 船体与建造


| 算法 | 落点 | 做法 | 关键参数 |
|---|---|---|---|
| 基架选块 | `ship_view.gd::_frame_tile_name` | 四邻掩码选 31 变体，与 `autotile.py` 对拍 | 256 组合 |
| 墙邻接 | `gen_wall_tiles.py` | 每格独立方块，连接侧不收边，仅南侧暴露画前脸 | 16 mask，N=1/E=2/S=4/W=8 |
| 形状解析与旋转 | `structure_shape.gd` | `$` 占据、归一到左上、90° 顺时针 `(x,y)→(h-1-y,x)` | 凹形成立 |
| 形状缓存 | `shape_cache.gd` | 拼 shape 文本算 sha256，未变命中缓存 | `user://cache/structure_shapes.json` |
| 舱室识别 | `room_detector.gd` | flood fill 按可通行且非墙/门连通块，按设施推断功能 | 门格阻断 |
| 寻路 | `nav_grid.gd` | AStar2D 格网，增量连接/断开 | — |
| 建造派工 | `game_screen._pick_builder` | 按工作优先级取人，同级比距离，施工点取形状外沿最近可走格 | `BUILD_RATE=2.0` |
| 建造经济 | `game_screen._on_build_requested/_refund_build` | 入队扣料、不足拒单、取消全额退、拆除返 50% | `DEMOLISH_REFUND=0.5` |
| 管线连通 | `pipe_network.gd` | 按介质做连通块，`are_connected`/`component_of` | 5 介质 |
| 血量分派 | `damage_system.gd` | 格级→管线→殉爆统一入口 | 殉爆半径 1、上限 3 级 |
| 质量汇总 | `mass_calculator.gd` | 格质量加权求总质量、质心、惯量 | — |
| 船体积分 | `ship_body.gd::integrate` | 推力/冲量 → 速度/角速度 → 位姿 | 按 `time_scale` 推进 |

#### 4.13.3 乘员行为


| 算法 | 落点 | 做法 | 关键参数 |
|---|---|---|---|
| 需求衰减 | `game_screen._tick_needs_and_hediffs` | `decayRate × dt × 0.002`，睡/闲置减半 | `NEED_DECAY_SCALE=0.002` |
| 需求自助 | `need_seeker.gd` | 挑最缺需求→找最近可用设施→逐秒恢复→到阈值收工 | `seekBelow`/`satisfiedAt` |
| 状态效果同步 | `pawn.sync_hediffs` | 需求低于阈值施加，回升移除，返回变化串 | 饥饿 0.2 / 缺氧 0.2 / 休息 0.15 |
| 连续位移 | `locomotion.gd` | 按米/秒消费路径，一次可跨多格 | 1 格=1 米，人类 1.4 m/s，上限 3 格 |
| 视图插值 | `pawn_view_layers.gd` | `prev.lerp(cur, interp)` 固定步长，走路相位按视觉位移 | 1 tick 视觉延迟 |
| 氧气供给 | `game_screen._refresh_oxygen_supply` | 房间内管道 BFS 连通供氧设施即供氧，氧气回升 | +0.004/秒 |
| 作息判定 | `game_screen._apply_schedule` | 入睡窗口（含跨午夜）内找空床，起床唤醒 | 玩家指令优先 |

#### 4.13.4 语音链路


| 算法 | 落点 | 做法 | 关键参数 |
|---|---|---|---|
| 加权取词 | `speech.gd::line_for` | 按 category 过滤、kind 限定种族，权重累加后随机 | 18 条台词 |
| 情境推导 | `speech.gd::category_of` | Suffocating→Hungry→Exhausted→working→idle 固定优先级 | — |
| 声线采样固化 | `voice_profile.gd::build` | 基础深拷贝，ranges 逐字段 `randf_range`，detune 并入音阶 | 8 字段，种子可复现 |
| 确定性哈希 | `bibi_voice.gd::text_hash` | `(h×31 + codepoint) % 9973`，种子 7 | 同字恒同声 |
| 单字合成 | `bibi_voice.gd::_emit_syllable` | polyBLEP 锯齿→双 SVF 带通（1.0:0.7）→5 ms 起音/25 ms 收尾 | 44.1 kHz，16 位 |
| 滤波系数 | `bibi_voice.gd::_svf_coef` | `f = 2·sin(π·min(fc, sr/6)/sr)`，每声算一次，与原版逐采样等价 | Q 固定 4/5 |
| 播放调度 | `voice_player.gd::say` | 同人同句 1.5 s 去重、同人再开口打断、3 播放器池 | 128 条缓存 |
| 气泡避让 | `speech_layer.gd` | 240 px 折行，矩形相交才上移 24 px，最多 4 次 | 停留 = 时长 + 0.7 s |

#### 4.13.5 叙事与星域


| 算法 | 落点 | 做法 | 关键参数 |
|---|---|---|---|
| 叙事强度 | `storyteller.gd::tick` | 按难度曲线随时间抬强度，事件偏置 | Dramatic 自检 1.04 |
| 事件落地 | `event_executor.gd::execute` | 按财富与难度挑事件，落为格级伤害/管线损伤/泄漏 | 固定 seed 可复现 |
| 星域生成 | `sector_gen.gd::generate` | 同 seed 同结果，类型限三类 | empty/asteroid/debris |
| 烹饪/物流 | `cooking.gd`/`logistics.gd` | 配方扣料产出；格到格自动搬运 | 自检 3.0 |

---

## 5 变更流程

| 目标 | 步骤 |
|---|---|
| 新增设施 | `defs/ship/structures.json` 加条目（含 `workAmount` / `size` / `category` / `uiOrder`）→ `validate_defs.py` → 建筑面板对应分类页签自动出现；代码里放置调 `grid.set_structure(pos, name, false, rotation)` |
| 新增建筑分类 | `defs/ui/build_categories.json` 加条目（`order` 升序 + `label` i18n 键）→ 两个语言包各补一条 → 有设施挂到该分类后页签自动出现 |
| 拆除建筑 | 建筑面板卡条最左的「拆除」常驻卡 → 进拆除模式 → 左键点任意格拆掉最上面一层（设施→门→墙→基架），按 `buildCost × 0.5` 返还；右键 / Esc / 「取消」退出。逻辑入口 `game_screen._demolish_at`（右键 `_demolish_structure` 与命令 `_on_demolish_requested` 都转调它） |
| 新增物资类型 | `defs/items/items.json` 加 `ItemDef`（`label` / `color` 十六进制 / `order` / `stackLimit`）→ 两个语言包补 `def.ItemDef.<名字>.label` → 左上资源列自动出现该行（读取 `grid.total_items(defName)`） |
| 新增舱室预设 | `defs/ship/room_presets.json` 加条目（`roomFunction` 指向 RoomFunctionDef、`tier`、`alwaysRequired`、`wealthThreshold`、`fixtures`）→ 两个语言包补 `def.RoomPresetDef.<名字>.label` → 布局器自动排入 |
| 改建造判定 | 只改 `game/ship/frame_grid.gd::can_place_structure`：形状每格都在界内、有基架、无墙、无门、无其它设施 |
| 改/加设施形状 | 只改 `defs/ship/structures.json` 的 `shape`（每行一个字符串，`$` 占据、其它为空，行宽可不等，自动归一到左上角）。改完直接启游戏：sha256 变了会自动重建 `user://cache/structure_shapes.json`，未变则命中缓存 |
| 加新 UI | 挂在 `scenes/game.tscn` 的 `UI`(CanvasLayer) 下；挂在世界根节点下的 Control 会跟着摄像机缩放平移 |
| Def 加字段 | 改 `defs/_schema.json` → 改 json → 校验 |
| 替换墙、地板、门贴图 | 覆盖同名 png，mask 位序不变；`--editor --quit` 重新导入 |
| 改墙连接变体 | 改 `tools/gen_wall_tiles.py`：连接侧顶面贴格边且不描边，前脸仅南侧暴露时绘制 |
| 改选块规则 | 改 `autotile.py`（含 `--selftest`）→ 同步 GDScript → `parity_check.gd` 对拍 |
| 新增界面节点 | 改 `scenes/game.tscn`，Control 设 `mouse_filter = 2` |
| 改乘员行为 | 数据侧 `game/pawn/pawn_ai.gd`；表现侧 `game_screen.gd::_step_pawns` |
| 改时间节拍 | 只改 `core/simulation.gd::DEFAULT_TICK_HZ`（唯一来源）；`game_screen.STEP_SECONDS` 引用它。衰减/建造/使用都是秒语义不用动。改游戏天长度只改 `world_clock.TICKS_PER_DAY`，重跑 `balance_report.py` |
| 改作息默认值 | `Pawn.sleep_hour` / `wake_hour` 字段默认值（`game/pawn/pawn.gd`）；面板只改运行时 |
| 改氧气规则 | `game_screen.OXYGEN_RESUPPLY_RATE` 与 `_refresh_oxygen_supply`；管道布线在 `_build_world` |
| 加自运行观察 | 命令行 `--autorun-days=N`：5 倍速静音跑到第 N 天，行为日志落盘后自动退出 |
| 改移动速度 | 只改 `defs/pawns/races.json` 的 `baseStats.moveSpeed`（米/秒，一格 = 一米）；步频跟位移自动同步，不用改代码。改完重跑 `balance_report.py` |
| 改闲置行为 | 只改 `game/pawn/idle_behavior.gd` 的权重 / 时长常量；表现由 `pawn_view_layers.gd` 的 `_draw_nap`。速度倍率走 `pawn.speed_scale`，`Locomotion.speed` 乘它 |
| 改移动手感 | 只改 `game/pawn/locomotion.gd`（`METERS_PER_CELL` / `DEFAULT_SPEED`）与 `pawn_view_layers.gd`（`DATA_STEP` / `STRIDE_RAD_PER_METER`）；数据层与视图层的分工见 03 篇 §6.1 |
| 改小人形象 / 加层 | 改 `assets/config/pawn/default.json`（几何/五官模板/动画映射/层 shape/z/enabled）；换贴图＝替换 `art/placeholders/pawn_ratkin/` 同名原图；新增层＝加一行配置＋在 `pawn_view_layers.gd._draw_part` 加一个 shape 分支；换整套风格＝复制配置为 `<style>.json` 并改 `pawn.tscn` 的 `style` |
| 改开局随机范围 | 改 `assets/config/pawn/pawn_pools.json`（名字/外观池、`abilities.integer_jitter`）；总点数校正规则在 `pawn_factory.gd`，下次开局生效 |
| 加状态效果 | `defs/pawns/hediffs.json` 加条目（`triggerNeed` 指向 NeedDef、`triggerBelow`、`efficiency`）→ 两个语言包补 label → `Pawn.sync_hediffs` 自动施加/移除 |
| 加工种 | `defs/pawns/work_types.json` 加条目 → 补 label → 工作面板自动出行；要在 AI 里真正用到，需在派工处按该 `def_type` 取名 |
| 加右键菜单项 | `game_screen._on_context_requested` 里往 `options` 追加 `{label, action, disabled?, reason?}` |
| 加信息面板维度 | `view/info_panel.gd`：`DIMS` 加键 → `DIM_LABELS` 加中文 → `_dim_lines()` 加分支；无选中/多选/设施走摘要，不受影响 |
| 看舰船布局对不对 | 标题「选项」开详细日志（或命令行加 `-- --verbose`），进游戏即打印环境 / Def 统计 / 布局 ASCII / 舱室表 / 设施落位 / 敌舰抽样，同时写 `user://logs/run_*.log`；游戏中 F10 随时切换 |
| 让某个角色说话 | `game_screen._say(pawn, category)`；新情境先加 `SpeechLineDef`（`defs/pawns/speech_lines.json`）再在 `HEDIFF_SPEECH` 或调用处点名；API 见 09 篇 §11 |
| 加声线 / 调随机波动 | 新链路：`defs/pawns/voice_bases.json` 加 `VoiceBaseDef`（8 项参数 + `gender`），PawnKind 用 `voiceBase` 指名或按 `voiceGender` 自动命中；改波动改 `defs/pawns/voice_random.json` 的 `ranges`，下次生成生效。旧链路：`core/bibi_voice.gd` 的 `VOICES` 加一组 + `PawnKindDef.voice` enum 补项。改完跑 `validate_defs.py` 与全量自检 |
| 调数值 | 改 `defs/` 对应条目 → `python tools/balance_report.py` 重新生成 11 篇 → `validate_defs.py` |
| 加一类底部标签 | `view/bottom_bar.gd` 的 `TABS` 追加 `{id, label, key}` → `game_screen._apply_tab` 里补该 id 的面板开关（新面板挂 `ui_root` 后把 `position.y = bottom_bar.panel_top() - size.y`）→ `KeyBindings.HINTS` 补快捷键名 |
| 加设置项 | `core/game_settings.gd` 加字段 + `load_settings` / `save_settings` 各加一行 + `set_xxx()`；`view/settings_panel.gd` 加控件并在 `_sync()` 里回填 |
| 改文档 | 改 `docs/` 对应篇，同步 §4.10 与 `docs/README.md` 篇目表；生成物（`docs/11`、`docs/16`、`docs/project_map.json`）重跑对应脚本，禁止手改 |

---

## 6 故障对照

| 现象 | 原因 | 做法 |
|---|---|---|
| 引用报 identifier not found | 新 `class_name` 未注册 | `--editor --quit` 建缓存 |
| `--shot` 等自定义参数读不到 | `OS.get_cmdline_args()` 不含用户参数 | 用 `OS.get_cmdline_user_args()` |
| `_ready()` 内切场景报 remove_child busy | 树正忙 | `call_deferred("change_scene_to_file", ...)` |
| 多格设施只画出一格 | 单趟逐格绘制，邻格地板覆盖 | 设施改为第二趟绘制 |
| 旋转缩放后图形偏移一格 | `draw_set_transform` 先缩放后平移 | 平移量传 `PIVOT * (1 - S)` |
| 面板首帧空白 | `configure()` 内 emit，`connect` 在其后 | 先 connect 再 configure |
| 鼠标点选落在错误格 | 视口坐标未换算船体 `position`/`scale` | `(pos - ship.position) / ship.scale`；绘制时反向换算 |
| 选中环缩在角色脚下 | 半径未乘船体缩放 | 半径 = `CELL_SIZE * ship.scale.x * 0.55` |
| 循环变量类型推断报错 | `for x in [-1.0, 1.0]` 为 Variant | 写 `for x: float in [...]` |
| `draw_texture_rect_region` 报类型错 | 第 4 参为 Color（modulate） | 省略或传 `Color.WHITE` |
| 小人形象不显示 / 分层错乱 | `assets/config/pawn/<style>.json` 缺失或 shape 拼错 | 确认 `pawn.tscn` 的 `style` 有对应配置；缺省回退 `default`；新增层须在 `_draw_part` 有 shape 分支 |
| 遍历 `cells.keys()` 数量少于网格 | `FrameGrid._cell()` 懒创建 | 按 `size` 遍历并 `get_cell()` |

---

## 6.1 本项目已修复的显示类故障

| 现象 | 原因 | 做法 |
|---|---|---|
| 整个世界消失，只剩 UI | 背景 `ColorRect` 被放进 `UI` 层（layer 2）盖住世界 | 背景放 `BG` 层（layer −1） |
| UI 跟着缩放/平移 | Control 挂在世界根节点下 | UI 一律挂 `UI` CanvasLayer |
| 设施格与格之间裂一道缝 | 每格四边都内缩 0.14 并用做填充 | 内缩只做在「没有同形状邻居」的边；描边同理 |
| 小字放大后模糊 | 在 scale=2.6 的船体节点里 `draw_string`，先按小字号光栅化再放大 | 文字放不缩放的图层，按屏幕坐标画 |
| 注入输入后预览/光标不动 | `get_viewport().get_mouse_position()` 不随 `push_input` 更新 | 光标一律从 `InputEvent` 里取；世界坐标用 `canvas_transform.affine_inverse()` 换算 |
| 点 UI 面板后选中被清 | 按下被 `Control` 吞、抬起落到世界，选择器当成一次点空地 | 抬起只在「本节点收到过按下」时结算；面板本体 `mouse_filter = STOP`，根节点 `IGNORE` |
| 拖动一次后画面永久跟随鼠标 | 抬起被别的节点当成点击吞掉，摄像机 `_pan_down` 不复位 | 平移键状态放 `_input`（早于 GUI 与 `_unhandled_input`）；掩码 + 全局按键双判 + 失焦通知三层兜底。平移键已改为中键 |
| 自绘菜单/面板画得出点不到，点外也关不掉 | 入树后对零尺寸控件调 `set_anchors_preset`，该 API 会重算 offset 保持当前矩形（仍 0×0）；`_draw` 画在任意局部坐标不受本体限制 | 铺满屏幕一律用 `set_anchors_and_offsets_preset(PRESET_FULL_RECT)`（FloatMenu / SettingsPanel / RestrictPanel 已改） |

## 7 未实现与禁区

数据截至 2026-12-04。以下为经源码核对后仍未实现或明确留接口的项；已完成项已从旧版清单移除。

- 设施行为：需求回升已由 `NeedSeeker` 实现（找床/灶/取食机/发生器、使用回需求）；供电、储物、烹饪产出的物品链未接。
- 选择器：Shift 加选已实现；双击同格全选、中键点击未做。右键下令未过 `Permission.evaluate`，非芯片乘员无条件听令。
- 信息面板：单 Pawn 六维（属性/状态/需求/心情/健康/装备），多选给人数 / 平均心情 / 最缺需求与「命令」待命；`crew` 页签仅提示文案，`work` 页签已实现优先级矩阵。
- 主循环：`PawnAI.plan/apply` 未在 `game_screen` 中使用，自助行为走 `NeedSeeker`；权限判定只在自检中生效。
- 「工作」矩阵只有「建造」真正影响派工；搬运 / 烹饪 / 医疗改了不生效。
- 右键菜单只有「前往交互」与「拆除（返还 50%）」，未做禁用、指派、优先级等选项。
- 快捷键表是常量，无重绑界面（设置面板只做四项调试开关，不含键位）。
- 管线仍为 16 mask 占位图。`art/structures/pipe/` 的 5 形态素材已按指令删除（弃用）；无玩家布线 UI。
- 墙缺圆角与破损态；设施无施工动画；战斗、泄漏、殉爆无表现。
- 存档、mod 扫描、正式多线程：仅接口，不实现。
- 建造队列：入队扣料、拒单、取消退料、作废退料、拆除返还均已实现；暂停、优先级排序、手动指定建造工未做。
- 形状只支持单一材质层，未区分「必须靠墙」「可叠放」等特殊格；`shape` 里除了 `$` 都按空处理。
- 设置面板只有「调试」一组，没有音量 / 语言 / 画面项。
- 舰船布局只支持矩形舱室 + 整宽舱室两种形态；斜边靠逐行收边实现，没有真正的多边形舱室。
- 敌舰生成只产出布局与设施，未接战斗、事件、威胁评估。
- 布局器不保证「每个舱室都有功能设施」：财富门槛过滤掉厨房后，只剩卧室的船也合法。
- 船体物理：`ShipBody` 已驱动视图位姿、相机双模式与跟随开关已实现；无推进输入，船默认静止，质量数值不产生运动。
- 时间系统：`core/simulation.gd` 的三阶段帧未被主场景采用；`game_screen._process` 另有一套 30 Hz 累加器。两处频率常量已统一为 `Simulation.DEFAULT_TICK_HZ`，`advance()` 接线未做。
- 临时验收图集中在 `RingCosmo/ring-cosmo/_screenshots/`（46 张），非运行时资产。

---

<!-- AUTO-REGISTRY:BEGIN -->
## 附录 · 待补职责（脚本自动登记）

> 由 `tools/check_file_registry.py --fix` 生成。**职责必须人工补写**，补完把该行删掉。

| 文件 | 职责 |
|---|---|

<!-- AUTO-REGISTRY:END -->
