## RingCosmo · 开发工具：按参数截图后退出
## 用法：godot --path . res://scenes/pawn_preview.tscn -- --shot out.png --shot-delay 1.5
## 可选 --tab crew：截图前先切到指定底栏页签（对 game.tscn 有效）。
## 可选 --click x,y：截图前在该窗口坐标点一次左键（验证点击链路）。
## 可选 --probe：截图前打印相机与选中状态（验证选中 / 居中是否生效）。
## 可选 --key Tab：截图前按一次该键（验证快捷键链路）。
## 可选 --move x,y：截图前把鼠标注入到该窗口坐标并停留（验证悬停提示）。
## 不给 --shot 时本节点不做任何事（可以安全挂成 autoload）。
extends Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shot_path := ""
	var tab := ""
	var click := Vector2(-1.0, -1.0)
	var move := Vector2(-1.0, -1.0)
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
	if click.x >= 0.0:
		await get_tree().create_timer(0.3).timeout
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = pressed
			ev.position = click
			ev.global_position = click
			Input.parse_input_event(ev)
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
