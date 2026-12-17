## Ring Cosmo · 舱室判定（M2）
## 在墙/门网格上 4 邻域 flood fill：遇墙/关门停，遇开门连通。
## 建造/拆门后整体重算；Demo 规模小，先求正确不求增量优化（技术方案 §4.2）。
extends RefCounted
class_name RoomDetector

var grid: FrameGrid = null
var rooms: Array[Dictionary] = []
var cell_to_room: Dictionary = {}   # Vector2i -> room index
## 舱间导热连接：{a, b, conduct, vent}。conduct=1 为开门直连，隔墙取 1−insulation；
## vent=true 表示两侧经通风孔相连，TemperatureModel 换用 ventShare 快速均温。
var room_links: Array[Dictionary] = []
## 每间舱等效暴露外墙数（Σ 1−insulation，真空邻格记 1.0）；双层墙方向折半。
var room_exposure: Dictionary = {}
## 每间舱美观 0–1：四因子综合（基础美观 × 材质乘数 × 耐久 × 同舱乘区）。
var room_beauty: Dictionary = {}
## 舱体破损：墙或基架被烧毁的格按 4 邻域归属到舱 index。
## 显式标记，不靠 wall="" 推断（墙被清空反而会让 is_room_cell 把该格算成舱内开放格）。
var room_breached: Dictionary = {}
## 每间舱当前燃烧格数，供 TemperatureModel 计入火势产热。
var room_fire_count: Dictionary = {}


func _init(target: FrameGrid = null) -> void:
	grid = target


func set_grid(target: FrameGrid) -> void:
	grid = target


func recompute() -> void:
	rooms.clear()
	cell_to_room.clear()
	room_links.clear()
	room_exposure.clear()
	room_beauty.clear()
	room_breached.clear()
	room_fire_count.clear()
	if grid == null:
		return
	var seeds: Array = []
	for at in grid.cells.keys():
		if grid.is_room_cell(at):
			seeds.append(at)
	# 门格阻断扩散：否则开门后整条走廊把全部舱室连成一间
	var can_enter := func(at: Vector2i) -> bool:
		if not grid.cells.has(at) or not grid.is_room_cell(at):
			return false
		return str(grid.cells[at].get("door", "")).is_empty()
	for group in GridFlood.components(seeds, can_enter):
		var room_index := rooms.size()
		for cell in group:
			cell_to_room[cell] = room_index
		rooms.append({
			"cells": group,
			"functions": _infer_functions(group),
			"primary": _primary_function(group)
		})
	_build_links()
	_build_breach()
	_build_beauty()


## 破舱标记按格坐标迁移：墙/基架格本身不在 room cells 里，
## 取该格 4 邻域中属于舱内的格子，把对应舱标记为破舱。
## 舱室重建后 room index 会变，因此每次 recompute 都从格标记重新聚合。
func _build_breach() -> void:
	if grid == null:
		return
	for at in grid.breached_cells():
		var base := at as Vector2i
		for dir in GridFlood.OFFSETS:
			var r := int(cell_to_room.get(base + dir, -1))
			if r >= 0:
				room_breached[r] = true


## 该格所属舱 index：舱内格直接查；墙/基架格不在 room cells 里，取 4 邻域第一间舱。
func room_index_for(at: Vector2i) -> int:
	var direct := int(cell_to_room.get(at, -1))
	if direct >= 0:
		return direct
	for dir in GridFlood.OFFSETS:
		var near := int(cell_to_room.get(at + dir, -1))
		if near >= 0:
			return near
	return -1


## 破舱立即生效：不重算房间（几何未变），只打舱标记，供温度与供氧读。
func mark_breached_room(index: int) -> void:
	if index >= 0:
		room_breached[index] = true


## 每 tick 由主循环刷新燃烧格数（破舱/灭火后归零），供温度模型读。
func refresh_fire_count() -> void:
	room_fire_count.clear()
	if grid == null:
		return
	for at in grid.fire_cells():
		var r := int(cell_to_room.get(at, -1))
		if r >= 0:
			room_fire_count[r] = int(room_fire_count.get(r, 0)) + 1
		else:
			# 墙/基架格不属于任何舱：归到 4 邻域里第一间舱
			for dir in GridFlood.OFFSETS:
				var near := int(cell_to_room.get((at as Vector2i) + dir, -1))
				if near >= 0:
					room_fire_count[near] = int(room_fire_count.get(near, 0)) + 1
					break


## 美观随耐久下降会变，但耐久变化不触发 recompute；按需单独重算。
func refresh_beauty() -> void:
	room_beauty.clear()
	_build_beauty()


## 舱间邻接与舱外暴露。
## 逐舱逐格看 4 邻域：邻格同属别舱 → 开门直连；邻格是墙/门 → 往外找邻舱，
## 找不到就按「朝真空暴露」计。墙的 insulation 越小导热越强、失温也越快。
## 三项特例（wiki 温度篇）：
## 1 双层墙：隔墙外侧仍是墙 → 温差折半（传导与暴露都乘 doubleWallFactor），
##   并继续往外多推一格找邻舱，修掉原「只外推一格」把双层墙误判为暴露的缺陷。
## 2 通风孔：作为墙格阻断连通，但两侧舱以 vent=true 连接，TemperatureModel 用 ventShare。
## 3 门/通风孔不算墙体，导热另算（此处统一按 conduct 处理）。
func _build_links() -> void:
	var seen: Dictionary = {}
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var double_factor := 0.5
	if grid != null and grid.db != null:
		var rules := grid.db.get_def("ThermalRules")
		if rules != null:
			double_factor = clampf(float(rules.get_field("doubleWallFactor", 0.5)), 0.0, 1.0)
	for i in range(rooms.size()):
		var group: Array = rooms[i]["cells"]
		for cell in group:
			var at := cell as Vector2i
			for dir in dirs:
				var n: Vector2i = at + dir
				var nr := int(cell_to_room.get(n, -1))
				if nr == i:
					continue
				if nr >= 0:
					_add_link(seen, i, nr, 1.0, false)
					continue
				var barrier: Dictionary = grid.cells.get(n, {})
				if barrier.is_empty():
					room_exposure[i] = float(room_exposure.get(i, 0.0)) + 1.0
					continue
				var is_vent := _vent_of(barrier)
				var conduct := 1.0 - _insulation_of(barrier)
				var far: Vector2i = n + dir
				var fr := int(cell_to_room.get(far, -1))
				if fr >= 0 and fr != i:
					_add_link(seen, i, fr, conduct, is_vent)
					continue
				# 双层墙：far 仍是「墙/门格」，温差折半；再往外推一格找邻舱。
				# 注意不能用 far_cell.is_empty() 判定：船体几乎每格都有 frame 条目，
				# 真空边缘格也非空，会把单墙误判成双层墙。
				var far_cell: Dictionary = grid.cells.get(far, {})
				var far_is_wall := not far_cell.is_empty() and (
					not str(far_cell.get("wall", "")).is_empty()
					or not str(far_cell.get("door", "")).is_empty())
				if far_is_wall:
					conduct *= double_factor
					var beyond: Vector2i = far + dir
					var br := int(cell_to_room.get(beyond, -1))
					if br >= 0 and br != i:
						_add_link(seen, i, br, conduct, is_vent)
						continue
				room_exposure[i] = float(room_exposure.get(i, 0.0)) + conduct


func _add_link(seen: Dictionary, a: int, b: int, conduct: float, vent: bool) -> void:
	var lo := mini(a, b)
	var hi := maxi(a, b)
	var key := "%d_%d" % [lo, hi]
	if seen.has(key):
		for link in room_links:
			if int(link["a"]) == lo and int(link["b"]) == hi:
				link["conduct"] = maxf(float(link["conduct"]), conduct)
				link["vent"] = bool(link.get("vent", false)) or vent
				return
		return
	seen[key] = true
	room_links.append({"a": lo, "b": hi, "conduct": conduct, "vent": vent})


func _insulation_of(cell: Dictionary) -> float:
	var def := _def(cell)
	if def == null:
		return 0.0
	return clampf(float(def.get_field("insulation", 0.0)), 0.0, 1.0)


func _vent_of(cell: Dictionary) -> bool:
	var def := _def(cell)
	return def != null and bool(def.get_field("vent", false))


## barrier 格的 Def：先看墙，再看门。
func _def(cell: Dictionary) -> RingDef:
	var name := str(cell.get("wall", ""))
	if name.is_empty():
		name = str(cell.get("door", ""))
	if name.is_empty() or grid == null or grid.db == null:
		return null
	return grid.db.get_def(name)


## 四因子美观（第 6 阶段）：
##   单设施 = beautyBase × 材质.beautyMult × 耐久度 × 同舱其他建筑乘区连乘
##   耐久度 = hp.structure / StructureDef.hp；乘区 Π beautyAura 夹在 0.6~1.8
##   舱室   = clamp(0.5 + (Σ 单设施 / 舱格数) × 0.5, 0, 1)
## 按 origin 去重，乘区排除自身；零美观设施仍参与乘区。
func _build_beauty() -> void:
	if grid == null or grid.db == null:
		return
	var db := grid.db
	for i in range(rooms.size()):
		var group: Array = rooms[i]["cells"]
		var items: Array[Dictionary] = []
		var seen: Dictionary = {}
		for cell in group:
			var at := cell as Vector2i
			var origin := grid.structure_origin(at)
			if origin.x < 0 or seen.has(origin):
				continue
			seen[origin] = true
			var name := grid.structure_name_at(origin)
			if name.is_empty():
				continue
			var def := db.get_def(name)
			if def == null:
				continue
			var mat_mult := 1.0
			var mat := db.get_def(str(def.get_field("material", "")))
			if mat != null:
				mat_mult = float(mat.get_field("beautyMult", 1.0))
			items.append({
				"base": float(def.get_field("beauty", 0.0)),
				"mult": mat_mult,
				"durability": grid.hp_ratio(origin, "structure"),
				"aura": clampf(float(def.get_field("beautyAura", 1.0)), 0.1, 2.0),
			})
		var total := 0.0
		for j in range(items.size()):
			var aura_product := 1.0
			for k in range(items.size()):
				if k != j:
					aura_product *= float(items[k]["aura"])
			aura_product = clampf(aura_product, 0.6, 1.8)
			total += (float(items[j]["base"]) * float(items[j]["mult"])
				* float(items[j]["durability"]) * aura_product)
		var density := total / maxf(1.0, float(group.size()))
		room_beauty[i] = clampf(0.5 + density * 0.5, 0.0, 1.0)


func get_room_at(at: Vector2i) -> Dictionary:
	if not cell_to_room.has(at):
		return {}
	return rooms[int(cell_to_room[at])]


func room_count() -> int:
	return rooms.size()


func _infer_functions(group: Array[Vector2i]) -> Array[String]:
	var result: Array[String] = []
	if grid == null or grid.db == null:
		return result
	for at in group:
		var structure_name := str(grid.cells[at]["structure"])
		if structure_name.is_empty():
			continue
		var struct_def := grid.db.get_def(structure_name)
		if struct_def == null:
			continue
		var hint := str(struct_def.get_field("functionHint", ""))
		if hint.is_empty():
			continue
		if not result.has(hint):
			result.append(hint)
	return result


func _primary_function(group: Array[Vector2i]) -> String:
	var best := ""
	var best_priority := -INF
	if grid == null or grid.db == null:
		return best
	for at in group:
		var structure_name := str(grid.cells[at]["structure"])
		if structure_name.is_empty():
			continue
		var struct_def := grid.db.get_def(structure_name)
		if struct_def == null:
			continue
		var hint := str(struct_def.get_field("functionHint", ""))
		if hint.is_empty():
			continue
		var func_def := grid.db.get_def(hint)
		var priority := 0.0 if func_def == null else float(func_def.get_field("priority", 0.0))
		if priority > best_priority:
			best_priority = priority
			best = hint
	return best
