## Ring Cosmo · 财富统计（M4）
## 船体/设施/存货按质量与 buildCost 粗调加权；Demo 期不追求拟真数值。
extends RefCounted
class_name WealthCalculator

var frame_grid: FrameGrid = null
var db: DefDatabase = null


func configure(grid: FrameGrid, database: DefDatabase) -> void:
	frame_grid = grid
	db = database


func calculate() -> float:
	if frame_grid == null or db == null:
		return 0.0
	var total := 0.0
	for at in frame_grid.cells.keys():
		var cell: Dictionary = frame_grid.cells[at]
		for layer in ["frame", "floor", "wall", "door", "structure"]:
			var def_name := str(cell[layer])
			if def_name.is_empty():
				continue
			var def := db.get_def(def_name)
			if def == null:
				continue
			total += float(def.get_field("mass", 0.0)) * 0.5
			# 有效造价按材质换算，与建造扣料同口径（StructureCost 单一入口）。
			var cost := StructureCost.of(def, db)
			for key in cost.keys():
				total += float(cost[key])
		var inv: Dictionary = cell["inventory"]
		for item in inv.keys():
			total += float(inv[item])
	return total
