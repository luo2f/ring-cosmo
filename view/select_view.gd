## Ring Cosmo · 选择与指令（交互占位）
## 左键点选（单位 > 设施 > 墙）、长按左键拖动框选单位、右键下令（前往 / 交互）。
## 只做输入与高亮：寻路结果写回 pawn.path，由 game_screen 按 30Hz 步进。
## 文字汇报交给 InfoPanel（它自己读 pawn / focus），本类只发 selection_changed。
## 坐标：本节点挂在 GameScreen 下，鼠标是视口坐标；船体有 position/scale，
## 因此用 _to_local / _to_screen 在「视口」与「船体格坐标」之间换算。
extends Node2D
class_name SelectView

signal selection_changed(pawns: Array, focus: Dictionary)
## 右键点到设施/别的单位：交给 game_screen 弹上下文菜单（抄 RimWorld FloatMenu）。
signal context_requested(cell: Vector2i, kind: String, def_name: String, screen_pos: Vector2)

const DRAG_THRESHOLD := 6.0
## 选中环半径按「屏幕格宽」取比例，船体被放大后不会缩在角色腿里
const RING_FACTOR := 0.55

var grid: FrameGrid = null
var nav: NavGrid = null
var ship: Node2D = null
var pawns: Array = []

var selected_pawns: Array = []
var focus: Dictionary = {}

## 建造模式下置 false：点选/框选/下令全部让位给 BuildGhost
var enabled: bool = true

var _pressing := false
var _dragging := false
var _press := Vector2.ZERO
var _cursor := Vector2.ZERO


func configure(target_grid: FrameGrid, target_nav: NavGrid, ship_node: Node2D, subjects: Array) -> void:
	grid = target_grid
	nav = target_nav
	ship = ship_node
	pawns = subjects
	_emit()


# ---------- 坐标换算 ----------

func _to_local(pos: Vector2) -> Vector2:
	if ship == null:
		return pos
	# ship 的全局变换含平移 / 缩放 / 旋转，交给引擎算，别再手写
	return ship.to_local(pos)


func _to_screen(local: Vector2) -> Vector2:
	if ship == null:
		return local
	return ship.to_global(local)


## 事件坐标是屏幕坐标；摄像机可平移缩放，先反变换到世界坐标
func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


func _cell_at(pos: Vector2) -> Vector2i:
	var local := _to_local(pos)
	return Vector2i(floori(local.x / FrameGrid.CELL_SIZE), floori(local.y / FrameGrid.CELL_SIZE))


func _rect_from(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, b - a).abs()


# ---------- 输入 ----------

func _unhandled_input(event: InputEvent) -> void:
	if grid == null or not enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var world := _screen_to_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressing = true
				_dragging = false
				_press = mb.position
				_cursor = mb.position
			else:
				# 只在「本节点收到过按下」时才结算：在 UI 上按下、拖到世界松开的那次
				# 抬起不该算作点选，否则点面板就会把选中清掉
				if not _pressing:
					return
				var additive := Input.is_key_pressed(KEY_SHIFT)
				if _dragging:
					_select_in_rect(_rect_from(_press, _cursor), additive)
				else:
					_select_at(world, additive)
				_pressing = false
				_dragging = false
				queue_redraw()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			# 右键抬起才下令：按下时可能是拖动视角，拖动会由 CameraRig 吞掉抬起事件
			_issue_order(world, mb.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_cursor = mm.position
		if _pressing and not _dragging and mm.position.distance_to(_press) > DRAG_THRESHOLD:
			_dragging = true
		queue_redraw()


## 选中判定：先按格算（格子站了人就算点到他），没有再看谁的身体离得最近。
## 位置连续后，人正好站在两格中间时点他的头，落格可能是隔壁，按距离兜一次。
func _pawn_at(cell: Vector2i, world: Vector2 = Vector2.ZERO) -> Pawn:
	for subject in pawns:
		var pawn := subject as Pawn
		if pawn != null and pawn.cell == cell:
			return pawn
	if world == Vector2.ZERO:
		return null
	var local := _to_local(world)
	var best: Pawn = null
	var best_dist := FrameGrid.CELL_SIZE * 0.62
	for subject in pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		var center := (pawn.pos + Vector2(0.5, 0.5)) * FrameGrid.CELL_SIZE
		var d := local.distance_to(center)
		if d < best_dist:
			best_dist = d
			best = pawn
	return best


# ---------- 选中 ----------

## 外部（顶部头像条）直接选中某 Pawn：单选，重置 focus。
func select_pawn(pawn: Pawn) -> void:
	if pawn == null:
		return
	selected_pawns = [pawn]
	focus = {"kind": "pawn", "pawn": pawn, "cell": pawn.cell}
	_emit()
	queue_redraw()


## additive = 按住 Shift：单位是增删单个人，其它目标仍是单选（加选只对单位有意义）。
func _select_at(pos: Vector2, additive: bool = false) -> void:
	var cell := _cell_at(pos)
	# 优先级：单位 > 设施 > 墙 > 地面
	var pawn := _pawn_at(cell, pos)
	var struct_name := grid.structure_name_at(cell)
	if pawn != null and additive:
		if selected_pawns.has(pawn):
			selected_pawns.erase(pawn)
		else:
			selected_pawns.append(pawn)
		if selected_pawns.is_empty():
			focus = {}
		else:
			focus = {"kind": "pawn", "pawn": selected_pawns[0], "cell": selected_pawns[0].cell}
	elif pawn != null:
		selected_pawns = [pawn]
		focus = {"kind": "pawn", "pawn": pawn, "cell": pawn.cell}
	elif not struct_name.is_empty():
		selected_pawns = []
		focus = {"kind": "structure", "cell": grid.structure_origin(cell), "def": struct_name}
	elif not str(grid.get_cell(cell).get("wall", "")).is_empty():
		selected_pawns = []
		focus = {"kind": "wall", "cell": cell, "def": str(grid.get_cell(cell)["wall"])}
	else:
		selected_pawns = []
		focus = {"kind": "floor", "cell": cell, "def": str(grid.get_cell(cell).get("floor", ""))}
	_emit()
	queue_redraw()


func _select_in_rect(screen_rect: Rect2, additive: bool = false) -> void:
	var a := _to_local(_screen_to_world(screen_rect.position))
	var b := _to_local(_screen_to_world(screen_rect.end))
	var box := Rect2(a, b - a).abs()
	if not additive:
		selected_pawns.clear()
	for subject in pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		var center := (pawn.pos + Vector2(0.5, 0.5)) * FrameGrid.CELL_SIZE
		if box.has_point(center) and not selected_pawns.has(pawn):
			selected_pawns.append(pawn)
	if selected_pawns.is_empty():
		focus = {}
	else:
		focus = {"kind": "pawn", "pawn": selected_pawns[0], "cell": selected_pawns[0].cell}
	_emit()
	queue_redraw()


# ---------- 下令 ----------

func _issue_order(pos: Vector2, screen_pos: Vector2) -> void:
	if selected_pawns.is_empty():
		return
	var cell := _cell_at(pos)
	var struct_name := grid.structure_name_at(cell)
	var target_pawn := _pawn_at(cell, pos)
	if not struct_name.is_empty():
		# 设施：弹上下文菜单（前往交互 / 拆除），不自作决定
		context_requested.emit(grid.structure_origin(cell), "structure", struct_name, screen_pos)
	elif target_pawn != null and not selected_pawns.has(target_pawn):
		context_requested.emit(target_pawn.cell, "pawn", target_pawn.def_name, screen_pos)
	else:
		_move_selected_to(cell, "move")
	_emit()


## 多人移动：一人一格，按各人当前位置就近分配，避免全员叠进同一格。
## 目标格周围取不到可站格（全被墙/设施占住）时退回「都指向目标格」，由寻路决定停哪。
func _move_selected_to(target_cell: Vector2i, task: String) -> void:
	var movers: Array[Pawn] = []
	for subject in selected_pawns:
		var pawn := subject as Pawn
		if pawn != null:
			movers.append(pawn)
	if movers.is_empty():
		return
	var spots := _spots_around(target_cell, movers.size())
	if spots.is_empty():
		for pawn in movers:
			_walk_to(pawn, target_cell, task)
		return
	var taken := {}
	for pawn in movers:
		var best := -1
		var best_dist := 1 << 30
		for i in range(spots.size()):
			if taken.has(i):
				continue
			var d := absi(spots[i].x - pawn.cell.x) + absi(spots[i].y - pawn.cell.y)
			if d < best_dist:
				best_dist = d
				best = i
		if best < 0:
			continue
		taken[best] = true
		_walk_to(pawn, spots[best], task)


func _walk_to(pawn: Pawn, cell: Vector2i, task: String) -> void:
	var path := nav.get_path(pawn.cell, cell)
	if path.is_empty() and pawn.cell != cell:
		return
	pawn.path = path
	pawn.current_task = task
	pawn.behavior_state = "move"


## 目标格周围的可站格，按到目标中心的曼哈顿距离由近到远。
## 逐圈扩大重扫，够数即停；设施按 footprint 取外圈，不把人塞进设备占地。
func _spots_around(target_cell: Vector2i, count: int) -> Array[Vector2i]:
	var spots: Array[Vector2i] = []
	if grid == null or count <= 0:
		return spots
	var footprint := Vector2i.ONE
	if not grid.structure_name_at(target_cell).is_empty():
		footprint = grid.get_cell(target_cell).get("structure_size", Vector2i.ONE)
	var radius := 0
	while spots.size() < count and radius <= 8:
		var cands: Array[Vector2i] = []
		for y in range(-radius, footprint.y + radius):
			for x in range(-radius, footprint.x + radius):
				var c := target_cell + Vector2i(x, y)
				if not grid.in_bounds(c) or not grid.is_walkable(c):
					continue
				cands.append(c)
		cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _spot_cost(a, target_cell, footprint) < _spot_cost(b, target_cell, footprint))
		for c in cands:
			if spots.size() >= count:
				break
			if not spots.has(c):
				spots.append(c)
		radius += 1
	return spots


func _spot_cost(cell: Vector2i, target_cell: Vector2i, footprint: Vector2i) -> int:
	var cx := float(target_cell.x) + float(footprint.x) * 0.5
	var cy := float(target_cell.y) + float(footprint.y) * 0.5
	return int(absf(float(cell.x) + 0.5 - cx) + absf(float(cell.y) + 0.5 - cy))



## 外部（上下文菜单）调用：去使用某设施（走到旁边 → 到站自动开始使用）。
func order_use(target_cell: Vector2i, def_name: String) -> void:
	for subject in selected_pawns:
		var pawn := subject as Pawn
		NeedSeeker.assign(pawn, grid, nav, grid.db, def_name, target_cell)
	_emit()


func order_interact(target_cell: Vector2i, label: String) -> void:
	_move_selected_to(target_cell, "interact:" + label)


## 命令待命：停止一切自动行为，原地朝正面，只做玩家显式派下的任务。
## 建造任务的释放由 game_screen 侧做（队列持有 job），此处只清 Pawn 自身状态。
func set_command_hold(on: bool) -> void:
	for subject in selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		pawn.command_hold = on
		pawn.command_task = ""
		if not on:
			continue
		NeedSeeker.release(pawn)
		pawn.path.clear()
		pawn.current_task = ""
		pawn.scheduled_sleep = false
		pawn.idle_kind = ""
		pawn.speed_scale = 1.0
		pawn.behavior_state = "idle"
	_emit()


## 取消选中乘员当前工作：清任务/路径/设施使用/作息/闲置，回 idle。
## 建造任务由 game_screen 侧释放（建造队列持有 job），此处只清 Pawn 状态。
func order_cancel() -> void:
	for subject in selected_pawns:
		var pawn := subject as Pawn
		if pawn == null:
			continue
		NeedSeeker.release(pawn)
		pawn.path.clear()
		pawn.scheduled_sleep = false
		pawn.idle_kind = ""
		pawn.speed_scale = 1.0
		pawn.commanded_task = ""
		pawn.command_discount = 1.0
		pawn.behavior_state = "idle"
	_emit()


# ---------- 汇报 ----------

func _emit() -> void:
	selection_changed.emit(selected_pawns, focus)


# ---------- 绘制 ----------

func _draw() -> void:
	# 本节点在世界层，_draw 里的坐标就是世界坐标，屏幕坐标要换算
	if _dragging:
		var box := _rect_from(_screen_to_world(_press), _screen_to_world(_cursor))
		draw_rect(box, Color(0.45, 0.78, 1.0, 0.18), true)
		draw_rect(box, Color(0.60, 0.87, 1.0, 0.95), false, 1.5)
	var ship_scale := ship.scale.x if ship != null else 1.0
	for subject in selected_pawns:
		var pawn := subject as Pawn
		var center := _to_screen((pawn.pos + Vector2(0.5, 0.5)) * FrameGrid.CELL_SIZE)
		draw_arc(center, FrameGrid.CELL_SIZE * ship_scale * RING_FACTOR, 0.0, TAU, 32,
			Color(0.45, 0.92, 1.0, 0.95), 2.5)
	var kind := str(focus.get("kind", ""))
	if kind == "structure" or kind == "wall":
		var cell: Vector2i = focus["cell"]
		var footprint := Vector2i.ONE
		if kind == "structure":
			footprint = grid.get_cell(cell).get("structure_size", Vector2i.ONE)
		var tl := _to_screen(Vector2(cell) * FrameGrid.CELL_SIZE)
		var br := _to_screen(Vector2(cell + footprint) * FrameGrid.CELL_SIZE)
		draw_rect(Rect2(tl, br - tl), Color(1.0, 0.86, 0.35, 0.95), false, 2.0)
