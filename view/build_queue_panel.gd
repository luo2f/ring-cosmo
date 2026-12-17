## Ring Cosmo · 建造队列面板
## 右侧列出待建任务：名称、格坐标、状态、进度，每行带取消按钮。
## 只读 BuildQueue 与 Def 数据；取消动作通过信号交给 game_screen（退料、放人都在那边）。
extends Control
class_name BuildQueuePanel

signal cancel_requested(job_id: int)
signal pause_toggled(paused: bool)
signal priority_changed(job_id: int, value: int)
signal assign_requested(job_id: int)

const COLOR_BG := Color(0.055, 0.07, 0.10, 0.94)
const COLOR_BORDER := Color(0.20, 0.28, 0.38, 1.0)
const COLOR_TITLE := Color(0.72, 0.82, 0.93, 1.0)
const COLOR_ROW := Color(0.82, 0.88, 0.95, 1.0)
const COLOR_DIM := Color(0.55, 0.64, 0.75, 1.0)
const ROW_H := 22.0
const STATE_NAMES := {
	"waiting": "待派工",
	"hauling": "搬运中",
	"moving": "前往中",
	"working": "施工中",
}

var _title: Label = null
var _pause_btn: Button = null
var _rows: VBoxContainer = null
var _bg: Panel = null
var _paused: bool = false


func setup() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = Panel.new()
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.panel(COLOR_BG, COLOR_BORDER, 4)
	_bg.add_theme_stylebox_override("panel", style)
	add_child(_bg)

	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", 15)
	_title.add_theme_color_override("font_color", COLOR_TITLE)
	add_child(_title)

	_pause_btn = Button.new()
	_pause_btn.text = "暂停"
	_pause_btn.tooltip_text = "暂停/继续整条建造队列"
	_pause_btn.focus_mode = Control.FOCUS_NONE
	_pause_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_btn.custom_minimum_size = Vector2(48.0, 20.0)
	_pause_btn.add_theme_font_size_override("font_size", 12)
	_pause_btn.pressed.connect(_on_pause_pressed)
	add_child(_pause_btn)

	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override("separation", 4)
	add_child(_rows)
	_refresh_layout()


func _refresh_layout() -> void:
	var width := size.x
	var height := size.y
	_bg.position = Vector2.ZERO
	_bg.size = size
	_title.position = Vector2(12.0, 8.0)
	_title.size = Vector2(width - 24.0 - 52.0, 22.0)
	_pause_btn.position = Vector2(width - 12.0 - 48.0, 8.0)
	_pause_btn.size = Vector2(48.0, 20.0)
	_rows.position = Vector2(12.0, 34.0)
	_rows.size = Vector2(width - 24.0, maxf(0.0, height - 44.0))
	for child in _rows.get_children():
		child.queue_free()


## 刷新列表：jobs 为 BuildQueue.jobs，最多显示 6 条，超出提示总数。
## paused 决定暂停按钮文字；每行带优先级与指派按钮。
func refresh(jobs: Array, db: DefDatabase, paused: bool = false) -> void:
	_paused = paused
	_pause_btn.text = "继续" if paused else "暂停"
	# 空队列时整体隐藏：RimWorld 式右下角只留状态角，不被空框占住
	visible = not jobs.is_empty()
	if not visible:
		return
	_title.text = "建造队列 %d%s" % [jobs.size(), "（已暂停）" if paused else ""]
	for child in _rows.get_children():
		child.queue_free()
	var shown := mini(jobs.size(), 6)
	for i in range(shown):
		var job: Dictionary = jobs[i]
		var name_text := Loc.def_label(str(job["def_name"]), db)
		var state := str(STATE_NAMES.get(str(job["state"]), str(job["state"])))
		var ratio := clampf(float(job["work_done"]) / maxf(1.0, float(job["work_total"])), 0.0, 1.0)
		var origin: Vector2i = job["origin"]
		var line := "%s (%d,%d)　%s %d%%" % [name_text, origin.x, origin.y, state, int(ratio * 100.0)]
		if str(job["state"]) == "hauling":
			var cost: Dictionary = job.get("cost", {})
			var delivered: Dictionary = job.get("delivered", {})
			var need := 0.0
			var got := 0.0
			for key in cost.keys():
				need += float(cost[key])
				got += minf(float(cost[key]), float(delivered.get(str(key), 0.0)))
			line = "%s (%d,%d)　搬运 %.0f/%.0f" % [name_text, origin.x, origin.y, got, need]
		_rows.add_child(_make_job_row(line, job))
	if jobs.size() > shown:
		_rows.add_child(_make_row("…另有 %d 项" % (jobs.size() - shown), COLOR_DIM))


func _on_pause_pressed() -> void:
	pause_toggled.emit(not _paused)


func _make_row(text: String, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	label.custom_minimum_size = Vector2(0.0, ROW_H)
	return label


## 任务行：优先级数字（点击循环 1→2→3→4→1）+ 文字 + 指派 + 取消。
func _make_job_row(text: String, job: Dictionary) -> HBoxContainer:
	var job_id := int(job["id"])
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0.0, ROW_H)
	row.add_theme_constant_override("separation", 4)

	var prio := Button.new()
	prio.text = "P%d" % clampi(int(job.get("priority", 3)), 1, 4)
	prio.tooltip_text = "点击循环优先级：1 最高，4 最低"
	prio.focus_mode = Control.FOCUS_NONE
	prio.mouse_filter = Control.MOUSE_FILTER_STOP
	prio.custom_minimum_size = Vector2(26.0, ROW_H)
	prio.add_theme_font_size_override("font_size", 12)
	prio.pressed.connect(func() -> void: priority_changed.emit(job_id,
		(clampi(int(job.get("priority", 3)), 1, 4) % 4) + 1))
	row.add_child(prio)

	var label := _make_row(text, COLOR_ROW)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)

	var forced := bool(job.get("forced", false))
	var assign := Button.new()
	assign.text = "派" if not forced else "派*"
	assign.tooltip_text = "把当前选中的乘员指派到该任务；派* 表示已手动锁定"
	assign.focus_mode = Control.FOCUS_NONE
	assign.mouse_filter = Control.MOUSE_FILTER_STOP
	assign.custom_minimum_size = Vector2(26.0, ROW_H)
	assign.add_theme_font_size_override("font_size", 12)
	assign.pressed.connect(func() -> void: assign_requested.emit(job_id))
	row.add_child(assign)

	var cancel := Button.new()
	cancel.text = "×"
	cancel.tooltip_text = "取消该任务；已搬材料留在工地，可复用"
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.mouse_filter = Control.MOUSE_FILTER_STOP
	cancel.custom_minimum_size = Vector2(20.0, ROW_H)
	cancel.add_theme_font_size_override("font_size", 14)
	cancel.pressed.connect(func() -> void: cancel_requested.emit(job_id))
	row.add_child(cancel)
	return row
