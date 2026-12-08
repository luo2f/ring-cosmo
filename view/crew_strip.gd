## Ring Cosmo · 顶部乘员头像条（抄 RimWorld 顶栏 ColonistBar）
## 横排每个乘员的小头像 + 名字 + 状态标签（睡眠 / 工作 / 闲置 / 缺氧）。
## 点头像 emit pawn_clicked(pawn)，由 game_screen 把选中同步给 SelectView。
## 纯自绘，不为头像建节点；选中态从 SelectView.selected_pawns 读。
extends Control
class_name CrewStrip

signal pawn_clicked(pawn: Pawn)

const CARD_W := 150.0
const CARD_H := 54.0
const GAP := 6.0
const TOP := 8.0
const LEFT := 352.0
const FACE_W := 40.0

const COLOR_BG := Color(0.06, 0.085, 0.12, 0.92)
const COLOR_BORDER := Color(0.30, 0.40, 0.52, 1.0)
const COLOR_SELECTED := Color(0.72, 0.60, 0.20, 1.0)
const COLOR_TEXT := Color(0.86, 0.92, 0.99, 1.0)
const COLOR_DIM := Color(0.60, 0.69, 0.79, 1.0)
const COLOR_CHIP := Color(0.45, 0.72, 1.0, 1.0)
const COLOR_FREE := Color(1.0, 0.66, 0.30, 1.0)
const COLOR_WARN := Color(0.96, 0.60, 0.44, 1.0)
const COLOR_SLEEP := Color(0.56, 0.64, 0.88, 1.0)

var db: DefDatabase = null
var pawns: Array = []
var selected: Array = []
var font: Font = null
var font_size := 12
var _hover := -1


func setup(database: DefDatabase, subjects: Array, ui_font: Font = null) -> void:
	db = database
	pawns = subjects
	font = ui_font if ui_font != null else ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_selected(subjects: Array) -> void:
	selected = subjects.duplicate()
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _card_rect(index: int) -> Rect2:
	return Rect2(Vector2(LEFT + float(index) * (CARD_W + GAP), TOP),
		Vector2(CARD_W, CARD_H))


func _hit(pos: Vector2) -> int:
	for i in range(pawns.size()):
		if _card_rect(i).has_point(pos):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var next := _hit((event as InputEventMouseMotion).position)
		if next != _hover:
			_hover = next
			queue_redraw()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
			return
		var index := _hit(mb.position)
		if index >= 0:
			pawn_clicked.emit(pawns[index] as Pawn)
			accept_event()


func _draw() -> void:
	if pawns.is_empty():
		return
	var font_res := font if font != null else ThemeDB.fallback_font
	for i in range(pawns.size()):
		var pawn := pawns[i] as Pawn
		if pawn == null:
			continue
		var r := _card_rect(i)
		var is_selected := selected.has(pawn)
		draw_rect(r, COLOR_BG, true)
		draw_rect(r, COLOR_SELECTED if is_selected else COLOR_BORDER,
			false, 2.0 if is_selected else 1.0)

		# 头像占位：有芯片蓝底，无芯片橙底，中央一个简笔头
		var face := Rect2(r.position + Vector2(4, 5), Vector2(FACE_W, CARD_H - 10))
		draw_rect(face, COLOR_CHIP if pawn.has_chip else COLOR_FREE, true)
		draw_circle(face.position + Vector2(face.size.x * 0.5, 13.0), 9.0,
			Color(0.94, 0.87, 0.79, 1.0))
		draw_rect(Rect2(face.position + Vector2(6, 24),
			Vector2(face.size.x - 12, face.size.y - 24)),
			Color(0.16, 0.21, 0.28, 1.0), true)

		var tx := r.position.x + FACE_W + 10.0
		var name := pawn.label()
		draw_string(font_res, Vector2(tx, r.position.y + 18.0), name,
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - FACE_W - 14.0, font_size, COLOR_TEXT)
		draw_string(font_res, Vector2(tx, r.position.y + 34.0), _status(pawn),
			HORIZONTAL_ALIGNMENT_LEFT, r.size.x - FACE_W - 14.0, font_size - 2,
			_status_color(pawn))

		# 顶部细心情条
		var bar := Rect2(r.position + Vector2(FACE_W + 10.0, CARD_H - 10.0),
			Vector2(r.size.x - FACE_W - 18.0, 3.0))
		draw_rect(bar, Color(0.16, 0.20, 0.24, 1.0), true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(pawn.mood, 0.0, 1.0),
			bar.size.y)), Color(0.42, 0.72, 0.46, 1.0), true)


func _status(pawn: Pawn) -> String:
	return CrewStrip.status_text(pawn)


## 中文状态名：头像条与人员名册共用同一套措辞
static func status_text(pawn: Pawn) -> String:
	if pawn.hediffs.has("Suffocating"):
		return "缺氧"
	if pawn.behavior_state == "sleep" or pawn.use_active and pawn.use_def == "Bed":
		return "睡眠中"
	if pawn.current_task.begins_with("interact:"):
		return "交互中"
	if pawn.current_task == "move":
		return "赶路中"
	# 待命优先于「闲置」：玩家看得出这个人是在等指派，不是没事干
	if pawn.command_hold:
		return "待命"
	if pawn.use_active:
		return "工作中"
	return "闲置"


func _status_color(pawn: Pawn) -> Color:
	if pawn.hediffs.has("Suffocating"):
		return COLOR_WARN
	if pawn.behavior_state == "sleep":
		return COLOR_SLEEP
	return COLOR_DIM
