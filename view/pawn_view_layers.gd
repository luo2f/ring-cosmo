## RingCosmo · Pawn 视图（RimWorld 式分层小人，配置驱动）
## 各身体部位独立绘制：读 assets/config/pawn/<style>.json 的 parts 数组，按 z 升序叠画。
## 每层一个 shape 绘制分支；head/body 两组预留 accessory/equipment 空层，后期增量＝加配置行＋加绘制分支。
## 默认 style = "rimworld"； bind() 时按 pawn 数据散列肤色/发色，制服色由身份决定。
## 只把 Pawn 数据映射到 Node；玩法逻辑仍全在 game/ 纯数据层。
extends Node2D
class_name PawnViewLayers

const TILE_SIZE: float = FrameGrid.CELL_SIZE
const CELL_CENTER := Vector2(TILE_SIZE, TILE_SIZE) * 0.5

## 默认外观风格（读 assets/config/pawn/<style>.json）
const DEFAULT_STYLE := "rimworld"
const CONFIG_DIR := "res://assets/config/pawn/"

# ---- 配色（配置色板缺省时的兜底）----
const OUTLINE := Color(0.07, 0.08, 0.11, 0.92)
const SKIN_TONES: Array[Color] = [
	Color(0.98, 0.81, 0.67), Color(0.92, 0.73, 0.57),
	Color(0.79, 0.58, 0.43), Color(0.60, 0.42, 0.31),
]
const HAIR_TONES: Array[Color] = [
	Color(0.17, 0.13, 0.12), Color(0.36, 0.23, 0.14),
	Color(0.63, 0.46, 0.23), Color(0.11, 0.11, 0.13),
]
## 制服色与 rimworld.json 色板保持一致（配置是单一真源，常量做兜底/自检基准）
const SUIT_CHIPPED := Color(0.270588, 0.474510, 0.631373)   # #4579a1
const SUIT_FREE := Color(0.972549, 0.501961, 0.258824)      # #f88042
const SUIT_PRISONER := Color(0.929412, 0.529412, 0.160784)  # #ed8729
const CHIP_GLOW := Color(0.40, 0.88, 1.00)
const SHADOW := Color(0.04, 0.05, 0.08, 0.32)

# ---- 数据层插值（固定步长，与游戏数据层 30Hz 对齐）----
const DATA_STEP := 1.0 / 30.0
var tick_interval: float = DATA_STEP
const STRIDE_RAD_PER_METER := 4.4
const MOVE_EPSILON := 0.05

var pawn: Pawn = null
var status_label: Label = null
var current_state: String = "idle"
var facing: Vector2 = Vector2.DOWN
var lock_facing: bool = false

## 当前外观风格（可在场景中指定，读 assets/config/pawn/<style>.json）
@export var style: String = DEFAULT_STYLE
var _cfg: Dictionary = {}
var _parts: Array = []
var _geo: Dictionary = {}

var _prev_pos := Vector2.ZERO
var _cur_pos := Vector2.ZERO
var _interp: float = 1.0
var _walk_phase: float = 0.0
var _idle_phase: float = 0.0
var _work_phase: float = 0.0
var _sleep_phase: float = 0.0
var _nap_phase: float = 0.0
var _skin: Color = SKIN_TONES[0]
var _hair: Color = HAIR_TONES[0]
var _suit: Color = SUIT_CHIPPED
var _body_width: float = 1.0
var _hair_style: String = "crop"


func _ready() -> void:
	set_process(true)
	if _cfg.is_empty():
		load_style(style)


## 读指定风格配置文件；不存在则回退 DEFAULT_STYLE 的内置默认。
func load_style(style_name: String) -> bool:
	var path := CONFIG_DIR + style_name + ".json"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		if style_name != DEFAULT_STYLE:
			push_warning("[PawnViewLayers] 外观配置不存在 %s，回退 %s" % [path, DEFAULT_STYLE])
			return load_style(DEFAULT_STYLE)
		push_error("[PawnViewLayers] 默认外观配置缺失 %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[PawnViewLayers] 外观配置不是 JSON 对象：%s" % path)
		return false
	_cfg = parsed as Dictionary
	style = str(_cfg.get("style", style_name))
	_geo = _cfg.get("geometry", {}) as Dictionary
	_parts = _cfg.get("parts", []) as Array
	# 按 z 升序排一次，绘制时不再重排
	_parts.sort_custom(func(a, b): return int(a.get("z", 0)) < int(b.get("z", 0)))
	return true


func bind(target: Pawn) -> void:
	pawn = target
	if _cfg.is_empty():
		load_style(style)
	status_label = get_node_or_null("StatusLabel") as Label
	if status_label != null:
		var root_scale := maxf(0.001, get_global_transform().get_scale().x)
		status_label.scale = Vector2.ONE / root_scale
	_pick_colors()
	if pawn != null:
		_prev_pos = pawn.pos
		_cur_pos = pawn.pos
		_interp = 1.0
		position = pawn.pos * TILE_SIZE
	sync_from_data()


## 由 def 名散列肤色/发色（优先取配置色板），制服色由身份决定。
func _pick_colors() -> void:
	if pawn == null:
		return
	var seed_value := absi(hash(pawn.def_name))
	var skin_arr := _cfg.get("palette", {}).get("skin", []) as Array
	var hair_arr := _cfg.get("palette", {}).get("hair", []) as Array
	_skin = _color_from_hex(str(skin_arr[seed_value % skin_arr.size()])) if not skin_arr.is_empty() else SKIN_TONES[seed_value % SKIN_TONES.size()]
	_hair = _color_from_hex(str(hair_arr[(seed_value >> 3) % hair_arr.size()])) if not hair_arr.is_empty() else HAIR_TONES[(seed_value >> 3) % HAIR_TONES.size()]
	if not pawn.appearance.is_empty():
		_skin = _color_from_hex(str(pawn.appearance.get("skin", "#e5b58f")))
		_hair = _color_from_hex(str(pawn.appearance.get("hair", "#4a3326")))
		_hair_style = str(pawn.appearance.get("hair_style", "crop"))
		_body_width = clampf(float(pawn.appearance.get("body_width", 1.0)), 0.8, 1.2)
	if pawn.is_prisoner:
		_suit = _color_from_hex(str(_cfg.get("palette", {}).get("suit_prisoner", ""))) if _cfg.get("palette", {}).has("suit_prisoner") else SUIT_PRISONER
	elif pawn.has_chip:
		_suit = _color_from_hex(str(_cfg.get("palette", {}).get("suit_chipped", ""))) if _cfg.get("palette", {}).has("suit_chipped") else SUIT_CHIPPED
	else:
		_suit = _color_from_hex(str(_cfg.get("palette", {}).get("suit_free", ""))) if _cfg.get("palette", {}).has("suit_free") else SUIT_FREE


func _color_from_hex(hex: String) -> Color:
	if hex.is_empty():
		return Color.WHITE
	return Color.html(hex)


## 几何参数（配置优先，缺省用内置值）
func _g(key: String, fallback: float) -> float:
	return float(_geo.get(key, fallback))


func sync_from_data() -> void:
	if pawn == null:
		return
	if status_label != null:
		status_label.text = "%s · %s" % [
			pawn.def_name,
			pawn.last_verdict if not pawn.last_verdict.is_empty() else "自治"
		]
	queue_redraw()


func _process(delta: float) -> void:
	if pawn == null:
		return
	if not pawn.pos.is_equal_approx(_cur_pos):
		_prev_pos = _cur_pos
		_cur_pos = pawn.pos
		_interp = 0.0
	if _interp < 1.0:
		_interp = minf(1.0, _interp + delta / tick_interval)

	var target := _prev_pos.lerp(_cur_pos, _interp) * TILE_SIZE
	var to_target := target - position
	var dist := to_target.length()
	if dist > MOVE_EPSILON:
		var before := position
		position = target
		var dir := _cur_pos - _prev_pos
		if not lock_facing and dir.length() > 0.0001:
			facing = (facing.lerp(dir.normalized(), clampf(delta * 12.0, 0.0, 1.0))).normalized()
		_walk_phase += before.distance_to(position) / TILE_SIZE * STRIDE_RAD_PER_METER
		current_state = "move"
	else:
		position = target
		var state := pawn.behavior_state
		if state == "sleep":
			current_state = "sleep"
			_sleep_phase += delta
		elif state == "nap":
			current_state = "nap"
			_nap_phase += delta
		elif state == "work" or state == "use" or state == "operate":
			current_state = "work"
			_work_phase += delta * 9.0
		else:
			current_state = "idle"
		_idle_phase += delta * 2.1
	queue_redraw()


func _draw() -> void:
	if pawn == null or _parts.is_empty():
		return
	var scale := _g("draw_scale", 1.15)
	var pivot := Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5 + _g("pivot_offset_y", 12.6))
	draw_set_transform(pivot * (1.0 - scale), 0.0, Vector2(scale, scale))

	if current_state == "sleep":
		_draw_sleep(CELL_CENTER)
		return
	if current_state == "nap":
		_draw_nap(CELL_CENTER)
		return

	# 相位量
	var bob := 0.0
	var leg_swing := 0.0
	var arm_swing := 0.0
	var moving := current_state == "move"
	var working := current_state == "work"
	if moving:
		bob = absf(sin(_walk_phase)) * 1.05
		leg_swing = sin(_walk_phase) * 2.0
		arm_swing = sin(_walk_phase) * 1.4
	elif working:
		bob = absf(sin(_work_phase)) * 0.45
		arm_swing = sin(_work_phase) * 2.8
	else:
		bob = sin(_idle_phase) * 0.3

	var flip := 1.0 if facing.x >= 0.0 else -1.0
	var is_back := facing.y < -0.35 and absf(facing.y) > absf(facing.x)
	var lean := flip * 0.9 if working else 0.0
	var c := CELL_CENTER
	var torso_top := c.y + _g("torso_top", -3.4) - bob
	var torso_bottom := c.y + _g("torso_bottom", 9.4) - bob
	var head_c := Vector2(c.x + lean * 0.7, c.y + _g("head_y", -8.2) - bob)

	# 组装绘制上下文，逐层按 z 序绘制
	var ctx := {
		"c": c, "head_c": head_c, "torso_top": torso_top, "torso_bottom": torso_bottom,
		"bob": bob, "leg_swing": leg_swing, "arm_swing": arm_swing,
		"flip": flip, "is_back": is_back, "lean": lean,
		"moving": moving, "working": working,
	}
	for part in _parts:
		if not bool(part.get("enabled", true)):
			continue
		if _hair_style == "bald" and str(part.get("shape", "")).begins_with("hair_"):
			continue
		var req := str(part.get("requires", ""))
		if not _requirement_met(req):
			continue
		_draw_part(str(part.get("shape", "")), part, ctx)


func _requirement_met(req: String) -> bool:
	if req.is_empty():
		return true
	if req == "has_chip":
		return pawn != null and pawn.has_chip
	if req == "is_prisoner":
		return pawn != null and pawn.is_prisoner
	return true


## 单层分发：shape 名对应一个绘制分支。
func _draw_part(shape: String, part: Dictionary, ctx: Dictionary) -> void:
	var col := _resolve_color(str(part.get("color", "suit")))
	var side := float(part.get("side", 1.0))
	match shape:
		"shadow":
			_draw_shadow(ctx["c"])
		"leg":
			_draw_leg(ctx["c"], side, ctx["leg_swing"], ctx["bob"], ctx["flip"], col)
		"arm":
			_draw_arm(ctx["c"], side, ctx["arm_swing"], ctx["flip"], ctx["working"], ctx["bob"], col)
		"body":
			_draw_body(ctx["c"], ctx["torso_top"], ctx["torso_bottom"], ctx["lean"], col)
		"body_top":
			_draw_body_top(ctx["c"], ctx["torso_top"], ctx["torso_bottom"], ctx["lean"])
		"body_bottom", "body_outer":
			# 预留层：默认关闭；启用后画一条横向分色带，作为下装/外套占位
			_draw_body_band(ctx["c"], ctx["torso_bottom"], col, shape == "body_outer")
		"head":
			_draw_head(ctx["head_c"], ctx["flip"], bool(ctx["is_back"]), ctx["working"])
		"hair_back":
			_draw_hair_back(ctx["head_c"], _hair)
		"hair_front":
			_draw_hair_front(ctx["head_c"], _hair, bool(ctx["is_back"]))
		"accessory", "equipment":
			# 预留层：默认关闭；启用后画一个小标记点缀，提示该层已实例化
			_draw_slot_marker(ctx["head_c"], shape, col)
		"chip":
			_draw_chip(ctx["head_c"])
		_:
			pass


## 色板槽名 → 实际 Color
func _resolve_color(slot: String) -> Color:
	match slot:
		"skin": return _skin
		"hair": return _hair
		"suit": return _suit
		"suit_dark": return _suit.darkened(0.34)
		"shadow": return SHADOW
		"chip": return _color_from_hex(str(_cfg.get("palette", {}).get("chip", ""))) if _cfg.get("palette", {}).has("chip") else CHIP_GLOW
		_: return _suit


# ---------- 站立/行走/工作：分层绘制 ----------

func _draw_shadow(c: Vector2) -> void:
	_ellipse(Vector2(c.x, c.y + _g("shadow_y", 12.5)), 7.6, 2.6, SHADOW)


func _draw_leg(c: Vector2, side: float, swing: float, bob: float, flip: float, col: Color) -> void:
	var hip := Vector2(c.x + side * 2.5, c.y + _g("torso_bottom", 9.4) - 1.5 - bob)
	var stride := swing * side * flip
	var lift := maxf(0.0, swing * side * flip) * 0.42
	var foot := Vector2(c.x + side * 2.7 + stride, c.y + _g("foot_y", 11.7) - lift - bob * 0.5)
	var limb_r := _g("limb_r", 1.85)
	_capsule(hip, foot, limb_r, col)
	_ellipse(Vector2(foot.x, foot.y + 0.4), 2.0, 1.4, Color(0.17, 0.18, 0.23))


func _draw_arm(c: Vector2, side: float, swing: float, flip: float, working: bool, bob: float, col: Color) -> void:
	var limb_r := _g("limb_r", 1.85)
	var shoulder := Vector2(c.x + side * 4.9, c.y + _g("torso_top", -3.4) + 3.2 - bob)
	var hand: Vector2
	if working:
		hand = Vector2(c.x + side * 5.7 + flip * 1.5, c.y + _g("torso_top", -3.4) + 9.4 - bob + swing * side * 1.1)
	else:
		hand = Vector2(c.x + side * 6.7 + flip * 0.2, c.y + _g("torso_top", -3.4) + 10.4 - bob + swing * side * 0.5)
	_capsule(shoulder, hand, limb_r, OUTLINE, 0.40)
	_capsule(shoulder, hand, limb_r, col)
	draw_circle(hand, limb_r, _skin)


func _draw_body(c: Vector2, top_y: float, bottom_y: float, lean: float, col: Color) -> void:
	var half_w := _g("body_half_w", 4.6) * _body_width
	var top := Vector2(c.x + lean * 0.5, top_y + half_w)
	var bottom := Vector2(c.x + lean * 0.15, bottom_y - half_w)
	_capsule(top, bottom, half_w, OUTLINE, 0.55)
	_capsule(top, bottom, half_w, col)
	_ellipse(Vector2(c.x - 1.7 + lean * 0.5, top_y + 5.0), 1.7, 2.8, Color(1, 1, 1, 0.07))


func _draw_body_top(c: Vector2, top_y: float, bottom_y: float, lean: float) -> void:
	var half_w := _g("body_half_w", 4.6) * _body_width
	if pawn != null and pawn.is_prisoner:
		# 囚服双横条（避开腰带）
		for dy in [2.6, 4.6]:
			draw_rect(Rect2(c.x - half_w + 1.4, top_y + dy, half_w * 2.0 - 2.8, 1.4),
				Color(0.97, 0.96, 0.93, 0.88))
	# 腰带
	draw_rect(Rect2(c.x - half_w + 1.0, bottom_y - 2.9, half_w * 2.0 - 2.0, 1.7),
		_suit.darkened(0.44))


func _draw_body_band(c: Vector2, bottom_y: float, col: Color, outer: bool) -> void:
	var half_w := _g("body_half_w", 4.6) * _body_width
	var y := bottom_y - (5.4 if outer else 3.2)
	draw_rect(Rect2(c.x - half_w + 0.8, y, half_w * 2.0 - 1.6, 2.0), col)


func _draw_head(center: Vector2, flip: float, is_back: bool, working: bool) -> void:
	var r := _g("head_r", 5.2)
	draw_arc(center, r + 0.25, PI * 0.5 + 0.95, PI * 0.5 - 0.95 + TAU, 40, OUTLINE, 1.3, true)
	if is_back:
		_capsule(center + Vector2(0, -1.0), center + Vector2(0, r * 0.55), r * 0.74, _hair)
		draw_circle(center, r, _skin)
	else:
		draw_rect(Rect2(center.x - 1.6, center.y + r - 1.4, 3.2, 3.0), _skin.darkened(0.18))
		draw_circle(center, r, _skin)
		for side in [-1.0, 1.0]:
			draw_circle(Vector2(center.x + side * (r - 0.2), center.y + 0.9), 1.3, _skin)
		var eye_dx := clampf(facing.x * 0.9, -0.8, 0.8)
		var eye_y := center.y + 1.9
		for side in [-1.0, 1.0]:
			_ellipse(Vector2(center.x + side * 1.85 + eye_dx, eye_y), 0.8, 1.0, Color(0.10, 0.10, 0.13))
		if working:
			_ellipse(Vector2(center.x + eye_dx, center.y + 3.9), 1.0, 0.7, Color(0.36, 0.17, 0.17))
		else:
			draw_line(Vector2(center.x - 0.9 + eye_dx, center.y + 3.9),
				Vector2(center.x + 0.9 + eye_dx, center.y + 3.9), Color(0.32, 0.18, 0.16, 0.7), 0.7)


func _draw_hair_back(center: Vector2, color: Color) -> void:
	# 后层头发：上半圆盖过后脑，z 低于前发
	var r := _g("head_r", 5.2)
	var pts := PackedVector2Array()
	var steps := 18
	var start := PI - 0.30
	var end := TAU + 0.30
	for i in range(steps + 1):
		var a := start + (end - start) * (float(i) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * (r + 0.1))
	draw_colored_polygon(pts, color)


func _draw_hair_front(center: Vector2, color: Color, is_back: bool) -> void:
	if is_back:
		return
	# 前层头发：窄刘海，压在额头上方，露出眼睛
	var r := _g("head_r", 5.2)
	var pts := PackedVector2Array()
	var steps := 14
	var start := PI + 0.18
	var end := TAU - 0.18
	for i in range(steps + 1):
		var a := start + (end - start) * (float(i) / float(steps))
		pts.append(center + Vector2(cos(a), sin(a)) * (r + 0.1))
	draw_colored_polygon(pts, color)
	if _hair_style == "swept":
		_capsule(center + Vector2(-r * 0.65, -r * 0.55),
			center + Vector2(r * 0.75, -r * 0.9), 1.15, color)


func _draw_slot_marker(center: Vector2, shape: String, col: Color) -> void:
	# 预留层占位：饰品画头顶一点，装备画头侧一点
	if shape == "accessory":
		draw_circle(center + Vector2(0, -_g("head_r", 5.2) - 1.4), 1.2, col)
	else:
		draw_circle(center + Vector2(-_g("head_r", 5.2) - 1.2, -1.0), 1.2, col)


func _draw_chip(center: Vector2) -> void:
	var gem := Vector2(center.x + 3.5, center.y - 2.5)
	draw_circle(gem, 2.2, Color(CHIP_GLOW.r, CHIP_GLOW.g, CHIP_GLOW.b, 0.16))
	draw_circle(gem, 0.95, CHIP_GLOW)


# ---------- 躺姿 / 小憩（沿用独立画法）----------

func _draw_sleep(c: Vector2) -> void:
	var y := c.y + 4.0
	var left := c.x - 7.0
	var right := c.x + 7.5
	var half_h := 3.4
	_ellipse(Vector2(c.x, c.y + 9.5), 13.0, 3.0, SHADOW)
	draw_rect(Rect2(left - 0.9, y - half_h - 0.9, right - left + 1.8, half_h * 2.0 + 1.8), OUTLINE, true)
	draw_circle(Vector2(left, y), half_h + 0.9, OUTLINE)
	draw_circle(Vector2(right, y), half_h + 0.9, OUTLINE)
	draw_rect(Rect2(left, y - half_h, right - left, half_h * 2.0), _suit, true)
	draw_circle(Vector2(left, y), half_h, _suit)
	draw_circle(Vector2(right, y), half_h, _suit)
	var head_c := Vector2(left - 2.6, y - 1.2)
	draw_circle(head_c, _g("head_r", 5.2) + 0.7, OUTLINE)
	draw_circle(head_c, _g("head_r", 5.2), _skin)
	draw_line(head_c + Vector2(-2.4, 0.2), head_c + Vector2(0.6, 0.2), Color(0.12, 0.13, 0.17, 0.85), 0.9)
	var font := ThemeDB.fallback_font
	for i in 3:
		var phase := fmod(_sleep_phase * 0.5 + float(i) / 3.0, 1.0)
		var pos := Vector2(c.x + 9.0 + phase * 12.0, c.y - 7.0 - phase * 19.0)
		var alpha := clampf(1.0 - phase, 0.0, 1.0)
		var size := 11 + int(phase * 5.0)
		var outline := Color(0.05, 0.07, 0.11, alpha * 0.85)
		for ox in [-1.0, 0.0, 1.0]:
			for oy in [-1.0, 0.0, 1.0]:
				draw_string(font, pos + Vector2(ox, oy), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline)
		draw_string(font, pos, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.86, 0.95, 1.0, alpha))


func _draw_nap(c: Vector2) -> void:
	var sway := sin(_nap_phase * 1.1) * 0.9
	var nod := maxf(0.0, sin(_nap_phase * 1.7)) * 1.2
	_ellipse(Vector2(c.x, c.y + 10.2), 9.0, 2.4, SHADOW)
	var knee_y := c.y + 7.4
	_capsule(Vector2(c.x - 5.6, knee_y), Vector2(c.x + 0.6, knee_y), 2.0, OUTLINE, 0.45)
	_capsule(Vector2(c.x - 5.6, knee_y), Vector2(c.x + 0.6, knee_y), 2.0, _suit.darkened(0.34))
	_capsule(Vector2(c.x - 0.4, knee_y + 0.7), Vector2(c.x + 5.4, knee_y + 0.7), 2.0, OUTLINE, 0.45)
	_capsule(Vector2(c.x - 0.4, knee_y + 0.7), Vector2(c.x + 5.4, knee_y + 0.7), 2.0, _suit.darkened(0.26))
	var top := Vector2(c.x + sway * 0.35, c.y - 0.4)
	var bottom := Vector2(c.x + sway * 0.1, c.y + 5.8)
	_capsule(top, bottom, 4.3, OUTLINE, 0.5)
	_capsule(top, bottom, 4.3, _suit)
	var head_c := Vector2(c.x + sway, c.y - 4.4 + nod)
	var r := _g("head_r", 5.2)
	draw_arc(head_c, r + 0.25, PI * 0.5 + 0.95, PI * 0.5 - 0.95 + TAU, 40, OUTLINE, 1.3, true)
	draw_rect(Rect2(head_c.x - 1.6, head_c.y + r - 1.4, 3.2, 2.6), _skin.darkened(0.18))
	draw_circle(head_c, r, _skin)
	_draw_hair_back(head_c, _hair)
	var eye_y := head_c.y + 1.8
	for side in [-1.0, 1.0]:
		draw_arc(Vector2(head_c.x + side * 1.9, eye_y - 0.5), 1.1, PI * 0.12, PI * 0.88, 8, Color(0.12, 0.13, 0.17, 0.9), 0.85, true)
	_ellipse(Vector2(head_c.x, head_c.y + 3.8), 0.8, 0.5, Color(0.34, 0.17, 0.17, 0.8))
	if pawn != null and pawn.has_chip:
		_draw_chip(head_c)
	var phase := fmod(_nap_phase * 0.38, 1.0)
	var z_pos := Vector2(c.x + 6.5 + phase * 6.0, c.y - 6.0 - phase * 13.0)
	var alpha := 0.35 + clampf(1.0 - phase, 0.0, 1.0) * 0.6
	var font := ThemeDB.fallback_font
	var z_size := 10 + int(phase * 3.0)
	for ox in [-1.0, 1.0]:
		for oy in [-1.0, 1.0]:
			draw_string(font, z_pos + Vector2(ox, oy), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, z_size, Color(0.05, 0.07, 0.11, alpha * 0.8))
	draw_string(font, z_pos, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, z_size, Color(0.86, 0.95, 1.0, alpha))


# ---- 基础几何 ----
func _capsule(from: Vector2, to: Vector2, radius: float, color: Color, grow: float = 0.0) -> void:
	var rr := radius + grow
	draw_line(from, to, color, rr * 2.0)
	draw_circle(from, rr, color)
	draw_circle(to, rr, color)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	if rx <= 0.0 or ry <= 0.0:
		return
	var pts := PackedVector2Array()
	var steps := 16
	for i in range(steps):
		var a := TAU * float(i) / float(steps)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
