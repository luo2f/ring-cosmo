## Ring Cosmo · 连续位移（M3）
## 一格 = 一米：寻路仍是格子（NavGrid 四方向），但位置是浮点，人在格间连续移动。
## 速度单位 = 米/秒；人类基准 1.4 m/s（自由步行），改 defs/pawns/races.json 的 moveSpeed 即可调速。
## 红线：纯数据 RefCounted，只读写 Pawn 的 pos / cell / path，不碰 Node、不碰视图。
## 为什么不用「每 tick 一格」：30Hz × 1 格 = 30 m/s，脚步与位移完全脱节。
extends RefCounted
class_name Locomotion

## 一格 = 一米。距离、速度、格数换算全靠它，改这里等于改整条链。
const METERS_PER_CELL: float = 1.0
## 缺省速度（米/秒）：RaceDef.baseStats.moveSpeed 缺失时兜底
const DEFAULT_SPEED: float = 1.4
## 单次推进最多消费几格：低帧率或速度被改到离谱时防止一帧穿墙
const MAX_CELLS_PER_STEP: float = 3.0

# ---- 速度参考（文档与平衡用，不参与计算）----
## 慢走 0.8 / 自由步行 1.4 / 赶路 2.0 / 小跑 3.0（米每秒）
const SPEED_WALK: float = 0.8
const SPEED_NORMAL: float = 1.4
const SPEED_HURRY: float = 2.0
const SPEED_JOG: float = 3.0


## 当前移动速度（米/秒）：种族基准 × 状态效果。心情不影响走路，只影响干活。
static func speed(pawn: Pawn, db: DefDatabase = null) -> float:
	if pawn == null:
		return 0.0
	var base := pawn.move_speed
	if base <= 0.0:
		if db != null and pawn.kind_def != null:
			var race := db.get_def(str(pawn.kind_def.get_field("race", "")))
			if race != null:
				base = float(race.get_field("baseStats", {}).get("moveSpeed", DEFAULT_SPEED))
		if base <= 0.0:
			base = DEFAULT_SPEED
	# 装备负重惩罚：statMods.moveSpeed −0.2 记作 ×0.8，逐件累加后夹在 0.2–2.0
	if db != null:
		base *= clampf(1.0 + pawn.gear_mod("moveSpeed", db), 0.2, 2.0)
	var factor := 1.0
	for item in pawn.hediffs:
		var hediff := item as Hediff
		if hediff != null:
			factor *= hediff.efficiency()
	# 闲置散步按 0.5 倍速走，其它情况 speed_scale = 1
	return maxf(0.0, base * factor * maxf(0.0, pawn.speed_scale))


## 推进 seconds 秒。返回本次走过的格数（一格 = 一米时数值即米数），供调用方统计。
## 语义：pos 是唯一真相；cell 只在真正走到格中心时才更新，保持「到达」的严格含义。
static func step(pawn: Pawn, seconds: float, db: DefDatabase = null) -> float:
	if pawn == null or seconds <= 0.0 or pawn.path.is_empty():
		return 0.0
	# 速度是米/秒，pos 的单位是格：米数 ÷ 每格米数才是格数
	var budget := speed(pawn, db) * seconds / METERS_PER_CELL
	var moved := 0.0
	var guard := 0.0
	while budget > 0.0001 and not pawn.path.is_empty() and guard < MAX_CELLS_PER_STEP:
		guard += 1.0
		var next: Vector2i = pawn.path[0]
		var to := Vector2(next)
		var delta := to - pawn.pos
		var dist := delta.length()
		if dist <= 0.01:
			# 已经站在这一格中心（重复格）：吞掉，别停在原地
			pawn.cell = next
			pawn.pos = to
			pawn.path.remove_at(0)
			continue
		if budget >= dist:
			budget -= dist
			moved += dist
			pawn.cell = next
			pawn.pos = to
			pawn.path.remove_at(0)
		else:
			pawn.pos += delta / dist * budget
			moved += budget
			budget = 0.0
	return moved


## 重新规划路径不需要额外处理：pos 是唯一真相，step 每次都朝 path[0] 直线推进，
## 人在格中间换向时走一段斜线（抄近路），不瞬移、不跳格。
## 曾试过把 pos 投影到「当前格→下一格」线段上，横向位移会被吃掉、人横向闪 0.6 格，
## 比斜穿墙角更难看，因此不做投影。


## 立即站到某格中心（传送 / 初始落位 / 预览摆位）。
static func place(pawn: Pawn, cell: Vector2i) -> void:
	if pawn == null:
		return
	pawn.cell = cell
	pawn.pos = Vector2(cell)
