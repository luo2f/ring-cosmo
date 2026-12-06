## Ring Cosmo · 烹饪（M4 简化版）
## 营养液 + 普通/精致两档；材料颜色混合由 tintWeights 给 view 层使用。
## 范围禁区：潦草/奢侈完整菜谱与更多变体不做。
extends RefCounted
class_name Cooking

var db: DefDatabase = null


func configure(database: DefDatabase) -> void:
	db = database


func can_cook(meal_name: String, inventory: Dictionary) -> bool:
	if db == null:
		return false
	var def := db.get_def(meal_name)
	if def == null:
		return false
	if def.def_type == "NutrientPasteDef":
		return float(inventory.get("ration", 0.0)) >= 1.0
	var ingredients: Array = def.get_field("ingredients", [])
	for item in ingredients:
		if float(inventory.get(str(item), 0.0)) < 1.0:
			return false
	return true


func cook(meal_name: String, inventory: Dictionary) -> Dictionary:
	if not can_cook(meal_name, inventory):
		return {"cooked": false, "reason": "材料不足"}
	var def := db.get_def(meal_name)
	if def.def_type == "NutrientPasteDef":
		inventory["ration"] = float(inventory.get("ration", 0.0)) - 1.0
		return {"cooked": true, "meal": meal_name,
			"mood": float(def.get_field("moodPenalty", 0.0)),
			"nutrition": float(def.get_field("nutrition", 0.0))}
	for item in def.get_field("ingredients", []):
		var key := str(item)
		inventory[key] = float(inventory.get(key, 0.0)) - 1.0
	return {"cooked": true, "meal": meal_name,
		"mood": float(def.get_field("moodBonus", 0.0)),
		"tint": def.get_field("tintWeights", {})}
