## Ring Cosmo · Pawn AI 状态机（M1）
## 需求衰减 → 任务评估 → 寻路 → 执行 → 打断。
## 红线：纯数据 RefCounted；plan() 只读产 Intent，apply() 才写世界状态。
## 寻路走 NavGrid（RefCounted + AStar2D，写法参考 colony-sim-tutorial）。
## 〔关联导览〕读取 → pawn.needs、NavGrid(AStar2D)、DefDatabase
## 产出 → plan() 只读产 Intent；apply() 才写世界状态（红线：纯数据 RefCounted）
## 调用方 → 仅 scenes/main.gd 自检驱动；主循环走 game_screen._step_pawns + NeedSeeker.assign
## 扩展点 → 接主循环须统一两套 30 Hz 步进；任务表见 NeedSeeker.assign
extends RefCounted
class_name PawnAI

const TASK_WORK_SECONDS: float = 2.0
## 与 game_screen.NEED_DECAY_SCALE 同值：Hunger 12 游戏小时、Rest 16 游戏小时衰减至 0
const DECAY_SCALE: float = 0.002

var pawn: Pawn = null
var db: DefDatabase = null
var grid_size: Vector2i = Vector2i(8, 8)
var cells: Dictionary = {}          # Vector2i -> "floor" / "bed" / "nutrient" / "work" / "wall"
var task_sites: Dictionary = {}     # task -> Vector2i
var nav: NavGrid = null
var last_interrupt_reason: String = ""


func _init(target_pawn: Pawn, database: DefDatabase) -> void:
	pawn = target_pawn
	db = database


func configure(size: Vector2i, cell_map: Dictionary, sites: Dictionary) -> void:
	grid_size = size
	cells = cell_map
	task_sites = sites
	nav = NavGrid.new()
	nav.build(size, cells)


## 玩家输入：芯片直令直达；非芯片走建议判定，拒绝时不挂任务且理由可见。
func issue_command(task: String, reasonableness: float = 0.6) -> Dictionary:
	var result := Permission.evaluate(pawn, db, task, reasonableness)
	pawn.last_verdict = str(result["verdict"])
	pawn.last_decision_reason = str(result["reason"])
	if pawn.last_verdict == "reject":
		pawn.commanded_task = ""
		pawn.command_discount = 0.0
	else:
		pawn.commanded_task = task
		pawn.command_discount = 0.5 if pawn.last_verdict == "discount" else 1.0
		if pawn.last_verdict == "accept" and not pawn.grants_command:
			pawn.trust = clampf(pawn.trust + 0.02, 0.0, 1.0)
	return result


func clear_command() -> void:
	pawn.commanded_task = ""
	pawn.command_discount = 1.0


## 阶段①：只读推理，产出 Intent。不修改 Pawn / 世界。
func plan(_delta: float) -> Intent:
	var task := ""
	var priority := 0.0
	var reason := ""

	if not pawn.commanded_task.is_empty():
		task = pawn.commanded_task
		priority = 2.0
		reason = pawn.last_decision_reason
	else:
		var need_name := _most_urgent_need()
		if need_name.is_empty():
			task = "work"
			priority = 0.1
			reason = "无紧迫需求，执行日常工作"
		else:
			task = _task_for_need(need_name)
			var state: Dictionary = pawn.needs[need_name]
			priority = clampf(1.0 - float(state["value"]) / maxf(0.01, float(state["critical_threshold"])), 0.0, 1.0)
			reason = "需求 %s 降至 %.2f（临界 %.2f）" % [
				need_name, float(state["value"]), float(state["critical_threshold"])
			]

	if pawn.current_task != "" and pawn.current_task != task:
		last_interrupt_reason = "从 %s 打断切换到 %s" % [pawn.current_task, task]

	var target: Vector2i = task_sites.get(task, Vector2i.ZERO)
	var path := find_path(pawn.cell, target)
	if path.is_empty() and pawn.cell != target:
		reason += "；目标格不可达，转入待机"
		var idle := Intent.create(pawn.def_name, "idle", pawn.cell, [], priority, reason)
		idle.is_command = not pawn.commanded_task.is_empty()
		return idle
	var intent := Intent.create(pawn.def_name, task, target, path, priority, reason)
	intent.is_command = not pawn.commanded_task.is_empty()
	intent.discount = pawn.command_discount
	return intent


## 阶段②：串行应用 Intent，写 Pawn 数据。无 Node 访问。
func apply(intent: Intent, delta: float) -> void:
	_decay_needs(delta)
	pawn.current_task = intent.kind
	pawn.last_decision_reason = intent.reason
	pawn.path = intent.path.duplicate()
	pawn.command_discount = intent.discount

	if intent.kind == "idle":
		pawn.behavior_state = "idle"
		return

	if not pawn.path.is_empty():
		# M1 旧闭环：整格推进（不插值），保持 pos 与 cell 同步，视图仍按 pos 画
		pawn.cell = pawn.path[0]
		pawn.pos = Vector2(pawn.cell)
		pawn.path.remove_at(0)
		pawn.behavior_state = "move"
		return

	pawn.behavior_state = "work"
	var efficiency := pawn.health.efficiency() if pawn.health != null else 1.0
	pawn.task_progress += delta * efficiency * maxf(0.0, intent.discount)
	if pawn.task_progress < TASK_WORK_SECONDS:
		return

	pawn.task_progress = 0.0
	var need_name := _need_for_task(intent.kind)
	if pawn.needs.has(need_name):
		pawn.needs[need_name]["value"] = 1.0
	if intent.is_command:
		pawn.commanded_task = ""
		pawn.command_discount = 1.0
	pawn.current_task = ""
	pawn.behavior_state = "idle"
	pawn.last_decision_reason += "（完成）"


func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if nav == null:
		return []
	return nav.get_path(from, to)


func _most_urgent_need() -> String:
	var worst := ""
	var worst_ratio := 2.0
	for need_name in pawn.needs.keys():
		var state: Dictionary = pawn.needs[need_name]
		var ratio := float(state["value"]) / maxf(0.01, float(state["critical_threshold"]))
		if ratio < worst_ratio:
			worst_ratio = ratio
			worst = str(need_name)
	return worst


func _decay_needs(delta: float) -> void:
	for need_name in pawn.needs.keys():
		var state: Dictionary = pawn.needs[need_name]
		state["value"] = clampf(float(state["value"])
			- float(state["decay_rate"]) * delta * DECAY_SCALE, 0.0, 1.0)


func _task_for_need(need_name: String) -> String:
	match need_name:
		"Hunger":
			return "eat"
		"Rest":
			return "sleep"
		"Oxygen":
			return "breathe"
		_:
			return "work"


func _need_for_task(task: String) -> String:
	match task:
		"eat":
			return "Hunger"
		"sleep":
			return "Rest"
		"breathe":
			return "Oxygen"
		_:
			return ""
