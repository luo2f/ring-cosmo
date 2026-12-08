## RingCosmo · Pawn 视图（Ratkin 贴图 + Nals 式分层面部，配置驱动）
## 读 assets/config/pawn/<style>.json：身体 Naked_Thin 三向；头底图 Ratkinhead/Pointy × 男女 × 三向；
## 五官（情绪/眼/眼睑/眉/嘴）与头底图同坐标同 rect 叠加，形状由 mood/状态/眨眼动画决定。
## 无四肢：双手为两个肤色圆。west 用 east 贴图 + 全局镜像（所有层一起镜像，避免层间分离）。
## 只把 Pawn 数据映射到 Node；玩法逻辑仍全在 game/ 纯数据层。
extends Node2D
class_name PawnViewLayers

const TILE_SIZE: float = FrameGrid.CELL_SIZE
const CELL_CENTER := Vector2(FrameGrid.CELL_SIZE, FrameGrid.CELL_SIZE) * 0.5

const DEFAULT_STYLE := "default"
const CONFIG_DIR := "res://assets/config/pawn/"
const BODY_TEX_DIR := "res://art/placeholders/pawn_ratkin/body/"
const TEX_DIRS: Array[String] = ["south", "east", "north"]

const OUTLINE := Color(0.07, 0.08, 0.11, 0.92)
const SKIN_TONES: Array[Color] = [
	Color(0.98, 0.81, 0.67), Color(0.92, 0.73, 0.57),
	Color(0.79, 0.58, 0.43), Color(0.60, 0.42, 0.31),
]
const SUIT_CHIPPED := Color(0.270588, 0.474510, 0.631373)
const SUIT_FREE := Color(0.972549, 0.501961, 0.258824)
const SUIT_PRISONER := Color(0.929412, 0.529412, 0.160784)
const CHIP_GLOW := Color(0.40, 0.88, 1.00)
const SHADOW := Color(0.04, 0.05, 0.08, 0.32)
const DATA_FPS := 30.0

const DATA_STEP := 1.0 / 30.0
var tick_interval: float = DATA_STEP
const STRIDE_RAD_PER_METER := 4.4
const MOVE_EPSILON := 0.05

var pawn: Pawn = null
var status_label: Label = null
var current_state: String = "idle"
var facing: Vector2 = Vector2.DOWN
var lock_facing: bool = false
## 玩家「命令」待命：头顶画一个琥珀色菱形，区别于闲置
var show_hold: bool = false

@export var style: String = DEFAULT_STYLE
var _cfg: Dictionary = {}
var _parts: Array = []
var _geo: Dictionary = {}
var _face_cfg: Dictionary = {}
var _anim_cfg: Dictionary = {}
var _tex_db: Dictionary = {}
var _head_variants: Array = []
var _blink_frames: Array = []

var _prev_pos := Vector2.ZERO
var _cur_pos := Vector2.ZERO
var _interp: float = 1.0
var _walk_phase: float = 0.0
var _idle_phase: float = 0.0
var _work_phase: float = 0.0
var _sleep_phase: float = 0.0
var _nap_phase: float = 0.0
var _skin: Color = SKIN_TONES[0]
var _hand_color: Color = SKIN_TONES[0]
var _suit: Color = SUIT_CHIPPED
var _head_variant: String = "Ratkinhead"
var _gender_dir: String = "Male"
var _blink_frame: int = -1
var _blink_frame_time: float = 0.0
var _blink_timer: float = 0.0
var _blink_interval: float = 4.0


func _ready() -> void:
	set_process(true)
	if _cfg.is_empty():
		load_style(style)


## 读指定风格配置；不存在则回退 DEFAULT_STYLE。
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
	_face_cfg = _cfg.get("face", {}) as Dictionary
	_anim_cfg = _cfg.get("animation", {}) as Dictionary
	_head_variants = _face_cfg.get("head_variants", ["Ratkinhead"]) as Array
	var blink := _anim_cfg.get("blink", {}) as Dictionary
	_blink_frames = blink.get("frames", []) as Array
	_blink_interval = clampf(_g_anim_blink("interval_max", 8.0), 0.5, 60.0)
	_parts.sort_custom(func(a, b): return int(a.get("z", 0)) < int(b.get("z", 0)))
	_load_textures()
	return true


func _g_anim_blink(key: String, fallback: float) -> float:
	var blink := _anim_cfg.get("blink", {}) as Dictionary
	return float(blink.get(key, fallback))


## 预载所有会用到的贴图：身体三向 + 头两变体×男女×三向 + 各五官层形状×男女×(south/east/north)。
func _load_textures() -> void:
	_tex_db.clear()
	for dir_name in TEX_DIRS:
		var path := BODY_TEX_DIR + "Naked_Thin_" + dir_name + ".png"
		_tex_db["body|" + dir_name] = load(path) if ResourceLoader.exists(path) else null
	var root := str(_face_cfg.get("root", ""))
	for variant in _head_variants:
		for gender in ["Male", "Female"]:
			for dir_name in TEX_DIRS:
				var key := "head|%s|%s|%s" % [variant, gender, dir_name]
				var path := root + "Heads_Blank/%s/%s/normal_%s.png" % [variant, gender, dir_name]
				_tex_db[key] = load(path) if ResourceLoader.exists(path) else null
	for layer in _face_cfg.get("layers", []) as Array:
		var tpl := str(layer.get("tpl", ""))
		var shapes := layer.get("shapes", []) as Array
		var set_name := str(layer.get("set", "Normal"))
		for shape in shapes:
			for gender in ["Male", "Female"]:
				for dir_name in TEX_DIRS:
					var p := tpl.replace("{set}", set_name).replace("{gender}", gender)
					p = p.replace("{shape}", str(shape)).replace("{dir}", dir_name)
					var key := "face|%s|%s|%s|%s" % [str(layer.get("id", "")), str(shape), gender, dir_name]
					_tex_db[key] = load(root + p) if ResourceLoader.exists(root + p) else null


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


## 由 def 名散列头型；性别读 pawn.gender；肤色/手色由 def 散列（配置色板优先）。
func _pick_colors() -> void:
	if pawn == null:
		return
	var seed_value := absi(hash(pawn.def_name))
	if not _head_variants.is_empty():
		_head_variant = str(_head_variants[seed_value % _head_variants.size()])
	_gender_dir = "Female" if pawn.gender.to_lower() == "female" else "Male"
	var skin_arr := _cfg.get("palette", {}).get("skin", []) as Array
	if not skin_arr.is_empty():
		_skin = _color_from_hex(str(skin_arr[seed_value % skin_arr.size()]))
		_hand_color = _skin
	else:
		_skin = SKIN_TONES[seed_value % SKIN_TONES.size()]
		_hand_color = _skin
	_suit = SUIT_CHIPPED
	if pawn.is_prisoner:
		_suit = SUIT_PRISONER
	elif not pawn.has_chip:
		_suit = SUIT_FREE


func _color_from_hex(hex: String) -> Color:
	return Color.html(hex) if not hex.is_empty() else Color.WHITE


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
		position = target
		var dir := _cur_pos - _prev_pos
		if not lock_facing and dir.length() > 0.0001:
			facing = (facing.lerp(dir.normalized(), clampf(delta * 12.0, 0.0, 1.0))).normalized()
		_walk_phase += before_dist(to_target, dist) / TILE_SIZE * STRIDE_RAD_PER_METER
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
	_update_blink(delta)
	queue_redraw()


func before_dist(_to_target: Vector2, dist: float) -> float:
	return dist


## 眨眼：按配置帧序列推进；随机间隔在 idle 触发。
func _update_blink(delta: float) -> void:
	if _blink_frames.is_empty():
		return
	if _blink_frame >= 0:
		_blink_frame_time += delta
		var frame := _blink_frames[_blink_frame] as Dictionary
		var dur := maxf(0.016, float(frame.get("duration", 3)) / DATA_FPS)
		if _blink_frame_time >= dur:
			_blink_frame += 1
			_blink_frame_time = 0.0
			if _blink_frame >= _blink_frames.size():
				_blink_frame = -1
				_blink_timer = 0.0
				var lo := _g_anim_blink("interval_min", 2.5)
				var hi := _g_anim_blink("interval_max", 8.0)
				_blink_interval = randf_range(lo, hi)
	else:
		_blink_timer += delta
		var idle_only := bool((_anim_cfg.get("blink", {}) as Dictionary).get("idle_only", true))
		if _blink_timer >= _blink_interval and (not idle_only or current_state == "idle"):
			_blink_frame = 0
			_blink_frame_time = 0.0


func _draw() -> void:
	if pawn == null or _parts.is_empty():
		return
	var scale := _g("draw_scale", 1.15)
	var pivot := Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5 + _g("pivot_offset_y", 12.6))
	var base_matrix := Transform2D(0.0, Vector2(scale, scale))
	base_matrix.origin = pivot * (1.0 - scale)

	var face_x := facing.x
	var face_y := facing.y
	var is_back := face_y < -0.35 and absf(face_y) > absf(face_x)
	var mirror := face_x < -0.15 and not is_back
	if mirror:
		var mm := Transform2D(0.0, Vector2(-1.0, 1.0))
		mm.origin = Vector2(CELL_CENTER.x * 2.0, 0.0)
		base_matrix = base_matrix * mm
	draw_set_transform_matrix(base_matrix)

	if current_state == "sleep":
		_draw_sleep(CELL_CENTER)
		return
	if current_state == "nap":
		_draw_nap(CELL_CENTER)
		return

	var dir_name := "south"
	if is_back:
		dir_name = "north"
	elif absf(face_x) > absf(face_y):
		dir_name = "east"

	var bob := 0.0
	var arm_swing := 0.0
	var moving := current_state == "move"
	var working := current_state == "work"
	if moving:
		bob = absf(sin(_walk_phase)) * 1.05
		arm_swing = sin(_walk_phase) * 1.6
	elif working:
		bob = absf(sin(_work_phase)) * 0.45
		arm_swing = sin(_work_phase) * 2.4
	else:
		bob = sin(_idle_phase) * 0.3

	var flip := 1.0 if face_x >= 0.0 else -1.0
	var lean := flip * 0.9 if working else 0.0
	var c := CELL_CENTER
	var head_c := Vector2(c.x + lean * 0.3, c.y + _g("head_tex_y", 12.0) - 16.0 - bob)
	var body_c := Vector2(c.x, c.y + _g("body_tex_y", 24.0) - 16.0 - bob)
	var face_state := _calc_face_state()

	var ctx := {
		"c": c, "head_c": head_c, "body_c": body_c, "bob": bob,
		"lean": lean, "flip": flip, "arm_swing": arm_swing,
		"moving": moving, "working": working, "dir": dir_name,
		"face": face_state,
	}
	for part in _parts:
		if not bool(part.get("enabled", true)):
			continue
		var req := str(part.get("requires", ""))
		if not _requirement_met(req):
			continue
		_draw_part(str(part.get("shape", "")), part, ctx)
	if show_hold:
		# 前面套了缩放与镜像矩阵，标记要按屏幕尺度画，先还原
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_hold_mark()


## 待命标记：头顶一个琥珀色菱形，和选中环（青）分开，一眼看出在等指派
func _draw_hold_mark() -> void:
	var c := Vector2(CELL_CENTER.x, CELL_CENTER.y - 24.0)
	var pts := PackedVector2Array([
		c + Vector2(0.0, -4.5), c + Vector2(4.5, 0.0),
		c + Vector2(0.0, 4.5), c + Vector2(-4.5, 0.0)])
	draw_colored_polygon(pts, Color(0.98, 0.82, 0.36, 0.95))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.10, 0.09, 0.06, 0.90), 1.0)


func _requirement_met(req: String) -> bool:
	if req.is_empty():
		return true
	if req == "has_chip":
		return pawn != null and pawn.has_chip
	return true


## 按 mood / 状态 / 眨眼帧解析五官形状。
func _calc_face_state() -> Dictionary:
	var st := {
		"emotion": "", "eyes": "normal", "lids": "normal_cover",
		"brows": "normal", "mouth": "normal", "brow_dy": 0.0, "disable_eyes": false,
	}
	var mood_cfg := _anim_cfg.get("mood", {}) as Dictionary
	var mood := pawn.mood if pawn != null else 0.5
	for key in ["cheerful", "gloomy", "hopeless"]:
		var m := mood_cfg.get(key, {}) as Dictionary
		if mood >= float(m.get("min", 9.0)) and mood <= float(m.get("max", -1.0)):
			if m.has("emotion"): st["emotion"] = str(m["emotion"])
			if m.has("mouth"): st["mouth"] = str(m["mouth"])
			if m.has("brow"): st["brows"] = str(m["brow"])
			if m.has("lid"): st["lids"] = str(m["lid"])
	if current_state == "work":
		var w := _anim_cfg.get("work", {}) as Dictionary
		if w.has("mouth"): st["mouth"] = str(w["mouth"])
		if w.has("brow"): st["brows"] = str(w["brow"])
	if _blink_frame >= 0 and not _blink_frames.is_empty():
		var f := _blink_frames[_blink_frame] as Dictionary
		if f.has("lid"): st["lids"] = str(f["lid"])
		st["brow_dy"] = float(f.get("brow_dy", 0.0))
		st["disable_eyes"] = bool(f.get("disable_eyes", false))
	return st


func _draw_part(shape: String, part: Dictionary, ctx: Dictionary) -> void:
	match shape:
		"shadow":
			_draw_shadow(ctx["c"])
		"body":
			_draw_tex("body|" + str(ctx["dir"]), ctx["body_c"], _g("body_tex_size", 39.0))
		"hands":
			_draw_hands(ctx["c"], ctx["arm_swing"], ctx["flip"], ctx["moving"], ctx["working"])
		"head":
			_draw_tex("head|%s|%s|%s" % [_head_variant, _gender_dir, ctx["dir"]],
				ctx["head_c"], _g("head_tex_size", 56.0))
		"face_emotion", "face_eyes", "face_lids", "face_brows", "face_mouth":
			_draw_face_layer(shape, part, ctx)
		"chip":
			_draw_chip(ctx["head_c"])
		_:
			pass


func _draw_tex(key: String, center: Vector2, size: float) -> void:
	var tex := _tex_db.get(key, null) as Texture2D
	if tex == null:
		return
	var rect := Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
	draw_texture_rect(tex, rect, false, Color.WHITE)


## 五官层：与头图同 rect；north 只叠情绪层；disable_eyes 时隐藏眼；眉可按 blink 帧下移。
func _draw_face_layer(shape: String, part: Dictionary, ctx: Dictionary) -> void:
	var layer_id := str(part.get("id", "")).trim_prefix("face_")
	var dir_name := str(ctx["dir"])
	var layer := _layer_cfg(layer_id)
	if layer.is_empty():
		return
	if dir_name == "north" and not bool(layer.get("north", false)):
		return
	var st: Dictionary = ctx["face"]
	if layer_id == "eyes" and bool(st.get("disable_eyes", false)):
		return
	var shape_name := str(st.get(layer_id, "normal"))
	if layer_id == "emotion" and shape_name.is_empty():
		return
	var key := "face|%s|%s|%s|%s" % [layer_id, shape_name, _gender_dir, dir_name]
	var tex := _tex_db.get(key, null) as Texture2D
	if tex == null:
		return
	var center: Vector2 = ctx["head_c"]
	if layer_id == "brows":
		center.y += float(st.get("brow_dy", 0.0))
	var size := _g("head_tex_size", 56.0)
	var rect := Rect2(center - Vector2(size, size) * 0.5, Vector2(size, size))
	draw_texture_rect(tex, rect, false, Color.WHITE)


func _layer_cfg(id: String) -> Dictionary:
	for layer in _face_cfg.get("layers", []) as Array:
		if str(layer.get("id", "")) == id:
			return layer as Dictionary
	return {}


func _draw_hands(c: Vector2, swing: float, flip: float, moving: bool, working: bool) -> void:
	var spread := _g("hand_spread", 4.6)
	var hy := c.y + _g("hand_y", 6.6)
	var r := _g("hand_r", 1.9)
	var dy := swing * _g("hand_swing", 1.8) if moving else (0.0 if not working else absf(swing) * 0.8)
	for side in [-1.0, 1.0]:
		var pos := Vector2(c.x + side * spread + flip * 0.3, hy + dy * side)
		draw_circle(pos, r + 0.5, OUTLINE)
		draw_circle(pos, r, _hand_color)


func _draw_shadow(c: Vector2) -> void:
	draw_circle(Vector2(c.x, c.y + _g("shadow_y", 12.5)), 0.1, SHADOW)
	_ellipse(Vector2(c.x, c.y + _g("shadow_y", 12.5)), 7.6, 2.6, SHADOW)


func _draw_chip(center: Vector2) -> void:
	var gem := Vector2(center.x + 3.5, center.y - 2.5)
	draw_circle(gem, 2.2, Color(CHIP_GLOW.r, CHIP_GLOW.g, CHIP_GLOW.b, 0.16))
	draw_circle(gem, 0.95, CHIP_GLOW)


# ---------- 躺姿 / 小憩：独立程序化画法（非贴图回退，属特殊姿态）----------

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
	draw_circle(head_c, 5.9, OUTLINE)
	draw_circle(head_c, 5.2, _skin)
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
	draw_arc(head_c, 5.45, PI * 0.5 + 0.95, PI * 0.5 - 0.95 + TAU, 40, OUTLINE, 1.3, true)
	draw_circle(head_c, 5.2, _skin)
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
