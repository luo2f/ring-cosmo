## Ring Cosmo · 运行时设置
## 落在 user://settings.cfg（ConfigFile），改动即时生效并发 changed。
## 三组：debug（调试日志）、audio（小人语音）、display（窗口模式）；新增项按同格式追加，不改调用方。
extends Node

signal changed

const PATH := "user://settings.cfg"
const SECTION := "debug"
const SECTION_AUDIO := "audio"
const SECTION_BEHAVIOR := "behavior"
const SECTION_DISPLAY := "display"

## 窗口模式三选一："windowed" / "fullscreen" / "borderless"
const MODE_WINDOWED := "windowed"
const MODE_FULLSCREEN := "fullscreen"
const MODE_BORDERLESS := "borderless"

## 输出详细日志：开启后 detail 级输出才可见，同时开放布局转储
var verbose_log: bool = false
## 开局把舰船布局打成 ASCII 图（依赖 verbose_log）
var dump_ship_layout: bool = true
## 详细日志同时写文件到 user://logs/
var log_to_file: bool = true
## 小人语音：关闭后不说话、不合成
var voice_enabled: bool = true
## 乘员行为日志：记录每个乘员各行为耗时，关闭时落 txt（user://logs/）
var behavior_log: bool = false
## 窗口模式：窗口 / 独占全屏 / 无边框（铺满可用屏幕的边框窗口）
var display_mode: String = MODE_WINDOWED


func _ready() -> void:
	load_settings()
	apply_display_mode()


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	verbose_log = bool(config.get_value(SECTION, "verbose_log", verbose_log))
	dump_ship_layout = bool(config.get_value(SECTION, "dump_ship_layout", dump_ship_layout))
	log_to_file = bool(config.get_value(SECTION, "log_to_file", log_to_file))
	voice_enabled = bool(config.get_value(SECTION_AUDIO, "voice_enabled", voice_enabled))
	behavior_log = bool(config.get_value(SECTION_BEHAVIOR, "behavior_log", behavior_log))
	display_mode = str(config.get_value(SECTION_DISPLAY, "display_mode", display_mode))
	if not display_mode in [MODE_WINDOWED, MODE_FULLSCREEN, MODE_BORDERLESS]:
		display_mode = MODE_WINDOWED


func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value(SECTION, "verbose_log", verbose_log)
	config.set_value(SECTION, "dump_ship_layout", dump_ship_layout)
	config.set_value(SECTION, "log_to_file", log_to_file)
	config.set_value(SECTION_AUDIO, "voice_enabled", voice_enabled)
	config.set_value(SECTION_BEHAVIOR, "behavior_log", behavior_log)
	config.set_value(SECTION_DISPLAY, "display_mode", display_mode)
	config.save(PATH)


func set_verbose(value: bool) -> void:
	if verbose_log == value:
		return
	verbose_log = value
	save_settings()
	changed.emit()


func set_dump_ship_layout(value: bool) -> void:
	if dump_ship_layout == value:
		return
	dump_ship_layout = value
	save_settings()
	changed.emit()


func set_log_to_file(value: bool) -> void:
	if log_to_file == value:
		return
	log_to_file = value
	save_settings()
	changed.emit()


func set_voice_enabled(value: bool) -> void:
	if voice_enabled == value:
		return
	voice_enabled = value
	save_settings()
	changed.emit()


func set_behavior_log(value: bool) -> void:
	if behavior_log == value:
		return
	behavior_log = value
	save_settings()
	changed.emit()


func set_display_mode(value: String) -> void:
	if value != MODE_WINDOWED and value != MODE_FULLSCREEN and value != MODE_BORDERLESS:
		return
	if display_mode == value:
		return
	display_mode = value
	save_settings()
	apply_display_mode()
	changed.emit()


## 把 display_mode 应用到主窗口。
## windowed：边框窗口（还原默认大小）；fullscreen：独占全屏；
## borderless：无边框窗口铺满可用屏幕（桌面无边框全屏，Alt+Tab 友好）。
func apply_display_mode() -> void:
	var win := get_window()
	if win == null:
		return
	match display_mode:
		MODE_FULLSCREEN:
			win.borderless = false
			win.mode = Window.MODE_FULLSCREEN
		MODE_BORDERLESS:
			win.mode = Window.MODE_WINDOWED
			win.borderless = true
			var screen := DisplayServer.screen_get_usable_rect(win.current_screen)
			win.size = screen.size
			win.position = screen.position
		_:
			win.mode = Window.MODE_WINDOWED
			win.borderless = false


## 命令行覆盖：--verbose / --no-verbose / --mute-voice。只影响本次运行，不写回存档。
func apply_cmdline() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--verbose"):
		verbose_log = true
	elif args.has("--no-verbose"):
		verbose_log = false
	if args.has("--mute-voice"):
		voice_enabled = false
	if args.has("--behavior-log"):
		behavior_log = true
