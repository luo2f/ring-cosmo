## RingCosmo · 开局乘员随机生成
## 身份基准决定权限/装备/职业；随机只改变名字、外观、性格与属性分配。
## 〔关联导览〕读取 → assets/config/pawn/pawn_pools.json、TraitDef、身份基准
## 产出 → 固定 1 chip + 2 free 的 [{pawn, name, appearance}]
## 调用方 → GameScreen._build_world（开局一次）
## 扩展点 → 名字/外观/性格池改 JSON；属性单项不限、总和校正为基准均值；芯片乘员保留 Craftsman
extends RefCounted
class_name PawnFactory

const POOL_PATH := "res://assets/config/pawn/pawn_pools.json"
const OCCUPATIONAL_TRAITS := {
	"CrewChipped": ["Craftsman"],
	"CrewFree": [],
}


static func generate_crew(database: DefDatabase, seed_value: int) -> Array[Pawn]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pool := _load_pool()
	var names: Array = pool.get("names", [])
	var name_bag: Array = names.duplicate()
	_shuffle(name_bag, rng)
	var crew: Array[Pawn] = []
	for kind_name in ["CrewChipped", "CrewFree", "CrewFree"]:
		var pawn := Pawn.create(kind_name, database)
		if pawn == null or pawn.kind_def == null:
			continue
		pawn.generation_seed = seed_value
		pawn.display_name = str(name_bag.pop_back()) if not name_bag.is_empty() else "%s-%d" % [kind_name, crew.size() + 1]
		_randomize_appearance(pawn, pool, rng)
		_randomize_traits(pawn, database, rng)
		randomize_abilities(pawn, database, rng, pool)
		_randomize_interests(pawn, database, rng)
		crew.append(pawn)
	return crew


## 按 SkillRuleDef.interestWeights 给每条能力轴抽学习兴趣档（0/1/2）。
## 只写独立字段，不碰 abilities，生成总和自检不受影响。
static func _randomize_interests(pawn: Pawn, database: DefDatabase,
		rng: RandomNumberGenerator) -> void:
	var rules := database.get_def("SkillRules")
	var weights: Array = rules.get_field("interestWeights", [60, 30, 10]) \
		if rules != null else [60, 30, 10]
	var total := 0
	for w in weights:
		total += int(w)
	for key in pawn.abilities.keys():
		var roll := rng.randi_range(1, maxi(1, total))
		var acc := 0
		var pick := 0
		for i in range(weights.size()):
			acc += int(weights[i])
			if roll <= acc:
				pick = i
				break
		pawn.ability_interest[str(key)] = clampi(pick, 0, 2)


## 属性围绕种族+身份基准浮动，再把总和校正回基准：单项不限，总点数不增加。
static func randomize_abilities(pawn: Pawn, database: DefDatabase,
		rng: RandomNumberGenerator, pool: Dictionary) -> void:
	var keys: Array[String] = []
	var baseline_total := 0
	for key in pawn.abilities.keys():
		if str(key) == "moveSpeed":
			continue
		keys.append(str(key))
		baseline_total += int(round(float(pawn.abilities[key])))
	var jitter := int(pool.get("abilities", {}).get("integer_jitter", 4))
	for key in keys:
		pawn.abilities[key] = maxi(0, int(pawn.abilities[key]) + rng.randi_range(-jitter, jitter))
	var current_total := _ability_total(pawn.abilities)
	var delta := baseline_total - current_total
	var passes := 0
	var limit := maxi(64, keys.size() * absi(delta))
	while delta != 0 and passes < limit and not keys.is_empty():
		var key := keys[rng.randi_range(0, keys.size() - 1)]
		if delta > 0:
			pawn.abilities[key] = int(pawn.abilities[key]) + 1
			delta -= 1
		elif int(pawn.abilities[key]) > 0:
			pawn.abilities[key] = int(pawn.abilities[key]) - 1
			delta += 1
		passes += 1
	# 属性抖动发生在 Pawn.create 之后，真实等级必须跟着重建，否则成长会基于旧基准。
	pawn.ability_levels = pawn.abilities.duplicate()
	_rebuild_claims(pawn, database)


static func baseline_ability_total(pawn: Pawn) -> int:
	var total := 0
	for key in pawn.abilities.keys():
		if str(key) != "moveSpeed":
			total += int(round(float(pawn.abilities[key])))
	return total


static func ability_total(abilities: Dictionary) -> int:
	return _ability_total(abilities)


static func _ability_total(abilities: Dictionary) -> int:
	var total := 0
	for key in abilities.keys():
		if str(key) != "moveSpeed":
			total += int(round(float(abilities[key])))
	return total


static func _randomize_appearance(pawn: Pawn, pool: Dictionary, rng: RandomNumberGenerator) -> void:
	var appearance: Dictionary = pool.get("appearance", {})
	var skins: Array = appearance.get("skin", [])
	var hairs: Array = appearance.get("hair", [])
	var styles: Array = appearance.get("hair_styles", ["crop"])
	var widths: Array = appearance.get("body_width", [1.0])
	pawn.appearance = {
		"skin": str(skins[rng.randi_range(0, skins.size() - 1)]) if not skins.is_empty() else "#e5b58f",
		"hair": str(hairs[rng.randi_range(0, hairs.size() - 1)]) if not hairs.is_empty() else "#4a3326",
		"hair_style": str(styles[rng.randi_range(0, styles.size() - 1)]),
		"body_width": float(widths[rng.randi_range(0, widths.size() - 1)]),
	}


static func _randomize_traits(pawn: Pawn, database: DefDatabase, rng: RandomNumberGenerator) -> void:
	var traits: Array[String] = []
	for trait_name in OCCUPATIONAL_TRAITS.get(pawn.def_name, []):
		if database.get_def(trait_name) != null:
			traits.append(trait_name)
	var candidates: Array[String] = []
	for def_name in database.get_by_type("TraitDef"):
		if not traits.has(str(def_name)):
			candidates.append(str(def_name))
	_shuffle(candidates, rng)
	var wanted := 1 if pawn.has_chip else (2 if rng.randf() < 0.35 else 1)
	for trait_name in candidates:
		if traits.size() >= wanted:
			break
		if _compatible(trait_name, traits, database):
			traits.append(trait_name)
	pawn.traits = traits
	_rebuild_claims(pawn, database)


static func _compatible(candidate: String, current: Array[String], database: DefDatabase) -> bool:
	var def := database.get_def(candidate)
	if def == null:
		return false
	for trait_name in current:
		var other := database.get_def(trait_name)
		if other == null:
			continue
		if def.get_field("incompatibleWith", []).has(trait_name):
			return false
		if other.get_field("incompatibleWith", []).has(candidate):
			return false
	return true


static func _rebuild_claims(pawn: Pawn, database: DefDatabase) -> void:
	var claim_bias := 0.0
	for trait_name in pawn.traits:
		var trait_def := database.get_def(trait_name)
		if trait_def != null:
			claim_bias += float(trait_def.get_field("claimBias", 0.0))
	for key in pawn.abilities.keys():
		pawn.claimed_abilities[key] = clampf(float(pawn.abilities[key]) * (1.0 + claim_bias), 0.0, 20.0)


static func _load_pool() -> Dictionary:
	if not FileAccess.file_exists(POOL_PATH):
		push_error("[PawnFactory] 缺少随机池：%s" % POOL_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POOL_PATH))
	if parsed is Dictionary:
		return parsed
	push_error("[PawnFactory] 随机池 JSON 解析失败：%s" % POOL_PATH)
	return {}


static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = values[i]
		values[i] = values[j]
		values[j] = tmp
