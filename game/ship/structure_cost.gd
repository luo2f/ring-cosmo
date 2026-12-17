## Ring Cosmo · 结构有效造价（单一计算入口）
## 有效造价 = { 材质.costResource : round(buildCost 总量 × 材质.costMult) }。
## 建造扣料、取消/作废/拆除、卡片显示、财富估算全部调这里，
## 避免同一建筑在不同消费点出现「扣 materials 退 steel」的口径分裂。
## 纯静态、无状态、不碰 Node。
class_name StructureCost
extends RefCounted


## 取有效造价字典；无 buildCost 或材质不可解析时原样返回 buildCost。
static func of(def: RingDef, db: DefDatabase) -> Dictionary:
	if def == null:
		return {}
	var base: Variant = def.get_field("buildCost", {})
	if not (base is Dictionary) or (base as Dictionary).is_empty():
		return {}
	var raw := 0.0
	for key in (base as Dictionary).keys():
		raw += float((base as Dictionary)[key])
	if raw <= 0.0:
		return {}
	if db == null:
		return (base as Dictionary).duplicate()
	var mat_name := str(def.get_field("material", ""))
	if mat_name.is_empty():
		return (base as Dictionary).duplicate()
	var mat := db.get_def(mat_name)
	if mat == null:
		return (base as Dictionary).duplicate()
	var resource := str(mat.get_field("costResource", "materials"))
	var mult := float(mat.get_field("costMult", 1.0))
	return {resource: maxf(1.0, roundf(raw * mult))}


## 建造前验料：返回缺口文案数组（空 = 材料齐备）。
## reserved 为队列中已入队任务尚未交付的材料量；入队不扣料，靠预留避免超卖。
static func missing(grid: FrameGrid, cost: Dictionary, labels: Dictionary,
		reserved: Dictionary = {}) -> PackedStringArray:
	var out := PackedStringArray()
	for key in cost.keys():
		var need := float(cost[key])
		var have := grid.total_items(str(key)) - float(reserved.get(str(key), 0.0))
		if have + 0.001 < need:
			out.append("%s 缺 %.0f" % [str(labels.get(str(key), str(key))), need - have])
	return out


## 造价文案「零件×4」；用于消息与卡片。
static func text(cost: Dictionary, labels: Dictionary, sep: String = "、") -> String:
	var parts := PackedStringArray()
	for key in cost.keys():
		parts.append("%s×%d" % [str(labels.get(str(key), str(key))), int(round(float(cost[key])))])
	return sep.join(parts)
