## Ring Cosmo · 选中信息面板（摘要 → 维度按钮 → 维度详情弹框）
## 自下而上三段：左下摘要面板、其上的维度按钮行、按钮上方弹出的详情框。
## 摘要面板右侧另有 ActionBar（正方形动作按钮），顶边与摘要面板顶边齐平，命令在里面。
## 只有「单选一个 Pawn」出维度按钮；设施/墙/多选只出摘要与动作条；无选中整体隐藏。
## 主面板 mouse_filter = STOP：点面板本身不掉选中（穿透到世界会被判成点空地）。
## 数据全部现取现算，不做缓存；每 0.25 秒按当前选中重算一次文本。
extends Control
class_name InfoPanel

## 按下「命令」按钮：由 game_screen 读当前选中，逐人过服从判定后切换待命状态。
signal command_pressed

const PANEL_W := 380.0
const SUMMARY_H := 152.0
const BTN_H := 34.0
const BTN_GAP := 6.0
## 动作按钮条与摘要面板之间的横向间距
const ACTION_GAP := 10.0
const POPUP_GAP := 8.0
const POPUP_MIN_W := 380.0
const POPUP_MAX_W := 560.0
const PAD := 12.0
const REFRESH_SECONDS := 0.25

const DIMS: Array[String] = ["abilities", "status", "needs", "mood", "health", "gear"]
const DIM_LABELS: Dictionary = {
	"abilities": "属性", "status": "状态", "needs": "需求", "mood": "心情",
	"health": "健康", "gear": "装备",
}
## 五维能力的键 → 中文（AbilityDef 的 label 尚未建 Def，先就地映射）
const ABILITY_LABELS: Array = [
	["力量", "Strength"], ["韧性", "Toughness"], ["制作", "Crafting"],
	["建造", "Construction"], ["智识", "Intellect"],
]
const PART_STATE_NAMES: Array[String] = ["正常", "轻伤", "重伤"]

const COLOR_BG := Color(0.06, 0.09, 0.13, 0.94)
const COLOR_POPUP_BG := Color(0.045, 0.068, 0.10, 0.97)
const COLOR_BORDER := Color(0.24, 0.33, 0.45, 1.0)
const COLOR_TEXT := Color(0.80, 0.88, 0.96, 1.0)
const COLOR_DIM := Color(0.56, 0.65, 0.76, 1.0)
const COLOR_TITLE := Color(0.93, 0.96, 1.0, 1.0)
const COLOR_WARN := Color(0.90, 0.74, 0.44, 1.0)

var db: DefDatabase = null
var grid: FrameGrid = null

## 底部留白：面板底边 = 屏幕高 - bottom_inset。给左下角按钮条让位。
var bottom_inset: float = 0.0
## 目标留白：页签面板打开时整个状态栏抬到面板上边缘之上
var _want_inset: float = 0.0
var _inset_tween: Tween = null

var _panel: Panel = null
var _title: Label = null
var _body: Label = null
var _btn_row: HBoxContainer = null
## 动作按钮条：贴在摘要面板右侧，与面板底边对齐；命令是第 1 个（最高优先级）
var _action_bar: ActionBar = null
var _buttons: Dictionary = {}      # dim -> Button
var _popup: Panel = null
var _popup_title: Label = null
var _popup_body: Label = null
## 健康维度用自绘两栏面板（部位 + 能力条），替代纯文本 body
var _health_view: HealthView = null
## 需求维度用自绘刻度条（标签 + 分档色长条 + 刻度），替代纯文本 body
var _need_bars: NeedBars = null

var _active := ""
var _pawns: Array = []
var _focus: Dictionary = {}
var _pawn: Pawn = null
var _accum := 0.0


func setup(database: DefDatabase, target_grid: FrameGrid) -> void:
	db = database
	grid = target_grid
	_build()


func _build() -> void:
	# 根节点不拦事件：只有摘要面板与弹框本体拦，空白区域照常点世界
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _panel_style(COLOR_BG))
	add_child(_panel)

	_title = _make_label(16, COLOR_TITLE)
	add_child(_title)

	_body = _make_label(14, COLOR_TEXT)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_body)

	_btn_row = HBoxContainer.new()
	_btn_row.add_theme_constant_override("separation", int(BTN_GAP))
	_btn_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_btn_row)
	for dim in DIMS:
		_btn_row.add_child(_make_dim_button(dim))

	_action_bar = ActionBar.new()
	add_child(_action_bar)
	_action_bar.add_action("command", "命令", "flag")
	_action_bar.action_pressed.connect(_on_action_pressed)

	_popup = Panel.new()
	_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_popup.add_theme_stylebox_override("panel", _panel_style(COLOR_POPUP_BG))
	_popup.visible = false
	add_child(_popup)

	_popup_title = _make_label(15, COLOR_TITLE)
	_popup_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(_popup_title)

	_popup_body = _make_label(13, COLOR_TEXT)
	_popup_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.add_child(_popup_body)

	_health_view = HealthView.new()
	_popup.add_child(_health_view)
	_health_view.setup(_popup.get_theme_font("font"))
	_health_view.visible = false

	_need_bars = NeedBars.new()
	_popup.add_child(_need_bars)
	_need_bars.setup(_popup.get_theme_font("font"))
	_need_bars.visible = false

	_layout()
	_set_buttons_visible(false)


func _panel_style(bg: Color) -> StyleBoxFlat:
	return UiStyle.panel(bg, COLOR_BORDER, 4)


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_dim_button(dim: String) -> Button:
	var button := Button.new()
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.text = str(DIM_LABELS.get(dim, dim))
	button.custom_minimum_size = Vector2(0, BTN_H)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _button_style(state))
	button.pressed.connect(_on_dim_pressed.bind(dim))
	_buttons[dim] = button
	return button


func _button_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(3)
	style.set_content_margin_all(4)
	style.set_border_width_all(1)
	match state:
		"normal":
			style.bg_color = Color(0.09, 0.13, 0.19, 0.96)
			style.border_color = Color(0.20, 0.28, 0.38, 1)
		"hover":
			style.bg_color = Color(0.15, 0.21, 0.30, 0.98)
			style.border_color = Color(0.34, 0.46, 0.60, 1)
		_:
			style.bg_color = Color(0.22, 0.40, 0.58, 1)
			style.border_color = Color(0.48, 0.72, 0.92, 1)
	return style


# ---------- 布局：以底边为基准向上排 ----------

func _layout() -> void:
	# 底边扣掉按钮条占的高度，整个面板（摘要 / 维度按钮 / 弹框）跟着上移
	var h := size.y - bottom_inset
	var summary_h := _summary_h()
	var summary_top := h - summary_h
	_panel.position = Vector2(0, summary_top)
	_panel.size = Vector2(PANEL_W, summary_h)
	_title.position = Vector2(PAD, summary_top + PAD - 2.0)
	_title.size = Vector2(PANEL_W - PAD * 2.0, 22.0)
	_body.position = Vector2(PAD, summary_top + PAD + 22.0)
	_body.size = Vector2(PANEL_W - PAD * 2.0, summary_h - PAD * 2.0 - 22.0)
	var row_top := _row_top()
	_btn_row.position = Vector2(0, row_top)
	_btn_row.size = Vector2(PANEL_W, BTN_H)
	# 动作按钮条贴面板右侧，顶边与摘要面板顶边齐平：面板长高时按钮跟着上移
	if _action_bar != null:
		_action_bar.position = Vector2(PANEL_W + ACTION_GAP, summary_top)


## 摘要高度随文本行数变化：多选时人数多，面板向上长，不吃掉上面的画面。
func _summary_h() -> float:
	var text_h := 0.0
	if _body != null:
		text_h = _body.get_combined_minimum_size().y
	return clampf(PAD * 2.0 + 22.0 + text_h, SUMMARY_H, 440.0)


## 弹框底边贴住按钮行上沿，向上生长；高度取文本自然高度。
func _layout_popup() -> void:
	if _popup == null or not _popup.visible:
		return
	var row_top := _row_top()
	var bottom := row_top - POPUP_GAP
	_popup_title.position = Vector2(PAD, PAD - 2.0)
	var w: float
	var h: float
	if _health_view != null and _health_view.visible:
		_health_view.position = Vector2(PAD, PAD + 20.0)
		w = clampf(_health_view.size.x + PAD * 2.0, POPUP_MIN_W, POPUP_MAX_W + 60.0)
		h = _health_view.size.y + PAD * 2.0 + 20.0
	elif _need_bars != null and _need_bars.visible:
		_need_bars.position = Vector2(PAD, PAD + 20.0)
		w = clampf(_need_bars.size.x + PAD * 2.0, POPUP_MIN_W, POPUP_MAX_W + 60.0)
		h = _need_bars.size.y + PAD * 2.0 + 20.0
	else:
		var text_w := _popup_body.get_combined_minimum_size().x
		var body_h := _popup_body.get_combined_minimum_size().y
		w = clampf(text_w + PAD * 2.0, POPUP_MIN_W, POPUP_MAX_W)
		_popup_body.position = Vector2(PAD, PAD + 20.0)
		_popup_body.size = Vector2(w - PAD * 2.0, body_h)
		h = body_h + PAD * 2.0 + 20.0
	_popup.position = Vector2(0, bottom - h)
	_popup.size = Vector2(w, h)


# ---------- 对外 ----------

## 选中变化：pawns 为选中的 Pawn 数组，focus 为设施/墙/地面聚焦信息。
func refresh(pawns: Array, focus: Dictionary) -> void:
	_pawn = _single_pawn(pawns)
	if _pawn == null:
		_active = ""
	_pawns = pawns
	_focus = focus
	# 点空地（floor）不算选中：面板隐藏，避免左下角常驻一块空面板
	visible = _pawn != null or not _focus.is_empty() or pawns.size() > 0
	if visible and _pawn == null and str(_focus.get("kind", "")) == "floor":
		visible = false
	if not visible:
		_close_popup()
		return
	_set_buttons_visible(_pawn != null)
	_apply_button_state()
	_refresh_content()


func _process(delta: float) -> void:
	if not visible:
		return
	_accum += delta
	if _accum < REFRESH_SECONDS:
		return
	_accum = 0.0
	_refresh_content()


func _single_pawn(pawns: Array) -> Pawn:
	if pawns.size() != 1:
		return null
	return pawns[0] as Pawn


# ---------- 内容 ----------

## 单选：维度按钮行 + 动作条；多选：只留动作条；无选中：两者都隐藏。
func _set_buttons_visible(has_single: bool) -> void:
	var has_any := not _pawns.is_empty()
	for dim in _buttons.keys():
		(_buttons[dim] as Button).visible = has_single
	_btn_row.visible = has_single
	if _action_bar != null:
		_action_bar.visible = has_any
	if not _btn_row.visible:
		_close_popup()


func _apply_button_state() -> void:
	for dim in _buttons.keys():
		var button := _buttons[dim] as Button
		button.button_pressed = dim == _active


func _refresh_content() -> void:
	if _pawn != null:
		_title.text = "单位 · %s" % Loc.def_label(_pawn.def_name, db)
		_body.text = "\n".join(_summary_lines(_pawn))
	elif _pawns.size() > 1:
		_title.text = "%d 人 · %s" % [_pawns.size(),
			"待命中" if _any_hold() else "平均心情 %d%%" % _pct(_avg_mood())]
		_body.text = "\n".join(_multi_lines())
	elif not _focus.is_empty():
		_title.text = _focus_title()
		_body.text = "\n".join(_focus_lines())
	else:
		_close_popup()
		visible = false
		return
	_refresh_actions()
	# 摘要内容变长（多选名单）时向上长，不遮住上方画面
	var want_h := _summary_h()
	if not is_equal_approx(_panel.size.y, want_h):
		_layout()
	if _active.is_empty():
		return
	_popup_title.text = "%s · %s" % [
		str(DIM_LABELS.get(_active, "")), Loc.def_label(_pawn.def_name, db)]
	# 健康维度：自绘两栏（部位 + 能力条）；需求维度：自绘刻度条；其余仍是纯文本
	var use_health := _active == "health" and _pawn.health != null and _health_view != null
	var use_needs := _active == "needs" and _need_bars != null
	if _health_view != null:
		_health_view.visible = use_health
	if _need_bars != null:
		_need_bars.visible = use_needs
	if _popup_body != null:
		_popup_body.visible = not (use_health or use_needs)
	if use_health:
		_health_view.bind(_pawn, db)
	elif use_needs:
		_need_bars.bind(_pawn, db)
	else:
		_popup_body.text = "\n".join(_dim_lines(_active, _pawn))
		_popup_body.size = Vector2(_popup_body.size.x, _popup_body.get_combined_minimum_size().y)
	_popup.visible = true
	_layout_popup()


func _summary_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("身份 %s · %s　格 (%d,%d)" % [
		"芯片" if pawn.has_chip else "无芯片",
		"囚犯" if pawn.is_prisoner else "自由民",
		pawn.cell.x, pawn.cell.y])
	out.append("行为 %s　任务 %s" % [
		_state_name(pawn.behavior_state),
		pawn.current_task if not pawn.current_task.is_empty() else "—"])
	out.append("心情 %s　信任 %.2f" % [_bar(pawn.mood), pawn.trust])
	if pawn.command_hold:
		out.append("命令 待命中（不吃不睡，等指派）")
	out.append("点上方维度看详细")
	return out


## 多选摘要：有人处于命令态时逐人报睡眠/饮食/健康/装备（装备系统未做，占位）；
## 否则报全组最缺的需求，再列每人一行。
func _multi_lines() -> PackedStringArray:
	var out := PackedStringArray()
	if _any_hold():
		for subject in _pawns:
			var pawn := subject as Pawn
			if pawn == null:
				continue
			var hp := pawn.health.efficiency() if pawn.health != null else 1.0
			# 四项挤在一行：标签两字保留，数字不带 %，宽度压在 PANEL_W 内
			out.append("%s%s　睡眠%d　饮食%d　健康%d　装备%d件" % [
				"·" if pawn.command_hold else "",
				pawn.label(), _pct(_need_value(pawn, "Rest")),
				_pct(_need_value(pawn, "Hunger")), _pct(hp), pawn.gear.size()])
		return out
	var worst_name := ""
	var worst_value := 1.01
	var worst_pawn := ""
	for subject in _pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		for key in pawn.needs.keys():
			var value := _need_value(pawn, str(key))
			if value < worst_value:
				worst_value = value
				worst_name = str(key)
				worst_pawn = pawn.label()
	if not worst_name.is_empty():
		out.append("最缺 %s（%s %d%%）" % [
			Loc.def_label(worst_name, db), worst_pawn, _pct(worst_value)])
	for subject in _pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		out.append("%s　(%d,%d)　%s" % [
			pawn.label(), pawn.cell.x, pawn.cell.y,
			_state_name(pawn.behavior_state)])
	out.append("右键前往　命令待命")
	return out


func _any_hold() -> bool:
	for subject in _pawns:
		var pawn := subject as Pawn
		if pawn != null and pawn.command_hold:
			return true
	return false


func _avg_mood() -> float:
	var total := 0.0
	var count := 0
	for subject in _pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		total += pawn.mood
		count += 1
	return total / maxf(1.0, float(count))


func _need_value(pawn: Pawn, need_name: String) -> float:
	var entry: Dictionary = pawn.needs.get(need_name, {})
	return clampf(float(entry.get("value", 1.0)), 0.0, 1.0)


func _pct(value: float) -> int:
	return int(round(clampf(value, 0.0, 1.0) * 100.0))


## 有人处于待命态时按钮转激活色；文案始终是「命令」，不随状态改名
func _refresh_actions() -> void:
	if _action_bar == null:
		return
	_action_bar.set_action_active("command", _any_hold())


func _on_action_pressed(action_id: String) -> void:
	if action_id == "command":
		command_pressed.emit()


func _focus_title() -> String:
	match str(_focus.get("kind", "")):
		"structure":
			return "设施 · %s" % Loc.def_label(str(_focus.get("def", "")), db)
		"wall":
			return "墙 · %s" % Loc.def_label(str(_focus.get("def", "")), db)
		"floor":
			return "地面"
	return "选中"


func _focus_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var cell: Vector2i = _focus.get("cell", Vector2i.ZERO)
	match str(_focus.get("kind", "")):
		"structure":
			var def_name := str(_focus.get("def", ""))
			var footprint: Vector2i = grid.get_cell(cell).get("structure_size", Vector2i.ONE)
			out.append("尺寸 %d×%d　位置 (%d,%d)" % [footprint.x, footprint.y, cell.x, cell.y])
			var def := db.get_def(def_name) if db != null else null
			if def != null:
				var work := float(def.get_field("workAmount", 0.0))
				out.append("工作量 %d　质量 %.0f" % [int(work), float(def.get_field("mass", 0.0))])
				var function := str(def.get_field("functionHint", ""))
				if not function.is_empty():
					out.append("功能 %s" % Loc.ref_label(function, db))
				out.append("通行 %s" % (
					"可通行 ×%.2f" % float(def.get_field("moveSpeedMultiplier", 1.0))
					if bool(def.get_field("passable", false)) else "不可通行"))
			out.append("右键：让选中单位前往交互")
		"wall":
			out.append("位置 (%d,%d)" % [cell.x, cell.y])
			out.append("不可通行，挡气密与视线")
		"floor":
			var floor_name := str(_focus.get("def", ""))
			out.append("材质 %s" % Loc.ref_label(floor_name, db) if not floor_name.is_empty() else "材质 无地板")
			out.append("位置 (%d,%d)" % [cell.x, cell.y])
	return out


# ---------- 五个维度 ----------

func _dim_lines(dim: String, pawn: Pawn) -> PackedStringArray:
	if pawn == null:
		return PackedStringArray(["未选中单位"])
	match dim:
		"abilities":
			return _ability_lines(pawn)
		"status":
			return _status_lines(pawn)
		"needs":
			# 需求页走自绘刻度条（NeedBars），这里只留兜底文本
			return PackedStringArray()
		"mood":
			return _mood_lines(pawn)
		"health":
			return _health_lines(pawn)
		"gear":
			return _gear_lines(pawn)
	return PackedStringArray()


func _ability_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	var true_data := pawn.grants_true_data
	out.append("数据来源 %s" % ("真实值（有真实数据权限）" if true_data else "自称值（无权限，可能虚报）"))
	var i := 0
	while i < ABILITY_LABELS.size():
		var parts := PackedStringArray()
		for _k in range(2):
			if i >= ABILITY_LABELS.size():
				break
			var pair: Array = ABILITY_LABELS[i]
			var key := str(pair[1])
			var value := pawn.get_raw_ability(key) if true_data else pawn.get_display_ability(key)
			var marks := ["", " †", " ‡"]
			parts.append("%s %4.1f%s" % [
				str(pair[0]), value, str(marks[clampi(pawn.interest_of(key), 0, 2)])])
			i += 1
		out.append("　".join(parts))
	out.append("火炬 † 好奇 ‡ 狂热；宣称值在生成时固化，不随成长更新")
	out.append("移动速度 %.2f" % pawn.move_speed)
	# 图8 的「最低/最高舒适温度」：取自 RaceDef，不写死
	if pawn.kind_def != null:
		var race := db.get_def(str(pawn.kind_def.get_field("race", "")))
		if race != null:
			out.append("舒适温度 %.0f°C ~ %.0f°C" % [
				float(race.get_field("comfortMin", 15.0)),
				float(race.get_field("comfortMax", 26.0))])
	var build_stat := StatBlock.breakdown(pawn, pawn.get_raw_ability("Construction"), db)
	if not is_equal_approx(float(build_stat["result"]), float(build_stat["base"])):
		var pieces := PackedStringArray()
		for part in build_stat["parts"]:
			pieces.append("%s ×%.2f" % [str(part["source"]), float(part["factor"])])
		out.append("建造效率 %.1f → %.1f（%s）" % [
			float(build_stat["base"]), float(build_stat["result"]), "，".join(pieces)])
	if pawn.traits.is_empty():
		out.append("特质 —")
	else:
		var names := PackedStringArray()
		for trait_name in pawn.traits:
			names.append(Loc.def_label(str(trait_name), db))
		out.append("特质 %s" % "、".join(names))
	if not true_data:
		out.append("实测值需靠长期表现推断")
	out.append("心情 %d%% → 目标 %d%%　%s%s" % [
		int(round(pawn.mood * 100.0)), int(round(pawn.mood_target * 100.0)), pawn.mood_state,
		"　睡眠锁定" if pawn.mood_locked else ""])
	if pawn.active_thoughts.is_empty():
		out.append("想法 无")
	for entry in pawn.active_thoughts:
		var remaining := float(entry.get("remaining", 0.0))
		var tail := "" if remaining <= 0.0 else "（%d 秒）" % int(round(remaining))
		out.append("　%s %+.2f%s" % [str(entry.get("label", "")),
			float(entry.get("mood", 0.0)), tail])
	return out


func _status_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("种类 %s" % Loc.def_label(pawn.def_name, db))
	out.append("身份 %s · %s" % [
		"芯片持有" if pawn.has_chip else "无芯片",
		"囚犯" if pawn.is_prisoner else "自由民"])
	out.append("行为 %s" % _state_name(pawn.behavior_state))
	out.append("任务 %s" % (pawn.current_task if not pawn.current_task.is_empty() else "—"))
	if not pawn.commanded_task.is_empty():
		out.append("玩家指令 %s　折扣 ×%.2f" % [pawn.commanded_task, pawn.command_discount])
	out.append("信任 %.2f" % pawn.trust)
	if not pawn.last_verdict.is_empty():
		out.append("最近裁决 %s" % pawn.last_verdict)
	if not pawn.last_decision_reason.is_empty():
		out.append("决策理由 %s" % pawn.last_decision_reason)
	out.append("位置 格(%d,%d)　连续 (%.1f, %.1f) 米　路径剩余 %d 格" % [
		pawn.cell.x, pawn.cell.y, pawn.pos.x, pawn.pos.y, pawn.path.size()])
	out.append("移动 %.2f 米/秒（一格 = 一米）" % Locomotion.speed(pawn, db))
	return out


func _mood_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	out.append("心情 %s %.2f" % [_bar(pawn.mood), pawn.mood])
	out.append("信任 %s %.2f" % [_bar(pawn.trust), pawn.trust])
	out.append("需求")
	if pawn.needs.is_empty():
		out.append("　无需求条目")
	for need_name in pawn.needs.keys():
		var need: Dictionary = pawn.needs[need_name]
		var value := float(need.get("value", 0.0))
		var critical := float(need.get("critical_threshold", 0.0))
		out.append("　%s %s %.2f%s" % [
			Loc.def_label(str(need_name), db), _bar(value), value,
			"　临界" if value <= critical else ""])
	out.append("记忆 %d 条　关系 %d 人" % [pawn.memory_stack.size(), pawn.social_relations.size()])
	return out


func _health_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	if pawn.health == null:
		return PackedStringArray(["无健康数据"])
	out.append("效率 %.0f%%　%s" % [
		pawn.health.efficiency() * 100.0,
		"存活" if pawn.health.is_alive() else "已死亡"])
	if pawn.hediffs.is_empty():
		out.append("状态效果 —")
	else:
		for item in pawn.hediffs:
			var hediff := item as Hediff
			if hediff == null:
				continue
			out.append("状态 %s　效率 ×%.2f" % [hediff.label(db), hediff.efficiency()])
	for part in pawn.health.parts:
		var state := int(part.get("state", 0))
		out.append("%s %d/%d %s" % [
			Loc.def_label(str(part.get("name", "")), db),
			int(float(part.get("hp", 0.0))), int(float(part.get("max_hp", 0.0))),
			PART_STATE_NAMES[clampi(state, 0, 2)]])
	if not pawn.health.cause_of_death.is_empty():
		out.append("死因 %s" % pawn.health.cause_of_death)
	return out


func _gear_lines(pawn: Pawn) -> PackedStringArray:
	var out := PackedStringArray()
	var slot_names := {"head": "头部", "torso": "躯干", "legs": "腿部", "feet": "脚部"}
	if pawn.gear.is_empty():
		out.append("装备 —")
	else:
		for gear_name in pawn.gear:
			var def: RingDef = db.get_def(str(gear_name)) if db != null else null
			var label := Loc.def_label(str(gear_name), db)
			if def == null:
				out.append("装备 %s" % label)
			elif def.def_type == "ApparelDef":
				out.append("%s %s　保暖+%d　护甲%d%%" % [
					str(slot_names.get(str(def.get_field("slot", "")), "装备")), label,
					int(def.get_field("insulation", 0.0)),
					int(round(float(def.get_field("armor", 0.0)) * 100.0))])
			elif def.def_type == "WeaponDef":
				out.append("武器 %s　伤害%d　射程%d" % [
					label, int(def.get_field("damage", 0.0)), int(def.get_field("range", 0.0))])
			else:
				out.append("芯片 %s" % label)
		out.append("合计 保暖+%d　护甲%d%%　移速×%.2f" % [
			int(pawn.insulation(db)), int(round(pawn.armor(db) * 100.0)),
			1.0 + pawn.gear_mod("moveSpeed", db)])
	out.append("指挥权限 %s" % ("有" if pawn.grants_command else "无"))
	out.append("真实数据 %s" % ("有" if pawn.grants_true_data else "无"))
	out.append("囚犯标记 %s" % ("是" if pawn.is_prisoner else "否"))
	return out


# ---------- 工具 ----------

func _state_name(state: String) -> String:
	match state:
		"idle":
			return "空闲"
		"move":
			return "移动中"
		"work":
			return "工作中"
		"sleep":
			return "睡觉"
		"nap":
			return "小憩"
		"wander":
			return "散步（半速）"
		"loiter":
			return "发呆"
		"use":
			return "使用设施"
		"operate":
			return "操作"
	return state


## 10 格字符条，避免依赖字形外的图形资源。
func _bar(value: float) -> String:
	var filled := int(round(clampf(value, 0.0, 1.0) * 10.0))
	return "[" + "#".repeat(filled) + "-".repeat(10 - filled) + "]"


# ---------- 维度按钮 ----------

func _on_dim_pressed(dim: String) -> void:
	if _active == dim:
		_active = ""
		_close_popup()
	else:
		_active = dim
	_apply_button_state()
	if _pawn == null:
		_close_popup()
		return
	_refresh_content()


## 关闭当前维度弹框；返回是否确实有关掉东西（供 Esc 分级判断）。
func close_dimension() -> bool:
	if _active.is_empty():
		return false
	_active = ""
	_apply_button_state()
	_close_popup()
	return true


## 维度按钮行的上沿。_layout 与 _layout_popup 必须用同一个式，否则弹框会压住按钮行。
func _row_top() -> float:
	return size.y - bottom_inset - _summary_h() - BTN_GAP - BTN_H


## 设置底部留白。可见时用 160ms 上滑到新位（页签面板打开时抬到面板上沿之上），
## 不可见时直接落位，避免面板还没出来就先播动画。
func set_bottom_inset(value: float) -> void:
	_want_inset = value
	if not visible or not is_inside_tree():
		_apply_inset(value)
		return
	if is_equal_approx(value, bottom_inset):
		return
	_tween_inset(bottom_inset, value)


## 弹出：与 ActionBar / 页签面板同一段动效，从下方 24px 处向上滑到位
func slide_in_from_below() -> void:
	_apply_inset(_want_inset + 24.0)
	_tween_inset(_want_inset + 24.0, _want_inset)


func _tween_inset(from: float, to: float) -> void:
	_kill_inset_tween()
	_inset_tween = UiMotion.tween_value(self, _apply_inset, from, to)


func _apply_inset(v: float) -> void:
	bottom_inset = v
	_layout()
	_layout_popup()


func _kill_inset_tween() -> void:
	if _inset_tween != null and _inset_tween.is_valid():
		_inset_tween.kill()
	_inset_tween = null


func _close_popup() -> void:
	if _popup != null:
		_popup.visible = false
	if _popup_body != null:
		_popup_body.text = ""
	if _health_view != null:
		_health_view.visible = false
	if _need_bars != null:
		_need_bars.visible = false
