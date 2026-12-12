## Ring Cosmo · Pawn 运行时数据类（M0）
## 四层模型见系统设计 spec §2.1：属性 / 健康 / 心情 / 装备 + 运行时状态。
## 红线：纯数据 RefCounted，不挂场景树、不碰 Node；渲染交给 view/（M1 起）。
extends RefCounted
class_name Pawn

var def_name: String = ""
var display_name_key: String = ""
## 随机生成的个体名字；为空时回退 Def 标签。
var display_name: String = ""
## 本次开局抽样种子；存档未实现，仅用于进程内复现。
var generation_seed: int = 0
## 生成时固化的外观：skin/hair/hair_style/body_width。
var appearance: Dictionary = {}
var kind_def: RingDef = null


func label() -> String:
	return display_name if not display_name.is_empty() else display_name_key

# 属性层：真实值 / 宣称值双轨（TraitDef.claimBias）
var traits: Array[String] = []
var abilities: Dictionary = {}
var claimed_abilities: Dictionary = {}
## 能力成长：abilities 是生成基准（不随成长变，main.gd:245 的总和不变量依赖它）；
## ability_levels 是当前真实等级；ability_xp 是从基准起累计获得的经验。
var ability_levels: Dictionary = {}
var ability_xp: Dictionary = {}
## 学习兴趣 0=无 / 1=好奇 / 2=狂热，只影响经验获取速率。
var ability_interest: Dictionary = {}
var move_speed: float = 0.0

# 健康层：BodyDef 实例化出的部位树（Demo 只做轻伤/重伤两级）
var health: PawnHealth = null

# 工作层（RimWorld Pawn_WorkSettings）
var work: WorkSettings = null

# 状态效果层（RimWorld Hediff）
var hediffs: Array = []

# 心情层
var needs: Dictionary = {}

# 交互层：正在使用/前往使用的设施（回需求靠它）
var use_def: String = ""
var use_cell: Vector2i = Vector2i(-1, -1)
## 已使用时长（秒）
var use_elapsed: float = 0.0
## true = 已到站正在使用；false = 还在路上
var use_active: bool = false

# 命令层：玩家按住「命令」后待命。屏蔽自维持与建造自动派活，只做玩家显式任务。
## true = 待命中（原地不动、朝正面、不再自己找活）
var command_hold: bool = false
## 最近一次通过服从判定并放行的任务，用于「接到新任务时再判一次」
var command_task: String = ""

# 语音层（哔哔啵啵）：旧字段留作回退；新链路在 create() 时按性别基础 + 随机范围固化一次
var voice_id: String = "lumo"
var voice_detune: float = 0.0
## 生成时确定的性别：male / female；PawnKindDef.voiceGender=random 时逐个抽样
var gender: String = "male"
## 生成时读到的基础 / 随机参数 Def 名，供调试追溯
var voice_base_name: String = ""
var voice_random_name: String = ""
## 本次抽样种子；存档未实现，仅用于进程内复现
var voice_seed: int = -1
## 固化后的合成参数字典，可直接喂给 Voice.say 的 opts.voice
var voice_params: Dictionary = {}
var mood: float = 0.5
## 目标心情：想法总和立即变动；当前心情按 MOOD_SMOOTH_RATE 向其平滑逼近（wiki 约 20 秒）。
var mood_target: float = 0.5
## 记忆型想法实例：{def_name, remaining}。条件型想法不入库，由 ThoughtSystem 实时判定。
var thoughts: Array[Dictionary] = []
## 当前活跃想法快照（ThoughtSystem.evaluate 的输出），由主循环每 tick 刷新，供各面板只读。
var active_thoughts: Array[Dictionary] = []
## 崩溃风险档文字，由主循环按目标心情写入，面板只读。
var mood_state: String = "稳定"
## 睡眠时心情条锁定：mood / mood_target / mood_state 全部冻结，醒来恢复。
var mood_locked: bool = false
var social_relations: Dictionary = {}
var memory_stack: Array = []

# 装备层
var gear: Array[String] = []
var has_chip: bool = false
var grants_command: bool = false
var grants_true_data: bool = false

# 运行时状态（M1：玩家指令 / 寻路 / 执行进度 / 可见理由）
var trust: float = 0.5
var is_prisoner: bool = false
var current_task: String = ""
var behavior_state: String = "idle"
## 已到达的格：只有真正走到格中心才更新（寻路 / 占用 / 到站判定都用它）
var cell: Vector2i = Vector2i.ZERO
## 连续位置，单位「格」（一格 = 1 米）：走路时在格间浮点推进，视图只读它
var pos: Vector2 = Vector2.ZERO
var commanded_task: String = ""
var command_discount: float = 1.0
var path: Array[Vector2i] = []
var task_progress: float = 0.0
## 闲置行为种类（小憩 / 散步 / 发呆 / 娱乐），空串 = 没在闲置。见 idle_behavior.gd
var idle_kind: String = ""
## 当前闲置剩余秒数
var idle_left: float = 0.0
## 速度倍率：散步 0.5，其余 1.0。Locomotion.speed 会乘它
var speed_scale: float = 1.0
## 作息（管制菜单可改，仅植入芯片者生效）：入睡/起床游戏小时
var sleep_hour: int = 22
var wake_hour: int = 6
## 本次入睡是否来自作息（到起床点要放人；玩家手动下令的不动）
var scheduled_sleep: bool = false
var last_decision_reason: String = ""
var last_verdict: String = ""


static func create(kind_name: String, db: DefDatabase) -> Pawn:
	var pawn := Pawn.new()
	var kind := db.get_def(kind_name)
	if kind == null:
		push_error("[Pawn] 缺少 PawnKindDef: " + kind_name)
		return pawn
	pawn.def_name = kind_name
	pawn.kind_def = kind
	pawn.display_name_key = str(kind.get_field("label", ""))

	# 属性层：种族基准 → PawnKind 覆盖 → claimBias 生成宣称值
	var trait_names: Array = kind.get_field("traits", [])
	for item in trait_names:
		pawn.traits.append(str(item))
	var race_name := str(kind.get_field("race", ""))
	var race := db.get_def(race_name)
	if race == null:
		push_error("[Pawn] %s 引用了不存在的 RaceDef '%s'" % [kind_name, race_name])
		return pawn
	var base_stats: Dictionary = race.get_field("baseStats", {})
	for key in base_stats.keys():
		var value: Variant = base_stats[key]
		if str(key) == "moveSpeed":
			pawn.move_speed = float(value)
		elif value is int or value is float:
			pawn.abilities[str(key)] = float(value)
	var overrides: Dictionary = kind.get_field("abilities", {})
	for key in overrides.keys():
		pawn.abilities[str(key)] = float(overrides[key])

	var claim_bias := 0.0
	for trait_name in pawn.traits:
		var trait_def := db.get_def(trait_name)
		if trait_def != null:
			claim_bias += float(trait_def.get_field("claimBias", 0.0))
	for key in pawn.abilities.keys():
		pawn.claimed_abilities[key] = clampf(float(pawn.abilities[key]) * (1.0 + claim_bias), 0.0, 20.0)
	pawn.ability_levels = pawn.abilities.duplicate()

	# 健康层：按 BodyDef.parts 实例化，血量满值、状态正常
	var body := db.get_def(str(race.get_field("body", "")))
	if body == null:
		push_error("[Pawn] RaceDef '%s' 引用了不存在的 BodyDef" % race_name)
		return pawn
	pawn.health = PawnHealth.from_body(body, db)

	# 心情层：NeedDef 满值起步，衰减率与临界值来自 Def
	var need_names: Array = race.get_field("needs", [])
	for item in need_names:
		var need := db.get_def(str(item))
		if need == null:
			continue
		pawn.needs[str(item)] = {
			"value": 1.0,
			"decay_rate": float(need.get_field("decayRate", 0.0)),
			"critical_threshold": float(need.get_field("criticalThreshold", 0.0))
		}

	# 装备层：ChipDef 同时赋予指挥权与真实数据权限
	var gear_names: Array = kind.get_field("gear", [])
	for item in gear_names:
		var gear_name := str(item)
		pawn.gear.append(gear_name)
		var gear_def := db.get_def(gear_name)
		if gear_def != null and gear_def.def_type == "ChipDef":
			if bool(gear_def.get_field("grantsCommand", false)):
				pawn.grants_command = true
			if bool(gear_def.get_field("grantsTrueData", false)):
				pawn.grants_true_data = true
	pawn.has_chip = bool(kind.get_field("chipped", false)) or pawn.grants_command
	pawn.is_prisoner = bool(kind.get_field("isPrisoner", false))
	pawn.work = WorkSettings.create(db)
	# 语音：旧字段留作回退；新链路按性别基础 + 随机范围在生成瞬间固化
	pawn.voice_id = str(kind.get_field("voice", "fish" if pawn.has_chip else "lumo"))
	pawn.voice_detune = float(kind.get_field("voiceDetune", 0.0))
	pawn.gender = VoiceProfile.pick_gender(kind, db)
	pawn.voice_base_name = VoiceProfile.base_name_for(pawn.gender, kind, db)
	pawn.voice_random_name = VoiceProfile.random_name_for(kind, db)
	pawn.voice_seed = VoiceProfile.next_seed()
	pawn.voice_params = VoiceProfile.build(pawn.gender, kind, db, pawn.voice_seed)
	return pawn


## 玩家可见属性：芯片 Pawn 看真实值，非芯片只看宣称值（spec §2.2）
## 宣称值在生成时固化，不随成长更新；无权限者只能靠长期表现推断。
func get_display_ability(key: String) -> float:
	if grants_true_data:
		return float(ability_levels.get(key, abilities.get(key, 0.0)))
	return float(claimed_abilities.get(key, 0.0))


## 当前真实等级（生成基准 + 成长）；abilities 保留基准不动。
func get_raw_ability(key: String) -> float:
	return float(ability_levels.get(key, abilities.get(key, 0.0)))


func ability_base_level(key: String) -> int:
	return int(round(float(abilities.get(key, 0.0))))


func interest_of(key: String) -> int:
	return int(ability_interest.get(key, 0))


func ability_xp_of(key: String) -> float:
	return float(ability_xp.get(key, 0.0))


## 干活给经验：兴趣倍率在这里生效，等级由 SkillGrowth 查表反推。
func learn(key: String, amount: float, rules: Dictionary) -> void:
	if amount <= 0.0 or not abilities.has(key):
		return
	var table: Array = rules.get("xpTable", [])
	if table.size() <= SkillGrowth.MAX_LEVEL:
		return
	var interest_xp: Array = rules.get("interestXp", [])
	var mult := SkillGrowth.interest_multiplier(interest_of(key), interest_xp)
	var xp := ability_xp_of(key) + amount * mult
	ability_xp[key] = xp
	ability_levels[key] = SkillGrowth.level_of(ability_base_level(key), xp, table)


## 级内进度 0–1，供面板显示。
func ability_progress(key: String, rules: Dictionary) -> float:
	return SkillGrowth.progress(ability_base_level(key),
		int(round(get_raw_ability(key))), ability_xp_of(key), rules.get("xpTable", []))


# ---------- 语音 ----------

## 本个体的合成参数：优先返回生成时固化的男女基础 + 随机参数。
## 没有 VoiceBaseDef 时回退旧字段（voice / voiceDetune）。
func voice_opts() -> Dictionary:
	if not voice_params.is_empty():
		return {"voice": voice_params}
	return {"voice": voice_id, "detune": voice_detune}


# ---------- 工作优先级 ----------

func work_priority(work_type: String) -> int:
	return work.priority(work_type) if work != null else WorkSettings.OFF


## 事件写入一条记忆型想法；同组叠加上限由 ThoughtSystem.stacked_total 处理。
func add_thought(def_name: String, duration: float) -> void:
	if def_name.is_empty() or duration <= 0.0:
		return
	if thoughts.size() >= 12:
		thoughts.remove_at(0)
	thoughts.append({"def_name": def_name, "remaining": duration})


func tick_thoughts(delta: float) -> void:
	for i in range(thoughts.size() - 1, -1, -1):
		thoughts[i]["remaining"] = float(thoughts[i]["remaining"]) - delta
		if float(thoughts[i]["remaining"]) <= 0.0:
			thoughts.remove_at(i)


# ---------- 状态效果 ----------

func has_hediff(def_name: String) -> bool:
	for item in hediffs:
		var hediff := item as Hediff
		if hediff != null and hediff.def_name == def_name:
			return true
	return false


func hediff_by(def_name: String) -> Hediff:
	for item in hediffs:
		var hediff := item as Hediff
		if hediff != null and hediff.def_name == def_name:
			return hediff
	return null


## 全身疼痛 0–1：各 hediff 的疼痛累加后夹在 0–1，供 ThoughtSystem 判四档疼痛想法。
func pain_total() -> float:
	var total := 0.0
	for item in hediffs:
		var hediff := item as Hediff
		if hediff != null:
			total += hediff.pain()
	return clampf(total, 0.0, 1.0)


## 按需求阈值增删状态效果。返回变化列表："add:<defName>" / "remove:<defName>"。
## 抄 RimWorld 的做法：hediff 由需求驱动，不是剧情硬塞。
func sync_hediffs(db: DefDatabase) -> Array[String]:
	var changed: Array[String] = []
	if db == null:
		return changed
	for item in hediffs.duplicate():
		var hediff := item as Hediff
		if hediff != null and not hediff.still_triggered(needs):
			hediffs.erase(hediff)
			changed.append("remove:" + hediff.def_name)
	for entry in db.get_by_type("HediffDef"):
		var def_name := str(entry)
		if has_hediff(def_name):
			continue
		var probe := Hediff.create(def_name, db)
		if probe.still_triggered(needs):
			hediffs.append(probe)
			changed.append("add:" + def_name)
	return changed


# ---------- 装备 ----------

## 该 Def 占用的穿戴槽；非服装（芯片 / 武器）返回空串，不参与互斥。
func gear_slot(def_name: String, db: DefDatabase) -> String:
	if db == null:
		return ""
	var def: RingDef = db.get_def(def_name)
	if def == null or def.def_type != "ApparelDef":
		return ""
	return str(def.get_field("slot", ""))


## 穿上一件：同槽先脱，再追加；芯片与武器不占槽，直接追加。
func equip(def_name: String, db: DefDatabase) -> bool:
	if db == null:
		return false
	var def: RingDef = db.get_def(def_name)
	if def == null:
		return false
	var slot := str(def.get_field("slot", "")) if def.def_type == "ApparelDef" else ""
	if not slot.is_empty():
		for item in gear.duplicate():
			if gear_slot(str(item), db) == slot:
				gear.erase(item)
	gear.append(def_name)
	return true


## 脱下指定槽位的装备，返回其 defName；该槽为空时返回空串。
func unequip(slot: String, db: DefDatabase) -> String:
	if slot.is_empty():
		return ""
	for item in gear.duplicate():
		if gear_slot(str(item), db) == slot:
			gear.erase(item)
			return str(item)
	return ""


## 指定槽位当前穿着的 defName；空槽返回空串。
func gear_in_slot(slot: String, db: DefDatabase) -> String:
	if slot.is_empty():
		return ""
	for item in gear:
		if gear_slot(str(item), db) == slot:
			return str(item)
	return ""


## 服装属性修正的累加值。statMods 里 moveSpeed −0.2 表示 ×0.8，由调用方加 1 后相乘。
func gear_mod(key: String, db: DefDatabase) -> float:
	if db == null:
		return 0.0
	var total := 0.0
	for item in gear:
		var def: RingDef = db.get_def(str(item))
		if def == null or def.def_type != "ApparelDef":
			continue
		var mods: Dictionary = def.get_field("statMods", {})
		total += float(mods.get(key, 0.0))
	return total


## 全部服装的保暖值之和（°C），叠加到所在格温度上作为体感温度。
func insulation(db: DefDatabase) -> float:
	if db == null:
		return 0.0
	var total := 0.0
	for item in gear:
		var def: RingDef = db.get_def(str(item))
		if def != null and def.def_type == "ApparelDef":
			total += float(def.get_field("insulation", 0.0))
	return total


## 护甲值（0–1）：多件按 1−Π(1−aᵢ) 叠乘，单件时等于其自身。
func armor(db: DefDatabase) -> float:
	if db == null:
		return 0.0
	var remain := 1.0
	for item in gear:
		var def: RingDef = db.get_def(str(item))
		if def != null and def.def_type == "ApparelDef":
			remain *= 1.0 - clampf(float(def.get_field("armor", 0.0)), 0.0, 1.0)
	return 1.0 - remain
