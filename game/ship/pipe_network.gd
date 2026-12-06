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
		var groups: Array = []
		var visited: Dictionary = {}
		for at in grid.pipe_cells(medium):
			if visited.has(at):
				continue
			var group: Array[Vector2i] = []
			var queue: Array[Vector2i] = [at]
			visited[at] = true
			var head := 0
			while head < queue.size():
				var current: Vector2i = queue[head]
				head += 1
				group.append(current)
				for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var next: Vector2i = current + offset
					if visited.has(next) or grid.get_pipe(next, medium).is_empty():
						continue
					visited[next] = true
					queue.append(next)
			var comp_id := groups.size()
			groups.append(group)
			for cell in group:
				comp_of[_key(medium, cell)] = comp_id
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
