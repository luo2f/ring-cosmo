## Ring Cosmo · 工作优先级面板（抄 RimWorld 的 Work 页签）
## 版式对齐 P0-3 名册：标题 17px + 1px 分隔线、行高 56、隔行浅底、悬停整行高亮。
## 列头 = 工种（按 naturalPriority 降序），上几何图标、下竖排两字；行 = 乘员。
## 默认勾选模式：左键翻转开关。标题栏「精细」按钮切到 0–4 模式：左键 +1、右键 −1，
## 两种模式共用同一份 WorkSettings 数据，切模式不改数值。
## 悬停：列头出工种释义，行内格出当前优先级；文案取自 lang/glossary/glossary.json。
## 用 `_draw()` 自绘格子 + `_gui_input` 命中判定，不为每格建节点。
extends Control
class_name WorkPanel

signal priority_changed(pawn_index: int, work_type: String, value: int)

const PAD := 12.0
const TITLE_H := 34.0
const HEADER_H := 58.0
const ROW_H := 56.0
const LABEL_W := 132.0
const CELL_W := 36.0
const CELL_H := 30.0
const MODE_BTN_W := 64.0
const MODE_BTN_H := 22.0
const ICON := 16.0
const TIP_DELAY := 0.30

const COLOR_BG := Color(0.055, 0.075, 0.105, 0.98)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_TITLE := Color(0.96, 0.97, 0.99, 1.0)
const COLOR_TEXT := Color(0.84, 0.90, 0.97, 1.0)
const COLOR_DIM := Color(0.58, 0.67, 0.78, 1.0)
const COLOR_HEADER := Color(0.50, 0.60, 0.72, 1.0)
const COLOR_ROW_ALT := Color(1.0, 1.0, 1.0, 0.022)
const COLOR_HOVER := Color(0.20, 0.30, 0.40, 0.30)
const COLOR_HOVER_CELL := Color(0.20, 0.30, 0.40, 0.55)
const COLOR_LINE := Color(0.20, 0.26, 0.33, 1.0)
const COLOR_NORMAL := Color(0.09, 0.13, 0.19, 0.96)
const COLOR_CHECK := Color(0.34, 0.72, 0.42, 1.0)       # 绿勾
const COLOR_CROSS := Color(0.72, 0.35, 0.32, 1.0)       # 红叉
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
var tooltip: UiTooltip = null
var font_size := 13

var _work_types: Array = []
var _hover_col := -1
var _hover_row := -1
var _hover_local := Vector2.ZERO
var _tip_wait := 0.0
var _tip_shown := false
var _fine := false                       # false = 勾选模式；true = 0–4 精细模式
var _mode_hover := false


func setup(database: DefDatabase, subjects: Array, ui_font: Font = null,
		tip: UiTooltip = null) -> void:
	db = database
	pawns = subjects
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	tooltip = tip
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_on_mouse_exited)
	set_process(true)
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
	_clear_tip()
	_hover_col = -1
	_hover_row = -1


func refresh() -> void:
	_relayout()
	queue_redraw()


# ---------- 命中判定 ----------

func _mode_rect() -> Rect2:
	return Rect2(Vector2(size.x - PAD - MODE_BTN_W, PAD - 1.0),
		Vector2(MODE_BTN_W, MODE_BTN_H))


func _cell_rect(col: int, row: int) -> Rect2:
	var x := PAD + LABEL_W + col * CELL_W
	var y := PAD + TITLE_H + HEADER_H + row * ROW_H + (ROW_H - CELL_H) * 0.5
	return Rect2(Vector2(x, y), Vector2(CELL_W - 4.0, CELL_H))


func _col_at(x: float) -> int:
	var start := PAD + LABEL_W
	if x < start:
		return -1
	var col := int((x - start) / CELL_W)
	if col < 0 or col >= _work_types.size():
		return -1
	return col


## -2 = 在标题区，-1 = 表头，>=0 = 行号；-3 = 不在表格列上
func _row_at(y: float) -> int:
	var header_top := PAD + TITLE_H
	if y < header_top:
		return -2
	if y < header_top + HEADER_H:
		return -1
	var top := header_top + HEADER_H
	if pawns.is_empty():
		return -3
	var row := int((y - top) / ROW_H)
	if row < 0 or row >= pawns.size():
		return -3
	return row


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var p := (event as InputEventMouseMotion).position
		_mode_hover = _mode_rect().has_point(p)
		_update_hover(p)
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
	var col := _col_at(mb.position.x)
	var row := _row_at(mb.position.y)
	if col < 0 or row < 0:
		return
	var pawn := pawns[row] as Pawn
	var def: RingDef = _work_types[col]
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
	priority_changed.emit(row, def.def_name, value)
	_update_hover(mb.position)
	queue_redraw()
	accept_event()


# ---------- 悬停说明 ----------

func _process(delta: float) -> void:
	if _hover_col < 0 or tooltip == null or _tip_shown:
		return
	_tip_wait += delta
	if _tip_wait < TIP_DELAY:
		return
	_tip_shown = true
	var content := _tip_content()
	tooltip.show_tip(str(content.get("title", "")), str(content.get("body", "")),
		get_global_position() + _hover_local)


func _on_mouse_exited() -> void:
	_clear_tip()
	_hover_col = -1
	_hover_row = -1
	queue_redraw()


func _clear_tip() -> void:
	_tip_wait = 0.0
	_tip_shown = false
	if tooltip != null:
		tooltip.hide_tip()


func _update_hover(pos: Vector2) -> void:
	_hover_local = pos
	var col := _col_at(pos.x)
	var row := _row_at(pos.y)
	if row == -2 or row == -3:
		col = -1
	if col == _hover_col and row == _hover_row:
		return
	_hover_col = col
	_hover_row = row
	_clear_tip()
	queue_redraw()


## 列头给工种释义，行内格给当前优先级；文案取自 glossary
func _tip_content() -> Dictionary:
	if _hover_col < 0:
		return {}
	var def: RingDef = _work_types[_hover_col]
	var key := "ui.glossary.worktype.%s.body" % def.def_name
	var title := Loc.def_label(def.def_name, db)
	var body := Loc.t(key, "")
	if _hover_row < 0:
		return {"title": title, "body": body}
	var pawn := pawns[_hover_row] as Pawn
	if pawn == null:
		return {"title": title, "body": body}
	var value := pawn.work_priority(def.def_name)
	var current := "关" if value == WorkSettings.OFF else "优先级 %d" % value
	if body.is_empty():
		body = current
	else:
		body += "\n当前：%s　%s" % [pawn.label(), current]
	return {"title": title, "body": body}


# ---------- 绘制 ----------

func _draw() -> void:
	var f := font if font != null else ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 1.0)

	# 标题：17px 近白 + 小字操作提示（跟标题实测宽度排，不猜偏移）+ 右端模式按钮
	draw_string(f, Vector2(PAD, PAD + 17.0), "工作优先级",
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 4, COLOR_TITLE)
	var title_w := f.get_string_size("工作优先级", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 4).x
	var hint := "左键 +1 · 右键 −1" if _fine else "绿勾开 · 红叉关"
	draw_string(f, Vector2(PAD + title_w + 10.0, PAD + 16.0), hint,
		HORIZONTAL_ALIGNMENT_LEFT, _mode_rect().position.x - (PAD + title_w + 10.0) - 8.0,
		font_size - 2, COLOR_DIM)
	var mr := _mode_rect()
	draw_rect(mr, COLOR_HOVER_CELL if _mode_hover else COLOR_NORMAL, true)
	draw_rect(mr, COLOR_BORDER, false, 1.0)
	draw_string(f, Vector2(mr.position.x, mr.position.y + 15.0),
		"精细" if _fine else "勾选", HORIZONTAL_ALIGNMENT_CENTER,
		mr.size.x, font_size - 1, COLOR_TEXT)
	draw_line(Vector2(PAD, PAD + TITLE_H - 1.0),
		Vector2(size.x - PAD, PAD + TITLE_H - 1.0), COLOR_LINE, 1.0)

	_draw_header(f)
	if pawns.is_empty():
		draw_string(f, Vector2(PAD, PAD + TITLE_H + HEADER_H + 30.0), "暂无乘员",
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_DIM)
		return

	# 行：隔行浅底 + 悬停整行 + 分隔线 + 行名 + 格
	var header_top := PAD + TITLE_H
	var top := header_top + HEADER_H
	for row in range(pawns.size()):
		var y := top + row * ROW_H
		var band := Rect2(0.0, y, size.x, ROW_H)
		if row % 2 == 1:
			draw_rect(band, COLOR_ROW_ALT, true)
		if row == _hover_row:
			draw_rect(band, COLOR_HOVER, true)
		var pawn := pawns[row] as Pawn
		if pawn == null:
			continue
		var baseline := y + ROW_H * 0.5 + float(font_size) * 0.36
		draw_string(f, Vector2(PAD, baseline), pawn.label(),
			HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 8.0, font_size, COLOR_TEXT)
		for col in range(_work_types.size()):
			_draw_cell(f, pawn, col, row)
		draw_line(Vector2(PAD, y + ROW_H), Vector2(size.x - PAD, y + ROW_H),
			COLOR_LINE, 1.0)


func _draw_header(f: Font) -> void:
	var header_top := PAD + TITLE_H
	var icon_y := header_top + 6.0
	var text_y := header_top + 42.0
	for col in range(_work_types.size()):
		var def: RingDef = _work_types[col]
		var x := PAD + LABEL_W + col * CELL_W
		var tint := COLOR_TEXT if col == _hover_col else COLOR_HEADER
		_draw_job_icon(Rect2(Vector2(x + (CELL_W - ICON) * 0.5, icon_y), Vector2(ICON, ICON)),
			def.def_name, tint)
		# 竖排：每字一行，行距 14，居中于列宽
		var label := Loc.def_label(def.def_name, db)
		var index := 0
		for i in range(label.length()):
			var ch := label.substr(i, 1)
			if ch == " ":
				continue
			draw_string(f, Vector2(x, text_y + float(index) * 14.0), ch,
				HORIZONTAL_ALIGNMENT_CENTER, CELL_W - 4.0, font_size - 2, tint)
			index += 1
	draw_line(Vector2(PAD, header_top + HEADER_H - 1.0),
		Vector2(size.x - PAD, header_top + HEADER_H - 1.0), COLOR_LINE, 1.0)


func _draw_cell(f: Font, pawn: Pawn, col: int, row: int) -> void:
	var def: RingDef = _work_types[col]
	var value := pawn.work_priority(def.def_name)
	var r := _cell_rect(col, row)
	if _fine:
		draw_rect(r, LEVEL_COLORS[clampi(value, 0, 4)], true)
	elif row == _hover_row and col == _hover_col:
		draw_rect(r, COLOR_HOVER_CELL, true)
	draw_rect(r, COLOR_BORDER, false, 1.0)
	if _fine:
		var text := "—" if value == WorkSettings.OFF else str(value)
		draw_string(f, Vector2(r.position.x, r.position.y + 20.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, font_size,
			COLOR_DIM if value == WorkSettings.OFF else COLOR_TEXT)
	else:
		var on := value != WorkSettings.OFF
		draw_string(f, Vector2(r.position.x, r.position.y + 21.0),
			"✓" if on else "✕", HORIZONTAL_ALIGNMENT_CENTER,
			r.size.x, font_size + 2,
			COLOR_CHECK if on else COLOR_CROSS)


## 工种图标：16px 几何占位，与名册的性/族/芯同一套粗细（1px 描边，不带字）
func _draw_job_icon(rect: Rect2, def_name: String, tint: Color) -> void:
	var p := rect.position
	var s := rect.size
	var mid := p + s * 0.5
	match def_name:
		"WorkConstruct":   # 方框 + 对角（砌）
			draw_rect(Rect2(p + Vector2(2, 2), s - Vector2(4, 4)), tint, false, 1.0)
			draw_line(p + Vector2(3, s.y - 4), p + Vector2(s.x - 3, 3), tint, 1.0)
		"WorkHaul":        # 箱 + 上箭头
			draw_rect(Rect2(p + Vector2(3, 7), Vector2(s.x - 6, s.y - 9)), tint, false, 1.0)
			draw_line(p + Vector2(2, 6), p + Vector2(8, 0), tint, 1.0)
			draw_line(p + Vector2(8, 0), p + Vector2(14, 6), tint, 1.0)
		"WorkCook":        # 锅：圆 + 底横线
			draw_arc(mid + Vector2(0, -1), 5.0, 0.0, PI, 12, tint, 1.0, true)
			draw_line(p + Vector2(2, s.y - 4), p + Vector2(s.x - 2, s.y - 4), tint, 1.0)
		"WorkDoctor":      # 十字
			draw_line(mid - Vector2(0, 6), mid + Vector2(0, 6), tint, 2.0)
			draw_line(mid - Vector2(6, 0), mid + Vector2(6, 0), tint, 2.0)
		_:                 # 通用：方点
			draw_rect(Rect2(mid - Vector2(3, 3), Vector2(6, 6)), tint, true)
