## Ring Cosmo · 星域占位视图（M4）
## 只把 SectorGen 的结果画成不同颜色的点；正式星图留到后续。
extends Node2D
class_name SectorView

var sector: Dictionary = {}


func bind(result: Dictionary) -> void:
	sector = result
	queue_redraw()


func _draw() -> void:
	if sector.is_empty():
		return
	var kind := str(sector.get("type", "empty"))
	var color := Color(0.45, 0.48, 0.55)
	match kind:
		"asteroid":
			color = Color(0.75, 0.65, 0.40)
		"debris":
			color = Color(0.65, 0.45, 0.65)
	draw_circle(Vector2(80, 80), 14.0, color)
