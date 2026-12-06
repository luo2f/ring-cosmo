## Ring Cosmo · 底部全宽主标签栏（抄 RimWorld MainTabWindow 底栏）
## 横贯屏幕底部：左起标签按钮 + 右侧提示文字；面板统一从底栏上沿向上弹出。
## 新增页签只往 TABS 加一行；按钮宽度由可用宽度与数量自动算，永不重叠。
class_name BottomBar
extends Control

signal tab_pressed(tab: String)

## 页签表：id 与 game_screen.active_tab 对应，key 指向 KeyBindings.HINTS
const TABS: Array[Dictionary] = [
	{"id": "build", "label": "建筑规划", "key": "tab_build"},
	{"id": "work", "label": "工作", "key": "tab_work"},
	{"id": "crew", "label": "人员", "key": "tab_crew"},
	{"id": "restrict", "label": "管制", "key": ""},
]

## 底栏高度与内边距（贴屏幕底边）
const BAR_H := 38.0
const PAD := 8.0
const GAP := 4.0
## 标签固定宽上限；标签少时也不拉得过长
const BTN_MAX_W := 128.0

const COLOR_BAR := Color(0.055, 0.075, 0.105, 0.98)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_NORMAL := Color(0.10, 0.14, 0.19, 1.0)
const COLOR_HOVER := Color(0.16, 0.22, 0.30, 1.0)
const COLOR_ACTIVE := Color(0.46, 0.40, 0.12, 1.0)       # RimWorld 当前标签的土黄色
const COLOR_ACTIVE_TEXT := Color(1.0, 0.96, 0.72, 1.0)
const COLOR_TEXT := Color(0.80, 0.88, 0.96, 1.0)

var _buttons: Dictionary = {}
var _hint: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 全宽：铺满 UI 层，底栏本体只占最下一条，其余区域不拦事件
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	resized.connect(_relayout)
	_relayout()


## 当前页签（"" = 全部收起）
func set_active(tab: String) -> void:
	for id in _buttons.keys():
		var button := _buttons[id] as Button
		button.button_pressed = str(id) == tab
		var active := str(id) == tab
		button.add_theme_color_override("font_color",
			COLOR_ACTIVE_TEXT if active else COLOR_TEXT)


## 底栏顶边 Y（屏幕坐标）：面板统一从这里往上弹
func panel_top() -> float:
	return size.y - BAR_H


## 提示文字的左边界：标签排完之后
func bar_right() -> float:
	var count := _buttons.size()
	var btn_w := _button_width(count)
	return PAD + (btn_w + GAP) * float(count) - GAP if count > 0 else PAD


## 提示文字的垂直中心 Y
func bar_center_y() -> float:
	return size.y - BAR_H * 0.5


func button_count() -> int:
	return _buttons.size()


# ---------- 构建与布局 ----------

func _build() -> void:
	for entry in TABS:
		var button := Button.new()
		button.text = str(entry["label"]) + KeyBindings.hint(str(entry["key"]))
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.add_theme_font_size_override("font_size", 16)
		button.add_theme_color_override("font_color", COLOR_TEXT)
		button.add_theme_color_override("font_pressed_color", COLOR_ACTIVE_TEXT)
		button.add_theme_stylebox_override("normal", _box(COLOR_NORMAL, COLOR_BORDER))
		button.add_theme_stylebox_override("hover", _box(COLOR_HOVER, COLOR_BORDER))
		button.add_theme_stylebox_override("pressed", _box(COLOR_ACTIVE, COLOR_ACTIVE_TEXT))
		button.add_theme_stylebox_override("hover_pressed", _box(COLOR_ACTIVE, COLOR_ACTIVE_TEXT))
		button.pressed.connect(_on_pressed.bind(str(entry["id"])))
		add_child(button)
		_buttons[str(entry["id"])] = button

	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color(0.58, 0.66, 0.76, 1.0))
	add_child(_hint)


func _button_width(count: int) -> float:
	if count <= 0:
		return BTN_MAX_W
	return minf(BTN_MAX_W, (size.x - PAD * 2.0 - GAP * float(count - 1)) / float(count))


func _relayout() -> void:
	if _buttons.is_empty():
		return
	var btn_w := _button_width(_buttons.size())
	var btn_h := BAR_H - 6.0
	var x := PAD
	var top := panel_top()
	var y := top + 3.0
	for entry in TABS:
		var button := _buttons.get(str(entry["id"])) as Button
		if button == null:
			continue
		button.position = Vector2(x, y)
		button.size = Vector2(btn_w, btn_h)
		x += btn_w + GAP

	if _hint != null:
		_hint.position = Vector2(x + 6.0, top + 9.0)
		_hint.size = Vector2(maxf(0.0, size.x - x - PAD - 6.0), BAR_H - 12.0)


func set_hint(text: String) -> void:
	if _hint != null:
		_hint.text = text


func _draw() -> void:
	if _buttons.is_empty():
		return
	var bar_top := panel_top()
	draw_rect(Rect2(Vector2(0, bar_top), Vector2(size.x, BAR_H)), COLOR_BAR, true)
	draw_rect(Rect2(Vector2(0, bar_top), Vector2(size.x, BAR_H)), COLOR_BORDER, false, 1.0)


func _on_pressed(tab: String) -> void:
	tab_pressed.emit(tab)


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	return box
