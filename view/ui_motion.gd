## Ring Cosmo · 底部面板弹出动效
## 统一「自下向上滑入」的位移、时长与缓动：24px / 0.16s / cubic ease-out。
## 四种载体形态不同（节点 position、内部偏移量、底边内缩），故拆两个入口：
## 直接动 Control，或补一个 float 由调用方在自己的 setter 里重排布局。
## 新增底部面板一律走这里；改滑入参数只改本文件两个常量。
extends RefCounted
class_name UiMotion

## 起步位移（像素）
const SLIDE_DIST := 24.0
## 补间时长（秒）
const SLIDE_TIME := 0.16


## 把一个 float 从 from 补到 to；调用方在 setter 里重排自己的布局。
static func tween_value(host: Node, setter: Callable, from: float, to: float) -> Tween:
	var tw := host.create_tween()
	tw.tween_method(setter, from, to, SLIDE_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return tw


## Control 版：本体先下移 dist，再滑回原位。返回 Tween 供调用方中途取消。
static func slide_up(ctl: Control, dist: float = SLIDE_DIST) -> Tween:
	var target := ctl.position.y
	ctl.position.y = target + dist
	return tween_value(ctl, func(v: float) -> void: ctl.position.y = v, target + dist, target)
