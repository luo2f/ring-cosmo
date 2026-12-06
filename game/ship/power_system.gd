## Ring Cosmo · 断电结算（M3）
## 从 Reactor 所在的电缆连通分量 BFS；设施不在任一电源分量内即停机。
extends RefCounted
class_name PowerSystem

var frame_grid: FrameGrid = null
var pipe_grid: PipeGrid = null
var network: PipeNetwork = null


func configure(frames: FrameGrid, pipes: PipeGrid, net: PipeNetwork) -> void:
	frame_grid = frames
	pipe_grid = pipes
	network = net


func is_powered(at: Vector2i) -> bool:
	if frame_grid == null or network == null:
		return false
	var cell := frame_grid.get_cell(at)
	var structure_name := str(cell.get("structure", ""))
	if structure_name.is_empty() or frame_grid.db == null:
		return false
	var struct_def := frame_grid.db.get_def(structure_name)
	if struct_def == null:
		return false
	if float(struct_def.get_field("powerDraw", 0.0)) <= 0.0:
		return true
	var facility_comp := network.component_of("power", at)
	if facility_comp < 0:
		return false
	for source in frame_grid.cells.keys():
		if str(frame_grid.cells[source]["structure"]) != "Reactor":
			continue
		if network.component_of("power", source) == facility_comp:
			return true
	return false
