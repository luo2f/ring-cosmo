## Ring Cosmo · 舱室判定（M2）
## 在墙/门网格上 4 邻域 flood fill：遇墙/关门停，遇开门连通。
## 建造/拆门后整体重算；Demo 规模小，先求正确不求增量优化（技术方案 §4.2）。
extends RefCounted
class_name RoomDetector

var grid: FrameGrid = null
var rooms: Array[Dictionary] = []
var cell_to_room: Dictionary = {}   # Vector2i -> room index


func _init(target: FrameGrid = null) -> void:
	grid = target


func set_grid(target: FrameGrid) -> void:
	grid = target


func recompute() -> void:
	rooms.clear()
	cell_to_room.clear()
	if grid == null:
		return
	var visited: Dictionary = {}
	for at in grid.cells.keys():
		if visited.has(at) or not grid.is_room_cell(at):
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
				if visited.has(next) or not grid.cells.has(next):
					continue
				if not grid.is_room_cell(next):
					continue
				# 门格阻断扩散：否则开门后整条走廊把全部舱室连成一间
				if not str(grid.cells[next].get("door", "")).is_empty():
					continue
				visited[next] = true
				queue.append(next)
		var room_index := rooms.size()
		for cell in group:
			cell_to_room[cell] = room_index
		rooms.append({
			"cells": group,
			"functions": _infer_functions(group),
			"primary": _primary_function(group)
		})


func get_room_at(at: Vector2i) -> Dictionary:
	if not cell_to_room.has(at):
		return {}
	return rooms[int(cell_to_room[at])]


func room_count() -> int:
	return rooms.size()


func _infer_functions(group: Array[Vector2i]) -> Array[String]:
	var result: Array[String] = []
	if grid == null or grid.db == null:
		return result
	for at in group:
		var structure_name := str(grid.cells[at]["structure"])
		if structure_name.is_empty():
			continue
		var struct_def := grid.db.get_def(structure_name)
		if struct_def == null:
			continue
		var hint := str(struct_def.get_field("functionHint", ""))
		if hint.is_empty():
			continue
		if not result.has(hint):
			result.append(hint)
	return result


func _primary_function(group: Array[Vector2i]) -> String:
	var best := ""
	var best_priority := -INF
	if grid == null or grid.db == null:
		return best
	for at in group:
		var structure_name := str(grid.cells[at]["structure"])
		if structure_name.is_empty():
			continue
		var struct_def := grid.db.get_def(structure_name)
		if struct_def == null:
			continue
		var hint := str(struct_def.get_field("functionHint", ""))
		if hint.is_empty():
			continue
		var func_def := grid.db.get_def(hint)
		var priority := 0.0 if func_def == null else float(func_def.get_field("priority", 0.0))
		if priority > best_priority:
			best_priority = priority
			best = hint
	return best
