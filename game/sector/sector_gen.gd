## Ring Cosmo · 星域种子化生成（M4 简化版）
## 种子 = 规则名 + 坐标 + 访问次数，可复现。
## Demo 范围禁区：只生成空域 / 小行星 / 残骸；空间站、贸易、派系、恒星系统不做。
extends RefCounted
class_name SectorGen

const ALLOWED: Array[String] = ["empty", "asteroid", "debris"]

var db: DefDatabase = null


func configure(database: DefDatabase) -> void:
	db = database


func generate(rule_name: String, coord: Vector2i, visits: int = 0) -> Dictionary:
	var rule := db.get_def(rule_name) if db != null else null
	if rule == null:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s_%d_%d_%d" % [rule_name, coord.x, coord.y, visits])
	if rng.randf() < float(rule.get_field("emptyChance", 0.5)):
		return _make_sector(coord, visits, "empty", rng)
	var weights: Dictionary = rule.get_field("weights", {})
	var pool: Array[String] = []
	var total := 0.0
	for key in weights.keys():
		if not ALLOWED.has(str(key)):
			continue
		var weight := float(weights[key])
		if weight <= 0.0:
			continue
		pool.append(str(key))
		total += weight
	if pool.is_empty():
		return _make_sector(coord, visits, "empty", rng)
	var roll := rng.randf_range(0.0, total)
	var acc := 0.0
	var chosen := "empty"
	for key in pool:
		acc += float(weights[key])
		if roll <= acc:
			chosen = key
			break
	return _make_sector(coord, visits, chosen, rng)


func _make_sector(coord: Vector2i, visits: int, kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var resources: Dictionary = {}
	if kind == "asteroid" or kind == "debris":
		resources["Steel"] = rng.randf_range(2.0, 8.0)
	return {
		"coord": coord, "visits": visits, "type": kind,
		"resources": resources, "persistent": false
	}
