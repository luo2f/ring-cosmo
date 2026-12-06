## Ring Cosmo · 漏气/漏水结算（M3）
## 破损管段按 PipeDef.leakRate × 损伤比例每 tick 扣资源；氧气泄漏令所在舱室失压。
extends RefCounted
class_name LeakSystem

var pipe_grid: PipeGrid = null
var room_detector: RoomDetector = null
var resources: Dictionary = {"oxygen": 100.0, "water": 100.0}
var sealed_rooms: Dictionary = {}   # room index -> bool


func configure(pipes: PipeGrid, detector: RoomDetector = null) -> void:
	pipe_grid = pipes
	room_detector = detector


func tick(delta: float) -> Dictionary:
	if room_detector != null:
		for i in range(room_detector.rooms.size()):
			sealed_rooms[i] = true
	if pipe_grid == null:
		return resources.duplicate()
	for at in pipe_grid.cells.keys():
		for medium in ["oxygen", "water"]:
			var rate := pipe_grid.leak_rate(at, medium)
			if rate <= 0.0:
				continue
			resources[medium] = maxf(0.0, float(resources[medium]) - rate * delta)
			if medium == "oxygen" and room_detector != null:
				var room = room_detector.get_room_at(at)
				if not room.is_empty():
					var index: int = room_detector.cell_to_room.get(at, -1)
					if index >= 0:
						sealed_rooms[index] = false
	return resources.duplicate()


func is_room_sealed(index: int) -> bool:
	return bool(sealed_rooms.get(index, true))
