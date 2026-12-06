## Ring Cosmo · 哔哔啵啵语音预览（命令行）
## 用法：godot --headless --path . --script res://tools/voice_preview.gd
## 合成固定几句，打印时长/峰值/RMS，并把 WAV 写到 user://voice_preview/ 供外部工具验频谱。
## 放 user:// 而不是 res://：res:// 下的 wav 会被编辑器导入并生成 .import，污染工程。
extends SceneTree
class_name VoicePreview

const OUT_DIR := "user://voice_preview"

## 用于验收的固定样例：两种声线、四种语气、中英混排
const CASES := [
	{"file": "fish_ask", "voice": "fish", "text": "今天吃白饭？"},
	{"file": "fish_shout", "voice": "fish", "text": "没饭了！"},
	{"file": "fish_sad", "voice": "fish", "text": "没饭了……"},
	{"file": "lumo_plain", "voice": "lumo", "text": "去仓库看看。"},
	{"file": "lumo_mixed", "voice": "lumo", "text": "钢板 Steel 12 块，不够。"},
	{"file": "fish_long", "voice": "fish", "text": "警告：左舷破口，氧气在漏！快去堵上。"},
]


func _init() -> void:
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var started := Time.get_ticks_msec()
	print("== 哔哔啵啵语音预览 ==")
	for entry in CASES:
		var text := str(entry["text"])
		var voice := str(entry["voice"])
		var t0 := Time.get_ticks_msec()
		var samples := BibiVoice.synth(text, {"voice": voice})
		var synth_ms := Time.get_ticks_msec() - t0
		var stream := BibiVoice.to_stream(samples)
		var path := OUT_DIR.path_join(str(entry["file"]) + ".wav")
		var err := stream.save_to_wav(path)
		print("%-12s %s  %d 采样（%.2f 秒）  合成 %d ms  峰值 %.3f  RMS %.4f  %s" % [
			str(entry["file"]), voice, samples.size(),
			float(samples.size()) / float(BibiVoice.DEFAULT_SAMPLE_RATE),
			synth_ms, _peak(samples), _rms(samples),
			"写入 " + path if err == OK else "写盘失败 %d" % err])
	# 同字同声：同一个字哈希必须稳定，不同字尽量分散
	var a := BibiVoice.text_hash("饭")
	var b := BibiVoice.text_hash("饭")
	var c := BibiVoice.text_hash("船")
	print("哈希：饭=%d（两次一致 %s）　船=%d　口型序号 饭=%d 船=%d" % [
		a, str(a == b), c, a % BibiVoice.VOWELS.size(), c % BibiVoice.VOWELS.size()])
	print("分词：「钢板 Steel 12 块，不够。」→ %s" % str(BibiVoice.syllables("钢板 Steel 12 块，不够。")))
	print("输出目录 %s" % dir)
	print("总耗时 %d ms" % (Time.get_ticks_msec() - started))
	quit(0)


func _peak(samples: PackedFloat32Array) -> float:
	var m := 0.0
	for v in samples:
		m = maxf(m, absf(v))
	return m


func _rms(samples: PackedFloat32Array) -> float:
	if samples.is_empty():
		return 0.0
	var sum := 0.0
	for v in samples:
		sum += v * v
	return sqrt(sum / float(samples.size()))
