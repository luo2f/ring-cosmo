## Ring Cosmo · 需求刻度条（抄 RimWorld Needs 面板）
## 一行一条：标签 + 分档色长条（带 25% 刻度）+ 百分比；低于临界值条左端出红三角。
## 只显示 pawn.needs 里实际存在的需求，顺序按 ORDER（与 RimWorld 面板一致），
## 未配 Def 的需求自动跳过，不伪造数据。
extends Control
class_name NeedBars

## 面板显示顺序：太空船语境里 Oxygen 与 Comfort 比 Social 重要，前置
const ORDER: Array[String] = [
	"Hunger", "Rest", "Joy", "Comfort", "Oxygen", "Social",
]

const ROW_H := 26.0
const LABEL_W := 58.0
const BAR_W := 176.0
const BAR_H := 12.0
const NUM_W := 40.0
const WIDTH := 292.0

const COLOR_LABEL := Color(0.80, 0.86, 0.93, 1.0)
const COLOR_VALUE := Color(0.72, 0.80, 0.88, 1.0)
const COLOR_TRACK := Color(0.13, 0.16, 0.21, 1.0)
const COLOR_TICK := Color(0.05, 0.06, 0.09, 0.85)
const COLOR_GOOD := Color(0.36, 0.76, 0.84, 1.0)
const COLOR_WARN := Color(0.86, 0.72, 0.30, 1.0)
const COLOR_BAD := Color(0.85, 0.36, 0.32, 1.0)

var font: Font = null
var font_size := 13
## 每行 {label, value, critical}
var _rows: Array = []


func setup(ui_font: Font = null) -> void:
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(WIDTH, ROW_H)


func bind(pawn: Pawn, db: DefDatabase) -> void:
	_rows.clear()
	if pawn != null and db != null:
		for key in ORDER:
			if not pawn.needs.has(key):
				continue
			var state: Dictionary = pawn.needs[key]
			_rows.append({
				"label": Loc.def_label(key, db),
				"value": clampf(float(state.get("value", 1.0)), 0.0, 1.0),
				"critical": float(state.get("critical_threshold", 0.15)),
			})
	size = Vector2(WIDTH, maxf(ROW_H, float(_rows.size()) * ROW_H))
	queue_redraw()


func _color_for(value: float) -> Color:
	if value < 0.33:
		return COLOR_BAD
	if value < 0.66:
		return COLOR_WARN
	return COLOR_GOOD


func _draw() -> void:
	var f := font if font != null else ThemeDB.fallback_font
	var bar_x := LABEL_W
	for i in range(_rows.size()):
		var row: Dictionary = _rows[i]
		var y := float(i) * ROW_H
		var bar_y := y + (ROW_H - BAR_H) * 0.5
		var value := float(row["value"])
		var critical := float(row["critical"])

		# 标签
		draw_string(f, Vector2(0, y + ROW_H * 0.5 + 4.0), str(row["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - 6.0, font_size, COLOR_LABEL)

		# 底槽
		draw_rect(Rect2(bar_x, bar_y, BAR_W, BAR_H), COLOR_TRACK, true)
		# 填充
		var fill := clampf(value, 0.0, 1.0) * BAR_W
		if fill > 0.5:
			draw_rect(Rect2(bar_x, bar_y, fill, BAR_H), _color_for(value), true)
		# 25% 刻度
		for k in range(1, 4):
			var tx := bar_x + BAR_W * float(k) * 0.25
			draw_line(Vector2(tx, bar_y), Vector2(tx, bar_y + BAR_H), COLOR_TICK, 1.0)

		# 低于临界：左端红三角（图4 的告警箭头）
		if value < critical:
			var cx := bar_x - 7.0
			var cy := bar_y + BAR_H * 0.5
			draw_colored_polygon(PackedVector2Array([
				Vector2(cx, cy), Vector2(cx + 5.0, cy - 5.0), Vector2(cx + 5.0, cy + 5.0),
			]), COLOR_BAD)

		# 百分比
		draw_string(f, Vector2(bar_x + BAR_W + 8.0, y + ROW_H * 0.5 + 4.0),
			"%d%%" % int(round(value * 100.0)),
			HORIZONTAL_ALIGNMENT_LEFT, NUM_W, font_size - 1, COLOR_VALUE)
