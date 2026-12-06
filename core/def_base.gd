## Ring Cosmo · Def 基类（M0）
## 纯数据 Resource：不挂场景树、不碰 Node。
## 字段契约来自 defs/_schema.json；新增字段必须先注册 schema。
extends Resource
class_name RingDef

@export var def_name: String = ""
@export var def_type: String = ""
@export var data: Dictionary = {}
@export var source_path: String = ""


func get_field(key: String, default = null):
	return data.get(key, default)


## 按 schema 校验必填项、类型、const、enum。引用有效性由 DefDatabase 统一解析。
func validate(types: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var type_def: Dictionary = types.get(def_type, {})
	if type_def.is_empty():
		errors.append("%s: 未知 def_type '%s'" % [source_path, def_type])
		return errors
	if def_name.is_empty():
		errors.append("%s: defName 为空" % source_path)

	var fields: Dictionary = type_def.get("fields", {})
	for key in fields.keys():
		var rule: Dictionary = fields[key]
		if not data.has(key):
			if bool(rule.get("required", false)):
				errors.append("%s: 缺少必填字段 '%s'" % [source_path, key])
			continue
		var value: Variant = data[key]
		var expected: String = str(rule.get("type", ""))
		if expected != "" and not _type_matches(value, expected):
			errors.append("%s: 字段 '%s' 类型应为 %s" % [source_path, key, expected])
			continue
		if rule.has("const") and value != rule["const"]:
			errors.append("%s: 字段 '%s' 应恒为 %s" % [source_path, key, str(rule["const"])])
		if rule.has("enum"):
			var allowed: Array = rule["enum"]
			if not allowed.has(value):
				errors.append("%s: 字段 '%s' 取值不在 enum 内" % [source_path, key])
	return errors


func _type_matches(value: Variant, expected: String) -> bool:
	match expected:
		"string":
			return value is String
		"number":
			return value is int or value is float
		"integer":
			return value is int
		"boolean":
			return value is bool
		"array":
			return value is Array
		"object":
			return value is Dictionary
	return true
