@tool
## RingCosmo · Pawn Rig 编辑器插件入口（EditorPlugin）
## 职责：挂停靠面板 + 视口鼠标选点转发（左键放置定点、右键/Esc 退出选点模式）。
## 父子结构 / 关键帧时间轴 / 插值补齐全部用 Godot 编辑器内置能力，不重复实现。
extends EditorPlugin

const PANEL_SCRIPT := "res://addons/pawn_rig_editor/editor_panel.gd"

var panel: Control = null


func _enter_tree() -> void:
	print("[PawnRigEditor] 插件加载：挂载停靠面板")
	panel = load(PANEL_SCRIPT).new()
	panel.name = "PawnRigEditorPanel"
	panel.undo_redo = get_undo_redo()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, panel)


func _exit_tree() -> void:
	if panel != null:
		remove_control_from_docks(panel)
		panel.queue_free()
		panel = null


## 只接管 Node2D 选中态——否则视口输入不转发。
func _handles(object: Object) -> bool:
	return object is Node2D


## 选点模式下：左键=放置定点；右键=退出；Esc=退出。其余输入放行。
func _forward_canvas_gui_input(event: InputEvent) -> bool:
	if panel == null or not panel.place_mode:
		return false
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		panel.place_mode = false
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var root := EditorInterface.get_edited_scene_root()
			if root != null and root.is_inside_tree():
				var xform := root.get_viewport().get_canvas_transform()
				panel.place_point_at(xform.affine_inverse() * event.position)
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			panel.place_mode = false
			return true
	return false
