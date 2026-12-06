## RingCosmo · RimWorld 式主菜单
## 全屏氛围背景 + 上方 Logo + 左侧竖排菜单；半透明深底、hover 高亮。
## 新游戏进入可停留的 scenes/game.tscn；--smoke 直通自检场景。
extends Control
class_name TitleScreen

const GAME_SCENE := "res://scenes/game.tscn"
const SMOKE_SCENE := "res://scenes/main.tscn"

var _transitioning: bool = false
var _toast_timer: float = 0.0


func _ready() -> void:
	_apply_menu_style()
	var menu := get_node_or_null("Menu") as VBoxContainer
	if menu != null:
		for child in menu.get_children():
			if child is Button:
				var button := child as Button
				button.pressed.connect(_on_menu_pressed.bind(button.name))
	var args := OS.get_cmdline_user_args()
	if args.has("--smoke"):
		call_deferred("goto_smoke")
	elif args.has("--enter-game"):
		# 与「新游戏」按钮走同一个回调，headless 直通即验证按钮路径
		call_deferred("_on_menu_pressed", "NewGame")


func _apply_menu_style() -> void:
	var menu := get_node_or_null("Menu") as VBoxContainer
	if menu == null:
		return
	for child in menu.get_children():
		if not (child is Button):
			continue
		var button := child as Button
		var primary := button.name == "NewGame"
		button.add_theme_stylebox_override("normal", _box(
			Color(0.05, 0.07, 0.10, 0.78) if primary else Color(0.04, 0.05, 0.08, 0.70),
			Color(0.52, 0.72, 0.95, 0.95) if primary else Color(0.32, 0.40, 0.50, 0.70)))
		button.add_theme_stylebox_override("hover", _box(
			Color(0.15, 0.24, 0.35, 0.94), Color(0.78, 0.90, 1.0, 1.0)))
		button.add_theme_stylebox_override("pressed", _box(
			Color(0.24, 0.36, 0.50, 0.98), Color(0.92, 0.96, 1.0, 1.0)))
		button.add_theme_stylebox_override("focus", _box(
			Color(0, 0, 0, 0), Color(0.70, 0.84, 1.0, 0.8)))
		button.add_theme_color_override("font_color",
			Color(0.92, 0.95, 1.0) if primary else Color(0.80, 0.85, 0.93))
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_font_size_override("font_size", 20)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(1)
	sb.border_color = border
	sb.content_margin_left = 22
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _on_menu_pressed(button_name: String) -> void:
	match button_name:
		"NewGame":
			start_new_game()
		"Continue", "Load":
			_toast("暂无存档 · Demo 期仅支持新游戏")
		"Options":
			_open_settings()
		"Credits":
			_toast("RingCosmo · 概念验证版")
		"Quit":
			get_tree().quit(0)


## 设置面板：铺满屏幕的 Control，挂在标题场景根上，关掉即释放。
func _open_settings() -> void:
	var existing := get_node_or_null("SettingsPanel")
	if existing != null:
		(existing as SettingsPanel).open_panel()
		return
	var panel := SettingsPanel.new()
	panel.name = "SettingsPanel"
	add_child(panel)
	panel.closed.connect(panel.queue_free)
	panel.open_panel()


func _toast(text: String) -> void:
	var label := get_node_or_null("ToastLabel") as Label
	if label != null:
		label.text = text
		_toast_timer = 3.0


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			var label := get_node_or_null("ToastLabel") as Label
			if label != null:
				label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ENTER:
			start_new_game()
		elif event.keycode == KEY_ESCAPE:
			# 设置面板开着时 Esc 只关面板，不退游戏
			var panel := get_node_or_null("SettingsPanel") as SettingsPanel
			if panel != null and panel.visible:
				panel.close_panel()
				return
			get_tree().quit(0)


func start_game() -> void:
	start_new_game()


func start_new_game() -> void:
	if _transitioning:
		return
	_transitioning = true
	get_tree().call_deferred("change_scene_to_file", GAME_SCENE)


func goto_smoke() -> void:
	if _transitioning:
		return
	_transitioning = true
	get_tree().call_deferred("change_scene_to_file", SMOKE_SCENE)

