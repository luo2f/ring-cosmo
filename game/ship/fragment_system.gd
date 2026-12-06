## Ring Cosmo · 基架分裂检测（M3.5）
## 用 FrameGrid.frame_components() 检测连通块；Demo 只做一次受控单块分裂。
extends RefCounted
class_name FragmentSystem

var frame_grid: FrameGrid = null
var db: DefDatabase = null
var known_components: int = 0
var fragments: Array[Dictionary] = []
var baseline_frames: Dictionary = {}   # Vector2i -> defName，分裂前基线，用于打捞后恢复桥接格


func configure(grid: FrameGrid, database: DefDatabase) -> void:
	frame_grid = grid
	db = database
	known_components = 0
	fragments.clear()
	baseline_frames.clear()


## 首调用建立基线；之后连通块增加时，把最小的块作为残骸分离出去。
func scan_for_split() -> Dictionary:
	if frame_grid == null:
		return {"split": false}
	var components := frame_grid.frame_components()
	if known_components == 0:
		known_components = components.size()
		for at in frame_grid.cells.keys():
			var frame_name := str(frame_grid.cells[at]["frame"])
			if not frame_name.is_empty():
				baseline_frames[at] = frame_name
		return {"split": false, "components": known_components}
	if components.size() <= known_components or not fragments.is_empty():
		known_components = components.size()
		return {"split": false, "components": components.size()}

	var smallest: Array[Vector2i] = []
	for group in components:
		if smallest.is_empty() or group.size() < smallest.size():
			smallest = group
	var frame_defs: Dictionary = {}
	for at in smallest:
		frame_defs[at] = str(frame_grid.cells[at]["frame"])
	var salvage_def := db.get_def("DriftingDebris") if db != null else null
	var fragment := {
		"cells": smallest,
		"frame_defs": frame_defs,
		"position": _center_of(smallest),
		"drift": Vector2.RIGHT * (0.8 if salvage_def == null else float(salvage_def.get_field("driftSpeed", 0.8))),
		"timer": 0.0,
		"window": 120.0 if salvage_def == null else float(salvage_def.get_field("salvageWindow", 120.0)),
		"boundary_destroy": true if salvage_def == null else bool(salvage_def.get_field("boundaryDestroy", true)),
		"state": "drifting"
	}
	fragments.append(fragment)
	known_components = components.size()
	return {"split": true, "fragment": fragment, "components": components.size()}


func _center_of(group: Array[Vector2i]) -> Vector2:
	if group.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for at in group:
		sum += Vector2(at)
	return sum / float(group.size()) * FrameGrid.CELL_SIZE
