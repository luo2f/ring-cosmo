## Ring Cosmo · 名册头像槽：把「头部 + 附加组件」画进任意矩形
## 现状：只画头部底图（Heads_Blank/<variant>/<gender>/normal_south.png），无五官、无附加组件。
## 空间约定：槽 56×56，头部本体 40×40 居中，四周各 8px 留给外扩件（发型 / 帽子 / 耳 / 饰件 / 尾）。
## 分层头像做好后只改 _draw_components()，调用方（CrewPanel 等）不动。
extends RefCounted
class_name PawnPortrait

const SLOT_SIZE := 56.0
const HEAD_SIZE := 40.0
const HEAD_TEX_DIR := "res://art/placeholders/pawn_ratkin/face/Heads_Blank/"
const HEAD_VARIANT := "Ratkinhead"

static var _cache: Dictionary = {}
static var _regions: Dictionary = {}


## 在 slot 内画一个乘员头像；slot 为正方形时观感最佳
static func draw(ci: CanvasItem, slot: Rect2, pawn: Pawn) -> void:
	if ci == null or pawn == null:
		return
	var head := head_rect_in(slot)
	_draw_head(ci, head, pawn)
	_draw_components(ci, slot, head, pawn)


## 槽内头部本体的矩形（居中、固定 40×40）
static func head_rect_in(slot: Rect2) -> Rect2:
	return Rect2(
		slot.position + (slot.size - Vector2(HEAD_SIZE, HEAD_SIZE)) * 0.5,
		Vector2(HEAD_SIZE, HEAD_SIZE))


static func head_texture(gender: String) -> Texture2D:
	var folder := "Female" if gender.to_lower() == "female" else "Male"
	if _cache.has(folder):
		return _cache[folder] as Texture2D
	var path := "%s%s/%s/normal_south.png" % [HEAD_TEX_DIR, HEAD_VARIANT, folder]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_cache[folder] = tex
	return tex


## 原图 512×512，头部实际只占中间约 28%×34%；整图缩放会缩成一个点。
## 用 alpha 非透明边界裁切，缓存 region，画时保持比例填满头部区。
static func head_region(gender: String) -> Rect2:
	var folder := "Female" if gender.to_lower() == "female" else "Male"
	if _regions.has(folder):
		return _regions[folder] as Rect2
	var tex := head_texture(gender)
	var region := Rect2()
	if tex != null:
		var img := tex.get_image()
		if img != null:
			region = img.get_used_rect()
		if region.size.x <= 0.0 or region.size.y <= 0.0:
			region = Rect2(Vector2.ZERO, tex.get_size())
	_regions[folder] = region
	return region


static func _draw_head(ci: CanvasItem, rect: Rect2, pawn: Pawn) -> void:
	var tex := head_texture(pawn.gender)
	if tex == null:
		return
	var region := head_region(pawn.gender)
	if region.size.x <= 0.0 or region.size.y <= 0.0:
		return
	var fit := minf(rect.size.x / region.size.x, rect.size.y / region.size.y)
	var draw_size := region.size * fit
	var target := Rect2(rect.position + (rect.size - draw_size) * 0.5, draw_size)
	ci.draw_texture_rect_region(tex, target, region)


## 附加组件挂载点：分层头像尚未实现，此处留空。
## 接入时在此按 pawn 的头发 / 耳 / 饰件 / 尾逐层绘制，坐标基准 = head 矩形，
## 允许越出 head 到 slot 的 8px 余量；不改调用方。
static func _draw_components(_ci: CanvasItem, _slot: Rect2, _head: Rect2, _pawn: Pawn) -> void:
	pass
