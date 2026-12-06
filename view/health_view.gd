## Ring Cosmo · 健康详情面板（按参考图2 的两栏结构）
## 左栏：部位列表（名称 + 状态 + HP 条）；右栏：能力条（意识 / 移动 / 操作 / 呼吸 / 循环 / 整体）。
## 数据来自 PawnHealth.parts（hp/max_hp/state/weight）与 efficiency()，不另造一套。
## 纯自绘，供 InfoPanel 的「健康」维度弹框内嵌。
extends Control
class_name HealthView

const ROW_H := 22.0
const BAR_H := 6.0
const PAD := 10.0
const GAP := 16.0
const LEFT_W := 176.0
const RIGHT_W := 178.0
const TITLE_H := 6.0

const COLOR_TEXT := Color(0.84, 0.90, 0.97, 1.0)
const COLOR_DIM := Color(0.58, 0.67, 0.78, 1.0)
const COLOR_OK := Color(0.42, 0.72, 0.46, 1.0)
const COLOR_LIGHT := Color(0.92, 0.78, 0.42, 1.0)
const COLOR_HEAVY := Color(0.86, 0.42, 0.38, 1.0)
const COLOR_BAR_BG := Color(0.14, 0.18, 0.23, 1.0)

var pawn: Pawn = null
var db: DefDatabase = null
var font: Font = null
var font_size := 12


func setup(ui_font: Font = null) -> void:
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func bind(target: Pawn, database: DefDatabase) -> void:
	pawn = target
	db = database
	var rows := _row_count()
	size = Vector2(PAD * 2.0 + LEFT_W + GAP + RIGHT_W,
		TITLE_H + float(rows) * ROW_H + PAD * 2.0 + ROW_H)
	queue_redraw()


func _row_count() -> int:
	var parts := pawn.health.parts.size() if pawn != null and pawn.health != null else 0
	return maxi(parts, _abilities().size())


## 能力条：从部位重量推导的项目口径能力（不是 RimWorld 的 12 项全套）
func _abilities() -> Array:
	if pawn == null or pawn.health == null:
		return []
	var by := {}
	for part in pawn.health.parts:
		by[str(part["name"])] = part
	var out: Array = []
	out.append(["意识", 1.0, "Head"])
	out.append(["移动", _limb_factor(by, ["LeftLeg", "RightLeg"]), ""])
	out.append(["操作", _limb_factor(by, ["LeftArm", "RightArm"]), ""])
	out.append(["呼吸", _part_factor(by.get("Torso")), ""])
	out.append(["循环", _part_factor(by.get("Heart")), ""])
	out.append(["整体", pawn.health.efficiency(), ""])
	return out


func _limb_factor(by: Dictionary, names: Array) -> float:
	if names.is_empty():
		return 1.0
	var sum := 0.0
	var n := 0
	for name in names:
		sum += _part_factor(by.get(name))
		n += 1
	return sum / float(maxi(n, 1))


func _part_factor(part: Variant) -> float:
	if not (part is Dictionary):
		return 1.0
	match int((part as Dictionary).get("state", 0)):
		1:
			return 0.8
		2:
			return 0.45
		_:
			return 1.0


func _draw() -> void:
	if pawn == null or pawn.health == null:
		return
	var font_res := font if font != null else ThemeDB.fallback_font
	# 左栏：部位
	var y := PAD
	draw_string(font_res, Vector2(PAD, y + 10.0), "部位", HORIZONTAL_ALIGNMENT_LEFT,
		LEFT_W, font_size - 1, COLOR_DIM)
	y += ROW_H * 0.7
	for part in pawn.health.parts:
		var name := Loc.def_label(str(part["name"]), db)
		var state := int(part["state"])
		var ratio := clampf(float(part["hp"]) / maxf(1.0, float(part["max_hp"])), 0.0, 1.0)
		var color := COLOR_OK
		var state_text := "正常"
		if state == 1:
			color = COLOR_LIGHT
			state_text = "轻伤"
		elif state == 2:
			color = COLOR_HEAVY
			state_text = "重伤"
		draw_string(font_res, Vector2(PAD, y + 13.0), name, HORIZONTAL_ALIGNMENT_LEFT,
			LEFT_W - 52.0, font_size, COLOR_TEXT)
		draw_string(font_res, Vector2(PAD + LEFT_W - 52.0, y + 13.0), state_text,
			HORIZONTAL_ALIGNMENT_RIGHT, 52.0, font_size - 1, color)
		var bar := Rect2(PAD, y + 16.0, LEFT_W, BAR_H)
		draw_rect(bar, COLOR_BAR_BG, true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, BAR_H)), color, true)
		y += ROW_H

	# 右栏：能力
	var rx := PAD + LEFT_W + GAP
	var ry := PAD
	draw_string(font_res, Vector2(rx, ry + 10.0), "能力", HORIZONTAL_ALIGNMENT_LEFT,
		RIGHT_W, font_size - 1, COLOR_DIM)
	ry += ROW_H * 0.7
	for entry in _abilities():
		var value := float(entry[1])
		draw_string(font_res, Vector2(rx, ry + 13.0), str(entry[0]),
			HORIZONTAL_ALIGNMENT_LEFT, RIGHT_W - 48.0, font_size, COLOR_TEXT)
		draw_string(font_res, Vector2(rx + RIGHT_W - 44.0, ry + 13.0),
			"%d%%" % int(round(value * 100.0)), HORIZONTAL_ALIGNMENT_RIGHT, 44.0,
			font_size - 1, COLOR_DIM)
		var bar := Rect2(rx, ry + 16.0, RIGHT_W, BAR_H)
		draw_rect(bar, COLOR_BAR_BG, true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(value, 0.0, 1.0), BAR_H)),
			COLOR_OK if value > 0.6 else (COLOR_LIGHT if value > 0.3 else COLOR_HEAVY), true)
		ry += ROW_H
