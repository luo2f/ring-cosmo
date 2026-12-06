## Ring Cosmo · 通用占位面板（M4）
## M4 的指令/压力/烹饪/物流面板共用这一个占位壳；正式 UI 在 M5 之后替换。
extends Panel
class_name DemoPanel


func set_text(value: String) -> void:
	var label := get_node_or_null("Text") as Label
	if label != null:
		label.text = value
