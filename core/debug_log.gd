## Ring Cosmo · 调试日志
## 两级：info 始终输出；detail 仅在「设置 · 输出详细日志」开启时输出。
## 详细模式下同时写 user://logs/run_*.log，一次运行一个文件。
## 舰船布局 ASCII、Def 统计、敌舰抽样这些调试手段统一从 dump_world() 出，不再散落在各处。
extends Node

const LOG_DIR := "user://logs"
const TAG_WIDTH := 6

var _file: FileAccess = null
var _file_path: String = ""
var _line_count: int = 0


func is_verbose() -> bool:
	return GameSettings.verbose_log


# ---------- 基础输出 ----------

func info(tag: String, message: String) -> void:
	_emit("I", tag, message)


func detail(tag: String, message: String) -> void:
	if not is_verbose():
		return
	_emit("D", tag, message)


func warn(tag: String, message: String) -> void:
	_emit("W", tag, message)


func error(tag: String, message: String) -> void:
	_emit("E", tag, message)


func _emit(level: String, tag: String, message: String) -> void:
	var line := "[%s] %s %-*s | %s" % [
		Time.get_time_string_from_system(), level, TAG_WIDTH, tag, message]
	print(line)
	if _file != null:
		_file.store_line(line)
		_line_count += 1


# ---------- 运行期文件 ----------

## 详细日志且开了写文件时创建本次运行的日志；返回绝对路径，未开返回空串。
func open_run(label: String) -> String:
	close_run()
	if not is_verbose() or not GameSettings.log_to_file:
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LOG_DIR))
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	_file_path = LOG_DIR.path_join("run_%s_%s.log" % [label, stamp])
	_file = FileAccess.open(_file_path, FileAccess.WRITE)
	if _file == null:
		_file_path = ""
		return ""
	_file.store_line("# RingCosmo 详细日志 · %s" % Time.get_datetime_string_from_system())
	_line_count = 0
	var absolute := ProjectSettings.globalize_path(_file_path)
	print("[DebugLog] 日志写入 %s" % absolute)
	return absolute


func close_run() -> void:
	if _file != null:
		_file.store_line("# 共 %d 行" % _line_count)
		_file.close()
	_file = null
	_file_path = ""


func log_path() -> String:
	return _file_path


func log_dir() -> String:
	return ProjectSettings.globalize_path(LOG_DIR)


# ---------- 调试转储 ----------

## 一次性输出：环境 / Def 统计 / 舰船布局 ASCII / 舱室表 / 设施落位 / 统计 / 敌舰抽样。
## 走 detail 级，只在详细日志开启时产生内容。
func dump_world(db: DefDatabase, layout: ShipLayout, grid: FrameGrid, pawns: Array = []) -> void:
	if not is_verbose():
		return
	_dump_environment()
	_dump_defs(db)
	if GameSettings.dump_ship_layout and layout != null and grid != null:
		detail("ship", "===== 舰船布局 =====")
		for line in layout.debug_report(grid, pawns).split("\n"):
			detail("ship", line)
	_dump_enemies(db, grid)


func _dump_environment() -> void:
	detail("env", "===== 环境 =====")
	detail("env", "引擎 %s　渲染 %s" % [
		Engine.get_version_info().get("string", "?"),
		ProjectSettings.get_setting("rendering/renderer/rendering_method", "?")])
	detail("env", "视口 %dx%d　详细日志 %s　写文件 %s　布局转储 %s" % [
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 0)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 0)),
		"开" if GameSettings.verbose_log else "关",
		"开" if GameSettings.log_to_file else "关",
		"开" if GameSettings.dump_ship_layout else "关"])


func _dump_defs(db: DefDatabase) -> void:
	if db == null:
		return
	detail("def", "===== Def =====")
	detail("def", "合计 %d 个 Def，%d 种类型，加载错误 %d 条" % [
		db.defs.size(), db.by_type.size(), db.errors.size()])
	var names := db.by_type.keys()
	names.sort()
	for type_name in names:
		var rows: Array = db.by_type[type_name]
		detail("def", "  %-18s %d" % [str(type_name), rows.size()])


## 三条敌舰规则各生成一艘，只报摘要；最小的一艘额外给 ASCII。
func _dump_enemies(db: DefDatabase, grid: FrameGrid) -> void:
	if db == null or grid == null or grid.shape_cache == null:
		return
	var rules := ["RaiderSkiff", "ArmedMerchant", "StationOutpost"]
	var known := db.get_by_type("ShipGenRuleDef")
	if known.is_empty():
		return
	detail("enemy", "===== 敌舰抽样 =====")
	var smallest: ShipLayout = null
	for rule_name in rules:
		if not known.has(rule_name):
			continue
		var layout := ShipLayout.for_rule(db, rule_name, 1)
		var probe := FrameGrid.new(layout.size, db)
		probe.shape_cache = grid.shape_cache
		layout.apply_to(probe)
		var must: Array[String] = []
		for need in ["Bridge", "PilotHouse", "Bedroom", "LifeSupport"]:
			if not layout.has_function(need):
				must.append("缺" + need)
		detail("enemy", "%s %s %dx%d 舱室 %d 设施 %d/%d%s" % [
			rule_name, layout.scale_name, layout.size.x, layout.size.y,
			layout.rooms.size(), layout.placed_count, layout.placed_count + layout.missed_count,
			("　" + "、".join(must)) if not must.is_empty() else ""])
		if smallest == null or layout.size.x * layout.size.y < smallest.size.x * smallest.size.y:
			smallest = layout
	if smallest != null:
		detail("enemy", "—— 最小一艘 ASCII ——")
		for line in smallest.debug_ascii(_probe_grid(db, grid, smallest)).split("\n"):
			detail("enemy", line)


func _probe_grid(db: DefDatabase, source: FrameGrid, layout: ShipLayout) -> FrameGrid:
	var probe := FrameGrid.new(layout.size, db)
	probe.shape_cache = source.shape_cache
	layout.apply_to(probe)
	return probe
