## Ring Cosmo · 面板样式工厂
## 只封装「底色 + 1px 边框 + 圆角」这三步。content_margin 之类的差异仍由调用方补，
## 底色与边框色逐个传，像素结果与原手写 StyleBoxFlat 一致。
## 新增面板一律走这里，避免同一段四行在 11 个文件里各抄一遍。
extends RefCounted
class_name UiStyle


static func panel(bg: Color, border: Color, radius: int = 4) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	return style
