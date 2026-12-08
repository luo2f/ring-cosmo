## Ring Cosmo · 正方形动作按钮（图标在上、文字在下）
## 56×56 自绘：底框走 StyleBoxFlat（缓存），图标走 draw_line / draw_colored_polygon，
## 文字走 draw_string 居中。不依赖图片资源，图标随 icon_kind 切换。
## 复用面：左下角动作区（命令），后续搬运 / 拆除 / 建造等直接 new + setup 即可。
extends Control
class_name ActionButton

## 按下（松开时结算，与 Button 默认一致）
signal pressed(action_id: String)

const SIZE := 56.0
const ICON_BOX := 22.0
const TEXT_SIZE := 12
## 图标中心相对顶边的纵向位置；文字基线在 46，两者留 4px 不粘连
const ICON_CY := 21.0
const TEXT_BASELINE := 46.0

const C_BG := Color(0.09, 0.13, 0.19, 0.96)
const C_BG_HOVER := Color(0.15, 0.21, 0.30, 0.98)
const C_BG_DOWN := Color(0.20, 0.27, 0.37, 0.98)
const C_BG_ACTIVE := Color(0.24, 0.19, 0.09, 0.98)
const C_EDGE := Color(0.20, 0.28, 0.38, 1.0)
const C_EDGE_HOVER := Color(0.34, 0.46, 0.60, 1.0)
const C_EDGE_ACTIVE := Color(0.86, 0.68, 0.32, 1.0)
const C_FG := Color(0.80, 0.88, 0.96, 1.0)
const C_FG_ACTIVE := Color(1.0, 0.86, 0.56, 1.0)

## 底框按 底色|边框色 缓存，避免每帧新建 StyleBoxFlat
static var _style_cache: Dictionary = {}

var action_id := ""
var label_text := ""
var icon_kind := "flag"
var active := false

var _hover := false
var _down := false


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func setup(id: String, text: String, icon: String = "flag") -> void:
	action_id = id
	label_text = text
	icon_kind = icon
	queue_redraw()


func set_active(flag: bool) -> void:
	if active == flag:
		return
	active = flag
	queue_redraw()


# ---------- 绘制 ----------

func _draw() -> void:
	draw_style_box(_box(), Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)))
	var tint := C_FG_ACTIVE if active else C_FG
	_paint_icon(Vector2(SIZE * 0.5, ICON_CY), tint)
	var font := get_theme_font("font")
	var text_w := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
	draw_string(font, Vector2((SIZE - text_w) * 0.5, TEXT_BASELINE), label_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, tint)


func _box() -> StyleBoxFlat:
	var bg := C_BG
	var edge := C_EDGE
	if active:
		bg = C_BG_ACTIVE
		edge = C_EDGE_ACTIVE
	elif _down:
		bg = C_BG_DOWN
		edge = C_EDGE_HOVER
	elif _hover:
		bg = C_BG_HOVER
		edge = C_EDGE_HOVER
	var key := "%s|%s" % [bg.to_html(), edge.to_html()]
	if _style_cache.has(key):
		return _style_cache[key]
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	_style_cache[key] = style
	return style


## 图标一律按 24×24 设计、等比缩到 ICON_BOX，坐标写在 24 网格里更好对像素
func _paint_icon(center: Vector2, color: Color) -> void:
	var s := ICON_BOX / 24.0
	var origin := center - Vector2(12.0, 12.0) * s
	match icon_kind:
		"list":
			for i in range(3):
				var y := origin + Vector2(4.0, 6.0 + float(i) * 6.0) * s
				var w := 16.0 if i < 2 else 10.0
				draw_line(y, y + Vector2(w, 0.0) * s, color, 2.0 * s)
		_:
			# 旗子：竖杆 + 燕尾旗面（RTS 里插旗即下令）
			draw_line(origin + Vector2(8.0, 3.0) * s, origin + Vector2(8.0, 20.5) * s,
				color, 2.0 * s)
			draw_colored_polygon(PackedVector2Array([
				origin + Vector2(9.0, 4.0) * s,
				origin + Vector2(18.5, 4.0) * s,
				origin + Vector2(15.9, 7.8) * s,
				origin + Vector2(18.5, 11.6) * s,
				origin + Vector2(9.0, 11.6) * s]), color)


# ---------- 输入 ----------

func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		_down = true
		queue_redraw()
		accept_event()
	elif _down:
		_down = false
		queue_redraw()
		pressed.emit(action_id)
		accept_event()


func _on_mouse_entered() -> void:
	_hover = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hover = false
	_down = false
	queue_redraw()
