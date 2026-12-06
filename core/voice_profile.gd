## Ring Cosmo · 声线档案（男女基础 + 个体随机）
## 读 VoiceBaseDef / VoiceRandomDef，在 Pawn.create() 时采样一次并固化到实例。
## 纯静态 RefCounted：不挂场景树、不碰 Node；产出交给 BibiVoice 合成。
class_name VoiceProfile
extends RefCounted

const BASE_TYPE := "VoiceBaseDef"
const RANDOM_TYPE := "VoiceRandomDef"
## 只允许这些参数进入合成字典；defName / gender 等元数据不参与合成。
const PARAM_KEYS := ["scale", "formant", "max_dur", "hold", "chirp", "fall", "gain", "step"]

static var _rng: RandomNumberGenerator = null


static func _rand() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	return _rng


## 新种子。存档未实现，调用方把结果存到 pawn.voice_seed 便于复现。
static func next_seed() -> int:
	return _rand().randi()


## male/female 直接取；random 在生成瞬间抽一次，之后不再变。
static func pick_gender(kind: RingDef, db: DefDatabase) -> String:
	var wanted := str(kind.get_field("voiceGender", "random"))
	if wanted == "male" or wanted == "female":
		return wanted
	if wanted == "random":
		return "male" if _rand().randf() < 0.5 else "female"
	return "male"


## 基础声线名：显式 voiceBase 优先；否则按 gender 字段找，最后才用约定名。
static func base_name_for(gender: String, kind: RingDef, db: DefDatabase) -> String:
	var explicit := str(kind.get_field("voiceBase", ""))
	if not explicit.is_empty() and db.get_def(explicit) != null:
		return explicit
	for name in db.get_by_type(BASE_TYPE):
		var entry := db.get_def(str(name))
		if entry != null and str(entry.get_field("gender", "other")) == gender:
			return str(name)
	return "VoiceFemale" if gender == "female" else "VoiceMale"


## 随机参数文件名：显式 voiceRandom 优先；否则取第一个 VoiceRandomDef。
static func random_name_for(kind: RingDef, db: DefDatabase) -> String:
	var explicit := str(kind.get_field("voiceRandom", ""))
	if not explicit.is_empty() and db.get_def(explicit) != null:
		return explicit
	var list := db.get_by_type(RANDOM_TYPE)
	return str(list[0]) if not list.is_empty() else ""


## 生成一组固定参数。seed >= 0 用固定种子（自检 / 复现），seed < 0 用全局 RNG。
## 返回值可直接作为 Voice.say 的 opts.voice。
static func build(gender: String, kind: RingDef, db: DefDatabase, seed: int = -1) -> Dictionary:
	var base_name := base_name_for(gender, kind, db)
	var base := db.get_def(base_name)
	if base == null:
		push_error("[VoiceProfile] 缺少 VoiceBaseDef: " + base_name)
		return {}
	var params := {}
	for key in PARAM_KEYS:
		if base.data.has(key):
			params[key] = base.data[key]

	var rng := RandomNumberGenerator.new()
	if seed >= 0:
		rng.seed = seed
	else:
		rng.randomize()

	var rand_name := random_name_for(kind, db)
	var rand_def: RingDef = null
	if not rand_name.is_empty():
		rand_def = db.get_def(rand_name)
	var detune := 0.0
	if rand_def != null:
		var ranges: Dictionary = rand_def.get_field("ranges", {})
		for key in ranges.keys():
			var pair: Variant = ranges[key]
			if not (pair is Array) or pair.size() != 2:
				continue
			if not params.has(key) and str(key) != "detune":
				continue
			var lo := float(pair[0])
			var hi := float(pair[1])
			var value := rng.randf_range(minf(lo, hi), maxf(lo, hi))
			if str(key) == "detune":
				detune += value
			else:
				params[key] = value

	# kind.voiceDetune 保留为基准偏移，与随机 detune 一起并进音阶。
	detune += float(kind.get_field("voiceDetune", 0.0))
	if not is_zero_approx(detune) and params.has("scale"):
		var scale: Array = params["scale"]
		var shifted: Array = []
		for note in scale:
			shifted.append(float(note) + detune)
		params["scale"] = shifted
	return params


## 参数签名。Voice 缓存 key 与自检都用它。
static func signature(params: Dictionary) -> String:
	return str(params)
