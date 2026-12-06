## Ring Cosmo · 固定炮塔（M4 简化版）
## 一座炮塔手动开火，WeaponDef.recoil 通过 ShipBody.apply_impulse 作用于船体产生力矩。
## 开炮程序 / 联动射击 / 多炮塔 / 敌舰战斗是范围禁区，不做。
extends RefCounted
class_name Turret

var db: DefDatabase = null
var body: ShipBody = null
var cooldown: float = 0.0
const FIRE_INTERVAL: float = 0.5


func configure(database: DefDatabase, ship_body: ShipBody) -> void:
	db = database
	body = ship_body


func fire(at_world: Vector2, direction: Vector2, delta: float) -> Dictionary:
	cooldown = maxf(0.0, cooldown - delta)
	if cooldown > 0.0:
		return {"fired": false, "reason": "冷却中"}
	if db == null or body == null:
		return {"fired": false, "reason": "未配置"}
	var weapon := db.get_def("ServiceRifle")
	if weapon == null:
		return {"fired": false, "reason": "缺少 WeaponDef"}
	var damage := float(weapon.get_field("damage", 10.0))
	var recoil := float(weapon.get_field("recoil", 0.0))
	var aim := direction.normalized()
	body.apply_impulse(-aim * recoil * 20.0, at_world)
	cooldown = FIRE_INTERVAL
	return {"fired": true, "damage": damage, "recoil": recoil}
