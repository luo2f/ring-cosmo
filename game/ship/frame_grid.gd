## Ring Cosmo · 基架/建造网格（M2）
## 参考 colony-sim-tutorial 的 Dictionary<Vector2i, Cell> 组织方式，
## 改造为纯数据 RefCounted：基架 → 地板/墙/门 → 设施 → 存货，全部按 Def 取数值。
## 红线：不挂场景树、不碰 Node。
extends RefCounted
class_name FrameGrid

const CELL_SIZE: float = 32.0


## 局部像素坐标 → 格坐标。调用方各自换到自己的 local 系，换算只此一份。
static func cell_at(local: Vector2) -> Vector2i:
	return Vector2i(floori(local.x / CELL_SIZE), floori(local.y / CELL_SIZE))


## 格坐标 → 该格左上角的局部像素矩形。
static func cell_rect(at: Vector2i) -> Rect2:
	return Rect2(Vector2(at) * CELL_SIZE, Vector2(CELL_SIZE, CELL_SIZE))


## 格坐标 → 该格中心的局部像素坐标。
static func cell_center(at: Vector2i) -> Vector2:
	return (Vector2(at) + Vector2(0.5, 0.5)) * CELL_SIZE

var size: Vector2i = Vector2i(8, 8)
var cells: Dictionary = {}          # Vector2i -> {frame/floor/wall/door/structure/hp/inventory}
var db: DefDatabase = null
## 形状库（启动时预处理 + 缓存）；为空时按 Def 现场解析
var shape_cache: ShapeCache = null


func _init(grid_size: Vector2i = Vector2i(8, 8), database: DefDatabase = null) -> void:
	size = grid_size
	db = database


func configure(grid_size: Vector2i, database: DefDatabase) -> void:
	size = grid_size
	db = database


func in_bounds(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y


func get_cell(at: Vector2i) -> Dictionary:
	return cells.get(at, {})


func set_frame(at: Vector2i, def_name: String = "StandardFrame", remove: bool = false) -> void:
	var cell := _cell(at)
	if remove:
		cell["frame"] = ""
		cell["hp"].erase("frame")
	else:
		cell["frame"] = def_name
		cell["hp"]["frame"] = _max_hp(def_name)


func set_floor(at: Vector2i, def_name: String = "MetalFloor", remove: bool = false) -> void:
	var cell := _cell(at)
	cell["floor"] = "" if remove else def_name


func set_wall(at: Vector2i, def_name: String = "HullWall", remove: bool = false) -> void:
	var cell := _cell(at)
	if remove:
		cell["wall"] = ""
		cell["hp"].erase("wall")
	else:
		cell["wall"] = def_name
		cell["hp"]["wall"] = _max_hp(def_name)


func set_door(at: Vector2i, def_name: String = "BulkheadDoor", open: bool = true, remove: bool = false) -> void:
	var cell := _cell(at)
	if remove:
		cell["door"] = ""
		cell["hp"].erase("door")
	else:
		cell["door"] = def_name
		cell["door_open"] = open
		cell["hp"]["door"] = _max_hp(def_name)


func toggle_door(at: Vector2i) -> void:
	var cell := _cell(at)
	if not cell["door"].is_empty():
		cell["door_open"] = not bool(cell["door_open"])


## 设施：占地由 StructureShape 决定（支持凹形），rotate 按 90° 步进。
## 占用格只有 origin 记 Def 名、形状与 hp，其余格记 structure_origin 指回 origin，
## 避免质量/伤害重复计算。
func set_structure(at: Vector2i, def_name: String, remove: bool = false,
		rotation: int = 0, quality: float = 1.0) -> void:
	if remove:
		var origin := structure_origin(at)
		if origin.x < 0:
			return
		var covered: Array = cells.get(origin, {}).get("structure_cells", [])
		if covered.is_empty():
			covered = [Vector2i.ZERO]
		for offset in covered:
			var cell := _cell(origin + (offset as Vector2i))
			cell["structure"] = ""
			cell["structure_origin"] = Vector2i(-1, -1)
			cell["structure_size"] = Vector2i.ONE
			cell["structure_cells"] = []
			cell["structure_rot"] = 0
			cell["structure_quality"] = 1.0
			cell["hp"].erase("structure")
		return
	var shape := shape_of(def_name, rotation)
	for offset in shape.cells:
		var cell := _cell(at + offset)
		cell["structure_origin"] = at
		cell["structure_size"] = shape.size
		cell["structure_cells"] = shape.cells
		cell["structure_rot"] = wrapi(rotation, 0, 4)
		cell["structure_quality"] = quality if offset == Vector2i.ZERO else 1.0
		if offset == Vector2i.ZERO:
			cell["structure"] = def_name
			cell["hp"]["structure"] = _max_hp(def_name)
		else:
			cell["structure"] = ""
			cell["hp"].erase("structure")


## 取设施形状（带旋转）；没有形状库时按 Def 现场解析。
func shape_of(def_name: String, rotation: int = 0) -> StructureShape:
	if shape_cache != null:
		return shape_cache.get_rotated(def_name, rotation)
	if db != null:
		var def := db.get_def(def_name)
		if def != null:
			var raw: Variant = def.get_field("shape", null)
			if raw is Array and not (raw as Array).is_empty():
				return StructureShape.parse(def_name, raw).rotated(rotation)
	return StructureShape.rect(1, 1, def_name)


## 该格所属设施的 origin（不是设施格则返回 (-1,-1)）。
func structure_origin(at: Vector2i) -> Vector2i:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return Vector2i(-1, -1)
	return cell.get("structure_origin", Vector2i(-1, -1))


## 该格所属设施的 Def 名（含被覆盖的格）。
func structure_name_at(at: Vector2i) -> String:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return ""
	if not str(cell["structure"]).is_empty():
		return str(cell["structure"])
	var origin := structure_origin(at)
	if origin.x < 0:
		return ""
	return str(cells.get(origin, {}).get("structure", ""))


## 设施的占地包围盒（按形状算；未配形状时按 Def 的 size）。
## 建造品质：只记在 origin 格（覆盖或拆除时由 set_structure 清回 1.0）。
## 无品质字段的历史格返回 1.0，等价于普通品质。
func structure_quality_at(at: Vector2i) -> float:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return 1.0
	if not str(cell.get("structure", "")).is_empty():
		return float(cell.get("structure_quality", 1.0))
	var origin: Vector2i = cell.get("structure_origin", Vector2i(-1, -1))
	if origin.x < 0:
		return 1.0
	return float((cells.get(origin, {}) as Dictionary).get("structure_quality", 1.0))


func structure_size_of(def_name: String) -> Vector2i:
	return shape_of(def_name, 0).size


## 能否在 origin 放下该设施：形状每一格都在界内、有基架、无墙、无门、无其它设施。
func can_place_structure(origin: Vector2i, def_name: String, rotation: int = 0) -> bool:
	var shape := shape_of(def_name, rotation)
	for offset in shape.cells:
		var at := origin + offset
		if not in_bounds(at):
			return false
		var cell: Dictionary = cells.get(at, {})
		if cell.is_empty() or str(cell["frame"]).is_empty():
			return false
		if not str(cell["wall"]).is_empty() or not str(cell["door"]).is_empty():
			return false
		if not structure_name_at(at).is_empty():
			return false
	return true


## 按建造层判定能否放置：structure 走原规则，墙/门/基架各自只查冲突层。
func can_place_build(origin: Vector2i, def_name: String, rotation: int, layer: String) -> bool:
	match layer:
		"wall":
			if not in_bounds(origin):
				return false
			var cell: Dictionary = cells.get(origin, {})
			if cell.is_empty() or str(cell["frame"]).is_empty():
				return false
			return str(cell["wall"]).is_empty() and str(cell["door"]).is_empty() \
				and structure_name_at(origin).is_empty()
		"door":
			if not in_bounds(origin):
				return false
			var dcell: Dictionary = cells.get(origin, {})
			if dcell.is_empty() or str(dcell["frame"]).is_empty():
				return false
			return str(dcell["door"]).is_empty() and structure_name_at(origin).is_empty()
		"frame":
			if not in_bounds(origin):
				return false
			var fcell: Dictionary = cells.get(origin, {})
			return fcell.is_empty() or str(fcell["frame"]).is_empty()
		_:
			return can_place_structure(origin, def_name, rotation)


## 按建造层落地：把 Def 写进对应字段（structure / wall / door / frame）。
func place_build(origin: Vector2i, def_name: String, rotation: int, layer: String,
		quality: float = 1.0) -> void:
	match layer:
		"wall":
			set_wall(origin, def_name, false)
		"door":
			set_door(origin, def_name, true, false)
		"frame":
			set_frame(origin, def_name, false)
		_:
			set_structure(origin, def_name, false, rotation, quality)


## 该格有没有可拆的层（设施本体 / 门 / 墙 / 基架），拆除模式的命中判定用它
func has_removable(at: Vector2i) -> bool:
	if not structure_name_at(at).is_empty():
		return true
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return false
	return not str(cell["door"]).is_empty() \
		or not str(cell["wall"]).is_empty() \
		or not str(cell["frame"]).is_empty()


## 拆除某一格上可拆的层：优先设施本体，其次门 / 墙 / 基架。
## 返回被拆掉的 Def 名（空串 = 没有可拆的）。
func remove_build_at(at: Vector2i) -> String:
	var name := structure_name_at(at)
	if not name.is_empty():
		set_structure(at, "", true)
		return name
	var cell: Dictionary = cells.get(at, {})
	if not cell.is_empty():
		if not str(cell["door"]).is_empty():
			name = str(cell["door"])
			set_door(at, name, true, true)
			return name
		if not str(cell["wall"]).is_empty():
			name = str(cell["wall"])
			set_wall(at, name, true)
			return name
		if not str(cell["frame"]).is_empty():
			name = str(cell["frame"])
			set_frame(at, name, true)
			return name
	return ""


func add_item(at: Vector2i, item_name: String, amount: float = 1.0) -> void:
	var inv: Dictionary = _cell(at)["inventory"]
	inv[item_name] = float(inv.get(item_name, 0.0)) + amount


## 全船某物品总量（建造扣料用）。
func total_items(item_name: String) -> float:
	var sum := 0.0
	for at in cells.keys():
		var inv: Dictionary = cells[at].get("inventory", {})
		sum += float(inv.get(item_name, 0.0))
	return sum


## 从全船按格顺序扣料，返回实际扣掉的量（可能少于请求）。
func take_items(item_name: String, amount: float) -> float:
	var left := amount
	for at in cells.keys():
		if left <= 0.0:
			break
		var inv: Dictionary = cells[at].get("inventory", {})
		var have := float(inv.get(item_name, 0.0))
		if have <= 0.0:
			continue
		var taken := minf(have, left)
		inv[item_name] = have - taken
		left -= taken
	return amount - left


func remove_item(at: Vector2i, item_name: String, amount: float = 1.0) -> float:
	var inv: Dictionary = _cell(at)["inventory"]
	var current := float(inv.get(item_name, 0.0))
	var taken := minf(current, amount)
	inv[item_name] = current - taken
	return taken


## 舱室 flood fill 用：有基架、无墙、无关门、设施可通行。
func is_walkable(at: Vector2i) -> bool:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty() or str(cell["frame"]).is_empty():
		return false
	if not str(cell["wall"]).is_empty():
		return false
	if not str(cell["door"]).is_empty() and not bool(cell["door_open"]):
		return false
	var structure_name := structure_name_at(at)
	if not structure_name.is_empty() and db != null:
		var struct_def := db.get_def(structure_name)
		if struct_def != null and not bool(struct_def.get_field("passable", false)):
			return false
	return true


## 舱室判定用的格：只看围护（基架 / 墙 / 关门），不看设施。
## 家具不可通行但不会把一间舱室切成两间。
func is_room_cell(at: Vector2i) -> bool:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty() or str(cell["frame"]).is_empty():
		return false
	if not str(cell["wall"]).is_empty():
		return false
	if not str(cell["door"]).is_empty() and not bool(cell["door_open"]):
		return false
	return true


## 给 NavGrid 用的格网映射。
func walkable_map() -> Dictionary:
	var result: Dictionary = {}
	for at in cells.keys():
		if is_walkable(at):
			result[at] = "floor"
	return result


func mass_at(at: Vector2i) -> float:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return 0.0
	var mass := 0.0
	for key in ["frame", "floor", "wall", "door", "structure"]:
		var def_name := str(cell[key])
		if def_name.is_empty() or db == null:
			continue
		var def := db.get_def(def_name)
		if def != null:
			mass += float(def.get_field("mass", 0.0))
	var inv: Dictionary = cell["inventory"]
	for item_name in inv.keys():
		mass += float(inv[item_name])  # Demo 期货物权重粗调为 1kg/单位
	return mass


## 回传被摧毁的层名（frame / wall / door / structure），供分裂与跨层伤害使用。
func apply_damage(at: Vector2i, amount: float) -> String:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return ""
	for layer in ["structure", "wall", "door", "frame"]:
		var def_name := str(cell[layer])
		if def_name.is_empty():
			continue
		var remaining := float(cell["hp"].get(layer, _max_hp(def_name))) - amount
		if remaining <= 0.0:
			cell["hp"].erase(layer)
			cell[layer] = ""
			return layer
		cell["hp"][layer] = remaining
		return ""
	return ""


## 基架连通块（M3.5 分裂的数据基础）。
func frame_components() -> Array:
	var seeds: Array = []
	for at in cells.keys():
		if not str(cells[at]["frame"]).is_empty():
			seeds.append(at)
	var can_enter := func(at: Vector2i) -> bool:
		return cells.has(at) and not str(cells[at]["frame"]).is_empty()
	return GridFlood.components(seeds, can_enter)


func _cell(at: Vector2i) -> Dictionary:
	if not cells.has(at):
		cells[at] = {
			"frame": "", "floor": "", "wall": "", "door": "",
			"door_open": false, "structure": "", "hp": {}, "inventory": {},
			"structure_origin": Vector2i(-1, -1), "structure_size": Vector2i.ONE,
			"structure_cells": [], "structure_rot": 0,
			"fire": false, "breached": false
		}
	return cells[at]


func _max_hp(def_name: String) -> float:
	if db == null:
		return 1.0
	var def := db.get_def(def_name)
	return 1.0 if def == null else float(def.get_field("hp", 1.0))


# ---------- 火与破舱（第 6 阶段） ----------

## 指定层的当前耐久比例 0–1；层不存在返回 0。
func hp_ratio(at: Vector2i, layer: String) -> float:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return 0.0
	var name := str(cell.get(layer, ""))
	if name.is_empty():
		return 0.0
	var max_hp := _max_hp(name)
	if max_hp <= 0.0:
		return 0.0
	return clampf(float((cell["hp"] as Dictionary).get(layer, max_hp)) / max_hp, 0.0, 1.0)


func set_fire(at: Vector2i, layer: String) -> void:
	var cell: Dictionary = _cell(at)
	cell["fire"] = not layer.is_empty()
	cell["fire_layer"] = layer


func is_fire(at: Vector2i) -> bool:
	var cell: Dictionary = cells.get(at, {})
	return not cell.is_empty() and bool(cell.get("fire", false))


func fire_layer(at: Vector2i) -> String:
	var cell: Dictionary = cells.get(at, {})
	return "" if cell.is_empty() else str(cell.get("fire_layer", ""))


func extinguish(at: Vector2i) -> void:
	set_fire(at, "")


func fire_cells() -> Array:
	var out: Array = []
	for at in cells.keys():
		if bool((cells[at] as Dictionary).get("fire", false)):
			out.append(at)
	return out


func clear_all_fires() -> void:
	for at in cells.keys():
		var cell: Dictionary = cells[at]
		cell["fire"] = false
		cell["fire_layer"] = ""


## 破舱标记留在格上：舱室重算后按格坐标迁移，不随 room index 失效。
func mark_breach(at: Vector2i) -> void:
	var cell: Dictionary = _cell(at)
	cell["breached"] = true
	cell["fire"] = false
	cell["fire_layer"] = ""


func is_breached(at: Vector2i) -> bool:
	var cell: Dictionary = cells.get(at, {})
	return not cell.is_empty() and bool(cell.get("breached", false))


func breached_cells() -> Array:
	var out: Array = []
	for at in cells.keys():
		if bool((cells[at] as Dictionary).get("breached", false)):
			out.append(at)
	return out


## 火对指定层扣耐久。设施归零 → 焚毁并返回 "structure:名字"；
## 墙/门/基架归零 → 保留层名（几何不变）并标记破舱，返回 "breach"。
## 只打指定层，避免 apply_damage 逐层下探把基架一起清掉。
func heat_damage(at: Vector2i, amount: float, layer: String) -> String:
	var cell: Dictionary = cells.get(at, {})
	if cell.is_empty():
		return ""
	var name := str(cell.get(layer, ""))
	if name.is_empty():
		return ""
	var def := db.get_def(name) if db != null else null
	if def == null or not bool(def.get_field("flammable", false)):
		return ""
	var hp: Dictionary = cell["hp"]
	var remaining := float(hp.get(layer, _max_hp(name))) - amount
	if remaining > 0.0:
		hp[layer] = remaining
		return ""
	hp[layer] = 0.0
	if layer == "structure":
		set_structure(at, "", true)
		cell["fire"] = false
		cell["fire_layer"] = ""
		return "structure:" + name
	cell["breached"] = true
	cell["fire"] = false
	cell["fire_layer"] = ""
	return "breach"
