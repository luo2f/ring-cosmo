## Ring Cosmo · 人员页签名册（P0-3）
## 竖排行；行内自左向右：头像 / 名字 / 性别 / 种族 / 芯片 / 工作 / 心情 / 健康。
## 头像走 PawnPortrait：槽 56×56，当前只画头底图，附加组件留空待实现。
## 不建行节点：_draw 自绘 + _gui_input 命中，与 WorkPanel 同一套做法。
## 悬停：表头出字段释义，行内出当前值释义，文案统一取自 lang/glossary/glossary.json。
extends Control
class_name CrewPanel

signal pawn_clicked(pawn: Pawn)

const PAD := 12.0
const TITLE_H := 30.0
const HEADER_H := 22.0
const ROW_H := 56.0
const GAP := 8.0
const TIP_DELAY := 0.30

const COL_AVATAR := 56.0
const COL_NAME := 110.0
const COL_SEX := 20.0
const COL_RACE := 20.0
const COL_CHIP := 20.0
const COL_MOOD := 100.0
const COL_HEALTH := 100.0
const BAR_W := 62.0
const BAR_H := 10.0
const ICON := 16.0

const W := 660.0

const COLOR_BG := Color(0.055, 0.075, 0.105, 0.98)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_TITLE := Color(0.96, 0.97, 0.99, 1.0)
const COLOR_TEXT := Color(0.84, 0.90, 0.97, 1.0)
const COLOR_DIM := Color(0.58, 0.67, 0.78, 1.0)
const COLOR_HEADER := Color(0.50, 0.60, 0.72, 1.0)
const COLOR_ROW_ALT := Color(1.0, 1.0, 1.0, 0.022)
const COLOR_HOVER := Color(0.20, 0.30, 0.40, 0.55)
const COLOR_SELECTED := Color(0.72, 0.60, 0.20, 0.22)
const COLOR_LINE := Color(0.20, 0.26, 0.33, 1.0)

var db: DefDatabase = null
var pawns: Array = []
var selected: Array = []
var font: Font = null
var font_size := 13
var tooltip: UiTooltip = null

var _hover := -1
var _hover_cell := ""
var _hover_row := -1
var _last_local := Vector2.ZERO
var _tip_wait := 0.0
var _tip_shown := false


func setup(database: DefDatabase, subjects: Array, ui_font: Font = null,
		tip: UiTooltip = null) -> void:
	db = database
	font = ui_font
	tooltip = tip
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(_on_mouse_exited)
	set_process(true)
	set_subjects(subjects)
	visible = false


## 换一批乘员（死亡 / 新加入后由 game_screen 调用）
func set_subjects(subjects: Array) -> void:
	pawns = subjects
	_hover = -1
	_clear_tip()
	size = Vector2(W, panel_height())
	queue_redraw()


## 选中态由 SelectView.selection_changed 同步，只影响高亮
func set_selected(subjects: Array) -> void:
	selected = subjects
	queue_redraw()


func open() -> void:
	visible = true
	queue_redraw()


func close() -> void:
	visible = false
	_hover = -1
	_clear_tip()


## 面板高度随人数变化；_layout_ui 用它贴底栏上沿
func panel_height() -> float:
	var rows := maxi(1, pawns.size())
	return TITLE_H + HEADER_H + float(rows) * ROW_H + PAD


func _row_y(index: int) -> float:
	return TITLE_H + HEADER_H + float(index) * ROW_H


## 各列左边界；工作列吃掉剩余宽度
func _cols() -> Dictionary:
	var x := PAD
	var c := {}
	c["avatar"] = x
	x += COL_AVATAR + GAP
	c["name"] = x
	x += COL_NAME + GAP
	c["sex"] = x
	x += COL_SEX + GAP
	c["race"] = x
	x += COL_RACE + GAP
	c["chip"] = x
	x += COL_CHIP + GAP
	c["work"] = x
	c["health"] = W - PAD - COL_HEALTH
	c["mood"] = c["health"] - GAP - COL_MOOD
	c["work_w"] = maxf(60.0, c["mood"] - GAP - x)
	return c


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var idx := _hit(motion.position)
		if idx != _hover:
			_hover = idx
			queue_redraw()
		_update_hover(motion.position)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var idx := _hit(mb.position)
			if idx >= 0 and idx < pawns.size():
				var pawn := pawns[idx] as Pawn
				if pawn != null:
					_clear_tip()
					pawn_clicked.emit(pawn)
					accept_event()


## 悬停计时：同一格停留 TIP_DELAY 秒后弹说明，换格或移出立即收起
func _process(delta: float) -> void:
	if _hover_cell.is_empty() or tooltip == null or _tip_shown:
		return
	_tip_wait += delta
	if _tip_wait < TIP_DELAY:
		return
	_tip_shown = true
	var content := _tip_content()
	tooltip.show_tip(str(content.get("title", "")), str(content.get("body", "")),
		get_global_position() + _last_local)


func _on_mouse_exited() -> void:
	_clear_tip()


func _clear_tip() -> void:
	_hover_cell = ""
	_hover_row = -1
	_tip_wait = 0.0
	_tip_shown = false
	if tooltip != null:
		tooltip.hide_tip()


func _update_hover(pos: Vector2) -> void:
	_last_local = pos
	var cell := _cell_at(pos)
	var col := str(cell.get("col", ""))
	var row := int(cell.get("row", -1))
	if col == _hover_cell and row == _hover_row:
		return
	_hover_cell = col
	_hover_row = row
	_tip_wait = 0.0
	_tip_shown = false
	if tooltip != null:
		tooltip.hide_tip()


## 命中的列与行；row = -1 表示表头，空字典表示不在任何格上
func _cell_at(pos: Vector2) -> Dictionary:
	var c := _cols()
	var col := ""
	if pos.x >= float(c["avatar"]) and pos.x < float(c["avatar"]) + COL_AVATAR:
		col = "avatar"
	elif pos.x >= float(c["name"]) and pos.x < float(c["name"]) + COL_NAME:
		col = "name"
	elif pos.x >= float(c["sex"]) and pos.x < float(c["sex"]) + COL_SEX:
		col = "sex"
	elif pos.x >= float(c["race"]) and pos.x < float(c["race"]) + COL_RACE:
		col = "race"
	elif pos.x >= float(c["chip"]) and pos.x < float(c["chip"]) + COL_CHIP:
		col = "chip"
	elif pos.x >= float(c["work"]) and pos.x < float(c["work"]) + float(c["work_w"]):
		col = "work"
	elif pos.x >= float(c["mood"]) and pos.x < float(c["mood"]) + COL_MOOD:
		col = "mood"
	elif pos.x >= float(c["health"]) and pos.x < float(c["health"]) + COL_HEALTH:
		col = "health"
	if col.is_empty():
		return {}
	if pos.y >= TITLE_H and pos.y < TITLE_H + HEADER_H:
		return {"col": col, "row": -1}
	var top := TITLE_H + HEADER_H
	if pos.y < top or pawns.is_empty():
		return {}
	var idx := int((pos.y - top) / ROW_H)
	if idx < 0 or idx >= pawns.size():
		return {}
	return {"col": col, "row": idx}


## 表头给字段释义，行内给当前值释义；文案缺失时回退字段释义
func _tip_content() -> Dictionary:
	var field_key := "ui.glossary.field.%s" % _hover_cell
	var title := Loc.t(field_key + ".title", _hover_cell)
	var body := Loc.t(field_key + ".body")
	if _hover_row < 0 or _hover_row >= pawns.size():
		return {"title": title, "body": body}
	var pawn := pawns[_hover_row] as Pawn
	if pawn == null:
		return {"title": title, "body": body}
	var race_key := _race_key(pawn)
	match _hover_cell:
		"avatar":
			# 面貌按种族描述，不写图像实现：标题「人类 · 面貌」
			var face := Loc.t("ui.glossary.race.%s.face" % race_key, "")
			if not face.is_empty():
				title = "%s · %s" % [
					Loc.t("ui.glossary.race.%s.title" % race_key, _race_label(pawn)), title]
				body = face
		"name":
			body += "\n当前：%s" % pawn.label()
		"sex":
			var g := "female" if pawn.gender.to_lower() == "female" else "male"
			title = Loc.t("ui.glossary.sex.%s.title" % g, title)
			body = Loc.t("ui.glossary.sex.%s.body" % g, body)
		"race":
			title = Loc.t("ui.glossary.race.%s.title" % race_key, _race_label(pawn))
			body = Loc.t("ui.glossary.race.%s.body" % race_key, body)
		"chip":
			var k := "yes" if pawn.has_chip else "no"
			title = Loc.t("ui.glossary.chip.%s.title" % k, title)
			body = Loc.t("ui.glossary.chip.%s.body" % k, body)
		"work":
			body += "\n当前：%s" % CrewStrip.status_text(pawn)
		"mood":
			body += "\n当前：%d%%" % int(round(clampf(pawn.mood, 0.0, 1.0) * 100.0))
		"health":
			var hp := pawn.health.efficiency() if pawn.health != null else 1.0
			body += "\n当前：%d%%" % int(round(clampf(hp, 0.0, 1.0) * 100.0))
	return {"title": title, "body": body}


func _hit(pos: Vector2) -> int:
	if pawns.is_empty():
		return -1
	var top := TITLE_H + HEADER_H
	if pos.y < top:
		return -1
	var idx := int((pos.y - top) / ROW_H)
	if idx < 0 or idx >= pawns.size():
		return -1
	return idx


func _draw() -> void:
	var f := font if font != null else ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BORDER, false, 1.0)
	draw_string(f, Vector2(PAD, TITLE_H - 9.0), "人员名册",
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 4, COLOR_TITLE)
	var count_text := "%d 人" % pawns.size()
	var cw := f.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(f, Vector2(size.x - PAD - cw, TITLE_H - 9.0), count_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_DIM)
	_draw_header(f)
	if pawns.is_empty():
		draw_string(f, Vector2(PAD, TITLE_H + HEADER_H + 26.0), "暂无乘员",
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, COLOR_DIM)
		return
	for i in range(pawns.size()):
		_draw_row(f, i)


func _draw_header(f: Font) -> void:
	var c := _cols()
	var y := TITLE_H + HEADER_H - 7.0
	var s := font_size - 1
	draw_string(f, Vector2(float(c["name"]), y), "姓名",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["sex"]), y), "性",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["race"]), y), "族",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["chip"]), y), "芯",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["work"]), y), "工作",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["mood"]), y), "心情",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_string(f, Vector2(float(c["health"]), y), "健康",
		HORIZONTAL_ALIGNMENT_LEFT, -1, s, COLOR_HEADER)
	draw_line(Vector2(PAD, TITLE_H + HEADER_H - 1.0),
		Vector2(size.x - PAD, TITLE_H + HEADER_H - 1.0), COLOR_LINE, 1.0)


func _draw_row(f: Font, index: int) -> void:
	var pawn := pawns[index] as Pawn
	if pawn == null:
		return
	var c := _cols()
	var x_avatar := float(c["avatar"])
	var x_name := float(c["name"])
	var x_sex := float(c["sex"])
	var x_race := float(c["race"])
	var x_chip := float(c["chip"])
	var x_work := float(c["work"])
	var x_mood := float(c["mood"])
	var x_health := float(c["health"])
	var w_work := float(c["work_w"])
	var y := _row_y(index)
	var row := Rect2(0.0, y, size.x, ROW_H)
	if index % 2 == 1:
		draw_rect(row, COLOR_ROW_ALT, true)
	if selected.has(pawn):
		draw_rect(row, COLOR_SELECTED, true)
	if index == _hover:
		draw_rect(row, COLOR_HOVER, true)

	# 头像：56 槽（头 40 + 四周 8 附件余量）
	PawnPortrait.draw(self,
		Rect2(Vector2(x_avatar, y), Vector2(PawnPortrait.SLOT_SIZE, PawnPortrait.SLOT_SIZE)),
		pawn)

	var baseline := y + ROW_H * 0.5 + float(font_size) * 0.36
	draw_string(f, Vector2(x_name, baseline), pawn.label(),
		HORIZONTAL_ALIGNMENT_LEFT, COL_NAME, font_size, COLOR_TEXT)

	var icon_y := y + ROW_H * 0.5 - ICON * 0.5
	PawnIcons.draw_sex(self, Rect2(Vector2(x_sex + 2.0, icon_y), Vector2(ICON, ICON)),
		pawn.gender)
	PawnIcons.draw_race(self, Rect2(Vector2(x_race + 2.0, icon_y), Vector2(ICON, ICON)),
		_race_key(pawn))
	PawnIcons.draw_chip(self, Rect2(Vector2(x_chip + 2.0, icon_y), Vector2(ICON, ICON)),
		pawn.has_chip)

	draw_string(f, Vector2(x_work, baseline), CrewStrip.status_text(pawn),
		HORIZONTAL_ALIGNMENT_LEFT, w_work, font_size, COLOR_DIM)

	var hp := 1.0
	if pawn.health != null:
		hp = pawn.health.efficiency()
	_draw_stat(f, x_mood, y, pawn.mood)
	_draw_stat(f, x_health, y, hp)

	draw_line(Vector2(PAD, y + ROW_H), Vector2(size.x - PAD, y + ROW_H), COLOR_LINE, 1.0)


func _draw_stat(f: Font, x: float, row_y: float, v: float) -> void:
	var bar := Rect2(Vector2(x, row_y + ROW_H * 0.5 - BAR_H * 0.5), Vector2(BAR_W, BAR_H))
	StatBar.paint(self, bar, v)
	var text := "%d%%" % int(round(clampf(v, 0.0, 1.0) * 100.0))
	var small := font_size - 2
	draw_string(f, Vector2(x + BAR_W + 6.0, row_y + ROW_H * 0.5 + float(small) * 0.36),
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, small, COLOR_TEXT)


## 种族内部键：RaceDef 的 defName（Human 等），供图标形状与文案查表
func _race_key(pawn: Pawn) -> String:
	if pawn.kind_def == null:
		return ""
	return str(pawn.kind_def.get_field("race", ""))


func _race_label(pawn: Pawn) -> String:
	var race := _race_key(pawn)
	if race.is_empty() or db == null:
		return race if not race.is_empty() else "?"
	return Loc.def_label(race, db)
