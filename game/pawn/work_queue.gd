## Ring Cosmo · 工作队列（纯数据，先不接入主循环）
## 按入队 tick 记录全部乘员的工作排队项：玩家指派、自维持、建造派工等。
## 只存条目与顺序，不含 Node、不驱动行为；消费方读取 next() 后自行执行并 finish()。
## 〔关联导览〕读取 → enqueue(source, kind, ...) 三来源：player / self_maintenance / construction
## 产出 → 按 tick 排序的 entries；next() 取、finish()/cancel() 收尾
## 调用方 → 主循环仅接 SOURCE_PLAYER；另两来源与 snapshot/dump 仅自检构造、无运行时调用点
## 扩展点 → 接主循环须在 game_screen 增加消费；工作面板读 snapshot() 按时间显示排队
extends RefCounted
class_name WorkQueue

## 三项来源，供显示区分颜色与文案。
const SOURCE_PLAYER := "player"              # 玩家直接指派
const SOURCE_SELF := "self_maintenance"      # 自维持（吃/睡/呼吸）
const SOURCE_BUILD := "construction"         # 建造派工

const STATE_QUEUED := "queued"
const STATE_RUNNING := "running"
const STATE_DONE := "done"
const STATE_CANCELLED := "cancelled"

## 来源显示名。
const SOURCE_NAMES := {
	"player": "指派",
	"self_maintenance": "自维持",
	"construction": "建造",
}

## 状态显示名。
const STATE_NAMES := {
	"queued": "排队",
	"running": "执行中",
	"done": "已完成",
	"cancelled": "已取消",
}

var entries: Array[Dictionary] = []
var _next_id: int = 1


## 入队一条工作。返回该条字典，含 id / enqueued_tick / state=queued。
## kind 为命令类别（move / interact / use / build），payload 携带 def 或 label，cell 为目标格。
func enqueue(pawn, kind: String, source: String, tick: int,
		cell: Vector2i = Vector2i(-1, -1), payload: String = "", label: String = "") -> Dictionary:
	var entry := {
		"id": _next_id,
		"pawn": pawn,
		"kind": kind,
		"source": source,
		"enqueued_tick": tick,
		"cell": cell,
		"payload": payload,
		"label": label if not label.is_empty() else kind,
		"state": STATE_QUEUED,
	}
	_next_id += 1
	entries.append(entry)
	return entry


## 取某乘员当前队首（按入队 tick 升序，忽略已完成/已取消），置为 running。
## 无排队项返回空字典；已有 running 项时返回该项，避免重复取活。
func next(pawn) -> Dictionary:
	for entry in entries:
		if entry["pawn"] != pawn or str(entry["state"]) != STATE_RUNNING:
			continue
		return entry
	var best: Dictionary = {}
	for entry in entries:
		if entry["pawn"] != pawn or str(entry["state"]) != STATE_QUEUED:
			continue
		if best.is_empty() or int(entry["enqueued_tick"]) < int(best["enqueued_tick"]):
			best = entry
	if not best.is_empty():
		best["state"] = STATE_RUNNING
	return best


## 完成或取消：改状态，不移除条目，保留时间线供显示。
func finish(entry_id: int) -> void:
	var entry := find(entry_id)
	if not entry.is_empty() and str(entry["state"]) == STATE_RUNNING:
		entry["state"] = STATE_DONE


func cancel(entry_id: int) -> bool:
	var entry := find(entry_id)
	if entry.is_empty():
		return false
	var state := str(entry["state"])
	if state == STATE_DONE or state == STATE_CANCELLED:
		return false
	entry["state"] = STATE_CANCELLED
	return true


## 取消某乘员全部排队项（不含 running）。
func cancel_all(pawn) -> int:
	var count := 0
	for entry in entries:
		if entry["pawn"] != pawn or str(entry["state"]) != STATE_QUEUED:
			continue
		entry["state"] = STATE_CANCELLED
		count += 1
	return count


func find(entry_id: int) -> Dictionary:
	for entry in entries:
		if int(entry["id"]) == entry_id:
			return entry
	return {}


## 某乘员全部条目，按入队 tick 升序。
func entries_for(pawn) -> Array:
	var result: Array = []
	for entry in entries:
		if entry["pawn"] == pawn:
			result.append(entry)
	result.sort_custom(func(a, b): return int(a["enqueued_tick"]) < int(b["enqueued_tick"]))
	return result


## 全队列快照，按入队 tick 升序。
func snapshot() -> Array:
	var result := entries.duplicate()
	result.sort_custom(func(a, b): return int(a["enqueued_tick"]) < int(b["enqueued_tick"]))
	return result


## 把 tick 换算成 HH：MM（全角冒号，与 WorldClock.label_clock 同格式）。
## 分钟用浮点比例取整，不能整数除法——1250/60 会被截成 20，导致 625 tick 显示 31 分。
static func tick_to_clock(tick: int) -> String:
	var hour: int = tick / WorldClock.TICKS_PER_HOUR
	var minute: int = int(float(tick % WorldClock.TICKS_PER_HOUR) * 60.0 /
		float(WorldClock.TICKS_PER_HOUR))
	return "%02d：%02d" % [hour, minute]


## 按时间顺序输出全部条目的文本行，供面板与自检使用。
func dump() -> String:
	var lines := PackedStringArray()
	for entry in snapshot():
		var source := str(SOURCE_NAMES.get(str(entry["source"]), str(entry["source"])))
		var state := str(STATE_NAMES.get(str(entry["state"]), str(entry["state"])))
		var pawn_name := "?"
		var pawn = entry["pawn"]
		if pawn != null and "def_name" in pawn:
			pawn_name = str(pawn.def_name)
		lines.append("[%s] %s %s %s %s" % [
			tick_to_clock(int(entry["enqueued_tick"])), pawn_name, source, state,
			str(entry["label"]),
		])
	return "\n".join(lines)
