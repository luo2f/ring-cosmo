## Ring Cosmo · 形状预处理缓存
## 启动时把所有 StructureDef 的 shape 字符网格算成「占据格 + 包围盒」，落盘成数据文件，
## 并用 sha256 记住来源指纹：下次启动指纹相同就直接读缓存，不重复解析。
## 指纹含 CACHE_VERSION，改了算法会自然失效重建。
## 缓存写在 user://（导出后 res:// 只读），开发期路径：%APPDATA%/Godot/app_userdata/<项目名>/cache/
extends RefCounted
class_name ShapeCache

const CACHE_DIR := "user://cache"
const CACHE_PATH := "user://cache/structure_shapes.json"
const CACHE_VERSION := 1

var shapes: Dictionary = {}        # def_name -> StructureShape
var source_sha: String = ""
var cache_hit := false
var rebuilt := false
var def_count := 0


## 预处理入口：命中缓存直接返回 true，否则重建并落盘。
func build(db: DefDatabase) -> bool:
	if db == null:
		return false
	var raw := {}          # def_name -> Array[String] 字符行
	var parts := PackedStringArray()
	for entry in db.get_by_type("StructureDef"):
		var def := db.get_def(str(entry))
		if def == null:
			continue
		var rows := _rows_of(def)
		raw[def.def_name] = rows
		parts.append("%s|%s" % [def.def_name, "\n".join(rows)])
	parts.sort()
	def_count = raw.size()
	source_sha = ("v%d;" % CACHE_VERSION + ";".join(parts)).sha256_text()

	if _load_cache():
		cache_hit = true
		print("[ShapeCache] 命中缓存 %d 个形状 sha256=%s" % [shapes.size(), source_sha.substr(0, 12)])
		return true

	shapes.clear()
	for def_name in raw.keys():
		shapes[def_name] = StructureShape.parse(str(def_name), raw[def_name])
	rebuilt = true
	_save_cache()
	print("[ShapeCache] 重建 %d 个形状 sha256=%s → %s" % [shapes.size(), source_sha.substr(0, 12), CACHE_PATH])
	return true


func get_shape(def_name: String) -> StructureShape:
	var shape: StructureShape = shapes.get(def_name, null)
	if shape == null:
		push_warning("[ShapeCache] 形状缺失：%s（回退 1x1）" % def_name)
		return StructureShape.rect(1, 1, def_name)
	return shape


## 带旋转的形状；旋转结果按 "name@steps" 缓存，避免每次重算。
func get_rotated(def_name: String, rotation: int) -> StructureShape:
	var steps := wrapi(rotation, 0, 4)
	var key := "%s@%d" % [def_name, steps]
	if _rotated.has(key):
		return _rotated[key]
	var rotated := get_shape(def_name).rotated(steps)
	_rotated[key] = rotated
	return rotated


var _rotated: Dictionary = {}


## 取 Def 的字符行：优先 shape 字段，缺省按 size 造实心矩形。
func _rows_of(def: RingDef) -> Array:
	var raw: Variant = def.get_field("shape", null)
	if raw is Array and not (raw as Array).is_empty():
		var lines: Array = []
		for line in raw:
			lines.append(str(line))
		return lines
	var size: Variant = def.get_field("size", [1, 1])
	var w := 1
	var h := 1
	if size is Array and (size as Array).size() >= 2:
		w = maxi(1, int((size as Array)[0]))
		h = maxi(1, int((size as Array)[1]))
	var lines: Array = []
	for _y in range(h):
		lines.append(StructureShape.FILLED.repeat(w))
	return lines


func _load_cache() -> bool:
	if not FileAccess.file_exists(CACHE_PATH):
		return false
	var text := FileAccess.get_file_as_string(CACHE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		return false
	var data := parsed as Dictionary
	if int(data.get("version", -1)) != CACHE_VERSION:
		return false
	if str(data.get("sha256", "")) != source_sha:
		return false
	var stored: Variant = data.get("shapes", {})
	if not (stored is Dictionary) or (stored as Dictionary).is_empty():
		return false
	shapes.clear()
	for def_name in (stored as Dictionary).keys():
		shapes[str(def_name)] = StructureShape.from_dict((stored as Dictionary)[def_name])
	return true


func _save_cache() -> void:
	if not DirAccess.dir_exists_absolute(CACHE_DIR):
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var stored := {}
	for def_name in shapes.keys():
		stored[def_name] = (shapes[def_name] as StructureShape).to_dict()
	var payload := {
		"version": CACHE_VERSION,
		"sha256": source_sha,
		"generated_by": "RingCosmo ShapeCache",
		"count": stored.size(),
		"shapes": stored,
	}
	var file := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("[ShapeCache] 缓存写入失败：%s" % CACHE_PATH)
		return
	file.store_string(JSON.stringify(payload, "  "))
	file.close()
