## Ring Cosmo · 设施形状（字符网格）
## 形状用字符行描述：`$` = 占据，其它一律视为空。例（U 形 3x2，缺上中）：
##     $#$
##     $$$
## 解析后归一到左上角 (0,0)，cells 为相对偏移；旋转按 90° 步进重算，凹形同样成立。
## 纯数据 RefCounted，不碰场景树。
extends RefCounted
class_name StructureShape

const FILLED := "$"

var def_name: String = ""
var rows: PackedStringArray = PackedStringArray()
var cells: Array[Vector2i] = []
var size: Vector2i = Vector2i.ONE


static func parse(def_name: String, raw_rows: Array) -> StructureShape:
	var shape := StructureShape.new()
	shape.def_name = def_name
	var lines: Array[String] = []
	for line in raw_rows:
		lines.append(str(line))
	shape.rows = PackedStringArray(lines)
	shape.cells = _collect(shape.rows)
	shape._normalize()
	return shape


## 从缓存字典还原（跳过字符解析）。
static func from_dict(data: Dictionary) -> StructureShape:
	var shape := StructureShape.new()
	shape.def_name = str(data.get("def_name", ""))
	var raw_rows: Array = data.get("rows", [])
	var lines: Array[String] = []
	for line in raw_rows:
		lines.append(str(line))
	shape.rows = PackedStringArray(lines)
	var list: Array = data.get("cells", [])
	var cells: Array[Vector2i] = []
	for pair in list:
		if pair is Array and (pair as Array).size() >= 2:
			cells.append(Vector2i(int((pair as Array)[0]), int((pair as Array)[1])))
	shape.cells = cells
	shape.size = Vector2i(int(data.get("size", [1, 1])[0]), int(data.get("size", [1, 1])[1]))
	if shape.cells.is_empty():
		shape = _fallback(shape.def_name)
	return shape


static func _fallback(def_name: String) -> StructureShape:
	var shape := StructureShape.new()
	shape.def_name = def_name
	shape.rows = PackedStringArray([FILLED])
	shape.cells = [Vector2i.ZERO] as Array[Vector2i]
	shape.size = Vector2i.ONE
	return shape


static func rect(width: int, height: int, def_name: String = "") -> StructureShape:
	var lines: Array[String] = []
	for _y in range(maxi(1, height)):
		lines.append(FILLED.repeat(maxi(1, width)))
	return parse(def_name, lines)


static func _collect(lines: PackedStringArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(lines.size()):
		var line := lines[y]
		for x in range(line.length()):
			if line[x] == FILLED:
				out.append(Vector2i(x, y))
	return out


func _normalize() -> void:
	if cells.is_empty():
		cells = [Vector2i.ZERO] as Array[Vector2i]
	var min_x := cells[0].x
	var min_y := cells[0].y
	var max_x := min_x
	var max_y := min_y
	for c in cells:
		min_x = mini(min_x, c.x)
		min_y = mini(min_y, c.y)
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	var offset := Vector2i(min_x, min_y)
	for i in range(cells.size()):
		cells[i] = cells[i] - offset
	size = Vector2i(max_x - min_x + 1, max_y - min_y + 1)


## 顺时针旋转 90° × steps 后的格子（已归一化），不修改自身。
func rotated_cells(steps: int) -> Array[Vector2i]:
	var turns := wrapi(steps, 0, 4)
	var result: Array[Vector2i] = cells.duplicate()
	var w := size.x
	var h := size.y
	for _i in range(turns):
		var next: Array[Vector2i] = []
		for c in result:
			next.append(Vector2i(h - 1 - c.y, c.x))
		result = next
		var t := w
		w = h
		h = t
	return _normalized(result)


func rotated(steps: int) -> StructureShape:
	if wrapi(steps, 0, 4) == 0:
		return self
	var shape := StructureShape.new()
	shape.def_name = def_name
	shape.rows = rows
	shape.cells = rotated_cells(steps)
	shape.size = _bounds_size(shape.cells)
	return shape


func contains(offset: Vector2i) -> bool:
	for c in cells:
		if c == offset:
			return true
	return false


## 形状的绝对格列表（以 origin 为左上原点）。
func absolute_cells(origin: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		out.append(origin + c)
	return out


func to_dict() -> Dictionary:
	var list: Array = []
	for c in cells:
		list.append([c.x, c.y])
	return {
		"def_name": def_name,
		"rows": Array(rows),
		"cells": list,
		"size": [size.x, size.y],
	}


static func _normalized(list: Array[Vector2i]) -> Array[Vector2i]:
	if list.is_empty():
		return [Vector2i.ZERO] as Array[Vector2i]
	var min_x := list[0].x
	var min_y := list[0].y
	for c in list:
		min_x = mini(min_x, c.x)
		min_y = mini(min_y, c.y)
	var out: Array[Vector2i] = []
	for c in list:
		out.append(c - Vector2i(min_x, min_y))
	return out


static func _bounds_size(list: Array[Vector2i]) -> Vector2i:
	if list.is_empty():
		return Vector2i.ONE
	var max_x := list[0].x
	var max_y := list[0].y
	for c in list:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	return Vector2i(max_x + 1, max_y + 1)
