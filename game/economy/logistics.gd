## Ring Cosmo · 仓储物流（M4 简化版）
## 低级箱手搬 + 一条 AutoContainer → 生产设施的自动补给链。
## 完整路由优先级 / 多容器调拨 / 炮塔自动供弹是范围禁区，不做。
extends RefCounted
class_name Logistics

var db: DefDatabase = null


func configure(database: DefDatabase) -> void:
	db = database


static func manual_carry(grid: FrameGrid, from: Vector2i, to: Vector2i,
		item: String, amount: float) -> float:
	var taken := grid.remove_item(from, item, amount)
	if taken > 0.0:
		grid.add_item(to, item, taken)
	return taken


## 只从 accessTier=auto 的容器向生产设施送补给，一次一条链。
func auto_supply(grid: FrameGrid, container: Vector2i, facility: Vector2i,
		item: String, amount: float) -> float:
	if db == null:
		return 0.0
	var container_cell := grid.get_cell(container)
	var facility_cell := grid.get_cell(facility)
	var container_def := db.get_def(str(container_cell.get("structure", "")))
	var facility_def := db.get_def(str(facility_cell.get("structure", "")))
	if container_def == null or facility_def == null:
		return 0.0
	if str(container_def.get_field("accessTier", "")) != "auto":
		return 0.0
	var taken := grid.remove_item(container, item, amount)
	if taken > 0.0:
		grid.add_item(facility, item, taken)
	return taken
