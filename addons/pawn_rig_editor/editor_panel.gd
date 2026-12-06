@tool
## RingCosmo · Pawn Rig 编辑器停靠面板（编辑器插件 UI）
## 分区：①对象文件 ②贴图父子 ③定点（精确坐标/鼠标选点）④跨图点连接 ⑤动画。
## 定点是贴图节点的 Node2D 子节点（父子关系原生）；连接用内置 RemoteTransform2D；
## 关键帧动画用内置 AnimationPlayer（插值补齐由 Godot 自动完成）。
## 根节点必须是容器（VBoxContainer），普通 Control 不会给子控件分配大小（会渲染成空白）。
extends VBoxContainer

const POINT_META := "rig_point"
const DEFAULT_TEX_DIR := "res://art/placeholders/pawn_ratkin"

var undo_redo: EditorUndoRedoManager = null
var place_mode := false: set = _set_place_mode

var _sel_label: Label
var _mouse_label: Label
var _status_label: Label
var _x_spin: SpinBox
var _y_spin: SpinBox
var _pname_edit: LineEdit
var _points_list: ItemList
var _link_menu: OptionButton
var _place_btn: Button
var _point_paths: Array[String] = []
var _dlg: FileDialog
var _dlg_kind := ""
var _anim_hint: Label
var _lib_box: VBoxContainer
var _lib_paths: Array[String] = []
var _last_click_path := ""
var _last_click_ms := 0


func _init() -> void:
	# UI 构建放在 _init：不依赖进树，避免 _ready 时机或中断导致面板空白。
	_build_ui()
	print("[PawnRigEditor] 面板 UI 已构建（_init）")


func _ready() -> void:
	name = "PawnRigEditorPanel"
	EditorInterface.get_selection().selection_changed.connect(_refresh)
	set_process(true)
	_refresh()
	print("[PawnRigEditor] 面板就绪（信号已连接）")


func _process(_delta: float) -> void:
	if _mouse_label == null:
		return
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not root.is_inside_tree():
		_mouse_label.text = "鼠标（画布坐标）：—"
		return
	var vp := root.get_viewport()
	var pos := vp.get_canvas_transform().affine_inverse() * vp.get_mouse_position()
	_mouse_label.text = "鼠标（画布坐标）：%.1f, %.1f" % [pos.x, pos.y]


# ---------------- UI 构建 ----------------

func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)

	_sel_label = Label.new()
	_mouse_label = Label.new()
	_mouse_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	_status_label = Label.new()
	_status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0, 40)
	v.add_child(_sel_label)
	v.add_child(_mouse_label)
	v.add_child(_status_label)

	# ① 对象文件
	var s1 := _section(v, "① 对象文件")
	var r1 := HBoxContainer.new()
	r1.add_child(_btn("新建 rig…", _on_new_rig))
	r1.add_child(_btn("打开 rig…", _on_open_rig))
	r1.add_child(_btn("初始化当前场景", _on_init_scene))
	s1.add_child(r1)

	# ② 贴图父子
	var s2 := _section(v, "② 贴图（父子结构：选中节点后添加/排序）")
	var r2 := HBoxContainer.new()
	r2.add_child(_btn("添加贴图…", _on_add_tex))
	r2.add_child(_btn("上移", _on_move_up))
	r2.add_child(_btn("下移", _on_move_down))
	s2.add_child(r2)
	var l2 := Label.new()
	l2.text = "父子层级在左侧场景树拖拽管理；此列改兄弟顺序（=绘制顺序）。"
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s2.add_child(l2)

	# ③ 定点
	var s3 := _section(v, "③ 定点（贴图的子节点，父子关系原生）")
	var r3a := HBoxContainer.new()
	r3a.add_child(_label("X"))
	_x_spin = _spin()
	r3a.add_child(_x_spin)
	r3a.add_child(_label("Y"))
	_y_spin = _spin()
	r3a.add_child(_y_spin)
	r3a.add_child(_label("名"))
	_pname_edit = LineEdit.new()
	_pname_edit.custom_minimum_size = Vector2(90, 0)
	_pname_edit.placeholder_text = "point"
	r3a.add_child(_pname_edit)
	s3.add_child(r3a)
	var r3b := HBoxContainer.new()
	r3b.add_child(_btn("按坐标添加", _on_add_point))
	_place_btn = _btn("鼠标选点：关", _on_toggle_place)
	r3b.add_child(_place_btn)
	s3.add_child(r3b)
	_points_list = ItemList.new()
	_points_list.custom_minimum_size = Vector2(0, 120)
	_points_list.item_selected.connect(_on_point_picked)
	s3.add_child(_points_list)
	var r3c := HBoxContainer.new()
	r3c.add_child(_btn("在编辑器选中", _on_select_point))
	r3c.add_child(_btn("删除定点", _on_delete_point))
	s3.add_child(r3c)

	# ④ 连接
	var s4 := _section(v, "④ 跨图点连接（RemoteTransform2D，两点半径重合）")
	var r4 := HBoxContainer.new()
	r4.add_child(_label("驱动点"))
	_link_menu = OptionButton.new()
	_link_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r4.add_child(_link_menu)
	s4.add_child(r4)
	var r4b := HBoxContainer.new()
	r4b.add_child(_btn("连接：驱动点 → 选中点", _on_link))
	r4b.add_child(_btn("解除选中点的连接", _on_unlink))
	s4.add_child(r4b)
	var l4 := Label.new()
	l4.text = "先在场景中选中被驱动的定点，再选驱动点。连接后动画只需驱动一侧。"
	l4.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s4.add_child(l4)

	# ⑤ 动画
	var s5 := _section(v, "⑤ 动画（Godot 内置 AnimationPlayer，不重复造）")
	s5.add_child(_btn("添加/确保 AnimationPlayer", _on_ensure_anim))
	_anim_hint = Label.new()
	_anim_hint.text = "用法：选中节点 → 底部『动画』面板 → 新建动画 → 改位置/旋转后点钥匙记录关键帧；关键帧之间 Godot 自动插值补齐。"
	_anim_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anim_hint.custom_minimum_size = Vector2(0, 60)
	s5.add_child(_anim_hint)

	# ⑥ 资源库：分文件夹折叠子菜单 + 流式正方形格子（宽度自适应换行）
	var s6 := _section(v, "⑥ 资源库（单击选中 / 双击添加 / 拖进视口）")
	var r6 := HBoxContainer.new()
	r6.add_child(_btn("全部展开", _on_lib_expand_all))
	r6.add_child(_btn("全部收起", _on_lib_collapse_all))
	r6.add_child(_btn("刷新", _on_reload_lib))
	s6.add_child(r6)
	_lib_box = VBoxContainer.new()
	_lib_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s6.add_child(_lib_box)
	_reload_lib()

	_dlg = FileDialog.new()
	_dlg.access = FileDialog.ACCESS_RESOURCES
	_dlg.current_dir = DEFAULT_TEX_DIR.trim_prefix("res://")
	_dlg.file_selected.connect(_on_file)
	_dlg.files_selected.connect(_on_files)
	add_child(_dlg)


func _section(parent: Control, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	var t := Label.new()
	t.text = title
	t.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	box.add_child(t)
	var sep := HSeparator.new()
	box.add_child(sep)
	parent.add_child(box)
	return box


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _spin() -> SpinBox:
	var s := SpinBox.new()
	s.min_value = -9999.0
	s.max_value = 9999.0
	s.step = 0.1
	s.custom_minimum_size = Vector2(76, 0)
	return s


func _status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg


# ---------------- 选中/收集 ----------------

func _selected_node() -> Node2D:
	var sel := EditorInterface.get_selection().get_selected_nodes()
	return sel[0] as Node2D if sel.size() > 0 else null


func _edited_root() -> Node:
	var r := EditorInterface.get_edited_scene_root()
	if r == null:
		_status("没有已编辑场景：先新建或打开 rig。")
	return r


func _collect_points() -> Array[Node2D]:
	var out: Array[Node2D] = []
	var root := EditorInterface.get_edited_scene_root()
	if root != null:
		_walk_points(root, out)
	return out


func _walk_points(n: Node, out: Array[Node2D]) -> void:
	for c in n.get_children():
		if c is Node2D and c.has_meta(POINT_META):
			out.append(c)
		_walk_points(c, out)


func _unique_name(parent: Node, base: String) -> String:
	var n := base
	var i := 1
	while parent.has_node(n):
		i += 1
		n = "%s_%d" % [base, i]
	return n


# ---------------- ① 对象文件 ----------------

func _on_new_rig() -> void:
	_dlg_kind = "new"
	_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_dlg.filters = PackedStringArray(["*.tscn ; Godot 场景"])
	_dlg.current_dir = "art/placeholders/pawn_ratkin"
	_dlg.current_file = "pawn_rig.tscn"
	_dlg.popup_centered(Vector2i(720, 520))


func _on_open_rig() -> void:
	_dlg_kind = "open"
	_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dlg.filters = PackedStringArray(["*.tscn ; Godot 场景"])
	_dlg.popup_centered(Vector2i(720, 520))


func _on_init_scene() -> void:
	var root := _edited_root()
	if root == null:
		return
	if not root is Node2D:
		_status("当前场景根不是 Node2D，无法作为 rig。")
		return
	if _find_anim_player(root) == null:
		_undo_add_node(root, AnimationPlayer.new(), "AnimationPlayer")
	_status("当前场景已初始化为 rig（含 AnimationPlayer）。")
	_refresh()


func _on_file(path: String) -> void:
	if _dlg_kind == "new":
		var root := Node2D.new()
		root.name = "PawnRig"
		var ap := AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		root.add_child(ap)
		ap.owner = root
		var packed := PackedScene.new()
		packed.pack(root)
		var err := ResourceSaver.save(packed, path)
		if err != OK:
			_status("保存 rig 失败：%s" % error_string(err))
			return
		EditorInterface.open_scene_from_path(path)
		_status("已创建 %s" % path)
	elif _dlg_kind == "open":
		EditorInterface.open_scene_from_path(path)


# ---------------- ② 贴图 ----------------

func _on_add_tex() -> void:
	if _edited_root() == null:
		return
	_dlg_kind = "tex"
	_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_dlg.filters = PackedStringArray(["*.png ; PNG 贴图"])
	_dlg.current_dir = DEFAULT_TEX_DIR.trim_prefix("res://")
	_dlg.popup_centered(Vector2i(760, 520))


func _on_files(paths: PackedStringArray) -> void:
	if _dlg_kind != "tex":
		return
	var target := _selected_node()
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	if target == null or not root.is_ancestor_of(target):
		target = root
	var ur := undo_redo
	ur.create_action("PawnRig: 添加贴图")
	for path in paths:
		var node_name := _unique_name(target, String(path).get_file().get_basename())
		ur.add_do_method(self, "_do_add_sprite", target, path, node_name)
		ur.add_undo_method(self, "_undo_remove_last_child", target)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()
	_status("已添加 %d 张贴图到 %s（父子：作为其子节点）。" % [paths.size(), target.name])


func _do_add_sprite(parent: Node, path: String, node_name: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var sp := Sprite2D.new()
	sp.name = node_name
	sp.texture = load(path)
	parent.add_child(sp)
	sp.owner = EditorInterface.get_edited_scene_root()


func _undo_remove_last_child(parent: Node) -> void:
	if parent.get_child_count() > 0:
		var c := parent.get_child(parent.get_child_count() - 1)
		parent.remove_child(c)
		c.queue_free()


func _on_move_up() -> void:
	_move_selected(-1)


func _on_move_down() -> void:
	_move_selected(1)


func _move_selected(dir: int) -> void:
	var node := _selected_node()
	if node == null or node.get_parent() == null:
		_status("请先在场景树选中要排序的节点。")
		return
	var parent := node.get_parent()
	var idx := node.get_index()
	var new_idx := clampi(idx + dir, 0, parent.get_child_count() - 1)
	if new_idx == idx:
		return
	parent.move_child(node, new_idx)
	_refresh()


# ---------------- ③ 定点 ----------------

func _on_add_point() -> void:
	var target := _selected_node()
	if target == null:
		_status("请先选中贴图节点（定点将作为其子节点）。")
		return
	_add_point_node(target, Vector2(_x_spin.value, _y_spin.value), _pname_edit.text)


func place_point_at(global_pos: Vector2) -> void:
	var target := _selected_node()
	if target == null:
		_status("鼠标选点前请先选中目标贴图节点。")
		_set_place_mode(false)
		return
	var local := target.global_transform.affine_inverse() * global_pos
	_add_point_node(target, local, _pname_edit.text)


func _add_point_node(parent: Node2D, local_pos: Vector2, pname: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var pt := Node2D.new()
	pt.name = _unique_name(parent, pname if not pname.is_empty() else "point")
	pt.position = local_pos
	var ur := undo_redo
	ur.create_action("PawnRig: 添加定点")
	ur.add_do_method(self, "_do_add_point", parent, pt)
	ur.add_undo_method(self, "_undo_remove_node", pt)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()
	_x_spin.value = local_pos.x
	_y_spin.value = local_pos.y
	_status("已添加定点 %s @ (%.1f, %.1f)（父：%s）" % [pt.name, local_pos.x, local_pos.y, parent.name])


func _do_add_point(parent: Node, pt: Node2D) -> void:
	pt.set_meta(POINT_META, true)
	parent.add_child(pt)
	pt.owner = EditorInterface.get_edited_scene_root()


func _on_toggle_place() -> void:
	place_mode = not place_mode


func _set_place_mode(v: bool) -> void:
	place_mode = v
	if _place_btn != null:
		_place_btn.text = "鼠标选点：开（左键放置 / Esc 退出）" if v else "鼠标选点：关"


func _on_point_picked(index: int) -> void:
	if index >= 0 and index < _point_paths.size():
		var root := EditorInterface.get_edited_scene_root()
		var node := root.get_node_or_null(_point_paths[index])
		if node != null:
			_x_spin.value = (node as Node2D).position.x
			_y_spin.value = (node as Node2D).position.y


func _on_select_point() -> void:
	var pt := _picked_point()
	if pt != null:
		var sel := EditorInterface.get_selection()
		sel.clear()
		sel.add_node(pt)


func _picked_point() -> Node2D:
	var idx := _points_list.get_selected_items()
	if idx.size() == 0:
		return null
	var root := EditorInterface.get_edited_scene_root()
	return root.get_node_or_null(_point_paths[idx[0]]) as Node2D


func _on_delete_point() -> void:
	var pt := _picked_point()
	if pt == null:
		_status("请先在定点列表里选中要删除的定点。")
		return
	var ur := undo_redo
	ur.create_action("PawnRig: 删除定点")
	ur.add_do_method(self, "_undo_remove_node", pt)
	ur.add_undo_method(self, "_do_add_point", pt.get_parent(), pt)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()


func _undo_remove_node(node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
		node.queue_free()


# ---------------- ④ 连接 ----------------

func _on_link() -> void:
	var driven := _selected_node()
	if driven == null or not driven.has_meta(POINT_META):
		_status("请先在场景/列表中选中被驱动的定点。")
		return
	var sel_idx := _link_menu.selected
	if sel_idx < 0 or sel_idx >= _point_paths.size():
		_status("请选择驱动点。")
		return
	var root := EditorInterface.get_edited_scene_root()
	var driver := root.get_node_or_null(_point_paths[sel_idx]) as Node2D
	if driver == null or driver == driven:
		_status("驱动点无效。")
		return
	var rt := RemoteTransform2D.new()
	rt.name = "link_to_" + String(driven.name)
	var ur := undo_redo
	ur.create_action("PawnRig: 连接定点")
	ur.add_do_method(self, "_do_link", driver, driven, rt)
	ur.add_undo_method(self, "_undo_remove_node", rt)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()
	_status("已连接：%s 驱动 %s（两点保持重合）。" % [driver.name, driven.name])


func _do_link(driver: Node2D, driven: Node2D, rt: RemoteTransform2D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	driver.add_child(rt)
	rt.owner = root
	rt.remote_path = rt.get_path_to(driven)


func _on_unlink() -> void:
	var driven := _selected_node()
	if driven == null:
		return
	var root := EditorInterface.get_edited_scene_root()
	var found := 0
	for rt in _find_remotes(root):
		if rt.get_node_or_null(rt.remote_path) == driven:
			var ur := undo_redo
			ur.create_action("PawnRig: 解除连接")
			ur.add_do_method(self, "_undo_remove_node", rt)
			ur.add_undo_method(self, "_do_relink", rt, rt.get_parent())
			ur.add_do_method(self, "_refresh")
			ur.add_undo_method(self, "_refresh")
			ur.commit_action()
			found += 1
	_status("解除了 %d 条连接。" % found)


func _do_relink(rt: RemoteTransform2D, parent: Node) -> void:
	parent.add_child(rt)
	rt.owner = EditorInterface.get_edited_scene_root()


func _find_remotes(n: Node) -> Array[RemoteTransform2D]:
	var out: Array[RemoteTransform2D] = []
	if n is RemoteTransform2D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_find_remotes(c))
	return out


# ---------------- ⑤ 动画 ----------------

func _on_ensure_anim() -> void:
	var root := _edited_root()
	if root == null:
		return
	if _find_anim_player(root) != null:
		_status("AnimationPlayer 已存在，用底部『动画』面板编辑关键帧。")
		return
	_undo_add_node(root, AnimationPlayer.new(), "AnimationPlayer")
	_status("已添加 AnimationPlayer。")
	_refresh()


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


func _undo_add_node(parent: Node, node: Node, node_name: String) -> void:
	node.name = _unique_name(parent, node_name)
	var ur := undo_redo
	ur.create_action("PawnRig: 添加 %s" % node.get_class())
	ur.add_do_method(self, "_do_add_node", parent, node)
	ur.add_undo_method(self, "_undo_remove_node", node)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()


func _do_add_node(parent: Node, node: Node) -> void:
	parent.add_child(node)
	node.owner = EditorInterface.get_edited_scene_root()


# ---------------- ⑥ 资源库（分文件夹折叠 + 流式格子） ----------------

func _reload_lib() -> void:
	for c in _lib_box.get_children():
		_lib_box.remove_child(c)
		c.queue_free()
	_lib_paths.clear()
	var paths := _scan_pngs(DEFAULT_TEX_DIR)
	# 按相对文件夹分类
	var groups := {}
	for p in paths:
		var cat := String(p).trim_prefix(DEFAULT_TEX_DIR).get_base_dir().trim_prefix("/")
		if cat.is_empty():
			cat = "（根目录）"
		if not groups.has(cat):
			groups[cat] = []
		groups[cat].append(p)
	var cats := groups.keys()
	cats.sort()
	for cat in cats:
		_lib_box.add_child(_make_cat_section(cat, groups[cat]))
	_status("资源库：%d 张 / %d 个分类（%s）" % [paths.size(), cats.size(), DEFAULT_TEX_DIR])


func _on_reload_lib() -> void:
	_reload_lib()


func _on_lib_expand_all() -> void:
	_set_all_cats(true)


func _on_lib_collapse_all() -> void:
	_set_all_cats(false)


func _set_all_cats(expand: bool) -> void:
	for box in _lib_box.get_children():
		if box is VBoxContainer and box.get_child_count() >= 2:
			var header := box.get_child(0) as Button
			var flow := box.get_child(1) as Control
			flow.visible = expand
			var cat := String(header.get_meta("cat", ""))
			var count := int(header.get_meta("count", 0))
			header.text = "%s %s（%d）" % ["▾" if expand else "▸", cat, count]


## 分类条目：标题按钮（单击收起/展开）+ HFlowContainer（宽度自适应换行的正方形格子）。
func _make_cat_section(cat: String, paths: Array) -> Control:
	var box := VBoxContainer.new()
	var header := Button.new()
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.text = "▾ %s（%d）" % [cat, paths.size()]
	header.set_meta("cat", cat)
	header.set_meta("count", paths.size())
	header.tooltip_text = "单击收起/展开该分类"
	box.add_child(header)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	box.add_child(flow)
	header.pressed.connect(func() -> void:
		var vis := not flow.visible
		flow.visible = vis
		header.text = "%s %s（%d）" % ["▾" if vis else "▸", cat, paths.size()])
	for p in paths:
		flow.add_child(_make_lib_cell(p))
	return box


## 素材格子：固定正方形缩略图 + 底部窄名条；单击选中/双击添加/可拖拽。
func _make_lib_cell(path: String) -> Control:
	var cell := VBoxContainer.new()
	cell.custom_minimum_size = Vector2(78, 92)
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.tooltip_text = "%s\n单击选中；双击添加到选中节点；拖进视口=在鼠标处建 Sprite2D。" % String(path).trim_prefix(DEFAULT_TEX_DIR)
	var tr := TextureRect.new()
	tr.texture = _make_thumb(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(72, 72)
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(tr)
	var lb := Label.new()
	lb.text = String(path).get_file().get_basename()
	lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.custom_minimum_size = Vector2(76, 14)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(lb)
	cell.gui_input.connect(_on_lib_cell_input.bind(path))
	cell.set_drag_forwarding(_lib_cell_drag.bind(path), Callable(), Callable())
	return cell


func _on_lib_cell_input(event: InputEvent, path: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var now := Time.get_ticks_msec()
		if path == _last_click_path and now - _last_click_ms < 400:
			_last_click_path = ""
			_add_sprite_from_lib(path)
		else:
			_last_click_path = path
			_last_click_ms = now
			_status("已选中 %s（再点一次 = 添加到选中节点）" % String(path).get_file())


func _add_sprite_from_lib(path: String) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_status("没有已编辑场景：先新建或打开 rig。")
		return
	var target := _selected_node()
	if target == null or not root.is_ancestor_of(target):
		target = root
	var node_name := _unique_name(target, String(path).get_file().get_basename())
	var ur := undo_redo
	ur.create_action("PawnRig: 添加贴图")
	ur.add_do_method(self, "_do_add_sprite", target, path, node_name)
	ur.add_undo_method(self, "_undo_remove_last_child", target)
	ur.add_do_method(self, "_refresh")
	ur.add_undo_method(self, "_refresh")
	ur.commit_action()
	_status("已添加 %s 到 %s。" % [String(path).get_file(), target.name])


## 拖拽源：标准 files 格式，Godot 视口/场景树原生接收（拖进视口=在鼠标处建 Sprite2D）。
func _lib_cell_drag(_at: Vector2, path: String) -> Variant:
	var prev := TextureRect.new()
	prev.texture = _make_thumb(path)
	prev.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	prev.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	prev.size = Vector2(64, 64)
	set_drag_preview(prev)
	return {"type": "files", "files": PackedStringArray([path])}


func _scan_pngs(dir: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if not f.begins_with("."):
			var full := dir.path_join(f)
			if d.current_is_dir():
				out.append_array(_scan_pngs(full))
			elif f.get_extension() == "png":
				out.append(full)
		f = d.get_next()
	d.list_dir_end()
	out.sort()
	return out


## 缩略图：加载原图后降到 64×64，避免几百张 512² 全量占显存。
func _make_thumb(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null:
		return tex
	if img.is_compressed():
		img.decompress()
	img.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


# ---------------- 刷新 ----------------

func _refresh() -> void:
	if _points_list == null:
		return
	var root := EditorInterface.get_edited_scene_root()
	var sel := _selected_node()
	if sel != null:
		_sel_label.text = "选中：%s（%s）" % [sel.name, sel.get_class()]
	else:
		_sel_label.text = "选中：无（点视口或场景树选择）"
	_point_paths.clear()
	_points_list.clear()
	_link_menu.clear()
	if root != null:
		for pt in _collect_points():
			var rel := String(root.get_path_to(pt))
			_point_paths.append(rel)
			_points_list.add_item("%s @ (%.1f, %.1f)  父:%s" % [pt.name, pt.position.x, pt.position.y, pt.get_parent().name])
			_link_menu.add_item(pt.name)
	var ap := _find_anim_player(root) if root != null else null
	if _anim_hint != null:
		_anim_hint.text = "AnimationPlayer：%s。选中节点 → 底部『动画』面板 → 新建动画 → 改属性后点钥匙记录关键帧，Godot 自动插值补齐。" % ("已有" if ap != null else "缺失")
