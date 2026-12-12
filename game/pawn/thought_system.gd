## Ring Cosmo · 想法系统（纯数据，无 Node）
## 抄 RimWorld ThoughtDef：条件型按当前状态实时判定，记忆型由事件写入 Pawn.thoughts 并倒计时。
## 同 group 只取 mood 绝对值最大的一条；组内多层按 stackFactor 递减叠加（wiki 默认 0.75）。
## 〔关联导览〕读取 → defs/core/thoughts.json、Pawn.needs / thoughts / ability_interest
## 产出 → 活跃想法列表 {def_name,label,mood,group,stacks,remaining,stack_limit,stack_factor} 与心情总偏移
## 调用方 → GameScreen._refresh_mood / _complete_job；面板用 evaluate 的结果直接列出
## 扩展点 → 新增 condition 枚举需在本文件 _matches 里加分支；Demo 期不做通用规则引擎
extends RefCounted
class_name ThoughtSystem


## ctx 字段：felt（体感温度，含保暖）、felt_raw（不含保暖，睡眠补正专用）、
## comfort_min / comfort_max、sleeping、working_axis、beauty（舱室美观 0–1）、
## pain（疼痛 0–1）、nearby（同舱其他乘员数）
static func evaluate(pawn: Pawn, db: DefDatabase, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var groups: Dictionary = {}
	if pawn == null or db == null:
		return out
	for name in db.get_by_type("ThoughtDef"):
		var def := db.get_def(str(name))
		if def == null or str(def.get_field("kind", "condition")) != "condition":
			continue
		if not _matches(pawn, def, ctx):
			continue
		var entry := {
			"def_name": str(name),
			"label": Loc.def_label(str(name), db),
			"mood": float(def.get_field("moodOffset", 0.0)),
			"group": str(def.get_field("group", "")),
			"stacks": 1,
			"remaining": 0.0,
			"stack_limit": int(def.get_field("stackLimit", 1)),
			"stack_factor": float(def.get_field("stackFactor", 0.75)),
		}
		var g := str(entry["group"])
		if g.is_empty():
			out.append(entry)
		elif not groups.has(g) \
				or absf(float(entry["mood"])) > absf(float(groups[g]["mood"])):
			groups[g] = entry
	for g in groups.keys():
		out.append(groups[g])
	# 记忆型：由 Pawn.add_thought 写入，remaining 由 Pawn.tick_thoughts 递减
	for item in pawn.thoughts:
		var rec: Dictionary = item
		var def_name := str(rec.get("def_name", ""))
		var mem := db.get_def(def_name)
		if mem == null:
			continue
		out.append({
			"def_name": def_name,
			"label": Loc.def_label(def_name, db),
			"mood": float(mem.get_field("moodOffset", 0.0)),
			"group": str(mem.get_field("group", "")),
			"stacks": 1,
			"remaining": float(rec.get("remaining", 0.0)),
			"stack_limit": int(mem.get_field("stackLimit", 1)),
			"stack_factor": float(mem.get_field("stackFactor", 0.75)),
		})
	return out


## 组内叠加：按 |mood| 降序，第 i 层乘 stackFactor^i，最多 stackLimit 层。
static func stacked_total(entries: Array[Dictionary]) -> float:
	var buckets: Dictionary = {}
	for e in entries:
		var g := str(e.get("group", ""))
		if not buckets.has(g):
			buckets[g] = []
		buckets[g].append(e)
	var total := 0.0
	for g in buckets.keys():
		var list: Array = buckets[g]
		list.sort_custom(func(a, b): return absf(float(a["mood"])) > absf(float(b["mood"])))
		var limit := maxi(1, int(list[0].get("stack_limit", 1)))
		var factor := float(list[0].get("stack_factor", 0.75))
		var n := mini(list.size(), limit)
		for i in range(n):
			total += float(list[i]["mood"]) * pow(factor, i)
	return total


static func _need(pawn: Pawn, key: String) -> float:
	if not pawn.needs.has(key):
		return 1.0
	return float((pawn.needs[key] as Dictionary).get("value", 1.0))


## 条件枚举是显式分支，不造通用规则引擎；新增条件须在此加分支。
static func _matches(pawn: Pawn, def: RingDef, ctx: Dictionary) -> bool:
	var cond := str(def.get_field("condition", ""))
	var th := float(def.get_field("threshold", 0.0))
	var felt := float(ctx.get("felt", 20.0))
	var felt_raw := float(ctx.get("felt_raw", felt))
	var low := float(ctx.get("comfort_min", 15.0))
	var high := float(ctx.get("comfort_max", 26.0))
	match cond:
		"hunger_low":
			return _need(pawn, "Hunger") < th
		"rest_low":
			return _need(pawn, "Rest") < th
		"oxygen_low":
			return _need(pawn, "Oxygen") < th
		"comfort_high":
			return _need(pawn, "Comfort") >= th
		"comfort_low":
			return _need(pawn, "Comfort") <= th
		"temp_cold":
			var off := low - felt
			return off > 0.0 and off >= th
		"temp_hot":
			var off_hot := felt - high
			return off_hot > 0.0 and off_hot >= th
		# wiki：睡眠温度补正不计衣物加成，穿最暖的衣也躲不过冷热睡眠减益。
		"sleep_cold":
			return bool(ctx.get("sleeping", false)) and felt_raw < low
		"sleep_hot":
			return bool(ctx.get("sleeping", false)) and felt_raw > high
		"interest_work":
			var axis := str(ctx.get("working_axis", ""))
			return not axis.is_empty() and pawn.interest_of(axis) >= int(round(th))
		"beauty_high":
			return float(ctx.get("beauty", 0.5)) >= th
		"beauty_low":
			return float(ctx.get("beauty", 0.5)) <= th
		"social_company":
			return int(ctx.get("nearby", 0)) >= int(round(th))
		"social_alone":
			return bool(ctx.get("sleeping", false)) and int(ctx.get("nearby", 0)) <= int(round(th))
		"social_crowd":
			return int(ctx.get("nearby", 0)) >= int(round(th))
		"pain_high":
			return float(ctx.get("pain", 0.0)) >= th
		_:
			return false
