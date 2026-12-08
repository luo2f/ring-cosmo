## Ring Cosmo · 管制面板（作息设置）
## 底边栏「管制」按钮打开；列出全部乘员，植入芯片者可调作息（入睡 / 起床游戏小时），
## 无芯片者只读展示（芯片是管控权的来源，没有芯片改不了）。
## 自绘面板、点外关闭（同 SettingsPanel 的做法）。
class_name RestrictPanel
extends Control

const PANEL_SIZE := Vector2(400.0, 0.0)   # 高度随行数自适应
const COLOR_BORDER := Color(0.30, 0.42, 0.55, 0.95)
const COLOR_TITLE := Color(0.95, 0.97, 1.0)
const COLOR_TEXT := Color(0.86, 0.90, 0.96)
const COLOR_DIM := Color(0.60, 0.68, 0.78)
## 弹出：与其它底部面板同参数，下移 24px 再上滑 160ms
const SLIDE_DIST := 24.0
const SLIDE_TIME := 0.16

var _panel: Panel = null
var _rows_root: VBoxContainer = null
var _slide_tween: Tween = null
## 面板底边锚点（屏幕 Y）：由 game_screen 设为底栏上沿，open 时据此定位
var bottom_anchor: float = 862.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 同 FloatMenu：必须用 set_anchors_and_offsets_preset，否则点外关闭收不到事件
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func open(pawns: Array, db: DefDatabase = null) -> void:
	if _panel != null:
		_panel.queue_free()
	_panel = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.09, 0.13, 0.99)
	style.border_color = COLOR_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	# 内容尺寸要等子节点布局完才知道，先按锚点大体定位，末尾再精调一次
	_panel.position = Vector2(24.0, bottom_anchor - 140.0)

	# 标题 / 提示 / 行全部放进一个 VBox，不再手摆坐标
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.position = Vector2(16.0, 12.0)
	column.size = Vector2(PANEL_SIZE.x - 32.0, 0.0)
	_panel.add_child(column)

	var title := Label.new()
	title.text = "管制 · 作息"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	column.add_child(title)

	var hint := Label.new()
	hint.text = "到入睡时间芯片乘员自动去床睡下，到起床时间唤醒。"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	column.add_child(hint)

	_rows_root = VBoxContainer.new()
	_rows_root.add_theme_constant_override("separation", 12)
	column.add_child(_rows_root)

	for subject in pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		_make_row(_rows_root, pawn, db)
	# 面板高度随内容自适应
	await get_tree().process_frame
	var content := column.get_combined_minimum_size().y
	_panel.size = Vector2(PANEL_SIZE.x, content + 26.0)
	# 面板底边贴底栏上沿（参考图：管制面板从底栏上方弹出）
	_panel.position.y = bottom_anchor - _panel.size.y
	visible = true
	_slide_in()


## 自下向上滑入：面板本体下移 24px 再回位，与工作 / 人员 / 摘要面板同参数。
func _slide_in() -> void:
	if _panel == null:
		return
	var target := _panel.position
	_panel.position = target + Vector2(0.0, SLIDE_DIST)
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.tween_property(_panel, "position", target, SLIDE_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


## 面板高度，供左下状态栏让位
func panel_height() -> float:
	return _panel.size.y if _panel != null else 0.0


func _make_row(parent: Control, pawn: Pawn, db: DefDatabase) -> void:
	var chipped := pawn.has_chip
	var pawn_label := pawn.label()
	var name_label := Label.new()
	name_label.text = ("芯片 · %s" if chipped else "自由 · %s（不可管制）") % pawn_label
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color",
		COLOR_TEXT if chipped else COLOR_DIM)
	parent.add_child(name_label)

	if not chipped:
		return
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	parent.add_child(line)
	line.add_child(_make_hour_spinner(pawn, "sleep_hour", "入睡"))
	line.add_child(_make_hour_spinner(pawn, "wake_hour", "起床"))


## 一个「标签 − 时数 +」的横排：− / + 调整小时，跨午夜由判定逻辑处理。调用方自行 add_child。
func _make_hour_spinner(pawn: Pawn, field: String, label: String) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var name := Label.new()
	name.text = label
	name.add_theme_font_size_override("font_size", 13)
	name.add_theme_color_override("font_color", COLOR_DIM)
	box.add_child(name)
	var minus := Button.new()
	minus.text = "−"
	minus.focus_mode = Control.FOCUS_NONE
	minus.add_theme_font_size_override("font_size", 14)
	minus.custom_minimum_size = Vector2(24.0, 24.0)
	minus.pressed.connect(func() -> void:
		pawn.set(field, int(posmod(int(pawn.get(field)) - 1, 24))))
	box.add_child(minus)
	var value := Label.new()
	value.text = "%02d 时" % int(pawn.get(field))
	value.custom_minimum_size = Vector2(52.0, 0.0)
	value.add_theme_font_size_override("font_size", 14)
	value.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_child(value)
	var plus := Button.new()
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.add_theme_font_size_override("font_size", 14)
	plus.custom_minimum_size = Vector2(24.0, 24.0)
	box.add_child(plus)
	plus.pressed.connect(func() -> void:
		pawn.set(field, int(posmod(int(pawn.get(field)) + 1, 24))))
	# 数字跟着字段走
	var sync := func() -> void:
		value.text = "%02d 时" % int(pawn.get(field))
	minus.pressed.connect(sync)
	plus.pressed.connect(sync)
	return box


func _input(event: InputEvent) -> void:
	# 点面板外关闭：面板本体 STOP 吃掉内部点击，落到这里的都是点外面
	if not visible or not (event is InputEventMouseButton):
		return
	if not (event as InputEventMouseButton).pressed:
		return
	var local := (event as InputEventMouseButton).position
	if _panel != null and Rect2(_panel.global_position, _panel.size).has_point(local):
		return
	close()
