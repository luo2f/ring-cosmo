## Ring Cosmo · DefDatabase（M0）
## 扫描 res://defs/**/*.json，按 def_type 分派到 RingDef，唯一性校验 + 引用解析。
## Demo 期只做技术方案 §3.2 的 1~4 步；Patch / mod 扫描留接口不实现（范围禁区）。
## 〔关联导览〕读取 → res://defs/**/*.json + defs/_schema.json
## 产出 → defs 字典（defName → RingDef）、resolve_refs 后的引用
## 调用方 → GameScreen._build_world、Loc.def_label、NeedSeeker.assign、建造取造价
## 扩展点 → 新增字段先改 defs/_schema.json；新增类型补 load_all 分派；Patch/mod 扫描为禁区
extends RefCounted
class_name DefDatabase

signal defs_loaded

var defs: Dictionary = {}       # defName -> RingDef
var by_type: Dictionary = {}    # def_type -> Array[defName]
var errors: Array[String] = []
var schema: Dictionary = {}
## 借鉴 DataCrate：全部加载完成后统一解析引用，按 "defName.field" 缓存目标 RingDef。
var resolved_refs: Dictionary = {}


func load_all(root: String = "res://defs") -> bool:
	defs.clear()
	by_type.clear()
	errors.clear()
	resolved_refs.clear()
	schema = _load_schema(root)
	if schema.is_empty():
		errors.append("缺少或无法解析 %s/_schema.json" % root)
		return false

	var files: Array[String] = []
	_collect_json(root, files)
	files.sort()
	for path in files:
		if path.ends_with("/_schema.json"):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			errors.append("无法读取 %s（错误码 %d）" % [path, FileAccess.get_open_error()])
			continue
		var text := file.get_as_text()
		file.close()
		var parsed: Variant = JSON.parse_string(text)
		if parsed is Array:
			for item in parsed:
				if item is Dictionary:
					_register(item, path)
				else:
					errors.append("%s: 数组元素不是对象" % path)
		elif parsed is Dictionary:
			_register(parsed, path)
		else:
			errors.append("%s: JSON 顶层既不是数组也不是对象" % path)

	resolve_refs()
	for error in errors:
		push_error("[DefDatabase] " + error)
	if errors.is_empty():
		defs_loaded.emit()
	return errors.is_empty()


func get_def(def_name: String) -> RingDef:
	return defs.get(def_name)


func get_by_type(type_name: String) -> Array:
	return by_type.get(type_name, [])


## 取已解析的引用目标（单个 RingDef 或 Array[RingDef]），无引用时返回 null。
func get_resolved_ref(entry: RingDef, field: String):
	return resolved_refs.get("%s.%s" % [entry.def_name, field])


## 借鉴 DataCrate 的 get_duplicated_item_by_id：运行时实例化 Def 时取深拷贝，避免污染原定义。
func get_duplicated_def(def_name: String) -> RingDef:
	var source: RingDef = defs.get(def_name)
	if source == null:
		return null
	return source.duplicate(true) as RingDef


func resolve_refs() -> void:
	var types: Dictionary = schema.get("types", {})
	for def_name in defs.keys():
		var entry: RingDef = defs[def_name]
		var type_def: Dictionary = types.get(entry.def_type, {})
		var fields: Dictionary = type_def.get("fields", {})
		for field_name in fields.keys():
			var rule: Dictionary = fields[field_name]
			var values: Array = []
			if rule.has("ref"):
				values.append(str(rule["ref"]))
			elif rule.has("ref_any"):
				values = rule["ref_any"]
			if values.is_empty() or not entry.data.has(field_name):
				continue
			var raw: Variant = entry.data[field_name]
			var ref_key := "%s.%s" % [def_name, field_name]
			var candidates: Array = []
			var resolved: Array[RingDef] = []
			if raw is String:
				if not str(raw).is_empty():
					candidates.append(raw)
			elif raw is Array:
				candidates = raw
			for candidate in candidates:
				var target: RingDef = defs.get(str(candidate))
				if target == null:
					errors.append("%s: 字段 '%s' 引用了不存在的 defName '%s'" % [entry.source_path, field_name, str(candidate)])
					continue
				if not values.has(target.def_type):
					errors.append("%s: 字段 '%s' 引用 '%s' 的类型 %s 不匹配" % [entry.source_path, field_name, str(candidate), target.def_type])
					continue
				if raw is String:
					resolved_refs[ref_key] = target
				elif raw is Array:
					resolved.append(target)
			if raw is Array and not resolved.is_empty():
				resolved_refs[ref_key] = resolved


func _load_schema(root: String) -> Dictionary:
	var path := root.path_join("_schema.json")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	return {}


func _collect_json(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		errors.append("无法打开目录 %s（错误码 %d）" % [dir_path, DirAccess.get_open_error()])
		return
	dir.list_dir_begin()
	var entry_name := dir.get_next()
	while entry_name != "":
		if not entry_name.begins_with("."):
			var full_path := dir_path.path_join(entry_name)
			if dir.current_is_dir():
				_collect_json(full_path, out)
			elif entry_name.ends_with(".json"):
				out.append(full_path)
		entry_name = dir.get_next()
	dir.list_dir_end()


func _register(item: Dictionary, path: String) -> void:
	var def_name := str(item.get("defName", ""))
	var def_type := str(item.get("def_type", ""))
	if defs.has(def_name):
		errors.append("%s: defName '%s' 重复（首次定义于 %s）" % [path, def_name, defs[def_name].source_path])
		return
	var entry := RingDef.new()
	entry.def_name = def_name
	entry.def_type = def_type
	entry.data = item.duplicate(true)
	entry.source_path = path
	for error in entry.validate(schema.get("types", {})):
		errors.append(error)
	defs[def_name] = entry
	if not by_type.has(def_type):
		by_type[def_type] = []
	by_type[def_type].append(def_name)
