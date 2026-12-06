## Ring Cosmo · 事件选择与后果（M4 精简版）
## 按 EventDef.weight × StorytellerDef.eventBias[category] 加权抽取；
## 后果只做 Demo 范围内可感知的简化项，敌对船/派系/战斗不实现。
extends RefCounted
class_name EventExecutor

var db: DefDatabase = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func configure(database: DefDatabase, seed_value: int = 0) -> void:
	db = database
	rng.seed = seed_value


func pick(storyteller_name: String, wealth: float) -> RingDef:
	if db == null:
		return null
	var teller := db.get_def(storyteller_name)
	var bias: Dictionary = {} if teller == null else teller.get_field("eventBias", {})
	var candidates: Array[RingDef] = []
	var weights: Array[float] = []
	for def_name in db.get_by_type("EventDef"):
		var event_def := db.get_def(str(def_name))
		if event_def == null:
			continue
		if wealth < float(event_def.get_field("minWealth", 0.0)):
			continue
		var tags: Array = event_def.get_field("storytellerTags", [])
		if not tags.is_empty() and not tags.has(storyteller_name):
			continue
		var category := str(event_def.get_field("category", "neutral"))
		var weight := float(event_def.get_field("weight", 1.0)) * float(bias.get(category, 1.0))
		if weight <= 0.0:
			continue
		candidates.append(event_def)
		weights.append(weight)
	if candidates.is_empty():
		return null
	var total := 0.0
	for weight in weights:
		total += weight
	var roll := rng.randf_range(0.0, total)
	var acc := 0.0
	for i in range(candidates.size()):
		acc += weights[i]
		if roll <= acc:
			return candidates[i]
	return candidates[candidates.size() - 1]


func execute(event_def: RingDef, frames: FrameGrid, pipes: PipeGrid,
		leaks: LeakSystem) -> Dictionary:
	if event_def == null:
		return {"executed": false, "reason": "无事件"}
	var name := event_def.def_name
	var consequence := "仅记录"
	match name:
		"MeteorStrike":
			var target := _random_cell(frames)
			frames.apply_damage(target, 12.0)
			consequence = "格级撞击伤害 @ %s" % str(target)
		"MicrometeorShower":
			for _i in range(3):
				frames.apply_damage(_random_cell(frames), 5.0)
			consequence = "3 次微陨石格级伤害"
		"EquipmentFailure":
			var target := _random_cell(frames)
			frames.apply_damage(target, 8.0)
			consequence = "设施老化故障 @ %s" % str(target)
		"MinorLeak":
			var oxygen_cells := pipes.pipe_cells("oxygen")
			if not oxygen_cells.is_empty():
				pipes.damage_pipe(oxygen_cells[0], "oxygen", 4.0)
				consequence = "氧气管破损"
		"DriftingResources", "TradeShipArrival":
			var cargo := _random_cell(frames)
			frames.add_item(cargo, "Steel", 5.0)
			consequence = "获得 Steel×5 @ %s" % str(cargo)
		"RaiderAmbush", "MultiRaid":
			consequence = "威胁事件已记录（Demo 不做战斗）"
	return {"executed": true, "event": name, "consequence": consequence}


func _random_cell(grid: FrameGrid) -> Vector2i:
	var keys := grid.cells.keys()
	if keys.is_empty():
		return Vector2i.ZERO
	return keys[rng.randi_range(0, keys.size() - 1)]
