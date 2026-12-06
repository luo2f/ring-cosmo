## Ring Cosmo · 芯片直令 / 非芯片建议判定（M1）
## 依据：系统设计 spec §2.6——接受概率 = f(特质, 心情, 对 OS 信任度, 指令合理性)。
## 结果含可读理由，供 view 层显示（V1 验收：拒绝理由可见）。
extends RefCounted
class_name Permission

const ACCEPT_THRESHOLD: float = 0.65
const DISCOUNT_THRESHOLD: float = 0.40


static func evaluate(pawn: Pawn, db: DefDatabase, task: String,
		reasonableness: float = 0.6) -> Dictionary:
	if pawn.grants_command:
		return {
			"verdict": "accept",
			"score": 1.0,
			"reason": "芯片直令：%s，指挥权直达，无需建议判定" % task_label(task)
		}

	var trait_accept := 0.0
	var trait_notes: Array[String] = []
	for trait_name in pawn.traits:
		var trait_def := db.get_def(trait_name)
		if trait_def == null:
			continue
		var weights: Dictionary = trait_def.get_field("behaviorWeights", {})
		if weights.has("suggestion_accept"):
			var value := float(weights["suggestion_accept"])
			trait_accept += value
			trait_notes.append("%s(%+.2f)" % [trait_name, value])

	var reasonable := clampf(reasonableness, 0.0, 1.0)
	var score := clampf(0.35 + 0.35 * pawn.trust + 0.20 * pawn.mood
		+ 0.20 * reasonable + trait_accept, 0.0, 1.0)
	var verdict := "reject"
	if score >= ACCEPT_THRESHOLD:
		verdict = "accept"
	elif score >= DISCOUNT_THRESHOLD:
		verdict = "discount"

	var detail := "信任 %.2f / 心情 %.2f / 合理性 %.2f / 特质 %s → 服从分 %.2f" % [
		pawn.trust, pawn.mood, reasonable,
		("无" if trait_notes.is_empty() else ", ".join(trait_notes)), score
	]
	var reason := ""
	match verdict:
		"accept":
			reason = "接受建议：%s（%s）" % [task_label(task), detail]
		"discount":
			reason = "打折执行：%s（%s）" % [task_label(task), detail]
		_:
			reason = "拒绝建议：%s（%s）" % [task_label(task), detail]
	return {"verdict": verdict, "score": score, "reason": reason}


## 长期资源：合理指令改善生活升信任；强行抹除同伴、反复不合理指令降信任
static func adjust_trust(pawn: Pawn, delta: float, reason: String) -> void:
	pawn.trust = clampf(pawn.trust + delta, 0.0, 1.0)
	pawn.last_decision_reason = reason


static func task_label(task: String) -> String:
	match task:
		"eat":
			return "去进食"
		"sleep":
			return "去休息"
		"breathe":
			return "去呼吸"
		"work":
			return "去工作"
		"command":
			return "执行指令"
		_:
			return "执行 " + task
