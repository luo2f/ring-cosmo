## Ring Cosmo · 台词取词
## 数据在 defs/pawns/speech_lines.json（SpeechLineDef）：情境 + 限定种族 + 权重。
## 只负责「说什么」，不负责发声与显示（那两个是 Voice 与 SpeechLayer）。
class_name Speech
extends RefCounted

## 抽取权重用的随机源，类级别共享，避免每次取词新建
static var _rng: RandomNumberGenerator = null

## 情境优先级：越靠前越优先，同时多条成立时取最靠前的
const PRIORITY := ["suffocate", "hungry", "tired", "alert", "working", "done", "greet", "idle"]


## 取一句台词（已本地化）。无匹配返回空串。
static func line_for(db: DefDatabase, pawn: Pawn, category: String) -> String:
	if db == null:
		return ""
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	var pool: Array[String] = []
	var weights: Array[float] = []
	for entry in db.get_by_type("SpeechLineDef"):
		var line := db.get_def(str(entry))
		if line == null:
			continue
		if str(line.get_field("category", "")) != category:
			continue
		var kind := str(line.get_field("kind", ""))
		if not kind.is_empty() and pawn != null and kind != pawn.def_name:
			continue
		var key := str(line.get_field("text", ""))
		if key.is_empty():
			continue
		pool.append(key)
		weights.append(maxf(0.01, float(line.get_field("weight", 10))))
	if pool.is_empty():
		# 该情境没有专属台词时退到闲聊，避免选了人却不出声
		if category != "idle":
			return line_for(db, pawn, "idle")
		return ""
	var total := 0.0
	for w in weights:
		total += w
	var roll := _rng.randf() * total
	var acc := 0.0
	for i in pool.size():
		acc += weights[i]
		if roll <= acc:
			return Loc.t(pool[i])
	return Loc.t(pool[pool.size() - 1])


## 按当前状态推导情境。
static func category_of(pawn: Pawn) -> String:
	if pawn == null:
		return "idle"
	if pawn.has_hediff("Suffocating"):
		return "suffocate"
	if pawn.has_hediff("Malnourished"):
		return "hungry"
	if pawn.has_hediff("Exhausted"):
		return "tired"
	if pawn.current_task.begins_with("build"):
		return "working"
	return "idle"


## 该个体此刻会说的一句（情境自动推导）。
static func pick(db: DefDatabase, pawn: Pawn, category: String = "") -> String:
	var cat := category if not category.is_empty() else category_of(pawn)
	return line_for(db, pawn, cat)
