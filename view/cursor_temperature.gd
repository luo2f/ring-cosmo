## Ring Cosmo · 光标温度读数（HUD）
## 在鼠标右下方显示「鼠标所在格」的环境温度：舱内宜居 / 舱内失压 / 舱外真空。
## 温度先只做查询与显示（用户定：热传导、设备发热等后续再谈）。
## 换算与判定由 game_screen.temperature_at_screen() 提供，本节点只负责画。
extends Control
class_name CursorTemperature

const OFFSET := Vector2(14.0, 18.0)
const PAD := 6.0
const FONT_SIZE := 13

const COLOR_BG := Color(0.05, 0.07, 0.10, 0.88)
const COLOR_BORDER := Color(0.30, 0.42, 0.56, 0.9)
const COLOR_TEXT := Color(0.86, 0.92, 0.99, 1.0)
const COLOR_COLD := Color(0.62, 0.80, 1.0, 1.0)

var font: Font = null
var label_text := ""
## 光标锚点：由外部从 InputEvent 喂入（get_mouse_position 不随注入事件更新）
var anchor := Vector2.ZERO


func setup(ui_font: Font = null) -> void:
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 由 game_screen 每帧喂文本与光标位置；空串 = 不显示
func set_text(text: String, at: Vector2 = Vector2.ZERO) -> void:
	anchor = at
	if text == label_text:
		# 文本没变也要跟随光标重绘（位置每帧都可能动）
		queue_redraw()
		return
	label_text = text
	queue_redraw()


func _draw() -> void:
	if label_text.is_empty():
		return
	var font_res := font if font != null else ThemeDB.fallback_font
	var pos := anchor + OFFSET
	var text_size := font_res.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT,
		-1.0, FONT_SIZE)
	var box := Rect2(pos, text_size + Vector2(PAD * 2.0, PAD * 1.6))
	# 贴边翻转，避免出屏
	var view := get_viewport_rect().size
	if box.position.x + box.size.x > view.x - 4.0:
		box.position.x = pos.x - box.size.x - OFFSET.x * 2.0
	if box.position.y + box.size.y > view.y - 4.0:
		box.position.y = pos.y - box.size.y - OFFSET.y * 2.0
	draw_rect(box, COLOR_BG, true)
	draw_rect(box, COLOR_BORDER, false, 1.0)
	draw_string(font_res, box.position + Vector2(PAD, PAD + FONT_SIZE),
		label_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, COLOR_COLD)
