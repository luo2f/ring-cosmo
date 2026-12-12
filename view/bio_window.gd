## Ring Cosmo · 人物详情大窗（抄 RimWorld 的生物信息窗）
## 形态照截图 2/3/8/9：全屏半透明遮罩 + 居中大窗 + 顶部页签 + 左侧头像信息块 + 右侧内容。
## 页签：属性 / 角色 / 健康 / 记录（「许可」按要求去掉）。
## 内容全部取自既有数据（Pawn / PawnHealth / NeedDef / RaceDef），没有数据的页诚实显示「尚未记录」。
extends Control
class_name BioWindow

signal closed

const W := 880.0
const H := 600.0
const PAD := 18.0
const TAB_H := 30.0
const LEFT_W := 208.0
const HEAD_H := 34.0

const TABS: Array = [
	["bio", "属性"], ["role", "角色"], ["health", "健康"], ["record", "记录"],
]

const COLOR_MASK := Color(0.0, 0.0, 0.0, 0.55)
const COLOR_BG := Color(0.075, 0.09, 0.12, 1.0)
const COLOR_BORDER := Color(0.30, 0.40, 0.52, 1.0)
const COLOR_PANEL := Color(0.10, 0.13, 0.17, 1.0)
const COLOR_TITLE := Color(0.95, 0.96, 0.99, 1.0)
const COLOR_TEXT := Color(0.82, 0.88, 0.95, 1.0)
const COLOR_DIM := Color(0.60, 0.68, 0.78, 1.0)
const COLOR_ACTIVE := Color(0.46, 0.40, 0.12, 1.0)
const COLOR_ACTIVE_TEXT := Color(1.0, 0.96, 0.72, 1.0)
const COLOR_GOOD := Color(0.42, 0.80, 0.42, 1.0)
const COLOR_WARN := Color(0.86, 0.72, 0.30, 1.0)
const COLOR_BAD := Color(0.85, 0.36, 0.32, 1.0)

var db: DefDatabase = null
var font: Font = null

var _pawn: Pawn = null
var _active := "bio"
var _mask: ColorRect = null
var _panel: Panel = null
var _title: Label = null
var _tab_row: Control = null
var _left: Panel = null
var _left_text: Label = null
var _body: RichTextLabel = null
var _health: HealthView = null
## 角色栏顶部两条：心情 / 健康（名册同一套 StatBar，色阶一致）
var _mood_bar: StatBar = null
var _health_bar: StatBar = null
var _mood_label: Label = null
var _health_label: Label = null
var _tab_buttons: Dictionary = {}


func setup(database: DefDatabase, ui_font: Font = null) -> void:
	db = database
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func _build() -> void:
	_mask = ColorRect.new()
	_mask.color = COLOR_MASK
	_mask.mouse_filter = Control.MOUSE_FILTER_STOP
	_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mask.gui_input.connect(_on_mask_input)
	add_child(_mask)

	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _box(COLOR_BG, COLOR_BORDER, 4))
	add_child(_panel)

	_title = _label(19, COLOR_TITLE)
	_panel.add_child(_title)

	var close := Button.new()
	close.text = "✕"
	close.focus_mode = Control.FOCUS_NONE
	close.add_theme_font_size_override("font_size", 16)
	close.add_theme_color_override("font_color", COLOR_DIM)
	close.add_theme_color_override("font_hover_color", COLOR_TITLE)
	close.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0))
	close.add_theme_stylebox_override("hover", _box(Color(0.22, 0.28, 0.36, 1.0), COLOR_BORDER, 3))
	close.add_theme_stylebox_override("pressed", _box(COLOR_ACTIVE, COLOR_BORDER, 3))
	close.pressed.connect(close_window)
	_panel.add_child(close)
	close.name = "CloseBtn"

	_tab_row = Control.new()
	_tab_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_tab_row)
	for entry in TABS:
		var key := str(entry[0])
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.text = str(entry[1])
		button.add_theme_font_size_override("font_size", 14)
		button.add_theme_color_override("font_color", COLOR_TEXT)
		button.add_theme_color_override("font_pressed_color", COLOR_ACTIVE_TEXT)
		button.add_theme_color_override("font_hover_color", COLOR_ACTIVE_TEXT)
		button.add_theme_stylebox_override("normal", _box(COLOR_PANEL, Color(0.20, 0.27, 0.35, 1.0), 3))
		button.add_theme_stylebox_override("hover", _box(Color(0.16, 0.22, 0.30, 1.0), COLOR_BORDER, 3))
		button.add_theme_stylebox_override("pressed", _box(COLOR_ACTIVE, Color(0.78, 0.64, 0.28, 1.0), 3))
		button.add_theme_stylebox_override("hover_pressed", _box(COLOR_ACTIVE, Color(0.78, 0.64, 0.28, 1.0), 3))
		button.pressed.connect(_on_tab.bind(key))
		_tab_row.add_child(button)
		_tab_buttons[key] = button

	_left = Panel.new()
	_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_theme_stylebox_override("panel", _box(COLOR_PANEL, Color(0.18, 0.24, 0.31, 1.0), 3))
	_panel.add_child(_left)

	_left_text = _label(13, COLOR_TEXT)
	_left_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left.add_child(_left_text)

	_mood_label = _label(12, COLOR_DIM)
	_left.add_child(_mood_label)
	_mood_bar = StatBar.new()
	_left.add_child(_mood_bar)
	_health_label = _label(12, COLOR_DIM)
	_left.add_child(_health_label)
	_health_bar = StatBar.new()
	_left.add_child(_health_bar)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.scroll_active = true
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_theme_font_size_override("normal_font_size", 14)
	_body.add_theme_color_override("default_color", COLOR_TEXT)
	_panel.add_child(_body)

	_health = HealthView.new()
	_panel.add_child(_health)
	_health.setup(font)
	_health.visible = false


func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	return UiStyle.panel(bg, border, radius)


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


## 由 game_screen 调用；pawn 为空则忽略
func open(pawn: Pawn) -> void:
	if pawn == null:
		return
	_pawn = pawn
	_active = "bio"
	visible = true
	_layout()
	_refresh()


func close_window() -> void:
	visible = false
	_pawn = null
	closed.emit()


func _on_mask_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		close_window()


func _on_tab(key: String) -> void:
	_active = key
	_refresh()


func _layout() -> void:
	var view := get_viewport_rect().size
	var origin := ((view - Vector2(W, H)) * 0.5).round()
	_panel.position = origin
	_panel.size = Vector2(W, H)

	_title.position = Vector2(PAD, PAD - 2.0)
	_title.size = Vector2(W - PAD * 3.0, 26.0)

	var close := _panel.get_node_or_null("CloseBtn") as Button
	if close != null:
		close.position = Vector2(W - 36.0, 8.0)
		close.size = Vector2(28.0, 26.0)

	_tab_row.position = Vector2(PAD, PAD + 28.0)
	_tab_row.size = Vector2(W - PAD * 2.0, TAB_H)
	var tab_w := (W - PAD * 2.0 - 3.0 * 4.0) / 4.0
	for i in range(TABS.size()):
		var btn := _tab_buttons.get(str(TABS[i][0])) as Button
		if btn == null:
			continue
		btn.position = Vector2(float(i) * (tab_w + 4.0), 0.0)
		btn.size = Vector2(tab_w, TAB_H)

	var content_top := PAD + 28.0 + TAB_H + 10.0
	var content_h := H - content_top - PAD
	_left.position = Vector2(PAD, content_top)
	_left.size = Vector2(LEFT_W, content_h)
	# 顶部两条百分比条，正文下移 76
	var bar_w := LEFT_W - 20.0
	if _mood_label != null:
		_mood_label.position = Vector2(10.0, 6.0)
		_mood_label.size = Vector2(bar_w, 15.0)
		_mood_bar.position = Vector2(10.0, 23.0)
		_mood_bar.size = Vector2(bar_w, 8.0)
		_health_label.position = Vector2(10.0, 37.0)
		_health_label.size = Vector2(bar_w, 15.0)
		_health_bar.position = Vector2(10.0, 54.0)
		_health_bar.size = Vector2(bar_w, 8.0)
	_left_text.position = Vector2(10.0, 76.0)
	_left_text.size = Vector2(bar_w, content_h - 84.0)

	var body_x := PAD + LEFT_W + 12.0
	_body.position = Vector2(body_x, content_top)
	_body.size = Vector2(W - body_x - PAD, content_h)
	_health.position = Vector2(body_x, content_top)
	_health.size = Vector2(W - body_x - PAD, content_h)


func _refresh() -> void:
	if _pawn == null:
		return
	for key in _tab_buttons.keys():
		var btn := _tab_buttons[key] as Button
		if btn != null:
			btn.button_pressed = str(key) == _active
	_title.text = "%s　·　%s" % [_pawn.label(), _race_label()]
	_left_text.text = _left_summary()
	_refresh_bars()

	var use_health := _active == "health"
	_health.visible = use_health
	_body.visible = not use_health
	if use_health:
		_health.bind(_pawn, db)
	else:
		_body.text = _page_text(_active)


## 角色栏顶部两条：数值与文字同源；色阶由 StatBar 统一（满格绿 → 黄 → 红）
func _refresh_bars() -> void:
	if _mood_bar == null or _health_bar == null or _pawn == null:
		return
	var mood := clampf(_pawn.mood, 0.0, 1.0)
	var hp := 1.0
	if _pawn.health != null:
		hp = clampf(_pawn.health.efficiency(), 0.0, 1.0)
	_mood_bar.value = mood
	_health_bar.value = hp
	if _mood_label != null:
		_mood_label.text = "心情　%d%%　%s%s" % [int(round(mood * 100.0)),
			_pawn.mood_state, "（睡眠锁定）" if _pawn.mood_locked else ""]
	if _health_label != null:
		_health_label.text = "健康　%d%%" % int(round(hp * 100.0))


func _race_label() -> String:
	if _pawn != null and _pawn.kind_def != null:
		return Loc.def_label(str(_pawn.kind_def.get_field("race", "")), db)
	return ""


func _left_summary() -> String:
	var pawn := _pawn
	var lines := PackedStringArray()
	lines.append("身份　%s" % ("囚犯" if pawn.is_prisoner else "自由民"))
	lines.append("芯片　%s" % ("持有" if pawn.has_chip else "无"))
	lines.append("指挥权　%s" % ("有" if pawn.grants_command else "无"))
	lines.append("真实数据　%s" % ("有" if pawn.grants_true_data else "无"))
	lines.append("信任　%.2f" % pawn.trust)
	lines.append("")
	lines.append("当前行为　%s" % (pawn.current_task if not pawn.current_task.is_empty() else pawn.behavior_state))
	lines.append("")
	lines.append("特质")
	if pawn.traits.is_empty():
		lines.append("　无")
	else:
		for trait_name in pawn.traits:
			lines.append("　%s" % Loc.def_label(str(trait_name), db))
	return "\n".join(lines)


## 每页正文（bbcode）
func _page_text(page: String) -> String:
	match page:
		"bio":
			return _bio_text()
		"role":
			return _role_text()
		"record":
			return "[color=#99a6b8]尚未启用记录统计。\n\n[/color][color=#c9d3df]记录页需要先埋点：工作时间、睡眠、进食、战斗、倒地等累计计时。\n这批只做显示层，统计埋点排在下一批。[/color]"
	return ""


func _bio_text() -> String:
	var pawn := _pawn
	var rows := PackedStringArray()
	rows.append(_section("能力"))
	var rules := {}
	var rdef := db.get_def("SkillRules") if db != null else null
	if rdef != null:
		rules["xpTable"] = rdef.get_field("xpTable", [])
	var interest_names := ["无", "好奇", "狂热"]
	for pair in [["力量", "Strength"], ["韧性", "Toughness"], ["制作", "Crafting"],
			["建造", "Construction"], ["智识", "Intellect"]]:
		var key := str(pair[1])
		var value := pawn.get_raw_ability(key) if pawn.grants_true_data else pawn.get_display_ability(key)
		var interest := str(interest_names[clampi(pawn.interest_of(key), 0, 2)])
		rows.append(_kv(str(pair[0]), "%.1f　兴趣 %s　升级 %.0f%%" % [
			value, interest, pawn.ability_progress(key, rules) * 100.0]))
	rows.append("宣称值在生成时固化，成长只更新真实值")
	rows.append(_kv("移动速度", "%.2f" % pawn.move_speed))
	if pawn.kind_def != null:
		var race := db.get_def(str(pawn.kind_def.get_field("race", "")))
		if race != null:
			rows.append(_kv("舒适温度", "%.0f°C ~ %.0f°C" % [
				float(race.get_field("comfortMin", 15.0)),
				float(race.get_field("comfortMax", 26.0))]))

	rows.append("")
	rows.append(_section("想法"))
	rows.append(_kv("心情", "%d%% → 目标 %d%%（%s）" % [
		int(round(pawn.mood * 100.0)), int(round(pawn.mood_target * 100.0)), pawn.mood_state]))
	if pawn.active_thoughts.is_empty():
		rows.append("[color=#99a6b8]　无活跃想法[/color]")
	for entry in pawn.active_thoughts:
		var remaining := float(entry.get("remaining", 0.0))
		var tail := "" if remaining <= 0.0 else "（%d 秒）" % int(round(remaining))
		rows.append(_kv(str(entry.get("label", "")), "%+.2f%s" % [
			float(entry.get("mood", 0.0)), tail]))
	rows.append("")
	rows.append(_section("需求"))
	if pawn.needs.is_empty():
		rows.append("[color=#99a6b8]　无需求条目[/color]")
	for need_name in pawn.needs.keys():
		var state: Dictionary = pawn.needs[need_name]
		var value := float(state.get("value", 0.0))
		var critical := float(state.get("critical_threshold", 0.0))
		var color := "#6cc27a"
		if value < critical:
			color = "#d95c52"
		elif value < 0.33:
			color = "#d95c52"
		elif value < 0.66:
			color = "#dcb84d"
		rows.append(_kv(Loc.def_label(str(need_name), db),
			"[color=%s]%d%%[/color]" % [color, int(round(value * 100.0))]))

	rows.append("")
	rows.append(_section("状态效果"))
	if pawn.hediffs.is_empty():
		rows.append("[color=#99a6b8]　无[/color]")
	else:
		for item in pawn.hediffs:
			var hediff := item as Hediff
			if hediff != null:
				rows.append(_kv(hediff.label(db), "效率 ×%.2f" % hediff.efficiency()))
	return "\n".join(rows)


func _role_text() -> String:
	var pawn := _pawn
	var rows := PackedStringArray()
	var slot_names := {"head": "头部", "torso": "躯干", "legs": "腿部", "feet": "脚部"}
	rows.append(_section("栏位"))
	for slot in ["head", "torso", "legs", "feet"]:
		var worn := pawn.gear_in_slot(slot, db)
		if worn.is_empty():
			rows.append(_kv(str(slot_names[slot]), "[color=#99a6b8]（空）[/color]"))
		else:
			rows.append(_kv(str(slot_names[slot]), Loc.def_label(worn, db)))
	rows.append("")
	rows.append(_section("合计"))
	rows.append(_kv("保暖", "+%d °C" % int(pawn.insulation(db))))
	rows.append(_kv("护甲", "%d%%" % int(round(pawn.armor(db) * 100.0))))
	rows.append(_kv("移速", "×%.2f" % (1.0 + pawn.gear_mod("moveSpeed", db))))
	var weapons := PackedStringArray()
	var chips := PackedStringArray()
	for item in pawn.gear:
		var def: RingDef = db.get_def(str(item)) if db != null else null
		if def == null:
			continue
		if def.def_type == "WeaponDef":
			weapons.append(Loc.def_label(str(item), db))
		elif def.def_type == "ChipDef":
			chips.append(Loc.def_label(str(item), db))
	if not weapons.is_empty():
		rows.append("")
		rows.append(_section("手持"))
		rows.append("　· " + "、".join(weapons))
	if not chips.is_empty():
		rows.append("")
		rows.append(_section("芯片"))
		rows.append("　· " + "、".join(chips))
	return "\n".join(rows)


func _section(title: String) -> String:
	return "[color=#7f8fa3]── %s ──[/color]" % title


func _kv(key: String, value: String) -> String:
	return "　%s　%s" % [key, value]
