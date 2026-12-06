## Ring Cosmo · 世界时钟（M3）
## 用户定的节拍：30 ticks / 现实秒，1 游戏天 = 30000 ticks。
## 换算：1 游戏小时 = 1250 ticks = 41.7 现实秒；1 游戏天 = 1000 现实秒 ≈ 16.7 分钟。
## 「米/秒」类读数按现实秒（1x 速度）标定，时钟是叙事刻度，不反推物理速度。
## 红线：纯数据 RefCounted，不碰 Node；显示交给 view 层。
class_name WorldClock
extends RefCounted

const TICKS_PER_DAY: int = 30000
const TICKS_PER_HOUR: int = TICKS_PER_DAY / 24    # 1250
const HOURS_PER_DAY: int = 24
## 历法：1 月 = 30 天，1 年 = 12 月（360 天）。运行天数从这里除出年月日。
const DAYS_PER_MONTH: int = 30
const MONTHS_PER_YEAR: int = 12

## 自开局累计的 tick 数（不取模，跨天从这里除出来）
var tick: int = 0


## 推进 n 个 tick（1 tick = 1/30 现实秒）
func advance(amount: int) -> void:
	tick += amount


## 第几天（从 1 起）
func day() -> int:
	return tick / TICKS_PER_DAY + 1


## 当天已经走掉的 tick 数
func ticks_into_day() -> int:
	return tick % TICKS_PER_DAY


## 游戏小时（浮点，0.0 – 24.0），作息与日夜灯效直接用它
func hour_float() -> float:
	return float(ticks_into_day()) / float(TICKS_PER_HOUR)


## 游戏小时（整数）
func hour() -> int:
	return int(hour_float())


## 游戏分钟（整数）
func minute() -> int:
	var hf := hour_float()
	return int((hf - float(hour())) * 60.0)


## 顶栏第一行：「08：24」（用户定全角冒号）
func label_clock() -> String:
	return "%02d：%02d" % [hour(), minute()]


## 顶栏第二行：「本舰已安全运行x年x月x日」；不足 1 年不显年、不足 1 月不显月。
func label_run() -> String:
	var days := tick / TICKS_PER_DAY
	var years := days / (DAYS_PER_MONTH * MONTHS_PER_YEAR)
	var months := (days % (DAYS_PER_MONTH * MONTHS_PER_YEAR)) / DAYS_PER_MONTH
	var rest := days % DAYS_PER_MONTH
	if years > 0:
		return "本舰已安全运行%d年%d月%d日" % [years, months, rest]
	if months > 0:
		return "本舰已安全运行%d月%d日" % [months, rest]
	return "本舰已安全运行%d日" % rest
