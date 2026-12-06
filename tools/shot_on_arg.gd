## RingCosmo · 开发工具：按参数截图后退出
## 用法：godot --path . res://scenes/pawn_preview.tscn -- --shot out.png --shot-delay 1.5
## 不给 --shot 时本节点不做任何事（可以安全挂成 autoload）。
extends Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shot_path := ""
	var delay := 1.5
	for i in range(args.size()):
		if args[i] == "--shot" and i + 1 < args.size():
			shot_path = args[i + 1]
		elif args[i] == "--shot-delay" and i + 1 < args.size():
			delay = maxf(0.1, float(args[i + 1]))
	if shot_path.is_empty():
		return
	await get_tree().create_timer(delay).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(shot_path)
	print("[Shot] %s %s %s" % [shot_path, str(image.get_size()), "OK" if err == OK else "FAIL"])
	get_tree().quit(0 if err == OK else 1)
