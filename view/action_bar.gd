## Ring Cosmo · 动作按钮条（左下角状态框右侧）
## 按钮按优先级顺序追加：第 1 个贴状态框，从左向右排满一行后向上换行。
## 容器自身不吃输入（IGNORE），命中交给内部每个 ActionButton。
## 定位由调用方给出：左上角放在状态框右侧、整个条底边与状态框底边对齐。
extends Control
class_name ActionBar

## 任一按钮按下，透出 action_id，由调用方决定做什么
signal action_pressed(action_id: String)

const BUTTON_SIZE := 56.0
const GAP := 8.0
## 一行最多几个；再多就向上叠一层
const COLUMNS := 4

var _buttons: Array[ActionButton] = []
var _ids: Array[String] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 追加一个动作。返回按钮本体，供调用方设初始态
func add_action(action_id: String, label: String, icon: String = "flag") -> ActionButton:
	var button := ActionButton.new()
	button.setup(action_id, label, icon)
	button.pressed.connect(_on_button_pressed)
	add_child(button)
	_buttons.append(button)
	_ids.append(action_id)
	_relayout()
	return button


func set_action_active(action_id: String, flag: bool) -> void:
	var index := _ids.find(action_id)
	if index < 0:
		return
	_buttons[index].set_active(flag)


func clear_actions() -> void:
	for button in _buttons:
		button.queue_free()
	_buttons.clear()
	_ids.clear()
	_relayout()


# ---------- 布局 ----------

## 第 0 行贴底边，第 n 行向上叠；列号从左向右增长
func _relayout() -> void:
	var count := _buttons.size()
	if count == 0:
		size = Vector2.ZERO
		custom_minimum_size = Vector2.ZERO
		return
	var cols := mini(COLUMNS, count)
	var rows := int(ceil(float(count) / float(COLUMNS)))
	var wanted := Vector2(
		float(cols) * BUTTON_SIZE + float(cols - 1) * GAP,
		float(rows) * BUTTON_SIZE + float(rows - 1) * GAP)
	size = wanted
	custom_minimum_size = wanted
	for i in range(count):
		var col := i % COLUMNS
		var row := i / COLUMNS
		var y := wanted.y - BUTTON_SIZE - float(row) * (BUTTON_SIZE + GAP)
		_buttons[i].position = Vector2(float(col) * (BUTTON_SIZE + GAP), y)


func _on_button_pressed(action_id: String) -> void:
	action_pressed.emit(action_id)
