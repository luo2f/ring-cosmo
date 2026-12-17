## Ring Cosmo · 温度模型（世界观版）
## 本作在宇宙里，没有大气天气：舱外是真空背景温度（2.7K ≈ -270°C），
## 舱内有生命维持维持的宜居温度（默认 20°C）。接近行星才有「天气」，本 Demo 不实现。
## 舱温由三项合成：供氧舱向 20°C 回温 / 失氧舱向 −40°C 失温；结构 heatOutput 抬升目标；
## 邻舱按温差传导、暴露外墙按隔热系数向真空失温。数值全部来自 ThermalRuleDef。
## 稳态目标模型（不是微分方程）：目标温度立即变动，当前温度按 HEAT_RATE / COOL_RATE 逼近，不会发散。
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


## 逐帧推进。先算全部舱的目标温度，再统一逼近，避免同一帧内邻舱温度被先后更新。
func update(delta: float, supplied: Dictionary) -> void:
	oxygen_rooms = supplied
	if rooms == null or delta <= 0.0:
		return
	var rules := thermal_rules()
	var heat_per := float(rules.get("heatPerSource", 4.0))
	var share := float(rules.get("conductionShare", 0.18))
	var vent_share := float(rules.get("ventShare", 0.9))
	var ext_cool := float(rules.get("exteriorCoolPerWall", 1.5))
	var max_cond := float(rules.get("maxConductionC", 12.0))
	var min_c := float(rules.get("minC", -270.0))
	var fire_per := float(rules.get("fireHeatPerStructure", 2.0))
	var breach_rate := float(rules.get("breachCoolRate", 20.0))
	var targets: Dictionary = {}
	for i in range(rooms.rooms.size()):
		# 破舱：舱体漏气，目标直接指宇宙背景温度，速率另取 breachCoolRate。
		if bool(rooms.room_breached.get(i, false)):
			targets[i] = SPACE_C
			continue
		var cur := float(room_c.get(i, CABIN_C if supplied.has(i) else DEPRESSURIZED_C))
		var target := CABIN_C if supplied.has(i) else DEPRESSURIZED_C
		target += (_heat_bonus(i) + float(rooms.room_fire_count.get(i, 0)) * fire_per) * heat_per
		target += _conduction_delta(i, cur, share, vent_share, max_cond)
		target -= float(rooms.room_exposure.get(i, 0.0)) * ext_cool
		# 上界不设硬性天花板：温度由热源档数、火势产热与破舱失温自然决定。
		targets[i] = maxf(target, min_c)
	for i in targets.keys():
		var cur := float(room_c.get(i, targets[i]))
		var to := float(targets[i])
		if is_equal_approx(cur, to):
			room_c[i] = to
			continue
		var rate := breach_rate if bool(rooms.room_breached.get(i, false)) else (HEAT_RATE if to > cur else COOL_RATE)
		room_c[i] = move_toward(cur, to, rate * delta)


## 舱内结构的热源档数之和；只按 origin 格计一次，避免多格结构重复累加。
func _heat_bonus(room_index: int) -> float:
	var total := 0.0
	if rooms == null or rooms.grid == null or rooms.grid.db == null:
		return total
	var db := rooms.grid.db
	var seen: Dictionary = {}
	for cell in rooms.rooms[room_index]["cells"]:
		var origin := rooms.grid.structure_origin(cell as Vector2i)
		if origin.x < 0 or seen.has(origin):
			continue
		seen[origin] = true
		var name := rooms.grid.structure_name_at(origin)
		if name.is_empty():
			continue
		var def := db.get_def(name)
		if def != null:
			total += float(def.get_field("heatOutput", 0.0))
	return total


## 与所有邻接舱的平均温差 × conduct × 传导比例，夹在 ±max_cond。
## 通风孔连接（vent=true）换用 ventShare，代表「不算墙体、单独快速均温」。
func _conduction_delta(room_index: int, cur: float, share: float,
		vent_share: float, max_cond: float) -> float:
	if rooms == null:
		return 0.0
	var sum := 0.0
	var count := 0
	for link in rooms.room_links:
		var other := -1
		if int(link["a"]) == room_index:
			other = int(link["b"])
		elif int(link["b"]) == room_index:
			other = int(link["a"])
		else:
			continue
		var link_share := vent_share if bool(link.get("vent", false)) else share
		var other_c := float(room_c.get(other, CABIN_C))
		sum += (other_c - cur) * float(link["conduct"]) * link_share
		count += 1
	if count == 0:
		return 0.0
	return clampf(sum / float(count), -max_cond, max_cond)


func thermal_rules() -> Dictionary:
	if rooms == null or rooms.grid == null or rooms.grid.db == null:
		return {}
	var def := rooms.grid.db.get_def("ThermalRules")
	if def == null:
		return {}
	var out := {}
	for key in ["heatPerSource", "conductionShare", "ventShare", "doubleWallFactor",
			"exteriorCoolPerWall", "maxConductionC", "minC",
			"ignitionDamagePerSec", "fireHeatPerStructure", "breachCoolRate",
			"ignitionChancePerDegree", "ignitionChanceMax"]:
		out[key] = def.get_field(key, 0.0)
	return out


## 该舱当前温度（°C）；缺条目时按供氧状态取基准值。
## 概率式点燃逐建筑比较用，不再有全局 hot_rooms 阈值判定。
func room_temperature(index: int) -> float:
	if room_c.has(index):
		return float(room_c[index])
	return CABIN_C if oxygen_rooms.has(index) else DEPRESSURIZED_C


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
