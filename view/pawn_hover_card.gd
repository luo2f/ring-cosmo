## Ring Cosmo · 小人悬浮卡（抄 RimWorld pawn 悬浮提示）
## 鼠标停在小人身上 0.35 秒弹出：姓名 / 健康 / 心情 / 三条需求 / 当前工作 / 装备。
## 纯显示，不吃输入；贴光标右下，靠近屏幕边缘自动翻到另一侧。
extends Control
class_name PawnHoverCard

const WIDTH := 268.0
const ROW_H := 17.0
const PAD := 10.0
const BAR_H := 9.0
const OFFSET := Vector2(18.0, 14.0)

const COLOR_BG := Color(0.045, 0.06, 0.085, 0.97)
const COLOR_BORDER := Color(0.30, 0.40, 0.52, 1.0)
const COLOR_TITLE := Color(0.95, 0.96, 0.99, 1.0)
const COLOR_TEXT := Color(0.80, 0.86, 0.93, 1.0)
const COLOR_DIM := Color(0.60, 0.68, 0.78, 1.0)
const COLOR_TRACK := Color(0.13, 0.16, 0.21, 1.0)
const COLOR_GOOD := Color(0.36, 0.76, 0.84, 1.0)
const COLOR_WARN := Color(0.86, 0.72, 0.30, 1.0)
const COLOR_BAD := Color(0.85, 0.36, 0.32, 1.0)
const COLOR_HP := Color(0.42, 0.80, 0.42, 1.0)

var db: DefDatabase = null
var font: Font = null

var _pawn: Pawn = null
var _lines: Array = []      # {label, value(0..1), kind: "hp"/"mood"/"need"}
var _title := ""
var _subtitle := ""
var _task := ""
var _gear := ""
var _height := 0.0


func setup(database: DefDatabase, ui_font: Font = null) -> void:
	db = database
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## 由 game_screen 每帧调用：pawn 为空表示不显示
func bind(pawn: Pawn, screen_pos: Vector2) -> void:
	if pawn == null:
		if visible:
			visible = false
		return
	if pawn != _pawn:
		_pawn = pawn
		_rebuild()
	visible = true
	var view := get_viewport_rect().size
	var pos := screen_pos + OFFSET
	if pos.x + WIDTH > view.x - 4.0:
		pos.x = screen_pos.x - WIDTH - OFFSET.x
	if pos.y + _height > view.y - 4.0:
		pos.y = screen_pos.y - _height - OFFSET.y
	position = Vector2(maxf(4.0, pos.x), maxf(4.0, pos.y))
	queue_redraw()


func hide_card() -> void:
	visible = false
	_pawn = null


func _rebuild() -> void:
	_lines.clear()
	if _pawn == null or db == null:
		return
	var pawn := _pawn
	_title = pawn.label()
	_subtitle = "%s · %s" % [
		"芯片持有" if pawn.has_chip else "无芯片",
		"囚犯" if pawn.is_prisoner else "自由民"]

	var hp := pawn.health.efficiency() if pawn.health != null else 1.0
	_lines.append({"label": "健康", "value": hp, "kind": "hp"})
	_lines.append({"label": "心情", "value": clampf(pawn.mood, 0.0, 1.0), "kind": "mood"})
	for key in ["Hunger", "Rest", "Joy"]:
		if not pawn.needs.has(key):
			continue
		var state: Dictionary = pawn.needs[key]
		_lines.append({
			"label": Loc.def_label(key, db),
			"value": clampf(float(state.get("value", 1.0)), 0.0, 1.0),
			"kind": "need",
		})

	_task = "当前 %s" % _task_text(pawn)
	_gear = "装备 %s" % _gear_text(pawn)
	_height = PAD * 2.0 + 30.0 + 2.0 + float(_lines.size()) * ROW_H + 2.0 + ROW_H * 2.0


func _task_text(pawn: Pawn) -> String:
	if not pawn.current_task.is_empty():
		return pawn.current_task
	if not pawn.behavior_state.is_empty():
		return pawn.behavior_state
	return "空闲"


func _gear_text(pawn: Pawn) -> String:
	if pawn.gear.is_empty():
		return "—"
	var names := PackedStringArray()
	for item in pawn.gear:
		names.append(Loc.def_label(str(item), db))
	return "、".join(names)


func _draw() -> void:
	if _pawn == null:
		return
	var f := font if font != null else ThemeDB.fallback_font
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_BG
	style.border_color = COLOR_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	draw_style_box(style, Rect2(Vector2.ZERO, Vector2(WIDTH, _height)))

	draw_string(f, Vector2(PAD, PAD + 14.0), _title,
		HORIZONTAL_ALIGNMENT_LEFT, WIDTH - PAD * 2.0, 16, COLOR_TITLE)
	draw_string(f, Vector2(PAD, PAD + 28.0), _subtitle,
		HORIZONTAL_ALIGNMENT_LEFT, WIDTH - PAD * 2.0, 11, COLOR_DIM)
	draw_line(Vector2(PAD, PAD + 32.0), Vector2(WIDTH - PAD, PAD + 32.0), COLOR_BORDER, 1.0)

	var y := PAD + 34.0
	for row in _lines:
		_draw_row(f, y, str(row["label"]), float(row["value"]), str(row["kind"]))
		y += ROW_H
	y += 2.0
	draw_string(f, Vector2(PAD, y + 11.0), _task,
		HORIZONTAL_ALIGNMENT_LEFT, WIDTH - PAD * 2.0, 11, COLOR_TEXT)
	draw_string(f, Vector2(PAD, y + ROW_H + 11.0), _gear,
		HORIZONTAL_ALIGNMENT_LEFT, WIDTH - PAD * 2.0, 11, COLOR_DIM)


func _draw_row(f: Font, y: float, label: String, value: float, kind: String) -> void:
	var label_w := 40.0
	var num_w := 34.0
	var bar_x := PAD + label_w
	var bar_w := WIDTH - PAD * 2.0 - label_w - num_w - 6.0
	var bar_y := y + (ROW_H - BAR_H) * 0.5
	draw_string(f, Vector2(PAD, y + ROW_H * 0.5 + 4.0), label,
		HORIZONTAL_ALIGNMENT_LEFT, label_w, 11, COLOR_TEXT)
	draw_rect(Rect2(bar_x, bar_y, bar_w, BAR_H), COLOR_TRACK, true)
	var fill := clampf(value, 0.0, 1.0) * bar_w
	var color := COLOR_GOOD
	if kind == "hp":
		color = COLOR_HP
	elif value < 0.33:
		color = COLOR_BAD
	elif value < 0.66:
		color = COLOR_WARN
	if fill > 0.5:
		draw_rect(Rect2(bar_x, bar_y, fill, BAR_H), color, true)
	draw_string(f, Vector2(bar_x + bar_w + 6.0, y + ROW_H * 0.5 + 4.0),
		"%d%%" % int(round(value * 100.0)),
		HORIZONTAL_ALIGNMENT_LEFT, num_w, 10, COLOR_DIM)
