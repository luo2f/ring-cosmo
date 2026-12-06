## Ring Cosmo · 星域往返（M4 简化版）
## 跃迁到目标星域、采集资源、离开即销毁无关星域；不做持久化收藏/非欧距离。
extends RefCounted
class_name Navigation

var current: Dictionary = {}
var visited: Dictionary = {}


func jump(target: Dictionary) -> Dictionary:
	var previous := current
	current = target
	var key := str(target.get("coord", Vector2i.ZERO))
	target["visits"] = int(target.get("visits", 0)) + 1
	visited[key] = target
	return {"from": previous, "to": target}


func collect(sector: Dictionary, item: String, amount: float) -> float:
	var resources: Dictionary = sector.get("resources", {})
	if not resources.has(item):
		return 0.0
	var taken := minf(float(resources[item]), amount)
	resources[item] = float(resources[item]) - taken
	return taken


func leave(sector: Dictionary) -> bool:
	if bool(sector.get("persistent", false)):
		return false
	sector.clear()
	current = {}
	return true
