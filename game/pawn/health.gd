## Ring Cosmo · Pawn 健康层（M1）
## BodyDef 实例化 → BodyPartDef[]（血量、效率权重、战损状态）。
## Demo 只做轻伤 / 重伤两级（范围禁区：击断、义肢、死亡层级不做）。
extends RefCounted
class_name PawnHealth

var parts: Array[Dictionary] = []
var cause_of_death: String = ""


static func from_body(body: RingDef, db: DefDatabase) -> PawnHealth:
	var health := PawnHealth.new()
	if body == null:
		return health
	var part_names: Array = body.get_field("parts", [])
	for item in part_names:
		var part := db.get_def(str(item))
		if part == null:
			continue
		var max_hp := float(part.get_field("hp", 0.0))
		health.parts.append({
			"name": str(item),
			"hp": max_hp,
			"max_hp": max_hp,
			"weight": float(part.get_field("efficiencyWeight", 0.0)),
			"state": 0,
			"vital": bool(part.get_field("vital", false))
		})
	return health


## state: 0 正常 / 1 轻伤 / 2 重伤
func apply_damage(part_name: String, amount: float, cause: String) -> Dictionary:
	for part in parts:
		if str(part["name"]) != part_name:
			continue
		var max_hp := maxf(1.0, float(part["max_hp"]))
		part["hp"] = maxf(0.0, float(part["hp"]) - amount)
		var ratio := float(part["hp"]) / max_hp
		var state := 0
		if ratio <= 0.3:
			state = 2
		elif ratio <= 0.6:
			state = 1
		part["state"] = state
		if float(part["hp"]) <= 0.0 and bool(part["vital"]):
			cause_of_death = cause
		return {"applied": true, "state": state, "vital": bool(part["vital"])}
	return {"applied": false, "state": -1, "vital": false}


func efficiency() -> float:
	var total := 0.0
	var effective := 0.0
	for part in parts:
		var weight := float(part["weight"])
		total += weight
		var factor := 1.0
		match int(part["state"]):
			1:
				factor = 0.8
			2:
				factor = 0.45
		effective += weight * factor
	return 1.0 if total <= 0.0 else effective / total


func is_alive() -> bool:
	for part in parts:
		if bool(part["vital"]) and float(part["hp"]) <= 0.0:
			return false
	return true
