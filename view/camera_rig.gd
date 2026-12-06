## Ring Cosmo · 摄像机（滚轮缩放 + 中键拖动平移）
## 缩放以光标为锚：缩放前后光标下的世界点保持不动。
## 平移走中键：右键留给「下令 / 取消建造」，两者不再抢同一个键。
## 分工：中键状态与平移放 `_input`（早于 GUI 与 `_unhandled_input`，抬起不会被别的节点吞掉）；
## 滚轮放 `_unhandled_input`（鼠标停在面板上时不缩放世界）。
extends Camera2D
class_name CameraRig

const ZOOM_MIN := 0.35
const ZOOM_MAX := 3.0
const ZOOM_STEP := 1.12
const PAN_THRESHOLD := 6.0
## 平移边界：世界坐标允许的摄像机中心范围（开局按星域尺寸动态设置）
const PAN_LIMIT := Rect2(-600.0, -400.0, 3200.0, 2200.0)
## 运行时边界：星域 ≥ 飞船 50 倍时由 game_screen 用 set_pan_limit 覆盖
var pan_limit := PAN_LIMIT

var _pan_down := false
var _panning := false
var _press := Vector2.ZERO
## 跟随目标（飞船）。两种相机模式见 docs/04 §0.1
var target: Node2D = null
## 目标本地点里要居中的那一点（船体几何中心；0 = 目标原点）
var target_local_center := Vector2.ZERO
## 位置跟随：摄像机中心跟着飞船走
var follow_position := true
## 朝向对齐：true = 飞船船头恒朝屏幕上方；false = 宇宙固定方向
var align_rotation := true


func _ready() -> void:
	# Godot 4 的 Camera2D 默认 ignore_rotation = true，不关掉设 rotation 不生效
	ignore_rotation = false
	make_current()


## 切换朝向模式：true 跟随飞船，false 宇宙固定方向
func set_align_rotation(on: bool) -> void:
	align_rotation = on
	if not on:
		rotation = 0.0


## 切换位置跟随
func set_follow_position(on: bool) -> void:
	follow_position = on


func _process(_delta: float) -> void:
	if target == null:
		return
	# 手动拖动时暂停跟随，松手后自动贴回
	if follow_position and not _panning:
		position = target.to_global(target_local_center)
	if align_rotation:
		rotation = target.rotation
	else:
		rotation = 0.0


## 切出窗口时鼠标抬起收不到：直接复位，避免回窗口后画面跟着鼠标跑。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_pan_down = false
		_panning = false


func _input(event: InputEvent) -> void:
	# 中键状态与平移在这里跟：_input 早于 GUI 与 _unhandled_input。
	# 早期用右键平移时，抬起会被 SelectView 当成下令吞掉，摄像机永远停在拖动中；
	# 换成中键后没有第二个消费者，但保留成对跟踪与自愈逻辑，防焦点切换丢事件。
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_MIDDLE:
			return
		if mb.pressed:
			_pan_down = true
			_panning = false
			_press = mb.position
		else:
			if _panning:
				# 拖动结束：吞掉抬起，别让后面任何节点把它当成一次点击
				get_viewport().set_input_as_handled()
			_pan_down = false
			_panning = false
	elif event is InputEventMouseMotion and _pan_down:
		var mm := event as InputEventMouseMotion
		# 抬起事件丢失（切窗口 / 抬起被别的控件吞）时靠两路信号自愈：
		# 事件掩码不含中键「且」全局状态也说没按下，才算真的松开。
		# 用「且」不用「或」：某些平台不填 button_mask，用「或」会让拖动直接失效。
		if (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) == 0 \
				and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_pan_down = false
			_panning = false
			return
		if not _panning and mm.position.distance_to(_press) > PAN_THRESHOLD:
			_panning = true
		if _panning:
			position -= mm.relative / zoom
			_clamp_position()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	# 滚轮留在 _unhandled_input：鼠标停在面板上时不该缩放世界
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(mb.position, ZOOM_STEP)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(mb.position, 1.0 / ZOOM_STEP)
			get_viewport().set_input_as_handled()


## 以光标为锚缩放：先记光标下的世界点，改完 zoom 再把它挪回光标处。
func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var view_center := get_viewport_rect().size * 0.5
	var before := (screen_pos - view_center) / zoom + position
	var target := clampf(zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	zoom = Vector2(target, target)
	var after := (screen_pos - view_center) / zoom + position
	position += before - after
	_clamp_position()


func _clamp_position() -> void:
	position.x = clampf(position.x, pan_limit.position.x, pan_limit.position.x + pan_limit.size.x)
	position.y = clampf(position.y, pan_limit.position.y, pan_limit.position.y + pan_limit.size.y)


## 设置可平移范围（星域尺寸决定；星域至少是飞船的 SECTOR_SHIP_MULTIPLE 倍）
func set_pan_limit(limit: Rect2) -> void:
	pan_limit = limit


## 供 UI 显示当前倍率。
func zoom_percent() -> int:
	return int(round(zoom.x * 100.0))
