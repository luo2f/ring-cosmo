## Ring Cosmo · 乘员行为日志
## 设置里的「输出乘员行为日志」开关打开后，按 tick 记录每个乘员处于哪种行为，
## 关闭（或自运行到点）时落一份 txt：user://logs/behavior_<时间>.txt。
## 记录键：sleep / operate / use（设施使用动词）、move（玩家命令赶路）、build（建造）、
## wander / nap / loiter（闲置行为）、idle（空闲）。
## 红线：纯数据 RefCounted，不碰 Node；文件只在 flush 时写一次。
class_name BehaviorLog
extends RefCounted

## 中文标签：日志里可读，键仍是程序键
const KEY_LABELS: Dictionary = {
	"sleep": "睡觉", "operate": "操作设施", "use": "使用设施", "eat": "进食",
	"move": "移动（赶路）", "build": "建造", "wander": "散步", "nap": "小憩",
	"loiter": "发呆", "recreation": "娱乐", "idle": "空闲", "work": "工作中",
}

var entries: Dictionary = {}   # pawn 标签 -> {key -> ticks}


func record(pawn_label: String, key: String, ticks: int = 1) -> void:
	var per: Dictionary = entries.get_or_add(pawn_label, {})
	per[key] = int(per.get(key, 0)) + ticks


## 汇总写出。返回写入的路径；失败返回空串。
## total_ticks：记录覆盖的模拟 tick 数（调用方传 clock.tick，避免按记录条数重复累计）
func flush(headline: String, total_ticks: int = 0) -> String:
	var dir := "user://logs"
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(" ", "_").replace(":", "-")
	var path := "%s/behavior_%s.txt" % [dir, stamp]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	var total_s := float(total_ticks) / 30.0
	file.store_line("乘员行为日志　%s" % headline)
	file.store_line("记录时长：共 %d ticks（30 ticks/现实秒 @1x）≈ %.1f 现实秒" % [total_ticks, total_s])
	file.store_line("")
	for pawn_label in entries.keys():
		var per: Dictionary = entries[pawn_label]
		var pawn_total := 0
		for key in per.keys():
			pawn_total += int(per[key])
		file.store_line("【%s】 共 %d ticks（%.1f%% 时间有记录）" % [
			pawn_label, pawn_total,
			100.0 * float(pawn_total) / maxf(1.0, float(total_ticks))])
		# 占比从高到低排
		var keys := per.keys()
		keys.sort_custom(func(a: String, b: String) -> bool:
			return int(per[a]) > int(per[b]))
		for key in keys:
			var ticks := int(per[key])
			file.store_line("  %-10s %8d ticks　%6.1f%%　≈ %.1f 现实秒" % [
				str(KEY_LABELS.get(key, key)), ticks,
				100.0 * float(ticks) / maxf(1.0, float(pawn_total)),
				float(ticks) / 30.0])
		file.store_line("")
	file.close()
	return path
