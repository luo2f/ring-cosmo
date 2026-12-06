## Ring Cosmo · 属性计算管道（抄 RimWorld StatWorker / StatPart 的两段式）
## RimWorld：最终值 = (基础 + 各 part 的 offset) * 各 part 的 factor，part 还可给曲线与后处理。
## 这里只实现两段：offset（加法）与 factor（乘法），够表达「状态拖慢工作」「心情压低效率」。
## 不改变面板显示的「自称/真实」能力原值 —— 那是「这个人能干什么」，
## 本管道算的是「此刻能干多快」，两者分列。
extends RefCounted
class_name StatBlock

## 一个 part：{source: String, offset: float, factor: float}
## source 形如 "状态:缺氧" / "心情"，面板直接显示。


## 逐 part 展开，供面板展示「为什么是这个数」。
static func parts(pawn: Pawn, db: DefDatabase) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pawn == null:
		return out
	# 状态效果：每个 hediff 一个 factor part（RimWorld 里是 Hediff 的 StatPart）
	for item in pawn.hediffs:
		var hediff := item as Hediff
		if hediff == null:
			continue
		var factor := hediff.efficiency()
		if not is_equal_approx(factor, 1.0):
			out.append({"source": "状态:" + hediff.label(db), "offset": 0.0, "factor": factor})
	# 心情：低于 0.3 开始掉效率，最低 ×0.8
	var mood_factor := clampf(0.8 + 0.2 * (pawn.mood / 0.3), 0.8, 1.0)
	if mood_factor < 0.999:
		out.append({"source": "心情", "offset": 0.0, "factor": mood_factor})
	return out


## 最终值 = (base + Σoffset) * Πfactor
static func value(pawn: Pawn, base: float, db: DefDatabase) -> float:
	var offset := 0.0
	var factor := 1.0
	for part in parts(pawn, db):
		offset += float(part.get("offset", 0.0))
		factor *= float(part.get("factor", 1.0))
	return (base + offset) * factor


## 拆解结果，面板用：base / offset / factor / result / parts
static func breakdown(pawn: Pawn, base: float, db: DefDatabase) -> Dictionary:
	var offset := 0.0
	var factor := 1.0
	var list := parts(pawn, db)
	for part in list:
		offset += float(part.get("offset", 0.0))
		factor *= float(part.get("factor", 1.0))
	return {
		"base": base, "offset": offset, "factor": factor,
		"result": (base + offset) * factor, "parts": list,
	}
