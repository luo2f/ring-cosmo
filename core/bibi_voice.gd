## Ring Cosmo · 哔哔啵啵语音合成（GDScript 移植）
## 出处：hakihakii/bibibobo（MIT），《路墨小剧场》配乐脚本里的同一段代码。
## 做法：一条抗混叠锯齿波 → 两个状态变量带通滤波器捏口型 → 一个字一声
##       （哈希定音高与口型）→ 每声线一组音阶 → 标点管语气 → tanh 软限幅。
## 纯数学，不读文件、不依赖节点；合成结果交给 Voice（autoload）播放。
class_name BibiVoice
extends RefCounted

const TAU := PI * 2.0
const DEFAULT_SAMPLE_RATE := 44100
## 哈希模数，取质数，让同字稳定又不同字散得开
const HASH_MOD := 9973
const HASH_SEED := 7

## 五种口型：每项两个共振峰频率（Hz）。顺序即 hash 取模后的口型编号。
const VOWELS := [
	[800.0, 1200.0],
	[400.0, 2200.0],
	[350.0, 800.0],
	[600.0, 1700.0],
	[300.0, 2600.0],
]

## 声线表。字段名与 JS 版一一对应，只把驼峰改成下划线。
##   scale    音阶（MIDI 音高）
##   formant  共振峰倍率（>1 更尖，<1 更闷）
##   max_dur  单字时长上限（秒）
##   hold     占空比：实际时长 = min(step * hold, max_dur)
##   chirp    字头小滑音（半音，按 exp(-30t) 衰减）
##   fall     句尾默认滑音（半音）
##   gain     单字增益
##   step     默认语速：每个字间隔多少秒
const VOICES := {
	"fish": {
		"scale": [76, 79, 81, 83, 84],
		"formant": 1.25,
		"max_dur": 0.13,
		"hold": 0.8,
		"chirp": 1.5,
		"fall": 0.0,
		"gain": 0.16,
		"step": 0.13,
	},
	"lumo": {
		"scale": [62, 64, 67, 69],
		"formant": 0.9,
		"max_dur": 0.2,
		"hold": 0.7,
		"chirp": 0.0,
		"fall": -2.0,
		"gain": 0.17,
		"step": 0.16,
	},
}

## 标点集合：切句与语气判定共用（与 JS 版正则的字符类一致）
const PUNCT := "？?！!。.，,、；;…"


# ---------- 对外接口 ----------

## 合成一句话，返回单声道采样（-1..1）。重载一次，结果缓存交给调用方。
## opts:
##   voice       声线名（"fish"/"lumo"）或参数字典
##   detune      整体升降半音（让同声线的人互相区分）
##   step        覆盖语速
##   gap         句子之间停顿（默认 0.22）
##   sample_rate 采样率（默认 44100）
static func synth(text: String, opts: Dictionary = {}) -> PackedFloat32Array:
	var v := resolve_voice(opts.get("voice", "fish"), float(opts.get("detune", 0.0)))
	var rate := int(opts.get("sample_rate", DEFAULT_SAMPLE_RATE))
	var step := float(opts.get("step", v["step"]))
	var gap := float(opts.get("gap", 0.22))
	var sentences := _split_sentences(text)

	# 先估总长：每句 = 字数 × step + gap，再留 0.4 秒余量
	var total := 0.4
	var plan: Array[Dictionary] = []
	for sentence in sentences:
		var tokens := syllables(sentence)
		if tokens.is_empty():
			continue
		plan.append({"text": sentence, "tokens": tokens})
		total += tokens.size() * step + gap
	var out := PackedFloat32Array()
	out.resize(int(ceil(total * rate)))

	var cursor := 0.02
	for item in plan:
		var sentence_text := str(item["text"])
		var tokens: PackedStringArray = item["tokens"]
		var ask := sentence_text.ends_with("？") or sentence_text.ends_with("?")
		var shout := sentence_text.contains("！") or sentence_text.contains("!")
		var sad := sentence_text.ends_with("……") or sentence_text.ends_with("...") or sentence_text.ends_with("…")
		for i in tokens.size():
			var word := tokens[i]
			var last := i == tokens.size() - 1
			var pitch := _scale_pick(v, word) + (3 if shout else 0) - (3 if sad else 0)
			var dur := minf(step * float(v["hold"]), float(v["max_dur"]))
			if last and (ask or shout or sad):
				dur += 0.1
			var glide := 0.0
			if last and ask:
				glide = 5.0
			elif last and sad:
				glide = -4.0
			elif last:
				glide = float(v["fall"])
			# 一个字一声；同一句内逐字右移 step，多字之间允许叠加（与 JS 版一致）
			_emit_syllable(out, rate, cursor + i * step, pitch, dur, v, glide, text_hash(word))
		cursor += tokens.size() * step + gap

	# 软限幅：tanh(x * 2.4)，响一点也不破音
	for i in out.size():
		out[i] = _soft_clip(out[i] * 2.4)
	return out


## 采样转 Godot 音频流（16 位单声道）。构造一次即可被多处播放。
static func to_stream(samples: PackedFloat32Array, sample_rate: int = DEFAULT_SAMPLE_RATE) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(round(clampf(samples[i], -1.0, 1.0) * 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = bytes
	return stream


## 合成并打包成可播放的流，一步到位。
static func make_stream(text: String, opts: Dictionary = {}) -> AudioStreamWAV:
	var rate := int(opts.get("sample_rate", DEFAULT_SAMPLE_RATE))
	return to_stream(synth(text, opts), rate)


## 这句话说多久（秒），供气泡计时。合成代价低，直接量采样数，避免重复推导公式。
static func duration_of(text: String, opts: Dictionary = {}) -> float:
	var rate := int(opts.get("sample_rate", DEFAULT_SAMPLE_RATE))
	return float(synth(text, opts).size()) / float(rate)


## 同一句话永远得到同一个数，所以同一个字永远是同一声。
static func text_hash(s: String) -> int:
	var h := HASH_SEED
	for i in s.length():
		h = (h * 31 + s.unicode_at(i)) % HASH_MOD
	return h


## 一个汉字算一声，一串英文/数字（含 _ / . ）算一声。与 JS 版正则等价。
static func syllables(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	var run := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if _is_word_char(c):
			run += String.chr(c)
			continue
		if not run.is_empty():
			out.append(run)
			run = ""
		if _is_han(c):
			out.append(String.chr(c))
	if not run.is_empty():
		out.append(run)
	return out


## 声线名 → 参数字典（深拷贝，调用方可安全改）。未知名字回落到 fish。
static func voice_def(voice_id: String) -> Dictionary:
	var found: Dictionary = VOICES.get(voice_id, VOICES["fish"])
	return found.duplicate(true)


## 合并声线参数：opts.voice 可为名（String）或覆盖字典。
static func resolve_voice(voice: Variant, detune: float = 0.0) -> Dictionary:
	var v: Dictionary
	if voice is Dictionary:
		v = voice_def("fish")
		v.merge(voice as Dictionary, true)
	else:
		v = voice_def(str(voice))
	# detune 直接加到音阶上，等价于整体升降半音
	if not is_zero_approx(detune):
		var shifted: Array = []
		for note in v["scale"]:
			shifted.append(float(note) + detune)
		v["scale"] = shifted
	return v


# ---------- 内部实现 ----------

## MIDI 音高 → 频率
static func _mtof(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func _scale_pick(v: Dictionary, word: String) -> float:
	var scale: Array = v["scale"]
	return float(scale[text_hash(word) % scale.size()])


## 把一声写进 out。
## 与 JS 版的差异：SVF 的系数 f 只与 fc/q/采样率有关，这里每个音算一次（原版每采样算一次），
## 数值完全一致，省掉每个采样的两次 sin。
static func _emit_syllable(out: PackedFloat32Array, rate: int, t: float, midi: float,
		dur: float, v: Dictionary, glide: float, vowel_seed: int) -> void:
	var pair: Array = VOWELS[vowel_seed % VOWELS.size()]
	var formant := float(v["formant"])
	var coef1 := _svf_coef(float(pair[0]) * formant, rate)
	var coef2 := _svf_coef(float(pair[1]) * formant, rate)
	var gain := float(v["gain"])
	var chirp := float(v["chirp"])
	var inv_rate := 1.0 / float(rate)

	var start := int(t * rate)
	var count := int(dur * rate)
	if count <= 0:
		return

	var phase := 0.0
	var lp1 := 0.0
	var bp1 := 0.0
	var lp2 := 0.0
	var bp2 := 0.0
	var inv_dur := 1.0 / dur

	for i in count:
		var idx := start + i
		if idx < 0 or idx >= out.size():
			break
		var x := float(i) * inv_rate
		# 滑音 + 字头小滑音 + 一点 6 Hz 颤音
		var pitch := _mtof(midi + glide * (x * inv_dur) + chirp * exp(-x * 30.0))
		pitch *= 1.0 + 0.012 * sin(TAU * 6.0 * x)

		# polyBLEP 抗混叠锯齿
		var dt := pitch * inv_rate
		phase += dt
		if phase >= 1.0:
			phase -= 1.0
		var s := 2.0 * phase - 1.0
		if phase < dt:
			var u := phase / dt
			s -= u + u - u * u - 1.0
		elif phase > 1.0 - dt:
			var u := (phase - 1.0) / dt
			s -= u * u + u + u + 1.0

		# 两个带通并联：第一个为主，第二个 0.7 权重
		var hp1 := s - lp1 - bp1 / 4.0
		bp1 += coef1 * hp1
		lp1 += coef1 * bp1
		var hp2 := s - lp2 - bp2 / 5.0
		bp2 += coef2 * hp2
		lp2 += coef2 * bp2

		# 5 毫秒起音、25 毫秒收尾
		var env := minf(1.0, x * 200.0) * minf(1.0, (dur - x) * 40.0)
		out[idx] = out[idx] + (bp1 + 0.7 * bp2) * env * gain


## 状态变量滤波器的频率系数：f = 2 * sin(pi * min(fc, sr/6) / sr)
static func _svf_coef(fc: float, rate: int) -> float:
	var limit := float(rate) / 6.0
	return 2.0 * sin(PI * minf(fc, limit) / float(rate))


## tanh 软限幅。GDScript 无内置 tanh，用指数式；先夹住避免 exp 溢出。
static func _soft_clip(x: float) -> float:
	var e := exp(clampf(2.0 * x, -30.0, 30.0))
	return (e - 1.0) / (e + 1.0)


## 按标点切句：终止符及其后面连续的终止符并成一句，换行强制断句。
## 与 JS 版 /[^？?！!。.，,、；;…\n]+[？?！!。.，,、；;…]*/g 等价。
static func _split_sentences(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur := ""
	var i := 0
	while i < text.length():
		var c := text.unicode_at(i)
		if c == 10:
			if not cur.strip_edges().is_empty():
				out.append(cur)
			cur = ""
			i += 1
			continue
		cur += String.chr(c)
		i += 1
		if _is_punct(c):
			while i < text.length():
				var next := text.unicode_at(i)
				if next == 10 or not _is_punct(next):
					break
				cur += String.chr(next)
				i += 1
			out.append(cur)
			cur = ""
	if not cur.strip_edges().is_empty():
		out.append(cur)
	return out


static func _is_punct(c: int) -> bool:
	return PUNCT.contains(String.chr(c))


static func _is_han(c: int) -> bool:
	return c >= 0x4E00 and c <= 0x9FFF


static func _is_word_char(c: int) -> bool:
	return (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) \
		or c == 95 or c == 47 or c == 46
