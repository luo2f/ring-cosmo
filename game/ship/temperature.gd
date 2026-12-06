## Ring Cosmo · 温度模型（世界观版）
## 本作在宇宙里，没有大气天气：舱外是真空背景温度（2.7K ≈ -270°C），
## 舱内是有供氧的宜居温度（默认 20°C）。接近行星才有「天气」，本 Demo 不实现。
## 只做「查询 + 显示」：不模拟热传导、泄漏、设备发热（用户定为后续再谈）。
class_name TemperatureModel
extends RefCounted

## 宇宙微波背景 2.7K ≈ -270.45°C，取整显示用
const SPACE_C: float = -270.0
## 舱内宜居温度（生命维持系统维持）
const CABIN_C: float = 20.0
## 舱内但未供氧（失压舱室）：介于两者之间，作为「半失温」提示
const DEPRESSURIZED_C: float = -40.0

var rooms: RoomDetector = null
var oxygen_rooms: Dictionary = {}


func configure(target_rooms: RoomDetector, supplied: Dictionary) -> void:
	rooms = target_rooms
	oxygen_rooms = supplied


## 该格温度（°C）。舱内且供氧 = 宜居；舱内失压 = 半失温；舱外 = 宇宙背景温度。
func temperature_at(cell: Vector2i) -> float:
	if rooms == null:
		return SPACE_C
	var room := int(rooms.cell_to_room.get(cell, -1))
	if room < 0:
		return SPACE_C
	if oxygen_rooms.has(room):
		return CABIN_C
	return DEPRESSURIZED_C


## 该格环境标签：「舱内 · 20°C」「舱内失压 · -40°C」「舱外真空 · -270°C」
func label_at(cell: Vector2i) -> String:
	if rooms == null:
		return "舱外真空 · %d°C" % int(SPACE_C)
	var room := int(rooms.cell_to_room.get(cell, -1))
	if room < 0:
		return "舱外真空 · %d°C" % int(SPACE_C)
	if oxygen_rooms.has(room):
		return "舱内 · %d°C" % int(CABIN_C)
	return "舱内失压 · %d°C" % int(DEPRESSURIZED_C)


## 是否在船体内部（房间覆盖）
func is_inside(cell: Vector2i) -> bool:
	if rooms == null:
		return false
	return int(rooms.cell_to_room.get(cell, -1)) >= 0
