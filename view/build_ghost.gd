## Ring Cosmo · 建造预览与放置
## 选中设施后：预览贴在鼠标所在格（网格对齐，不跟像素），形状按 StructureShape 逐格绘制，
## 可建造全绿、否则全红；Q/E 左右旋转（凹形也随形状一起转），左键入建造队列，右键或 Esc 取消。
## 坐标：摄像机可平移缩放，事件给的是屏幕坐标，统一用 canvas_transform 反变换成世界坐标。
extends Node2D
class_name BuildGhost

signal requested(def_name: String, cell: Vector2i, rotation: int)
signal demolish_requested(cell: Vector2i)
signal cancelled()

const COLOR_OK := Color(0.36, 1.0, 0.46, 1.0)
const COLOR_NO := Color(1.0, 0.32, 0.30, 1.0)
const FILL_ALPHA := 0.22

var grid: FrameGrid = null
var db: DefDatabase = null
var ship: Node2D = null
var ui_font: Font = null

var def_name: String = ""
var rotation_steps: int = 0
var active: bool = false
## 拆除模式：不带形状，单格命中，左键拆该格
var demolish: bool = false
var hover_cell: Vector2i = Vector2i.ZERO

var _shape: StructureShape = null
var _mouse_pos := Vector2.ZERO       # 世界坐标
var _valid := false


func configure(target_grid: FrameGrid, database: DefDatabase, ship_node: Node2D) -> void:
	grid = target_grid
	db = database
	ship = ship_node
	set_process(false)


## 进入建造模式并选中某设施；def_name 为空表示退出。
func select_def(target: String) -> void:
	def_name = target
	rotation_steps = 0
	demolish = false
	active = not target.is_empty()
	if not active:
		_shape = null
		queue_redraw()
		set_process(false)
		return
	_shape = grid.shape_of(target, 0)
	_mouse_pos = _screen_to_world(get_viewport().get_mouse_position())
	_refresh(_mouse_pos)
	queue_redraw()
	set_process(true)


## 进入拆除模式：单格高亮，左键拆掉该格上最上面一层
func select_demolish() -> void:
	demolish = true
	def_name = ""
	_shape = null
	rotation_steps = 0
	active = true
	_mouse_pos = _screen_to_world(get_viewport().get_mouse_position())
	hover_cell = _cell_at(_mouse_pos)
	_valid = grid != null and grid.has_removable(hover_cell)
	queue_redraw()
	set_process(true)


func stop() -> void:
	active = false
	demolish = false
	def_name = ""
	_shape = null
	queue_redraw()
	set_process(false)


func _process(_delta: float) -> void:
	if active:
		_refresh(_mouse_pos)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion:
		_mouse_pos = _screen_to_world((event as InputEventMouseMotion).position)
		_refresh(_mouse_pos)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_mouse_pos = _screen_to_world(mb.position)
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_refresh(_mouse_pos)
			if _valid:
				if demolish:
					demolish_requested.emit(hover_cell)
					_refresh(_mouse_pos)
				else:
					_place()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and not mb.pressed:
			# 右键按下可能是在拖视角：取消挂在抬起，拖动时 CameraRig 会吞掉抬起事件
			stop()
			cancelled.emit()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			_rotate(-1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_E:
			_rotate(1)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			stop()
			cancelled.emit()
			get_viewport().set_input_as_handled()


# ---------- 坐标 ----------

func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


func _to_screen(local: Vector2) -> Vector2:
	if ship == null:
		return local
	return ship.to_global(local)


func _cell_at(world_pos: Vector2) -> Vector2i:
	if ship == null:
		return Vector2i.ZERO
	var local := ship.to_local(world_pos)
	return Vector2i(floori(local.x / FrameGrid.CELL_SIZE), floori(local.y / FrameGrid.CELL_SIZE))


# ---------- 状态 ----------

func _refresh(world_pos: Vector2) -> void:
	var next := _cell_at(world_pos)
	if demolish:
		var ok := grid != null and grid.has_removable(next)
		if next == hover_cell and ok == _valid:
			return
		hover_cell = next
		_valid = ok
		queue_redraw()
		return
	var layer := _layer_of(def_name)
	var valid := grid != null and _shape != null \
		and grid.can_place_build(next, def_name, rotation_steps, layer)
	if next == hover_cell and valid == _valid:
		return
	hover_cell = next
	_valid = valid
	queue_redraw()


## 建造层：structure / wall / door / frame，缺省按设施本体处理
func _layer_of(target: String) -> String:
	if db == null or target.is_empty():
		return "structure"
	var def := db.get_def(target)
	return str(def.get_field("layer", "structure")) if def != null else "structure"


func _rotate(direction: int) -> void:
	rotation_steps = wrapi(rotation_steps + direction, 0, 4)
	_shape = grid.shape_of(def_name, rotation_steps)
	_refresh(_mouse_pos)


func _place() -> void:
	if grid == null or def_name.is_empty():
		return
	requested.emit(def_name, hover_cell, rotation_steps)
	_refresh(_mouse_pos)


# ---------- 绘制 ----------

func _draw() -> void:
	if not active or grid == null:
		return
	if demolish:
		_draw_demolish()
		return
	if _shape == null:
		return
	var color := COLOR_OK if _valid else COLOR_NO
	var cell_px := FrameGrid.CELL_SIZE * (ship.scale.x if ship != null else 1.0)
	for offset in _shape.cells:
		var at := hover_cell + offset
		var tl := _to_screen(Vector2(at) * FrameGrid.CELL_SIZE)
		var rect := Rect2(tl, Vector2(cell_px, cell_px))
		draw_rect(rect, Color(color.r, color.g, color.b, FILL_ALPHA), true)
		draw_rect(rect, Color(color.r, color.g, color.b, 0.95), false, 2.0)
	var font: Font = ui_font if ui_font != null else ThemeDB.fallback_font
	if font != null and db != null:
		var center_local := (Vector2(hover_cell) + Vector2(_shape.size) * 0.5) * FrameGrid.CELL_SIZE
		var center := _to_screen(center_local)
		var text := Loc.def_label(def_name, db)
		var font_size := 15
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := Vector2(center.x - width * 0.5, center.y + font_size * 0.36)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 4,
			Color(0, 0, 0, 0.85))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


## 拆除模式：单格红框 + 中间写「拆除」；无可拆内容时框变灰
func _draw_demolish() -> void:
	var cell_px := FrameGrid.CELL_SIZE * (ship.scale.x if ship != null else 1.0)
	var tl := _to_screen(Vector2(hover_cell) * FrameGrid.CELL_SIZE)
	var rect := Rect2(tl, Vector2(cell_px, cell_px))
	var color := COLOR_NO if _valid else Color(0.6, 0.6, 0.6, 1.0)
	draw_rect(rect, Color(color.r, color.g, color.b, FILL_ALPHA), true)
	draw_rect(rect, Color(color.r, color.g, color.b, 0.95), false, 2.0)
	var font: Font = ui_font if ui_font != null else ThemeDB.fallback_font
	if font == null:
		return
	var text := "拆除" if _valid else "无"
	var font_size := 15
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var center := rect.get_center()
	var pos := Vector2(center.x - width * 0.5, center.y + font_size * 0.36)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 4,
		Color(0, 0, 0, 0.85))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
