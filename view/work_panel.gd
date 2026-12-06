## Ring Cosmo · 工作优先级面板（抄 RimWorld 的 Work 页签，图4 样式）
## 列头 = 工种（按 naturalPriority 降序），行 = 乘员；格内绿勾 / 红叉表示开 / 关。
## 默认勾选模式：左键翻转开关。标题栏「精细」按钮切到 0–4 模式：左键 +1、右键 −1，
## 两种模式共用同一份 WorkSettings 数据，切模式不改数值。
## 用 `_draw()` 自绘格子 + `_gui_input` 命中判定，不为每格建节点。
extends Control
class_name WorkPanel

signal priority_changed(pawn_index: int, work_type: String, value: int)

const PAD := 12.0
const TITLE_H := 30.0
const HEADER_H := 40.0
const ROW_H := 34.0
const LABEL_W := 132.0
const CELL_W := 58.0
const CELL_H := 26.0
const MODE_BTN_W := 56.0

const COLOR_BG := Color(0.055, 0.075, 0.105, 0.98)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_TEXT := Color(0.84, 0.90, 0.97, 1.0)
const COLOR_DIM := Color(0.58, 0.67, 0.78, 1.0)
const COLOR_TITLE := Color(0.96, 0.97, 0.99, 1.0)
const COLOR_CHECK := Color(0.34, 0.72, 0.42, 1.0)       # 绿勾
const COLOR_CROSS := Color(0.72, 0.35, 0.32, 1.0)       # 红叉
const COLOR_HOVER := Color(0.24, 0.36, 0.48, 1.0)
const COLOR_NORMAL := Color(0.13, 0.18, 0.24, 1.0)
## 精细模式 0..4 底色：关灰、1 深绿、2 绿、3 蓝、4 暗蓝
const LEVEL_COLORS: Array[Color] = [
	Color(0.16, 0.18, 0.22, 1.0),
	Color(0.16, 0.42, 0.28, 1.0),
	Color(0.18, 0.34, 0.26, 1.0),
	Color(0.20, 0.28, 0.40, 1.0),
	Color(0.16, 0.21, 0.30, 1.0),
]

var db: DefDatabase = null
var pawns: Array = []
var font: Font = null
var font_size := 13

var _work_types: Array = []
var _hover := Vector2i(-1, -1)
var _fine := false                       # false = 勾选模式；true = 0–4 精细模式
var _mode_hover := false


func setup(database: DefDatabase, subjects: Array, ui_font: Font = null) -> void:
	db = database
	pawns = subjects
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_collect_work_types()
	_relayout()


func set_fine_mode(on: bool) -> void:
	_fine = on
	queue_redraw()


func is_fine_mode() -> bool:
	return _fine


func _collect_work_types() -> void:
	_work_types.clear()
	if db == null:
		return
	for entry in db.get_by_type("WorkTypeDef"):
		var def := db.get_def(str(entry))
		if def != null:
			_work_types.append(def)
	_work_types.sort_custom(func(a, b):
		var pa := float(a.get_field("naturalPriority", 100.0))
		var pb := float(b.get_field("naturalPriority", 100.0))
		if not is_equal_approx(pa, pb):
			return pa > pb
		return a.def_name < b.def_name)


func _relayout() -> void:
	var width := PAD * 2.0 + LABEL_W + maxi(1, _work_types.size()) * CELL_W
	var height := PAD * 2.0 + TITLE_H + HEADER_H + maxi(1, pawns.size()) * ROW_H
	size = Vector2(width, height)


func open() -> void:
	_relayout()
	visible = true
	queue_redraw()


func close() -> void:
	visible = false
	_hover = Vector2i(-1, -1)


func refresh() -> void:
	queue_redraw()


# ---------- 命中判定 ----------

func _mode_rect() -> Rect2:
	return Rect2(Vector2(size.x - PAD - MODE_BTN_W, PAD + 3.0),
		Vector2(MODE_BTN_W, TITLE_H - 8.0))


func _cell_rect(col: int, row: int) -> Rect2:
	var x := PAD + LABEL_W + col * CELL_W
	var y := PAD + TITLE_H + HEADER_H + row * ROW_H + (ROW_H - CELL_H) * 0.5
	return Rect2(Vector2(x, y), Vector2(CELL_W - 4.0, CELL_H))


func _header_cell_rect(col: int) -> Rect2:
	var x := PAD + LABEL_W + col * CELL_W
	var y := PAD + TITLE_H + 2.0
	return Rect2(Vector2(x, y), Vector2(CELL_W - 4.0, HEADER_H - 4.0))


func _hit(pos: Vector2) -> Vector2i:
	for col in range(_work_types.size()):
		for row in range(pawns.size()):
			if _cell_rect(col, row).has_point(pos):
				return Vector2i(col, row)   # x=列(工种)，y=行(乘员)
	return Vector2i(-1, -1)


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var p := (event as InputEventMouseMotion).position
		_hover = _hit(p)
		_mode_hover = _mode_rect().has_point(p)
		queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	if not mb.pressed:
		return
	if _mode_rect().has_point(mb.position):
		_fine = not _fine
		queue_redraw()
		accept_event()
		return
	var hit := _hit(mb.position)
	if hit.x < 0:
		return
	var pawn := pawns[hit.y] as Pawn
	var def: RingDef = _work_types[hit.x]
	if pawn == null or pawn.work == null:
		return
	var value: int
	if _fine:
		value = pawn.work.cycle(def.def_name, mb.button_index == MOUSE_BUTTON_RIGHT)
	else:
		# 勾选模式：左键置为 1（最高），右键置为 0（关）；已开时左键关闭
		var current := pawn.work_priority(def.def_name)
		value = 1 if (mb.button_index == MOUSE_BUTTON_LEFT and current == WorkSettings.OFF) \
			else WorkSettings.OFF
		pawn.work.set_priority(def.def_name, value)
	priority_changed.emit(hit.y, def.def_name, value)
	queue_redraw()
	accept_event()


# ---------- 绘制 ----------

func _draw() -> void:
	var font_res := font if font != null else ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 1.0)

	# 标题 + 模式切换按钮
	draw_string(font_res, Vector2(PAD, PAD + 19.0),
		"工作优先级　%s　左键%s" % [
			"0 关闭 · 1 最高 · 4 最低" if _fine else "绿勾开 · 红叉关",
			"+1 右键 −1" if _fine else "翻转"],
		HORIZONTAL_ALIGNMENT_LEFT, size.x - PAD * 2.0 - MODE_BTN_W - 8.0,
		font_size - 1, COLOR_DIM)
	var mr := _mode_rect()
	draw_rect(mr, COLOR_HOVER if _mode_hover else COLOR_NORMAL, true)
	draw_rect(mr, COLOR_BORDER, false, 1.0)
	draw_string(font_res, Vector2(mr.position.x, mr.position.y + mr.size.y - 6.0),
		"精细" if _fine else "勾选", HORIZONTAL_ALIGNMENT_CENTER,
		mr.size.x, font_size - 1, COLOR_TEXT)

	# 列头：工种名（竖排两行内换行由 label 决定，这里直接写 def 名）
	var header_y := PAD + TITLE_H
	for col in range(_work_types.size()):
		var def: RingDef = _work_types[col]
		var rect := _header_cell_rect(col)
		draw_string(font_res, Vector2(rect.position.x, rect.position.y + 18.0),
			Loc.def_label(def.def_name, db), HORIZONTAL_ALIGNMENT_CENTER,
			rect.size.x, font_size - 1, COLOR_TEXT)

	# 行：乘员
	for row in range(pawns.size()):
		var pawn := pawns[row] as Pawn
		if pawn == null:
			continue
		var row_y := header_y + HEADER_H + row * ROW_H
		draw_string(font_res, Vector2(PAD, row_y + 22.0),
			pawn.label(),
			HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 8.0, font_size, COLOR_TEXT)
		for col in range(_work_types.size()):
			var wdef: RingDef = _work_types[col]
			var value := pawn.work_priority(wdef.def_name)
			var r := _cell_rect(col, row)
			if _hover == Vector2i(col, row):
				draw_rect(r, COLOR_HOVER, true)
			elif _fine:
				draw_rect(r, LEVEL_COLORS[clampi(value, 0, 4)], true)
			else:
				draw_rect(r, COLOR_BG, true)
			draw_rect(r, COLOR_BORDER, false, 1.0)
			if _fine:
				var text := "—" if value == WorkSettings.OFF else str(value)
				draw_string(font_res, Vector2(r.position.x, r.position.y + 18.0), text,
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, font_size,
					COLOR_DIM if value == WorkSettings.OFF else COLOR_TEXT)
			else:
				var on := value != WorkSettings.OFF
				draw_string(font_res, Vector2(r.position.x, r.position.y + 19.0),
					"✓" if on else "✕", HORIZONTAL_ALIGNMENT_CENTER,
					r.size.x, font_size + 2,
					COLOR_CHECK if on else COLOR_CROSS)
