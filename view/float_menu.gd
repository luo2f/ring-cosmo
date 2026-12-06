## Ring Cosmo · 右键上下文菜单（抄 RimWorld FloatMenu）
## 右键点设施或另一个单位时弹出选项；点空地仍直接下令，与 RimWorld 一致。
## 菜单根节点铺满屏幕并挡输入：点菜单外任意处即关闭，且不会漏到世界。
## 禁用项不隐藏，显示原因（RimWorld 是 tooltip，这里直接写在行内）。
extends Control
class_name FloatMenu

signal closed

const ITEM_H := 30.0
const PAD := 6.0
const MIN_W := 150.0
const MAX_W := 320.0

const COLOR_BG := Color(0.045, 0.062, 0.09, 0.98)
const COLOR_BORDER := Color(0.30, 0.42, 0.56, 1.0)
const COLOR_TEXT := Color(0.88, 0.93, 0.99, 1.0)
const COLOR_DIM := Color(0.52, 0.58, 0.66, 1.0)
const COLOR_HOVER := Color(0.20, 0.36, 0.52, 1.0)

var font: Font = null
var font_size := 15

var _options: Array[Dictionary] = []
var _panel := Rect2()
var _hover := -1
var _width := MIN_W


func setup(ui_font: Font = null) -> void:
	font = ui_font if font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	# 必须 set_anchors_and_offsets_preset：入树后对零尺寸控件用 set_anchors_preset
	# 会重算 offset 保持 0×0，导致菜单画得出但永远点不到（点外关闭同样失效）
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## options: [{label, disabled?, reason?, action?}]，顺序即显示顺序。
func open(at: Vector2, options: Array[Dictionary]) -> void:
	_options = options.duplicate()
	_hover = -1
	_width = MIN_W
	for opt in _options:
		var text := str(opt.get("label", ""))
		var reason := str(opt.get("reason", ""))
		var need := _text_width(text if reason.is_empty() else "%s　%s" % [text, reason])
		_width = clampf(maxf(_width, need + PAD * 4.0), MIN_W, MAX_W)
	var height := _options.size() * ITEM_H + PAD * 2.0
	# 贴边时翻到光标左侧/上方，避免出屏
	var view := get_viewport_rect().size
	var pos := at
	if pos.x + _width > view.x - 4.0:
		pos.x = view.x - _width - 4.0
	if pos.y + height > view.y - 4.0:
		pos.y = at.y - height - 4.0
	pos.x = maxf(4.0, pos.x)
	pos.y = maxf(4.0, pos.y)
	_panel = Rect2(pos, Vector2(_width, height))
	visible = true
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	_options.clear()
	_hover = -1
	queue_redraw()
	closed.emit()


func is_open() -> bool:
	return visible


func _text_width(text: String) -> float:
	var font_res := font if font != null else ThemeDB.fallback_font
	return font_res.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_hover = _index_at(mm.position)
		queue_redraw()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			if mb.pressed:
				close()
				accept_event()
			return
		if not mb.pressed:
			return
		var index := _index_at(mb.position)
		if index < 0:
			close()
			accept_event()
			return
		var opt := _options[index]
		var action: Callable = opt.get("action", Callable())
		var disabled := bool(opt.get("disabled", false))
		close()
		accept_event()
		if not disabled and action.is_valid():
			action.call()


func _index_at(pos: Vector2) -> int:
	if not _panel.has_point(pos):
		return -1
	var local := pos.y - _panel.position.y - PAD
	if local < 0.0:
		return -1
	var index := int(local / ITEM_H)
	return index if index >= 0 and index < _options.size() else -1


func _draw() -> void:
	if not visible:
		return
	var font_res := font if font != null else ThemeDB.fallback_font
	draw_rect(_panel, COLOR_BG, true)
	draw_rect(_panel, COLOR_BORDER, false, 1.0)
	for i in range(_options.size()):
		var opt := _options[i]
		var row := Rect2(_panel.position + Vector2(PAD, PAD + i * ITEM_H),
			Vector2(_panel.size.x - PAD * 2.0, ITEM_H - 2.0))
		if i == _hover and not bool(opt.get("disabled", false)):
			draw_rect(row, COLOR_HOVER, true)
		var disabled := bool(opt.get("disabled", false))
		var color := COLOR_DIM if disabled else COLOR_TEXT
		var label := str(opt.get("label", ""))
		draw_string(font_res, Vector2(row.position.x + PAD, row.position.y + 20.0),
			label, HORIZONTAL_ALIGNMENT_LEFT, row.size.x - PAD * 2.0, font_size, color)
		var reason := str(opt.get("reason", ""))
		if not reason.is_empty():
			draw_string(font_res, Vector2(row.position.x + PAD, row.position.y + 20.0),
				reason, HORIZONTAL_ALIGNMENT_RIGHT, row.size.x - PAD * 2.0,
				font_size - 2, COLOR_DIM)
