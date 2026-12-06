## Ring Cosmo · 工作优先级（抄 RimWorld Pawn_WorkSettings）
## priorities: 工种 defName -> 0..4。0 = 关闭，1 最高，4 最低，默认 3。
## RimWorld 的 DefMap<WorkTypeDef,int> 在这里用 Dictionary 表达，键是 defName。
## 初始化：按 naturalPriority 从高到低，最多激活 MAX_INITIAL_ACTIVE 个工种（抄同值 6），其余置 0。
extends RefCounted
class_name WorkSettings

const OFF := 0
const HIGHEST := 1
const DEFAULT := 3
const LOWEST := 4
## 抄 RimWorld MaxInitialActiveWorks
const MAX_INITIAL_ACTIVE := 6

var priorities: Dictionary = {}


static func create(db: DefDatabase) -> WorkSettings:
	var settings := WorkSettings.new()
	if db == null:
		return settings
	var types: Array = []
	for entry in db.get_by_type("WorkTypeDef"):
		var def := db.get_def(str(entry))
		if def != null:
			types.append(def)
	types.sort_custom(func(a, b):
		var pa := float(a.get_field("naturalPriority", 100.0))
		var pb := float(b.get_field("naturalPriority", 100.0))
		if not is_equal_approx(pa, pb):
			return pa > pb
		return a.def_name < b.def_name)
	for i in range(types.size()):
		var def: RingDef = types[i]
		settings.priorities[def.def_name] = DEFAULT if i < MAX_INITIAL_ACTIVE else OFF
	return settings


func priority(work_type: String) -> int:
	return int(priorities.get(work_type, OFF))


func set_priority(work_type: String, value: int) -> void:
	priorities[work_type] = clampi(value, OFF, LOWEST)


## 点击循环：0 → 1 → 2 → 3 → 4 → 0；reverse 为右键反向。
func cycle(work_type: String, reverse: bool = false) -> int:
	var value := priority(work_type)
	value = (value - 1) if reverse else (value + 1)
	if value > LOWEST:
		value = OFF
	elif value < OFF:
		value = LOWEST
	set_priority(work_type, value)
	return value


func is_active(work_type: String) -> bool:
	return priority(work_type) != OFF


func active_count() -> int:
	var total := 0
	for key in priorities.keys():
		if int(priorities[key]) != OFF:
			total += 1
	return total
