## Ring Cosmo · 左上资源计数竖列（抄 RimWorld ResourceCounter）
## 每行一个小图标 + 名称 + 数字，取自 FrameGrid.total_items() 的全船总量。
## 显示哪些物资、什么颜色、什么顺序全部由 `ItemDef` 驱动（defs/items/items.json）。
## 数字变化时才 queue_redraw，不每帧刷。图标用纯色几何占位（demo 无美术资源）。
extends Control
class_name ResourceColumn

const X := 8.0
const Y := 8.0
const ROW_H := 30.0
const ICON_W := 22.0
const WIDTH := 92.0

const COLOR_TEXT := Color(0.88, 0.93, 0.99, 1.0)
const COLOR_BG := Color(0.06, 0.085, 0.12, 0.80)
const FALLBACK_COLOR := Color(0.62, 0.66, 0.70, 1.0)

var grid: FrameGrid = null
var db: DefDatabase = null
var font: Font = null
var font_size := 14
## 每行：{key, label, color}，由 ItemDef 按 order 展开
var _rows: Array = []
var _last: Dictionary = {}


func setup(target_grid: FrameGrid, database: DefDatabase, ui_font: Font = null) -> void:
	grid = target_grid
	db = database
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(X, Y)
	_build_rows()
	size = Vector2(WIDTH, float(maxi(1, _rows.size())) * ROW_H)
	refresh()


## 从 Def 里取物资清单，按 order 升序
func _build_rows() -> void:
	_rows.clear()
	if db == null:
		return
	var entries: Array = []
	for entry in db.get_by_type("ItemDef"):
		var def := db.get_def(str(entry))
		if def == null:
			continue
		entries.append(def)
	entries.sort_custom(func(a: RingDef, b: RingDef) -> bool:
		var oa := float(a.get_field("order", 100.0))
		var ob := float(b.get_field("order", 100.0))
		if not is_equal_approx(oa, ob):
			return oa < ob
		return a.def_name < b.def_name)
	for def: RingDef in entries:
		_rows.append({
			"key": def.def_name,
			"label": Loc.def_label(def.def_name, db),
			"color": _parse_color(str(def.get_field("color", ""))),
		})


func _parse_color(raw: String) -> Color:
	if raw.is_empty():
		return FALLBACK_COLOR
	return Color.html(raw)


func refresh() -> void:
	if grid == null:
		return
	var changed := false
	for entry in _rows:
		var key := str(entry["key"])
		var amount := int(grid.total_items(key))
		if int(_last.get(key, -1)) != amount:
			_last[key] = amount
			changed = true
	if changed:
		queue_redraw()


func _draw() -> void:
	var font_res := font if font != null else ThemeDB.fallback_font
	for i in range(_rows.size()):
		var entry: Dictionary = _rows[i]
		var y := float(i) * ROW_H
		draw_rect(Rect2(0, y, ICON_W, ROW_H - 4), COLOR_BG, true)
		draw_rect(Rect2(3, y + 4, ICON_W - 6, ROW_H - 12),
			entry.get("color", FALLBACK_COLOR), true)
		draw_string(font_res, Vector2(ICON_W + 6, y + ROW_H - 10),
			"%s %d" % [str(entry["label"]), int(_last.get(str(entry["key"]), 0))],
			HORIZONTAL_ALIGNMENT_LEFT, WIDTH - ICON_W - 6, font_size, COLOR_TEXT)
