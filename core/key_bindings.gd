## Ring Cosmo · 快捷键表（简化自 RimWorld KeyBindingDef）
## RimWorld 用 KeyBindingDef + 设置界面做可重绑；本项目设置面板只做调试日志，
## 键位仍是常量表，只保留「动作 → 主键/副键 + 显示文本」这一层。
## 要做重绑时，把 DEFAULTS 换成读 defs/ui/key_bindings.json，接口不变。
extends RefCounted
class_name KeyBindings

## action -> [主键, 副键(0 表示无)]
const DEFAULTS: Dictionary = {
	"tab_build": [KEY_F1, 0],
	"tab_work": [KEY_F2, 0],
	"tab_crew": [KEY_F3, 0],
	"toggle_pipes": [KEY_P, 0],
	"rotate_cw": [KEY_E, 0],
	"rotate_ccw": [KEY_Q, 0],
	"cancel": [KEY_ESCAPE, 0],
	"toggle_verbose": [KEY_F10, 0],
	"speak": [KEY_T, 0],
}
## action -> 快捷键在按钮上的显示文本
const HINTS: Dictionary = {
	"tab_build": "F1", "tab_work": "F2", "tab_crew": "F3",
	"toggle_pipes": "P", "rotate_cw": "E", "rotate_ccw": "Q", "cancel": "Esc",
	"toggle_verbose": "F10", "speak": "T",
}


static func matches(event: InputEventKey, action: String) -> bool:
	if event == null or not event.pressed or event.echo:
		return false
	var keys: Array = DEFAULTS.get(action, [])
	if keys.is_empty():
		return false
	if int(keys[0]) != 0 and event.keycode == int(keys[0]):
		return true
	return int(keys[1]) != 0 and event.keycode == int(keys[1])


## 按钮文案后缀，如 "（F1）"；没有绑定返回空串。
static func hint(action: String) -> String:
	var text := str(HINTS.get(action, ""))
	return "" if text.is_empty() else "（%s）" % text
