## Ring Cosmo · 建造任务队列（纯数据）
## 放置不再立刻成设施，而是排进这里：等有乘员走过来、按工作量逐 tick 推进，完成才落地。
## 只存状态与数值，分配与推进由 game_screen 的 30Hz 步进驱动；不碰 Node。
## 〔关联导览〕读取 → enqueue 建造请求（def_name / origin / rotation / layer）
## 产出 → waiting / moving / working / done 状态与工作量
## 调用方 → GameScreen._on_build_requested → _step_builds → _advance_job → _pick_builder → _complete_job
## 扩展点 → 暂停 / 优先级 / 手动指派已由 game_screen 队列操作实现；新增状态须同步 _advance_job 分支
extends RefCounted
class_name BuildQueue

const STATE_WAITING := "waiting"     # 还没派人
const STATE_HAULING := "hauling"     # 已派人，正在从仓储把材料搬到工地
const STATE_MOVING := "moving"       # 材料齐备，正在走向施工点
const STATE_WORKING := "working"     # 到位，正在施工

var jobs: Array[Dictionary] = []
var _next_id: int = 1
## 队列暂停：暂停时不派工、不推进施工；已在途乘员保留状态原地待命。
var paused: bool = false


## priority：1 最高、4 最低；派工按升序取，同优先级保持入队顺序。
func enqueue(def_name: String, origin: Vector2i, rotation: int,
		cells: Array[Vector2i], work_total: float, priority: int = 3,
		cost: Dictionary = {}, source: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var job := {
		"id": _next_id,
		"def_name": def_name,
		"origin": origin,
		"rotation": rotation,
		"cells": cells,
		"work_total": maxf(1.0, work_total),
		"work_done": 0.0,
		"quality": 1.0,
		"state": STATE_HAULING if not cost.is_empty() else STATE_WAITING,
		# 有效造价（{资源: 数量}）与已搬到 origin 格的数量；全程实物守恒，不凭空生成/散地。
		"cost": cost.duplicate(),
		"delivered": {},
		"source": source,
		"assigned": null,
		"spot": Vector2i(-1, -1),
		"priority": clampi(priority, 1, 4),
		"forced": false,
	}
	_next_id += 1
	jobs.append(job)
	return job


## 按 id 取任务副本；没有返回空字典。
func find(job_id: int) -> Dictionary:
	for job in jobs:
		if int(job["id"]) == job_id:
			return job
	return {}


func remove(job_id: int) -> bool:
	for i in range(jobs.size()):
		if int(jobs[i]["id"]) == job_id:
			jobs.remove_at(i)
			return true
	return false


func count() -> int:
	return jobs.size()


func is_empty() -> bool:
	return jobs.is_empty()


func progress_ratio(job: Dictionary) -> float:
	return clampf(float(job["work_done"]) / maxf(1.0, float(job["work_total"])), 0.0, 1.0)


## 某乘员当前负责的任务（没有则返回空字典）。
func job_of(pawn) -> Dictionary:
	for job in jobs:
		if job["assigned"] == pawn:
			return job
	return {}


## 是否有可派工的任务。
func first_unassigned() -> Dictionary:
	for job in jobs:
		if job["assigned"] == null:
			return job
	return {}


## 施工点：形状外沿最近的可走格。
func work_spot(job: Dictionary, from: Vector2i, grid: FrameGrid) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_cost := 1 << 30
	var cells: Array = job["cells"]
	for cell in cells:
		var base := cell as Vector2i
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var at: Vector2i = base + dir
			if not grid.in_bounds(at) or not grid.is_walkable(at):
				continue
			if cells.has(at):
				continue
			if not grid.structure_name_at(at).is_empty():
				continue
			var cost := absi(at.x - from.x) + absi(at.y - from.y)
			if cost < best_cost:
				best_cost = cost
				best = at
	return best


## 暂停/继续：只切标志，派工与推进由 game_screen 每 tick 读 paused 决定。
func set_paused(value: bool) -> void:
	paused = value


## 改优先级：1 最高、4 最低。
func set_priority(job_id: int, value: int) -> void:
	var job := find(job_id)
	if not job.is_empty():
		job["priority"] = clampi(value, 1, 4)


## 手动指派建造工：forced=true 防止被 first_unassigned 自动改派。
func force_assign(job_id: int, pawn) -> void:
	var job := find(job_id)
	if job.is_empty():
		return
	job["assigned"] = pawn
	job["forced"] = true


## 越界的形状不该进队列；入队前由调用方用 FrameGrid.can_place_structure 判定。
func snapshot() -> Array:
	return jobs.duplicate(true)
