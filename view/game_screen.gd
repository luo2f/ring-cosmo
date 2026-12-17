## RingCosmo · 游戏入口（可停留）
## 构建一艘演示船 + 管线 + 两名乘员，实例化现有占位视图；不自动退出。
## 数据层仍是纯 RefCounted，这里只负责把数据映射到场景树。
## UI 全部在 CanvasLayer("UI") 里，摄像机平移缩放不影响界面。
## 〔关联导览〕读取 → defs/**/*.json（经 DefDatabase）、assets/config/pawn/*.json、core/scene_refs.gd（场景 PackedScene 常量）
## 产出 → 场景树视图、30 Hz 主循环、输入指令流、UI 刷新；世界构建见 _build_world
## 调用方 → project.godot 启动链 title.tscn → game.tscn（本脚本为根节点脚本）
## 扩展点 → 新系统挂 _process 累加器或 _step_*；新增 UI 必须挂 UI(CanvasLayer 2)
extends Node2D
class_name GameScreen

const TITLE_SCENE := "res://scenes/title.tscn"
## 模拟步长：唯一来源 core/simulation.gd::DEFAULT_TICK_HZ；1 游戏天 = 30000 ticks（WorldClock）
const STEP_SECONDS := 1.0 / Simulation.DEFAULT_TICK_HZ
## 建造速度：每点 Construction 能力每秒推进的工作量（倍率见 SkillGrowth.speed_mult）
const BUILD_RATE := 2.0
## SkillRuleDef 缺失时的兜底值；正常路径只从 defs/core/skill_rules.json 读。
const SKILL_RULE_DEFAULTS: Dictionary = {
	"xpTable": [], "xpPerWork": 16.0,
	"speedBase": 0.75, "speedPerLevel": 0.025,
	"qualityBase": 0.75, "qualityPerLevel": 0.025,
	"qualityJitter": 0.08, "qualityMin": 0.6, "qualityMax": 1.2,
	"interestWeights": [60, 30, 10], "interestXp": [0.35, 1.0, 1.5],
}
## 拆除返还比例：抄 RimWorld BuildableDef.resourcesFractionWhenDeconstructed = 0.5
## 需求衰减系数（每秒 = decayRate × 0.002）：Hunger 1.0 → 12 游戏小时衰减至 0，
## Rest 0.75 → 16 游戏小时。与 PawnAI.DECAY_SCALE 同值，保证两条路径一致
const NEED_DECAY_SCALE := 0.002
## 有管道供氧的房间里氧气每秒回升量（不降反回，睡一觉也能回满）
const OXYGEN_RESUPPLY_RATE := 0.004
## 舒适：体感温度落在种族舒适区内按此速率回满（0 → 1 约 33 秒）
const COMFORT_RECOVER_RATE := 0.03
## 舒适：体感每偏离舒适区 1°C 每秒扣的量（失压 −40°C 偏离 55°C → 30 秒见底）
const COMFORT_DECAY_PER_C := 0.0006
## 目标心情 → 当前心情的逼近速率（1/秒）：0.05 → 20 秒走完 1.0（wiki 同值）。
const MOOD_SMOOTH_RATE := 0.05
## 精神崩溃临界（0–1 制，RimWorld 35 / 20 / 5 换算）。只做提示，不触发崩溃事件。
const BREAK_MINOR := 0.35
const BREAK_MAJOR := 0.20
const BREAK_EXTREME := 0.05
## 演示船开局物资。正式版应由星域 / 贸易 / 打捞供给，这里只为让建造与拆除闭环跑得通。
## components 供玻璃类（观景窗）建造；材质影响造价后不再统一扣 materials。
const DEMO_STOCK: Dictionary = {"materials": 60.0, "steel": 30.0, "components": 20.0}
## 页签面板左边线：与左下状态栏左边缘同一条线，工作 / 人员 / 管制 / 建筑四块统一左对齐。
const LEFT_DOCK_X := 24.0

## 状态效果 → 台词情境（出现时本人喊一句）
const HEDIFF_SPEECH: Dictionary = {
	"Malnourished": "hungry",
	"Suffocating": "suffocate",
	"Exhausted": "tired",
}

var _step_accum := 0.0
## 闲置行为用的随机源：不固定种子，每次开局的三钟选择不同
var _rng := RandomNumberGenerator.new()
## 世界时钟：每 tick +1，顶栏右上显示时间与安全运行天数
var clock := WorldClock.new()
var _clock_text := ""
## 时间倍速（1x / 3x / 5x）：只把现实时间放大喂给模拟累加器，tick 内逻辑不变
var time_scale: float = 1.0
## 氧气供给：房间索引 -> true（房间里有氧气管且管段连到供氧设施）
var oxygen_rooms: Dictionary = {}
## 乘员行为日志（设置开关 / 自运行观察共用）
var behavior_log := BehaviorLog.new()
var _log_enabled := false
## 自运行观察：--autorun-days=N 时 5 倍速跑到第 N 天结束，落日志自动退出
var _autorun_days := 0
var _autorun_done := false
## 管制面板（作息）
var restrict_panel: RestrictPanel = null
## 右上角倍速按钮：倍率 -> Button
var speed_buttons: Dictionary = {}
## 底边栏当前页签："" / "build" / "work" / "crew"
var active_tab := ""
const TAB_HINTS: Dictionary = {
	"build": "建筑：点上方设施选中，Q/E 旋转，左键入建造队列，右键取消",
	"work": "工作：待实现（分配任务优先级，影响 Pawn 决策）",
	"crew": "人员：待实现（名册 / 芯片植入 / 信任）",
	"restrict": "管制：设置植入芯片乘员的作息（入睡 / 起床小时），自由民不可管制",
}

var db: DefDatabase = null
var grid: FrameGrid = null
var rooms: RoomDetector = null
var pipes: PipeGrid = null
var chipped: Pawn = null
var free: Pawn = null
## 本次开局全部乘员：1 芯片 + 2 自由民。遍历统一用此数组。
var crew: Array[Pawn] = []
var startup_seed: int = 0
var pipe_view: PipeView = null
var nav: NavGrid = null
var select_view: SelectView = null
var info_panel: InfoPanel = null
var build_panel: BuildPanel = null
var build_ghost: BuildGhost = null
var build_queue_panel: BuildQueuePanel = null
var work_panel: WorkPanel = null
## 人员页签：竖排名册（头像 / 名字 / 性别 / 种族 / 芯片 / 工作 / 心情 / 健康）
var crew_panel: CrewPanel = null
## 悬浮说明层：名册表头与行内格子共用，文案取自 lang/glossary/glossary.json
var tooltip: UiTooltip = null
var message_log: MessageLog = null
var float_menu: FloatMenu = null
var structure_labels: StructureLabels = null
var ship_view: ShipView = null
var shape_cache: ShapeCache = null
var build_queue: BuildQueue = null
## 玩家排队工作（Shift+右键菜单入队）：数据层，按 tick 顺序被空闲乘员取用。
var work_queue: WorkQueue = null
## Pawn -> 正在执行中的排队条目 id，用于完工时 finish。
var _queued_running: Dictionary = {}
var layout: ShipLayout = null
var camera: CameraRig = null
var speech_layer: SpeechLayer = null
var bottom_bar: BottomBar = null
## RimWorld 式 UI：顶部头像条 / 左上资源竖列 / 右下状态角
var crew_strip: CrewStrip = null
var resource_column: ResourceColumn = null
var status_corner: StatusCorner = null
var _resource_accum := 0.0
## 温度模型：舱内宜居 / 舱内失压 / 舱外宇宙背景温度（只查询不模拟）
var temperature := TemperatureModel.new()
var cursor_temp: CursorTemperature = null
## 小人悬浮卡（鼠标停在小人身上出信息卡）
var hover_card: PawnHoverCard = null
## 人物详情大窗（Tab 打开选中单位）
var bio_window: BioWindow = null
## 光标位置从 InputEvent 里存：get_viewport().get_mouse_position() 不随注入事件更新
var mouse_pos := Vector2.ZERO
## 鼠标是否真实移动过：没移动前不显示光标温度，避免开局在 (0,0) 常驻一个框
var _mouse_seen := false
## 船体刚体：整艘船是宇宙中一个独立物理件（位置 / 速度 / 朝向 / 角速度）
var ship_body := ShipBody.new()
var mass_calc: MassCalculator = null
## 相机模式按钮（跟随飞船 / 宇宙固定）
var camera_mode_buttons: Dictionary = {}
## 星域尺寸 = 飞船像素尺寸 × 该倍数（用户定：至少 50 倍，避免过快离开频繁生成）
const SECTOR_SHIP_MULTIPLE := 50.0
## Pawn → PawnViewLayers，气泡与发声点都要用它换算视觉位置
var pawn_views: Dictionary = {}

@onready var ui_layer: CanvasLayer = get_node_or_null("UI") as CanvasLayer
@onready var top_label: Label = get_node_or_null("UI/TopLabel") as Label
@onready var hint_label: Label = get_node_or_null("UI/HintLabel") as Label
@onready var clock_label: Label = get_node_or_null("UI/ClockLabel") as Label
@onready var back_button: Button = get_node_or_null("UI/BackButton") as Button



func _ready() -> void:
	camera = get_node_or_null("Camera") as CameraRig
	# 命令行 --verbose / --no-verbose 优先，随后按设置决定是否开本次运行的日志文件
	GameSettings.apply_cmdline()
	DebugLog.open_run("game")
	Voice.set_enabled(GameSettings.voice_enabled)
	# 自运行观察：--autorun-days=N 固定 5 倍速静音跑到第 N 天结束自动退出
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--autorun-days="):
			_autorun_days = maxi(1, int(arg.get_slice("=", 1)))
	if _autorun_days > 0:
		time_scale = 5.0
		Voice.set_enabled(false)
	_log_enabled = GameSettings.behavior_log or _autorun_days > 0
	GameSettings.changed.connect(_on_settings_changed)
	if not _build_world():
		DebugLog.error("game", "演示世界构建失败")
		return
	_build_views()
	if back_button != null:
		back_button.pressed.connect(_return_to_title)
	DebugLog.info("game", "已进入游戏：船体 %dx%d，舱室 %d，乘员 2，形状 %d，管线 3 层" % [
		grid.size.x, grid.size.y, layout.rooms.size(), shape_cache.shapes.size()
	])


func _exit_tree() -> void:
	# 行为日志开着就落一份，防止白记
	if _log_enabled and not behavior_log.entries.is_empty():
		var path := behavior_log.flush("退出游戏时落盘", clock.tick)
		print("[BehaviorLog] ", path)
	# 回标题后不该还听见舱里的说话声；autoload 的 signal 也一并断开
	Voice.stop_all()
	if GameSettings.changed.is_connected(_on_settings_changed):
		GameSettings.changed.disconnect(_on_settings_changed)
	DebugLog.close_run()


func _build_world() -> bool:
	db = DefDatabase.new()
	if not db.load_all():
		push_error("[Game] Def 加载失败：%d 条错误" % db.errors.size())
		return false

	# 形状预处理：命中缓存就不重新解析，sha256 不同才重建并落盘
	shape_cache = ShapeCache.new()
	shape_cache.build(db)

	# 玩家舰复用敌舰同一布局生成器，但保留全舱室；每次启动只随机布局种子。
	var startup_rng := RandomNumberGenerator.new()
	startup_rng.randomize()
	startup_seed = startup_rng.randi()
	layout = ShipLayout.generate(db, {
		"scale": "medium",
		"wealth": 200.0,
		"all_rooms": true,
		"randomize_rooms": true,
		"size_jitter": true,
		"seed": startup_seed,
	})
	grid = FrameGrid.new(layout.size, db)
	grid.shape_cache = shape_cache
	layout.apply_to(grid)
	_seed_stock()

	# 寻路图必须在设施摆好之后建，否则不可通行设施会被当成可走
	nav = NavGrid.new()
	nav.build(grid.size, grid.walkable_map())

	rooms = RoomDetector.new(grid)
	rooms.recompute()

	# 管线：电力沿舰桥走廊；氧气主干沿走廊 + 每间舱室一条横管穿墙接主干（预览船全舱供氧）；
	# 弹药沿动力室前一行
	pipes = PipeGrid.new(layout.size, db)
	var span := layout.bridge_span()
	for y in range(span.x, span.y + 1):
		pipes.set_pipe(Vector2i(layout.bridge_column, y), "PowerCable")
	# 氧气主干：舰桥整列贯通到船首尾，驾驶室 / 动力室的横管才能接上
	for y in range(1, layout.size.y - 1):
		pipes.set_pipe(Vector2i(layout.bridge_column, y), "OxygenPipe")
	for x in range(3, layout.size.x - 3):
		pipes.set_pipe(Vector2i(x, layout.size.y - 4), "AmmoLine")
	for room in layout.rooms:
		if bool(room["ship_spine"]):
			continue
		var rect: Rect2i = room["rect"]
		var mid_y := rect.position.y + rect.size.y / 2
		var end_x := rect.position.x + rect.size.x - 1
		for x in range(rect.position.x, end_x + 1):
			pipes.set_pipe(Vector2i(x, mid_y), "OxygenPipe")
		# 穿墙连主干：舰桥侧的墙格也走管（舰桥列整列已有氧气管）
		var wall_x := layout.bridge_column - 1 if rect.position.x < layout.bridge_column \
			else layout.bridge_column + 1
		pipes.set_pipe(Vector2i(wall_x, mid_y), "OxygenPipe")
	_refresh_oxygen_supply()
	# 温度依赖「房间 + 供氧」两张表，供氧算完再配置
	temperature.configure(rooms, oxygen_rooms)

	build_queue = BuildQueue.new()
	work_queue = WorkQueue.new()
	crew = PawnFactory.generate_crew(db, startup_seed + 1)
	if crew.size() != 3:
		push_error("[Game] 开局乘员生成失败：期望 3 人，实际 %d" % crew.size())
		return false
	chipped = crew[0]
	free = crew[1]
	for i in range(crew.size()):
		var y := span.x + 1 + i
		Locomotion.place(crew[i], _first_walkable(Vector2i(layout.bridge_column, y)))
	# 演示用：让第一名自由民的饥饿接近临界，进场约 2 秒即可看到需求驱动出的状态效果
	free.needs["Hunger"]["value"] = 0.24
	print("[Startup] seed=%d ship=%s crew=%s" % [startup_seed,
		_layout_signature(), _crew_signature()])
	_dump_layout()
	return true


## 氧气供给计算：从供氧设施（OxygenGenerator）脚下的氧气管沿管道 4 邻域 BFS，
## 活管网覆盖到的房间全部供氧；没连到供氧设施的管段是死管，其房间照常耗氧。
func _refresh_oxygen_supply() -> void:
	oxygen_rooms.clear()
	if pipes == null or grid == null or rooms == null:
		return
	var pipe_set := {}
	for at in pipes.pipe_cells("oxygen"):  # PipeGrid 以介质名（小写）存格，不是 Def 名
		pipe_set[at] = true
	var seeds: Array = []
	for at in grid.cells.keys():
		if str(grid.cells[at].get("structure", "")) != "OxygenGenerator":
			continue
		# 种子：供氧设施占地格 + 四邻的氧气管
		if pipe_set.has(at):
			seeds.append(at)
		for offset in GridFlood.OFFSETS:
			var next: Vector2i = at + offset
			if pipe_set.has(next):
				seeds.append(next)
	var can_enter := func(at: Vector2i) -> bool:
		return pipe_set.has(at)
	for cell in GridFlood.reachable(seeds, can_enter).keys():
		var room_index := int(rooms.cell_to_room.get(cell, -1))
		if room_index >= 0:
			oxygen_rooms[room_index] = true
	# 破舱：舱体漏气，生命维持供氧失效（无氧 → 火自灭）。
	for index in rooms.room_breached.keys():
		oxygen_rooms.erase(int(index))


func _room_supplied(cell: Vector2i) -> bool:
	if rooms == null:
		return false
	return oxygen_rooms.has(int(rooms.cell_to_room.get(cell, -1)))


## 把开局物资堆到仓库舱室：建造扣料与拆除返还都从全船总量走，放哪一格不影响结算。
func _seed_stock() -> void:
	for room in layout.rooms:
		if str(room["function"]) != "CargoBay":
			continue
		var rect: Rect2i = room["rect"]
		var at := rect.position + Vector2i(1, 1)
		if not grid.is_walkable(at):
			at = rect.position
		for key in DEMO_STOCK.keys():
			grid.add_item(at, str(key), float(DEMO_STOCK[key]))
		return


func _layout_signature() -> String:
	var parts := PackedStringArray()
	for room in layout.rooms:
		parts.append("%s:%s" % [str(room["def_name"]), str(room["rect"])])
	return "|".join(parts)


func _crew_signature() -> String:
	var parts := PackedStringArray()
	for pawn in crew:
		parts.append("%s/%s/%s/%s" % [pawn.label(), str(pawn.appearance),
			"/".join(pawn.traits), str(pawn.abilities)])
	return "|".join(parts)


## 布局调试输出：详细日志开启时走 DebugLog 全量转储（ASCII + 舱室表 + 设施落位 + 敌舰抽样），
## 否则只留一行摘要。粒度由「设置 · 输出详细日志」控制。
func _dump_layout() -> void:
	var pawns := crew
	if DebugLog.is_verbose():
		DebugLog.dump_world(db, layout, grid, pawns)
		return
	DebugLog.info("ship", "布局 %s %dx%d：舱室 %d 间，设施 %d 座（未摆 %d）" % [
		layout.scale_name, layout.size.x, layout.size.y, layout.rooms.size(),
		layout.placed_count, layout.missed_count])


## 舱室名单：[中央舰桥] 驾驶室 / 动力室 / 卧室 …
func _room_label_list() -> PackedStringArray:
	var out := PackedStringArray()
	for room in layout.rooms:
		var label := Loc.def_label(str(room["def_name"]), db)
		out.append("[%s]" % label if bool(room["ship_spine"]) else label)
	return out


## 从给定格开始向下找第一个可走格，避免乘员落在墙或设施里。
func _first_walkable(from: Vector2i) -> Vector2i:
	for step in range(0, 8):
		for offset: Vector2i in [Vector2i(0, step), Vector2i(0, -step)]:
			var at: Vector2i = from + offset
			if grid.is_walkable(at):
				return at
	return from


func _build_views() -> void:
	var ship_scene: PackedScene = SceneRefs.SHIP
	var ship := ship_scene.instantiate() as ShipView
	add_child(ship)
	ship_view = ship
	ship.bind(grid, rooms)
	ship.bind_build_queue(build_queue)
	# 17×20 的船按 1:1 落屏：宽 544 / 高 640，正好落在顶栏与底边栏之间
	ship.position = Vector2(430.0, 140.0)
	ship.scale = Vector2(1.0, 1.0)
	# 船体刚体：位置/朝向从这里驱动，视图只做映射
	mass_calc = MassCalculator.new(grid)
	ship_body.position = ship.position
	ship_body.refresh(mass_calc)
	# 相机跟随这艘船
	if camera != null:
		camera.target = ship
		# 视口中心对准船体几何中心（Camera2D.position 是视图中心，不是目标原点）
		camera.target_local_center = Vector2(layout.size) * FrameGrid.CELL_SIZE * 0.5
		# 星域尺寸：飞船像素尺寸 × 50（至少），相机可平移范围按星域给
		var ship_px := Vector2(layout.size) * FrameGrid.CELL_SIZE
		var sector_px := ship_px * SECTOR_SHIP_MULTIPLE
		var sector_center := ship.position + ship_px * 0.5
		camera.set_pan_limit(Rect2(sector_center - sector_px * 0.5, sector_px))

	pipe_view = PipeView.new()
	add_child(pipe_view)
	pipe_view.bind(pipes)
	pipe_view.position = ship.position
	pipe_view.scale = ship.scale
	# 管线层默认关闭（RimWorld 式覆盖层），按 P 才显示
	pipe_view.set_layer_visible(false)

	var pawn_scene: PackedScene = SceneRefs.PAWN
	for subject in crew:
		var pawn := subject as Pawn
		var view := pawn_scene.instantiate() as PawnViewLayers
		ship.add_child(view)
		view.bind(pawn)
		view.tick_interval = STEP_SECONDS / time_scale
		view.position = pawn.pos * FrameGrid.CELL_SIZE
		pawn_views[pawn] = view
		# 演示船放大了 2.6 倍，名字标签会压住人物；身份改由侧栏说明
		if view.status_label != null:
			view.status_label.visible = false

	var sector_gen := SectorGen.new()
	sector_gen.configure(db)
	var sector := sector_gen.generate("StandardSector", Vector2i(3, 4), 0)
	var sector_view := SectorView.new()
	add_child(sector_view)
	sector_view.bind(sector)
	sector_view.position = Vector2(1280.0, 190.0)
	sector_view.scale = Vector2(2.4, 2.4)

	# UI 一律挂在 CanvasLayer 下：摄像机缩放/平移不动界面
	var ui_root: Node = ui_layer if ui_layer != null else self

	# 设施名与预览文字统一用 UI 主题字体（项目未注册翻译文件，字形回退引擎字体）
	var ui_font: Font = null
	if hint_label != null:
		ui_font = hint_label.get_theme_font("font")

	# 对话气泡：世界层、不随船体缩放
	speech_layer = SpeechLayer.new()
	add_child(speech_layer)
	speech_layer.configure(ui_font)

	structure_labels = StructureLabels.new()
	# 挂世界层：位置与船同坐标系（天然正确）；文字用 draw_set_transform 抵消相机旋转
	add_child(structure_labels)
	structure_labels.configure(grid, db, ship, ui_font)

	var panel_scene: PackedScene = SceneRefs.DEMO_PANEL
	var panel := panel_scene.instantiate() as DemoPanel
	ui_root.add_child(panel)
	panel.offset_left = 1210.0
	panel.offset_top = 400.0
	panel.offset_right = 1570.0
	panel.offset_bottom = 604.0
	panel.set_text("船体：%d×%d　舱室 %d 间\n%s\n乘员：1 芯片 + 2 自由民（随机生成）\n蓝衣看真实属性；橙衣只信自称\n管线：电力 / 氧气 / 弹药 · 按 P 切层\n滚轮缩放 · 中键拖平移" % [
		layout.size.x, layout.size.y, layout.rooms.size(),
		"、".join(_room_label_list())])

	build_queue_panel = BuildQueuePanel.new()
	ui_root.add_child(build_queue_panel)
	build_queue_panel.position = Vector2(1210.0, 668.0)
	build_queue_panel.size = Vector2(360.0, 168.0)
	build_queue_panel.setup()
	build_queue_panel.cancel_requested.connect(_cancel_job)
	build_queue_panel.pause_toggled.connect(_on_queue_pause_toggled)
	build_queue_panel.priority_changed.connect(_on_queue_priority_changed)
	build_queue_panel.assign_requested.connect(_on_queue_assign_requested)
	build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)

	# 左上资源竖列：抄 RimWorld ResourceCounter，读全船物资总量
	resource_column = ResourceColumn.new()
	ui_root.add_child(resource_column)
	resource_column.setup(grid, db, ui_font)

	if top_label != null:
		top_label.text = "演示船体 · 墙/门/管线/设施均为占位贴图"

	# 左下信息面板：摘要 + 维度按钮 + 维度详情弹框；无选中时整体隐藏
	# 宽给 560：摘要面板本身 380，右侧 546 起还有动作按钮条，须落在本节点 rect 内
	info_panel = InfoPanel.new()
	ui_root.add_child(info_panel)
	info_panel.position = Vector2(24.0, 240.0)
	info_panel.size = Vector2(560.0, 646.0)
	info_panel.setup(db, grid)
	info_panel.command_pressed.connect(_on_command_pressed)

	# 选择器最后挂，保证选框和选中环画在船体/人物之上
	select_view = SelectView.new()
	add_child(select_view)
	# 先连信号再 configure：configure 内部会 emit 一次首帧选中，连晚了面板就是空的
	select_view.selection_changed.connect(_on_selection_changed)
	select_view.context_requested.connect(_on_context_requested)
	select_view.configure(grid, nav, ship, crew)

	build_panel = BuildPanel.new()
	ui_root.add_child(build_panel)
	build_panel.setup(db)
	# 面板统一从底栏上沿弹出（_layout_ui 里精确定位）
	# Architect 根节点铺满视口（子控件各自贴底栏），位置交给 _layout_ui
	build_panel.position = Vector2.ZERO
	build_panel.item_picked.connect(_on_build_item_picked)
	build_panel.command_picked.connect(_on_build_command)

	build_ghost = BuildGhost.new()
	add_child(build_ghost)
	build_ghost.ui_font = ui_font
	build_ghost.configure(grid, db, ship)
	build_ghost.requested.connect(_on_build_requested)
	build_ghost.demolish_requested.connect(_on_demolish_requested)
	build_ghost.cancelled.connect(_on_build_cancelled)

	# 悬浮说明层：z_index 最高，名册 / 工作栏 / 建筑栏共用
	tooltip = UiTooltip.new()
	ui_root.add_child(tooltip)
	tooltip.setup(ui_font)
	build_panel.tooltip = tooltip

	# 工作优先级矩阵：行=工种，列=乘员
	work_panel = WorkPanel.new()
	ui_root.add_child(work_panel)
	work_panel.setup(db, crew, ui_font, tooltip)
	work_panel.position = Vector2(160.0, 500.0)
	work_panel.priority_changed.connect(_on_priority_changed)

	# 人员页签名册：竖排一行一人，点行选中并居中镜头
	crew_panel = CrewPanel.new()
	ui_root.add_child(crew_panel)
	crew_panel.setup(db, crew, ui_font, tooltip)
	crew_panel.pawn_clicked.connect(_on_roster_pawn_clicked)

	# 消息堆叠：左上角，抄 RimWorld Messages
	message_log = MessageLog.new()
	ui_root.add_child(message_log)
	# 左下角：底栏上沿再往上，叠在信息面板之上
	message_log.position = Vector2(24.0, 620.0)
	message_log.setup(ui_font)

	# 右键上下文菜单：最后挂，保证在最上层
	float_menu = FloatMenu.new()
	ui_root.add_child(float_menu)
	float_menu.setup(ui_font)

	# 左下角按钮条：仿 RimWorld，按钮自左向右排；新增页签只改 BottomBar.TABS
	bottom_bar = BottomBar.new()
	ui_root.add_child(bottom_bar)
	bottom_bar.tab_pressed.connect(_on_tab_pressed)

	# 管制面板（作息）
	restrict_panel = RestrictPanel.new()
	ui_root.add_child(restrict_panel)

	# 倍速按钮 1×/3×/5×：位置交给右下状态角统一排布
	for entry: Array in [[1.0, "1×"], [3.0, "3×"], [5.0, "5×"]]:
		var btn := Button.new()
		btn.text = str(entry[1])
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 14)
		btn.button_pressed = float(entry[0]) == time_scale
		btn.pressed.connect(_on_speed_pressed.bind(float(entry[0])))
		ui_root.add_child(btn)
		speed_buttons[float(entry[0])] = btn

	# 右下状态角：时钟 / 运行天数 / 警告 / 倍速条
	status_corner = StatusCorner.new()
	ui_root.add_child(status_corner)
	status_corner.setup(clock, ui_font)
	status_corner.set_speed_buttons(speed_buttons)

	# 顶部头像条：点头像同步选中
	crew_strip = CrewStrip.new()
	ui_root.add_child(crew_strip)
	crew_strip.setup(db, crew, ui_font)
	crew_strip.pawn_clicked.connect(_on_crew_pawn_clicked)

	# 光标温度读数：跟随鼠标显示所在格环境
	cursor_temp = CursorTemperature.new()
	ui_root.add_child(cursor_temp)
	cursor_temp.setup(ui_font)

	# 小人悬浮卡：鼠标停留即出，纯显示层
	hover_card = PawnHoverCard.new()
	ui_root.add_child(hover_card)
	hover_card.setup(db, ui_font)

	# 人物详情大窗：最后加，保证盖在其他 UI 之上
	bio_window = BioWindow.new()
	ui_root.add_child(bio_window)
	bio_window.setup(db, ui_font)

	# 右下相机模式按钮：跟随飞船（船头朝上）/ 宇宙固定方向 / 位置跟随开关
	_build_camera_buttons(ui_root)

	# 提示文字接在标签栏右侧，同一水平带；页签面板从底栏上沿弹
	if hint_label != null:
		hint_label.position = Vector2(bottom_bar.bar_right() + 18.0,
			bottom_bar.panel_top() + 6.0)
		hint_label.size = Vector2(1560.0 - bottom_bar.bar_right() - 8.0, 28.0)
		bottom_bar.set_hint("")
	# 信息面板底边：按当前页签面板上沿算，页签开着时整个状态栏抬到面板之上
	_layout_ui()
	_apply_tab("")


## Esc 分级（抄 RimWorld WindowStack.Notify_PressedCancel：从最上层往下关）：
## 上下文菜单 → 建造模式（BuildGhost 自己会先吞掉）→ 页签面板 → 维度弹框 → 回标题。
func _input(event: InputEvent) -> void:
	# 光标位置在 _input 里跟：早于 GUI 与 _unhandled_input，不会被面板吞掉
	if event is InputEventMouseMotion:
		mouse_pos = (event as InputEventMouseMotion).position
		_mouse_seen = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if KeyBindings.matches(event, "cancel"):
			_cancel_layer()
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "toggle_pipes") and pipe_view != null:
			pipe_view.set_layer_visible(not pipe_view.visible_layer)
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "tab_build"):
			_apply_tab("" if active_tab == "build" else "build")
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "tab_work"):
			_apply_tab("" if active_tab == "work" else "work")
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "tab_crew"):
			_apply_tab("" if active_tab == "crew" else "crew")
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "speak"):
			_speak_selected()
			get_viewport().set_input_as_handled()
		elif KeyBindings.matches(event, "toggle_verbose"):
			_toggle_verbose()
			get_viewport().set_input_as_handled()
		elif (event as InputEventKey).keycode == KEY_TAB:
			_toggle_bio_window()
			get_viewport().set_input_as_handled()


## Tab：打开/关闭选中单位的详情大窗
func _toggle_bio_window() -> void:
	if bio_window == null:
		return
	if bio_window.visible:
		bio_window.close_window()
		return
	var pawns: Array = select_view.get("selected_pawns") if select_view != null else []
	if pawns.is_empty():
		if message_log != null:
			message_log.push("先选一个乘员，再按 Tab 看详情", MessageLog.KIND_FAIL)
		return
	bio_window.open(pawns[0])


## F10：切换详细日志。开启时立刻补一次全量转储，关闭时收尾日志文件。
func _toggle_verbose() -> void:
	var on := not GameSettings.verbose_log
	GameSettings.set_verbose(on)
	if on:
		var path := DebugLog.open_run("game")
		DebugLog.info("log", "详细日志已开启%s" % ("" if path.is_empty() else "，写入 " + path))
		_dump_layout()
	else:
		DebugLog.info("log", "详细日志已关闭")
		DebugLog.close_run()
	if message_log != null:
		message_log.push("详细日志 %s（F10）" % ("开" if on else "关"), MessageLog.KIND_INFO)


func _cancel_layer() -> void:
	if float_menu != null and float_menu.is_open():
		float_menu.close()
		return
	if info_panel != null and info_panel.close_dimension():
		return
	if active_tab != "":
		_apply_tab("")
		return
	_return_to_title()


## 30Hz 固定步长：乘员走格 + 建造任务推进。
func _process(delta: float) -> void:
	if nav == null:
		return
	# 船体物理：整艘船是独立刚体，视图只是它的映射（相机跟随在 CameraRig 里）
	ship_body.integrate(delta * time_scale)
	_sync_ship_view()
	# 标签随船与相机旋转，每帧重绘（文字在 _draw 里自己抵消相机旋转）
	if structure_labels != null:
		structure_labels.refresh()
	_step_accum += delta * time_scale
	while _step_accum >= STEP_SECONDS:
		_step_accum -= STEP_SECONDS
		clock.advance(1)
		# 温度：供氧舱回温 / 失氧舱失温，先于需求推进，让 Comfort 读到当前值
		temperature.update(STEP_SECONDS, oxygen_rooms)
		_step_fire(STEP_SECONDS)
		_step_pawns()
		_step_builds()
	_refresh_clock()
	_resource_accum += delta
	if _resource_accum >= 0.5 and resource_column != null:
		_resource_accum = 0.0
		resource_column.refresh()
	# 光标温度：跟随鼠标刷新（每帧只做一次格换算）
	if cursor_temp != null:
		cursor_temp.set_text(temperature_at_screen(mouse_pos) if _mouse_seen else "", mouse_pos)
	_update_hover_card()
	_check_autorun()
	_poll_panel_slides()


## 鼠标落在某个小人 22px 内就出悬浮卡；每帧只算一次屏幕坐标，不额外开节点
func _update_hover_card() -> void:
	if hover_card == null or ship_view == null or not _mouse_seen:
		return
	var xform := get_viewport().get_canvas_transform()
	var best: Pawn = null
	var best_pos := Vector2.ZERO
	var best_dist := 22.0
	for key in pawn_views.keys():
		var view: PawnViewLayers = pawn_views[key]
		if view == null:
			continue
		var screen: Vector2 = xform * ship_view.to_global(view.position)
		var d := screen.distance_to(mouse_pos)
		if d < best_dist:
			best_dist = d
			best = key
			best_pos = screen
	if best != null:
		hover_card.bind(best, best_pos)
	else:
		hover_card.hide_card()


## 右下相机模式按钮：两种朝向模式互斥 + 位置跟随开关
func _build_camera_buttons(ui_root: Node) -> void:
	var labels: Array = [["align_ship", "跟随飞船"], ["align_space", "宇宙固定"], ["follow_pos", "位置跟随"]]
	var x := 1334.0
	for entry: Array in labels:
		var btn := Button.new()
		btn.text = str(entry[1])
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 13)
		btn.position = Vector2(x, 618.0)
		btn.size = Vector2(74.0, 26.0)
		var id := str(entry[0])
		btn.button_pressed = (id == "align_ship" and camera != null and camera.align_rotation) \
			or (id == "align_space" and camera != null and not camera.align_rotation) \
			or (id == "follow_pos" and camera != null and camera.follow_position)
		btn.pressed.connect(_on_camera_mode_pressed.bind(id))
		ui_root.add_child(btn)
		camera_mode_buttons[id] = btn
		x += 78.0


func _on_camera_mode_pressed(id: String) -> void:
	if camera == null:
		return
	match id:
		"align_ship":
			camera.set_align_rotation(true)
		"align_space":
			camera.set_align_rotation(false)
		"follow_pos":
			camera.set_follow_position(not camera.follow_position)
	# 同步按钮状态（朝向两枚互斥）
	var align := camera.align_rotation
	(camera_mode_buttons["align_ship"] as Button).button_pressed = align
	(camera_mode_buttons["align_space"] as Button).button_pressed = not align
	(camera_mode_buttons["follow_pos"] as Button).button_pressed = camera.follow_position


## 船体刚体 → 视图映射：位置 / 朝向 / 管线层一起跟，任何子视图都不用自己算
func _sync_ship_view() -> void:
	if ship_view == null:
		return
	ship_view.position = ship_body.position
	ship_view.rotation = ship_body.rotation
	if pipe_view != null:
		pipe_view.position = ship_view.position
		pipe_view.rotation = ship_view.rotation
		pipe_view.scale = ship_view.scale


## 倍速切换：视图插值步长同步改，保持「视觉滞后 1 tick」不随倍速放大
func _on_speed_pressed(scale: float) -> void:
	time_scale = scale
	for key in speed_buttons.keys():
		(speed_buttons[key] as Button).button_pressed = is_equal_approx(float(key), scale)
	for view in pawn_views.values():
		(view as PawnViewLayers).tick_interval = STEP_SECONDS / time_scale
	if message_log != null:
		message_log.push("时间倍速 %d×" % int(scale), MessageLog.KIND_INFO)


## 自运行观察：跑到第 N 天结束，落行为日志、打汇总、退出
func _check_autorun() -> void:
	if _autorun_days <= 0 or _autorun_done:
		return
	if clock.tick < _autorun_days * WorldClock.TICKS_PER_DAY:
		return
	_autorun_done = true
	var path := behavior_log.flush("自运行 %d 游戏天（5 倍速，--autorun-days=%d）" % [
		_autorun_days, _autorun_days], clock.tick)
	print("[Autorun] 到达第 %d 天，行为日志：%s" % [_autorun_days, path])
	print(_autorun_summary())
	get_tree().quit()


## 行为日志的分类键：闲置种类 > 设施动词（sleep/operate/use）> 赶路 / 建造 > 通用状态
func _behavior_key(pawn: Pawn) -> String:
	if pawn.idle_kind != IdleBehavior.KIND_NONE:
		return pawn.idle_kind
	if pawn.use_active:
		return pawn.behavior_state
	if not pawn.path.is_empty() or pawn.behavior_state == "move":
		return "move"
	if pawn.current_task.begins_with("build:"):
		return "build"
	return pawn.behavior_state if not pawn.behavior_state.is_empty() else "idle"


## 自运行 stdout 汇总（按占比从高到低）
func _autorun_summary() -> String:
	var lines := PackedStringArray()
	for pawn_label in behavior_log.entries.keys():
		var per: Dictionary = behavior_log.entries[pawn_label]
		var total := 0
		for key in per.keys():
			total += int(per[key])
		var keys := per.keys()
		keys.sort_custom(func(a: String, b: String) -> bool:
			return int(per[a]) > int(per[b]))
		var parts := PackedStringArray()
		for key in keys:
			parts.append("%s %.1f%%（%.0f 现实秒）" % [
				str(BehaviorLog.KEY_LABELS.get(str(key), str(key))),
				100.0 * float(per[key]) / maxf(1.0, float(total)),
				float(per[key]) / 30.0])
		lines.append("%s：共 %d ticks｜%s" % [pawn_label, total, " ".join(parts)])
	return "\n".join(lines)


## 时钟只在游戏分钟变化时刷一次文本（1 游戏分钟 ≈ 0.69 现实秒）
func _refresh_clock() -> void:
	var text := "%s\n%s" % [clock.label_clock(), clock.label_run()]
	if text != _clock_text:
		_clock_text = text
		# 右上只留简短日期（右下状态角显示完整时刻与运行天数）
		if clock_label != null:
			clock_label.text = "本舰日志 · %s" % clock.label_run()
		if status_corner != null:
			status_corner.refresh()
			status_corner.set_warnings(_collect_warnings())


## 屏幕坐标 → 船体格坐标（先反相机到世界，再用船的全局变换反到船局部，支持旋转）
func cell_at_screen(screen_pos: Vector2) -> Vector2i:
	var world := get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	var local := ship_view.to_local(world) if ship_view != null else world
	return FrameGrid.cell_at(local)


## 鼠标位置的温度读数文本（供 CursorTemperature 显示）
func temperature_at_screen(screen_pos: Vector2) -> String:
	return temperature.label_at(cell_at_screen(screen_pos))


## 右下状态角的警告摘要：取需求低于阈值的乘员，一行一条（对应图1 右下的文字块）
func _collect_warnings() -> PackedStringArray:
	var out := PackedStringArray()
	for subject in crew:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		var label := pawn.label()
		for key in ["Hunger", "Rest", "Oxygen"]:
			if not pawn.needs.has(key):
				continue
			var need = pawn.needs[key]
			var cur := float(need.get("value", 0.0)) if need is Dictionary else 0.0
			if cur <= 0.2:
				var hint := str({"Hunger": "食物不足", "Rest": "睡眠不足",
					"Oxygen": "氧气不足"}.get(key, key))
				out.append("%s · %s" % [label, hint])
	return out


func _step_pawns() -> void:
	var hour_now := clock.hour_float()
	# 床位占用表：每个 tick 重算（正在用床 / 正在去床的路上都算占）
	var occupied := {}
	for subject in crew:
		var pawn := subject as Pawn
		if pawn != null and pawn.use_def == "Bed" and pawn.use_cell.x >= 0:
			occupied[pawn.use_cell] = true
	for subject in crew:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		_tick_needs_and_hediffs(pawn)
		if _log_enabled:
			behavior_log.record(pawn.label(), _behavior_key(pawn))
		# 速度倍率只属于散步：被打断后立刻恢复常速，避免半步残影
		if pawn.idle_kind != IdleBehavior.KIND_WANDER and not is_equal_approx(pawn.speed_scale, 1.0):
			pawn.speed_scale = 1.0
		# 使用中：恢复需求、推进进度，不参与走路
		if pawn.use_active:
			_tick_pawn_use(pawn)
			continue
		if not pawn.path.is_empty():
			# 小憩 / 发呆被打断（玩家下令或去回需求）：先把闲置状态收掉
			if pawn.idle_kind == IdleBehavior.KIND_NAP or pawn.idle_kind == IdleBehavior.KIND_LOITER:
				IdleBehavior.stop(pawn)
			# 连续位移：一格 = 一米，按 moveSpeed 米/秒推进，一帧可能走不满一格
			Locomotion.step(pawn, STEP_SECONDS, db)
			# 散步不覆盖状态名，面板要能看出「是在遛弯」而不是赶路
			if pawn.idle_kind == IdleBehavior.KIND_NONE:
				pawn.behavior_state = "move"
			continue
		# 路径走完
		if pawn.current_task == "use":
			_begin_pawn_use(pawn)
			continue
		if pawn.behavior_state == "move":
			pawn.behavior_state = "work" if pawn.current_task.begins_with("interact:") else "idle"
			if pawn.behavior_state == "idle":
				pawn.current_task = ""
		# 排队工作：先给上一项收尾，再从队列取下一项派下去（玩家指令优先于自维持）
		_tick_queued_work(pawn)
		# 待命中：只做玩家显式任务；接到新任务时再过一次服从判定，失败就解除待命。
		# 自维持（吃、睡、吸氧）在此完全屏蔽 —— 这是「命令」与「取消工作」的区别。
		if pawn.command_hold:
			if not pawn.current_task.is_empty() and pawn.command_task != pawn.current_task:
				if _request_command(pawn):
					pawn.command_task = pawn.current_task
				else:
					_apply_command_hold(pawn, false)
			continue
		# 空闲就自己看看缺什么，缺就去找设施（玩家调令优先，此时 current_task 不空）
		if pawn.current_task.is_empty() and pawn.use_def.is_empty():
			_try_self_serve(pawn, occupied)
				# 需求赢过闲置：小憩 / 散步被打断
			if not pawn.use_def.is_empty() and pawn.idle_kind != IdleBehavior.KIND_NONE:
				IdleBehavior.stop(pawn)
		# 作息：芯片乘员到入睡点自动去床睡，到起床点唤醒（玩家指令优先，不抢 current_task）
		_apply_schedule(pawn, hour_now, occupied)
		# 需求都满足、也没指令：小憩 / 散步 / 发呆，别当木桩
		if pawn.current_task.is_empty() and pawn.use_def.is_empty() and pawn.use_active == false:
			IdleBehavior.tick(pawn, STEP_SECONDS, grid, nav, db, _rng)


## 排队工作推进：每项完成后收尾，空闲时从 work_queue 取下一项并派下去。
## 取到 running 条目后写入 _queued_running；被别的指令覆盖则提前 finish。
func _tick_queued_work(pawn: Pawn) -> void:
	if work_queue == null:
		return
	var rid := int(_queued_running.get(pawn, 0))
	if rid > 0:
		var entry := work_queue.find(rid)
		if entry.is_empty():
			_queued_running.erase(pawn)
			return
		var kind := str(entry["kind"])
		var matches := false
		match kind:
			"use":
				matches = pawn.current_task == "use" or not pawn.use_def.is_empty()
			"interact":
				matches = pawn.current_task.begins_with("interact:")
			"move":
				matches = pawn.current_task == "move"
		if not matches:
			# 被右键直接下令 / 建造派工抢走：排队项按完成收尾，不残留 running
			work_queue.finish(rid)
			_queued_running.erase(pawn)
			return
		if pawn.path.is_empty() and not pawn.use_active and pawn.use_def.is_empty():
			# 已到达（interact/move）或已用完（use）：收尾并清空遗留任务串
			work_queue.finish(rid)
			_queued_running.erase(pawn)
			if pawn.current_task.begins_with("interact:") or pawn.current_task == "move" \
					or pawn.current_task == "use":
				pawn.current_task = ""
				pawn.behavior_state = "idle"
		return

	# 空闲：取下一项排队工作，玩家指令优先于自维持与闲置
	if not pawn.path.is_empty() or pawn.use_active or not pawn.use_def.is_empty():
		return
	if not pawn.current_task.is_empty():
		return
	var next_entry := work_queue.next(pawn)
	if next_entry.is_empty():
		return
	var dispatched := false
	match str(next_entry["kind"]):
		"use":
			dispatched = NeedSeeker.assign(pawn, grid, nav, db,
				str(next_entry["payload"]), next_entry["cell"])
		"interact":
			var spot := NeedSeeker.nearest_adjacent(grid, pawn.cell, next_entry["cell"])
			if spot.x >= 0:
				pawn.path = nav.get_path(pawn.cell, spot)
				pawn.current_task = "interact:" + str(next_entry["payload"])
				pawn.behavior_state = "move"
				dispatched = true
	if dispatched:
		_queued_running[pawn] = int(next_entry["id"])
	else:
		# 目标失效：直接收尾，避免队列卡死
		work_queue.finish(int(next_entry["id"]))


# ---------- 设施使用（回需求） ----------

## 到站，开始使用。设施不可用时直接放弃。
func _begin_pawn_use(pawn: Pawn) -> void:
	var def := db.get_def(pawn.use_def)
	if def == null or float(def.get_field("useFor", 0.0)) <= 0.0:
		NeedSeeker.release(pawn)
		return
	pawn.use_active = true
	pawn.use_elapsed = 0.0
	pawn.behavior_state = str(def.get_field("useVerb", "use"))


func _tick_pawn_use(pawn: Pawn) -> void:
	if NeedSeeker.tick_use(pawn, db, STEP_SECONDS,
			grid.structure_quality_at(pawn.use_cell)):
		return
	var was_sleep := pawn.behavior_state == "sleep"
	NeedSeeker.release(pawn)
	if was_sleep:
		_say(pawn, "idle")


## 无人调令且空闲时，按最缺的需求自己找设施。
func _try_self_serve(pawn: Pawn, occupied: Dictionary = {}) -> void:
	var need := NeedSeeker.worst_need(pawn, db)
	if need.is_empty():
		return
	var target := NeedSeeker.find_facility(pawn, grid, db, need, occupied)
	if target.is_empty():
		return
	NeedSeeker.assign(pawn, grid, nav, db, str(target["def_name"]), target["cell"])


# ---------- 作息（管制） ----------

## 判断当前是否在该乘员的入睡窗口内（支持跨午夜：22 → 6）
func _in_sleep_window(pawn: Pawn, hour: float) -> bool:
	var start := pawn.sleep_hour
	var end := pawn.wake_hour
	if start == end:
		return false
	var h := int(hour)
	if start < end:
		return h >= start and h < end
	return h >= start or h < end


## 作息执行：窗口内且休息没到满足线 → 找空床睡下；窗口结束 → 唤醒。
func _apply_schedule(pawn: Pawn, hour: float, occupied: Dictionary) -> void:
	if not pawn.has_chip:
		return
	if _in_sleep_window(pawn, hour):
		if pawn.use_active or not pawn.use_def.is_empty() or not pawn.current_task.is_empty():
			return  # 正在睡觉 / 玩家已下令 / 正在赶别的活，不抢
		var rest: Dictionary = pawn.needs.get("Rest", {})
		var rest_def := db.get_def("Rest")
		var full := float(rest_def.get_field("satisfiedAt", 0.9)) if rest_def != null else 0.9
		if float(rest.get("value", 1.0)) >= full:
			return  # 睡够了：剩下的窗口时间留给闲置行为
		var bed := NeedSeeker.find_facility(pawn, grid, db, "Rest", occupied)
		if bed.is_empty():
			return  # 没空床：先干瞪眼
		if pawn.idle_kind != IdleBehavior.KIND_NONE:
			IdleBehavior.stop(pawn)
		if NeedSeeker.assign(pawn, grid, nav, db, str(bed["def_name"]), bed["cell"]):
			pawn.scheduled_sleep = true
			occupied[bed["cell"]] = true
	elif pawn.scheduled_sleep:
		# 到起床点：放人，顺手没收还没走完的床路径
		NeedSeeker.release(pawn)
		pawn.path.clear()
		pawn.scheduled_sleep = false


# ---------- 建造队列 ----------

## 技能规则的唯一读取口：数值全部来自 SkillRuleDef，代码不写死。
func _skill_rules() -> Dictionary:
	var def := db.get_def("SkillRules")
	if def == null:
		return SKILL_RULE_DEFAULTS.duplicate()
	var out := {}
	for key in SKILL_RULE_DEFAULTS.keys():
		out[key] = def.get_field(key, SKILL_RULE_DEFAULTS[key])
	return out


## 品质档位文字：抄 RimWorld QualityCategory 的五档，阈值在 QualityGradeDef。
func _quality_text(quality: float) -> String:
	return "%s %.2f" % [Loc.def_label(_quality_grade(quality), db), quality]


func _step_builds() -> void:
	if build_queue == null or build_queue.jobs.is_empty():
		return
	if not build_queue.paused:
		# 优先级升序派工：高优先级先挑人；同优先级保持入队顺序（Array.sort_custom 稳定）
		var ordered := build_queue.jobs.duplicate()
		ordered.sort_custom(func(a, b): return int(a.get("priority", 3)) < int(b.get("priority", 3)))
		for job in ordered:
			_advance_job(job)
	if ship_view != null and not build_queue.paused:
		ship_view.queue_redraw()
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)


func _advance_job(job: Dictionary) -> void:
	var builder := job["assigned"] as Pawn
	if builder == null:
		builder = _pick_builder(job)
		if builder == null:
			return  # 保留原状态（waiting / hauling），不覆盖
		_assign_job_to_builder(job, builder)
		return

	# 被人手动下令抢走了：释放这名乘员，任务回待派工
	if not builder.current_task.begins_with("build:"):
		job["assigned"] = null
		job["forced"] = false
		job["state"] = BuildQueue.STATE_WAITING
		return

	# 搬运阶段：乘员先到仓储，逐趟把材料搬到工地，集齐后才去施工点。
	if str(job["state"]) == BuildQueue.STATE_HAULING:
		_advance_haul(job, builder)
		return

	if builder.cell != job["spot"]:
		if builder.path.is_empty():
			# 路走完了却不在施工点：重算一次，避免原地卡死
			var spot := build_queue.work_spot(job, builder.cell, grid)
			if spot.x >= 0:
				job["spot"] = spot
				builder.path = nav.get_path(builder.cell, spot)
				job["state"] = BuildQueue.STATE_MOVING
		return

	job["state"] = BuildQueue.STATE_WORKING
	builder.behavior_state = "work"
	var rules := _skill_rules()
	# 旧写法把 0–20 等级直接当倍率（12 级 = 12 倍速），工作量数值形同虚设；
	# 现改为 0.75 + 0.025×等级，状态/心情折减仍走 StatBlock。
	var eff_level := StatBlock.value(builder, builder.get_raw_ability("Construction"), db)
	var rate := BUILD_RATE * SkillGrowth.speed_mult(eff_level,
		float(rules.get("speedBase", 0.75)), float(rules.get("speedPerLevel", 0.025)))
	var work := rate * STEP_SECONDS
	job["work_done"] = float(job["work_done"]) + work
	# 经验按实际推进的工作量给，取消任务只拿到已做的部分；兴趣倍率在 Pawn.learn 内生效。
	builder.learn("Construction", work * float(rules.get("xpPerWork", 16.0)), rules)
	if float(job["work_done"]) >= float(job["work_total"]):
		_complete_job(job)


## 派工：先看「建造」工种优先级（0 关，1 最高…4 最低），同级再比距离。
## 抄 RimWorld 的取活顺序：WorkGiver 按优先级展开，逐个 ShouldSkip。
func _pick_builder(job: Dictionary) -> Pawn:
	var best: Pawn = null
	var best_key := 1 << 30
	for subject in crew:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		if not build_queue.job_of(pawn).is_empty():
			continue
		# 待命中的人不接自动派活，等玩家自己派
		if pawn.command_hold:
			continue
		var priority := pawn.work_priority("WorkConstruct")
		if priority == WorkSettings.OFF:
			continue
		var origin: Vector2i = job["origin"]
		var dist := absi(pawn.cell.x - origin.x) + absi(pawn.cell.y - origin.y)
		var key := priority * 1000 + mini(dist, 999)
		if key < best_key:
			best_key = key
			best = pawn
	return best


## 把 job 派给指定乘员：写目标点、路径、任务串；自动派工与手动指派共用同一入口。
## 搬运阶段目标点是仓储格，施工阶段才是施工点。
func _assign_job_to_builder(job: Dictionary, builder: Pawn) -> void:
	var hauling := str(job["state"]) == BuildQueue.STATE_HAULING
	var target: Vector2i = job["source"] if hauling else build_queue.work_spot(job, builder.cell, grid)
	if not hauling and target.x < 0:
		job["state"] = BuildQueue.STATE_WAITING
		return
	if hauling and target.x < 0:
		target = build_queue.work_spot(job, builder.cell, grid)
	job["assigned"] = builder
	job["spot"] = target
	builder.path = nav.get_path(builder.cell, target)
	builder.current_task = "build:%d" % int(job["id"])
	builder.behavior_state = "move"
	if not hauling:
		job["state"] = BuildQueue.STATE_MOVING


func _on_queue_pause_toggled(paused: bool) -> void:
	if build_queue == null:
		return
	build_queue.set_paused(paused)
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)
	if message_log != null:
		message_log.push("建造队列已%s" % ("暂停" if paused else "继续"), MessageLog.KIND_INFO)


func _on_queue_priority_changed(job_id: int, value: int) -> void:
	if build_queue == null:
		return
	build_queue.set_priority(job_id, value)
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)


## 手动指派：把当前选中的乘员锁到该任务；已在别的建造任务上的乘员跳过。
func _on_queue_assign_requested(job_id: int) -> void:
	if build_queue == null or select_view == null:
		return
	var job := build_queue.find(job_id)
	if job.is_empty():
		return
	for subject in select_view.selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		if not build_queue.job_of(pawn).is_empty():
			continue
		build_queue.force_assign(job_id, pawn)
		_assign_job_to_builder(job, pawn)
		break
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)


func _complete_job(job: Dictionary) -> void:
	var def_name := str(job["def_name"])
	var origin: Vector2i = job["origin"]
	var build_def := db.get_def(def_name)
	var layer := str(build_def.get_field("layer", "structure")) if build_def != null else "structure"
	if not grid.can_place_build(origin, def_name, int(job["rotation"]), layer):
		# 施工期间地形变了：任务作废。已搬材料留在工地格，仍在全船库存内，
		# 不散地、不凭空生成，后续任务可复用。
		if message_log != null:
			message_log.push("建造作废 %s（%d,%d）：位置已不可用，已搬材料留在工地" % [
				Loc.def_label(def_name, db), origin.x, origin.y], MessageLog.KIND_FAIL)
		print("[Build] 取消 %s (%d,%d)：位置已不可用" % [def_name, origin.x, origin.y])
		_release_builder(job)
		build_queue.remove(int(job["id"]))
		return
	# 品质只对带 restoreNeeds 的设施生效（恢复速率等比例缩放）；
	# 墙 / 门 / 基架 / 观察窗无效果字段，一律 1.0 且不显示档位。
	var has_restore := not (build_def.get_field("restoreNeeds", {}) as Dictionary).is_empty()
	var quality := 1.0
	var qtext := ""
	if has_restore:
		var builder := job["assigned"] as Pawn
		var level := builder.get_raw_ability("Construction") if builder != null else 0.0
		quality = SkillGrowth.quality_of(level, _skill_rules(), randf())
		job["quality"] = quality
		qtext = "　" + _quality_text(quality)
		# 品质落到记忆型想法：建得好 / 建得糙，建造工记住 120 秒（时长取 ThoughtDef.duration）。
		var grade := _quality_grade(quality)
		var thought := ""
		if grade == "Masterwork":
			thought = "BuiltMasterwork"
		elif grade == "Good" or grade == "Superior":
			thought = "BuiltGood"
		elif grade == "Rough":
			thought = "BuiltRough"
		if not thought.is_empty() and builder != null:
			var tdef := db.get_def(thought)
			var dur := float(tdef.get_field("duration", 120.0)) if tdef != null else 120.0
			builder.add_thought(thought, dur)
	# 工地消耗：已搬到 origin 格的材料按有效造价扣掉，实物守恒。
	var cost: Dictionary = job.get("cost", {})
	for key in cost.keys():
		grid.remove_item(origin, str(key), float(cost[str(key)]))
	grid.place_build(origin, def_name, int(job["rotation"]), layer, quality)
	_say(job["assigned"] as Pawn, "done")
	_release_builder(job)
	build_queue.remove(int(job["id"]))
	_on_world_changed()
	if message_log != null:
		message_log.push("完工 %s（%d,%d）%s" % [
			Loc.def_label(def_name, db), origin.x, origin.y, qtext], MessageLog.KIND_GOOD)
	print("[Build] 完工 %s (%d,%d) 品质 %.2f" % [def_name, origin.x, origin.y, quality])


## 玩家取消队列任务：放人、出队。已搬材料留在工地格，仍在全船库存内，
## 不散地退还、不凭空生成，后续任务可复用 → 无刷物品。
func _cancel_job(job_id: int) -> void:
	var job := build_queue.find(job_id)
	if job.is_empty():
		return
	_release_builder(job)
	build_queue.remove(job_id)
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)
	if message_log != null:
		message_log.push("已取消 %s，已搬材料留在工地" % Loc.def_label(str(job["def_name"]), db),
			MessageLog.KIND_INFO)


## 造价文案，用于消息：「（材料×6）」；无造价返回空串。
func _cost_text(cost: Dictionary) -> String:
	if cost.is_empty():
		return ""
	return "　" + StructureCost.text(cost, COST_LABELS)


func _release_builder(job: Dictionary) -> void:
	var builder := job["assigned"] as Pawn
	if builder == null:
		return
	if builder.current_task.begins_with("build:"):
		builder.current_task = ""
		builder.behavior_state = "idle"
	job["assigned"] = null


## 世界数据变了：重绘船体、刷新标签、重建寻路、重算舱室。
func _on_world_changed() -> void:
	if ship_view != null:
		ship_view.queue_redraw()
	if structure_labels != null:
		structure_labels.refresh()
	nav.build(grid.size, grid.walkable_map())
	rooms.recompute()
	temperature.reset_rooms()
	# 破舱舱必须立刻从供氧集合剔除；room_breached 由 recompute 按格标记重建。
	_refresh_oxygen_supply()


## 每趟搬运量：乘员走到仓储后按此额度逐 tick 把材料搬到工地格。
const HAUL_PER_TRIP := 4.0


func _on_build_requested(def_name: String, cell: Vector2i, rotation: int) -> void:
	var build_def := db.get_def(def_name)
	var layer := str(build_def.get_field("layer", "structure")) if build_def != null else "structure"
	if not grid.can_place_build(cell, def_name, rotation, layer):
		return
	var shape := grid.shape_of(def_name, rotation)
	var def := db.get_def(def_name)
	var work := 10.0
	if def != null:
		work = float(def.get_field("workAmount", 10.0))
	# 有效造价按材质换算；入队只验料不扣料，实物由乘员从仓储搬到工地后消耗。
	var cost := StructureCost.of(def, db)
	# 预留：已入队任务的整笔造价视为占用（含已搬到工地的实物，仍在全船库存内），
	# 避免新任务把工地已备好的材料重复计入并搬走。
	var reserved := {}
	for pending in build_queue.jobs:
		var pending_cost: Dictionary = pending.get("cost", {})
		for key in pending_cost.keys():
			reserved[str(key)] = float(reserved.get(str(key), 0.0)) + float(pending_cost[str(key)])
	var missing := StructureCost.missing(grid, cost, COST_LABELS, reserved)
	if not missing.is_empty():
		if message_log != null:
			message_log.push("材料不足，无法建造 %s：%s" % [
				Loc.def_label(def_name, db), "、".join(missing)], MessageLog.KIND_FAIL)
		return
	var source := _find_stock_cell(cost, cell)
	build_queue.enqueue(def_name, cell, rotation, shape.absolute_cells(cell), work, 3, cost, source)
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)
	if message_log != null:
		message_log.push("已入队 %s（%d,%d）　工作量 %.0f　待搬运 %s" % [
			Loc.def_label(def_name, db), cell.x, cell.y, work,
			StructureCost.text(cost, COST_LABELS)], MessageLog.KIND_INFO)


## 仓储格：含所需材料的可走格，优先远离工地；找不到返回 (-1,-1)。
func _find_stock_cell(cost: Dictionary, origin: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := -1.0
	for at in grid.cells.keys():
		var cell_at := at as Vector2i
		if cell_at == origin or not grid.is_walkable(cell_at):
			continue
		var inv: Dictionary = (grid.cells[at] as Dictionary).get("inventory", {})
		var score := 0.0
		for key in cost.keys():
			score += float(inv.get(str(key), 0.0))
		if score > best_score and score > 0.0:
			best_score = score
			best = cell_at
	return best


## 从全船（排除全部在建工地格）找一格有所需材料的库存，供 Logistics.manual_carry 取货。
## 排除所有在建工地，防止 A 任务把 B 任务已备好的材料搬走。
func _find_item_cell(item: String, exclude: Vector2i) -> Vector2i:
	var sites: Dictionary = {exclude: true}
	for pending in build_queue.jobs:
		sites[pending["origin"]] = true
	for at in grid.cells.keys():
		if sites.has(at):
			continue
		var inv: Dictionary = (grid.cells[at] as Dictionary).get("inventory", {})
		if float(inv.get(item, 0.0)) > 0.001:
			return at as Vector2i
	return Vector2i(-1, -1)


## 仓储 → 工地逐趟搬运；已搬量累计到 job.delivered。集齐后转去施工点。
## 材料始终在全船 inventory 内移动，不 add_item 凭空生成、不散地。
func _advance_haul(job: Dictionary, builder: Pawn) -> void:
	var origin: Vector2i = job["origin"]
	var source: Vector2i = job["source"]
	if source.x >= 0 and builder.cell != source:
		if builder.path.is_empty():
			builder.path = nav.get_path(builder.cell, source)
		job["state"] = BuildQueue.STATE_HAULING
		return
	var cost: Dictionary = job["cost"]
	var delivered: Dictionary = job["delivered"]
	for key in cost.keys():
		var need := float(cost[str(key)]) - float(delivered.get(str(key), 0.0))
		if need <= 0.001:
			continue
		var from_cell := _find_item_cell(str(key), origin)
		if from_cell.x < 0:
			return  # 材料暂时不可达（被别的任务占用），保持等待，不凭空补料
		var moved := Logistics.manual_carry(grid, from_cell, origin, str(key), minf(need, HAUL_PER_TRIP))
		delivered[str(key)] = float(delivered.get(str(key), 0.0)) + moved
		break  # 每 tick 只搬一趟
	var ready := true
	for key in cost.keys():
		if float(delivered.get(str(key), 0.0)) + 0.001 < float(cost[str(key)]):
			ready = false
			break
	if not ready:
		return
	job["state"] = BuildQueue.STATE_MOVING
	var spot := build_queue.work_spot(job, builder.cell, grid)
	job["spot"] = spot
	builder.path = nav.get_path(builder.cell, spot)
	builder.behavior_state = "move"


# ---------- 页签与面板 ----------

## 所有从底栏上方弹出的面板统一贴到底栏上沿（RimWorld MainTab 布局）
func _layout_ui() -> void:
	if bottom_bar == null:
		return
	var top := bottom_bar.panel_top()
	# 建筑面板：Architect 自带「左侧分类网格 + 底栏上方卡条」，只注入底栏上沿
	if build_panel != null:
		build_panel.bar_top = top
		build_panel.relayout()
	if work_panel != null:
		# 贴底栏上沿；x 让开左侧信息面板与动作按钮条
		work_panel.position = Vector2(LEFT_DOCK_X, top - work_panel.size.y)
	if crew_panel != null:
		crew_panel.position = Vector2(LEFT_DOCK_X, top - crew_panel.panel_height())
	# 管制面板内部自绘，用锚点让它自己贴底栏上沿
	if restrict_panel != null:
		restrict_panel.bottom_anchor = top
	# 状态栏：底边贴当前页签面板上沿之上；无页签时贴底栏上沿
	if info_panel != null:
		var dock := _dock_bottom()
		info_panel.set_bottom_inset(info_panel.size.y - (dock - info_panel.position.y))
	if status_corner != null:
		status_corner.set_speed_buttons(speed_buttons)


## 状态栏底边基准：页签面板打开时让到它上方 8px
func _dock_bottom() -> float:
	var top := bottom_bar.panel_top() if bottom_bar != null else get_viewport_rect().size.y
	var gap := 8.0
	match active_tab:
		"work":
			if work_panel != null:
				return top - work_panel.size.y - gap
		"crew":
			if crew_panel != null:
				return top - crew_panel.panel_height() - gap
		"build":
			if build_panel != null:
				return top - build_panel.panel_height() - gap
		"restrict":
			if restrict_panel != null:
				return top - restrict_panel.panel_height() - gap
	return top - gap


# ---------- 底部面板弹出 ----------

## 弹出位移与时长统一在 UiMotion（24px / 160ms / cubic ease-out）

var _panel_was_visible: Dictionary = {}


## 每帧只看可见性跳变；面板自身布局不动，只动整体 y
func _poll_panel_slides() -> void:
	for ctl in [work_panel, crew_panel]:
		if ctl == null:
			continue
		var now := (ctl as Control).visible
		if now and not bool(_panel_was_visible.get(ctl, false)):
			UiMotion.slide_up(ctl as Control)
		_panel_was_visible[ctl] = now
	if info_panel != null:
		var now_info := info_panel.visible
		if now_info and not bool(_panel_was_visible.get(info_panel, false)):
			info_panel.slide_in_from_below()
		_panel_was_visible[info_panel] = now_info
	if build_panel != null:
		var now_build := build_panel.visible
		if now_build and not bool(_panel_was_visible.get(build_panel, false)):
			build_panel.slide_in()
		_panel_was_visible[build_panel] = now_build


## 点头像条：把该乘员设为唯一选中，并同步选择器与信息面板
func _on_crew_pawn_clicked(pawn: Pawn) -> void:
	if select_view == null or pawn == null:
		return
	select_view.select_pawn(pawn)
	if crew_strip != null:
		crew_strip.set_selected(select_view.selected_pawns)


## 点人员名册行：设为唯一选中，镜头停在该格中心。
## 显式关掉位置跟随（否则下一帧被 CameraRig._process 贴回飞船），并同步「位置跟随」按钮状态。
func _on_roster_pawn_clicked(pawn: Pawn) -> void:
	if select_view == null or pawn == null:
		return
	select_view.select_pawn(pawn)
	if crew_strip != null:
		crew_strip.set_selected(select_view.selected_pawns)
	if camera == null or ship_view == null:
		return
	camera.set_follow_position(false)
	camera.position = ship_view.to_global((pawn.pos + Vector2(0.5, 0.5)) * FrameGrid.CELL_SIZE)
	var follow_btn := camera_mode_buttons.get("follow_pos") as Button
	if follow_btn != null:
		follow_btn.button_pressed = false


## 底边栏页签：互斥选中。
func _on_tab_pressed(tab: String) -> void:
	_apply_tab("" if active_tab == tab else tab)


func _apply_tab(tab: String) -> void:
	active_tab = tab
	if bottom_bar != null:
		bottom_bar.set_active(tab)
	if build_panel != null:
		if tab == "build":
			build_panel.open()
		else:
			build_panel.close()
	if work_panel != null:
		if tab == "work":
			work_panel.open()
		else:
			work_panel.close()
	if crew_panel != null:
		if tab == "crew":
			crew_panel.set_subjects(crew)
			if select_view != null:
				crew_panel.set_selected(select_view.selected_pawns)
			crew_panel.open()
		else:
			crew_panel.close()
	if restrict_panel != null:
		if bottom_bar != null:
			restrict_panel.bottom_anchor = bottom_bar.panel_top()
		if tab == "restrict":
			restrict_panel.open(crew, db)
		else:
			restrict_panel.close()
	if build_ghost != null and tab != "build":
		build_ghost.stop()
	if select_view != null:
		select_view.enabled = build_ghost == null or not build_ghost.active
	if bottom_bar != null:
		bottom_bar.set_hint(TAB_HINTS.get(tab,
			"左键点选 / Shift 加选　右键下令　滚轮缩放　中键拖平移　P 管线层"))
	# 面板尺寸在 open() 内可能重算，显示后再贴一次底栏上沿
	_layout_ui()


## 面板选中设施 → 进入建造模式；再次点同一项 = 取消。
func _on_build_item_picked(def_name: String) -> void:
	if build_ghost == null:
		return
	build_ghost.select_def(def_name)
	if select_view != null:
		select_view.enabled = def_name.is_empty()
	if hint_label != null:
		if def_name.is_empty():
			hint_label.text = str(TAB_HINTS["build"])
		else:
			var size := grid.structure_size_of(def_name)
			hint_label.text = "放置 %s（%d×%d）　Q/E 旋转　左键入队列　右键取消" % [
				Loc.def_label(def_name, db), size.x, size.y]


func _on_build_cancelled() -> void:
	if build_panel != null:
		build_panel.clear_pick()
	if select_view != null:
		select_view.enabled = true
	if hint_label != null:
		hint_label.text = str(TAB_HINTS["build"])


func _on_selection_changed(pawns: Array, focus: Dictionary) -> void:
	if info_panel != null:
		info_panel.refresh(pawns, focus)
	if crew_strip != null:
		crew_strip.set_selected(pawns)
	if crew_panel != null:
		crew_panel.set_selected(pawns)


# ---------- 需求与状态效果 ----------

## 需求按 Def 的 decayRate × NEED_DECAY_SCALE 衰减（秒语义），衰减后同步 hediff。
## 速率修正：睡觉时其他需求减半；闲置（含散步 / 小憩 / 发呆）时 Rest 减半。
## 氧气特殊：所在房间有管道供氧则不降反缓慢回升；没有就照常衰减（窒息风险）。
func _tick_needs_and_hediffs(pawn: Pawn) -> void:
	var sleeping := pawn.use_active and pawn.behavior_state == "sleep"
	var loitering := not pawn.use_active and pawn.use_def.is_empty() \
		and pawn.behavior_state in ["idle", "wander", "nap", "loiter"]
	var supplied := _room_supplied(pawn.cell)
	for need_name in pawn.needs.keys():
		var state: Dictionary = pawn.needs[need_name]
		var value := float(state.get("value", 0.0))
		if need_name == "Oxygen":
			if supplied:
				state["value"] = minf(1.0, value + OXYGEN_RESUPPLY_RATE * STEP_SECONDS)
				continue
		if need_name == "Comfort":
			state["value"] = _comfort_after(pawn, value)
			continue
		if value <= 0.0:
			continue
		var mult := 0.5 if sleeping else 1.0
		if need_name == "Rest" and loitering:
			mult = 0.5
		var decay := float(state.get("decay_rate", 0.0)) * STEP_SECONDS * NEED_DECAY_SCALE * mult
		state["value"] = clampf(value - decay, 0.0, 1.0)
	var changes := pawn.sync_hediffs(db)
	pawn.tick_thoughts(STEP_SECONDS)
	_refresh_mood(pawn, STEP_SECONDS)
	for entry in changes:
		if str(entry).begins_with("add:"):
			var caused := str(entry).substr(4)
			_say(pawn, str(HEDIFF_SPEECH.get(caused, "")))
	if message_log == null:
		return
	var pawn_label := pawn.label()
	for entry in changes:
		var hediff_name := str(entry).substr(str(entry).find(":") + 1)
		var label := Loc.def_label(hediff_name, db)
		if str(entry).begins_with("add:"):
			message_log.push("%s · %s" % [pawn_label, label], MessageLog.KIND_WARN)
		else:
			message_log.push("%s · %s 已恢复" % [pawn_label, label], MessageLog.KIND_GOOD)


## 体感温度 = 所在格温度 + 服装保暖。落在种族舒适区内回满，偏离按 °C 扣。
## 舱内 20°C 落在 15–26 区间里恒舒适；失压 −40°C 要靠保暖抵，抵不满就持续掉。
func _comfort_after(pawn: Pawn, value: float) -> float:
	var low := 15.0
	var high := 26.0
	if db != null and pawn.kind_def != null:
		var race := db.get_def(str(pawn.kind_def.get_field("race", "")))
		if race != null:
			low = float(race.get_field("comfortMin", low))
			high = float(race.get_field("comfortMax", high))
	var felt := temperature.temperature_at(pawn.cell) + pawn.insulation(db)
	var off := 0.0
	if felt < low:
		off = low - felt
	elif felt > high:
		off = felt - high
	if off <= 0.0:
		return minf(1.0, value + COMFORT_RECOVER_RATE * STEP_SECONDS)
	return maxf(0.0, value - off * COMFORT_DECAY_PER_C * STEP_SECONDS)


## 心情 = 0.5 + 想法总偏移。需求缺口与疼痛都不直接扣分：由条件型想法承担（RimWorld 同构）。
## hediff.moodOffset 不再直接计入——疼痛已由 ThoughtDef.pain_high 四档表达，避免双重扣分。
## 睡眠时心情条锁定：mood / mood_target / mood_state 全部冻结（wiki 睡眠期间心情不跳动），
## active_thoughts 仍刷新供面板显示；醒来后按新目标平滑。
func _refresh_mood(pawn: Pawn, delta: float) -> void:
	var entries := ThoughtSystem.evaluate(pawn, db, _thought_ctx(pawn))
	pawn.active_thoughts = entries
	var sleeping := pawn.use_active and pawn.behavior_state == "sleep"
	pawn.mood_locked = sleeping
	if sleeping:
		return
	var score := 0.5 + ThoughtSystem.stacked_total(entries)
	pawn.mood_target = clampf(score, 0.0, 1.0)
	pawn.mood = move_toward(pawn.mood, pawn.mood_target, MOOD_SMOOTH_RATE * delta)
	pawn.mood_state = _break_level(pawn.mood_target)


func _break_level(value: float) -> String:
	if value < BREAK_EXTREME:
		return "重度崩溃风险"
	if value < BREAK_MAJOR:
		return "中度崩溃风险"
	if value < BREAK_MINOR:
		return "轻度崩溃风险"
	return "稳定"


## 概率式点燃（第 6 阶段）：温度超过建筑自身 ignitionC 越多，每 tick 点燃概率越高。
## 阈值写在 StructureDef / WallDef / FrameDef 属性里（按材质填），概率曲线参数在 ThermalRuleDef，
## 代码不写死任何温度。燃烧格按层扣耐久并贡献火势产热 → 舱温上升 → 逐级点燃更高燃点材质。
## 墙 / 基架（金属）烧毁 → 舱体漏气 → 破舱舱高速失温 + 供氧失效 → 无氧灭火。
## 破舱即蔓延终止条件，不设火势天花板、不点燃乘员、不做跨真空格蔓延。
func _step_fire(delta: float) -> void:
	if grid == null or rooms == null or db == null or temperature == null:
		return
	var rules := temperature.thermal_rules()
	var per_degree := maxf(0.0, float(rules.get("ignitionChancePerDegree", 0.02)))
	var chance_max := maxf(0.0, float(rules.get("ignitionChanceMax", 0.35)))
	var dps := maxf(0.0, float(rules.get("ignitionDamagePerSec", 8.0)))
	var breached_now := false
	var burned_now := false
	for at in grid.cells.keys():
		var cell: Dictionary = grid.cells[at]
		var room_index := rooms.room_index_for(at as Vector2i)
		if room_index < 0:
			continue
		var supplied := oxygen_rooms.has(room_index) and not bool(rooms.room_breached.get(room_index, false))
		var on_fire := bool(cell.get("fire", false))
		# 无氧环境无法燃烧：破舱或失压后火立即熄灭。
		if not supplied:
			if on_fire:
				grid.extinguish(at as Vector2i)
			continue
		if on_fire:
			var layer := str(cell.get("fire_layer", ""))
			if layer.is_empty():
				grid.extinguish(at as Vector2i)
				continue
			var result := grid.heat_damage(at as Vector2i, dps * delta, layer)
			if result.begins_with("structure:"):
				_report_burn(result.substr(10), at as Vector2i, room_index)
				burned_now = true
			elif result == "breach":
				rooms.mark_breached_room(room_index)
				_report_breach(at as Vector2i, room_index)
				breached_now = true
			continue
		# 未着火：逐层比较（设施优先于墙 / 门 / 基架），取该格燃点最低的可燃层做概率判定。
		var temp_c := temperature.room_temperature(room_index)
		for layer_name in ["structure", "wall", "door", "frame"]:
			var name := str(cell.get(layer_name, ""))
			if name.is_empty():
				continue
			var def := db.get_def(name)
			if def == null or not bool(def.get_field("flammable", false)):
				continue
			var over := temp_c - float(def.get_field("ignitionC", 60.0))
			if over <= 0.0:
				continue
			var chance := clampf(over * per_degree, 0.0, chance_max) * delta
			if _rng.randf() < chance:
				grid.set_fire(at as Vector2i, layer_name)
				break
	if burned_now or breached_now:
		_on_world_changed()
	rooms.refresh_fire_count()
	if burned_now or breached_now:
		rooms.refresh_beauty()


## 设施焚毁：消息 + 同舱乘员 OnFire 记忆想法。
func _report_burn(def_name: String, at: Vector2i, room_index: int) -> void:
	if message_log != null:
		message_log.push("燃烧：%s 焚毁（%d,%d）" % [
			Loc.def_label(def_name, db), at.x, at.y], MessageLog.KIND_WARN)
	print("[Fire] %s 焚毁 (%d,%d)" % [def_name, at.x, at.y])
	var tdef := db.get_def("OnFire")
	var dur := float(tdef.get_field("duration", 60.0)) if tdef != null else 60.0
	for subject in crew:
		var pawn := subject as Pawn
		if pawn != null and int(rooms.cell_to_room.get(pawn.cell, -1)) == room_index:
			pawn.add_thought("OnFire", dur)


## 墙 / 基架烧毁导致漏气：显式破舱标记，供氧与温度由重算读取。
func _report_breach(at: Vector2i, room_index: int) -> void:
	if message_log != null:
		message_log.push("舱体破损：%d 号舱漏气，供氧失效、温度高速排出（%d,%d）" % [
			room_index, at.x, at.y], MessageLog.KIND_WARN)
	print("[Breach] 舱 %d 漏气 (%d,%d)" % [room_index, at.x, at.y])


## 想法判定上下文：体感温度（含保暖/不含保暖两份）、种族舒适区、是否睡着、
## 工作轴、所在舱美观、疼痛、同舱其他乘员数。
func _thought_ctx(pawn: Pawn) -> Dictionary:
	var low := 15.0
	var high := 26.0
	if db != null and pawn.kind_def != null:
		var race := db.get_def(str(pawn.kind_def.get_field("race", "")))
		if race != null:
			low = float(race.get_field("comfortMin", low))
			high = float(race.get_field("comfortMax", high))
	var axis := ""
	if pawn.current_task.begins_with("build:"):
		axis = "Construction"
	var raw := temperature.temperature_at(pawn.cell)
	var room_index := int(rooms.cell_to_room.get(pawn.cell, -1))
	var beauty := float(rooms.room_beauty.get(room_index, 0.5)) if room_index >= 0 else 0.5
	return {
		"felt": raw + pawn.insulation(db),
		"felt_raw": raw,
		"comfort_min": low,
		"comfort_max": high,
		"sleeping": pawn.use_active and pawn.behavior_state == "sleep",
		"working_axis": axis,
		"beauty": beauty,
		"pain": pawn.pain_total(),
		"nearby": _crew_in_room(room_index, pawn),
	}


## 同舱的其他乘员数（排除自己）；舱外格返回 0。
func _crew_in_room(room_index: int, self_pawn: Pawn) -> int:
	if room_index < 0:
		return 0
	var count := 0
	for subject in crew:
		var other := subject as Pawn
		if other == null or other == self_pawn:
			continue
		if int(rooms.cell_to_room.get(other.cell, -1)) == room_index:
			count += 1
	return count


## 品质档位 Def 名；由 _quality_text 与完工想法共用，避免两处各自判阈值。
func _quality_grade(quality: float) -> String:
	var picked := "Rough"
	for grade in ["Rough", "Normal", "Good", "Superior", "Masterwork"]:
		var def := db.get_def(grade)
		if def != null and quality >= float(def.get_field("minQuality", 0.0)):
			picked = grade
	return picked


func _available_builders() -> int:
	var total := 0
	for subject in crew:
		var pawn := subject as Pawn
		if pawn != null and pawn.work_priority("WorkConstruct") != WorkSettings.OFF:
			total += 1
	return total


# ---------- 语音 ----------

## 让某个乘员说一句：合成归 Voice，气泡归 SpeechLayer，气泡时长由语音长度决定。
func _say(pawn: Pawn, category: String) -> void:
	if pawn == null or category.is_empty() or not GameSettings.voice_enabled:
		return
	var text := Speech.pick(db, pawn, category)
	if text.is_empty():
		return
	var view := pawn_views.get(pawn) as Node2D
	var anchor := Vector2.ZERO
	if view != null:
		anchor = view.global_position + Vector2(FrameGrid.CELL_SIZE * 0.5, 0.0)
	var opts := pawn.voice_opts()
	opts["speaker"] = "%s#%d" % [pawn.def_name, pawn.get_instance_id()]
	opts["position"] = anchor
	var length := Voice.say(text, opts)
	if speech_layer != null:
		speech_layer.say(view, text, length, _pawn_accent(pawn))


## T：让选中的第一个乘员打招呼。
func _speak_selected() -> void:
	if select_view == null or select_view.selected_pawns.is_empty():
		return
	_say(select_view.selected_pawns[0] as Pawn, "greet")


func _pawn_accent(pawn: Pawn) -> Color:
	return Color(0.45, 0.75, 1.0) if pawn.has_chip else Color(1.0, 0.62, 0.25)


func _on_settings_changed() -> void:
	Voice.set_enabled(GameSettings.voice_enabled)


## 设置面板开关行为日志：关时立刻落盘，开时清空重记
func notify_behavior_log(on: bool) -> void:
	if not on and _log_enabled and not behavior_log.entries.is_empty():
		var path := behavior_log.flush("设置开关关闭时落盘", clock.tick)
		if message_log != null and not path.is_empty():
			message_log.push("行为日志已写入 " + path, MessageLog.KIND_INFO)
	behavior_log = BehaviorLog.new()
	_log_enabled = on


func _on_priority_changed(pawn_index: int, work_type: String, value: int) -> void:
	var subjects := crew
	if pawn_index < 0 or pawn_index >= subjects.size():
		return
	var pawn := subjects[pawn_index] as Pawn
	if pawn == null or message_log == null:
		return
	var level := "关闭" if value == WorkSettings.OFF else "优先级 %d" % value
	message_log.push("%s · %s %s" % [
		pawn.label(), Loc.def_label(work_type, db), level])


# ---------- 右键上下文菜单 ----------

func _on_context_requested(cell: Vector2i, kind: String, def_name: String, screen_pos: Vector2) -> void:
	if float_menu == null or select_view == null or select_view.selected_pawns.is_empty():
		return
	# Shift 在右键弹菜单时判定：按下则工作项入队到当前工作之后，否则立即覆盖。
	var queued := Input.is_key_pressed(KEY_SHIFT)
	var prefix := "（排队）" if queued else ""
	var options: Array[Dictionary] = []
	if kind == "structure":
		var def := db.get_def(def_name)
		var use_for := float(def.get_field("useFor", 0.0)) if def != null else 0.0
		if use_for > 0.0:
			# 能回需求的设施：直接给「使用」，标签写明用多久、回哪几项
			var restore: Dictionary = def.get_field("restoreNeeds", {})
			var names := PackedStringArray()
			for key in restore.keys():
				names.append(Loc.def_label(str(key), db))
			var tail := "" if names.is_empty() else "，回 " + "、".join(names)
			options.append({
				"label": prefix + "使用（%.0f 秒%s）" % [use_for, tail],
				"action": func() -> void: _order_or_queue_use(cell, def_name, queued),
			})
		else:
			options.append({
				"label": prefix + "前往",
				"action": func() -> void: _order_or_queue_interact(cell,
					"structure:" + def_name, queued),
			})
		options.append({
			"label": "拆除（无返还）",
			"action": func() -> void: _demolish_structure(cell),
		})
	else:
		options.append({
			"label": prefix + "前往",
			"action": func() -> void: _order_or_queue_interact(cell, "pawn:" + def_name, queued),
		})
	# 取消优先事项：玩家直接指派的工作可随时取消（含排队项与建造任务）
	options.append({
		"label": "取消当前工作",
		"action": func() -> void: _cancel_selected_work(),
	})
	float_menu.open(screen_pos, options)


## 工作项统一入口：Shift 排队则写入 work_queue，否则立即覆盖当前任务。
func _order_or_queue_use(cell: Vector2i, def_name: String, queued: bool) -> void:
	if not queued:
		select_view.order_use(cell, def_name)
		return
	for subject in select_view.selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		work_queue.enqueue(pawn, "use", WorkQueue.SOURCE_PLAYER, clock.tick, cell, def_name,
			Loc.def_label(def_name, db))
	if message_log != null:
		message_log.push("已排队使用 %s" % Loc.def_label(def_name, db), MessageLog.KIND_INFO)


func _order_or_queue_interact(cell: Vector2i, label: String, queued: bool) -> void:
	if not queued:
		select_view.order_interact(cell, label)
		return
	for subject in select_view.selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		work_queue.enqueue(pawn, "interact", WorkQueue.SOURCE_PLAYER, clock.tick, cell, label,
			"前往 " + label)
	if message_log != null:
		message_log.push("已排队前往 %s" % label, MessageLog.KIND_INFO)


## 「命令」按钮：全员未待命 → 下令；全员已待命 → 解除；混合 → 只给未待命的人下令。
## 有芯片的人跳过判定；无芯片的人在命令时判一次，接到任务时再判一次。
func _on_command_pressed() -> void:
	if select_view == null or select_view.selected_pawns.is_empty():
		return
	var targets: Array[Pawn] = []
	var all_hold := true
	for subject in select_view.selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		targets.append(pawn)
		if not pawn.command_hold:
			all_hold = false
	if targets.is_empty():
		return
	var hold := not all_hold
	var accepted := 0
	var refused := 0
	for pawn in targets:
		if not hold:
			_apply_command_hold(pawn, false)
		elif _request_command(pawn):
			_apply_command_hold(pawn, true)
			accepted += 1
		else:
			refused += 1
	if message_log != null:
		if hold:
			message_log.push("命令 %d 人待命%s" % [accepted,
				"" if refused == 0 else "，%d 人拒绝" % refused],
				MessageLog.KIND_INFO if refused == 0 else MessageLog.KIND_WARN)
		else:
			message_log.push("解除 %d 人的待命" % targets.size(), MessageLog.KIND_INFO)
	if info_panel != null:
		info_panel.refresh(select_view.selected_pawns, select_view.focus)


## 服从判定：芯片直令无条件服从；无芯片按信任 / 心情 / 合理性算服从分，reject 即拒绝。
## 拒绝理由由 Permission 给出中文，直接进消息条，玩家能看出为什么。
func _request_command(pawn: Pawn) -> bool:
	if pawn == null:
		return false
	if pawn.grants_command:
		return true
	var verdict := Permission.evaluate(pawn, db, "command", 0.5)
	if str(verdict.get("verdict", "reject")) == "reject":
		if message_log != null:
			message_log.push("%s 拒绝命令：%s" % [pawn.label(), str(verdict.get("reason", ""))],
				MessageLog.KIND_WARN)
		return false
	return true


## 进入待命：收掉自动行为、建造指派与路径，锁朝向正面；解除时把这些开关放回去。
func _apply_command_hold(pawn: Pawn, on: bool) -> void:
	if pawn == null:
		return
	pawn.command_hold = on
	pawn.command_task = ""
	var view := pawn_views.get(pawn) as PawnViewLayers
	if view != null:
		view.lock_facing = on
		view.show_hold = on
		if on:
			view.facing = Vector2.DOWN
	if not on:
		return
	NeedSeeker.release(pawn)
	IdleBehavior.stop(pawn)
	pawn.path.clear()
	pawn.current_task = ""
	pawn.scheduled_sleep = false
	pawn.idle_kind = ""
	pawn.speed_scale = 1.0
	pawn.behavior_state = "idle"
	if build_queue == null:
		return
	var job := build_queue.job_of(pawn)
	if job.is_empty():
		return
	job["assigned"] = null
	job["forced"] = false
	job["state"] = BuildQueue.STATE_WAITING
	if build_queue_panel != null:
		build_queue_panel.refresh(build_queue.jobs, db, build_queue.paused)


## 取消选中乘员的当前工作：清 Pawn 状态 + 释放建造任务 + 取消排队项。
func _cancel_selected_work() -> void:
	if select_view == null or select_view.selected_pawns.is_empty():
		return
	for subject in select_view.selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		if build_queue != null:
			var job := build_queue.job_of(pawn)
			if not job.is_empty():
				job["assigned"] = null
				job["forced"] = false
				job["state"] = BuildQueue.STATE_WAITING
		if work_queue != null:
			work_queue.cancel_all(pawn)
			var rid := int(_queued_running.get(pawn, 0))
			if rid > 0:
				work_queue.cancel(rid)
				_queued_running.erase(pawn)
	select_view.order_cancel()
	if message_log != null:
		message_log.push("已取消 %d 名乘员的当前工作" % select_view.selected_pawns.size(),
			MessageLog.KIND_INFO)


const COST_LABELS: Dictionary = {
	"materials": "材料", "steel": "钢材", "components": "零件", "fuel": "燃料",
}


## 常驻命令卡：取消 / 拆除
func _on_build_command(command: String) -> void:
	match command:
		"cancel":
			if build_ghost != null:
				build_ghost.stop()
			if build_panel != null:
				build_panel.clear_pick()
			if select_view != null:
				select_view.enabled = true
			if hint_label != null:
				hint_label.text = str(TAB_HINTS["build"])
		"deconstruct":
			if build_panel != null:
				build_panel.clear_pick()
			if select_view != null:
				select_view.enabled = false
			if build_ghost != null:
				build_ghost.select_demolish()
			if hint_label != null:
				hint_label.text = "拆除模式：左键点建筑即拆（返还 50%），右键或 Esc 退出"


## 拆除统一入口：拆该格最上面一层（设施 / 门 / 墙 / 基架），按造价返还，作废同格待建任务。
## 两个调用方语义一致；layer 为按层拆除保留位，当前 -1 由 remove_build_at 取最上层。
func _demolish_at(cell: Vector2i, layer: int = -1) -> void:
	if grid == null:
		return
	var origin := cell
	if not grid.structure_name_at(cell).is_empty():
		origin = grid.structure_origin(cell)
	var removed := grid.remove_build_at(cell)
	if removed.is_empty():
		return
	# 完工时材料已从工地消耗；拆除不再散地返还，避免凭空生成（刷物品）。
	for job in build_queue.jobs.duplicate():
		if job["origin"] == origin:
			build_queue.remove(int(job["id"]))
	_on_world_changed()
	if message_log != null:
		message_log.push("拆除 %s（无返还）" % Loc.def_label(removed, db), MessageLog.KIND_INFO)
	print("[Build] 拆除 %s (%d,%d)" % [removed, origin.x, origin.y])


## 建筑栏「拆除」命令入口（build_ghost.demolish_requested）。
func _on_demolish_requested(cell: Vector2i) -> void:
	_demolish_at(cell)


## 右键菜单「拆除」入口；语义与命令入口一致，不再单独实现。
func _demolish_structure(cell: Vector2i) -> void:
	_demolish_at(cell)


func _return_to_title() -> void:
	get_tree().call_deferred("change_scene_to_file", TITLE_SCENE)
