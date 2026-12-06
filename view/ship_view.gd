## Ring Cosmo · 船体视图（基架 31 变体 + 地板 + 墙/门）
## 基架按「四邻 + 四斜角」选 31 种 tile 之一，选块规则与 tools/autotile.py 逐条对应；
## 地板用 floor_frame_tile.png 铺满，棋盘格镜像让花纹方向交替；
## 墙仍是 RimWorld 式 16 邻接 tile，门是简单长方形。只画数据，不含玩法逻辑。
extends Node2D
class_name ShipView

const CELL_SIZE: float = FrameGrid.CELL_SIZE
const FRAME_DIR := "res://art/frame_edges/"
const FLOOR_PATH := "res://art/floor_frame_tile.png"
## 地板相对格子内缩；基架封边在 256 图上宽 7px，折合世界 0.875px，因此留 1px 就能露出来
const FLOOR_INSET := 1.0
## 门贴图里门板的实际子区（64x64 中实测）
const DOOR_SRC := Rect2(10.0, 18.0, 44.0, 28.0)
## 开启态两扇各自回缩：各占 31% 格宽，分别贴到两侧墙根，不从中间悬空
const DOOR_SRC_LEFT := Rect2(10.0, 18.0, 22.0, 28.0)
const DOOR_SRC_RIGHT := Rect2(32.0, 18.0, 22.0, 28.0)
const DOOR_LEAF := 0.31
const DOOR_CLOSED := Color(0.90, 0.35, 0.30)
## 结构占位墨色
const STRUCT_INK := Color(0.05, 0.05, 0.06)

## 与 art/frame_edges/ 一一对应（base 1 + 直边 4 + 外角 4 + 端头 4 + 通道 2 + 孤立 1 + 内角 15）
const FRAME_TILES: Array[String] = [
	"base", "isolated", "corridor_h", "corridor_v",
	"edge_n", "edge_e", "edge_s", "edge_w",
	"corner_ne", "corner_se", "corner_sw", "corner_nw",
	"tip_n", "tip_e", "tip_s", "tip_w",
	"inner_NE", "inner_SE", "inner_SW", "inner_NW",
	"inner_NE_SE", "inner_NE_SW", "inner_NE_NW", "inner_SE_SW", "inner_SE_NW", "inner_SW_NW",
	"inner_NE_SE_SW", "inner_NE_SE_NW", "inner_NE_SW_NW", "inner_SE_SW_NW",
	"inner_NE_SE_SW_NW",
]

var grid: FrameGrid = null
var rooms: RoomDetector = null
var build_queue: BuildQueue = null
var wall_textures: Dictionary = {}
var frame_textures: Dictionary = {}
var floor_texture: Texture2D = null
var door_texture: Texture2D = null

## 施工中脚手架配色：边框土黄、已完工比例覆盖青色。
const SCAFFOLD_EDGE := Color(0.72, 0.55, 0.18, 0.9)
const SCAFFOLD_DONE := Color(0.24, 0.66, 0.52, 0.55)
const SCAFFOLD_BG := Color(0.10, 0.12, 0.10, 0.35)


func bind(target_grid: FrameGrid, detector: RoomDetector) -> void:
	grid = target_grid
	rooms = detector
	_load_textures()
	queue_redraw()


func bind_build_queue(queue: BuildQueue) -> void:
	build_queue = queue
	queue_redraw()


func _load_textures() -> void:
	for mask in range(16):
		wall_textures[mask] = load("res://art/placeholders/wall/mask_%d.png" % mask) as Texture2D
	door_texture = load("res://art/placeholders/door.png") as Texture2D
	floor_texture = load(FLOOR_PATH) as Texture2D
	for tile_name in FRAME_TILES:
		var tex := load(FRAME_DIR + tile_name + ".png") as Texture2D
		if tex == null:
			push_error("[ShipView] 基架 tile 缺失：%s" % tile_name)
			continue
		frame_textures[tile_name] = tex


func _draw() -> void:
	if grid == null:
		return
	var cell_size := FrameGrid.CELL_SIZE
	for at in grid.cells.keys():
		var cell: Dictionary = grid.cells[at]
		var origin := Vector2(at) * cell_size
		var rect := Rect2(origin, Vector2(cell_size, cell_size))
		# 1) 基架：31 变体，自带封边
		if not str(cell["frame"]).is_empty():
			var frame_tex: Texture2D = frame_textures.get(_frame_tile_name(at))
			if frame_tex != null:
				draw_texture_rect(frame_tex, rect, false)
		# 2) 地板：内缩 1px 让基架封边露出，棋盘格水平镜像让花纹方向交替
		if not str(cell["floor"]).is_empty() and floor_texture != null:
			_draw_floor(rect.grow(-FLOOR_INSET), at)
		# 3) 墙：16 邻接
		if not str(cell["wall"]).is_empty():
			var tex: Texture2D = wall_textures.get(_wall_mask(at))
			if tex != null:
				draw_texture_rect(tex, rect, false)
		# 4) 门：方向由两侧的墙自动决定；关闭时两端顶到墙上
		if not str(cell["door"]).is_empty() and door_texture != null:
			_draw_door(rect, at, bool(cell["door_open"]))

	# 5) 设施第二趟：多格设施会跨到邻格，必须等所有格的地面/墙/门都铺完再画，
	#    否则床的第二格地板会把床的下半截盖掉（逐格单趟时踩过这个坑）。
	for at in grid.cells.keys():
		var c: Dictionary = grid.cells[at]
		if str(c["structure"]).is_empty():
			continue
		_draw_structure(at, c)

	# 6) 施工中的任务：第三趟画脚手架 + 进度，盖在设施层之上。
	if build_queue != null:
		_draw_scaffolds()


## 施工脚手架：每个待建 job 按形状格画边框，底部按进度百分比填青色。
func _draw_scaffolds() -> void:
	var cs := FrameGrid.CELL_SIZE
	for job in build_queue.jobs:
		var state := str(job.get("state", ""))
		if state != BuildQueue.STATE_MOVING and state != BuildQueue.STATE_WORKING:
			continue
		var ratio := clampf(float(job.get("work_done", 0.0)) /
			maxf(1.0, float(job.get("work_total", 1.0))), 0.0, 1.0)
		var cells: Array = job.get("cells", [])
		for cell in cells:
			var base := Vector2(cell as Vector2i) * cs
			var box := Rect2(base.x + 3.0, base.y + 3.0, cs - 6.0, cs - 6.0)
			draw_rect(box, SCAFFOLD_BG, true)
			draw_rect(box, SCAFFOLD_EDGE, false, 1.5)
			var fill := Rect2(box.position.x, box.end.y - 4.0, box.size.x * ratio, 3.0)
			draw_rect(fill, SCAFFOLD_DONE, true)


## 地板按格铺满；相邻格水平镜像，避免每格完全复读同一花纹
func _draw_floor(rect: Rect2, at: Vector2i) -> void:
	if ((at.x + at.y) & 1) == 0:
		draw_texture_rect(floor_texture, rect, false)
		return
	var size := floor_texture.get_size()
	# 负宽度 region = 水平翻转，省一张镜像贴图
	draw_texture_rect_region(floor_texture, rect, Rect2(size.x, 0.0, -size.x, size.y))


## 基架选块：规则与 tools/autotile.py::select_frame_tile 一致（含 inner 15 种）
func _frame_tile_name(at: Vector2i) -> String:
	var n := _has_frame(at + Vector2i(0, -1))
	var e := _has_frame(at + Vector2i(1, 0))
	var s := _has_frame(at + Vector2i(0, 1))
	var w := _has_frame(at + Vector2i(-1, 0))
	var sealed: Array[String] = []
	if not n:
		sealed.append("N")
	if not e:
		sealed.append("E")
	if not s:
		sealed.append("S")
	if not w:
		sealed.append("W")

	# 四邻全通 → 看斜角缺失（内凹角）
	if sealed.is_empty():
		var missing := PackedStringArray()
		if not _has_frame(at + Vector2i(1, -1)):
			missing.append("NE")
		if not _has_frame(at + Vector2i(1, 1)):
			missing.append("SE")
		if not _has_frame(at + Vector2i(-1, 1)):
			missing.append("SW")
		if not _has_frame(at + Vector2i(-1, -1)):
			missing.append("NW")
		if missing.is_empty():
			return "base"
		return "inner_" + "_".join(missing)

	match sealed.size():
		4:
			return "isolated"
		3:
			for dir in ["N", "E", "S", "W"]:
				if not sealed.has(dir):
					return "tip_" + dir.to_lower()
		2:
			if sealed.has("N") and sealed.has("S"):
				return "corridor_h"
			if sealed.has("E") and sealed.has("W"):
				return "corridor_v"
			if sealed.has("N") and sealed.has("E"):
				return "corner_ne"
			if sealed.has("S") and sealed.has("E"):
				return "corner_se"
			if sealed.has("S") and sealed.has("W"):
				return "corner_sw"
			if sealed.has("N") and sealed.has("W"):
				return "corner_nw"
		1:
			return "edge_" + sealed[0].to_lower()
	return "base"


## 门：方向由相邻墙决定。贴图 64x64 里门板只占 x10..53 / y18..45，
## 按该子区拉伸：关闭时铺满整格两端顶到墙；开启时拆成两扇各自回缩到墙根。
func _draw_door(rect: Rect2, at: Vector2i, is_open: bool) -> void:
	var vertical := _door_vertical(at)
	var cs := rect.size.x
	var thick := cs * (DOOR_SRC.size.y / 64.0)
	var center := rect.position + rect.size * 0.5
	# 统一在门心建局部坐标系：长轴为 x，竖门整体旋转 90°
	draw_set_transform(center, PI * 0.5 if vertical else 0.0, Vector2.ONE)
	if is_open:
		var leaf := cs * DOOR_LEAF
		var offset := (cs - leaf) * 0.5
		_door_slab(-offset, leaf, thick, DOOR_SRC_LEFT)
		_door_slab(offset, leaf, thick, DOOR_SRC_RIGHT)
	else:
		_door_slab(0.0, cs, thick, DOOR_SRC)
		# 锁闭：沿门板长边压一道红线，内缩 2px 落在门板上，不压到地板
		draw_rect(Rect2(-cs * 0.5 + 2.0, -thick * 0.5 + 1.5, cs - 4.0, 2.0), DOOR_CLOSED)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 画一片门扇：offset 为沿长轴的偏移，span 为片长。
func _door_slab(offset: float, span: float, thick: float, src: Rect2) -> void:
	draw_texture_rect_region(door_texture,
		Rect2(offset - span * 0.5, -thick * 0.5, span, thick), src)


## 竖门判定：上下有墙而左右没有 → 竖门；左右有墙而上下没有 → 横门。
func _door_vertical(at: Vector2i) -> bool:
	var n := _is_wall_like(at + Vector2i(0, -1))
	var s := _is_wall_like(at + Vector2i(0, 1))
	var e := _is_wall_like(at + Vector2i(1, 0))
	var w := _is_wall_like(at + Vector2i(-1, 0))
	if (n or s) and not (e or w):
		return true
	if (e or w) and not (n or s):
		return false
	return n and s and not (e and w)


func _is_wall_like(at: Vector2i) -> bool:
	var cell: Dictionary = grid.get_cell(at)
	if cell.is_empty():
		return false
	return not str(cell.get("wall", "")).is_empty() or not str(cell.get("door", "")).is_empty()


## 结构占位：按形状逐格填斜线，只在形状外沿描边。
## 内缩只做在「没有同形状邻居」的那一侧，否则两块之间会裂出一道缝。
func _draw_structure(at: Vector2i, cell: Dictionary) -> void:
	var cs := FrameGrid.CELL_SIZE
	var offsets: Array = cell.get("structure_cells", [])
	if offsets.is_empty():
		offsets = [Vector2i.ZERO]
	var inside := {}
	for offset in offsets:
		inside[offset as Vector2i] = true
	var inset := cs * 0.14
	for offset in offsets:
		var base := Vector2(at + (offset as Vector2i)) * cs
		var left := 0.0 if inside.has(offset + Vector2i(-1, 0)) else inset
		var right := 0.0 if inside.has(offset + Vector2i(1, 0)) else inset
		var top := 0.0 if inside.has(offset + Vector2i(0, -1)) else inset
		var bottom := 0.0 if inside.has(offset + Vector2i(0, 1)) else inset
		var box := Rect2(base.x + left, base.y + top,
			cs - left - right, cs - top - bottom)
		_draw_hatch(box, cs * 0.13, STRUCT_INK, 1.0)
		# 外沿描边：只画没有邻居的那几条边
		if left > 0.0:
			draw_line(Vector2(box.position.x, box.position.y), Vector2(box.position.x, box.end.y), STRUCT_INK, 2.0)
		if right > 0.0:
			draw_line(Vector2(box.end.x, box.position.y), Vector2(box.end.x, box.end.y), STRUCT_INK, 2.0)
		if top > 0.0:
			draw_line(Vector2(box.position.x, box.position.y), Vector2(box.end.x, box.position.y), STRUCT_INK, 2.0)
		if bottom > 0.0:
			draw_line(Vector2(box.position.x, box.end.y), Vector2(box.end.x, box.end.y), STRUCT_INK, 2.0)


## 在矩形内画「\」方向的斜线；线为 y = x + b，按 b 步进，逐条裁到矩形里。
func _draw_hatch(box: Rect2, spacing: float, color: Color, width: float) -> void:
	if spacing <= 0.0:
		return
	var b := box.position.y - box.end.x
	var b_last := box.end.y - box.position.x
	# 吸附到全局网格相位：相邻格各自的斜线落在同一条线上，拼起来不断
	b = snapped(b, spacing)
	if b < box.position.y - box.end.x:
		b += spacing
	while b <= b_last:
		var x0 := maxf(box.position.x, box.position.y - b)
		var x1 := minf(box.end.x, box.end.y - b)
		if x0 < x1:
			draw_line(Vector2(x0, x0 + b), Vector2(x1, x1 + b), color, width)
		b += spacing


func _has_frame(at: Vector2i) -> bool:
	var cell: Dictionary = grid.get_cell(at)
	if cell.is_empty():
		return false
	return not str(cell.get("frame", "")).is_empty()


## 墙与墙/门相邻视为连接（RimWorld 式）；N=1 E=2 S=4 W=8。
func _wall_mask(at: Vector2i) -> int:
	var mask := 0
	var neighbors := {
		Vector2i(0, -1): 1, Vector2i(1, 0): 2,
		Vector2i(0, 1): 4, Vector2i(-1, 0): 8
	}
	for offset in neighbors.keys():
		var other: Dictionary = grid.get_cell(at + offset)
		if other.is_empty():
			continue
		var has_wall := not str(other.get("wall", "")).is_empty()
		var has_door := not str(other.get("door", "")).is_empty()
		if has_wall or has_door:
			mask |= int(neighbors[offset])
	return mask
