## Ring Cosmo · 纯数据导航图（M1）
## 参考 colony-sim-tutorial scripts/Service/Pathfinding.gd 的 AStar2D 邻居连接/断开写法，
## 改造为 RefCounted：不挂场景树、不画调试线，只给 PawnAI 提供格子路径。
## 红线：game/ 不碰 Node；AStar2D 是 RefCounted 引擎类，不是 Node。
extends RefCounted
class_name NavGrid

const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
]

var grid_size: Vector2i = Vector2i.ZERO
var points: Dictionary = {}        # Vector2i -> AStar2D point id
var cell_by_id: Dictionary = {}    # point id -> Vector2i
var astar: AStar2D = null
var next_id: int = 0


func build(size: Vector2i, cells: Dictionary) -> void:
	grid_size = size
	points.clear()
	cell_by_id.clear()
	astar = AStar2D.new()
	next_id = 0
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			if str(cells.get(cell, "wall")) == "wall":
				continue
			_add_point(cell)
	for cell in points.keys():
		_connect_cell(cell)


## 建造/拆除后增量更新（M2 用）：与 colony-sim 的 connectPoint/disconnectPoint 对应。
func set_walkable(cell: Vector2i, walkable: bool, cells: Dictionary) -> void:
	if astar == null:
		return
	if walkable:
		cells[cell] = "floor"
		if not points.has(cell):
			_add_point(cell)
		_connect_cell(cell)
	else:
		cells[cell] = "wall"
		_disconnect_cell(cell)
		if points.has(cell):
			var point_id := int(points[cell])
			astar.remove_point(point_id)
			points.erase(cell)
			cell_by_id.erase(point_id)


func get_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if astar == null or not points.has(from) or not points.has(to):
		return result
	var path_ids = astar.get_id_path(int(points[from]), int(points[to]))
	for point_id in path_ids:
		result.append(cell_by_id[int(point_id)])
	if not result.is_empty():
		result.remove_at(0)  # 起点不需要移动
	return result


func _add_point(cell: Vector2i) -> void:
	points[cell] = next_id
	cell_by_id[next_id] = cell
	astar.add_point(next_id, Vector2(cell))
	next_id += 1


func _connect_cell(cell: Vector2i) -> void:
	var point_id := int(points[cell])
	for direction in DIRECTIONS:
		var neighbor := cell + direction
		if points.has(neighbor):
			astar.connect_points(point_id, int(points[neighbor]))


func _disconnect_cell(cell: Vector2i) -> void:
	if not points.has(cell):
		return
	var point_id := int(points[cell])
	for direction in DIRECTIONS:
		var neighbor := cell + direction
		if points.has(neighbor):
			astar.disconnect_points(point_id, int(points[neighbor]))
