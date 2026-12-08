## Ring Cosmo · 运行时本地化词典
## Godot 4 的翻译文件只支持 .csv / .po / .mo / .translation，项目用的是 lang/*.json，
## 因此不走 ProjectSettings 的 translations，而是在这里把 json 读成字典自查。
## 纯数据 RefCounted，不碰场景树；Def 的 label 字段本身就是 key（如 def.StructureDef.Bed.label）。
extends RefCounted
class_name Loc

const DEFAULT_PATH := "res://lang/zh_CN.json"
## 补充词典：界面术语解释等非 Def 文案，键与主词典同构，加载后合并。
const EXTRA_PATHS: Array[String] = ["res://lang/glossary/glossary.json"]

static var _strings: Dictionary = {}
static var _loaded := false


## 读入词典；重复调用只生效一次。缺文件时返回 false 并保持空表（t() 回退原 key）。
static func load_all(path: String = DEFAULT_PATH) -> bool:
	if _loaded:
		return not _strings.is_empty()
	_loaded = true
	if not FileAccess.file_exists(path):
		push_warning("[Loc] 词典缺失：%s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("[Loc] 词典解析失败：%s" % path)
		return false
	var strings: Variant = (parsed as Dictionary).get("strings", {})
	if strings is Dictionary:
		_strings = strings
	for path_extra in EXTRA_PATHS:
		_merge(path_extra)
	return not _strings.is_empty()


## 合并一份补充词典；键冲突时后加载覆盖先加载。缺文件只告警，不阻断。
static func _merge(path: String) -> void:
	if not FileAccess.file_exists(path):
		push_warning("[Loc] 补充词典缺失：%s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null or not (parsed is Dictionary):
		push_error("[Loc] 补充词典解析失败：%s" % path)
		return
	var strings: Variant = (parsed as Dictionary).get("strings", {})
	if not (strings is Dictionary):
		return
	for key in (strings as Dictionary).keys():
		_strings[key] = (strings as Dictionary)[key]


static func t(key: String, fallback: String = "") -> String:
	if _strings.is_empty():
		load_all()
	var value: Variant = _strings.get(key, null)
	if value is String and not (value as String).is_empty():
		return value
	return key if fallback.is_empty() else fallback


## Def 的显示名：label 是 i18n key 就翻译，否则原样返回；两者都空则用 defName。
static func def_label(def_name: String, db: DefDatabase) -> String:
	if db == null:
		return def_name
	var def := db.get_def(def_name)
	if def == null:
		return def_name
	var label := str(def.get_field("label", ""))
	if label.is_empty():
		return def_name
	if label.begins_with("def."):
		return t(label, def_name)
	return label


## 引用型字段（functionHint / pipePorts）的显示名。
static func ref_label(def_name: String, db: DefDatabase) -> String:
	if def_name.is_empty():
		return "—"
	return def_label(def_name, db)
