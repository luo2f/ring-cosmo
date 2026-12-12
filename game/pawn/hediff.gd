## Ring Cosmo · 状态效果（抄 RimWorld Hediff 的最小面）
## RimWorld 的 Hediff 有部位、阶段、免疫、每 tick 疗效；这里只保留：
## def、严重度、是否由需求触发。施加/移除由需求阈值驱动（见 Pawn.sync_hediffs）。
## 影响面：工作效率乘数（efficiency）与心情偏移（moodOffset），走 StatBlock 汇总。
extends RefCounted
class_name Hediff

var def_name: String = ""
var def: RingDef = null
var severity: float = 1.0


static func create(def_name: String, database: DefDatabase) -> Hediff:
	var hediff := Hediff.new()
	hediff.def_name = def_name
	hediff.def = database.get_def(def_name) if database != null else null
	if hediff.def != null:
		hediff.severity = clampf(float(hediff.def.get_field("triggerBelow", 1.0)), 0.0, 1.0)
	return hediff


func label(database: DefDatabase) -> String:
	return Loc.def_label(def_name, database)


func efficiency() -> float:
	return float(def.get_field("efficiency", 1.0)) if def != null else 1.0


func mood_offset() -> float:
	return float(def.get_field("moodOffset", 0.0)) if def != null else 0.0


## 疼痛强度 0–1（wiki 四档：1%/15%/40%/80% 的百分制换算）。
## 从本阶段起疼痛只经 ThoughtSystem 变成想法，不再由 moodOffset 直接计入心情，
## 避免同一处损伤被扣两次。HediffDef.moodOffset 保留给面板/其它非疼痛效果。
## severity 目前等于 triggerBelow（阈值而非病情严重度），故不参与疼痛计算。
func pain() -> float:
	return clampf(float(def.get_field("pain", 0.0)), 0.0, 1.0) if def != null else 0.0


## 该 hediff 的触发条件在当前需求下是否仍成立。
func still_triggered(needs: Dictionary) -> bool:
	if def == null:
		return false
	var need_name := str(def.get_field("triggerNeed", ""))
	if need_name.is_empty() or not needs.has(need_name):
		return false
	var state: Dictionary = needs[need_name]
	return float(state.get("value", 1.0)) < float(def.get_field("triggerBelow", 0.0))
