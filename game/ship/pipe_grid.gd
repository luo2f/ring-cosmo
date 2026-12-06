## Ring Cosmo · 管线层网格（M3）
## 与 FrameGrid 同坐标系的第二套网格，五介质分格存放；纯数据，不碰 Node。
extends RefCounted
class_name PipeGrid

const DEFAULT_PIPE_HP: float = 10.0
const MEDIUMS: Array[String] = ["power", "oxygen", "water", "ammo", "materials"]

var size: Vector2i = Vector2i(7, 6)
var cells: Dictionary = {}   # Vector2i -> {medium: defName, "hp": {medium: value}, "payload": {medium: value}}
var db: DefDatabase = null


func _init(grid_size: Vector2i = Vector2i(7, 6), database: DefDatabase = null) -> void:
	size = grid_size
	db = database


func configure(grid_size: Vector2i, database: DefDatabase) -> void:
	size = grid_size
	db = database


func set_pipe(at: Vector2i, def_name: String, remove: bool = false) -> void:
	var cell := _cell(at)
	var def := db.get_def(def_name) if db != null else null
	var medium := "power" if def == null else str(def.get_field("medium", "power"))
	if remove:
		cell[medium] = ""
		cell["hp"].erase(medium)
	else:
		cell[medium] = def_name
		cell["hp"][medium] = DEFAULT_PIPE_HP
		if medium == "ammo":
			cell["payload"][medium] = 1.0


func get_pipe(at: Vector2i, medium: String) -> String:
	var cell: Dictionary = cells.get(at, {})
	return str(cell.get(medium, ""))


func mediums_at(at: Vector2i) -> Array[String]:
	var cell: Dictionary = cells.get(at, {})
	var result: Array[String] = []
	for medium in MEDIUMS:
		if not str(cell.get(medium, "")).is_empty():
			result.append(medium)
	return result


func pipe_cells(medium: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for at in cells.keys():
		if not get_pipe(at, medium).is_empty():
			result.append(at)
	return result


func pipe_health_ratio(at: Vector2i, medium: String) -> float:
	var cell: Dictionary = cells.get(at, {})
	if str(cell.get(medium, "")).is_empty():
		return 0.0
	var current := float(cell["hp"].get(medium, DEFAULT_PIPE_HP))
	return clampf(current / DEFAULT_PIPE_HP, 0.0, 1.0)


## 返回 true 表示该介质管段被摧毁。
func damage_pipe(at: Vector2i, medium: String, amount: float) -> bool:
	var cell: Dictionary = cells.get(at, {})
	if str(cell.get(medium, "")).is_empty():
		return false
	var remaining := float(cell["hp"].get(medium, DEFAULT_PIPE_HP)) - amount
	if remaining <= 0.0:
		cell["hp"].erase(medium)
		cell[medium] = ""
		return true
	cell["hp"][medium] = remaining
	return false


func get_payload(at: Vector2i, medium: String) -> float:
	var cell: Dictionary = cells.get(at, {})
	var payload: Dictionary = cell.get("payload", {})
	return float(payload.get(medium, 0.0))


func clear_payload(at: Vector2i, medium: String) -> void:
	var cell: Dictionary = cells.get(at, {})
	if not cell.has("payload"):
		return
	var payload: Dictionary = cell["payload"]
	payload[medium] = 0.0


func leak_rate(at: Vector2i, medium: String) -> float:
	var def_name := get_pipe(at, medium)
	if def_name.is_empty() or db == null:
		return 0.0
	var def := db.get_def(def_name)
	if def == null:
		return 0.0
	var damage := 1.0 - pipe_health_ratio(at, medium)
	return float(def.get_field("leakRate", 0.0)) * damage


func _cell(at: Vector2i) -> Dictionary:
	if not cells.has(at):
		cells[at] = {"power": "", "oxygen": "", "water": "", "ammo": "", "materials": "",
			"hp": {}, "payload": {}}
	return cells[at]
