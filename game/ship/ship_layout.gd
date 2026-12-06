## Ring Cosmo · 舰船布局生成（预设舱室 + 敌舰）
##
## 结构自船头到船尾：驾驶室（整宽）→ 横向隔墙（中央开门）→ 两侧舱室 + 中央舰桥走廊
## → 横向隔墙（中央开门）→ 动力室（整宽）。最外一圈墙，船头船尾各收两行形成斜面。
##
## 舰桥只做一条直线走廊（RimWorld 的 connectivityRule = "bridge"），舱室全部挂在两侧，
## 相邻舱室共用一道墙；舱室之间不重叠由「槽位切分 + 共用墙行」保证。
##
## 本类只产出纯数据（与 FrameGrid 同层，均为 RefCounted）；落地由 apply_to(grid) 完成。
## 〔关联导览〕读取 → ShipGenRuleDef / room_presets.json；选项 seed、size_jitter、randomize_rooms、all_rooms
## 产出 → 纯数据 rooms / walls / doors / fixtures；apply_to(grid) 落地到 FrameGrid
## 调用方 → GameScreen._build_world（玩家舰）、敌舰生成、tools/ship_preview.gd
## 扩展点 → size_jitter 抖动尺寸、_split_heights 抖动槽高、randomize_rooms 换舱序；同种子可复现
extends RefCounted
class_name ShipLayout

## 小船也要塞下驾驶室 + 3 行动力室，13×16 会让引擎无处安放
const SIZE_SMALL := Vector2i(15, 20)
const SIZE_MEDIUM := Vector2i(17, 20)
const SIZE_LARGE := Vector2i(21, 24)
## 财富分档：低于下限用 small，低于上限用 medium，其余 large
const WEALTH_SMALL_MAX := 60.0
const WEALTH_MEDIUM_MAX := 140.0
## 船头/船尾收边：端行收 cap，之后每行少收 1 格，逐级过渡到 1 格。
## 每行只差 1 格 → 轮廓是细台阶，远看即斜边（飞船舷形）。
## cap 随船宽缩放：窄船只收 3 格，否则动力室会被削到放不下引擎。
const CAP_MIN := 3
const CAP_MAX := 6
## 中部两侧的槽位高度下限（含共用墙之间的净高）
const MIN_SLOT_HEIGHT := 3
## 每侧最多几个槽位
const MAX_SLOTS_PER_SIDE := 4
## 整宽舱室固定占几行
const FULL_WIDTH_HEIGHT := 2

var size: Vector2i = SIZE_MEDIUM
var bridge_column: int = 0
var scale_name: String = "medium"
var wealth: float = 0.0
var seed_value: int = 0
## [{def_name, function, rect, ship_spine, full_width, fixtures}]
var rooms: Array = []
var hull: Dictionary = {}
var walls: Dictionary = {}
var doors: Array[Vector2i] = []
## 因高度不足没排进去的预设
var skipped: Array[String] = []
## 设施摆放结果
var placed_count: int = 0
var missed_count: int = 0
## 没摆进去的设施（房间名 + 设施名）
var missed: Array[String] = []

var db: DefDatabase = null
var rng := RandomNumberGenerator.new()


# ---------- 入口 ----------

static func generate(database: DefDatabase, opts: Dictionary = {}) -> ShipLayout:
	var layout := ShipLayout.new()
	layout.run(database, opts)
	return layout


## 按 ShipGenRuleDef 生成敌舰：scale 定尺寸，requiredRooms 强制包含，其余按财富放开。
static func for_rule(database: DefDatabase, rule_name: String, seed_value: int = 0) -> ShipLayout:
	var opts := {"seed": seed_value}
	var rule := database.get_def(rule_name) if database != null else null
	if rule != null:
		opts["scale"] = str(rule.get_field("scale", "medium"))
		opts["required"] = rule.get_field("requiredRooms", [])
		var base := float(rule.get_field("wealthBase", 0.0))
		opts["wealth"] = base if base > 0.0 else wealth_for_scale(opts["scale"])
	return generate(database, opts)


static func wealth_for_scale(scale: String) -> float:
	match scale:
		"small":
			return 40.0
		"large":
			return 160.0
		_:
			return 90.0


static func size_for_scale(scale: String) -> Vector2i:
	match scale:
		"small":
			return SIZE_SMALL
		"large":
			return SIZE_LARGE
		_:
			return SIZE_MEDIUM


func run(database: DefDatabase, opts: Dictionary = {}) -> void:
	db = database
	seed_value = int(opts.get("seed", 0))
	rng.seed = seed_value
	wealth = float(opts.get("wealth", 0.0))
	scale_name = str(opts.get("scale", ""))
	if scale_name.is_empty():
		scale_name = scale_for_wealth(wealth)
	size = Vector2i(int(opts.get("width", 0)), int(opts.get("height", 0)))
	if size.x <= 0 or size.y <= 0:
		size = size_for_scale(scale_name)
		# 船体尺寸随机（显式开启时）：宽度 ±2（基数奇数，±偶数仍为奇数）；
		# 高度只增不减——中部可用行数恰好卡在「3 槽×高3 + 2 道墙 = 11」的下限，
		# 减行会把舱室挤进 skipped，破坏玩家舰「五脏俱全」。
		if bool(opts.get("size_jitter", false)):
			size.x += 2 * rng.randi_range(-1, 1)
			size.y += 2 * rng.randi_range(0, 2)
	# 舰桥居中，横向格数取奇数，两侧槽位才等宽
	if size.x % 2 == 0:
		size.x += 1
	bridge_column = size.x / 2
	_build_hull()
	_layout_rooms(opts)
	_collect_walls()
	_place_doors()


static func scale_for_wealth(value: float) -> String:
	if value < WEALTH_SMALL_MAX:
		return "small"
	if value < WEALTH_MEDIUM_MAX:
		return "medium"
	return "large"


# ---------- 轮廓 ----------

func _build_hull() -> void:
	hull.clear()
	for y in range(size.y):
		var inset := inset_at(y)
		for x in range(inset, size.x - inset):
			hull[Vector2i(x, y)] = true


## 端行收边格数：船越宽收得越多，保证斜边比例相近。
func cap_inset() -> int:
	return clampi(size.x / 4, CAP_MIN, CAP_MAX)


func inset_at(y: int) -> int:
	var last := size.y - 1
	var cap := cap_inset()
	for depth in range(0, 4):
		if y == depth or y == last - depth:
			return maxi(1, cap - depth)
	return 1


func is_hull(at: Vector2i) -> bool:
	return hull.has(at)


# ---------- 舱室 ----------

func _layout_rooms(opts: Dictionary) -> void:
	rooms.clear()
	skipped.clear()
	var presets := _eligible_presets(opts)
	var front_full: Array = []
	var aft_full: Array = []
	var side: Array = []
	for preset in presets:
		if bool(preset.get_field("ship_spine", false)):
			continue
		var tier := str(preset.get_field("tier", "mid"))
		if bool(preset.get_field("fullWidth", false)):
			if tier == "aft":
				aft_full.append(preset)
			else:
				front_full.append(preset)
		else:
			side.append(preset)

	# 纵向分配：端墙 1 + 驾驶室 h + 隔墙 1 + 中部 + 隔墙 1 + 动力室 h + 端墙 1
	var front_h := 0
	if not front_full.is_empty():
		front_h = maxi(1, int((front_full[0] as RingDef).get_field("minHeight", FULL_WIDTH_HEIGHT)))
	var aft_h := 0
	if not aft_full.is_empty():
		aft_h = maxi(1, int((aft_full[0] as RingDef).get_field("minHeight", FULL_WIDTH_HEIGHT)))
	var front_wall_y := 1 + front_h
	var aft_wall_y := size.y - 2 - aft_h
	var mid_start := front_wall_y + 1
	var mid_end := aft_wall_y - 1
	# 舰桥：中央一列，从驾驶室下沿到动力室上沿
	var bridge: RingDef = _bridge_preset(presets)
	if bridge != null:
		# 只取真正的走廊格；上下两条隔墙行留给门
		rooms.append({
			"def_name": bridge.def_name,
			"function": str(bridge.get_field("roomFunction", "Bridge")),
			"rect": Rect2i(bridge_column, mid_start, 1, mid_end - mid_start + 1),
			"rects": [Rect2i(bridge_column, mid_start, 1, mid_end - mid_start + 1)],
			"ship_spine": true,
			"full_width": false,
			"fixtures": [],
		})

	# 整宽舱室：驾驶室在最前，动力室在最后；逐行取内区宽度，形成船头船尾的斜面
	if front_h > 0:
		var rects: Array[Rect2i] = []
		for y in range(1, 1 + front_h):
			var inset := inset_at(y) + 1
			rects.append(Rect2i(inset, y, size.x - inset * 2, 1))
		rooms.append(_room_of_rects(front_full[0], rects, true))
	for i in range(1, front_full.size()):
		skipped.append((front_full[i] as RingDef).def_name)
	if aft_h > 0:
		var rects: Array[Rect2i] = []
		for y in range(size.y - 1 - aft_h, size.y - 1):
			var inset := inset_at(y) + 1
			rects.append(Rect2i(inset, y, size.x - inset * 2, 1))
		rooms.append(_room_of_rects(aft_full[0], rects, true))
	for i in range(1, aft_full.size()):
		skipped.append((aft_full[i] as RingDef).def_name)

	# 侧舱按 tier 排：front → mid → aft。玩家舰可在同 tier 内随机，敌舰仍按 priority。
	if bool(opts.get("randomize_rooms", false)):
		var grouped := {"front": [], "mid": [], "aft": []}
		for preset in side:
			grouped[str(preset.get_field("tier", "mid"))].append(preset)
		side.clear()
		for tier in ["front", "mid", "aft"]:
			var group: Array = grouped[tier]
			for i in range(group.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var tmp: Variant = group[i]
				group[i] = group[j]
				group[j] = tmp
			side.append_array(group)
	else:
		side.sort_custom(_compare_tier)
	var avail := mid_end - mid_start + 1
	var left_list: Array = []
	var right_list: Array = []
	if bool(opts.get("randomize_rooms", false)):
		# 左右随机切分：两侧至少各 1 舱，且不超过可用行数容得下的槽数
		#（k 槽需 4k−1 行），避免把舱室挤进 skipped 破坏「五脏俱全」。
		var max_slots := 1
		while 4 * (max_slots + 1) - 1 <= avail:
			max_slots += 1
		var side_n := side.size()
		var cut_lo := maxi(1, side_n - max_slots)
		var cut_hi := mini(max_slots, side_n - 1)
		if cut_lo > cut_hi:
			left_list = side.duplicate()
		else:
			var cut := rng.randi_range(cut_lo, cut_hi)
			left_list = side.slice(0, cut)
			right_list = side.slice(cut)
	else:
		for i in range(side.size()):
			if i % 2 == 0:
				left_list.append(side[i])
			else:
				right_list.append(side[i])

	_fill_side(left_list, true, mid_start, avail)
	_fill_side(right_list, false, mid_start, avail)


func _fill_side(list: Array, is_left: bool, mid_start: int, avail: int) -> void:
	if list.is_empty():
		return
	var wall_x := bridge_column - 1 if is_left else bridge_column + 1
	var origin_x := 2 if is_left else bridge_column + 2
	var width := (wall_x - origin_x) if is_left else (size.x - 3 - origin_x + 1)
	if width <= 0:
		return
	var count := mini(list.size(), MAX_SLOTS_PER_SIDE)
	var heights: Array[int] = []
	while count > 0:
		heights = _split_heights(avail, count)
		if not heights.is_empty():
			break
		count -= 1
	if heights.is_empty():
		for preset in list:
			skipped.append(preset.def_name)
		return
	for i in range(count):
		rooms.append(_room_of(list[i], Rect2i(origin_x, mid_start, width, heights[i]), false))
		mid_start += heights[i] + 1
	for i in range(count, list.size()):
		skipped.append(list[i].def_name)


func _split_heights(avail: int, count: int) -> Array[int]:
	var out: Array[int] = []
	if count <= 0:
		return out
	var need := count * MIN_SLOT_HEIGHT + (count - 1)
	if avail < need:
		return out
	var total := avail - (count - 1)
	var base := total / count
	var extra := total % count
	for i in range(count):
		out.append(base + (1 if i < extra else 0))
	# 槽高随机：在相邻槽之间搬运若干行（总和不变，每槽不低于下限），
	# 隔墙位置随种子变化；rng 未接种子时（默认 0）结果仍确定可复现。
	# 单槽（count < 2）没有相邻槽可搬，直接原样返回。
	if count < 2:
		return out
	var swaps := rng.randi_range(1, maxi(1, count * 3))
	for s in range(swaps):
		var i := rng.randi_range(0, count - 2)
		if rng.randf() < 0.5:
			if out[i] > MIN_SLOT_HEIGHT:
				out[i] -= 1
				out[i + 1] += 1
		elif out[i + 1] > MIN_SLOT_HEIGHT:
			out[i + 1] -= 1
			out[i] += 1
	return out


func _compare_tier(a: RingDef, b: RingDef) -> bool:
	var ra := _tier_rank(str(a.get_field("tier", "mid")))
	var rb := _tier_rank(str(b.get_field("tier", "mid")))
	if ra != rb:
		return ra < rb
	return float(a.get_field("priority", 100)) < float(b.get_field("priority", 100))


func _tier_rank(tier: String) -> int:
	match tier:
		"front":
			return 0
		"aft":
			return 2
		_:
			return 1


func _room_of(preset: RingDef, rect: Rect2i, full_width: bool) -> Dictionary:
	return _room_of_rects(preset, [rect], full_width)


## 整宽舱室逐行给一个矩形（宽度随轮廓变化），这里取「最窄行的宽度」并统一左边界，
## 得到一个规则矩形；宽度差出来的格自然成为墙，于是轮廓有台阶而内部仍然方正。
func _room_of_rects(preset: RingDef, rects: Array[Rect2i], full_width: bool) -> Dictionary:
	var main := rects[0]
	if rects.size() > 1:
		var narrow := rects[0].size.x
		var left := rects[0].position.x
		var top := rects[0].position.y
		for rect in rects:
			narrow = mini(narrow, rect.size.x)
			left = maxi(left, rect.position.x)
			top = mini(top, rect.position.y)
		main = Rect2i(left, top, narrow, rects.size())
	rects = [main]
	return {
		"def_name": preset.def_name,
		"function": str(preset.get_field("roomFunction", "")),
		"rect": main,
		"rects": rects,
		"fixture_rect": _fixture_rect(rects),
		"ship_spine": false,
		"full_width": full_width,
		"fixtures": preset.get_field("fixtures", []),
	}


## 设施区：取「最宽的那几行」（宽度不低于最大值 2 格）的交集。
## 梯形舱室逐行宽度不同，设施只落在最宽处，才不会跨到窄行里错位。
func _fixture_rect(rects: Array[Rect2i]) -> Rect2i:
	if rects.is_empty():
		return Rect2i()
	if rects.size() == 1:
		return rects[0]
	var widest := 0
	for rect in rects:
		widest = maxi(widest, rect.size.x)
	var left := -1
	var right := -1
	var top := -1
	var bottom := -1
	for rect in rects:
		if rect.size.x < widest - 2:
			continue
		left = rect.position.x if left < 0 else maxi(left, rect.position.x)
		var r := rect.end.x - 1
		right = r if right < 0 else mini(right, r)
		top = rect.position.y if top < 0 else mini(top, rect.position.y)
		bottom = rect.end.y - 1 if bottom < 0 else maxi(bottom, rect.end.y - 1)
	if left < 0 or right < left:
		return rects[0]
	return Rect2i(left, top, right - left + 1, bottom - top + 1)


func _bridge_preset(presets: Array) -> RingDef:
	for preset in presets:
		if bool(preset.get_field("ship_spine", false)):
			return preset
	return null


## 敌方：alwaysRequired 必出、requiredRooms 强制包含、其余按 wealthThreshold 放开。
## 玩家船传 all_rooms = true 即全开。
func _eligible_presets(opts: Dictionary) -> Array:
	var out: Array = []
	if db == null:
		return out
	var all_rooms := bool(opts.get("all_rooms", false))
	var required: Array = opts.get("required", [])
	for name in db.get_by_type("RoomPresetDef"):
		var preset := db.get_def(str(name))
		if preset == null:
			continue
		var func_name := str(preset.get_field("roomFunction", ""))
		if all_rooms:
			out.append(preset)
			continue
		if bool(preset.get_field("alwaysRequired", false)):
			out.append(preset)
			continue
		if required.has(func_name):
			out.append(preset)
			continue
		if wealth >= float(preset.get_field("wealthThreshold", 0.0)):
			out.append(preset)
	return out


# ---------- 墙与门 ----------

func _collect_walls() -> void:
	walls.clear()
	for at in hull.keys():
		if _in_any_room(at):
			continue
		walls[at] = true


func _in_any_room(at: Vector2i) -> bool:
	for room in rooms:
		for rect in room["rects"]:
			if (rect as Rect2i).has_point(at):
				return true
	return false


func _place_doors() -> void:
	doors.clear()
	_add_door(Vector2i(bridge_column, _front_wall_y()))
	_add_door(Vector2i(bridge_column, _aft_wall_y()))
	for room in rooms:
		if bool(room["ship_spine"]) or bool(room["full_width"]):
			continue
		var rect: Rect2i = room["rect"]
		var wall_x := rect.end.x if rect.position.x < bridge_column else rect.position.x - 1
		var wall_at := Vector2i(wall_x, rect.position.y + rect.size.y / 2)
		if not walls.has(wall_at):
			continue
		_add_door(wall_at)


## 驾驶室与中部之间的隔墙行、动力室与中部之间的隔墙行。
func _front_wall_y() -> int:
	for room in rooms:
		if bool(room["full_width"]) and (room["rect"] as Rect2i).position.y < size.y / 2:
			return (room["rect"] as Rect2i).end.y
	return 3


func _aft_wall_y() -> int:
	for room in rooms:
		if bool(room["full_width"]) and (room["rect"] as Rect2i).position.y > size.y / 2:
			return (room["rect"] as Rect2i).position.y - 1
	return size.y - 4


## 舱室的所有矩形（单 rect 舱室退化成一项）。
func rects_of(room: Dictionary) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for rect in room["rects"]:
		out.append(rect as Rect2i)
	return out


func _add_door(at: Vector2i) -> void:
	if not walls.has(at):
		return
	walls.erase(at)
	doors.append(at)


# ---------- 落地 ----------

## 写进 FrameGrid：所有船体格铺基架与地板 → 墙 → 门 → 舱内设施。
func apply_to(grid: FrameGrid) -> Dictionary:
	placed_count = 0
	missed_count = 0
	missed.clear()
	for at in hull.keys():
		grid.set_frame(at)
		grid.set_floor(at)
	for at in walls.keys():
		grid.set_wall(at)
	for at in doors:
		grid.set_wall(at, "", true)
		grid.set_door(at, "BulkheadDoor", true)
	for room in rooms:
		if bool(room["ship_spine"]):
			continue
		var rects := rects_of(room)
		var fixture_rect: Rect2i = room.get("fixture_rect", room["rect"])
		var door_cell := _door_of(rects)
		for entry in room["fixtures"]:
			if not (entry is Dictionary):
				continue
			var def_name := str((entry as Dictionary).get("def", ""))
			var count := int((entry as Dictionary).get("count", 1))
			var rotation := int((entry as Dictionary).get("rotation", 0))
			if def_name.is_empty():
				continue
			for i in range(count):
				if _try_place(grid, rects, fixture_rect, door_cell, def_name, rotation):
					placed_count += 1
				else:
					missed_count += 1
					missed.append("%s:%s" % [room["def_name"], def_name])
	return {"placed": placed_count, "missed": missed_count}


func _door_of(rects: Array[Rect2i]) -> Vector2i:
	for at in doors:
		for rect in rects:
			for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if rect.has_point(at + offset):
					return at
	return Vector2i(-1, -1)


func _try_place(grid: FrameGrid, rects: Array[Rect2i], area: Rect2i, door_cell: Vector2i, def_name: String, rotation: int) -> bool:
	if grid.db == null or grid.db.get_def(def_name) == null:
		return false
	var shape := grid.shape_of(def_name, rotation)
	# 从设施区中心向外找位：设施落在中间，四周留出走道，不会全挤在左上角
	var center := Vector2(area.position) + Vector2(area.size) * 0.5
	var candidates: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			candidates.append(Vector2i(x, y))
	# 排序：行距中心优先，其次列距中心。
	# 第一件设施落在房间正中，后续沿同一行向两侧展开，不会全挤在左上角。
	var center_y := center.y
	var center_x := center.x
	# 门正对的两三格不放设施，否则一进门就被堵住（舰桥门开在舱室中轴上）
	var axis_x := door_cell.x
	var gate_top := door_cell.y < area.position.y
	var gate_edge := area.position.y if gate_top else area.end.y - 1
	# 单行房间无法避让门口，全降权只会把设施挤到两侧，反而更乱
	var avoid_gate := area.size.y >= 2
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ba := 1 if (avoid_gate and axis_x >= 0 and a.x == axis_x and absi(a.y - gate_edge) <= 1) else 0
		var bb := 1 if (avoid_gate and axis_x >= 0 and b.x == axis_x and absi(b.y - gate_edge) <= 1) else 0
		if ba != bb:
			return ba < bb
		var da := absf(a.y - center_y)
		var db := absf(b.y - center_y)
		if not is_equal_approx(da, db):
			return da < db
		# 行距相同的两行（房间高为偶数时上下对称）先排完上一行再换行，否则设施会换行错开
		if a.y != b.y:
			return a.y < b.y
		var xa := absf(a.x - center_x)
		var xb := absf(b.x - center_x)
		if not is_equal_approx(xa, xb):
			return xa < xb
		return a.x < b.x)
	for origin in candidates:
		if not _shape_inside(shape, origin, area):
			continue
		# 整块形状都不能压住门口通道，只看原点不够（2×2 的设施从旁边起也会盖住门轴）
		if avoid_gate and _covers_gate(shape, origin, axis_x, gate_edge):
			continue
		if not grid.can_place_structure(origin, def_name, rotation):
			continue
		grid.set_structure(origin, def_name, false, rotation)
		if _room_connected(grid, rects, door_cell):
			return true
		grid.set_structure(origin, def_name, true)
	return false


func _in_rects(rects: Array[Rect2i], at: Vector2i) -> bool:
	for rect in rects:
		if rect.has_point(at):
			return true
	return false


func _covers_gate(shape: StructureShape, origin: Vector2i, axis_x: int, gate_edge: int) -> bool:
	for offset in shape.cells:
		var at := origin + (offset as Vector2i)
		if at.x == axis_x and absi(at.y - gate_edge) <= 1:
			return true
	return false


func _union(rects: Array[Rect2i]) -> Rect2i:
	if rects.is_empty():
		return Rect2i()
	var out := rects[0]
	for i in range(1, rects.size()):
		out = out.merge(rects[i])
	return out


## 设施整块必须落在设施区内：梯形舱室的窄行不放设施，避免跨行错位。
func _shape_inside(shape: StructureShape, origin: Vector2i, area: Rect2i) -> bool:
	for offset in shape.cells:
		if not area.has_point(origin + (offset as Vector2i)):
			return false
	return true


## 舱内可走格必须连成一片，且能走到门口；否则设施会把舱室堵死。
func _room_connected(grid: FrameGrid, rects: Array[Rect2i], door_cell: Vector2i) -> bool:
	var walkables: Array[Vector2i] = []
	for rect in rects:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var at := Vector2i(x, y)
				if grid.is_walkable(at):
					walkables.append(at)
	if walkables.size() <= 1:
		return true
	var start := door_cell if door_cell.x >= 0 and grid.is_walkable(door_cell) else walkables[0]
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = current + offset
			if seen.has(next):
				continue
			if next != door_cell and not _in_rects(rects, next):
				continue
			if not grid.is_walkable(next):
				continue
			seen[next] = true
			queue.append(next)
	var reachable := 0
	for at in walkables:
		if seen.has(at):
			reachable += 1
	# 凹形设施（如引擎的缺口）会围出 1 格死角，允许少量不可达格
	return float(reachable) / float(walkables.size()) >= 0.75


# ---------- 查询 ----------

func room_at(at: Vector2i) -> Dictionary:
	for room in rooms:
		for rect in room["rects"]:
			if (rect as Rect2i).has_point(at):
				return room
	return {}


func room_names() -> Array[String]:
	var out: Array[String] = []
	for room in rooms:
		out.append(str(room["def_name"]))
	return out


func function_names() -> Array[String]:
	var out: Array[String] = []
	for room in rooms:
		var func_name := str(room["function"])
		if not func_name.is_empty() and not out.has(func_name):
			out.append(func_name)
	return out


func has_function(func_name: String) -> bool:
	return function_names().has(func_name)


## 外墙缺口的格数；0 表示轮廓封闭。用「船体格的 4 邻域是否所有非船体格都在同一外部连通域」太贵，
## 这里用便宜判据：轮廓每行连续、行间端点差不超过 1（斜面不跳格）。
func is_hull_continuous() -> bool:
	var previous := Vector2i(-1, -1)
	for y in range(size.y):
		var inset := inset_at(y)
		var span := Vector2i(inset, size.x - 1 - inset)
		if span.y < span.x:
			return false
		# 允许相邻行差 2 格（船头船尾的两级台阶）
		if previous.x >= 0 and absi(span.x - previous.x) > 2:
			return false
		previous = span
	return true


# ---------- 调试预览 ----------

## ASCII 图例：船外空格、墙 #、地板 .、设施 $、门 &、乘员 @。
const ASCII_OUTSIDE := " "
const ASCII_WALL := "#"
const ASCII_FLOOR := "."
const ASCII_DOOR := "&"
const ASCII_STRUCTURE := "$"
const ASCII_PAWN := "@"

const ASCII_LEGEND := "图例：空格=船外　#=墙　.=地板　$=设施　&=门　@=乘员"


## 逐格画出船体，便于肉眼查缺口、漏摆、重叠。
## pawns 传 Array[Pawn] 或空数组；同格多人只画一个 @。
func debug_ascii(grid: FrameGrid, pawns: Array = []) -> String:
	var occupied: Dictionary = {}
	for subject in pawns:
		var pawn := subject as Pawn
		if pawn != null:
			occupied[pawn.cell] = true
	var lines := PackedStringArray()
	var header := "    "
	for x in range(size.x):
		header += str(x % 10)
	lines.append(header)
	for y in range(size.y):
		var line := "%2d  " % y
		for x in range(size.x):
			line += _ascii_at(grid, Vector2i(x, y), occupied.has(Vector2i(x, y)))
		lines.append(line)
	return "\n".join(lines)


func _ascii_at(grid: FrameGrid, at: Vector2i, has_pawn: bool) -> String:
	if has_pawn:
		return ASCII_PAWN
	var cell := grid.get_cell(at)
	if cell.is_empty():
		return ASCII_OUTSIDE
	if not str(cell.get("door", "")).is_empty():
		return ASCII_DOOR
	if not str(cell.get("wall", "")).is_empty():
		return ASCII_WALL
	if not str(cell.get("structure", "")).is_empty():
		return ASCII_STRUCTURE
	var origin: Vector2i = cell.get("structure_origin", Vector2i(-1, -1))
	if origin.x >= 0:
		return ASCII_STRUCTURE
	if not str(cell.get("frame", "")).is_empty():
		return ASCII_FLOOR
	return ASCII_OUTSIDE


## 完整调试报告：ASCII 图 + 舱室清单 + 设施统计 + 自检结果。
func debug_report(grid: FrameGrid, pawns: Array = []) -> String:
	var out := PackedStringArray()
	out.append("== 舰船布局 %s %dx%d ==" % [scale_name, size.x, size.y])
	out.append(ASCII_LEGEND)
	out.append(debug_ascii(grid, pawns))
	out.append("")
	out.append("== 舱室 %d 间 ==" % rooms.size())
	out.append("| 序 | 预设 | 功能 | 矩形 (x,y,w,h) | 设施区 | 设施 |")
	out.append("|---|---|---|---|---|---|")
	for i in range(rooms.size()):
		var room: Dictionary = rooms[i]
		var rect: Rect2i = room["rect"]
		var fixtures := PackedStringArray()
		for entry in room["fixtures"]:
			if entry is Dictionary:
				fixtures.append("%s×%d" % [str((entry as Dictionary).get("def", "?")),
					int((entry as Dictionary).get("count", 1))])
		var area: Rect2i = room.get("fixture_rect", rect)
		out.append("| %d | %s%s | %s | (%d,%d,%d,%d) | (%d,%d,%d,%d) | %s |" % [
			i + 1, str(room["def_name"]), "（中央走廊）" if bool(room["ship_spine"]) else "",
			str(room["function"]), rect.position.x, rect.position.y, rect.size.x, rect.size.y,
			area.position.x, area.position.y, area.size.x, area.size.y,
			"、".join(fixtures) if not fixtures.is_empty() else "—"])
	out.append("")
	out.append("== 设施落位 ==")
	out.append("| 设施 | 原点 | 占地 |")
	out.append("|---|---|---|")
	var listed := 0
	for at in grid.cells.keys():
		var cell: Dictionary = grid.cells[at]
		var name := str(cell.get("structure", ""))
		if name.is_empty():
			continue
		var sz: Vector2i = cell.get("structure_size", Vector2i.ONE)
		out.append("| %s | (%d,%d) | %d×%d |" % [name, at.x, at.y, sz.x, sz.y])
		listed += 1
	if listed == 0:
		out.append("| — | — | — |")
	out.append("")
	out.append("== 统计 ==")
	out.append("设施 放置 %d / 未摆 %d%s" % [
		placed_count, missed_count,
		("（%s）" % "、".join(missed)) if not missed.is_empty() else ""])
	out.append("门 %d 扇　墙 %d 格　船体 %d 格　跳过预设 %s" % [
		doors.size(), walls.size(), hull.size(),
		"、".join(skipped) if not skipped.is_empty() else "无"])
	out.append("轮廓连续：%s　舰桥行 %d..%d" % [
		"是" if is_hull_continuous() else "否", bridge_span().x, bridge_span().y])
	return "\n".join(out)


## 舱室内第一个可走格（用于连通性检查）；没有可走格返回 (-1,-1)。
func room_walkable(grid: FrameGrid, room: Dictionary) -> Vector2i:
	for rect in rects_of(room):
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var at := Vector2i(x, y)
				if grid.is_walkable(at):
					return at
	return Vector2i(-1, -1)


func bridge_span() -> Vector2i:
	for room in rooms:
		if bool(room["ship_spine"]):
			var rect: Rect2i = room["rect"]
			return Vector2i(rect.position.y, rect.end.y - 1)
	return Vector2i(-1, -1)
