## Ring Cosmo · 残骸打捞（M3.5）
## 限时内拖回重接基架；超时/出界销毁。纯数据，不碰 Node。
extends RefCounted
class_name SalvageSystem

var boundary: Rect2 = Rect2(0, 0, 1024, 1024)


func tick(fragment: Dictionary, delta: float) -> Dictionary:
	if fragment.is_empty():
		return {"destroyed": false}
	fragment["timer"] = float(fragment["timer"]) + delta
	fragment["position"] = fragment["position"] + Vector2(fragment["drift"]) * delta
	var expired := float(fragment["timer"]) >= float(fragment["window"])
	var outside := not boundary.has_point(Vector2(fragment["position"]))
	if expired or (outside and bool(fragment["boundary_destroy"])):
		fragment["state"] = "destroyed"
		return {"destroyed": true, "reason": "timeout" if expired else "boundary"}
	return {"destroyed": false, "timer": float(fragment["timer"])}


## 打捞成功：把残骸的基架格写回主船网格。
func reattach(fragment: Dictionary, grid: FrameGrid) -> bool:
	if fragment.is_empty() or grid == null:
		return false
	if str(fragment.get("state", "")) == "destroyed":
		return false
	var defs: Dictionary = fragment.get("frame_defs", {})
	for at in defs.keys():
		grid.set_frame(at, str(defs[at]))
	fragment["state"] = "reattached"
	return true
