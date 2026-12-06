## RingCosmo · 基架 31 变体拼接预览（开发用）
## 用一张手摆的基架地图，让 ShipView 跑真实选块逻辑，检查 edge/corner/tip/corridor/isolated/inner 衔接是否连续。
## 用法：godot --path . res://scenes/frame_preview.tscn [-- --shot out.png]
extends Node2D
class_name FramePreview

const SCALE := 5.0
const ORIGIN := Vector2(80.0, 170.0)

## '#' = 基架 + 地板；'.' = 空。刻意包含大块、凹角、走廊、孤岛、端头、环形
const MAP: Array[String] = [
	"....####........",
	"....####........",
	"..#########.....",
	"..###...###.....",
	"..###.#.###.....",
	"..#########.....",
	"......###.......",
	"......###.#.....",
]

var db: DefDatabase = null
var grid: FrameGrid = null
var view: ShipView = null
var counts: Dictionary = {}


func _ready() -> void:
	get_window().content_scale_factor = 1.0
	db = DefDatabase.new()
	if not db.load_all():
		push_error("[FramePreview] Def 加载失败")
		return
	grid = FrameGrid.new(Vector2i(MAP[0].length(), MAP.size()), db)
	for y in range(MAP.size()):
		var row := MAP[y]
		for x in range(row.length()):
			if row.substr(x, 1) == "#":
				grid.set_frame(Vector2i(x, y))
				grid.set_floor(Vector2i(x, y))
	view = ShipView.new()
	view.position = ORIGIN
	view.scale = Vector2(SCALE, SCALE)
	add_child(view)
	view.bind(grid, null)
	_report()


## 统计每种 tile 被用到的次数，顺带确认没有回退到 base
func _report() -> void:
	for at in grid.cells.keys():
		if str(grid.cells[at].get("frame", "")).is_empty():
			continue
		var tile_name := view._frame_tile_name(at)
		counts[tile_name] = int(counts.get(tile_name, 0)) + 1
	var keys := counts.keys()
	keys.sort()
	var parts := PackedStringArray()
	for key in keys:
		parts.append("%s×%d" % [key, counts[key]])
	print("[FramePreview] 用到 %d 种基架 tile：%s" % [keys.size(), ", ".join(parts)])


func _draw() -> void:
	draw_rect(Rect2(-4000, -4000, 8000, 8000), Color(0.055, 0.068, 0.092))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(ORIGIN.x, 84.0), "RingCosmo · 基架 31 变体拼接检查",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.88, 0.93, 1.0))
	draw_string(font, Vector2(ORIGIN.x, 112.0),
		"放大 %.1f 倍；每格按四邻+四斜角选块（规则同 tools/autotile.py）" % SCALE,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.64, 0.76))
	var cell_px := FrameGrid.CELL_SIZE * SCALE
	var legend_y := ORIGIN.y + MAP.size() * cell_px + 28.0
	var keys := counts.keys()
	keys.sort()
	var line := ""
	for key in keys:
		line += "%s ×%d    " % [key, counts[key]]
	draw_string(font, Vector2(ORIGIN.x, legend_y), line,
		HORIZONTAL_ALIGNMENT_LEFT, 1500, 13, Color(0.72, 0.80, 0.90))
