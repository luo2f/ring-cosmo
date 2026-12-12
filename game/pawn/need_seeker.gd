## Ring Cosmo · 需求驱动的设施使用
## 三件事：判断哪个需求最该满足、找最近的可用设施、按秒恢复。
## 判定全部读 Def：NeedDef 的 seekBelow / satisfiedAt，StructureDef 的 useFor / restoreNeeds / useVerb。
## 新增一种「用某设施回某需求」只改 JSON，不改这里。
class_name NeedSeeker
extends RefCounted

## 五格邻接（含四角），设施旁站位更宽松
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


## 最该满足的需求名：value 低于该需求的 seekBelow，且是其中最低的一个。
## 没有则返回空串（不需要主动寻找）。
static func worst_need(pawn: Pawn, db: DefDatabase) -> String:
	if pawn == null or db == null:
		return ""
	var worst := ""
	var lowest := 2.0
	for key in pawn.needs.keys():
		var need_name := str(key)
		var def := db.get_def(need_name)
		if def == null:
			continue
		var below := float(def.get_field("seekBelow", 0.0))
		if below <= 0.0:
			continue
		var value := float((pawn.needs[need_name] as Dictionary).get("value", 1.0))
		if value < below and value < lowest:
			lowest = value
			worst = need_name
	return worst


## 能恢复 need 的最近设施。返回 {def_name, cell, spot}；没有返回空字典。
## occupied：已被占用的设施格（床等单人设施），跳过；键为设施原点格。
static func find_facility(pawn: Pawn, grid: FrameGrid, db: DefDatabase, need: String,
		occupied: Dictionary = {}) -> Dictionary:
	if pawn == null or grid == null or db == null or need.is_empty():
		return {}
	var best: Dictionary = {}
	var best_cost := 1 << 30
	for at in grid.cells.keys():
		var cell: Dictionary = grid.cells[at]
		var def_name := str(cell.get("structure", ""))
		if def_name.is_empty():
			continue
		var def := db.get_def(def_name)
		if def == null or float(def.get_field("useFor", 0.0)) <= 0.0:
			continue
		var restore: Dictionary = def.get_field("restoreNeeds", {})
		if not restore.has(need):
			continue
		# 单人设施（床）已被别人占：直接跳过，不排队
		if occupied.has(at):
			continue
		var spot := nearest_adjacent(grid, pawn.cell, at)
		if spot.x < 0:
			continue
		var cost := absi(spot.x - pawn.cell.x) + absi(spot.y - pawn.cell.y)
		if cost < best_cost:
			best_cost = cost
			best = {"def_name": def_name, "cell": at, "spot": spot}
	return best


## 派一个人去用某个设施：找站位、算路径、写任务。返回是否能去。
## 可通行设施（床、椅子）站进它自己的格子；不可通行的设施站到外沿。
static func assign(pawn: Pawn, grid: FrameGrid, nav: NavGrid, db: DefDatabase,
		def_name: String, cell: Vector2i) -> bool:
	if pawn == null or grid == null or nav == null:
		return false
	var def := db.get_def(def_name) if db != null else null
	var walk_in := def != null and bool(def.get_field("passable", false))
	var spot := nearest_adjacent(grid, pawn.cell, cell, walk_in)
	if spot.x < 0:
		return false
	pawn.use_def = def_name
	pawn.use_cell = cell
	pawn.use_active = false
	pawn.use_elapsed = 0.0
	pawn.current_task = "use"
	pawn.behavior_state = "move"
	if pawn.cell == spot:
		pawn.path.clear()  # typed Array[Vector2i] 不能直接赋无类型 []
	else:
		pawn.path = nav.get_path(pawn.cell, spot)
	# 人可能正走在格中间，换向时把位置夹到新线段上，避免视觉跳格
	return true


## 使用一帧：按 restoreNeeds 恢复需求并推进进度。
## quality 是建造品质系数：恢复速率等比例缩放；墙/门等无恢复字段的结构不受影响。
## 返回 false 表示用完了（到时长，或所有相关需求都到 satisfiedAt）。
static func tick_use(pawn: Pawn, db: DefDatabase, dt: float, quality: float = 1.0) -> bool:
	if pawn == null or db == null:
		return false
	var def := db.get_def(pawn.use_def)
	if def == null:
		return false
	var restore: Dictionary = def.get_field("restoreNeeds", {})
	for key in restore.keys():
		var need_name := str(key)
		if not pawn.needs.has(need_name):
			continue
		var state: Dictionary = pawn.needs[need_name]
		state["value"] = clampf(float(state.get("value", 0.0))
			+ float(restore[key]) * quality * dt, 0.0, 1.0)
	pawn.use_elapsed += dt
	if pawn.use_elapsed >= float(def.get_field("useFor", 0.0)):
		return false
	# 全满就提前收工，不必空站到时限
	if restore.is_empty():
		return false
	for key in restore.keys():
		var need_name := str(key)
		var need_def := db.get_def(need_name)
		var full := float(need_def.get_field("satisfiedAt", 1.0)) if need_def != null else 1.0
		if float((pawn.needs[need_name] as Dictionary).get("value", 1.0)) < full - 0.001:
			return true
	return false


## 清空当前交互，回到空闲。
static func release(pawn: Pawn) -> void:
	if pawn == null:
		return
	pawn.use_active = false
	pawn.use_def = ""
	pawn.use_cell = Vector2i(-1, -1)
	pawn.use_elapsed = 0.0
	pawn.current_task = ""
	pawn.behavior_state = "idle"


## 站位：离 from 最近的可走格。
## allow_inside = true 时先看设施占地的格子（可通行设施），找不到再退到外沿。
static func nearest_adjacent(grid: FrameGrid, from: Vector2i, target_cell: Vector2i,
		allow_inside: bool = false) -> Vector2i:
	if grid == null:
		return Vector2i(-1, -1)
	var footprint: Vector2i = grid.get_cell(target_cell).get("structure_size", Vector2i.ONE)
	var best := Vector2i(-1, -1)
	var best_cost := 1 << 30
	if allow_inside:
		for y in range(footprint.y):
			for x in range(footprint.x):
				var inside: Vector2i = target_cell + Vector2i(x, y)
				if not grid.in_bounds(inside) or not grid.is_walkable(inside):
					continue
				var cost_in := absi(inside.x - from.x) + absi(inside.y - from.y)
				if cost_in < best_cost:
					best_cost = cost_in
					best = inside
		if best.x >= 0:
			return best
		best_cost = 1 << 30
	for y in range(footprint.y):
		for x in range(footprint.x):
			var base := target_cell + Vector2i(x, y)
			for offset in NEIGHBOR_OFFSETS:
				var at: Vector2i = base + offset
				if not grid.in_bounds(at) or not grid.is_walkable(at):
					continue
				if not grid.structure_name_at(at).is_empty():
					continue
				var cost := absi(at.x - from.x) + absi(at.y - from.y)
				if cost < best_cost:
					best_cost = cost
					best = at
	return best
