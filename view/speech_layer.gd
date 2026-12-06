## Ring Cosmo · 对话气泡层
## 挂世界层，不在 ShipView 内（否则会跟着船体缩放把小字拉糊）。
## 每条气泡绑定一个 PawnViewLayers，每帧读它的 global_position 跟随；时长到了淡出。
## 同一个人再说话就顶掉上一条，不同人往上错开一行。
class_name SpeechLayer
extends Node2D

## 气泡内边距
const PAD := 8.0
## 单行高度（字号 13 的推荐值）
const LINE_H := 18.0
## 文字最大宽度，超出自动换行
const MAX_WIDTH := 240.0
## 语音结束后气泡再多留的时间（秒）
const HOLD := 0.7
## 淡出时长（秒）
const FADE := 0.35
## 气泡底边距人物头顶
const LIFT := 19.0
## 与已有气泡相交时的上移步长
const STACK_STEP := 24.0

const COLOR_BG := Color(0.043, 0.055, 0.078, 0.92)
const COLOR_EDGE := Color(0.36, 0.44, 0.55, 0.85)
const COLOR_TEXT := Color(0.93, 0.96, 1.0, 1.0)
const COLOR_TAIL := Color(0.62, 0.78, 1.0, 0.9)

## {view: Node2D, text: String, until: float, born: float, accent: Color}
var _entries: Array[Dictionary] = []
var _font: Font = null
var _time := 0.0


func configure(font: Font) -> void:
	_font = font
	set_process(true)


## 让某个视图说一句话，duration 为语音实际时长（秒）。
## 同一 view 已有气泡则替换，不叠加。
func say(view: Node2D, text: String, duration: float, accent: Color = COLOR_TAIL) -> void:
	if view == null or text.strip_edges().is_empty():
		return
	var line := text.strip_edges()
	for entry in _entries:
		if entry["view"] == view:
			entry["text"] = line
			entry["until"] = _time + maxf(duration, 0.6) + HOLD
			entry["born"] = _time
			entry["accent"] = accent
			queue_redraw()
			return
	_entries.append({
		"view": view,
		"text": line,
		"until": _time + maxf(duration, 0.6) + HOLD,
		"born": _time,
		"accent": accent,
	})
	queue_redraw()


func clear() -> void:
	_entries.clear()
	queue_redraw()


func active_count() -> int:
	return _entries.size()


func _process(delta: float) -> void:
	_time += delta
	var expired := false
	for i in range(_entries.size() - 1, -1, -1):
		if float(_entries[i]["until"]) <= _time:
			_entries.remove_at(i)
			expired = true
	if not _entries.is_empty() or expired:
		queue_redraw()


func _draw() -> void:
	if _font == null:
		return
	var font_size := 13
	# 只在与已放置的气泡真正相交时才上移，避免离得远的人互相顶高
	var placed: Array[Rect2] = []
	for entry in _entries:
		var view := entry["view"] as Node2D
		if view == null or not is_instance_valid(view):
			continue
		var text := str(entry["text"])
		var wrapped := _wrap(text, font_size)
		var text_w := minf(_text_width(wrapped, font_size), MAX_WIDTH)
		var lines := wrapped.count("\n") + 1
		var box := Vector2(text_w + PAD * 2.0, LINE_H * lines + PAD * 2.0)
		# 淡出
		var left := float(entry["until"]) - _time
		var alpha := clampf(left / FADE, 0.0, 1.0)
		# 人物锚点：格子中心，往上抬过身体
		var anchor := view.global_position - global_position + Vector2(FrameGrid.CELL_SIZE * 0.5, 0.0)
		var pos := anchor - Vector2(box.x * 0.5, box.y + LIFT)
		var tries := 0
		while tries < 4:
			var overlap := false
			for taken in placed:
				if taken.intersects(Rect2(pos, box)):
					overlap = true
					break
			if not overlap:
				break
			pos.y -= STACK_STEP
			tries += 1
		placed.append(Rect2(pos, box))
		_draw_bubble(pos, box, wrapped, font_size, alpha, entry.get("accent", COLOR_TAIL) as Color)


func _draw_bubble(pos: Vector2, box: Vector2, text: String, font_size: int, alpha: float, accent: Color) -> void:
	var bg := COLOR_BG
	bg.a *= alpha
	var edge := COLOR_EDGE
	edge.a *= alpha
	var fg := COLOR_TEXT
	fg.a *= alpha
	var tail := accent
	tail.a *= alpha

	draw_rect(Rect2(pos, box), bg, true)
	draw_rect(Rect2(pos, box), edge, false, 1.0)
	# 左侧 3px 色条：与消息条同一套视觉语言
	draw_rect(Rect2(pos, Vector2(3.0, box.y)), tail, true)
	# 尾巴：从底边中点向下引一个三角，指向说话者
	var tip := Vector2(pos.x + box.x * 0.5, pos.y + box.y + 8.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(pos.x + box.x * 0.5 - 6.0, pos.y + box.y),
		Vector2(pos.x + box.x * 0.5 + 6.0, pos.y + box.y),
		tip,
	]), bg)

	draw_multiline_string(_font, pos + Vector2(PAD, PAD + float(font_size)),
		text, HORIZONTAL_ALIGNMENT_LEFT, MAX_WIDTH, font_size, -1, fg)


## 按 MAX_WIDTH 手动折行：中英混排按字符累加，遇到空格优先断，英文不切词。
func _wrap(text: String, font_size: int) -> String:
	var out := ""
	var line := ""
	for i in text.length():
		var c := String.chr(text.unicode_at(i))
		var probe := line + c
		if _text_width(probe, font_size) > MAX_WIDTH and not line.is_empty():
			out += line + "\n"
			line = c
		else:
			line = probe
	out += line
	return out


func _text_width(s: String, font_size: int) -> float:
	var widest := 0.0
	for part in s.split("\n"):
		widest = maxf(widest, _font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return widest
