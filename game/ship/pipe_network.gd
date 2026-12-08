## Ring Cosmo · 管线连通图（M3）
## 每种介质一张 4 邻域连通图；铺设/拆除后整体重算（Demo 规模小，先求正确）。
## 正式期可把 recompute 换成并查集增量更新。
extends RefCounted
class_name PipeNetwork

var grid: PipeGrid = null
var components: Dictionary = {}   # medium -> Array[Array[Vector2i]]
var comp_of: Dictionary = {}      # "medium:x,y" -> component index


func _init(target: PipeGrid = null) -> void:
	grid = target


func set_grid(target: PipeGrid) -> void:
	grid = target


func recompute() -> void:
	components.clear()
	comp_of.clear()
	if grid == null:
		return
	for medium in PipeGrid.MEDIUMS:
		var medium_name := medium
		var can_enter := func(at: Vector2i) -> bool:
			return not grid.get_pipe(at, medium_name).is_empty()
		var groups := GridFlood.components(grid.pipe_cells(medium), can_enter)
		var comp_id := 0
		for group in groups:
			for cell in group:
				comp_of[_key(medium, cell)] = comp_id
			comp_id += 1
		components[medium] = groups


func component_of(medium: String, at: Vector2i) -> int:
	return int(comp_of.get(_key(medium, at), -1))


func are_connected(medium: String, a: Vector2i, b: Vector2i) -> bool:
	var ca := component_of(medium, a)
	var cb := component_of(medium, b)
	return ca >= 0 and ca == cb


func cells_in(medium: String, comp_id: int) -> Array[Vector2i]:
	var groups: Array = components.get(medium, [])
	if comp_id < 0 or comp_id >= groups.size():
		return []
	return groups[comp_id]


func _key(medium: String, at: Vector2i) -> String:
	return "%s:%d,%d" % [medium, at.x, at.y]
