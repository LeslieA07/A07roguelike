extends Node2D
class_name HomeBackdrop
## 主页背景：夜色祭坛 + 顺面 / 逆面的主角立绘（全部用 _draw 程序绘制）。
## 负责烛火、吊炉青烟、浮尘、角落那扇没有标记的「门」的悬停表现。

const W := 480.0
const H := 270.0
const FLOOR_Y := 238.0
## 角落里那扇门的可点击区域（比门本身略大一点，方便点到）。
const DOOR_CLICK_RECT := Rect2(10, 176, 36, 64)
const LEFT_FIGURE_X := 96.0
const RIGHT_FIGURE_X := 382.0

const COL_GOLD := Color("e8b44a")
const COL_EMBER := Color("ff9a4a")
const COL_RED := Color("b3261e")
const COL_ASH := Color("c9c2b6")

var time := 0.0
var door_hovered := false
var door_hover := 0.0
var dim := 0.0
var dim_target := 0.0

var _motes: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _smoke_timer := 0.0
var _smoke_index := -1


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A17
	for i in 34:
		var tint := COL_GOLD if rng.randf() < 0.6 else (COL_EMBER if rng.randf() < 0.6 else COL_ASH)
		_motes.append({
			"pos": Vector2(rng.randf_range(0.0, W), rng.randf_range(0.0, FLOOR_Y)),
			"speed": rng.randf_range(4.0, 13.0),
			"phase": rng.randf_range(0.0, TAU),
			"sway": rng.randf_range(4.0, 12.0),
			"size": 1.0 if rng.randf() < 0.72 else 2.0,
			"color": tint,
			"alpha": rng.randf_range(0.25, 0.7),
		})


func _process(delta: float) -> void:
	time += delta
	door_hover = move_toward(door_hover, 1.0 if door_hovered else 0.0, delta * 5.0)
	dim = move_toward(dim, dim_target, delta * 5.0)
	for m in _motes:
		var pos: Vector2 = m["pos"]
		pos.y -= float(m["speed"]) * delta
		pos.x += sin(time * 0.8 + float(m["phase"])) * float(m["sway"]) * delta
		if pos.y < -4.0:
			pos = Vector2(fposmod(pos.x + 37.0, W), FLOOR_Y - 2.0)
		m["pos"] = pos
	_smoke_timer -= delta
	while _smoke_timer <= 0.0:
		_smoke_timer += 0.16
		_spawn_smoke()
	var i := _smoke.size() - 1
	while i >= 0:
		var s: Dictionary = _smoke[i]
		s["life"] = float(s["life"]) + delta
		var p: Vector2 = s["pos"]
		p.y -= float(s["rise"]) * delta
		p.x += sin(time * 1.3 + float(s["phase"])) * float(s["sway"]) * delta
		s["pos"] = p
		if float(s["life"]) >= float(s["max_life"]):
			_smoke.remove_at(i)
		i -= 1
	queue_redraw()


func _spawn_smoke() -> void:
	## 两根吊炉 + 三支祭坛蜡烛轮流冒烟。
	var sources := [
		Vector2(140.0 + sin(time * 0.8) * 2.0, 93.0),
		Vector2(340.0 + sin(time * 0.8 + 1.7) * 2.0, 93.0),
		Vector2(221.0, 205.0),
		Vector2(240.0, 197.0),
		Vector2(259.0, 206.0),
	]
	_smoke_index = (_smoke_index + 1) % sources.size()
	var src: Vector2 = sources[_smoke_index]
	var is_censer := _smoke_index < 2
	_smoke.append({
		"pos": src + Vector2(randf_range(-1.5, 1.5), 0.0),
		"life": 0.0,
		"max_life": randf_range(2.4, 3.6) if is_censer else randf_range(1.6, 2.4),
		"rise": randf_range(10.0, 15.0) if is_censer else randf_range(14.0, 20.0),
		"sway": randf_range(2.0, 6.0),
		"phase": randf_range(0.0, TAU),
		"radius": randf_range(1.2, 2.0) if is_censer else randf_range(1.0, 1.6),
		"alpha": 0.30 if is_censer else 0.20,
	})


func _draw() -> void:
	_draw_wall()
	_draw_windows()
	_draw_censers()
	_draw_floor()
	_draw_altar()
	_draw_door()
	_draw_figures()
	_draw_smoke()
	_draw_motes()
	_draw_vignette()
	if dim > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0.0, 0.0, 0.0, 0.60 * dim))


# ---------------------------------------------------------------- 背景各层

func _draw_wall() -> void:
	draw_rect(Rect2(0, 0, W, FLOOR_Y), Color("151113"))
	# 下半截墙面被烛火烘暖一点
	draw_rect(Rect2(0, 150, W, FLOOR_Y - 150), Color(0.13, 0.10, 0.085, 0.55))
	# 砖缝
	for row in 9:
		var y := 12.0 + row * 17.0
		draw_rect(Rect2(0, y, W, 1), Color(0.30, 0.25, 0.22, 0.16))
		var off := 0.0 if row % 2 == 0 else 24.0
		for col in 12:
			draw_rect(Rect2(off + col * 48.0, y, 1, 17), Color(0.30, 0.25, 0.22, 0.12))
	# 墙裙线
	draw_rect(Rect2(0, 152, W, 3), Color("2b221f"))
	draw_rect(Rect2(0, 155, W, 1), Color("0d0b0a"))


func _draw_windows() -> void:
	_draw_side_window(57.0)
	_draw_side_window(423.0)
	_draw_center_window()


func _draw_center_window() -> void:
	# 石拱外框
	draw_circle(Vector2(240, 72), 70.0, Color("2a211f"))
	draw_rect(Rect2(170, 72, 140, 80), Color("2a211f"))
	draw_circle(Vector2(240, 72), 66.0, Color("3a2e29"))
	draw_rect(Rect2(174, 72, 132, 78), Color("3a2e29"))
	# 内框与玻璃底
	draw_circle(Vector2(240, 72), 62.0, Color("0f0d0e"))
	draw_rect(Rect2(178, 72, 124, 78), Color("0f0d0e"))
	var glass := Color("172a31")
	draw_circle(Vector2(240, 72), 61.0, glass)
	draw_rect(Rect2(179, 72, 122, 78), glass)

	# 顶部玫瑰窗（只露出上半圆，下半会被横梁与玻璃格盖掉）
	draw_circle(Vector2(240, 72), 45.0, Color("1d3a44"))
	draw_circle(Vector2(240, 72), 45.0, Color("2b4c56"), false, 2.0)
	draw_circle(Vector2(240, 72), 29.0, Color("55411f"))
	draw_circle(Vector2(240, 72), 29.0, Color("7a5c28"), false, 2.0)
	draw_circle(Vector2(240, 72), 14.0, Color("b8873a"))
	draw_circle(Vector2(240, 72), 6.0, Color("ffe7a6"))
	for k in 8:
		var a := k * TAU / 8.0 + PI / 8.0
		draw_line(Vector2(240, 72) + Vector2(cos(a), sin(a)) * 8.0, Vector2(240, 72) + Vector2(cos(a), sin(a)) * 44.0, Color("121011"), 2.0)

	# 抹掉玫瑰窗下半，换成三扇竖长玻璃
	draw_rect(Rect2(179, 72, 122, 78), glass)
	var palette: Array[Color] = [
		Color("1f3d47"), Color("244750"), Color("22203a"), Color("3a2a3e"),
		Color("5b3a26"), Color("4d3f24"), Color("5a2b28"),
	]
	_glass_grid(182.0, 76.0, 31.0, 71.0, 2, 4, palette, 3)
	_glass_grid(217.0, 76.0, 46.0, 71.0, 3, 4, palette, 11)
	_glass_grid(267.0, 76.0, 31.0, 71.0, 2, 4, palette, 7)
	# 横梁与竖框
	draw_rect(Rect2(179, 70, 122, 4), Color("171214"))
	draw_rect(Rect2(213, 74, 4, 73), Color("171214"))
	draw_rect(Rect2(263, 74, 4, 73), Color("171214"))
	draw_rect(Rect2(179, 74, 3, 74), Color("171214"))
	draw_rect(Rect2(298, 74, 3, 74), Color("171214"))
	draw_rect(Rect2(179, 147, 122, 3), Color("171214"))
	# 窗台
	draw_rect(Rect2(168, 150, 144, 3), Color("332925"))
	draw_rect(Rect2(168, 150, 144, 1), Color("45372f"))
	# 微弱的冷光
	_fill_ellipse(Vector2(240, 84), 86.0, 70.0, Color(0.18, 0.32, 0.36, 0.05))


func _draw_side_window(cx: float) -> void:
	var frame := Color("261f1e")
	draw_rect(Rect2(cx - 17, 54, 34, 96), frame)
	draw_circle(Vector2(cx, 54), 17.0, frame)
	draw_rect(Rect2(cx - 12, 54, 24, 90), Color("0d0b0c"))
	draw_circle(Vector2(cx, 54), 12.0, Color("0d0b0c"))
	var glass := Color("13242b")
	draw_rect(Rect2(cx - 10, 54, 20, 88), glass)
	draw_circle(Vector2(cx, 54), 10.0, glass)
	# 顶部彩色小圆
	draw_circle(Vector2(cx, 52), 7.0, Color("1f3a44"))
	draw_circle(Vector2(cx, 52), 3.0, Color("8a6a34"))
	# 玻璃格
	var cols: Array[Color] = [Color("1f3d47"), Color("22203a"), Color("5b3a26"), Color("244750"), Color("3a2a3e")]
	for row in 4:
		for col in 2:
			var tint := cols[(row * 2 + col + int(cx)) % cols.size()]
			draw_rect(Rect2(cx - 9 + col * 10, 62 + row * 19, 8, 17), tint)
	# 竖框与横档
	draw_rect(Rect2(cx - 1, 60, 2, 82), Color("0d0b0c"))
	draw_rect(Rect2(cx - 10, 61, 20, 2), Color("0d0b0c"))
	draw_rect(Rect2(cx - 10, 80, 20, 2), Color("0d0b0c"))
	draw_rect(Rect2(cx - 10, 99, 20, 2), Color("0d0b0c"))
	draw_rect(Rect2(cx - 10, 118, 20, 2), Color("0d0b0c"))
	draw_rect(Rect2(cx - 10, 137, 20, 2), Color("0d0b0c"))
	# 窗台
	draw_rect(Rect2(cx - 19, 149, 38, 3), Color("332925"))
	draw_rect(Rect2(cx - 19, 149, 38, 1), Color("45372f"))


func _glass_grid(x: float, y: float, w: float, h: float, cols: int, rows: int, palette: Array[Color], seed_value: int) -> void:
	var cw: float = roundf(w / float(cols))
	var ch: float = roundf(h / float(rows))
	for r in rows:
		for c in cols:
			var idx: int = (seed_value * 7 + 3 + r * 5 + c * 11 + seed_value * c) % palette.size()
			var px: float = x + roundf(float(c) * cw) + 1.0
			var py: float = y + roundf(float(r) * ch) + 1.0
			var pw := minf(cw - 2.0, x + w - px)
			var ph := minf(ch - 2.0, y + h - py)
			if pw > 0.0 and ph > 0.0:
				draw_rect(Rect2(px, py, pw, ph), palette[idx])


func _draw_censers() -> void:
	_draw_censer(140.0, 0.0)
	_draw_censer(340.0, 1.7)


func _draw_censer(base_x: float, phase_off: float) -> void:
	var x := base_x + sin(time * 0.8 + phase_off) * 2.0
	var y := 0.0
	while y < 92.0:
		draw_rect(Rect2(x - 0.5, y, 1.5, 3.0), Color("6b5a3c"))
		y += 5.0
	# 香炉碗
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 8, 94), Vector2(x + 8, 94), Vector2(x + 6, 105),
		Vector2(x + 3, 107), Vector2(x - 3, 107), Vector2(x - 6, 105),
	]), Color("7a5c2a"))
	draw_rect(Rect2(x - 8, 93, 16, 2), Color("d2a23f"))
	draw_rect(Rect2(x - 7, 95, 2, 7), Color("b08a4f"))
	draw_rect(Rect2(x - 2, 107, 4, 3), Color("5c4420"))
	# 炉火
	var flick := 0.6 + 0.4 * sin(time * 6.0 + phase_off)
	draw_circle(Vector2(x, 91), 7.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.10 * flick))
	draw_circle(Vector2(x, 91), 2.2, Color("ffd27a"))


func _draw_floor() -> void:
	draw_rect(Rect2(0, FLOOR_Y, W, H - FLOOR_Y), Color("1f1815"))
	draw_rect(Rect2(0, FLOOR_Y, W, 2), Color("4a3d33"))
	draw_rect(Rect2(0, FLOOR_Y + 2, W, 1), Color("2a211c"))
	# 石砖缝
	for i in 4:
		draw_rect(Rect2(0, FLOOR_Y + 8.0 + i * 7.0, W, 1), Color(0.42, 0.35, 0.28, 0.16))
	for i in 16:
		var y0 := FLOOR_Y + 3.0 if i % 2 == 0 else FLOOR_Y + 4.0
		draw_rect(Rect2(8.0 + i * 31.0, y0, 1, 30), Color(0.42, 0.35, 0.28, 0.10))
	# 暖光池与影子
	_fill_ellipse(Vector2(240, 242), 92.0, 12.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.10))
	_fill_ellipse(Vector2(LEFT_FIGURE_X, 240), 46.0, 9.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.10))
	_fill_ellipse(Vector2(RIGHT_FIGURE_X, 240), 50.0, 9.0, Color(COL_RED.r, COL_RED.g, COL_RED.b, 0.16))


func _draw_altar() -> void:
	_fill_ellipse(Vector2(240, 214), 74.0, 44.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.05))
	# 桌体
	draw_rect(Rect2(214, 226, 52, 12), Color("2a211d"))
	draw_rect(Rect2(216, 228, 6, 10), Color("352a24"))
	draw_rect(Rect2(258, 228, 6, 10), Color("352a24"))
	# 暗红桌布（下摆开叉）
	draw_rect(Rect2(226, 227, 28, 11), Color("6e231d"))
	draw_colored_polygon(PackedVector2Array([Vector2(233, 238), Vector2(247, 238), Vector2(240, 230)]), Color("2a211d"))
	draw_rect(Rect2(226, 234, 6, 1), Color("c9a24a"))
	draw_rect(Rect2(248, 234, 6, 1), Color("c9a24a"))
	# 桌面
	draw_rect(Rect2(210, 222, 60, 5), Color("3d302a"))
	draw_rect(Rect2(210, 222, 60, 1), Color("5a473a"))
	draw_rect(Rect2(210, 226, 60, 1), Color("1a1412"))
	# 三支蜡烛
	_draw_candle(221.0, 8.0, 0.0)
	_draw_candle(240.0, 13.0, 1.3)
	_draw_candle(259.0, 7.0, 2.4)


func _draw_candle(x: float, h: float, phase_off: float) -> void:
	# 铜烛台
	draw_rect(Rect2(x - 4, 219, 9, 3), Color("7a5c2a"))
	draw_rect(Rect2(x - 2, 216, 5, 3), Color("8a6a34"))
	# 蜡烛与烛泪
	draw_rect(Rect2(x - 2, 216 - h, 4, h), Color("e2d3b3"))
	draw_rect(Rect2(x - 2, 216 - h, 1, h), Color("f6ecd4"))
	draw_rect(Rect2(x - 2, 216 - h, 4, 1), Color("fff6e0"))
	draw_rect(Rect2(x + 1, 216 - h + 2, 1, 4), Color("c9b896"))
	# 火焰
	var flame_y := 216.0 - h - 3.0 + sin(time * 9.0 + phase_off) * 1.0
	var sway := sin(time * 11.0 + phase_off * 2.0) * 0.8
	var glow := 0.85 + 0.15 * sin(time * 8.0 + phase_off)
	draw_circle(Vector2(x, flame_y), 12.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.09 * glow))
	draw_circle(Vector2(x, flame_y), 6.0, Color(COL_EMBER.r, COL_EMBER.g, COL_EMBER.b, 0.16 * glow))
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 1.8, flame_y + 2.0), Vector2(x + 1.8, flame_y + 2.0), Vector2(x + sway, flame_y - 4.0),
	]), Color("ff9a3c"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(x - 1.0, flame_y + 2.0), Vector2(x + 1.0, flame_y + 2.0), Vector2(x + sway * 0.5, flame_y - 2.0),
	]), Color("ffe9a8"))


func _draw_door() -> void:
	## 角落那扇没有标记、没有引导的门。
	var r := Rect2(14, 182, 24, 56)
	# 石框
	draw_rect(Rect2(r.position.x - 5, r.position.y - 5, r.size.x + 10, r.size.y + 5), Color("2c2421"))
	draw_rect(Rect2(r.position.x - 5, r.position.y - 6, r.size.x + 10, 2), Color("3d322c"))
	# 木框与门洞
	draw_rect(r, Color("4a3828"))
	draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, r.size.y - 1), Color("2a1f18"))
	draw_rect(Rect2(r.position.x + 4, r.position.y + 4, r.size.x - 8, r.size.y - 4), Color("090807"))
	# 门板上的旧木纹
	draw_rect(Rect2(r.position.x + 5, r.position.y + 5, 2, r.size.y - 6), Color(0.35, 0.28, 0.20, 0.35))
	draw_rect(Rect2(r.position.x + 14, r.position.y + 16, 1, 26), Color(0.35, 0.28, 0.20, 0.22))
	# 门把手
	var knob := Color("c9a24a").lerp(Color("ffe7a6"), door_hover)
	draw_rect(Rect2(r.position.x + 17, r.position.y + 28, 2, 2), knob)
	# 门槛
	draw_rect(Rect2(r.position.x - 4, FLOOR_Y - 2, r.size.x + 8, 3), Color("3a2f28"))
	if door_hover > 0.01:
		_fill_ellipse(Vector2(26, 212), 28.0, 36.0, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.06 * door_hover))
		draw_rect(Rect2(r.position.x - 5, r.position.y - 6, r.size.x + 10, r.size.y + 4), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55 * door_hover), false, 1.0)


# ---------------------------------------------------------------- 主角立绘

func _draw_figures() -> void:
	_draw_figure_devout()
	_draw_figure_defiant()


func _draw_figure_devout() -> void:
	## 顺面：挺直身姿、头顶光环，扶着一把长柄斧形的「力法杖」，杖尖凝着金光。
	var bob := -1.0 if sin(time * 1.4) > 0.55 else 0.0
	var orb_pulse := 0.85 + 0.15 * sin(time * 3.4)

	draw_set_transform(Vector2(LEFT_FIGURE_X, FLOOR_Y), 0.0, Vector2.ONE)
	_fill_ellipse(Vector2(0, 1), 28.0, 4.5, Color(0.0, 0.0, 0.0, 0.42))
	draw_set_transform(Vector2(LEFT_FIGURE_X, FLOOR_Y + bob), 0.0, Vector2.ONE)

	# —— 长柄斧形「力法杖」——
	# 柄比人略高，底端拄地。
	draw_rect(Rect2(-21, -92, 3, 94), Color("8a6a3a"))
	draw_rect(Rect2(-21, -92, 1, 94), Color("b08a4f"))
	draw_rect(Rect2(-18, -88, 1, 90), Color("5a4224"))
	# 主刃（朝外）：上宽下收的月牙斧刃，外沿一道亮刃口。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-21, -90), Vector2(-27, -93), Vector2(-34, -90), Vector2(-39, -83),
		Vector2(-40, -77), Vector2(-37, -70), Vector2(-31, -66), Vector2(-21, -70),
	]), Color("8e8679"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-21, -90), Vector2(-27, -93), Vector2(-34, -90), Vector2(-39, -83),
		Vector2(-37, -81), Vector2(-33, -87), Vector2(-27, -89),
	]), Color("b8ae9c"))
	# 亮刃口：沿月牙外弧的两段折线
	draw_line(Vector2(-34, -90), Vector2(-39, -83), Color("f6edd8"), 2.0)
	draw_line(Vector2(-39, -83), Vector2(-40, -77), Color("fff7e6"), 2.0)
	draw_line(Vector2(-40, -77), Vector2(-37, -70), Color("f6edd8"), 2.0)
	draw_line(Vector2(-37, -70), Vector2(-31, -66), Color("cdbfa4"), 1.0)
	# 第二片刃（朝内，短一些）：逆面拆下的就是这两片。
	draw_colored_polygon(PackedVector2Array([
		Vector2(-19, -89), Vector2(-12, -86), Vector2(-8, -80), Vector2(-9, -73),
		Vector2(-14, -68), Vector2(-19, -70),
	]), Color("9a9182"))
	draw_line(Vector2(-8, -80), Vector2(-9, -73), Color("fff1d6"), 1.6)
	draw_line(Vector2(-9, -73), Vector2(-14, -68), Color("e6dac2"), 1.2)
	# 金箍（把两片刃绑在杖上）
	draw_rect(Rect2(-23, -88, 6, 16), COL_GOLD)
	draw_rect(Rect2(-23, -88, 6, 1), Color("ffe7a6"))
	draw_rect(Rect2(-23, -73, 6, 1), Color("8a6a34"))
	draw_rect(Rect2(-22, -86, 1, 11), Color("f8d98c"))
	# 杖首金托 + 灵光
	draw_rect(Rect2(-21, -95, 3, 4), Color("c9a24a"))
	var orb := Vector2(-19.5, -101)
	draw_circle(orb, 10.0 * orb_pulse, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.10))
	draw_circle(orb, 5.5 * orb_pulse, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.22))
	draw_circle(orb, 3.2, Color("ffe9a8"))
	draw_rect(Rect2(-20, -103, 1, 3), Color("fff6d8"))

	# —— 身体 ——
	draw_rect(Rect2(-9, -4, 7, 4), Color("2a201a"))
	draw_rect(Rect2(2, -4, 7, 4), Color("2a201a"))
	draw_rect(Rect2(-8, -26, 6, 22), Color("4a3a2c"))
	draw_rect(Rect2(2, -26, 6, 22), Color("4a3a2c"))
	# 长袍下摆
	draw_colored_polygon(PackedVector2Array([
		Vector2(-10, -23), Vector2(10, -23), Vector2(8, -55), Vector2(-8, -55),
	]), Color("c9a250"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(2, -23), Vector2(10, -23), Vector2(8, -55), Vector2(4, -55),
	]), Color("a9843e"))
	draw_rect(Rect2(-10, -25, 20, 2), Color("8a6a34"))
	# 腰带
	draw_rect(Rect2(-9, -35, 18, 3), Color("7a4e24"))
	draw_rect(Rect2(0, -35, 3, 3), Color("f0d489"))
	# 内臂（垂在身侧）
	draw_line(Vector2(6, -52), Vector2(11, -38), Color("c9a250"), 4.0)
	draw_circle(Vector2(11.5, -36.5), 2.2, Color("e8c9a0"))
	# 外臂（握杖）
	draw_line(Vector2(-6, -52), Vector2(-18, -44), Color("c9a250"), 4.0)
	draw_circle(Vector2(-19.5, -43.5), 2.4, Color("e8c9a0"))
	# 肩
	draw_rect(Rect2(-9, -56, 18, 5), Color("d9b45c"))
	draw_rect(Rect2(-9, -56, 18, 1), Color("f0d489"))
	# 颈部
	draw_rect(Rect2(-2, -62, 5, 6), Color("dcb98e"))
	# 头与发
	draw_circle(Vector2(-1, -69), 8.2, Color("3a2a20"))
	draw_circle(Vector2(1.5, -67), 5.8, Color("e8c9a0"))
	draw_rect(Rect2(-7, -72, 3, 5), Color("3a2a20"))
	draw_rect(Rect2(0.5, -68, 1.5, 2), Color("20160f"))
	draw_rect(Rect2(4, -68, 1.5, 2), Color("20160f"))
	draw_rect(Rect2(-1, -78, 5, 2), Color("6a4a34"))
	# 光环
	_stroke_ellipse(Vector2(0, -86), 15.0, 4.6, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.14), 2.0)
	_stroke_ellipse(Vector2(0, -86), 11.5, 3.4, Color(1.0, 0.88, 0.55, 0.92), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_figure_defiant() -> void:
	## 逆面：压低重心、残环、衣摆染红；力法杖拆成两片斧刃，左右手各持一刀。
	var bob := 1.0 if sin(time * 1.6 + 1.0) > 0.6 else 0.0
	var glow := 0.8 + 0.2 * sin(time * 4.2 + 0.7)

	draw_set_transform(Vector2(RIGHT_FIGURE_X, FLOOR_Y), 0.0, Vector2.ONE)
	_fill_ellipse(Vector2(0, 1), 34.0, 4.5, Color(0.0, 0.0, 0.0, 0.45))
	draw_set_transform(Vector2(RIGHT_FIGURE_X, FLOOR_Y + bob), 0.0, Vector2.ONE)

	# 双腿（外八字压低）
	draw_line(Vector2(-3, -27), Vector2(-11, -4), Color("2a1d20"), 6.0)
	draw_line(Vector2(3, -27), Vector2(10, -4), Color("2a1d20"), 6.0)
	draw_rect(Rect2(-16, -4, 8, 4), Color("1c1416"))
	draw_rect(Rect2(6, -4, 9, 4), Color("1c1416"))
	# 衣摆
	draw_colored_polygon(PackedVector2Array([
		Vector2(-7, -48), Vector2(7, -50), Vector2(11, -26), Vector2(-2, -24), Vector2(-10, -28),
	]), Color("8e2a21"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(2, -48), Vector2(7, -50), Vector2(11, -26), Vector2(4, -25),
	]), Color("5a1a16"))
	draw_rect(Rect2(-7, -33, 15, 2), Color("2a1d20"))
	# 内臂（向中间伸出，握刃）
	draw_line(Vector2(-5, -47), Vector2(-15, -41), Color("8e2a21"), 4.5)
	draw_line(Vector2(-15, -41), Vector2(-24, -35), Color("cdb6a6"), 3.2)
	draw_circle(Vector2(-24.5, -34.5), 2.5, Color("cdb6a6"))
	# 外臂（向右上张开，握刃）
	draw_line(Vector2(6, -48), Vector2(15, -47), Color("8e2a21"), 4.5)
	draw_line(Vector2(15, -47), Vector2(21, -51), Color("cdb6a6"), 3.2)
	draw_circle(Vector2(21.5, -51.5), 2.5, Color("cdb6a6"))
	# 双刀
	_draw_twin_blade(Vector2(-25, -34.5), Vector2(-0.86, -0.5), glow)
	_draw_twin_blade(Vector2(22, -51.5), Vector2(0.8, 0.6), glow)
	# 围巾
	draw_rect(Rect2(-6, -54, 13, 4), Color("5a1a16"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(4, -53), Vector2(12, -50), Vector2(9, -46), Vector2(3, -50),
	]), Color("8e2a21"))
	# 头与发刺
	draw_circle(Vector2(-1, -62), 8.0, Color("1a1214"))
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -66), Vector2(-12, -74), Vector2(-3, -69)]), Color("1a1214"))
	draw_colored_polygon(PackedVector2Array([Vector2(-3, -69), Vector2(-1, -80), Vector2(2, -69)]), Color("1a1214"))
	draw_colored_polygon(PackedVector2Array([Vector2(3, -69), Vector2(8, -76), Vector2(6, -66)]), Color("1a1214"))
	draw_circle(Vector2(-2, -60), 5.6, Color("cdb6a6"))
	draw_rect(Rect2(-6, -62, 1.8, 2.2), Color("20161a"))
	draw_rect(Rect2(-2.5, -62, 1.8, 2.2), Color("ff5a3c"))
	# 断掉的残环
	_stroke_arc(Vector2(0, -78), 10.0, 3.2, 0.15 * PI, 0.95 * PI, Color(COL_RED.r, COL_RED.g, COL_RED.b, 0.75), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_twin_blade(hand: Vector2, dir: Vector2, glow: float) -> void:
	## 一片拆下来的斧刃：靠近刃尖变宽、外沿烧红。
	var d := dir.normalized()
	var n := Vector2(-d.y, d.x)
	var tip := hand + d * 27.0
	var base := hand + d * 3.0
	# 握柄
	draw_line(hand - d * 6.0, base, Color("3a2a22"), 3.0)
	draw_rect(Rect2(hand.x - 1.5, hand.y - 1.5, 3.0, 3.0), Color("c9a24a"))
	# 金色护手（刃与柄的分界）
	draw_line(hand + d * 2.0 - n * 4.2, hand + d * 2.0 + n * 4.2, Color("c9a24a"), 2.0)
	# 刃背：暗钢色，让白刃不糊成一团
	draw_colored_polygon(PackedVector2Array([
		base - n * 1.5,
		hand + d * 11.0 - n * 3.2,
		hand + d * 20.0 - n * 3.0,
		hand + d * 23.0 - n * 0.8,
		hand + d * 21.0 - n * 1.2,
		hand + d * 12.0 - n * 1.6,
		base - n * 0.2,
	]), Color("6e685e"))
	# 刃身
	draw_colored_polygon(PackedVector2Array([
		base + n * 1.5,
		hand + d * 12.0 + n * 5.0,
		hand + d * 22.0 + n * 5.8,
		tip + n * 2.2,
		tip - d * 2.0 - n * 1.5,
		tip - d * 3.0 - n * 1.6,
		hand + d * 20.0 - n * 0.5,
		hand + d * 11.0 - n * 0.8,
		base - n * 0.2,
	]), Color("cfc6b6"))
	# 烧红的刃口（法杖上的「力」还留在上面）
	draw_colored_polygon(PackedVector2Array([
		base + n * 1.5,
		hand + d * 12.0 + n * 5.0,
		hand + d * 22.0 + n * 5.8,
		tip + n * 2.2,
		tip - d * 1.0,
		hand + d * 21.0 + n * 3.4,
		hand + d * 12.0 + n * 3.0,
		base + n * 0.4,
	]), Color(1.0, 0.48, 0.28, 0.95))
	# 刃身正中一道冷白反光
	draw_line(hand + d * 7.0 + n * 1.2, hand + d * 19.0 + n * 2.2, Color("f4ecdc"), 1.0)
	# 刃尖辉光
	draw_circle(tip, 7.0 * glow, Color(1.0, 0.42, 0.24, 0.10))
	draw_circle(tip + n * 1.0, 2.2, Color(1.0, 0.62, 0.4, 0.9))


# ---------------------------------------------------------------- 粒子与后处理

func _draw_smoke() -> void:
	for s in _smoke:
		var life: float = s["life"]
		var max_life: float = s["max_life"]
		var t := clampf(life / max_life, 0.0, 1.0)
		var alpha: float = float(s["alpha"]) * sin(PI * t)
		var radius: float = float(s["radius"]) * (1.0 + t * 1.6)
		draw_circle(s["pos"], radius, Color(0.78, 0.72, 0.62, alpha))


func _draw_motes() -> void:
	for m in _motes:
		var p: Vector2 = m["pos"]
		var a: float = float(m["alpha"]) * (0.65 + 0.35 * sin(time * 2.0 + float(m["phase"])))
		var col: Color = m["color"]
		var sz: float = m["size"]
		draw_rect(Rect2(roundf(p.x), roundf(p.y), sz, sz), Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))


func _draw_vignette() -> void:
	draw_rect(Rect2(0, 0, W, 10), Color(0.0, 0.0, 0.0, 0.30))
	draw_rect(Rect2(0, 0, 12, H), Color(0.0, 0.0, 0.0, 0.28))
	draw_rect(Rect2(W - 12, 0, 12, H), Color(0.0, 0.0, 0.0, 0.28))
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.0, 0.0, 0.0, 0.22))


# ---------------------------------------------------------------- 绘图小工具

func _fill_ellipse(center: Vector2, rx: float, ry: float, color: Color, points: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in points:
		var a := TAU * float(i) / float(points)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)


func _stroke_ellipse(center: Vector2, rx: float, ry: float, color: Color, width: float = 1.0, points: int = 28) -> void:
	var pts := PackedVector2Array()
	for i in points + 1:
		var a := TAU * float(i) / float(points)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, color, width)


func _stroke_arc(center: Vector2, rx: float, ry: float, a0: float, a1: float, color: Color, width: float = 1.0, points: int = 14) -> void:
	var pts := PackedVector2Array()
	for i in points + 1:
		var a := lerpf(a0, a1, float(i) / float(points))
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, color, width)
