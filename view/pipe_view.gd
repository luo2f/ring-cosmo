## Ring Cosmo · 管线层占位视图（M3 → 贴图占位）
## 管线用 PIL 生成的纯色细线 tile，按邻接掩码选图；平时隐藏。
extends Node2D
class_name PipeView

var pipe_grid: PipeGrid = null
var visible_layer: bool = false
var textures: Dictionary = {}   # medium -> {mask -> Texture2D}

const DEF_NAMES: Dictionary = {
	"power": "PowerCable", "oxygen": "OxygenPipe", "water": "WaterPipe",
	"ammo": "AmmoLine", "materials": "MaterialConveyor"
}

var _colors: Dictionary = {
	"power": Color(0.96, 0.77, 0.18),
	"oxygen": Color(0.20, 0.80, 0.70),
	"water": Color(0.24, 0.57, 0.88),
	"ammo": Color(0.92, 0.35, 0.28),
	"materials": Color(0.60, 0.50, 0.70)
}


func _ready() -> void:
	visible = false


func bind(target: PipeGrid) -> void:
	pipe_grid = target
	_load_textures()
	queue_redraw()


func _load_textures() -> void:
	for medium in DEF_NAMES.keys():
		var set_map: Dictionary = {}
		for mask in range(16):
			var path := "res://art/placeholders/pipe/%s/mask_%d.png" % [DEF_NAMES[medium], mask]
			set_map[mask] = load(path) as Texture2D
		textures[medium] = set_map


func set_layer_visible(value: bool) -> void:
	visible_layer = value
	visible = value
	queue_redraw()


func _draw() -> void:
	if pipe_grid == null or not visible_layer:
		return
	var cell_size := FrameGrid.CELL_SIZE
	for at in pipe_grid.cells.keys():
		var origin := Vector2(at) * cell_size
		var mediums: Array = pipe_grid.mediums_at(at)
		if mediums.is_empty():
			continue
		# 底衬：暗色半透明带，线路不再"浮"在地板上
		draw_rect(Rect2(origin, Vector2(cell_size, cell_size)), Color(0.02, 0.03, 0.05, 0.55))
		for medium in mediums:
			if pipe_grid.get_pipe(at, medium).is_empty():
				continue
			var set_map: Dictionary = textures.get(medium, {})
			var tex: Texture2D = set_map.get(_pipe_mask(at, medium))
			if tex != null:
				draw_texture_rect(tex, Rect2(origin, Vector2(cell_size, cell_size)), false)
			else:
				draw_circle(origin + Vector2(cell_size, cell_size) * 0.5, 4.0,
					_colors.get(medium, Color.WHITE))


## 同介质相邻管段视为连接；N=1 E=2 S=4 W=8。
func _pipe_mask(at: Vector2i, medium: String) -> int:
	var mask := 0
	var neighbors := {
		Vector2i(0, -1): 1, Vector2i(1, 0): 2,
		Vector2i(0, 1): 4, Vector2i(-1, 0): 8
	}
	for offset in neighbors.keys():
		if not pipe_grid.get_pipe(at + offset, medium).is_empty():
			mask |= int(neighbors[offset])
	return mask
