## 对拍脚本：把 GDScript 的基架选块 / 管线选块结果打印出来，
## 供与 tools/autotile.py 的 select_frame_tile / select_pipe_tile 逐条 diff。
## 用法：godot --headless --path . --script res://tools/parity_check.gd
extends SceneTree
class_name ParityCheck

## 构造 3x3 假网格，中心格四邻/四角按 mask 置位，调线上真正在用的选块函数。
func _tile_for(obits: int, dbits: int) -> String:
	var grid := FrameGrid.new(Vector2i(3, 3), null)
	grid.set_frame(Vector2i(1, 1))
	# 位序与 autotile.py 一致：N,E,S,W 与 NE,SE,SW,NW
	var ortho := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var diag := [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
	for i in range(4):
		if obits & (1 << i):
			grid.set_frame(Vector2i(1, 1) + ortho[i])
		if dbits & (1 << i):
			grid.set_frame(Vector2i(1, 1) + diag[i])
	var view := ShipView.new()
	view.grid = grid
	return view._frame_tile_name(Vector2i(1, 1))


func _init() -> void:
	for obits in range(16):
		for dbits in range(16):
			print("FRAME %d %d %s" % [obits, dbits, _tile_for(obits, dbits)])

	var view := PipeView.new()
	var order: Array[String] = ["N", "E", "S", "W"]
	for mask in range(1, 16):
		var dirs: Array[String] = []
		for i in range(4):
			if mask & (1 << i):
				dirs.append(order[i])
		var pick := view._select_pipe_tile(dirs)
		if pick.is_empty():
			print("PIPE %d - -" % mask)
		else:
			print("PIPE %d %s %d" % [mask, pick[0], int(pick[1])])
	quit()
