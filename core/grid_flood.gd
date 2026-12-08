## Ring Cosmo · 网格连通块（全库唯一实现）
## 4 邻域 flood fill：调用方给种子与「能否进入」谓词，返回连通块或可达集合。
## 基架分裂、舱室判定、管线连通、供氧射程原先各写一遍同骨架，现统一走这里。
## 红线：纯 RefCounted，不挂场景树、不碰 Node。
extends RefCounted
class_name GridFlood

## 4 邻域偏移，顺序固定（先横后纵），保证遍历结果可复现。
const OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
]


## 从若干种子出发求连通块。种子按传入顺序遍历，故块顺序可复现。
## can_enter 需自带「格子是否存在」的判定；返回 Array[Array[Vector2i]]。
static func components(seeds: Array, can_enter: Callable) -> Array:
	var groups: Array = []
	var visited: Dictionary = {}
	for raw in seeds:
		var at: Vector2i = raw
		if visited.has(at) or not can_enter.call(at):
			continue
		var group: Array[Vector2i] = []
		var queue: Array[Vector2i] = [at]
		visited[at] = true
		var head := 0
		while head < queue.size():
			var current: Vector2i = queue[head]
			head += 1
			group.append(current)
			for offset in OFFSETS:
				var next: Vector2i = current + offset
				if visited.has(next) or not can_enter.call(next):
					continue
				visited[next] = true
				queue.append(next)
		groups.append(group)
	return groups


## 从若干种子出发求可达集合（Dictionary 当 Set：Vector2i -> true）。
## 允许种子重复；不可进入的种子直接丢弃。
static func reachable(seeds: Array, can_enter: Callable) -> Dictionary:
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for raw in seeds:
		var at: Vector2i = raw
		if not visited.has(at) and can_enter.call(at):
			queue.append(at)
	var head := 0
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		if visited.has(current):
			continue
		visited[current] = true
		for offset in OFFSETS:
			var next: Vector2i = current + offset
			if visited.has(next) or not can_enter.call(next):
				continue
			queue.append(next)
	return visited
