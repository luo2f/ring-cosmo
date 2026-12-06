## Ring Cosmo · 敌舰布局预览（命令行）
## 用法：godot --headless --path . --script res://tools/ship_preview.gd
## 按 ShipGenRuleDef 生成三艘敌舰，打印 ASCII 图与舱室清单，用于检查生成规则。
extends SceneTree
class_name ShipPreview

const RULES := ["RaiderSkiff", "ArmedMerchant", "StationOutpost"]


func _init() -> void:
	var db := DefDatabase.new()
	if not db.load_all():
		print("Def 加载失败：%d 条错误" % db.errors.size())
		quit(1)
		return
	var cache := ShapeCache.new()
	cache.build(db)
	for rule_name in RULES:
		var layout := ShipLayout.for_rule(db, rule_name, 7)
		var grid := FrameGrid.new(layout.size, db)
		grid.shape_cache = cache
		layout.apply_to(grid)
		print("")
		print("###### %s｜财富 %.0f｜%s %dx%d｜舱室 %s" % [
			rule_name, layout.wealth, layout.scale_name, layout.size.x, layout.size.y,
			",".join(layout.function_names())])
		print(layout.debug_ascii(grid))
		var placed := PackedStringArray()
		for at in grid.cells.keys():
			if not str(grid.cells[at].get("structure", "")).is_empty():
				placed.append("%s@(%d,%d)" % [str(grid.cells[at]["structure"]), at.x, at.y])
		print("落位：" + "　".join(placed))
		print("门 %d　墙 %d　设施 %d（未摆 %d：%s）　跳过 %s" % [
			layout.doors.size(), layout.walls.size(), layout.placed_count, layout.missed_count,
			",".join(layout.missed) if not layout.missed.is_empty() else "无",
			",".join(layout.skipped) if not layout.skipped.is_empty() else "无"])
	quit(0)
