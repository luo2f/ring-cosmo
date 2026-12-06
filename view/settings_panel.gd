## Ring Cosmo · 设置面板
## 目前只有「调试」一组：详细日志、布局转储、写文件，外加打开日志目录。
## 根节点铺满屏幕并拦输入（点面板外即关闭），面板本体自绘，不依赖 tscn。
extends Control
class_name SettingsPanel

signal closed

const PANEL_SIZE := Vector2(480.0, 592.0)
const COLOR_BG := Color(0.07, 0.09, 0.13, 0.99)
const COLOR_BORDER := Color(0.30, 0.42, 0.55, 0.95)
const COLOR_TITLE := Color(0.95, 0.97, 1.0)
const COLOR_TEXT := Color(0.86, 0.90, 0.96)
const COLOR_DIM := Color(0.60, 0.68, 0.78)

var _panel: Panel = null
var _check_verbose: CheckBox = null
var _check_dump: CheckBox = null
var _check_file: CheckBox = null
var _check_voice: CheckBox = null
var _check_behavior: CheckBox = null
var _check_windowed: CheckBox = null
var _check_fullscreen: CheckBox = null
var _check_borderless: CheckBox = null
var _path_label: Label = null
var _behavior_path_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# 同 FloatMenu：必须用 set_anchors_and_offsets_preset，否则点外关闭收不到事件
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func _build() -> void:
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel", _style())
	_panel.size = PANEL_SIZE
	add_child(_panel)

	var title := Label.new()
	title.text = "设置"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	title.position = Vector2(24.0, 16.0)
	_panel.add_child(title)

	var group := Label.new()
	group.text = "调试"
	group.add_theme_font_size_override("font_size", 15)
	group.add_theme_color_override("font_color", COLOR_DIM)
	group.position = Vector2(24.0, 58.0)
	_panel.add_child(group)

	_check_verbose = _make_check("输出详细日志（F10 随时切换）", Vector2(24.0, 84.0))
	_check_verbose.toggled.connect(func(on: bool) -> void:
		GameSettings.set_verbose(on)
		_sync())

	_check_dump = _make_check("开局打印舰船布局 ASCII", Vector2(24.0, 118.0))
	_check_dump.toggled.connect(GameSettings.set_dump_ship_layout)

	_check_file = _make_check("同时写入日志文件", Vector2(24.0, 152.0))
	_check_file.toggled.connect(GameSettings.set_log_to_file)

	var hint := Label.new()
	hint.text = "详细日志包含：环境、Def 统计、舰船布局 ASCII、舱室表、设施落位、敌舰抽样。"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	hint.position = Vector2(24.0, 190.0)
	hint.size = Vector2(PANEL_SIZE.x - 48.0, 40.0)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(hint)

	_path_label = Label.new()
	_path_label.add_theme_font_size_override("font_size", 11)
	_path_label.add_theme_color_override("font_color", COLOR_DIM)
	_path_label.position = Vector2(24.0, 232.0)
	_path_label.size = Vector2(PANEL_SIZE.x - 48.0, 20.0)
	_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_panel.add_child(_path_label)

	# 行为日志组
	var behavior_group := Label.new()
	behavior_group.text = "行为"
	behavior_group.add_theme_font_size_override("font_size", 15)
	behavior_group.add_theme_color_override("font_color", COLOR_DIM)
	behavior_group.position = Vector2(24.0, 264.0)
	_panel.add_child(behavior_group)

	_check_behavior = _make_check("输出乘员行为日志（关闭时落 txt）", Vector2(24.0, 290.0))
	_check_behavior.toggled.connect(_on_behavior_toggled)

	_behavior_path_label = Label.new()
	_behavior_path_label.add_theme_font_size_override("font_size", 11)
	_behavior_path_label.add_theme_color_override("font_color", COLOR_DIM)
	_behavior_path_label.position = Vector2(24.0, 318.0)
	_behavior_path_label.size = Vector2(PANEL_SIZE.x - 48.0, 20.0)
	_behavior_path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_panel.add_child(_behavior_path_label)

	var audio_group := Label.new()
	audio_group.text = "声音"
	audio_group.add_theme_font_size_override("font_size", 15)
	audio_group.add_theme_color_override("font_color", COLOR_DIM)
	audio_group.position = Vector2(24.0, 348.0)
	_panel.add_child(audio_group)

	_check_voice = _make_check("小人语音（选中乘员后按 T 说话）", Vector2(24.0, 374.0))
	_check_voice.toggled.connect(GameSettings.set_voice_enabled)

	# 显示组：窗口模式三选一（单选行为在回调里互斥）
	var display_group := Label.new()
	display_group.text = "显示"
	display_group.add_theme_font_size_override("font_size", 15)
	display_group.add_theme_color_override("font_color", COLOR_DIM)
	display_group.position = Vector2(24.0, 410.0)
	_panel.add_child(display_group)

	_check_windowed = _make_check("窗口（带边框）", Vector2(24.0, 436.0))
	_check_windowed.toggled.connect(_on_display_toggled.bind(GameSettings.MODE_WINDOWED))
	_check_fullscreen = _make_check("全屏（独占）", Vector2(24.0, 470.0))
	_check_fullscreen.toggled.connect(_on_display_toggled.bind(GameSettings.MODE_FULLSCREEN))
	_check_borderless = _make_check("无边框（铺满屏幕的边框窗口）", Vector2(24.0, 504.0))
	_check_borderless.toggled.connect(_on_display_toggled.bind(GameSettings.MODE_BORDERLESS))

	var open_button := Button.new()
	open_button.text = "打开日志目录"
	open_button.position = Vector2(24.0, 544.0)
	open_button.size = Vector2(150.0, 34.0)
	open_button.pressed.connect(func() -> void:
		OS.shell_open(DebugLog.log_dir()))
	_panel.add_child(open_button)

	var close_button := Button.new()
	close_button.text = "关闭"
	close_button.position = Vector2(PANEL_SIZE.x - 124.0, 544.0)
	close_button.size = Vector2(100.0, 34.0)
	close_button.pressed.connect(close_panel)
	_panel.add_child(close_button)


func _on_behavior_toggled(on: bool) -> void:
	GameSettings.set_behavior_log(on)
	# 通知当前游戏场景：关日志时立刻落盘，开日志时清空重记
	var screen := get_tree().current_scene
	if screen != null and screen.has_method("notify_behavior_log"):
		screen.notify_behavior_log(on)


## 窗口模式单选：勾上某项即互斥切换；勾掉当前项不动作（保持原模式）。
func _on_display_toggled(on: bool, mode: String) -> void:
	if not on:
		_sync()
		return
	GameSettings.set_display_mode(mode)
	_sync()


func _make_check(text: String, at: Vector2) -> CheckBox:
	var box := CheckBox.new()
	box.text = text
	box.position = at
	box.add_theme_font_size_override("font_size", 14)
	box.add_theme_color_override("font_color", COLOR_TEXT)
	box.add_theme_color_override("font_hover_color", Color.WHITE)
	# 默认主题的未勾选图标是深色描边，在本面板的深底上几乎看不见，这里换成自绘的浅色方框
	box.add_theme_icon_override("unchecked", _box_icon(false, false))
	box.add_theme_icon_override("checked", _box_icon(true, false))
	box.add_theme_icon_override("unchecked_disabled", _box_icon(false, true))
	box.add_theme_icon_override("checked_disabled", _box_icon(true, true))
	_panel.add_child(box)
	return box


## 16×16 复选框图标：浅色描边方框，勾选态画一道对勾。
func _box_icon(checked: bool, dim: bool) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var edge := Color(0.68, 0.76, 0.86, 0.45) if dim else Color(0.68, 0.76, 0.86, 1.0)
	for i in range(1, 15):
		img.set_pixel(i, 0, edge)
		img.set_pixel(i, 15, edge)
		img.set_pixel(0, i, edge)
		img.set_pixel(15, i, edge)
	if checked:
		var mark := Color(1, 1, 1, 0.45) if dim else Color(1, 1, 1, 1.0)
		for p in [[4, 8], [5, 9], [6, 10], [7, 11], [8, 9], [9, 7], [10, 6], [11, 5]]:
			img.set_pixel(p[0], p[1], mark)
			img.set_pixel(p[0] + 1, p[1], mark)
			img.set_pixel(p[0], p[1] + 1, mark)
	return ImageTexture.create_from_image(img)


func _style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_BG
	sb.set_border_width_all(1)
	sb.border_color = COLOR_BORDER
	sb.set_corner_radius_all(3)
	return sb


func open_panel() -> void:
	visible = true
	# add_child 后立刻调用时自身 size 还没布局，用视口尺寸居中
	var view := get_viewport_rect().size
	_panel.position = ((view - PANEL_SIZE) * 0.5).floor()
	_sync()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _sync() -> void:
	if _check_verbose == null:
		return
	_check_verbose.set_pressed_no_signal(GameSettings.verbose_log)
	_check_dump.set_pressed_no_signal(GameSettings.dump_ship_layout)
	_check_file.set_pressed_no_signal(GameSettings.log_to_file)
	_check_voice.set_pressed_no_signal(GameSettings.voice_enabled)
	_check_behavior.set_pressed_no_signal(GameSettings.behavior_log)
	_check_windowed.set_pressed_no_signal(GameSettings.display_mode == GameSettings.MODE_WINDOWED)
	_check_fullscreen.set_pressed_no_signal(GameSettings.display_mode == GameSettings.MODE_FULLSCREEN)
	_check_borderless.set_pressed_no_signal(GameSettings.display_mode == GameSettings.MODE_BORDERLESS)
	# 布局转储与写文件都从属于「详细日志」，关掉时置灰而不是隐藏
	var enabled := GameSettings.verbose_log
	_check_dump.disabled = not enabled
	_check_file.disabled = not enabled
	if _path_label != null:
		_path_label.text = "日志目录：user://logs　点「打开日志目录」定位实际位置"
		_path_label.tooltip_text = DebugLog.log_dir()


## 点面板外关闭。用 _input 而不是 _gui_input：后者要求根节点已经铺满屏幕，
## 而 add_child 后紧接着 open_panel 时布局还没走完，点击会落到标题菜单上。
func _input(event: InputEvent) -> void:
	if not visible or _panel == null:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var at := (event as InputEventMouseButton).position
		if not Rect2(_panel.global_position, PANEL_SIZE).has_point(at):
			close_panel()
			get_viewport().set_input_as_handled()
