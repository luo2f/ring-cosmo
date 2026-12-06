## Ring Cosmo · 设施名标签（世界层）
## 位置与船同坐标系（ship.to_global），船平移/旋转、相机缩放都天然正确。
## 已知限制：跟随飞船模式下相机随船旋转，标签文字会跟着世界一起倾斜
## （draw_set_transform + draw_string_outline 在当前版本画不出来，留待后续换做法）。
## 只读 FrameGrid，不写数据。
extends Node2D
class_name StructureLabels

const BASE_FONT_SIZE := 12
const MIN_FONT_SIZE := 9
const BOX_INSET := 0.14      # 与 ShipView 的设施框内缩保持一致
const LABEL_FILL := Color(0.97, 0.96, 0.90, 1.0)
const LABEL_OUTLINE := Color(0.02, 0.02, 0.03, 0.92)

var grid: FrameGrid = null
var db: DefDatabase = null
var ship: Node2D = null
var ui_font: Font = null


func configure(target_grid: FrameGrid, database: DefDatabase, ship_node: Node2D, font: Font) -> void:
	grid = target_grid
	db = database
	ship = ship_node
	ui_font = font
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	if grid == null or ship == null:
		return
	var font: Font = ui_font if ui_font != null else ThemeDB.fallback_font
	if font == null:
		return
	for at in grid.cells.keys():
		var cell: Dictionary = grid.cells[at]
		if str(cell["structure"]).is_empty():
			continue
		var footprint: Vector2i = cell.get("structure_size", Vector2i.ONE)
		var center := ship.to_global((Vector2(at) + Vector2(footprint) * 0.5) * FrameGrid.CELL_SIZE)
		var half := Vector2(footprint) * FrameGrid.CELL_SIZE * 0.5
		var box := Rect2(center - half, half * 2.0).grow(-half.x * BOX_INSET)
		_draw_label(font, box, Loc.def_label(str(cell["structure"]), db))


func _draw_label(font: Font, box: Rect2, text: String) -> void:
	if text.is_empty():
		return
	var size := BASE_FONT_SIZE
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# 1 格设施框很窄，别把字压到看不清：允许略溢出，最小 9
	var limit := maxf(box.size.x - 2.0, 36.0)
	if width > limit and width > 0.0:
		size = maxi(MIN_FONT_SIZE, int(size * limit / width))
		width = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := Vector2(box.get_center().x - width * 0.5, box.get_center().y + size * 0.36)
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, 3, LABEL_OUTLINE)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, LABEL_FILL)
