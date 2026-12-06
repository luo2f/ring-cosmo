## Ring Cosmo · 右下状态角（抄 RimWorld 右下角：时间 / 天气 / 倍速 / 工具按钮）
## 自绘时钟与运行天数、天气占位；倍速按钮由 game_screen 创建后 set_speed_buttons 挂到本节点，
## 图标列只做占位（项目无对应功能时不接真实逻辑）。
extends Control
class_name StatusCorner

const RIGHT := 10.0
const BOTTOM := 82.0
const WIDTH := 226.0
const ROW_H := 22.0
const LINE_H := 18.0

const COLOR_BG := Color(0.055, 0.075, 0.105, 0.88)
const COLOR_BORDER := Color(0.28, 0.38, 0.50, 1.0)
const COLOR_TEXT := Color(0.86, 0.92, 0.99, 1.0)
const COLOR_DIM := Color(0.60, 0.69, 0.79, 1.0)
const COLOR_WARN := Color(0.94, 0.78, 0.48, 1.0)

var clock: WorldClock = null
var font: Font = null
var font_size := 13
## 宇宙环境摘要（本作没有大气天气；接近行星才谈天气，Demo 不实现）
var environment_label := "深空 · 真空 · 环境 -270°C"
var _speed_buttons: Array = []
var _warnings: PackedStringArray = PackedStringArray()
var _last_clock := ""


func setup(world_clock: WorldClock, ui_font: Font = null) -> void:
	clock = world_clock
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 入树后锚点布局要等一帧才铺满；resized 时重排按钮并重绘
	resized.connect(_on_resized)


func _on_resized() -> void:
	_relayout()
	queue_redraw()


## 倍速按钮由外部创建，这里只记录引用；真正定位在铺满后做
func set_speed_buttons(buttons: Dictionary) -> void:
	_speed_buttons.clear()
	for scale in [1.0, 3.0, 5.0]:
		var btn := buttons.get(scale) as Button
		if btn != null:
			_speed_buttons.append(btn)
	_relayout()


func _relayout() -> void:
	if _speed_buttons.is_empty() or size.x <= 0.0:
		return
	var x := size.x - RIGHT - float(_speed_buttons.size()) * 50.0
	for btn in _speed_buttons:
		(btn as Button).position = Vector2(x, size.y - BOTTOM - 4.0)
		(btn as Button).size = Vector2(46.0, 30.0)
		x += 50.0


func set_warnings(lines: PackedStringArray) -> void:
	_warnings = lines
	queue_redraw()


func refresh() -> void:
	if clock == null:
		return
	var text := clock.label_clock()
	if text != _last_clock:
		_last_clock = text
		queue_redraw()


func _draw() -> void:
	var font_res := font if font != null else ThemeDB.fallback_font
	var right := size.x - RIGHT
	var base := size.y - BOTTOM
	if clock != null:
		# 右下时间块：时刻（大字）→ 季节天气占位 → 运行天数 → 警告
		draw_string(font_res, Vector2(right - WIDTH, base - 108.0),
			clock.label_clock(), HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, font_size + 3, COLOR_TEXT)
		draw_string(font_res, Vector2(right - WIDTH, base - 88.0),
			environment_label, HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, font_size - 1, COLOR_DIM)
		draw_string(font_res, Vector2(right - WIDTH, base - 68.0),
			clock.label_run(), HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, font_size - 1, COLOR_DIM)
	for i in range(_warnings.size()):
		draw_string(font_res,
			Vector2(right - WIDTH, base - 48.0 - float(i + 1) * LINE_H),
			_warnings[i], HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, font_size - 1, COLOR_WARN)
