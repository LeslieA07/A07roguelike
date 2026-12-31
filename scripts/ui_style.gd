extends RefCounted
class_name UiStyle
## 全游戏统一的邪教朋克像素 UI 样式工具：
## - 自动优先加载 assets/fonts/ 下的像素字体，回退时关闭矢量抗锯齿以保持 480x270 硬边像素可读性。
## - 统一色板、带切角与铁铆钉的祭坛/晦龛像素面板、按钮、带描边/阴影文字和像素图标缓存。

const COL_BG := Color(0.058, 0.048, 0.044, 0.96)
const COL_BG_CURSE := Color(0.050, 0.036, 0.048, 0.98)
const COL_BRONZE := Color(0.56, 0.44, 0.30, 0.94)
const COL_BRONZE_DIM := Color(0.34, 0.28, 0.22, 0.90)
const COL_GOLD := Color(0.93, 0.76, 0.44, 1.0)
const COL_GOLD_BRIGHT := Color(1.0, 0.91, 0.66, 1.0)
const COL_CRIMSON := Color(0.84, 0.32, 0.24, 1.0)
const COL_CURSE := Color(0.86, 0.44, 0.64, 1.0)
const COL_MEDIA := Color(0.68, 0.88, 0.94, 1.0)
const COL_INK := Color(0.96, 0.91, 0.80, 1.0)
const COL_INK_MUTED := Color(0.72, 0.67, 0.60, 1.0)
const COL_SHADOW := Color(0.03, 0.022, 0.018, 0.88)

static var _font_regular: Font
static var _font_bold: Font
static var _has_custom_pixel_font := false
static var _icons: Dictionary = {}


static func font() -> Font:
	if _font_regular == null:
		_font_regular = _load_pixel_font(false)
	return _font_regular


static func font_bold() -> Font:
	if _font_bold == null:
		_font_bold = _load_pixel_font(true)
	return _font_bold


static func _load_pixel_font(bold: bool) -> Font:
	# 优先加载 assets/fonts/ 中的自定义像素字体（支持 .ttf / .otf）
	var dir := DirAccess.open("res://assets/fonts")
	if dir != null:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if not dir.current_is_dir():
				var low := fname.to_lower()
				if low.ends_with(".ttf") or low.ends_with(".otf"):
					var path := "res://assets/fonts/" + fname
					var ff: FontFile = null
					if ResourceLoader.exists(path):
						ff = load(path) as FontFile
					if ff == null:
						ff = FontFile.new()
						ff.load_dynamic_font(path)
					if ff != null:
						ff.antialiasing = TextServer.FONT_ANTIALIASING_NONE
						ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
						ff.hinting = TextServer.HINTING_NORMAL
						_has_custom_pixel_font = true
						return ff
			fname = dir.get_next()
		dir.list_dir_end()

	# 无外部像素字体时，使用微软雅黑 + 关闭抗锯齿/子像素定位，配合 12px 像素吸附呈现严格硬边且笔画完整的像素中文
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
	sf.font_weight = 400
	sf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	sf.hinting = TextServer.HINTING_NORMAL
	sf.force_autohinter = false
	return sf


static func icon(name: String) -> Texture2D:
	if _icons.has(name):
		return _icons[name] as Texture2D
	var res_path := "res://assets/ui/%s.png" % name
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_icons[name] = tex
	return tex


static func type_color(kind: String) -> Color:
	match kind:
		"恩典":
			return Color(0.96, 0.80, 0.48)
		"妄念":
			return Color(0.94, 0.48, 0.38)
		"一体":
			return Color(0.60, 0.82, 0.94)
		"补给":
			return Color(0.64, 0.86, 0.62)
		"诅咒":
			return COL_CURSE
		_:
			return Color(0.80, 0.76, 0.70)


static func relic_icon_name(kind: String) -> String:
	match kind:
		"恩典":
			return "icon_relic_grace"
		"妄念":
			return "icon_relic_delusion"
		"一体":
			return "icon_relic_unity"
		"诅咒":
			return "icon_relic_curse"
		_:
			return "icon_relic_supply"


static func draw_altar_panel(canvas: CanvasItem, rect: Rect2, accent: Color = COL_GOLD, alpha: float = 1.0, bg: Color = COL_BG) -> void:
	var x := roundf(rect.position.x)
	var y := roundf(rect.position.y)
	var w := roundf(rect.size.x)
	var h := roundf(rect.size.y)
	if w <= 4.0 or h <= 4.0 or alpha <= 0.001:
		return
	# 硬像素投影
	canvas.draw_rect(Rect2(x + 2.0, y + 3.0, w, h), Color(0.0, 0.0, 0.0, 0.42 * alpha))
	# 主体切角填充（上下左右各收 1px 切角）
	var fill := Color(bg.r, bg.g, bg.b, bg.a * alpha)
	canvas.draw_rect(Rect2(x + 1.0, y, w - 2.0, h), fill)
	canvas.draw_rect(Rect2(x, y + 1.0, w, h - 2.0), fill)
	# 暗铜外框（四条独立像素线，保留四角 1px 切角）
	var border := Color(COL_BRONZE.r, COL_BRONZE.g, COL_BRONZE.b, COL_BRONZE.a * alpha)
	canvas.draw_rect(Rect2(x + 1.0, y, w - 2.0, 1.0), Color(accent.r, accent.g, accent.b, 0.90 * alpha))
	canvas.draw_rect(Rect2(x + 1.0, y + h - 1.0, w - 2.0, 1.0), border)
	canvas.draw_rect(Rect2(x, y + 1.0, 1.0, h - 2.0), border)
	canvas.draw_rect(Rect2(x + w - 1.0, y + 1.0, 1.0, h - 2.0), border)
	# 内缩细框
	if w >= 16.0 and h >= 16.0:
		canvas.draw_rect(Rect2(x + 3.0, y + 3.0, w - 6.0, h - 6.0), Color(accent.r, accent.g, accent.b, 0.16 * alpha), false, 1.0)
	# 四角暗金铁铆钉
	var rivet := Color(accent.r, accent.g, accent.b, 0.85 * alpha)
	var rivet_shadow := Color(0.04, 0.03, 0.025, 0.85 * alpha)
	for pt in [
		Vector2(x + 2.0, y + 2.0),
		Vector2(x + w - 4.0, y + 2.0),
		Vector2(x + 2.0, y + h - 4.0),
		Vector2(x + w - 4.0, y + h - 4.0),
	]:
		canvas.draw_rect(Rect2(pt.x, pt.y + 1.0, 2.0, 2.0), rivet_shadow)
		canvas.draw_rect(Rect2(pt.x, pt.y, 2.0, 2.0), rivet)


static func draw_curse_panel(canvas: CanvasItem, rect: Rect2, alpha: float = 1.0, time: float = 0.0) -> void:
	var x := roundf(rect.position.x)
	var y := roundf(rect.position.y)
	var w := roundf(rect.size.x)
	var h := roundf(rect.size.y)
	var pulse := 0.5 + 0.5 * sin(time * 2.6)
	# 外缘微弱诅咒脉动光晕
	canvas.draw_rect(Rect2(x - 1.0, y - 1.0, w + 2.0, h + 2.0), Color(COL_CURSE.r, COL_CURSE.g, COL_CURSE.b, (0.14 + 0.12 * pulse) * alpha), false, 1.0)
	draw_altar_panel(canvas, rect, COL_CURSE, alpha, COL_BG_CURSE)
	# 边缘裂纹缺口（仪式破损感）
	var crack := Color(0.04, 0.02, 0.04, 0.96 * alpha)
	canvas.draw_rect(Rect2(x + roundf(w * 0.22), y, 3.0, 2.0), crack)
	canvas.draw_rect(Rect2(x + roundf(w * 0.76), y + h - 2.0, 4.0, 2.0), crack)
	canvas.draw_rect(Rect2(x, y + roundf(h * 0.42), 2.0, 3.0), crack)
	canvas.draw_rect(Rect2(x + w - 2.0, y + roundf(h * 0.58), 2.0, 3.0), crack)


static func draw_compact_box(canvas: CanvasItem, rect: Rect2, accent: Color, alpha: float = 1.0, fill_color: Color = Color(0.045, 0.038, 0.034, 0.86)) -> void:
	var x := roundf(rect.position.x)
	var y := roundf(rect.position.y)
	var w := roundf(rect.size.x)
	var h := roundf(rect.size.y)
	if w <= 2.0 or h <= 2.0 or alpha <= 0.001:
		return
	var fill := Color(fill_color.r, fill_color.g, fill_color.b, fill_color.a * alpha)
	canvas.draw_rect(Rect2(x + 1.0, y, w - 2.0, h), fill)
	canvas.draw_rect(Rect2(x, y + 1.0, w, h - 2.0), fill)
	var edge := Color(accent.r, accent.g, accent.b, 0.45 * alpha)
	canvas.draw_rect(Rect2(x + 1.0, y, w - 2.0, 1.0), Color(accent.r, accent.g, accent.b, 0.88 * alpha))
	canvas.draw_rect(Rect2(x + 1.0, y + h - 1.0, w - 2.0, 1.0), edge)
	canvas.draw_rect(Rect2(x, y + 1.0, 1.0, h - 2.0), edge)
	canvas.draw_rect(Rect2(x + w - 1.0, y + 1.0, 1.0, h - 2.0), edge)


static func _has_cjk(text: String) -> bool:
	for i in text.length():
		if text.unicode_at(i) > 0x2E7F:
			return true
	return false


static func snap_size(font_size: int, text: String = "") -> int:
	if _has_custom_pixel_font:
		return font_size
	# 微软雅黑关闭抗锯齿后，中文在 12px 起笔画完整对称、无灰边且呈纯正硬边像素感；纯 ASCII 短标可保持小号
	if font_size < 12 and (text.is_empty() or _has_cjk(text)):
		return 12
	return font_size


static func draw_text_shadow(canvas: CanvasItem, f: Font, pos: Vector2, text: String, align: HorizontalAlignment, width: float, font_size: int, color: Color, shadow_alpha: float = 0.85) -> void:
	var p := Vector2(roundf(pos.x), roundf(pos.y))
	var sz := snap_size(font_size, text)
	if shadow_alpha > 0.001:
		canvas.draw_string(f, p + Vector2(1.0, 1.0), text, align, width, sz, Color(COL_SHADOW.r, COL_SHADOW.g, COL_SHADOW.b, color.a * shadow_alpha))
	canvas.draw_string(f, p, text, align, width, sz, color)


static func draw_icon(canvas: CanvasItem, name: String, pos: Vector2, modulate: Color = Color.WHITE) -> void:
	var tex := icon(name)
	if tex != null:
		canvas.draw_texture(tex, Vector2(roundf(pos.x), roundf(pos.y)), modulate)
