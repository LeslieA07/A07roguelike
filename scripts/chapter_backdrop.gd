extends Node2D
class_name ChapterBackdrop
## 第一章的程序化多层背景（含防眩晕视觉降噪与远景慢视差优化）：
## 1. 远景慢视差（Parallax）：远墙彩窗、远柱、拱龛与吊灯随镜头以约 0.68x 水平 / 0.82x 纵向慢速视差滑行
##    （严格裁剪在各房间格内，不越出实心封墙），而所有碰撞地形（solids/ladders/platforms/altar/door）保持 1.0x 精确锁定；
## 2. 栅栏频闪降噪：放大远景条石至 64×40、大幅压低砖缝与远柱对比度、拉宽柱距至 256px、减半并放慢浮尘微粒，
##    把高对比亮边集中留给“可站立石阶顶盖、单向薄栈板、铁梯与角色/敌人”。

const PARALLAX_SHIFT_X := 0.32
const PARALLAX_SHIFT_Y := 0.18
const PARALLAX_CLAMP_X := 28.0
const PARALLAX_CLAMP_Y := 14.0

var _room: Dictionary = {}
var _exit_open := false
var _altar_used := false
var _time := 0.0
var _solid_edges: Array[Dictionary] = []
var _last_cam_px := Vector2(240.0, 135.0)


func _ready() -> void:
	z_index = -10


func setup(room: Dictionary) -> void:
	_room = room
	_exit_open = false
	_altar_used = false
	_time = 0.0
	_rebuild_solid_edge_cache()
	queue_redraw()


func set_exit_open(open: bool) -> void:
	if _exit_open == open:
		return
	_exit_open = open
	queue_redraw()


func exit_open() -> bool:
	return _exit_open


func set_altar_used(used: bool) -> void:
	if _altar_used == used:
		return
	_altar_used = used
	queue_redraw()


func altar_used() -> bool:
	return _altar_used


func _current_cam_pos() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_2d()
		if cam != null:
			return Vector2(roundf(cam.position.x), roundf(cam.position.y))
	return _last_cam_px


func _parallax_offset_for_rect(rect: Rect2, cam_pos: Vector2) -> Vector2:
	var center := rect.get_center()
	var ox := clampf((cam_pos.x - center.x) * PARALLAX_SHIFT_X, -PARALLAX_CLAMP_X, PARALLAX_CLAMP_X)
	var oy := clampf((cam_pos.y - center.y) * PARALLAX_SHIFT_Y, -PARALLAX_CLAMP_Y, PARALLAX_CLAMP_Y)
	return Vector2(roundf(ox), roundf(oy))


func _process(delta: float) -> void:
	if _room.is_empty():
		return
	_time += delta
	_last_cam_px = _current_cam_pos()
	queue_redraw()


func _draw() -> void:
	if _room.is_empty():
		return
	var w: float = float(_room.get("width", 480.0))
	var h: float = float(_room.get("height", 270.0))
	var base_pal := _palette(str(_room.get("palette", "hall")))
	var cam_pos := _current_cam_pos()
	var cells: Array = _room.get("cells", [])
	if not cells.is_empty():
		_draw_layered_cells_world(w, h, cells, cam_pos)
	else:
		_draw_fallback_world(w, h, base_pal, cam_pos)

	if bool(_room.get("altar", false)) or _room.has("altar_pos"):
		_draw_altar(w, h, base_pal)
	_draw_solids(h, base_pal)
	_draw_ladders(base_pal)
	_draw_platforms(base_pal)
	if bool(_room.get("exit", true)):
		_draw_door(w, h, base_pal)
	_draw_motes(w, h, base_pal)


func _hash(a: int, b: int, c: int) -> float:
	return fposmod(sin(float(a) * 12.9898 + float(b) * 78.233 + float(c) * 37.719) * 43758.5453, 1.0)


func _clip_draw_rect(bounds: Rect2, r: Rect2, col: Color, filled: bool = true, line_w: float = -1.0) -> void:
	var clipped := bounds.intersection(r)
	if clipped.size.x <= 0.5 or clipped.size.y <= 0.5:
		return
	if filled:
		draw_rect(clipped, col)
	else:
		draw_rect(clipped, col, false, line_w)


func _zone_palette_for_cell(cell: Dictionary) -> Dictionary:
	var role := str(cell.get("role", "main"))
	if role == "altar":
		return _palette("event")
	if role == "elite_wing" or bool(cell.get("is_elite_wing", false)):
		return _palette("sanctum")
	var zone := str(cell.get("zone", ""))
	if zone == "belfry":
		return _palette("belfry")
	if zone == "crypt":
		return _palette("crypt")
	var gy := int(cell.get("gy", 1))
	if gy <= 0:
		return _palette("belfry")
	if gy >= 3:
		return _palette("crypt")
	return _palette("hall" if (int(cell.get("gx", 0)) + gy) % 2 == 0 else "gallery")


func _zone_palette_for_y(y: float, total_h: float, fallback_pal: Dictionary) -> Dictionary:
	if total_h <= 320.0:
		return fallback_pal
	var ratio := y / maxf(total_h, 1.0)
	if ratio < 0.28:
		return _palette("belfry")
	if ratio >= 0.72:
		return _palette("crypt")
	return fallback_pal


func _draw_layered_cells_world(w: float, h: float, cells: Array, cam_pos: Vector2) -> void:
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.035, 0.032, 0.042))
	for cell_v in cells:
		var cell: Dictionary = cell_v
		var rect: Rect2 = cell.get("rect", Rect2(0.0, 0.0, 480.0, 240.0))
		var pal := _zone_palette_for_cell(cell)
		var gy := int(cell.get("gy", 1))
		var gx := int(cell.get("gx", 0))
		var zone := str(cell.get("zone", "cloister"))
		var p_off := _parallax_offset_for_rect(rect, cam_pos)
		_draw_band_wall(rect, pal, gx, gy, p_off)
		if zone == "crypt" or gy >= 3:
			_draw_crypt_arches(rect, pal, gx, gy, p_off)
		elif zone == "belfry" or gy <= 0:
			_draw_belfry_windows(rect, pal, p_off)
		else:
			_draw_band_windows(rect, pal, p_off)
		_draw_band_pillars(rect, pal, gx, gy, p_off)
		_draw_band_lanterns(rect, pal, gx + gy * 7, p_off)


func _draw_fallback_world(w: float, h: float, base_pal: Dictionary, cam_pos: Vector2) -> void:
	var band_h := 240.0 if h > 320.0 else h
	var band_y := 0.0
	var row_idx := 0
	while band_y < h - 0.5:
		var cur_h := minf(band_h, h - band_y)
		var rect := Rect2(0.0, band_y, w, cur_h)
		var pal := _zone_palette_for_y(band_y + cur_h * 0.5, h, base_pal)
		var p_off := Vector2(roundf(clampf((cam_pos.x - w * 0.5) * 0.18, -32.0, 32.0)), 0.0) if w > 520.0 else Vector2.ZERO
		_draw_band_wall(rect, pal, 0, row_idx, p_off)
		if h > 320.0 and band_y + cur_h * 0.5 >= h * 0.72:
			_draw_crypt_arches(rect, pal, 0, row_idx, p_off)
		elif h > 320.0 and band_y + cur_h * 0.5 < h * 0.28:
			_draw_belfry_windows(rect, pal, p_off)
		else:
			_draw_band_windows(rect, pal, p_off)
		_draw_band_pillars(rect, pal, 0, row_idx, p_off)
		_draw_band_lanterns(rect, pal, row_idx * 5, p_off)
		band_y += cur_h
		row_idx += 1


func _draw_band_wall(rect: Rect2, pal: Dictionary, seed_x: int, seed_y: int, p_off: Vector2) -> void:
	var rx := rect.position.x
	var ry := rect.position.y
	var rw := rect.size.x
	var rh := rect.size.y
	draw_rect(rect, pal["bg"])
	var strips := 6
	var strip_h := rh / float(strips)
	for i in strips:
		var t := float(i) / float(strips)
		var strip_col := (pal["bg"] as Color).lerp(pal["wall_near"] as Color, t * 0.85)
		draw_rect(Rect2(rx, ry + float(i) * strip_h, rw, strip_h + 1.0), strip_col)

	# 远景大块条石（64×40 宽缓比例 + 低对比度暗缝 + 慢速视差，彻底消除跑动时的网格频闪感）
	var rows := maxi(int(floor(rh / 40.0)), 3)
	for row in rows:
		var y := ry + 8.0 + float(row) * 40.0 + p_off.y * 0.5
		if y >= ry + rh - 6.0:
			break
		var offset := 32.0 if (row + seed_y) % 2 == 1 else 0.0
		var col := -1
		while true:
			var x := rx + offset + float(col) * 64.0 + p_off.x
			if x >= rx + rw - 2.0:
				break
			var shade := 0.010 + 0.012 * _hash(col + seed_x * 11, row + seed_y * 7, 11)
			_clip_draw_rect(rect, Rect2(x + 1.0, y + 1.0, 62.0, 38.0), Color(1.0, 0.92, 0.84, shade))
			_clip_draw_rect(rect, Rect2(x + 1.0, y + 1.0, 62.0, 38.0), Color(0.0, 0.0, 0.0, 0.068), false, 1.0)
			col += 1

	for i in 4:
		var dark_y := ry + rh - 52.0 + float(i) * 13.0
		draw_rect(Rect2(rx, dark_y, rw, 13.0), Color(0.0, 0.0, 0.0, 0.05 + float(i) * 0.035))
	draw_rect(Rect2(rx, ry, rw, 14.0), Color(0.0, 0.0, 0.0, 0.14))


func _band_window_xs(rect: Rect2) -> Array[float]:
	var xs: Array[float] = []
	# 每间 480px 厅室精选 1~2 扇主高窗（间距拉宽至 232px），留出呼吸负空间，避免满墙高频亮斑
	var px := rect.position.x + 104.0
	while px + 52.0 < rect.end.x - 68.0:
		xs.append(px)
		px += 232.0
	return xs


func _draw_band_windows(rect: Rect2, pal: Dictionary, p_off: Vector2) -> void:
	var xs := _band_window_xs(rect)
	var glow := 0.5 + 0.5 * sin(_time * 0.95)
	var wy := roundf(rect.position.y + 52.0 + p_off.y)
	var floor_y := rect.end.y - 24.0
	var accent: Color = pal["accent"]
	var frame: Color = pal["pillar_dark"]
	for base_wx in xs:
		var wx := roundf(base_wx + p_off.x)
		if wx < rect.position.x + 18.0 or wx + 48.0 > rect.end.x - 18.0:
			continue
		var shaft_a := 0.028 + 0.012 * glow
		draw_colored_polygon(PackedVector2Array([
			Vector2(wx + 6.0, wy + 14.0), Vector2(wx + 42.0, wy + 14.0),
			Vector2(minf(wx + 86.0, rect.end.x - 18.0), floor_y), Vector2(wx + 10.0, floor_y),
		]), Color(accent.r, accent.g, accent.b, shaft_a))
		_clip_draw_rect(rect, Rect2(wx - 5.0, wy - 3.0, 58.0, 94.0), frame.lightened(0.04))
		_clip_draw_rect(rect, Rect2(wx - 2.0, wy - 9.0, 52.0, 6.0), pal["pillar_top"])
		_clip_draw_rect(rect, Rect2(wx + 6.0, wy - 15.0, 36.0, 6.0), pal["pillar_top"])
		_clip_draw_rect(rect, Rect2(wx + 14.0, wy - 19.0, 20.0, 4.0), pal["pillar_top"])
		_clip_draw_rect(rect, Rect2(wx, wy, 48.0, 86.0), (pal["glass_a"] as Color).darkened(0.12))
		_clip_draw_rect(rect, Rect2(wx + 6.0, wy, 36.0, 10.0), (pal["glass_b"] as Color).darkened(0.15))
		_clip_draw_rect(rect, Rect2(wx + 14.0, wy - 9.0, 20.0, 9.0), (pal["glass_b"] as Color).darkened(0.15))
		_clip_draw_rect(rect, Rect2(wx + 4.0, wy + 14.0, 17.0, 30.0), (pal["glass_c"] as Color).darkened(0.12))
		_clip_draw_rect(rect, Rect2(wx + 27.0, wy + 14.0, 17.0, 30.0), (pal["glass_a"] as Color).darkened(0.12))
		_clip_draw_rect(rect, Rect2(wx + 4.0, wy + 48.0, 17.0, 32.0), (pal["glass_b"] as Color).darkened(0.15))
		_clip_draw_rect(rect, Rect2(wx + 27.0, wy + 48.0, 17.0, 32.0), (pal["glass_c"] as Color).darkened(0.12))
		_clip_draw_rect(rect, Rect2(wx + 21.0, wy + 12.0, 2.0, 68.0), frame)
		_clip_draw_rect(rect, Rect2(wx, wy + 44.0, 48.0, 2.0), frame)
		_clip_draw_rect(rect, Rect2(wx - 8.0, wy + 86.0, 64.0, 4.0), pal["pillar"])


func _draw_belfry_windows(rect: Rect2, pal: Dictionary, p_off: Vector2) -> void:
	var xs := _band_window_xs(rect)
	var glow := 0.5 + 0.5 * sin(_time * 0.85 + 0.8)
	var wy := roundf(rect.position.y + 42.0 + p_off.y)
	var floor_y := rect.end.y - 24.0
	var accent: Color = pal["accent"]
	var frame: Color = pal["pillar_dark"]
	_clip_draw_rect(rect, Rect2(rect.position.x + 24.0, rect.position.y + 28.0 + p_off.y * 0.5, rect.size.x - 48.0, 5.0), frame)
	for base_wx in xs:
		var wx := roundf(base_wx + p_off.x)
		if wx < rect.position.x + 18.0 or wx + 44.0 > rect.end.x - 18.0:
			continue
		draw_colored_polygon(PackedVector2Array([
			Vector2(wx + 8.0, wy + 8.0), Vector2(wx + 36.0, wy + 8.0),
			Vector2(minf(wx + 72.0, rect.end.x - 18.0), floor_y), Vector2(wx + 12.0, floor_y),
		]), Color(accent.r, accent.g, accent.b, 0.032 + 0.012 * glow))
		_clip_draw_rect(rect, Rect2(wx - 2.0, wy - 4.0, 48.0, 106.0), frame)
		_clip_draw_rect(rect, Rect2(wx + 4.0, wy - 12.0, 36.0, 8.0), pal["pillar_top"])
		_clip_draw_rect(rect, Rect2(wx + 2.0, wy, 40.0, 98.0), (pal["glass_a"] as Color).darkened(0.14))
		_clip_draw_rect(rect, Rect2(wx + 6.0, wy + 6.0, 14.0, 86.0), (pal["glass_c"] as Color).darkened(0.14))
		_clip_draw_rect(rect, Rect2(wx + 24.0, wy + 6.0, 14.0, 86.0), (pal["glass_b"] as Color).darkened(0.18))
		_clip_draw_rect(rect, Rect2(wx + 21.0, wy, 2.0, 98.0), frame)
		_clip_draw_rect(rect, Rect2(wx + 2.0, wy + 48.0, 40.0, 2.0), frame)
		_clip_draw_rect(rect, Rect2(wx - 6.0, wy + 98.0, 56.0, 4.0), pal["pillar_top"])


func _draw_crypt_arches(rect: Rect2, pal: Dictionary, gx: int, gy: int, p_off: Vector2) -> void:
	var xs := _band_window_xs(rect)
	var wy := roundf(rect.position.y + 68.0 + p_off.y)
	var niche_dark: Color = (pal["bg"] as Color).darkened(0.28)
	var arch_col: Color = pal["pillar_dark"]
	var bone_col := Color(0.34, 0.32, 0.30, 0.30)
	for i in xs.size():
		var wx := roundf(xs[i] + p_off.x)
		if wx < rect.position.x + 18.0 or wx + 52.0 > rect.end.x - 18.0:
			continue
		_clip_draw_rect(rect, Rect2(wx - 4.0, wy - 4.0, 56.0, 88.0), arch_col)
		_clip_draw_rect(rect, Rect2(wx + 4.0, wy - 10.0, 40.0, 6.0), pal["pillar"])
		_clip_draw_rect(rect, Rect2(wx, wy, 48.0, 82.0), niche_dark)
		for shelf in 3:
			var sy := wy + 22.0 + float(shelf) * 24.0
			_clip_draw_rect(rect, Rect2(wx + 3.0, sy, 42.0, 3.0), arch_col.lightened(0.06))
			for k in 3:
				if _hash(gx + i, gy + shelf, k + 19) > 0.35:
					var bx := wx + 6.0 + float(k) * 13.0
					_clip_draw_rect(rect, Rect2(bx, sy - 7.0, 9.0, 7.0), bone_col)


func _draw_band_pillars(rect: Rect2, pal: Dictionary, _gx: int, _gy: int, p_off: Vector2) -> void:
	## 远景承重柱：间距拉宽至 256px，压暗退入背景雾气中，消除跑动时的竖条栅栏晃眼感。
	var base_px := rect.position.x + 56.0
	var top_y := rect.position.y + 34.0
	var bot_y := rect.end.y - 34.0
	var ph := maxf(bot_y - top_y, 48.0)
	var bg_col: Color = pal["bg"]
	var pillar_col: Color = (pal["pillar"] as Color).lerp(bg_col, 0.36)
	var top_col: Color = (pal["pillar_top"] as Color).lerp(bg_col, 0.32)
	while base_px + 22.0 < rect.end.x - 42.0:
		var px := roundf(base_px + p_off.x * 0.85)
		if px >= rect.position.x + 16.0 and px + 22.0 <= rect.end.x - 16.0:
			_clip_draw_rect(rect, Rect2(px, top_y, 20.0, ph), pillar_col)
			_clip_draw_rect(rect, Rect2(px, top_y, 2.0, ph), pillar_col.lightened(0.06))
			_clip_draw_rect(rect, Rect2(px + 18.0, top_y, 2.0, ph), pillar_col.darkened(0.16))
			_clip_draw_rect(rect, Rect2(px - 3.0, top_y - 6.0, 26.0, 6.0), top_col)
			_clip_draw_rect(rect, Rect2(px - 3.0, bot_y - 5.0, 26.0, 7.0), top_col)
		base_px += 256.0


func _draw_band_lanterns(rect: Rect2, pal: Dictionary, idx_seed: int, p_off: Vector2) -> void:
	var base_px := rect.position.x + 216.0
	var hang_top := rect.position.y + 8.0
	var idx := idx_seed
	var lantern: Color = pal["lantern"]
	while base_px + 16.0 < rect.end.x - 56.0:
		var px := roundf(base_px + p_off.x * 0.7)
		if px >= rect.position.x + 20.0 and px + 16.0 <= rect.end.x - 20.0:
			var cx := px + 8.0
			var sway := roundf(sin(_time * 0.85 + float(idx) * 0.9) * 1.0)
			_clip_draw_rect(rect, Rect2(cx - 1.0, hang_top, 2.0, 36.0), pal["pillar_dark"])
			var lx := cx - 5.0 + sway
			var ly := hang_top + 36.0
			var pulse := 0.5 + 0.5 * sin(_time * 2.4 + float(idx) * 1.7)
			draw_circle(Vector2(lx + 5.0, ly + 8.0), 14.0 + 2.0 * pulse, Color(lantern.r, lantern.g, lantern.b, 0.042 + 0.025 * pulse))
			_clip_draw_rect(rect, Rect2(lx + 1.0, ly, 8.0, 14.0), lantern.darkened(0.35))
			_clip_draw_rect(rect, Rect2(lx + 2.0, ly + 2.0, 6.0, 10.0), lantern)
			_clip_draw_rect(rect, Rect2(lx + 3.0, ly + 4.0, 4.0, 6.0), lantern.lerp(Color(1.0, 1.0, 0.92), 0.40 + 0.20 * pulse))
		base_px += 256.0
		idx += 1


func _draw_altar(w: float, _h: float, base_pal: Dictionary) -> void:
	var pal := _palette("event") if _room.has("cells") else base_pal
	var apos: Vector2 = _room.get("altar_pos", Vector2(roundf(w * 0.5), 238.0))
	var cx := roundf(apos.x)
	var floor_y := roundf(apos.y)
	var pulse := 0.5 + 0.5 * sin(_time * 3.6)
	if not _altar_used:
		draw_circle(Vector2(cx, floor_y - 40.0), 46.0 + 3.0 * pulse, Color(0.86, 0.74, 1.0, 0.045))
		draw_circle(Vector2(cx, floor_y - 40.0), 24.0 + 2.0 * pulse, Color(0.98, 0.86, 1.0, 0.075))
	draw_rect(Rect2(cx - 34.0, floor_y - 26.0, 68.0, 26.0), (pal["pillar"] as Color).darkened(0.25))
	draw_rect(Rect2(cx - 40.0, floor_y - 32.0, 80.0, 6.0), pal["pillar_top"])
	draw_rect(Rect2(cx - 40.0, floor_y - 32.0, 80.0, 1.0), (pal["pillar_top"] as Color).lightened(0.22))
	draw_rect(Rect2(cx - 12.0, floor_y - 42.0, 24.0, 10.0), pal["pillar"])
	draw_rect(Rect2(cx - 16.0, floor_y - 45.0, 32.0, 4.0), pal["pillar_top"])
	for k in 3:
		var ox := -26.0 if k == 0 else (26.0 if k == 1 else 0.0)
		var hor := 12.0 if k == 2 else 8.0
		var base_y := (floor_y - 48.0) if k == 2 else (floor_y - 38.0)
		var candle_h := 16.0 if k == 2 else 12.0
		draw_rect(Rect2(cx + ox - 2.0, base_y, 4.0, candle_h), Color(0.86, 0.82, 0.74))
		if not _altar_used:
			var f := 0.5 + 0.5 * sin(_time * 4.2 + float(k) * 2.1)
			draw_circle(Vector2(cx + ox, base_y - 4.0), hor, Color(1.0, 0.78, 0.52, 0.07 + 0.04 * f))
			draw_rect(Rect2(cx + ox - 1.0, base_y - 5.0 - f * 2.0, 2.0, 5.0 + f * 2.0), Color(1.0, 0.86, 0.56, 0.95))
			draw_rect(Rect2(cx + ox - 1.0, base_y - 2.0, 1.0, 2.0), Color(1.0, 0.98, 0.86, 0.9))
		else:
			var wisp := roundf(sin(_time * 2.0 + float(k)) * 1.0)
			draw_rect(Rect2(cx + ox - 1.0 + wisp, base_y - 4.0, 1.0, 3.0), Color(0.62, 0.60, 0.68, 0.35))


func _rebuild_solid_edge_cache() -> void:
	_solid_edges.clear()
	var solids: Array = _room.get("solids", [])
	for i in solids.size():
		var r: Rect2 = solids[i]
		var top_open := true
		var bot_open := true
		var left_open := true
		var right_open := true
		for j in solids.size():
			if i == j:
				continue
			var o: Rect2 = solids[j]
			if absf(o.end.y - r.position.y) <= 1.0 and o.position.x <= r.position.x + 1.0 and o.end.x >= r.end.x - 1.0:
				top_open = false
			if absf(o.position.y - r.end.y) <= 1.0 and o.position.x <= r.position.x + 1.0 and o.end.x >= r.end.x - 1.0:
				bot_open = false
			if absf(o.end.x - r.position.x) <= 1.0 and o.position.y <= r.position.y + 1.0 and o.end.y >= r.end.y - 1.0:
				left_open = false
			if absf(o.position.x - r.end.x) <= 1.0 and o.position.y <= r.position.y + 1.0 and o.end.y >= r.end.y - 1.0:
				right_open = false
		_solid_edges.append({
			"top": top_open,
			"bottom": bot_open,
			"left": left_open,
			"right": right_open,
		})


func _draw_solids(total_h: float, base_pal: Dictionary) -> void:
	var solids: Array = _room.get("solids", [])
	if _solid_edges.size() != solids.size():
		_rebuild_solid_edge_cache()
	for idx in solids.size():
		var r: Rect2 = solids[idx]
		var edges: Dictionary = _solid_edges[idx]
		var x := roundf(r.position.x)
		var top := roundf(r.position.y)
		var w := roundf(r.size.x)
		var bh := roundf(r.size.y)
		if w <= 0.0 or bh <= 0.0:
			continue
		var pal := _zone_palette_for_y(top + bh * 0.5, total_h, base_pal)
		var stone_dark: Color = pal["stone_dark"]
		var stone_main: Color = pal["stone"]
		var stone_light: Color = pal["stone_light"]
		var accent: Color = pal["accent"]

		draw_rect(Rect2(x, top, w, bh), stone_dark)
		var inset_top := 3.0 if bool(edges["top"]) else 0.0
		var inset_bot := 2.0 if bool(edges["bottom"]) else 0.0
		var inner_h := maxf(bh - inset_top - inset_bot, 0.0)
		if inner_h > 0.0:
			draw_rect(Rect2(x, top + inset_top, w, inner_h), stone_main)

		# 实心块内部砖缝大幅降对比度并拉宽至 36px，避免奔跑时地板内部竖缝刺眼闪烁
		var row := int(floor(top / 16.0))
		var y := top + 16.0
		while y < top + bh - 2.0:
			draw_rect(Rect2(x + 1.0, y, maxf(w - 2.0, 0.0), 1.0), Color(0.0, 0.0, 0.0, 0.095))
			var bx := x + (18.0 if row % 2 == 1 else 0.0)
			var seg_top := maxf(y - 15.0, top + inset_top)
			var seg_h := maxf(y - seg_top, 0.0)
			if seg_h > 1.0:
				while bx < x + w - 2.0:
					if bx > x + 2.0:
						draw_rect(Rect2(bx, seg_top, 1.0, seg_h), Color(0.0, 0.0, 0.0, 0.08))
					bx += 36.0
			row += 1
			y += 16.0

		# 可站立顶边：清晰平直的亮色石阶顶盖（无细碎高频亮斑，一眼识别落脚面）
		if bool(edges["top"]) and top > 4.0:
			draw_rect(Rect2(x, top, w, minf(3.0, bh)), stone_light)
			draw_rect(Rect2(x, top, w, 1.0), stone_light.lerp(accent, 0.30))
			if bh >= 12.0:
				var mx := x + 16.0
				var marks := 0
				while mx + 10.0 < x + w - 6.0 and marks < 16:
					draw_rect(Rect2(mx, top + 6.0, 8.0, 1.0), Color(accent.r, accent.g, accent.b, 0.16))
					mx += 48.0
					marks += 1

		if bool(edges["bottom"]) and top + bh < total_h - 2.0:
			draw_rect(Rect2(x, top + bh - minf(2.0, bh), w, minf(2.0, bh)), stone_dark.darkened(0.25))
			draw_rect(Rect2(x, top + bh, w, 5.0), Color(0.0, 0.0, 0.0, 0.34))

		if bool(edges["left"]) and x > 1.0:
			draw_rect(Rect2(x, top, minf(2.0, w), bh), stone_light.darkened(0.10))
			draw_rect(Rect2(x - 3.0, top, 3.0, bh), Color(0.0, 0.0, 0.0, 0.22))
		if bool(edges["right"]):
			draw_rect(Rect2(x + maxf(w - 2.0, 0.0), top, minf(2.0, w), bh), Color(0.0, 0.0, 0.0, 0.32))
			draw_rect(Rect2(x + w, top, 4.0, bh), Color(0.0, 0.0, 0.0, 0.24))


func _draw_ladders(pal: Dictionary) -> void:
	var ladders: Array = _room.get("ladders", [])
	var accent: Color = pal["accent"]
	var rail_dark := Color(0.10, 0.08, 0.07)
	var rail_main: Color = (pal["pillar_top"] as Color).lerp(Color(0.56, 0.44, 0.30), 0.45)
	var rail_hi: Color = rail_main.lerp(accent, 0.42)
	var rung_col: Color = Color(0.84, 0.72, 0.48).lerp(accent, 0.30)
	for l_v in ladders:
		var l: Dictionary = l_v
		var cx := roundf(float(l.get("x", 0.0)))
		var top_y := roundf(float(l.get("top_y", 174.0)))
		var bottom_y := roundf(float(l.get("bottom_y", 238.0)))
		var half_w := 7.0
		var lh := maxf(bottom_y - top_y, 8.0)
		draw_rect(Rect2(cx - half_w + 1.0, top_y, half_w * 2.0 - 2.0, lh), Color(0.0, 0.0, 0.0, 0.24))
		for side: float in [-1.0, 1.0]:
			var rx: float = cx + side * half_w - 1.0
			draw_rect(Rect2(rx - 1.0, top_y - 1.0, 4.0, lh + 1.0), rail_dark)
			draw_rect(Rect2(rx, top_y, 2.0, lh), rail_main)
			draw_rect(Rect2(rx, top_y, 1.0, lh), rail_hi)
			draw_rect(Rect2(rx - 1.0, top_y - 2.0, 4.0, 2.0), rung_col)
		var ry := top_y + 4.0
		while ry <= bottom_y - 4.0:
			draw_rect(Rect2(cx - half_w + 1.0, ry + 2.0, half_w * 2.0 - 2.0, 1.0), rail_dark)
			draw_rect(Rect2(cx - half_w + 1.0, ry, half_w * 2.0 - 2.0, 2.0), rung_col)
			draw_rect(Rect2(cx - half_w + 1.0, ry, half_w * 2.0 - 2.0, 1.0), Color(1.0, 0.96, 0.84, 0.55))
			ry += 10.0


func _draw_platforms(pal: Dictionary) -> void:
	var platforms: Array = _room.get("platforms", [])
	var accent: Color = pal["accent"]
	var top_edge: Color = Color(0.94, 0.80, 0.54).lerp(accent, 0.35)
	var plank: Color = Color(0.46, 0.33, 0.22).lerp(pal["pillar_top"] as Color, 0.35)
	var iron := Color(0.16, 0.14, 0.15)
	for p_v in platforms:
		var r: Rect2 = p_v
		var x := roundf(r.position.x)
		var y := roundf(r.position.y)
		var pw := roundf(r.size.x)
		var ph := maxf(roundf(r.size.y), 6.0)
		draw_rect(Rect2(x + 2.0, y + ph, maxf(pw - 4.0, 0.0), 2.0), Color(0.0, 0.0, 0.0, 0.34))
		draw_rect(Rect2(x, y, pw, ph), iron)
		draw_rect(Rect2(x + 1.0, y + 1.0, maxf(pw - 2.0, 0.0), maxf(ph - 3.0, 2.0)), plank)
		draw_rect(Rect2(x, y, pw, 2.0), top_edge)
		draw_rect(Rect2(x, y, pw, 1.0), Color(1.0, 0.96, 0.86, 0.68))
		var rx := x + 12.0
		while rx < x + pw - 8.0:
			draw_rect(Rect2(rx, y + 2.0, 1.0, ph - 3.0), Color(0.0, 0.0, 0.0, 0.28))
			rx += 22.0
		draw_rect(Rect2(x + 2.0, y + ph, 3.0, 4.0), iron)
		draw_rect(Rect2(x + 5.0, y + ph, 2.0, 2.0), iron)
		draw_rect(Rect2(x + pw - 5.0, y + ph, 3.0, 4.0), iron)
		draw_rect(Rect2(x + pw - 7.0, y + ph, 2.0, 2.0), iron)


func _draw_door(w: float, _h: float, pal: Dictionary) -> void:
	var epos: Vector2 = _room.get("exit_pos", Vector2(w - 13.0, float(_room.get("exit_y", 238.0))))
	var dx := roundf(epos.x - 11.0)
	var base_top := roundf(epos.y)
	var top := base_top - 58.0
	var accent: Color = pal["accent"]
	var pulse := 0.5 + 0.5 * sin(_time * 2.6)
	draw_rect(Rect2(dx - 7.0, top - 8.0, 36.0, 66.0), (pal["pillar"] as Color).darkened(0.25))
	draw_rect(Rect2(dx - 5.0, top - 5.0, 32.0, 62.0), pal["pillar_top"])
	draw_rect(Rect2(dx - 8.0, top - 11.0, 38.0, 4.0), (pal["pillar_top"] as Color).lightened(0.14))
	draw_rect(Rect2(dx - 1.0, top - 1.0, 24.0, 59.0), (pal["pillar_dark"] as Color).darkened(0.2))
	if not _exit_open:
		draw_rect(Rect2(dx, top, 22.0, 58.0), Color(0.075, 0.065, 0.065))
		for i in 5:
			draw_rect(Rect2(dx + 2.0 + float(i) * 4.5, top, 2.0, 58.0), Color(0.24, 0.21, 0.20))
		draw_rect(Rect2(dx, top + 17.0, 22.0, 3.0), Color(0.29, 0.26, 0.24))
		draw_rect(Rect2(dx, top + 39.0, 22.0, 3.0), Color(0.29, 0.26, 0.24))
		draw_rect(Rect2(dx + 8.0, top + 26.0, 6.0, 7.0), Color(0.46, 0.36, 0.24))
		draw_rect(Rect2(dx + 10.0, top + 28.0, 2.0, 3.0), Color(0.76, 0.56, 0.32))
		return
	draw_circle(Vector2(dx + 11.0, top + 29.0), 34.0 + 3.0 * pulse, Color(accent.r, accent.g, accent.b, 0.085 + 0.035 * pulse))
	draw_circle(Vector2(dx + 11.0, top + 29.0), 22.0, Color(1.0, 0.88, 0.64, 0.10))
	draw_colored_polygon(PackedVector2Array([
		Vector2(dx + 1.0, top + 7.0), Vector2(dx + 1.0, top + 51.0),
		Vector2(dx - 42.0, top + 63.0), Vector2(dx - 42.0, top + 15.0),
	]), Color(accent.r, accent.g, accent.b, 0.07 + 0.03 * pulse))
	draw_rect(Rect2(dx, top, 22.0, 58.0), (pal["door_dark"] as Color).lerp(accent, 0.25 + 0.08 * pulse))
	draw_rect(Rect2(dx + 3.0, top + 3.0, 16.0, 55.0), accent.lerp(Color(1.0, 0.95, 0.80), 0.25 + 0.12 * pulse))
	draw_rect(Rect2(dx + 7.0, top + 14.0, 8.0, 44.0), Color(1.0, 0.96, 0.82, 0.78 + 0.12 * pulse))
	for k in 4:
		var sy := top + 4.0 + fmod(_time * 22.0 + float(k) * 14.0, 54.0)
		draw_rect(Rect2(dx + 2.0, sy, 18.0, 1.0), Color(1.0, 0.98, 0.86, 0.30))
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		var lx := dx + 11.0 + side * 17.0
		draw_rect(Rect2(lx - 2.0, top + 2.0, 4.0, 5.0), Color(1.0, 0.88, 0.62, 0.75 + 0.2 * pulse))
		draw_circle(Vector2(lx, top + 4.0), 6.0, Color(accent.r, accent.g, accent.b, 0.12))


func _draw_motes(w: float, h: float, pal: Dictionary) -> void:
	## 空气浮尘：数量收敛、移速减半、柔和低透，只留静谧感，不在跑动中造成逆向光流眩晕。
	var mote: Color = pal["mote"]
	var span_y := maxf(h - 64.0, 120.0)
	var count := clampi(int(round((w * h) / (1100.0 * 270.0) * 11.0)), 18, 72)
	for i in count:
		var speed_x := 1.4 + _hash(i, 9, 2) * 3.0
		var speed_y := 1.4 + _hash(i, 13, 1) * 2.6
		var x := fposmod(_hash(i, 7, 3) * w + _time * speed_x, w)
		var y := 30.0 + fposmod(_hash(i, 11, 5) * span_y - _time * speed_y + span_y * 2.0, span_y)
		var a := 0.06 + 0.12 * (0.5 + 0.5 * sin(_time * 1.2 + float(i)))
		draw_rect(Rect2(roundf(x), roundf(y), 1.0, 1.0), Color(mote.r, mote.g, mote.b, a))


func _palette(name: String) -> Dictionary:
	var pal := {
		"bg": Color(0.060, 0.050, 0.065),
		"wall_near": Color(0.115, 0.092, 0.084),
		"pillar": Color(0.19, 0.15, 0.125),
		"pillar_top": Color(0.28, 0.22, 0.17),
		"pillar_dark": Color(0.082, 0.066, 0.056),
		"accent": Color(0.90, 0.64, 0.34),
		"glass_a": Color(0.34, 0.20, 0.27),
		"glass_b": Color(0.72, 0.56, 0.28),
		"glass_c": Color(0.20, 0.29, 0.34),
		"lantern": Color(1.0, 0.74, 0.40),
		"stone": Color(0.22, 0.18, 0.155),
		"stone_light": Color(0.42, 0.35, 0.27),
		"stone_dark": Color(0.105, 0.09, 0.08),
		"mote": Color(0.96, 0.80, 0.56),
		"door_dark": Color(0.12, 0.09, 0.07),
	}
	if name == "belfry":
		pal["bg"] = Color(0.052, 0.062, 0.082)
		pal["wall_near"] = Color(0.098, 0.115, 0.142)
		pal["pillar"] = Color(0.17, 0.19, 0.23)
		pal["pillar_top"] = Color(0.26, 0.30, 0.35)
		pal["pillar_dark"] = Color(0.072, 0.082, 0.105)
		pal["accent"] = Color(0.66, 0.80, 0.92)
		pal["glass_a"] = Color(0.22, 0.30, 0.44)
		pal["glass_b"] = Color(0.64, 0.74, 0.82)
		pal["glass_c"] = Color(0.34, 0.42, 0.56)
		pal["lantern"] = Color(0.76, 0.88, 0.98)
		pal["stone"] = Color(0.19, 0.21, 0.25)
		pal["stone_light"] = Color(0.38, 0.43, 0.49)
		pal["stone_dark"] = Color(0.09, 0.10, 0.125)
		pal["mote"] = Color(0.80, 0.90, 0.98)
		pal["door_dark"] = Color(0.09, 0.10, 0.13)
	elif name == "gallery":
		pal["bg"] = Color(0.045, 0.055, 0.075)
		pal["wall_near"] = Color(0.086, 0.108, 0.132)
		pal["pillar"] = Color(0.145, 0.18, 0.21)
		pal["pillar_top"] = Color(0.23, 0.28, 0.31)
		pal["pillar_dark"] = Color(0.06, 0.08, 0.10)
		pal["accent"] = Color(0.52, 0.77, 0.82)
		pal["glass_a"] = Color(0.22, 0.36, 0.46)
		pal["glass_b"] = Color(0.58, 0.72, 0.68)
		pal["glass_c"] = Color(0.36, 0.30, 0.48)
		pal["lantern"] = Color(0.62, 0.88, 0.88)
		pal["stone"] = Color(0.16, 0.19, 0.21)
		pal["stone_light"] = Color(0.32, 0.39, 0.41)
		pal["stone_dark"] = Color(0.075, 0.09, 0.105)
		pal["mote"] = Color(0.72, 0.88, 0.88)
		pal["door_dark"] = Color(0.08, 0.10, 0.11)
	elif name == "crypt":
		pal["bg"] = Color(0.036, 0.038, 0.045)
		pal["wall_near"] = Color(0.068, 0.072, 0.082)
		pal["pillar"] = Color(0.125, 0.13, 0.145)
		pal["pillar_top"] = Color(0.20, 0.21, 0.23)
		pal["pillar_dark"] = Color(0.052, 0.055, 0.065)
		pal["accent"] = Color(0.58, 0.68, 0.56)
		pal["glass_a"] = Color(0.16, 0.20, 0.22)
		pal["glass_b"] = Color(0.38, 0.46, 0.40)
		pal["glass_c"] = Color(0.22, 0.26, 0.28)
		pal["lantern"] = Color(0.76, 0.78, 0.56)
		pal["stone"] = Color(0.14, 0.15, 0.165)
		pal["stone_light"] = Color(0.27, 0.29, 0.31)
		pal["stone_dark"] = Color(0.065, 0.070, 0.080)
		pal["mote"] = Color(0.70, 0.78, 0.66)
		pal["door_dark"] = Color(0.07, 0.075, 0.085)
	elif name == "sanctum":
		pal["bg"] = Color(0.065, 0.045, 0.075)
		pal["wall_near"] = Color(0.12, 0.08, 0.12)
		pal["pillar"] = Color(0.21, 0.145, 0.21)
		pal["pillar_top"] = Color(0.34, 0.24, 0.31)
		pal["pillar_dark"] = Color(0.10, 0.07, 0.10)
		pal["accent"] = Color(0.94, 0.58, 0.38)
		pal["glass_a"] = Color(0.44, 0.22, 0.40)
		pal["glass_b"] = Color(0.78, 0.52, 0.34)
		pal["glass_c"] = Color(0.28, 0.34, 0.50)
		pal["lantern"] = Color(1.0, 0.68, 0.48)
		pal["stone"] = Color(0.22, 0.165, 0.21)
		pal["stone_light"] = Color(0.42, 0.31, 0.37)
		pal["stone_dark"] = Color(0.11, 0.085, 0.11)
		pal["mote"] = Color(0.98, 0.80, 0.72)
		pal["door_dark"] = Color(0.10, 0.07, 0.10)
	elif name == "event":
		pal["bg"] = Color(0.06, 0.055, 0.08)
		pal["wall_near"] = Color(0.112, 0.098, 0.132)
		pal["pillar"] = Color(0.19, 0.17, 0.23)
		pal["pillar_top"] = Color(0.30, 0.27, 0.34)
		pal["pillar_dark"] = Color(0.09, 0.08, 0.11)
		pal["accent"] = Color(0.84, 0.75, 0.62)
		pal["glass_a"] = Color(0.34, 0.26, 0.44)
		pal["glass_b"] = Color(0.62, 0.70, 0.62)
		pal["glass_c"] = Color(0.78, 0.62, 0.46)
		pal["lantern"] = Color(0.88, 0.86, 1.0)
		pal["stone"] = Color(0.195, 0.185, 0.215)
		pal["stone_light"] = Color(0.38, 0.36, 0.40)
		pal["stone_dark"] = Color(0.10, 0.095, 0.115)
		pal["mote"] = Color(0.88, 0.88, 1.0)
		pal["door_dark"] = Color(0.10, 0.09, 0.12)
	return pal
