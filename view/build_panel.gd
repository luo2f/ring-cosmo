## Ring Cosmo · 建筑面板（Architect）
## 形态照 RimWorld MainTabWindow_Architect（截图 1/6/10 实测）：
##   - 屏幕左侧贴出一个 **2 列文字分类按钮网格**（结构/生产/家具…），紧贴底栏上沿；
##   - 选中分类后，在**底栏上方的横排**列出该类设施卡（上图下名），随分类切换。
## 根节点铺满视口但 MOUSE_FILTER_IGNORE，只有分类按钮与设施卡接收点击，其余穿透到世界。
## 只负责挑选设施：点卡片 emit item_picked，建造逻辑在 BuildGhost。
extends Control
class_name BuildPanel

signal item_picked(def_name: String)
## 常驻命令卡：cancel（取消当前操作）/ deconstruct（进入拆除模式）
signal command_picked(command: String)
## 分类切换后卡片条宽度/分类网格高度会变，外部据此重贴底栏
signal layout_changed

# 左侧分类网格：4 列图标格（上图形下字），版式对齐 P0-3 名册
const CAT_COLS := 4
const CAT_BTN_W := 44.0
const CAT_BTN_H := 46.0
const CAT_GAP := 2.0
const CAT_PAD := 6.0
const CAT_OFFSET_X := 24.0
const CAT_ICON := 18.0

# 底栏上方设施卡条
const CARD_W := 64.0
const CARD_H := 66.0
const CARD_GAP := 4.0
const CARD_PAD := 5.0
const CARD_ICON := 30.0
## 常驻命令卡：不管切到哪个分类都在卡条最左边（照 RimWorld 每页都有的取消/拆除）
const COMMANDS: Array = [
	["cancel", "取消", "cancel"],
	["deconstruct", "拆除", "demolish"],
]
const COMMAND_COUNT := 2

const COLOR_BG := Color(0.055, 0.075, 0.105, 0.98)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_LINE := Color(0.20, 0.26, 0.33, 1.0)
const COLOR_NORMAL := Color(0.09, 0.13, 0.19, 0.96)
const COLOR_HOVER := Color(0.15, 0.21, 0.30, 0.98)
const COLOR_ACTIVE := Color(0.46, 0.40, 0.12, 1.0)
const COLOR_ACTIVE_TEXT := Color(1.0, 0.96, 0.72, 1.0)
const COLOR_TEXT := Color(0.84, 0.90, 0.97, 1.0)
const COLOR_DIM := Color(0.58, 0.67, 0.78, 1.0)
const COLOR_COST := Color(0.86, 0.76, 0.45, 1.0)

var db: DefDatabase = null
var picked: String = ""
## 底栏上沿 y（由 game_screen._layout_ui 注入），面板贴着它向上生长
var bar_top: float = 0.0
## 通用悬停说明：由 game_screen 建一份，名册 / 工作栏 / 建筑栏共用
var tooltip: UiTooltip = null

var _cat_panel: Panel = null
var _card_panel: Panel = null
var _buttons: Dictionary = {}     # def_name -> Button
var _command_buttons: Dictionary = {}  # command key -> Button
var _tab_buttons: Dictionary = {} # category defName -> Button
var _tab_glyphs: Dictionary = {}  # category defName -> Icon
var _tab_labels: Dictionary = {}  # category defName -> Label
var _cat_of: Dictionary = {}      # def_name -> category defName
var _cats: Array = []             # 有设施的分类，按 order 升序
var _rows_of: Dictionary = {}     # category -> def_name 数组（按 uiOrder）
var _selected_cat := ""
var _hovered: String = ""
## 当前悬停目标：cat:X / cmd:X / def:X，用来判定是否需要重设说明
var _hover_at := ""
## 最近一次鼠标位置（事件坐标）：注入测试下 get_global_mouse_position 不随事件更新
var _mouse_pos := Vector2.ZERO
## 滑入偏移：弹出时从 +24 回到 0，两块面板一起向上走
var _slide := 0.0


# ---------- 设施图标（自绘几何占位，项目无美术资源） ----------

class Icon extends Control:
	var kind := ""
	var tint := Color(0.82, 0.88, 0.95, 1.0)

	func _init(kind_name: String, color: Color) -> void:
		kind = kind_name
		tint = color
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var p := minf(w, h) * 0.14
		var rect := Rect2(Vector2(p, p), Vector2(w - p * 2.0, h - p * 2.0))
		var lw := maxf(1.0, minf(w, h) * 0.07)
		var mid := minf(rect.size.x, rect.size.y)
		match kind:
			"wall":
				draw_rect(rect, tint, true)
				draw_rect(rect.grow(-lw * 1.8), Color(tint.r, tint.g, tint.b, 0.28), true)
			"door":
				draw_rect(rect, tint, false, lw * 1.3)
				draw_line(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y),
					Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y), tint, lw)
			"frame":
				draw_rect(rect, tint, false, lw)
				draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.5),
					Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.5), tint, lw)
				draw_line(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y),
					Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y), tint, lw)
			"gear":
				var gc := rect.get_center()
				draw_circle(gc, mid * 0.34, tint)
				draw_circle(gc, mid * 0.15, Color(0.06, 0.08, 0.11, 1.0))
				for i in range(8):
					var a := TAU * float(i) / 8.0
					var dir := Vector2(cos(a), sin(a))
					draw_line(gc + dir * mid * 0.34, gc + dir * mid * 0.48, tint, lw * 1.2)
			"bed":
				var frame_rect := Rect2(rect.position + Vector2(0, rect.size.y * 0.2),
					Vector2(rect.size.x, rect.size.y * 0.6))
				draw_rect(frame_rect, tint, false, lw)
				draw_rect(Rect2(frame_rect.position + Vector2(lw, lw),
					Vector2(frame_rect.size.x * 0.26, frame_rect.size.y - lw * 2.0)), tint, true)
			"bolt":
				draw_colored_polygon(PackedVector2Array([
					Vector2(rect.position.x + rect.size.x * 0.60, rect.position.y),
					Vector2(rect.position.x + rect.size.x * 0.24, rect.position.y + rect.size.y * 0.56),
					Vector2(rect.position.x + rect.size.x * 0.50, rect.position.y + rect.size.y * 0.56),
					Vector2(rect.position.x + rect.size.x * 0.38, rect.position.y + rect.size.y),
					Vector2(rect.position.x + rect.size.x * 0.78, rect.position.y + rect.size.y * 0.40),
					Vector2(rect.position.x + rect.size.x * 0.52, rect.position.y + rect.size.y * 0.40),
				]), tint)
			"crosshair":
				var cc := rect.get_center()
				draw_arc(cc, mid * 0.38, 0.0, TAU, 28, tint, lw * 1.2)
				draw_line(cc - Vector2(mid * 0.5, 0), cc + Vector2(mid * 0.5, 0), tint, lw)
				draw_line(cc - Vector2(0, mid * 0.5), cc + Vector2(0, mid * 0.5), tint, lw)
			"crate":
				draw_rect(rect, tint, false, lw)
				draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.33),
					Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.33), tint, lw)
				draw_line(Vector2(rect.get_center().x, rect.position.y),
					Vector2(rect.get_center().x, rect.position.y + rect.size.y), tint, lw)
			"drop":
				draw_circle(Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.64),
					mid * 0.30, tint)
				draw_colored_polygon(PackedVector2Array([
					Vector2(rect.get_center().x, rect.position.y + rect.size.y * 0.05),
					Vector2(rect.get_center().x - mid * 0.24, rect.position.y + rect.size.y * 0.55),
					Vector2(rect.get_center().x + mid * 0.24, rect.position.y + rect.size.y * 0.55),
				]), tint)
			"arrow":
				draw_colored_polygon(PackedVector2Array([
					Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y),
					Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.88),
					Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.62),
					Vector2(rect.position.x, rect.position.y + rect.size.y * 0.88),
				]), tint)
			"cancel":
				var a1 := rect.position + Vector2(lw * 1.2, lw * 1.2)
				var a2 := rect.position + rect.size - Vector2(lw * 1.2, lw * 1.2)
				draw_line(a1, a2, tint, lw * 1.8)
				draw_line(Vector2(a2.x, a1.y), Vector2(a1.x, a2.y), tint, lw * 1.8)
			"demolish":
				draw_rect(rect, tint, false, lw)
				draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.34),
					Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.34), tint, lw)
				draw_line(Vector2(rect.position.x, rect.position.y + rect.size.y * 0.67),
					Vector2(rect.position.x + rect.size.x, rect.position.y + rect.size.y * 0.67), tint, lw)
				draw_line(Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y),
					Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y), tint, lw)
				draw_line(rect.position + Vector2(rect.size.x * 0.1, rect.size.y * 0.1),
					rect.position + Vector2(rect.size.x * 0.9, rect.size.y * 0.9), tint, lw * 1.8)
			_:
				draw_circle(rect.get_center(), mid * 0.12, tint)
				draw_circle(rect.get_center() + Vector2(0, mid * 0.3), mid * 0.12, tint)


const CAT_GLYPH: Dictionary = {
	"CatStructure": "wall", "CatProduction": "gear", "CatFurniture": "bed",
	"CatPower": "bolt", "CatSecurity": "crosshair", "CatStorage": "crate",
	"CatLife": "drop", "CatShip": "arrow", "Misc": "dot",
}


func setup(database: DefDatabase, tip: UiTooltip = null) -> void:
	db = database
	tooltip = tip
	_build()
	visible = false


func _build() -> void:
	# 根铺满但穿透：只有按钮本身吃点击
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_cat_panel = Panel.new()
	_cat_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_cat_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(_cat_panel)

	_card_panel = Panel.new()
	_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_card_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(_card_panel)

	var rows: Array = []
	for entry in db.get_by_type("StructureDef"):
		var row := db.get_def(str(entry))
		if row == null:
			push_warning("[BuildPanel] 取不到设施 Def：%s" % str(entry))
			continue
		rows.append(row)
	rows.sort_custom(_sort_rows)
	for row in rows:
		_add_item(row)

	_build_commands()
	_build_tabs()
	_select_category(_cats[0] if not _cats.is_empty() else "")


func _panel_style() -> StyleBoxFlat:
	return UiStyle.panel(COLOR_BG, COLOR_BORDER, 0)


func _sort_rows(a: RingDef, b: RingDef) -> bool:
	var ca := _cat_order(str(a.get_field("category", "Misc")))
	var cb := _cat_order(str(b.get_field("category", "Misc")))
	if ca != cb:
		return ca < cb
	var oa := float(a.get_field("uiOrder", 2999.0))
	var ob := float(b.get_field("uiOrder", 2999.0))
	if not is_equal_approx(oa, ob):
		return oa < ob
	return a.def_name < b.def_name


func _cat_order(cat_name: String) -> int:
	var cat := db.get_def(cat_name) if db != null else null
	if cat == null:
		return 1 << 20
	return int(cat.get_field("order", 100))


## 左侧分类网格：只出有设施的分类，2 列文字按钮
func _build_tabs() -> void:
	var counts := {}
	for def_name in _cat_of.keys():
		var cat := str(_cat_of[def_name])
		counts[cat] = int(counts.get(cat, 0)) + 1
	var names: Array = []
	for entry in db.get_by_type("BuildCategoryDef"):
		if counts.has(str(entry)):
			names.append(str(entry))
	names.sort_custom(func(a, b): return _cat_order(a) < _cat_order(b))
	_cats = names

	for i in range(_cats.size()):
		var cat_name := str(_cats[i])
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.text = ""
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, _cat_style("pressed" if state.contains("pressed") else state))
		button.pressed.connect(_select_category.bind(cat_name))

		var glyph := Icon.new(str(CAT_GLYPH.get(cat_name, "dot")), COLOR_DIM)
		glyph.position = Vector2((CAT_BTN_W - CAT_ICON) * 0.5, 4.0)
		glyph.size = Vector2(CAT_ICON, CAT_ICON)
		button.add_child(glyph)

		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = Loc.def_label(cat_name, db)
		label.position = Vector2(1.0, 24.0)
		label.size = Vector2(CAT_BTN_W - 2.0, 14.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", COLOR_DIM)
		button.add_child(label)

		_cat_panel.add_child(button)
		_tab_buttons[cat_name] = button
		_tab_glyphs[cat_name] = glyph
		_tab_labels[cat_name] = label


func _cat_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_border_width_all(1)
	style.set_content_margin_all(0)
	match state:
		"normal":
			style.bg_color = COLOR_NORMAL
			style.border_color = Color(0.20, 0.28, 0.37, 1.0)
		"hover":
			style.bg_color = COLOR_HOVER
			style.border_color = COLOR_BORDER
		_:
			style.bg_color = COLOR_ACTIVE
			style.border_color = Color(0.78, 0.64, 0.28, 1.0)
	return style


## 切分类：卡片条换成该类的卡
func _select_category(cat_name: String) -> void:
	if cat_name.is_empty():
		return
	_selected_cat = cat_name
	var list: Array = _rows_of.get(cat_name, [])
	for def_name in _buttons.keys():
		var button := _buttons[def_name] as Button
		if button != null:
			button.visible = list.has(def_name)
	for key in _tab_buttons.keys():
		var tab := _tab_buttons[key] as Button
		if tab != null:
			tab.button_pressed = str(key) == cat_name
		var on := str(key) == cat_name
		var glyph := _tab_glyphs.get(key) as Icon
		if glyph != null:
			glyph.tint = COLOR_ACTIVE_TEXT if on else COLOR_DIM
			glyph.queue_redraw()
		var label := _tab_labels.get(key) as Label
		if label != null:
			label.add_theme_color_override("font_color", COLOR_ACTIVE_TEXT if on else COLOR_DIM)
	_clear_hover()
	_layout()


## 悬停说明：每帧用最近一次鼠标事件坐标对一遍按钮矩形，不依赖 mouse_entered 的抖动。
## key 形如 cat:X / def:X / cmd:X；换目标才重设，同一目标不重复刷。
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_pos = (event as InputEventMouse).position


func _process(_delta: float) -> void:
	if not visible:
		_hover_at = ""
		return
	var p := _mouse_pos
	var key := ""
	for cat_name in _tab_buttons.keys():
		var tab := _tab_buttons[cat_name] as Button
		if tab != null and tab.visible and tab.get_global_rect().has_point(p):
			key = "cat:%s" % str(cat_name)
			break
	if key.is_empty():
		for cmd_key in _command_buttons.keys():
			var cmd := _command_buttons[cmd_key] as Button
			if cmd != null and cmd.visible and cmd.get_global_rect().has_point(p):
				key = "cmd:%s" % str(cmd_key)
				break
	if key.is_empty():
		for def_name in _buttons.keys():
			var card := _buttons[def_name] as Button
			if card != null and card.visible and card.get_global_rect().has_point(p):
				key = "def:%s" % str(def_name)
				break
	if key == _hover_at:
		return
	_hover_at = key
	if key.is_empty():
		_clear_hover()
	elif key.begins_with("cat:"):
		_show_cat_tip(key.substr(4))
	elif key.begins_with("cmd:"):
		_show_cmd_tip(key.substr(4))
	else:
		_hovered = key.substr(4)
		_fill_tooltip(_hovered)


func _show_cat_tip(cat_name: String) -> void:
	if tooltip == null:
		return
	_hovered = ""
	var body := Loc.t("ui.glossary.category.%s.body" % cat_name, "")
	tooltip.show_tip(Loc.def_label(cat_name, db), body, _mouse_pos)


func _show_cmd_tip(cmd_key: String) -> void:
	if tooltip == null:
		return
	_hovered = ""
	var body := "取消当前建造或拆除。" if cmd_key == "cancel" else "进入拆除模式，点设施即拆。"
	var title := "取消" if cmd_key == "cancel" else "拆除"
	for entry in COMMANDS:
		if str(entry[0]) == cmd_key:
			title = str(entry[1])
	tooltip.show_tip(title, body, _mouse_pos)


## 外部（_layout_ui）改了 bar_top 后重排；不 emit layout_changed，避免递归
func relayout() -> void:
	_layout()


## 分类网格与卡条中较高的那块的高度，供左下状态栏让位
func panel_height() -> float:
	var rows := int(ceil(float(maxi(1, _cats.size())) / float(CAT_COLS)))
	var cat_h := float(rows) * CAT_BTN_H + float(maxi(0, rows - 1)) * CAT_GAP + CAT_PAD * 2.0
	var strip_h := CARD_H + CARD_PAD * 2.0
	return maxf(cat_h, strip_h)


## 定位：分类网格贴左边、卡片条贴其右侧，两者底边都压在底栏上沿
func _layout() -> void:
	var n := maxi(1, _cats.size())
	var rows := int(ceil(float(n) / float(CAT_COLS)))
	var cat_h := float(rows) * CAT_BTN_H + float(rows - 1) * CAT_GAP + CAT_PAD * 2.0
	var cat_w := float(CAT_COLS) * CAT_BTN_W + float(CAT_COLS - 1) * CAT_GAP + CAT_PAD * 2.0

	_cat_panel.position = Vector2(CAT_OFFSET_X, bar_top - cat_h + _slide)
	_cat_panel.size = Vector2(cat_w, cat_h)
	for i in range(_cats.size()):
		var button := _tab_buttons.get(str(_cats[i])) as Button
		if button == null:
			continue
		var col := i % CAT_COLS
		var row := int(i / CAT_COLS)
		button.position = Vector2(CAT_PAD + float(col) * (CAT_BTN_W + CAT_GAP),
			CAT_PAD + float(row) * (CAT_BTN_H + CAT_GAP))
		button.size = Vector2(CAT_BTN_W, CAT_BTN_H)

	var list: Array = _rows_of.get(_selected_cat, [])
	var total := COMMAND_COUNT + list.size()
	var strip_h := CARD_H + CARD_PAD * 2.0
	var strip_w := float(total) * CARD_W \
		+ float(maxi(0, total - 1)) * CARD_GAP + CARD_PAD * 2.0
	_card_panel.position = Vector2(CAT_OFFSET_X + cat_w + 6.0, bar_top - strip_h + _slide)
	_card_panel.size = Vector2(strip_w, strip_h)

	# 常驻命令卡固定在最左
	for i in range(COMMANDS.size()):
		var cmd := _command_buttons.get(str(COMMANDS[i][0])) as Button
		if cmd == null:
			continue
		cmd.position = Vector2(CARD_PAD + float(i) * (CARD_W + CARD_GAP), CARD_PAD)
		cmd.size = Vector2(CARD_W, CARD_H)

	for i in range(list.size()):
		var card := _buttons.get(str(list[i])) as Button
		if card == null:
			continue
		card.position = Vector2(CARD_PAD + float(i + COMMAND_COUNT) * (CARD_W + CARD_GAP), CARD_PAD)
		card.size = Vector2(CARD_W, CARD_H)


## 常驻命令卡：取消 / 拆除，任何分类下都在，位置见 _layout
func _build_commands() -> void:
	for entry in COMMANDS:
		var key := str(entry[0])
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.text = ""
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, _card_style(state))
		button.pressed.connect(func() -> void: command_picked.emit(key))

		var tint := Color(0.80, 0.83, 0.88, 1.0) if key == "cancel" \
			else Color(0.93, 0.53, 0.47, 1.0)
		var glyph := Icon.new(str(entry[2]), tint)
		glyph.position = Vector2((CARD_W - CARD_ICON) * 0.5, 6.0)
		glyph.size = Vector2(CARD_ICON, CARD_ICON)
		button.add_child(glyph)

		var label := Label.new()
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = str(entry[1])
		label.position = Vector2(2.0, 38.0)
		label.size = Vector2(CARD_W - 4.0, 15.0)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", tint)
		button.add_child(label)

		_card_panel.add_child(button)
		_command_buttons[key] = button


func _add_item(def: RingDef) -> void:
	var def_name := def.def_name
	var cat := str(def.get_field("category", "Misc"))
	if not _rows_of.has(cat):
		_rows_of[cat] = []
	(_rows_of[cat] as Array).append(def_name)

	var button := Button.new()
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.text = ""
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _card_style(state))
	button.pressed.connect(_on_item_pressed.bind(def_name))

	# 上：图标（居中）
	var glyph := Icon.new(_item_glyph(def), COLOR_TEXT)
	glyph.position = Vector2((CARD_W - CARD_ICON) * 0.5, 6.0)
	glyph.size = Vector2(CARD_ICON, CARD_ICON)
	button.add_child(glyph)

	# 下：名称（居中单行）
	var name_label := Label.new()
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.text = Loc.def_label(def_name, db)
	name_label.position = Vector2(2.0, 38.0)
	name_label.size = Vector2(CARD_W - 4.0, 15.0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 12)
	name_label.add_theme_color_override("font_color", COLOR_TEXT)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	button.add_child(name_label)

	# 造价：贴卡片底部一行小字，悬停还有详细 tooltip
	var cost_label := Label.new()
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.text = _cost_text(def)
	cost_label.position = Vector2(2.0, 53.0)
	cost_label.size = Vector2(CARD_W - 4.0, 12.0)
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cost_label.add_theme_font_size_override("font_size", 10)
	cost_label.add_theme_color_override("font_color", COLOR_COST)
	cost_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cost_label.clip_text = true
	button.add_child(cost_label)

	_card_panel.add_child(button)
	_buttons[def_name] = button
	_cat_of[def_name] = cat


func _card_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_border_width_all(1)
	style.set_content_margin_all(0)
	match state:
		"normal":
			style.bg_color = COLOR_NORMAL
			style.border_color = Color(0.20, 0.28, 0.37, 1.0)
		"hover":
			style.bg_color = COLOR_HOVER
			style.border_color = COLOR_BORDER
		_:
			style.bg_color = COLOR_ACTIVE
			style.border_color = Color(0.78, 0.64, 0.28, 1.0)
	return style


## 设施图标：结构按 layer 分（墙/门/基架），其余按所属分类
func _item_glyph(def: RingDef) -> String:
	match str(def.get_field("layer", "structure")):
		"wall":
			return "wall"
		"door":
			return "door"
		"frame":
			return "frame"
	return str(CAT_GLYPH.get(str(def.get_field("category", "Misc")), "dot"))


## 造价一行：按材质换算后的有效造价（零件4 / 钢材20 …）。
func _cost_text(def: RingDef) -> String:
	var cost := StructureCost.of(def, db)
	if cost.is_empty():
		return "—"
	var parts := PackedStringArray()
	for key in cost.keys():
		parts.append("%s%d" % [_cost_label(str(key)), int(float(cost[key]))])
	return " ".join(parts)


# ---------- 交互 ----------

## 外部（右键 / Esc 取消建造）同步清空选中，不触发 item_picked。
func clear_pick() -> void:
	_set_picked("")


func open() -> void:
	visible = true
	_set_picked("")
	_layout()


func close() -> void:
	visible = false
	_clear_hover()


## 弹出：两块面板从底栏下方 24px 处向上滑到位
func slide_in() -> void:
	_slide = UiMotion.SLIDE_DIST
	_layout()
	UiMotion.tween_value(self, func(v: float) -> void:
		_slide = v
		_layout(), UiMotion.SLIDE_DIST, 0.0)


func _set_picked(def_name: String) -> void:
	picked = def_name
	for key in _buttons.keys():
		var button := _buttons[key] as Button
		if button != null:
			button.button_pressed = key == def_name


func _on_item_pressed(def_name: String) -> void:
	if picked == def_name:
		_set_picked("")
		item_picked.emit("")
		return
	_set_picked(def_name)
	item_picked.emit(def_name)


func _clear_hover() -> void:
	_hovered = ""
	if tooltip != null:
		tooltip.hide_tip()


func _fill_tooltip(def_name: String) -> void:
	if db == null or tooltip == null:
		return
	var def := db.get_def(def_name)
	if def == null:
		return
	var lines := PackedStringArray()
	lines.append("工作量 %d" % int(float(def.get_field("workAmount", 0.0))))
	lines.append_array(_detail_lines(def))
	tooltip.show_tip(Loc.def_label(def_name, db), "\n".join(lines), _mouse_pos)


func _detail_lines(def: RingDef) -> PackedStringArray:
	var out := PackedStringArray()
	var size := _def_size(def)
	out.append("占地 %d×%d" % [int(size.x), int(size.y)])
	var function := str(def.get_field("functionHint", ""))
	if not function.is_empty():
		out.append("功能 %s" % Loc.ref_label(function, db))
	var power := float(def.get_field("powerDraw", 0.0))
	out.append("电力 %d" % int(-power))
	out.append("质量 %.0f" % float(def.get_field("mass", 0.0)))
	var ports: Array = def.get_field("pipePorts", [])
	if ports.is_empty():
		out.append("管线 无")
	else:
		var names := PackedStringArray()
		for port in ports:
			names.append(Loc.ref_label(str(port), db))
		out.append("管线 %s" % "、".join(names))
	if bool(def.get_field("passable", false)):
		out.append("通行 可通行（速度 ×%.2f）" % float(def.get_field("moveSpeedMultiplier", 1.0)))
	else:
		out.append("通行 不可通行")
	var capacity := float(def.get_field("capacity", 0.0))
	if capacity > 0.0:
		out.append("容量 %.0f" % capacity)
	var heat := float(def.get_field("heatOutput", 0.0))
	if heat > 0.0:
		var tr := db.get_def("ThermalRules") if db != null else null
		var per := float(tr.get_field("heatPerSource", 4.0)) if tr != null else 4.0
		out.append("热源 %d 档（目标温度 +%.0f°C）" % [int(round(heat)), heat * per])
	var insul := float(def.get_field("insulation", 0.0))
	if insul > 0.0:
		out.append("隔热 %d%%" % int(round(insul * 100.0)))
	var beauty := float(def.get_field("beauty", 0.0))
	if not is_equal_approx(beauty, 0.0):
		out.append("基础美观 %+d" % int(round(beauty)))
	var aura := float(def.get_field("beautyAura", 1.0))
	if not is_equal_approx(aura, 1.0):
		out.append("同舱美观乘区 ×%.2f" % aura)
	var material := str(def.get_field("material", ""))
	if not material.is_empty():
		var mat := db.get_def(material) if db != null else null
		var mult := float(mat.get_field("beautyMult", 1.0)) if mat != null else 1.0
		out.append("材质 %s（美观 ×%.2f）" % [Loc.ref_label(material, db), mult])
	var hp := float(def.get_field("hp", 0.0))
	if hp > 0.0:
		out.append("耐久 %.0f" % hp)
	if bool(def.get_field("vent", false)):
		out.append("通风孔：两侧舱快速均温，仍阻断通行")
	if bool(def.get_field("flammable", false)):
		out.append("可燃：燃点 %d°C，超出越多越易点燃" % int(round(float(def.get_field("ignitionC", 60.0)))))
	var cost := StructureCost.of(def, db)
	if not cost.is_empty():
		var parts := PackedStringArray()
		for key in cost.keys():
			parts.append("%s %d" % [_cost_label(str(key)), int(float(cost[key]))])
		out.append("造价 %s" % "、".join(parts))
	return out


const COST_NAMES: Dictionary = {
	"materials": "材料", "steel": "钢材", "components": "零件", "fuel": "燃料",
}


func _cost_label(key: String) -> String:
	return str(COST_NAMES.get(key, key))


func _def_size(def: RingDef) -> Vector2i:
	var raw: Variant = def.get_field("size", [1, 1])
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i.ONE
