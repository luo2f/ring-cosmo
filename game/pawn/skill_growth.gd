## Ring Cosmo · 能力成长换算（纯函数，无 Node / 无 Def 依赖）
## 经验表由 SkillRuleDef 提供；能力轴沿用 AbilityDef 五轴，不另建 SkillDef。
## 〔关联导览〕读取 → defs/core/skill_rules.json 的 xpTable
## 产出 → 等级、级内进度、工作速度倍率、建造品质
## 调用方 → Pawn.learn / Pawn.ability_progress / GameScreen._advance_job / _complete_job
## 扩展点 → 日经验上限与技能衰减未做，见 docs/00 §4.6
extends RefCounted
class_name SkillGrowth

const MAX_LEVEL := 20


## 累计经验 → 绝对等级。xp 是「从基准等级起累计获取的经验」，
## 表内是「从 0 级起」的累计值，故目标累计 = 表[基准] + xp。
static func level_of(base_level: int, xp: float, xp_table: Array) -> int:
	var base_lvl := clampi(base_level, 0, MAX_LEVEL)
	if xp_table.size() <= MAX_LEVEL:
		return base_lvl
	var target := float(xp_table[base_lvl]) + maxf(0.0, xp)
	var lvl := base_lvl
	for i in range(base_lvl + 1, mini(xp_table.size(), MAX_LEVEL + 1)):
		if float(xp_table[i]) <= target:
			lvl = i
		else:
			break
	return lvl


## 级内进度 0–1；满级返回 1。
static func progress(base_level: int, lvl: int, xp: float, xp_table: Array) -> float:
	if lvl >= MAX_LEVEL or xp_table.size() <= MAX_LEVEL:
		return 1.0
	var base_cum := float(xp_table[clampi(base_level, 0, MAX_LEVEL)])
	var have := base_cum + maxf(0.0, xp) - float(xp_table[lvl])
	var need := float(xp_table[lvl + 1]) - float(xp_table[lvl])
	return clampf(have / maxf(1.0, need), 0.0, 1.0)


## 兴趣档 0/1/2 → 经验倍率；表缺失时按 1.0。
static func interest_multiplier(interest: int, interest_xp: Array) -> float:
	if interest_xp.size() < 3:
		return 1.0
	return float(interest_xp[clampi(interest, 0, 2)])


## 取代旧的 maxf(1.0, 等级)：0 级 0.75、10 级 1.00、20 级 1.25。
static func speed_mult(level: float, speed_base: float, speed_per_level: float) -> float:
	return maxf(0.05, speed_base + speed_per_level * clampf(level, 0.0, 20.0))


## jitter_sample 取 0–1，由调用方给随机数，保持本类无状态。
static func quality_of(level: float, rules: Dictionary, jitter_sample: float) -> float:
	var base_v := float(rules.get("qualityBase", 0.75))
	var per := float(rules.get("qualityPerLevel", 0.025))
	var jitter := float(rules.get("qualityJitter", 0.08))
	var v := base_v + per * clampf(level, 0.0, 20.0) \
		+ (jitter_sample * 2.0 - 1.0) * jitter
	return clampf(v, float(rules.get("qualityMin", 0.6)), float(rules.get("qualityMax", 1.2)))
