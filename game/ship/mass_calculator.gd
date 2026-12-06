## Ring Cosmo · 质量与质心（M2）
## 基架 + 地板/墙/门 + 设施 + 仓储存货都计入；纯数据，不碰 Node。
extends RefCounted
class_name MassCalculator

const CELL_SIZE: float = FrameGrid.CELL_SIZE

var grid: FrameGrid = null


func _init(target: FrameGrid = null) -> void:
	grid = target


func set_grid(target: FrameGrid) -> void:
	grid = target


func total_mass() -> float:
	if grid == null:
		return 0.0
	var total := 0.0
	for at in grid.cells.keys():
		total += grid.mass_at(at)
	return total


func center_of_mass() -> Vector2:
	if grid == null:
		return Vector2.ZERO
	var weighted := Vector2.ZERO
	var total := 0.0
	for at in grid.cells.keys():
		var cell_mass := grid.mass_at(at)
		if cell_mass <= 0.0:
			continue
		weighted += cell_center(at) * cell_mass
		total += cell_mass
	return Vector2.ZERO if total <= 0.0 else weighted / total


func inertia() -> float:
	if grid == null:
		return 1.0
	var com := center_of_mass()
	var sum := 0.0
	for at in grid.cells.keys():
		var cell_mass := grid.mass_at(at)
		if cell_mass <= 0.0:
			continue
		var delta := cell_center(at) - com
		sum += cell_mass * delta.length_squared()
	return maxf(1.0, sum)


func cell_center(at: Vector2i) -> Vector2:
	return Vector2(at) * CELL_SIZE + Vector2(CELL_SIZE, CELL_SIZE) * 0.5
