## Ring Cosmo · 管线层切换菜单（M3，占位 UI）
## M4 的面板体系会替换这里；现在只负责让隐藏管线层可见。
extends Control
class_name PipeMenu

signal layer_toggled(visible_layer: bool)

var button: Button = null


func _ready() -> void:
	button = get_node_or_null("ToggleButton") as Button
	if button != null:
		button.pressed.connect(_on_toggle)


func _on_toggle() -> void:
	var show_layer := button != null and button.button_pressed
	if button != null:
		button.text = "管线层：显示" if show_layer else "管线层：隐藏"
	layer_toggled.emit(show_layer)
