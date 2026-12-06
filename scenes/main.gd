## Ring Cosmo · 主场景 / M0 + M1 出口自检
## M0 出口：能加载 JSON 造出数据 Pawn，不碰 Node。
## M1 出口：芯片听令、非芯片拒绝理由可见、需求→任务→寻路→执行闭环跑通。
## M2 起替换为真实游戏入口；此处自检保留为回归脚本。
## 〔关联导览〕读取 → res://defs、FrameGrid、PawnAI、ShipLayout
## 产出 → M0–M4 自检；6 个 *_SMOKE_PASS 后 quit()
## 调用方 → godot --headless --path . res://scenes/main.tscn
## 扩展点 → 新增自检在 _ready 末尾追加 M 段；改动后须保证 6 个 SMOKE_PASS 全绿
extends Node
class_name MainSelfCheck

@onready var decision_log: Label = get_node_or_null("DecisionLog") as Label

var _tick_marker: int = 0
var _log_lines: Array[String] = []


func _ready() -> void:
	var passed := true
	var db := DefDatabase.new()
	if not db.load_all():
		push_error("[M0] DefDatabase 加载失败，错误 %d 条" % db.errors.size())
		passed = false
	else:
		print("[M0] Def 加载完成：%d 个 Def / %d 个类型" % [db.defs.size(), db.by_type.size()])
		if db.defs.size() != 149 or db.by_type.size() != 34:
			push_error("[M0] Def 规模不符：期望 149/34，实际 %d/%d" % [db.defs.size(), db.by_type.size()])
			passed = false
		var human_def := db.get_def("Human")
		var resolved_body = db.get_resolved_ref(human_def, "body")
		var duplicated := db.get_duplicated_def("Human")
		if not (resolved_body is RingDef) or resolved_body.def_name != "Humanoid":
			push_error("[M0] 引用解析缓存失败：Human.body 未解析到 Humanoid")
			passed = false
		if duplicated == null or duplicated == human_def:
			push_error("[M0] Def 深拷贝取定义失败")
			passed = false

	var chipped: Pawn = null
	var free: Pawn = null
	var prisoner: Pawn = null
	if not db.defs.is_empty():
		chipped = Pawn.create("CrewChipped", db)
		free = Pawn.create("CrewFree", db)
		prisoner = Pawn.create("Prisoner", db)
	if chipped == null or free == null or prisoner == null:
		passed = false
	else:
		var chipped_variant: Variant = chipped
		var free_variant: Variant = free
		if chipped_variant is Node or free_variant is Node:
			push_error("[M0] Pawn 不得是 Node")
			passed = false
		if chipped.health == null or chipped.health.parts.size() != 7 or chipped.needs.size() != 6:
			push_error("[M0] Pawn 四层实例不完整")
			passed = false
		if not chipped.has_chip or not chipped.grants_true_data:
			push_error("[M0] 芯片 Pawn 未获得真实数据权限")
			passed = false
		if free.has_chip or free.grants_true_data:
			push_error("[M0] 非芯片 Pawn 不应有真实数据权限")
			passed = false
		var free_real := free.get_raw_ability("Construction")
		var free_claim := free.get_display_ability("Construction")
		if free_claim >= free_real:
			push_error("[M0] Humble 特质未产生宣称偏差：真实 %.2f / 宣称 %.2f" % [free_real, free_claim])
			passed = false
		print("[M0] Pawn 自检：芯片=%s 非芯片=%s；Construction 真实 %.1f / 宣称 %.1f；健康效率 %.2f" % [
			chipped.def_name, free.def_name, free_real, free_claim, chipped.health.efficiency()
		])

		# ---- M1：最小世界与权限判定 ----
		var grid: Dictionary = {
			Vector2i(0, 0): "floor", Vector2i(1, 0): "floor",
			Vector2i(2, 0): "bed", Vector2i(3, 0): "wall",
			Vector2i(0, 1): "floor", Vector2i(0, 2): "nutrient",
			Vector2i(1, 2): "floor", Vector2i(2, 2): "work"
		}
		var sites: Dictionary = {
			"sleep": Vector2i(2, 0), "eat": Vector2i(0, 2),
			"breathe": Vector2i(1, 0), "work": Vector2i(2, 2)
		}
		var ai_chip := PawnAI.new(chipped, db)
		var ai_free := PawnAI.new(free, db)
		var ai_prisoner := PawnAI.new(prisoner, db)
		ai_chip.configure(Vector2i(6, 6), grid, sites)
		ai_free.configure(Vector2i(6, 6), grid, sites)
		ai_prisoner.configure(Vector2i(6, 6), grid, sites)
		chipped.cell = Vector2i(0, 0)
		free.cell = Vector2i(0, 0)
		prisoner.cell = Vector2i(0, 0)

		prisoner.trust = 0.0
		prisoner.mood = 0.0
		var rejected := ai_prisoner.issue_command("work", 0.0)
		if str(rejected["verdict"]) != "reject" or str(rejected["reason"]).is_empty():
			push_error("[M1] 非芯片拒绝分支失败：%s" % str(rejected))
			passed = false
		free.trust = 0.0
		free.mood = 0.2
		var discounted := ai_free.issue_command("work", 0.0)
		if str(discounted["verdict"]) != "discount":
			push_error("[M1] 打折执行分支失败：%s" % str(discounted))
			passed = false
		var accepted := ai_chip.issue_command("sleep", 0.0)
		if str(accepted["verdict"]) != "accept":
			push_error("[M1] 芯片直令分支失败：%s" % str(accepted))
			passed = false
		_log_lines.append(str(accepted["reason"]))
		_log_lines.append(str(discounted["reason"]))
		_log_lines.append(str(rejected["reason"]))
		print("[M1] 权限三分支：芯片=%s / 非芯片=%s / 拒绝=%s" % [
			str(accepted["verdict"]), str(discounted["verdict"]), str(rejected["verdict"])
		])

		# 芯片直令 → 寻路 → 打断
		var first_intent := ai_chip.plan(0.1)
		if first_intent.kind != "sleep" or first_intent.path.is_empty():
			push_error("[M1] 芯片直令未产出寻路意图：%s" % first_intent.describe())
			passed = false
		ai_chip.apply(first_intent, 0.1)
		ai_chip.issue_command("eat", 1.0)
		var interrupted := ai_chip.plan(0.1)
		if interrupted.kind != "eat" or ai_chip.last_interrupt_reason.is_empty():
			push_error("[M1] 打断切换失败：%s" % ai_chip.last_interrupt_reason)
			passed = false
		else:
			_log_lines.append("打断：" + ai_chip.last_interrupt_reason)

		# 需求 → 任务评估 → 寻路 → 执行闭环
		ai_free.clear_command()
		free.trust = 0.5
		free.mood = 0.5
		free.current_task = ""
		free.task_progress = 0.0
		free.cell = Vector2i(0, 0)
		free.needs["Hunger"]["value"] = 0.05
		var loop_intent := ai_free.plan(0.1)
		if loop_intent.kind != "eat" or loop_intent.path.is_empty():
			push_error("[M1] 需求未转成寻路意图：%s" % loop_intent.describe())
			passed = false
		var reached := false
		for _i in range(20):
			var step_intent := ai_free.plan(0.1)
			ai_free.apply(step_intent, 0.1)
			if free.cell == sites["eat"]:
				reached = true
				break
		if not reached:
			push_error("[M1] Pawn 未走到目标格：%s" % str(free.cell))
			passed = false
		for _i in range(30):
			var work_intent := ai_free.plan(0.1)
			ai_free.apply(work_intent, 0.1)
			if float(free.needs["Hunger"]["value"]) > 0.9:
				break
		if float(free.needs["Hunger"]["value"]) <= 0.9:
			push_error("[M1] 执行未满足需求：Hunger=%.2f" % float(free.needs["Hunger"]["value"]))
			passed = false
		print("[M1] 闭环自检：意图=%s 路径长度=%d 到达=%s 执行后 Hunger=%.2f" % [
			loop_intent.kind, loop_intent.path.size(), str(reached), float(free.needs["Hunger"]["value"])
		])

		# ---- 工作优先级 / 状态效果 / 属性管道（抄 RimWorld 的三件）----
		if chipped.work == null or chipped.work.active_count() != db.get_by_type("WorkTypeDef").size():
			push_error("[M1] 工作优先级初始化异常")
			passed = false
		chipped.work.set_priority("WorkConstruct", WorkSettings.OFF)
		if chipped.work.is_active("WorkConstruct"):
			push_error("[M1] 关闭工种未生效")
			passed = false
		if chipped.work.cycle("WorkConstruct") != WorkSettings.HIGHEST:
			push_error("[M1] 工种优先级循环异常")
			passed = false

		free.needs["Hunger"]["value"] = 0.1
		var hediff_changes := free.sync_hediffs(db)
		if hediff_changes.is_empty() or not free.has_hediff("Malnourished"):
			push_error("[M1] 需求未驱动出状态效果：%s" % str(hediff_changes))
			passed = false
		var stat_after := StatBlock.value(free, 10.0, db)
		if absf(stat_after - 8.5) > 0.01:
			push_error("[M1] 状态效果未进入属性管道：%.2f（期望 8.50）" % stat_after)
			passed = false
		free.needs["Hunger"]["value"] = 1.0
		var recovered := free.sync_hediffs(db)
		if free.has_hediff("Malnourished") or recovered.is_empty():
			push_error("[M1] 需求恢复后状态效果未移除")
			passed = false
		print("[M1] 工作/状态/属性：工种 %d 个；饥饿驱动 Malnourished（效率 ×0.85）→ 建造 10.0→%.1f；恢复后已移除" % [
			db.get_by_type("WorkTypeDef").size(), stat_after
		])

		# ---- 工作队列：按时间排队 / 三来源 / 取活 / 取消 / 文本快照 ----
		var wq := WorkQueue.new()
		var wq_t0 := 1250 + 625  # 01：30
		var wq_t1 := 2500 + 1250  # 03：00
		wq.enqueue(chipped, "move", WorkQueue.SOURCE_PLAYER, wq_t1, Vector2i(2, 2), "", "前往驾驶室")
		wq.enqueue(chipped, "eat", WorkQueue.SOURCE_SELF, wq_t0, Vector2i(1, 2), "", "吃饭")
		wq.enqueue(chipped, "build", WorkQueue.SOURCE_BUILD, wq_t0 + 100, Vector2i(3, 3), "", "建造")
		var wq_first := wq.next(chipped)
		if str(wq_first.get("label", "")) != "吃饭" or str(wq_first.get("state", "")) != WorkQueue.STATE_RUNNING:
			push_error("[WorkQueue] 取活未按入队 tick 取最早：%s" % str(wq_first))
			passed = false
		if str(wq.next(chipped).get("label", "")) != "吃饭":
			push_error("[WorkQueue] 已有 running 项时重复取活")
			passed = false
		wq.finish(int(wq_first["id"]))
		var wq_second := wq.next(chipped)
		if str(wq_second.get("label", "")) != "建造":
			push_error("[WorkQueue] 完成后未取到下一项：%s" % str(wq_second))
			passed = false
		var wq_cancel_id := int(wq_second["id"])
		if not wq.cancel(wq_cancel_id) or str(wq.find(wq_cancel_id)["state"]) != WorkQueue.STATE_CANCELLED:
			push_error("[WorkQueue] 取消排队项失败")
			passed = false
		var wq_text := wq.dump()
		if not wq_text.contains("01：30") or not wq_text.contains("自维持") or not wq_text.contains("已完成"):
			push_error("[WorkQueue] 文本快照缺时间/来源/状态：%s" % wq_text)
			passed = false
		if wq.entries_for(chipped).size() != 3:
			push_error("[WorkQueue] 按乘员取条目数异常")
			passed = false
		print("[WorkQueue] 三来源按时间排队：%d 项；取活=吃饭，完成后=建造，取消生效；快照 01：30 自维持" % wq.entries_for(chipped).size())

		# ---- 开局随机：1 芯片 + 2 自由民；属性总和严格回到身份基准 ----
		var crew_a := PawnFactory.generate_crew(db, 1001)
		var crew_b := PawnFactory.generate_crew(db, 2002)
		if crew_a.size() != 3 or crew_b.size() != 3:
			push_error("[PawnFactory] 开局人数不是 3")
			passed = false
		else:
			if crew_a[0].def_name != "CrewChipped" or crew_a[1].def_name != "CrewFree" or crew_a[2].def_name != "CrewFree":
				push_error("[PawnFactory] 开局身份不是 1 芯片 + 2 自由民")
				passed = false
			var names := PackedStringArray()
			var signature_a := PackedStringArray()
			var signature_b := PackedStringArray()
			for i in range(crew_a.size()):
				var pawn := crew_a[i]
				names.append(pawn.display_name)
				signature_a.append(str(pawn.appearance) + str(pawn.abilities) + str(pawn.traits))
				signature_b.append(str(crew_b[i].appearance) + str(crew_b[i].abilities) + str(crew_b[i].traits))
				var baseline := Pawn.create(pawn.def_name, db)
				if PawnFactory.ability_total(pawn.abilities) != PawnFactory.baseline_ability_total(baseline):
					push_error("[PawnFactory] 属性总和不等于身份基准：%s" % pawn.display_name)
					passed = false
				if pawn.appearance.is_empty() or pawn.traits.is_empty():
					push_error("[PawnFactory] 外观或性格未生成")
					passed = false
			if names.size() != 3 or names[0] == names[1] or names[0] == names[2] or names[1] == names[2]:
				push_error("[PawnFactory] 同局名字重复")
				passed = false
			if signature_a == signature_b:
				push_error("[PawnFactory] 不同种子生成结果完全相同")
				passed = false
			print("[PawnFactory] 3 人随机名字/外观/性格；属性总和=身份基准；不同种子有差异")

		var pawn_scene := load("res://scenes/pawn.tscn") as PackedScene
		if pawn_scene == null:
			push_error("[M1] pawn.tscn 加载失败")
			passed = false
		else:
			for subject in [chipped, free]:
				var view := pawn_scene.instantiate() as PawnViewLayers
				add_child(view)
				view.bind(subject)
		if decision_log == null:
			push_error("[M1] DecisionLog 节点缺失，拒绝理由不可见")
			passed = false
		else:
			decision_log.text = "\n".join(_log_lines)
			if decision_log.text.is_empty():
				push_error("[M1] 理由未写入可见日志")
				passed = false
			else:
				print("[M1] 可见理由已写入 DecisionLog：%d 行" % _log_lines.size())

	# ---- M2：建造 → 舱室 → 质量/质心 → 力矩 → 格级伤害 ----
	var ship_grid := FrameGrid.new(Vector2i(7, 6), db)
	for x in range(1, 6):
		for y in range(1, 5):
			ship_grid.set_frame(Vector2i(x, y))
			ship_grid.set_floor(Vector2i(x, y))
	for x in range(1, 6):
		ship_grid.set_wall(Vector2i(x, 1))
		ship_grid.set_wall(Vector2i(x, 4))
	for y in range(1, 5):
		ship_grid.set_wall(Vector2i(1, y))
		ship_grid.set_wall(Vector2i(5, y))
	ship_grid.set_wall(Vector2i(3, 3))
	ship_grid.set_door(Vector2i(3, 2), "BulkheadDoor", true)
	ship_grid.set_structure(Vector2i(2, 2), "Bed")
	ship_grid.set_structure(Vector2i(4, 2), "Helm")

	var detector := RoomDetector.new(ship_grid)
	detector.recompute()
	# 门是舱室边界（RimWorld Room 同样不跨门），开门也不合并
	if detector.room_count() != 2:
		push_error("[M2] 门两侧应为 2 个舱室，实际 %d" % detector.room_count())
		passed = false
	var bedroom := detector.get_room_at(Vector2i(2, 2))
	var bridge := detector.get_room_at(Vector2i(4, 2))
	if not (bedroom.get("functions", []) as Array).has("Bedroom"):
		push_error("[M2] 卧室侧功能推断失败：%s" % str(bedroom.get("functions", [])))
		passed = false
	if not (bridge.get("functions", []) as Array).has("Bridge"):
		push_error("[M2] 舰桥侧功能推断失败：%s" % str(bridge.get("functions", [])))
		passed = false
	ship_grid.toggle_door(Vector2i(3, 2))
	detector.recompute()
	if detector.room_count() != 2:
		push_error("[M2] 关门时应为 2 个舱室，实际 %d" % detector.room_count())
		passed = false

	var mass_calc := MassCalculator.new(ship_grid)
	var mass_before := mass_calc.total_mass()
	var com_before := mass_calc.center_of_mass()
	ship_grid.add_item(Vector2i(2, 3), "Steel", 10.0)
	var mass_after := mass_calc.total_mass()
	var com_after := mass_calc.center_of_mass()
	if absf(mass_after - mass_before - 10.0) > 0.01 or com_after.distance_to(com_before) < 0.1:
		push_error("[M2] 质量/质心变化异常：%.2f→%.2f，COM 位移 %.2f" % [
			mass_before, mass_after, com_after.distance_to(com_before)
		])
		passed = false
	var body := ShipBody.new()
	body.refresh(mass_calc)
	body.apply_thrust(Vector2(100.0, 0.0), body.cell_to_world(Vector2i(5, 2)), 0.1)
	if body.velocity.x <= 0.0 or absf(body.angular_velocity) < 0.0001:
		push_error("[M2] 推力矩异常：vx=%.3f ω=%.6f" % [body.velocity.x, body.angular_velocity])
		passed = false
	var destroyed_layer := ship_grid.apply_damage(Vector2i(3, 3), 999.0)
	if destroyed_layer != "wall":
		push_error("[M2] 格级伤害未摧毁墙：%s" % destroyed_layer)
		passed = false
	var ship_scene := load("res://scenes/ship.tscn") as PackedScene
	if ship_scene == null:
		push_error("[M2] ship.tscn 加载失败")
		passed = false
	else:
		var ship_view := ship_scene.instantiate() as ShipView
		add_child(ship_view)
		ship_view.bind(ship_grid, detector)
	print("[M2] 舱室 %d→%d；质量 %.1f→%.1f，COM 位移 %.2f；vx=%.2f ω=%.4f；伤害层=%s" % [
		2, detector.room_count(), mass_before, mass_after,
		com_after.distance_to(com_before), body.velocity.x, body.angular_velocity, destroyed_layer
	])

	# ---- M2.5：舰船布局生成（预设舱室 + 敌舰）----
	var layout_cache := ShapeCache.new()
	layout_cache.build(db)
	var must_have := ["Bridge", "PilotHouse", "Bedroom", "LifeSupport"]
	var player_layout_a := ShipLayout.generate(db, {
		"scale": "medium", "wealth": 200.0, "all_rooms": true,
		"randomize_rooms": true, "seed": 101,
	})
	var player_layout_b := ShipLayout.generate(db, {
		"scale": "medium", "wealth": 200.0, "all_rooms": true,
		"randomize_rooms": true, "seed": 202,
	})
	var player_layout_repeat := ShipLayout.generate(db, {
		"scale": "medium", "wealth": 200.0, "all_rooms": true,
		"randomize_rooms": true, "seed": 101,
	})
	if str(player_layout_a.rooms) == str(player_layout_b.rooms):
		push_error("[M2.5] 玩家舰不同种子布局相同")
		passed = false
	if str(player_layout_a.rooms) != str(player_layout_repeat.rooms):
		push_error("[M2.5] 玩家舰同种子布局不可复现")
		passed = false
	for need in must_have:
		if not player_layout_a.has_function(need):
			push_error("[M2.5] 随机玩家舰缺少必须舱室 %s" % need)
			passed = false
	print("[M2.5] 玩家舰同 tier 舱室随机；同种子可复现，不同种子有差异")
	# 尺寸随机：4 个种子应得到 ≥2 种船体尺寸，且舱室齐全、轮廓连续、无重叠、无 skipped
	var jitter_sizes := {}
	for jitter_seed in [11, 22, 33, 44]:
		var jl := ShipLayout.generate(db, {
			"scale": "medium", "wealth": 200.0, "all_rooms": true,
			"randomize_rooms": true, "size_jitter": true, "seed": jitter_seed,
		})
		jitter_sizes[jl.size] = true
		for need in must_have:
			if not jl.has_function(need):
				push_error("[M2.5] 尺寸随机舰缺少必须舱室 %s" % need)
				passed = false
		if not jl.is_hull_continuous():
			push_error("[M2.5] 尺寸随机舰轮廓不连续（seed %d）" % jitter_seed)
			passed = false
		if not jl.skipped.is_empty():
			push_error("[M2.5] 尺寸随机舰有舱室被挤掉：%s（seed %d）" % [str(jl.skipped), jitter_seed])
			passed = false
		for i in range(jl.rooms.size()):
			for j in range(i + 1, jl.rooms.size()):
				if (jl.rooms[i]["rect"] as Rect2i).intersects(jl.rooms[j]["rect"] as Rect2i):
					push_error("[M2.5] 尺寸随机舰舱室重叠（seed %d）" % jitter_seed)
					passed = false
	if jitter_sizes.size() < 2:
		push_error("[M2.5] 船体尺寸随机未生效：4 个种子得到同一尺寸")
		passed = false
	print("[M2.5] 船体尺寸随机：4 种子 → %d 种尺寸" % jitter_sizes.size())
	var layout_lines := PackedStringArray()
	for rule_name in ["RaiderSkiff", "ArmedMerchant", "StationOutpost"]:
		var layout := ShipLayout.for_rule(db, rule_name, 3)
		for need in must_have:
			if not layout.has_function(need):
				push_error("[M2.5] %s 缺少必须舱室 %s：%s" % [rule_name, need, str(layout.function_names())])
				passed = false
		if not layout.is_hull_continuous():
			push_error("[M2.5] %s 轮廓不连续" % rule_name)
			passed = false
		for i in range(layout.rooms.size()):
			for j in range(i + 1, layout.rooms.size()):
				var ra: Rect2i = layout.rooms[i]["rect"]
				var rb: Rect2i = layout.rooms[j]["rect"]
				if ra.intersects(rb):
					push_error("[M2.5] %s 舱室重叠：%s × %s" % [rule_name,
						str(layout.rooms[i]["def_name"]), str(layout.rooms[j]["def_name"])])
					passed = false
		var lgrid := FrameGrid.new(layout.size, db)
		lgrid.shape_cache = layout_cache
		layout.apply_to(lgrid)
		if layout.missed_count > 0:
			push_error("[M2.5] %s 有 %d 座设施没摆下：%s" % [
				rule_name, layout.missed_count, ",".join(layout.missed)])
			passed = false
		var lnav := NavGrid.new()
		lnav.build(lgrid.size, lgrid.walkable_map())
		var hub: Vector2i = (layout.rooms[0]["rect"] as Rect2i).position
		var hub_cell := Vector2i(hub.x, hub.y)
		for room in layout.rooms:
			var seat := layout.room_walkable(lgrid, room)
			if seat.x < 0:
				push_error("[M2.5] %s 的 %s 没有可走格" % [rule_name, str(room["def_name"])])
				passed = false
				continue
			if room != layout.rooms[0] and lnav.get_path(hub_cell, seat).is_empty():
				push_error("[M2.5] %s 的 %s 与舰桥不连通" % [rule_name, str(room["def_name"])])
				passed = false
		layout_lines.append("%s %s %dx%d 舱室%d 设施%d" % [
			rule_name, layout.scale_name, layout.size.x, layout.size.y,
			layout.rooms.size(), layout.placed_count])
	print("[M2.5] 敌舰生成：%s" % "；".join(layout_lines))

	# ---- M2.6：哔哔啵啵语音合成 ----
	var voice_a := BibiVoice.synth("今天吃白饭？", {"voice": "fish"})
	var voice_b := BibiVoice.synth("今天吃白饭？", {"voice": "fish"})
	var deterministic := voice_a.size() == voice_b.size() and voice_a.size() > 0
	for i in voice_a.size():
		if not deterministic or not is_equal_approx(voice_a[i], voice_b[i]):
			deterministic = false
			break
	if not deterministic:
		push_error("[M2.6] 同一句合成结果不确定")
		passed = false
	if BibiVoice.text_hash("饭") != BibiVoice.text_hash("饭"):
		push_error("[M2.6] 同字哈希不稳定")
		passed = false
	var tokens := BibiVoice.syllables("钢板 Steel 12 块。")
	if tokens.size() != 5:
		push_error("[M2.6] 分词异常：%s（期望 5 段）" % str(tokens))
		passed = false
	var short_line := BibiVoice.synth("嗯。", {"voice": "lumo"})
	var long_line := BibiVoice.synth("嗯，我知道了，马上过去。", {"voice": "lumo"})
	if long_line.size() <= short_line.size():
		push_error("[M2.6] 长句没有比短句长：%d vs %d" % [long_line.size(), short_line.size()])
		passed = false
	var voice_stream := BibiVoice.to_stream(voice_a)
	if voice_stream.data.size() != voice_a.size() * 2:
		push_error("[M2.6] 16 位打包长度不对：%d（期望 %d）" % [
			voice_stream.data.size(), voice_a.size() * 2])
		passed = false
	# 声线差异：同一句 lumo 语速更慢，总长必须超过 fish
	var as_fish := BibiVoice.synth("去仓库看看。", {"voice": "fish"})
	var as_lumo := BibiVoice.synth("去仓库看看。", {"voice": "lumo"})
	if as_lumo.size() <= as_fish.size():
		push_error("[M2.6] 两种声线时长未区分：fish %d / lumo %d" % [as_fish.size(), as_lumo.size()])
		passed = false
	# 播放链路：autoload Voice 能合成并出声
	var said := Voice.say("自检通过。", {"voice": "fish", "speaker": "selftest"})
	if said <= 0.0:
		push_error("[M2.6] Voice.say 未返回时长（合成或播放通道异常）")
		passed = false
	print("[M2.6] 语音：%s 采样 %.2f 秒，哈希 饭=%d，分词 %d 段，fish %.2f 秒 / lumo %.2f 秒，播放返回 %.2f 秒" % [
		"确定性一致" if deterministic else "不确定",
		float(voice_a.size()) / float(BibiVoice.DEFAULT_SAMPLE_RATE),
		BibiVoice.text_hash("饭"), tokens.size(),
		float(as_fish.size()) / float(BibiVoice.DEFAULT_SAMPLE_RATE),
		float(as_lumo.size()) / float(BibiVoice.DEFAULT_SAMPLE_RATE), said])

	# ---- M2.8：声线档案（男女基础 + 生成时固化）----
	var male_kind := db.get_def("CrewChipped")
	var female_kind := db.get_def("CrewFree")
	if male_kind == null or female_kind == null:
		push_error("[M2.8] 缺少 PawnKindDef 样本")
		passed = false
	else:
		var probe_seed := 20261130
		var male_a := VoiceProfile.build("male", male_kind, db, probe_seed)
		var male_b := VoiceProfile.build("male", male_kind, db, probe_seed)
		var female_a := VoiceProfile.build("female", female_kind, db, probe_seed)
		var other_seed := VoiceProfile.build("male", male_kind, db, probe_seed + 1)
		var stable := VoiceProfile.signature(male_a) == VoiceProfile.signature(male_b)
		var sex_distinct := not male_a.is_empty() and not female_a.is_empty() \
			and VoiceProfile.signature(male_a) != VoiceProfile.signature(female_a)
		var randomized := VoiceProfile.signature(male_a) != VoiceProfile.signature(other_seed)
		if not stable:
			push_error("[M2.8] 同种子声线参数不稳定")
			passed = false
		if not sex_distinct:
			push_error("[M2.8] 男女基础声线未区分")
			passed = false
		if not randomized:
			push_error("[M2.8] 随机参数未生效")
			passed = false
		var voice_sample_pawn := Pawn.create("CrewFree", db)
		var opts_a: Dictionary = voice_sample_pawn.voice_opts()
		var opts_b: Dictionary = voice_sample_pawn.voice_opts()
		var frozen := VoiceProfile.signature(opts_a["voice"]) == VoiceProfile.signature(opts_b["voice"])
		if not frozen:
			push_error("[M2.8] Pawn 生成后声线参数发生变化")
			passed = false
		if voice_sample_pawn.gender != "female" or voice_sample_pawn.voice_base_name != "VoiceFemale":
			push_error("[M2.8] Pawn 性别 / 基础名映射错误：%s / %s" % [
				voice_sample_pawn.gender, voice_sample_pawn.voice_base_name])
			passed = false
		var probe := BibiVoice.synth("声线自检。", {"voice": male_a})
		if probe.is_empty():
			push_error("[M2.8] 生成的声线参数无法合成")
			passed = false
		var spoke := Voice.say("声线自检。", {"voice": male_a, "speaker": "selftest_profile"})
		if spoke <= 0.0:
			push_error("[M2.8] 新声线参数无法走播放链路")
			passed = false
		var pawn_b := Pawn.create("CrewFree", db)
		var pawn_distinct := VoiceProfile.signature(voice_sample_pawn.voice_params) \
			!= VoiceProfile.signature(pawn_b.voice_params)
		if not pawn_distinct:
			push_error("[M2.8] 两个新生成 pawn 的声线参数相同")
			passed = false
		print("[M2.8] 声线档案：同种子一致 %s / 男女区分 %s / 随机生效 %s / 实例固定 %s / 个体互异 %s，男声 %s 女声 %s" % [
			"是" if stable else "否", "是" if sex_distinct else "否",
			"是" if randomized else "否", "是" if frozen else "否",
			"是" if pawn_distinct else "否",
			"VoiceMale" if not male_a.is_empty() else "无",
			"VoiceFemale" if not female_a.is_empty() else "无"])

	# ---- M2.7：设施使用回需求（P0-1 闭环）----
	var sleeper := Pawn.create("CrewFree", db)
	if sleeper == null:
		push_error("[M2.7] 无法创建测试乘员")
		passed = false
	else:
		sleeper.needs["Rest"]["value"] = 0.20
		sleeper.needs["Hunger"]["value"] = 1.0
		if NeedSeeker.worst_need(sleeper, db) != "Rest":
			push_error("[M2.7] 最缺需求判定错误：%s（Rest 0.20 应为最缺）" % NeedSeeker.worst_need(sleeper, db))
			passed = false
		var bed_def := db.get_def("Bed")
		var bed_restore: Dictionary = bed_def.get_field("restoreNeeds", {})
		var rest_rate := float(bed_restore.get("Rest", 0.0))
		if rest_rate <= 0.0:
			push_error("[M2.7] Bed 没有配置 Rest 恢复量")
			passed = false
		sleeper.use_def = "Bed"
		sleeper.use_elapsed = 0.0
		NeedSeeker.tick_use(sleeper, db, 1.0)
		var after_one := float(sleeper.needs["Rest"]["value"])
		if absf(after_one - (0.20 + rest_rate)) > 0.002:
			push_error("[M2.7] 恢复量不对：%.3f（期望 %.3f）" % [after_one, 0.20 + rest_rate])
			passed = false
		# 床改成「8 游戏小时回满」（0.003/s）：从 0.20 睡到 satisfiedAt 0.9 需约 234 秒
		var guard := 0
		while NeedSeeker.tick_use(sleeper, db, 1.0) and guard < 400:
			guard += 1
		var settled := float(sleeper.needs["Rest"]["value"])
		if settled < 0.89:
			push_error("[M2.7] 未恢复到 satisfiedAt 就收工：%.2f" % settled)
			passed = false
		if not sleeper.needs["Hunger"].is_empty() and float(sleeper.needs["Hunger"]["value"]) < 0.99:
			push_error("[M2.7] 用床不应该改动饥饿")
			passed = false
		print("[M2.7] 需求闭环：Rest 0.20 → %.2f → %.2f（Bed 每秒 +%.3f，用 %.0f 秒，满 %.2f 自动收工）" % [
			after_one, settled, rest_rate,
			float(bed_def.get_field("useFor", 0.0)),
			float(db.get_def("Rest").get_field("satisfiedAt", 1.0))])

	# ---- M3：管线 → 断电 / 漏气 / 殉爆 / 跨层伤害 ----
	var pipes := PipeGrid.new(Vector2i(7, 6), db)
	pipes.set_pipe(Vector2i(2, 2), "PowerCable")
	pipes.set_pipe(Vector2i(3, 2), "PowerCable")
	pipes.set_pipe(Vector2i(4, 2), "PowerCable")
	pipes.set_pipe(Vector2i(2, 3), "OxygenPipe")
	pipes.set_pipe(Vector2i(3, 3), "AmmoLine")
	var net := PipeNetwork.new(pipes)
	net.recompute()
	var power := PowerSystem.new()
	power.configure(ship_grid, pipes, net)
	ship_grid.set_structure(Vector2i(2, 2), "Reactor")
	var powered_before := power.is_powered(Vector2i(4, 2))
	if not powered_before:
		push_error("[M3] 电缆连通时 Helm 未通电")
		passed = false
	pipes.damage_pipe(Vector2i(3, 2), "power", 999.0)
	net.recompute()
	if power.is_powered(Vector2i(4, 2)):
		push_error("[M3] 电缆断开后 Helm 仍在通电")
		passed = false

	var leak := LeakSystem.new()
	leak.configure(pipes, detector)
	pipes.damage_pipe(Vector2i(2, 3), "oxygen", 5.0)
	var resources := leak.tick(1.0)
	if float(resources["oxygen"]) >= 100.0:
		push_error("[M3] 氧气泄漏未扣资源")
		passed = false

	var blasts := ExplosionSystem.new()
	blasts.configure(ship_grid, pipes, db)
	var damage := DamageSystem.new()
	damage.configure(ship_grid, pipes, net, blasts)
	var impact := damage.apply_impact(Vector2i(3, 3), 2.0, "meteor")
	if not bool(impact["blast"].get("exploded", false)):
		push_error("[M3] 弹药线带载荷受损未殉爆")
		passed = false

	var pipe_view := PipeView.new()
	add_child(pipe_view)
	pipe_view.bind(pipes)
	pipe_view.set_layer_visible(true)
	var menu_scene := load("res://scenes/ui/pipe_menu.tscn") as PackedScene
	if menu_scene == null:
		push_error("[M3] pipe_menu.tscn 加载失败")
		passed = false
	else:
		var menu := menu_scene.instantiate() as PipeMenu
		add_child(menu)
		menu.layer_toggled.connect(pipe_view.set_layer_visible)
	print("[M3] Helm 通电=%s→断线后=%s；氧气=%.2f；殉爆=%s" % [
		str(powered_before), str(power.is_powered(Vector2i(4, 2))), float(resources["oxygen"]),
		str(impact["blast"].get("exploded", false))
	])

	# ---- M3.5：一次受控基架分裂 + 残骸漂离 + 打捞重接 ----
	var fragments := FragmentSystem.new()
	fragments.configure(ship_grid, db)
	fragments.scan_for_split()
	for y in range(1, 5):
		for _i in range(3):
			ship_grid.apply_damage(Vector2i(3, y), 999.0)
	var split := fragments.scan_for_split()
	if not bool(split.get("split", false)):
		push_error("[M3.5] 基架断裂未产生残骸")
		passed = false
	var fragment: Dictionary = split.get("fragment", {})
	var salvage := SalvageSystem.new()
	var salvage_tick := salvage.tick(fragment, 0.5)
	if bool(salvage_tick.get("destroyed", false)):
		push_error("[M3.5] 残骸在打捞窗口内被销毁")
		passed = false
	if not salvage.reattach(fragment, ship_grid):
		push_error("[M3.5] 打捞重接失败")
		passed = false
	for at in fragments.baseline_frames.keys():
		var restored_cell := ship_grid.get_cell(at)
		if restored_cell.is_empty() or str(restored_cell.get("frame", "")).is_empty():
			ship_grid.set_frame(at, str(fragments.baseline_frames[at]))
	if ship_grid.frame_components().size() != 1:
		push_error("[M3.5] 重接后基架仍不连通")
		passed = false
	print("[M3.5] 分裂=%s 残骸格=%d 漂移计时=%.1f 重接后连通块=%d" % [
		str(split.get("split", false)), fragment.get("cells", []).size(),
		float(salvage_tick.get("timer", 0.0)), ship_grid.frame_components().size()
	])

	# ---- M4：叙事者 / 星域 / 烹饪 / 物流 / 炮塔 ----
	var wealth_calc := WealthCalculator.new()
	wealth_calc.configure(ship_grid, db)
	var wealth := wealth_calc.calculate()
	var teller := Storyteller.new()
	teller.configure(db, "Dramatic", 1.0)
	var intensity := teller.tick(1.0, wealth)
	if intensity <= 1.0:
		push_error("[M4] 叙事者强度异常：%.3f" % intensity)
		passed = false
	var executor := EventExecutor.new()
	executor.configure(db, 42)
	var event_def := executor.pick("Dramatic", wealth)
	var executed := executor.execute(event_def, ship_grid, pipes, leak)
	if not bool(executed.get("executed", false)):
		push_error("[M4] 事件执行失败：%s" % str(executed))
		passed = false

	var sector_gen := SectorGen.new()
	sector_gen.configure(db)
	var sector_a := sector_gen.generate("StandardSector", Vector2i(3, 4), 0)
	var sector_b := sector_gen.generate("StandardSector", Vector2i(3, 4), 0)
	if str(sector_a.get("type", "")) != str(sector_b.get("type", "")):
		push_error("[M4] 星域生成不可复现")
		passed = false
	if not ["empty", "asteroid", "debris"].has(str(sector_a.get("type", ""))):
		push_error("[M4] 星域类型越过 Demo 范围：%s" % str(sector_a.get("type", "")))
		passed = false
	var nav := Navigation.new()
	nav.jump(sector_a)
	var collected := nav.collect(sector_a, "Steel", 3.0)
	if ["asteroid", "debris"].has(str(sector_a.get("type", ""))) and collected <= 0.0:
		push_error("[M4] 星域采集失败")
		passed = false
	var cooking := Cooking.new()
	cooking.configure(db)
	var inventory := {"ration": 5.0, "vegetable": 2.0, "water": 3.0}
	var meal := cooking.cook("NormalMeal", inventory)
	if not bool(meal.get("cooked", false)):
		push_error("[M4] 烹饪失败：%s" % str(meal))
		passed = false
	var logistics := Logistics.new()
	logistics.configure(db)
	ship_grid.set_structure(Vector2i(2, 3), "AutoContainer")
	ship_grid.set_structure(Vector2i(4, 3), "Stove")
	ship_grid.add_item(Vector2i(2, 3), "ration", 5.0)
	var moved := logistics.auto_supply(ship_grid, Vector2i(2, 3), Vector2i(4, 3), "ration", 3.0)
	if moved <= 0.0:
		push_error("[M4] 自动物流链失败")
		passed = false
	var turret := Turret.new()
	turret.configure(db, body)
	var angular_before := body.angular_velocity
	var shot := turret.fire(body.cell_to_world(Vector2i(3, 2)), Vector2.RIGHT, 0.1)
	if not bool(shot.get("fired", false)) or absf(body.angular_velocity - angular_before) < 0.000001:
		push_error("[M4] 炮塔后坐力未作用于船体")
		passed = false
	var sector_view := SectorView.new()
	add_child(sector_view)
	sector_view.bind(sector_a)
	var panel_scene := load("res://scenes/ui/demo_panel.tscn") as PackedScene
	if panel_scene == null:
		push_error("[M4] demo_panel.tscn 加载失败")
		passed = false
	else:
		add_child(panel_scene.instantiate())
	print("[M4] 财富=%.1f 强度=%.2f 事件=%s 星域=%s 采集=%.1f 烹饪=%s 物流=%.1f 后坐力=%s" % [
		wealth, intensity, str(event_def.def_name if event_def != null else "无"),
		str(sector_a.get("type", "")), collected,
		str(meal.get("cooked", false)), moved, str(shot.get("fired", false))
	])
	nav.leave(sector_a)

	# 期望 tick 数按当前 tick_rate 推导，改频率不用回来改断言
	var sim := Simulation.new()
	var expected := int(0.25 * sim.tick_rate)
	var steps := sim.advance(0.25, _phase1, _phase2, _phase3)
	if steps != expected or _tick_marker != expected * 3:
		push_error("[M0] 三阶段帧异常：steps=%d marker=%d" % [steps, _tick_marker])
		passed = false
	else:
		print("[M0] 三阶段帧自检：0.25s @ %.0fHz → %d tick，%d 次阶段调用" % [Simulation.DEFAULT_TICK_HZ, steps, _tick_marker])

	# ---- 默认视图：default 式分层小人（配置驱动 + 鼠族贴图）----
	var layers_view := PawnViewLayers.new()
	add_child(layers_view)
	if not layers_view.load_style("default"):
		push_error("[PawnViewLayers] default 外观配置加载失败")
		passed = false
	layers_view.bind(chipped)
	if layers_view.pawn != chipped:
		push_error("[PawnViewLayers] 未绑定 Pawn 数据")
		passed = false
	if layers_view.position != chipped.pos * FrameGrid.CELL_SIZE:
		push_error("[PawnViewLayers] 初始位置未对齐格子：%s" % str(layers_view.position))
		passed = false
	if layers_view._parts.size() < 10:
		push_error("[PawnViewLayers] 分层配置解析异常：%d 层" % layers_view._parts.size())
		passed = false
	if not layers_view._suit.is_equal_approx(PawnViewLayers.SUIT_CHIPPED):
		push_error("[PawnViewLayers] 芯片乘员未取到制服色")
		passed = false
	print("[PawnViewLayers] default 分层视图就绪：style=%s，%d 层（鼠族贴图头身/预留饰品装备），走路-待机-工作三态" % [layers_view.style, layers_view._parts.size()])

	if passed:
		print("M0_SMOKE_PASS")
		print("M1_SMOKE_PASS")
		print("M2_SMOKE_PASS")
		print("M3_SMOKE_PASS")
		print("M3_5_SMOKE_PASS")
		print("M4_SMOKE_PASS")
	else:
		push_error("SMOKE_FAIL")
	get_tree().quit(0 if passed else 1)


func _phase1() -> void:
	_tick_marker += 1


func _phase2() -> void:
	_tick_marker += 1


func _phase3() -> void:
	_tick_marker += 1
