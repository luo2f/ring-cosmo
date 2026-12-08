## Ring Cosmo · 温度模型（世界观版）
## 本作在宇宙里，没有大气天气：舱外是真空背景温度（2.7K ≈ -270°C），
## 舱内有生命维持维持的宜居温度（默认 20°C）。接近行星才有「天气」，本 Demo 不实现。
## 舱温可变：供氧舱向 20°C 回温，失氧舱向 −40°C 失温；换舱与建造后由 reset_rooms() 清表。
## 不做热传导与设备发热（用户定为后续再谈）。
class_name TemperatureModel
extends RefCounted

## 宇宙微波背景 2.7K ≈ -270.45°C，取整显示用
const SPACE_C: float = -270.0
## 舱内宜居温度（生命维持系统维持）
const CABIN_C: float = 20.0
## 舱内但未供氧（失压舱室）：介于两者之间，作为「半失温」提示
const DEPRESSURIZED_C: float = -40.0
## 回温 / 失温速率（°C/秒）。加热快于失温：生命维持有余量，事故后才慢慢冷下来
const HEAT_RATE: float = 2.4
const COOL_RATE: float = 1.2

var rooms: RoomDetector = null
var oxygen_rooms: Dictionary = {}
## 每间舱的当前温度：room index -> °C。缺条目时按目标值取
var room_c: Dictionary = {}


func configure(target_rooms: RoomDetector, supplied: Dictionary) -> void:
	rooms = target_rooms
	oxygen_rooms = supplied
	room_c.clear()


## 舱室重建后索引会变，旧温度表失效，必须清空。
func reset_rooms() -> void:
	room_c.clear()


## 逐帧推进：供氧舱向 20°C 回温，失氧舱向 −40°C 失温。
func update(delta: float, supplied: Dictionary) -> void:
	oxygen_rooms = supplied
	if rooms == null or delta <= 0.0:
		return
	for i in range(rooms.rooms.size()):
		var target := CABIN_C if supplied.has(i) else DEPRESSURIZED_C
		var cur := float(room_c.get(i, target))
		if is_equal_approx(cur, target):
			room_c[i] = target
			continue
		var rate := HEAT_RATE if target > cur else COOL_RATE
		room_c[i] = move_toward(cur, target, rate * delta)


## 该格温度（°C）。舱内取房间当前温度；舱外为宇宙背景温度。
func temperature_at(cell: Vector2i) -> float:
	if rooms == null:
		return SPACE_C
	var room := int(rooms.cell_to_room.get(cell, -1))
	if room < 0:
		return SPACE_C
	if room_c.has(room):
		return float(room_c[room])
	return CABIN_C if oxygen_rooms.has(room) else DEPRESSURIZED_C


## 该格环境标签：「舱内 · 20°C」「舱内失压 · -40°C」「舱外真空 · -270°C」
func label_at(cell: Vector2i) -> String:
	if rooms == null:
		return "舱外真空 · %d°C" % int(SPACE_C)
	var room := int(rooms.cell_to_room.get(cell, -1))
	if room < 0:
		return "舱外真空 · %d°C" % int(SPACE_C)
	var prefix := "舱内" if oxygen_rooms.has(room) else "舱内失压"
	return "%s · %d°C" % [prefix, int(round(temperature_at(cell)))]


## 是否在船体内部（房间覆盖）
func is_inside(cell: Vector2i) -> bool:
	if rooms == null:
		return false
	return int(rooms.cell_to_room.get(cell, -1)) >= 0
