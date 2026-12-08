## Ring Cosmo · 通用悬浮说明（tooltip）
## 无节点自绘：一次只显示一条，标题 + 正文，正文按 288px 宽断行、断点优先落在标点后。
## 纯显示，mouse_filter = IGNORE；贴光标右下，右/下越界自动翻到另一侧。
## 由 game_screen 建一个实例，名册、角色栏等面板共用。
extends Control
class_name UiTooltip

const MAX_TEXT_W := 288.0
const MIN_W := 120.0
const PAD_X := 10.0
const PAD_Y := 8.0
const TITLE_SIZE := 13
const BODY_SIZE := 12
const LINE_H := 16.0
const TITLE_GAP := 6.0
const OFFSET := Vector2(18.0, 14.0)
## 禁则：这些标点不落行首
const NO_LINE_START := "。，、；：！？）】」』》%℃…·"
## 断点优选：在这些标点之后收尾，读起来是完整的一句
const BREAK_AFTER := "。，、；：！？）】」』》…"

const COLOR_BG := Color(0.045, 0.06, 0.085, 0.97)
const COLOR_BORDER := Color(0.30, 0.40, 0.52, 1.0)
const COLOR_TITLE := Color(0.96, 0.97, 0.99, 1.0)
const COLOR_BODY := Color(0.78, 0.85, 0.92, 1.0)

var font: Font = null

var _title := ""
var _lines: Array[String] = []


func setup(ui_font: Font = null) -> void:
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 100
	visible = false


## at 为屏幕坐标（viewport 空间）；内容为空时直接隐藏
func show_tip(title: String, body: String, at: Vector2) -> void:
	if title.is_empty() and body.is_empty():
		hide_tip()
		return
	_title = title
	_lines = _wrap(body)
	_layout(at)
	visible = true
	queue_redraw()


func hide_tip() -> void:
	if not visible:
		return
	visible = false
	_title = ""
	_lines.clear()


func _layout(at: Vector2) -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var text_w := MIN_W
	if not _title.is_empty():
		text_w = maxf(text_w, f.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x)
	for line in _lines:
		text_w = maxf(text_w, f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).x)
	text_w = minf(text_w, MAX_TEXT_W + 14.0)
	var box := Vector2(
		text_w + PAD_X * 2.0,
		PAD_Y * 2.0 + TITLE_SIZE + TITLE_GAP + float(_lines.size()) * LINE_H)
	size = box
	var vp := get_viewport_rect().size
	var pos := at + OFFSET
	if pos.x + box.x > vp.x - 4.0:
		pos.x = at.x - box.x - OFFSET.x
	if pos.y + box.y > vp.y - 4.0:
		pos.y = at.y - box.y - OFFSET.y
	position = Vector2(maxf(4.0, pos.x), maxf(4.0, pos.y))


## 断行：贪心填满一行 → 断点回退到最近的标点之后 → 末行不留 1–2 个字。
## 中文没有词边界，靠标点收尾比硬拆可靠：宁可某行短一点，也不要「尖锐」被劈成两行。
func _wrap(body: String) -> Array[String]:
	var out: Array[String] = []
	if body.is_empty():
		return out
	var f := font if font != null else ThemeDB.fallback_font
	var unit_w := f.get_string_size("字", HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).x
	for paragraph in body.split("\n"):
		var tokens := _tokenize(paragraph)
		var i := 0
		while i < tokens.size():
			var width := 0.0
			var j := i
			while j < tokens.size():
				var tw := _token_w(f, tokens[j])
				if j > i and width + tw > MAX_TEXT_W \
						and not NO_LINE_START.contains(tokens[j]):
					break
				width += tw
				j += 1
			if j >= tokens.size():
				out.append(_join(tokens, i, j))
				break
			var cut := j
			for k in range(j, i, -1):
				if BREAK_AFTER.contains(tokens[k - 1]):
					if _span_w(f, tokens, i, k) >= MAX_TEXT_W * 0.5:
						cut = k
					break
			while cut > i + 1 and _span_w(f, tokens, cut, tokens.size()) < unit_w * 2.5:
				cut -= 1
			out.append(_join(tokens, i, cut))
			i = cut
	return out


func _token_w(f: Font, token: String) -> float:
	return f.get_string_size(token, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).x


func _span_w(f: Font, tokens: Array[String], a: int, b: int) -> float:
	var w := 0.0
	for k in range(a, mini(b, tokens.size())):
		w += _token_w(f, tokens[k])
	return w


func _join(tokens: Array[String], a: int, b: int) -> String:
	var s := ""
	for k in range(a, mini(b, tokens.size())):
		s += tokens[k]
	return s


## 切成排版单元：ASCII 数字/字母与常用连接符粘连成词，其余逐字
func _tokenize(text: String) -> Array[String]:
	const GLUE := "-–—./:%+×"
	var tokens: Array[String] = []
	var buf := ""
	for i in range(text.length()):
		var ch := text.substr(i, 1)
		var code := ch.unicode_at(0)
		var glue := (code >= 48 and code <= 57) \
			or (code >= 65 and code <= 90) \
			or (code >= 97 and code <= 122) \
			or GLUE.contains(ch)
		if glue:
			buf += ch
			continue
		if not buf.is_empty():
			tokens.append(buf)
			buf = ""
		tokens.append(ch)
	if not buf.is_empty():
		tokens.append(buf)
	return tokens


func _draw() -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_BG
	style.border_color = COLOR_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	draw_style_box(style, Rect2(Vector2.ZERO, size))
	if not _title.is_empty():
		draw_string(f, Vector2(PAD_X, PAD_Y + float(TITLE_SIZE)), _title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE, COLOR_TITLE)
	var y := PAD_Y + float(TITLE_SIZE) + TITLE_GAP
	for line in _lines:
		draw_string(f, Vector2(PAD_X, y + float(BODY_SIZE)), line,
			HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE, COLOR_BODY)
		y += LINE_H
