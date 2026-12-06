## Ring Cosmo · 消息堆叠（抄 RimWorld Verse.Messages）
## 左上角竖排消息，最多 MAX_LIVE 条，行距 LINE_H；
## 同文本再次上报不新增条目，改为重置计时并闪烁（RimWorld 是 ResetTimer + Flash + 响一声）。
## 供其它 UI 避让：occupied_height() 返回当前占用的高度。
## 只画不拦事件：mouse_filter = IGNORE。
extends Control
class_name MessageLog

const MAX_LIVE := 12
const LINE_H := 26.0
const WIDTH := 380.0
const LIFE := 6.0
const FLASH := 0.5
const FADE := 1.2

const KIND_INFO := "info"
const KIND_GOOD := "good"
const KIND_WARN := "warn"
const KIND_FAIL := "fail"

const COLORS: Dictionary = {
	KIND_INFO: Color(0.80, 0.88, 0.96, 1.0),
	KIND_GOOD: Color(0.62, 0.88, 0.66, 1.0),
	KIND_WARN: Color(0.94, 0.80, 0.44, 1.0),
	KIND_FAIL: Color(0.96, 0.55, 0.50, 1.0),
}

var font: Font = null
var font_size := 15

var _entries: Array[Dictionary] = []


func setup(ui_font: Font = null) -> void:
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, 0.0)


## 上报一条消息。同文本尚在屏幕上则刷新计时并闪烁，不新增条目。
func push(text: String, kind: String = KIND_INFO) -> void:
	if text.is_empty():
		return
	for entry in _entries:
		if str(entry["text"]) == text:
			entry["age"] = 0.0
			entry["flash"] = FLASH
			queue_redraw()
			return
	_entries.append({
		"text": text, "kind": kind, "age": 0.0, "flash": FLASH, "life": LIFE,
	})
	while _entries.size() > MAX_LIVE:
		_entries.remove_at(0)
	queue_redraw()


func clear() -> void:
	_entries.clear()
	size = Vector2(WIDTH, 0.0)
	queue_redraw()


func count() -> int:
	return _entries.size()


## 其它 UI 需要避让时用：当前消息块占用的高度。
func occupied_height() -> float:
	return 0.0 if _entries.is_empty() else _entries.size() * LINE_H


func _process(delta: float) -> void:
	if _entries.is_empty():
		return
	var changed := false
	for entry in _entries.duplicate():
		entry["age"] = float(entry["age"]) + delta
		entry["flash"] = maxf(0.0, float(entry["flash"]) - delta)
		if float(entry["age"]) >= float(entry["life"]):
			_entries.erase(entry)
			changed = true
	if changed:
		size = Vector2(WIDTH, occupied_height())
	queue_redraw()


func _draw() -> void:
	var font_res := font if font != null else ThemeDB.fallback_font
	var y := 0.0
	for entry in _entries:
		var age := float(entry["age"])
		var life := maxf(0.001, float(entry["life"]))
		var alpha := 1.0
		if age > life - FADE:
			alpha = clampf((life - age) / FADE, 0.0, 1.0)
		var color: Color = COLORS.get(str(entry["kind"]), COLORS[KIND_INFO])
		color.a *= alpha
		# 闪烁：开头几帧给一条底色，读作「刚发生」
		var flash := float(entry["flash"])
		if flash > 0.0:
			draw_rect(Rect2(-6.0, y, WIDTH, LINE_H - 2.0),
				Color(0.24, 0.40, 0.58, 0.35 * (flash / FLASH) * alpha), true)
		draw_rect(Rect2(-6.0, y + 4.0, 3.0, LINE_H - 10.0), color, true)
		draw_string(font_res, Vector2(4.0, y + 18.0), str(entry["text"]),
			HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 12.0, font_size, color)
		y += LINE_H
