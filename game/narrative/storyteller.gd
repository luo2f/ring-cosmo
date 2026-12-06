## Ring Cosmo · 叙事者压力与强度（M4 精简版）
## 原型公式：1 + log10(1 + 财富/100) × 叙事者倍率 × 难度 × 节奏曲线当前值。
## 用户如有确切算式需替换（交接文档 §7 未拍板项）。
extends RefCounted
class_name Storyteller

var db: DefDatabase = null
var def_name: String = "Steady"
var pressure: float = 0.0
var difficulty: float = 1.0


func configure(database: DefDatabase, storyteller: String = "Steady", diff: float = 1.0) -> void:
	db = database
	def_name = storyteller
	difficulty = diff


func tick(delta: float, wealth: float) -> float:
	pressure += delta * 0.35
	return intensity(wealth)


func intensity(wealth: float) -> float:
	if db == null:
		return 1.0
	var def := db.get_def(def_name)
	if def == null:
		return 1.0
	var curve: Array = def.get_field("rhythmCurve", [0.5])
	var phase := int(floor(pressure)) % maxi(1, curve.size())
	var multiplier := float(def.get_field("intensityMultiplier", 1.0))
	var wave := float(curve[phase])
	return 1.0 + log(1.0 + maxf(0.0, wealth) / 100.0) / log(10.0) * multiplier * difficulty * wave


func should_trigger(threshold: float = 2.0) -> bool:
	return pressure >= threshold


func consume(threshold: float = 2.0) -> void:
	pressure = maxf(0.0, pressure - threshold)


func phase_index() -> int:
	if db == null:
		return 0
	var def := db.get_def(def_name)
	if def == null:
		return 0
	var curve: Array = def.get_field("rhythmCurve", [0.5])
	return int(floor(pressure)) % maxi(1, curve.size())
