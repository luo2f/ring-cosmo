## RingCosmo · 开发工具：按参数截图后退出
## 用法：godot --path . res://scenes/pawn_preview.tscn -- --shot out.png --shot-delay 1.5
## 可选 --tab crew：截图前先切到指定底栏页签（对 game.tscn 有效）。
## 可选 --click x,y：截图前在该窗口坐标点一次左键（验证点击链路）。
## 可选 --probe：截图前打印相机与选中状态（验证选中 / 居中是否生效）。
## 可选 --key Tab：截图前按一次该键（验证快捷键链路）。
## 可选 --move x,y：截图前把鼠标注入到该窗口坐标并停留（验证悬停提示）。
## 可选 --drag x1,y1,x2,y2：按住左键拖过这条线再松开（验证框选）。
## 可选 --rclick x,y：在该窗口坐标点一次右键（验证批量下令）。
## 不给 --shot 时本节点不做任何事（可以安全挂成 autoload）。
extends Node


## GUI 点击按悬停控件路由：先发一次鼠标移动，否则点击会穿透到世界层。
func _hover_at(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	mm.relative = Vector2.ZERO
	Input.parse_input_event(mm)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shot_path := ""
	var tab := ""
	var click := Vector2(-1.0, -1.0)
	var click2 := Vector2(-1.0, -1.0)
	var click3 := Vector2(-1.0, -1.0)
	var move := Vector2(-1.0, -1.0)
	var rclick := Vector2(-1.0, -1.0)
	var drag_from := Vector2(-1.0, -1.0)
	var drag_to := Vector2(-1.0, -1.0)
	var probe := false
	var key_name := ""
	var delay := 1.5
	for i in range(args.size()):
		if args[i] == "--shot" and i + 1 < args.size():
			shot_path = args[i + 1]
		elif args[i] == "--tab" and i + 1 < args.size():
			tab = args[i + 1]
		elif args[i] == "--probe":
			probe = true
		elif args[i] == "--key" and i + 1 < args.size():
			key_name = args[i + 1]
		elif args[i] == "--click" and i + 1 < args.size():
			var parts := String(args[i + 1]).split(",")
			if parts.size() == 2:
				click = Vector2(float(parts[0]), float(parts[1]))
		elif args[i] == "--click2" and i + 1 < args.size():
			var parts2 := String(args[i + 1]).split(",")
			if parts2.size() == 2:
				click2 = Vector2(float(parts2[0]), float(parts2[1]))
		elif args[i] == "--click3" and i + 1 < args.size():
			var parts3 := String(args[i + 1]).split(",")
			if parts3.size() == 2:
				click3 = Vector2(float(parts3[0]), float(parts3[1]))
		elif args[i] == "--rclick" and i + 1 < args.size():
			var rp := String(args[i + 1]).split(",")
			if rp.size() == 2:
				rclick = Vector2(float(rp[0]), float(rp[1]))
		elif args[i] == "--drag" and i + 1 < args.size():
			var dp := String(args[i + 1]).split(",")
			if dp.size() == 4:
				drag_from = Vector2(float(dp[0]), float(dp[1]))
				drag_to = Vector2(float(dp[2]), float(dp[3]))
		elif args[i] == "--move" and i + 1 < args.size():
			var mp := String(args[i + 1]).split(",")
			if mp.size() == 2:
				move = Vector2(float(mp[0]), float(mp[1]))
		elif args[i] == "--shot-delay" and i + 1 < args.size():
			delay = maxf(0.1, float(args[i + 1]))
	if shot_path.is_empty():
		return
	# autoload 的 _ready 早于场景就绪：等 current_scene 落地再切页签
	await get_tree().process_frame
	await get_tree().process_frame
	if not tab.is_empty():
		var scene := get_tree().current_scene
		if scene != null and scene.has_method("_apply_tab"):
			scene.call("_apply_tab", tab)
		else:
			print("[Shot] 未找到 _apply_tab：", scene)
	if drag_from.x >= 0.0:
		await get_tree().create_timer(0.3).timeout
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = drag_from
		down.global_position = drag_from
		Input.parse_input_event(down)
		await get_tree().process_frame
		var steps := 6
		for i in range(1, steps + 1):
			var p := drag_from.lerp(drag_to, float(i) / float(steps))
			var mm := InputEventMouseMotion.new()
			mm.position = p
			mm.global_position = p
			mm.relative = Vector2(2.0, 2.0)
			Input.parse_input_event(mm)
			await get_tree().process_frame
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = drag_to
		up.global_position = drag_to
		Input.parse_input_event(up)
		await get_tree().process_frame
	if rclick.x >= 0.0:
		await get_tree().create_timer(0.3).timeout
		_hover_at(rclick)
		await get_tree().process_frame
		for pressed in [true, false]:
			var rev := InputEventMouseButton.new()
			rev.button_index = MOUSE_BUTTON_RIGHT
			rev.pressed = pressed
			rev.position = rclick
			rev.global_position = rclick
			Input.parse_input_event(rev)
			await get_tree().process_frame
	if click.x >= 0.0:
		await get_tree().create_timer(0.3).timeout
		_hover_at(click)
		await get_tree().process_frame
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = pressed
			ev.position = click
			ev.global_position = click
			Input.parse_input_event(ev)
			await get_tree().process_frame
	if click2.x >= 0.0:
		await get_tree().create_timer(0.6).timeout
		_hover_at(click2)
		await get_tree().process_frame
		for pressed in [true, false]:
			var ev2 := InputEventMouseButton.new()
			ev2.button_index = MOUSE_BUTTON_LEFT
			ev2.pressed = pressed
			ev2.position = click2
			ev2.global_position = click2
			Input.parse_input_event(ev2)
			await get_tree().process_frame
	if move.x >= 0.0:
		await get_tree().create_timer(0.2).timeout
		for step in range(4):
			var mev := InputEventMouseMotion.new()
			mev.position = move
			mev.global_position = move
			mev.relative = Vector2(1.0, 1.0)
			Input.parse_input_event(mev)
			await get_tree().process_frame
		await get_tree().create_timer(0.6).timeout
	if not key_name.is_empty():
		await get_tree().create_timer(0.3).timeout
		var code := OS.find_keycode_from_string(key_name)
		if code != KEY_NONE:
			for pressed in [true, false]:
				var kev := InputEventKey.new()
				kev.keycode = code
				kev.physical_keycode = code
				kev.pressed = pressed
				Input.parse_input_event(kev)
				await get_tree().process_frame
		else:
			print("[Shot] 无法识别的键：", key_name)
	if click3.x >= 0.0:
		await get_tree().create_timer(1.2).timeout
		_hover_at(click3)
		await get_tree().process_frame
		for pressed in [true, false]:
			var ev3 := InputEventMouseButton.new()
			ev3.button_index = MOUSE_BUTTON_LEFT
			ev3.pressed = pressed
			ev3.position = click3
			ev3.global_position = click3
			Input.parse_input_event(ev3)
			await get_tree().process_frame
	await get_tree().create_timer(delay).timeout
	if probe:
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if scene != null:
			var cam = scene.get("camera")
			var sel = scene.get("select_view")
			if cam != null:
				print("[Probe] camera=", cam.position, " follow=", cam.follow_position)
			if sel != null:
				print("[Probe] selected=", sel.selected_pawns.size(), " focus=", sel.focus)
				for subject in sel.selected_pawns:
					var p = subject
					if p != null:
						var goal := Vector2i(-1, -1)
						if p.path.size() > 0:
							goal = p.path[p.path.size() - 1]
						print("[Probe]   pawn=", p.label(), " cell=", p.cell,
							" hold=", p.command_hold, " path=", p.path.size(),
							" goal=", goal, " task=", p.current_task)
			var ip = scene.get("info_panel")
			if ip != null:
				var t = ip.get("_title")
				var b = ip.get("_body")
				var cb = ip.get("_action_bar")
				if t != null:
					print("[Probe] info_title=", t.text)
				if b != null:
					print("[Probe] info_body=", str(b.text).replace("\n", " / "))
				if cb != null:
					print("[Probe] action_bar=", cb.position, " size=", cb.size,
						" visible=", cb.visible)
			var cp = scene.get("crew_panel")
			if cp != null:
				print("[Probe] crew_panel=", cp.position, " size=", cp.size,
					" visible=", cp.visible)
			var tip = scene.get("tooltip")
			if tip != null:
				print("[Probe] tooltip=", tip.position, " size=", tip.size,
					" visible=", tip.visible)
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(shot_path)
	print("[Shot] %s %s %s" % [shot_path, str(image.get_size()), "OK" if err == OK else "FAIL"])
	get_tree().quit(0 if err == OK else 1)
