## RingCosmo · RimWorld 式分层小人视图预览（开发用，不是游戏玩法）
## 六种状态并排：芯片/自由/囚犯 × 待机/行走/工作，含朝向差异。
## 用法：godot --path . res://scenes/pawn_preview.tscn [-- --shot out.png]
extends Node2D
class_name PawnPreview

const PREVIEW_SCALE := 3.7
const GRID_ORIGIN := Vector2(90.0, 150.0)
const GRID_SIZE := Vector2i(10, 6)

## offset 用于把视觉位置挪出格子，让视图保持"行走中"姿态
const ENTRIES: Array = [
	{"kind": "CrewChipped", "cell": Vector2i(1, 1), "state": "idle", "face": Vector2(0, 1), "offset": Vector2.ZERO, "caption": "芯片乘员 · 待机"},
	{"kind": "CrewFree", "cell": Vector2i(4, 1), "state": "move", "face": Vector2(1, 0), "offset": Vector2(7, 0), "caption": "自由乘员 · 行走 → 右"},
	{"kind": "Prisoner", "cell": Vector2i(7, 1), "state": "work", "face": Vector2(-1, 0), "offset": Vector2.ZERO, "caption": "囚犯 · 工作 → 左"},
	{"kind": "CrewChipped", "cell": Vector2i(1, 4), "state": "move", "face": Vector2(0, -1), "offset": Vector2(0, -7), "caption": "芯片乘员 · 行走 → 上（背面）"},
	{"kind": "CrewFree", "cell": Vector2i(4, 4), "state": "move", "face": Vector2(-1, 0), "offset": Vector2(-7, 0), "caption": "自由乘员 · 行走 → 左"},
	{"kind": "Prisoner", "cell": Vector2i(7, 4), "state": "idle", "face": Vector2(0, 1), "offset": Vector2.ZERO, "caption": "囚犯 · 待机"},
]

var db: DefDatabase = null
var world: Node2D = null


func _ready() -> void:
	# 预览按物理像素 1:1 布置，绕开系统缩放对 stretch 的二次放大
	get_window().content_scale_factor = 1.0
	db = DefDatabase.new()
	if not db.load_all():
		push_error("[Preview] Def 加载失败")
		return
	world = Node2D.new()
	world.name = "World"
	world.position = GRID_ORIGIN
	world.scale = Vector2(PREVIEW_SCALE, PREVIEW_SCALE)
	add_child(world)
	for entry in ENTRIES:
		_spawn(entry)
	print("[Preview] 已生成 %d 个 RimWorld 式分层小人（缩放 %.1fx）" % [ENTRIES.size(), PREVIEW_SCALE])


func _spawn(entry: Dictionary) -> void:
	var pawn := Pawn.create(str(entry["kind"]), db)
	if pawn == null:
		return
	pawn.cell = entry["cell"]
	pawn.pos = Vector2(entry["cell"]) + Vector2(entry["offset"]) / FrameGrid.CELL_SIZE
	pawn.behavior_state = str(entry["state"])
	var scene := load("res://scenes/pawn.tscn") as PackedScene
	var view := scene.instantiate() as PawnViewLayers
	world.add_child(view)
	view.bind(pawn)
	view.lock_facing = true
	view.facing = entry["face"]
	view.position = pawn.pos * FrameGrid.CELL_SIZE
	if view.status_label != null:
		view.status_label.visible = false


func _to_screen(cell: Vector2i) -> Vector2:
	return GRID_ORIGIN + Vector2(cell) * FrameGrid.CELL_SIZE * PREVIEW_SCALE


func _draw() -> void:
	draw_rect(Rect2(-4000, -4000, 8000, 8000), Color(0.055, 0.068, 0.092))
	var cell_px := FrameGrid.CELL_SIZE * PREVIEW_SCALE
	for y in range(GRID_SIZE.y):
		for x in range(GRID_SIZE.x):
			var origin := _to_screen(Vector2i(x, y))
			var base := Color(0.135, 0.155, 0.196) if (x + y) % 2 == 0 else Color(0.118, 0.138, 0.175)
			draw_rect(Rect2(origin, Vector2(cell_px, cell_px)), base)
			draw_rect(Rect2(origin, Vector2(cell_px, cell_px)), Color(0.21, 0.25, 0.31), false, 1.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(GRID_ORIGIN.x, 74.0), "RingCosmo · RimWorld 式分层小人（PawnViewLayers）",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.88, 0.93, 1.0))
	draw_string(font, Vector2(GRID_ORIGIN.x, 100.0),
		"每格 32px × %.1f 倍；角色高约 25px，船体格距 32px；芯片=蓝 / 自由=橙 / 囚犯=亮橙条纹" % PREVIEW_SCALE,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.64, 0.76))
	for entry in ENTRIES:
		var anchor := _to_screen(entry["cell"])
		var text := str(entry["caption"])
		draw_string(font, Vector2(anchor.x - 4.0, anchor.y + cell_px + 20.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.72, 0.80, 0.90))
