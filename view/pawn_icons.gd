## Ring Cosmo · 乘员名册小图标（性别 / 芯片 / 种族）
## 16×16 程序化像素图，ImageTexture 首次生成后静态缓存。
## 不用 Unicode 符号：自定义字体缺字形会显示成方框。
## 三列统一几何语言：1px 硬边、16×16 居中、同一描边色系。
## 种族为菱形环 + 中心徽记，形状按种族名映射，不含文字。
extends RefCounted
class_name PawnIcons

const SIZE := 16
const C_MALE := Color(0.56, 0.78, 1.0)
const C_FEMALE := Color(1.0, 0.62, 0.80)
const C_CHIP_ON := Color(0.45, 0.82, 1.0)
const C_CHIP_OFF := Color(0.44, 0.48, 0.54)
const C_RACE_EDGE := Color(0.60, 0.71, 0.84)
const C_RACE_CORE := Color(0.86, 0.92, 0.99)

## 种族徽记形状：0 菱形 / 1 三角 / 2 方块。未登记的种族走 0。
const RACE_SHAPE := {"human": 0, "ratkin": 1, "android": 2, "robot": 2}
const SHAPE_DIAMOND := 0
const SHAPE_TRIANGLE := 1
const SHAPE_SQUARE := 2

static var _cache: Dictionary = {}


## 性别：♂ 圆环 + 右上斜箭 / ♀ 圆环 + 下方十字
static func draw_sex(ci: CanvasItem, rect: Rect2, gender: String) -> void:
	var suffix := "female" if gender.to_lower() == "female" else "male"
	_blit(ci, rect, "sex|" + suffix)


## 芯片：方块 + 两侧引脚；有芯片亮青，无芯片灰
static func draw_chip(ci: CanvasItem, rect: Rect2, has_chip: bool) -> void:
	_blit(ci, rect, "chip|" + ("1" if has_chip else "0"))


## 种族：六边形环 + 中心徽记；形状取自 RACE_SHAPE，未登记走菱形
static func draw_race(ci: CanvasItem, rect: Rect2, race_key: String) -> void:
	var shape: int = int(RACE_SHAPE.get(race_key.to_lower(), SHAPE_DIAMOND))
	_blit(ci, rect, "race|%d" % shape)


static func _blit(ci: CanvasItem, rect: Rect2, key: String) -> void:
	if ci == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var tex := _texture(key)
	if tex == null:
		return
	ci.draw_texture_rect(tex, rect, false, Color.WHITE)


static func _texture(key: String) -> Texture2D:
	if _cache.has(key):
		return _cache[key] as Texture2D
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match key:
		"sex|male":
			_paint_male(img)
		"sex|female":
			_paint_female(img)
		"chip|1":
			_paint_chip(img, C_CHIP_ON)
		"chip|0":
			_paint_chip(img, C_CHIP_OFF)
		_:
			var shape := int(key.get_slice("|", 1)) if key.begins_with("race|") else SHAPE_DIAMOND
			_paint_race(img, shape)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _paint_male(img: Image) -> void:
	_ring(img, 6.2, 9.8, 4.3, 1.7, C_MALE)
	_line(img, 9, 7, 13, 3, C_MALE)
	_line(img, 13, 3, 9, 3, C_MALE)
	_line(img, 13, 3, 13, 7, C_MALE)


static func _paint_female(img: Image) -> void:
	_ring(img, 8.0, 6.2, 3.9, 1.7, C_FEMALE)
	_line(img, 8, 10, 8, 14, C_FEMALE)
	_line(img, 5, 12, 11, 12, C_FEMALE)


static func _paint_chip(img: Image, color: Color) -> void:
	# 本体：3..12 × 4..11 空心方框，1px 硬边
	for x in range(3, 13):
		_px(img, x, 4, color)
		_px(img, x, 11, color)
	for y in range(4, 12):
		_px(img, 3, y, color)
		_px(img, 12, y, color)
	# 引脚：上 3、下 3、左右各 2
	var pins_x: Array[int] = [5, 8, 11]
	for x in pins_x:
		_line(img, x, 1, x, 3, color)
		_line(img, x, 12, x, 14, color)
	var pins_y: Array[int] = [6, 9]
	for y in pins_y:
		_line(img, 1, y, 2, y, color)
		_line(img, 13, y, 14, y, color)


## 种族：菱形环 + 中心徽记。三列几何语言分工：性别圆环 / 种族菱形 / 芯片方框。
static func _paint_race(img: Image, shape: int) -> void:
	_diamond_outline(img, 8.0, 8.0, 6.5, C_RACE_EDGE)
	for y in range(SIZE):
		for x in range(SIZE):
			var dx := float(x) + 0.5 - 8.0
			var dy := float(y) + 0.5 - 8.0
			var hit := false
			match shape:
				SHAPE_TRIANGLE:
					hit = dy >= -2.4 and dy <= 2.0 and absf(dx) <= (dy + 2.4) * 0.55
				SHAPE_SQUARE:
					hit = absf(dx) <= 1.9 and absf(dy) <= 1.9
				_:
					hit = dx * dx + dy * dy <= 2.0 * 2.0
			if hit:
				_px(img, x, y, C_RACE_CORE)


## 菱形描边：内部取曼哈顿半径 r 的菱形，边界取内部中 8 邻域含外部的像素，保证斜边连续不断点
static func _diamond_outline(img: Image, cx: float, cy: float, r: float, color: Color) -> void:
	for y in range(SIZE):
		for x in range(SIZE):
			if not _diamond_inside(x, y, cx, cy, r):
				continue
			var edge := false
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					if ox == 0 and oy == 0:
						continue
					if not _diamond_inside(x + ox, y + oy, cx, cy, r):
						edge = true
						break
				if edge:
					break
			if edge:
				_px(img, x, y, color)


static func _diamond_inside(x: int, y: int, cx: float, cy: float, r: float) -> bool:
	return absf(float(x) + 0.5 - cx) + absf(float(y) + 0.5 - cy) <= r


static func _px(img: Image, x: int, y: int, color: Color) -> void:
	if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
		return
	if color.a >= 1.0:
		img.set_pixel(x, y, color)
		return
	img.set_pixel(x, y, img.get_pixel(x, y).blend(color))


static func _ring(img: Image, cx: float, cy: float, r: float, thick: float, color: Color) -> void:
	for y in range(SIZE):
		for x in range(SIZE):
			var d := Vector2(float(x) + 0.5 - cx, float(y) + 0.5 - cy).length()
			if d <= r + 0.35 and d >= r - thick:
				_px(img, x, y, color)


static func _line(img: Image, x0: int, y0: int, x1: int, y1: int, color: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var x := x0
	var y := y0
	while true:
		_px(img, x, y, color)
		if x == x1 and y == y1:
			break
		var e2 := err * 2
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
