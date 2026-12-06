## Ring Cosmo · 语音播放（autoload `Voice`）
## 合成交给 BibiVoice，本节点只管「谁在什么时候用什么声线说哪句」。
## 三条策略：同一人再开口先打断自己、同一句在窗口内不重复播、并发超限时抢最旧的槽位。
## 播放器是 AudioStreamPlayer2D：发声点放在说话者身上，靠 Camera2D 当听众，有距离衰减。
extends Node

## 同时最多几声。小船 2~4 人，再多会糊成一片。
const MAX_VOICES := 3
## 合成结果缓存条数。一句话约 100~400 KB，128 条封顶。
const CACHE_LIMIT := 128
## 同一人同一句的最短重复间隔（秒）。消息条刷屏时不至于连成一声。
const REPEAT_WINDOW := 1.5
## 距离衰减：小船一屏内几乎不衰减，拉远才明显变轻。
const ATTENUATION := 0.25
const MAX_DISTANCE := 1400.0

var enabled := true
## 累计真正出声的句数（调试与自检用）
var played_total := 0

var _pool: Array[AudioStreamPlayer2D] = []
var _owner_of: Dictionary = {}      # player -> speaker
var _started_at: Dictionary = {}    # player -> msec
var _cache: Dictionary = {}         # key -> AudioStreamWAV
var _cache_order: Array[String] = []
var _last_spoke: Dictionary = {}    # speaker -> {"text": String, "at": int}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in MAX_VOICES:
		var player := AudioStreamPlayer2D.new()
		player.attenuation = ATTENUATION
		player.max_distance = MAX_DISTANCE
		player.bus = &"Master"
		add_child(player)
		_pool.append(player)
		_owner_of[player] = ""
		_started_at[player] = 0


## 让某人说一句话。
## opts:
##   speaker  说话者标识（任意字符串，如 defName 或实例 id）；空则不打断、不去重
##   voice    声线名或参数字典（缺省 lumo）
##   detune   升降半音
##   position 发声点（世界坐标）；缺省在原点
##   volume_db 额外音量
##   force    忽略重复窗口，强制出声
## 返回这句实际时长（秒）；未播放返回 0。
func say(text: String, opts: Dictionary = {}) -> float:
	var line := text.strip_edges()
	if not enabled or line.is_empty():
		return 0.0
	var speaker := str(opts.get("speaker", ""))
	var now := Time.get_ticks_msec()
	var force := bool(opts.get("force", false))
	if not speaker.is_empty() and not force:
		var last: Dictionary = _last_spoke.get(speaker, {})
		if str(last.get("text", "")) == line and now - int(last.get("at", -100000)) < int(REPEAT_WINDOW * 1000.0):
			# 同一句刚说过：不重播，但仍返回时长，方便调用方照常计气泡时间
			return _stream_duration(line, opts)
	var stream := _stream_for(line, opts)
	if stream == null:
		return 0.0
	var player := _take_player(speaker)
	if player == null:
		return 0.0
	player.global_position = opts.get("position", Vector2.ZERO)
	player.volume_db = float(opts.get("volume_db", 0.0))
	player.stream = stream
	player.play()
	_owner_of[player] = speaker
	_started_at[player] = now
	if not speaker.is_empty():
		_last_spoke[speaker] = {"text": line, "at": now}
	played_total += 1
	return stream.get_length()


## 让某人立刻闭嘴（打断自己的上一句）。
func stop(speaker: String) -> void:
	for player in _pool:
		if str(_owner_of.get(player, "")) == speaker and (player as AudioStreamPlayer2D).playing:
			(player as AudioStreamPlayer2D).stop()


func stop_all() -> void:
	for player in _pool:
		(player as AudioStreamPlayer2D).stop()


## 总开关。关掉时立刻静音，且不再缓存新合成结果。
func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		stop_all()


func is_speaking(speaker: String) -> bool:
	for player in _pool:
		if str(_owner_of.get(player, "")) == speaker and (player as AudioStreamPlayer2D).playing:
			return true
	return false


## 当前正在说话的人数（调试与自检用）。
func active_count() -> int:
	var n := 0
	for player in _pool:
		if (player as AudioStreamPlayer2D).playing:
			n += 1
	return n


func cache_size() -> int:
	return _cache.size()


# ---------- 内部 ----------

func _stream_for(text: String, opts: Dictionary) -> AudioStreamWAV:
	var key := "%s|%.2f|%s|%d" % [
		str(opts.get("voice", "lumo")), float(opts.get("detune", 0.0)),
		text, int(opts.get("sample_rate", BibiVoice.DEFAULT_SAMPLE_RATE))]
	if _cache.has(key):
		return _cache[key] as AudioStreamWAV
	if _cache.size() >= CACHE_LIMIT:
		# 淘汰最旧的一条，避免无限增长
		var oldest := str(_cache_order.pop_front())
		_cache.erase(oldest)
	var built := BibiVoice.make_stream(text, opts)
	if built == null:
		return null
	_cache[key] = built
	_cache_order.append(key)
	return built


func _stream_duration(text: String, opts: Dictionary) -> float:
	var stream := _stream_for(text, opts)
	return stream.get_length() if stream != null else 0.0


## 选槽：同一个人正在说 → 直接复用（相当于打断重来）；否则找空闲；全忙则抢最旧。
func _take_player(speaker: String) -> AudioStreamPlayer2D:
	if not speaker.is_empty():
		for player in _pool:
			if str(_owner_of.get(player, "")) == speaker:
				(player as AudioStreamPlayer2D).stop()
				return player
	for player in _pool:
		if not (player as AudioStreamPlayer2D).playing:
			return player
	var oldest: AudioStreamPlayer2D = _pool[0]
	for player in _pool:
		if int(_started_at.get(player, 0)) < int(_started_at.get(oldest, 0)):
			oldest = player
	oldest.stop()
	return oldest
