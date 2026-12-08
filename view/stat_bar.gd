## Ring Cosmo · 百分比条（心情 / 健康通用）
## 色阶：0 红 → 0.5 黄 → 1.0 绿，满格纯绿；底槽深灰。
## 两种用法：
##   ① 节点：new StatBar()，设 value 自动重绘（bio_window 角色栏复用）。
##   ② 自绘：StatBar.paint(self, rect, value)，供 CrewPanel 等无节点面板复用。
extends Control
class_name StatBar

const COLOR_BG := Color(0.155, 0.185, 0.225, 1.0)
const COLOR_EDGE := Color(0.26, 0.32, 0.40, 1.0)
const COLOR_RED := Color(0.86, 0.30, 0.26, 1.0)
const COLOR_YELLOW := Color(0.90, 0.76, 0.28, 1.0)
const COLOR_GREEN := Color(0.36, 0.74, 0.42, 1.0)

var _value := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 0..1；越界自动夹取
var value: float:
	get:
		return _value
	set(v):
		var next := clampf(v, 0.0, 1.0)
		if is_equal_approx(next, _value):
			return
		_value = next
		queue_redraw()


## 按数值取色：0 红、0.5 黄、1 绿，两段线性插值
static func color_for(v: float) -> Color:
	var t := clampf(v, 0.0, 1.0)
	if t >= 0.5:
		return COLOR_YELLOW.lerp(COLOR_GREEN, (t - 0.5) * 2.0)
	return COLOR_RED.lerp(COLOR_YELLOW, t * 2.0)


## 自绘入口：任意 CanvasItem 上画一条，不建节点
static func paint(ci: CanvasItem, rect: Rect2, v: float) -> void:
	if ci == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	ci.draw_rect(rect, COLOR_BG, true)
	var w := rect.size.x * clampf(v, 0.0, 1.0)
	if w > 0.0:
		ci.draw_rect(Rect2(rect.position, Vector2(w, rect.size.y)), color_for(v), true)
	ci.draw_rect(rect, COLOR_EDGE, false, 1.0)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	paint(self, rect, _value)
