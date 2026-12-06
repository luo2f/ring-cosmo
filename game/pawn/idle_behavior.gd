## Ring Cosmo · 闲置行为（M3）
## 没命令、需求也不缺时，人不当木桩：小憩 / 散步 / 发呆三种，随机挑一种过几秒。
## 散步按用户定的「正常行走的 0.5 倍」，走几格换个目标，直到计时结束。
## 娱乐设施（待定）：只要 Def 里出现带 restoreNeeds.Joy 的设施，find_recreation 就会把它派进来，
## 现在没有 Joy 需求也没有对应设施，这条分支空转，不改代码即可生效。
## 红线：纯数据 RefCounted，只写 Pawn 的 idle_kind / idle_left / speed_scale / path，不碰 Node。
class_name IdleBehavior
extends RefCounted

## 三种闲置的权重（数字本身就是占比，合计 1.0）
const WEIGHT_WANDER := 0.60
const WEIGHT_NAP := 0.25
const WEIGHT_LOITER := 0.15

## 散步速度倍率：用户定的「正常行走的 0.5 倍」
const WANDER_SPEED_SCALE := 0.5
## 单次闲置时长（秒，随机区间）
const WANDER_SECONDS := Vector2(6.0, 14.0)
const NAP_SECONDS := Vector2(4.0, 9.0)
const LOITER_SECONDS := Vector2(2.0, 5.0)
## 散步目标与当前位置的曼哈顿距离（格）：太近看着像原地挪，太远像巡逻
const WANDER_MIN_DIST := 3
const WANDER_MAX_DIST := 8
## 每次挑目标最多试几条路径（整图遍历打乱太浪费，抽到能走通就停）
const WANDER_TRIES := 8

## 闲置种类常量：写进 pawn.idle_kind
const KIND_NONE := ""
const KIND_WANDER := "wander"
const KIND_NAP := "nap"
const KIND_LOITER := "loiter"
const KIND_RECREATION := "recreation"


## 推进一 tick：没有进行中的闲置就挑一种开始，正在进行的就倒计时 / 换散步目标。
## 返回当前种类（空串 = 这一 tick 没在闲置）。
static func tick(pawn: Pawn, seconds: float, grid: FrameGrid, nav: NavGrid,
		db: DefDatabase, rng: RandomNumberGenerator) -> String:
	if pawn == null or grid == null or nav == null:
		return KIND_NONE
	if pawn.idle_kind == KIND_NONE:
		_begin(pawn, grid, nav, db, rng)
	# 娱乐设施派工：走路与使用都交给 NeedSeeker，这里只等它收工
	if pawn.idle_kind == KIND_RECREATION:
		pawn.idle_left -= seconds
		# use_def 被清空 = 玩完了 / 设施没了
		if pawn.idle_left <= 0.0 or pawn.use_def.is_empty():
			stop(pawn)
			return KIND_NONE
		return pawn.idle_kind

	pawn.idle_left -= seconds
	if pawn.idle_left <= 0.0:
		stop(pawn)
		return KIND_NONE
	if pawn.idle_kind == KIND_WANDER and pawn.path.is_empty():
		# 走到一个目标了还想散步：再挑一个；全图都没得走就收工发呆
		if not _pick_wander_path(pawn, nav, rng):
			stop(pawn)
			return KIND_NONE
	return pawn.idle_kind


## 结束闲置并复位速度与状态（被下令 / 去满足需求 / 到点都要调）。
static func stop(pawn: Pawn) -> void:
	if pawn == null:
		return
	pawn.idle_kind = KIND_NONE
	pawn.idle_left = 0.0
	pawn.speed_scale = 1.0
	if pawn.behavior_state == KIND_WANDER or pawn.behavior_state == KIND_NAP \
			or pawn.behavior_state == KIND_LOITER:
		pawn.behavior_state = "idle"


## 娱乐设施（待定）：Def 里带 restoreNeeds.Joy 的设施即娱乐设施。
## 现在没有 Joy 需求，find_facility 必然返回空；补 Def 后自动生效。
static func find_recreation(pawn: Pawn, grid: FrameGrid, db: DefDatabase) -> Dictionary:
	if db == null:
		return {}
	return NeedSeeker.find_facility(pawn, grid, db, "Joy")


static func _begin(pawn: Pawn, grid: FrameGrid, nav: NavGrid,
		db: DefDatabase, rng: RandomNumberGenerator) -> void:
	# 娱乐设施优先：有得玩就去玩（Def 没配 Joy 时直接跳过）
	var fun := find_recreation(pawn, grid, db)
	if not fun.is_empty():
		if NeedSeeker.assign(pawn, grid, nav, db, str(fun["def_name"]), fun["cell"]):
			pawn.idle_kind = KIND_RECREATION
			pawn.idle_left = float(db.get_def(str(fun["def_name"])).get_field("useFor", 4.0))
			return

	var roll := rng.randf()
	if roll < WEIGHT_WANDER and _pick_wander_path(pawn, nav, rng):
		pawn.idle_kind = KIND_WANDER
		pawn.idle_left = rng.randf_range(WANDER_SECONDS.x, WANDER_SECONDS.y)
		pawn.speed_scale = WANDER_SPEED_SCALE
		pawn.behavior_state = KIND_WANDER
		return
	if roll < WEIGHT_WANDER + WEIGHT_NAP:
		pawn.idle_kind = KIND_NAP
		pawn.idle_left = rng.randf_range(NAP_SECONDS.x, NAP_SECONDS.y)
		pawn.speed_scale = 1.0
		pawn.behavior_state = KIND_NAP
		return
	pawn.idle_kind = KIND_LOITER
	pawn.idle_left = rng.randf_range(LOITER_SECONDS.x, LOITER_SECONDS.y)
	pawn.speed_scale = 1.0
	pawn.behavior_state = KIND_LOITER


## 随机挑一个「不太近也不太远」的可走格并写路径。返回是否挑到。
static func _pick_wander_path(pawn: Pawn, nav: NavGrid, rng: RandomNumberGenerator) -> bool:
	if nav == null or nav.astar == null:
		return false
	var pool: Array[Vector2i] = []
	for key in nav.points.keys():
		var cell: Vector2i = key
		var dist := absi(cell.x - pawn.cell.x) + absi(cell.y - pawn.cell.y)
		if dist >= WANDER_MIN_DIST and dist <= WANDER_MAX_DIST:
			pool.append(cell)
	if pool.is_empty():
		return false
	for i in range(mini(WANDER_TRIES, pool.size())):
		var target := pool[rng.randi_range(0, pool.size() - 1)]
		var path := nav.get_path(pawn.cell, target)
		if path.is_empty():
			continue
		pawn.path = path
		return true
	return false
