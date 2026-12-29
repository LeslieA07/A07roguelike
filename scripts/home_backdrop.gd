extends Node2D
class_name HomeBackdrop
## 主页背景：极简邪教朋克（Minimalist Cult-Punk，480×270 纯程序像素绘制）。
## 视觉核心：大面积近黑负空间 + 居中重铁链与微摆血金吊炉 + 柔和顶光锥 + 石地光池。
## 保留左下角无标记暗门彩蛋与 Q 键顺/逆面氛围切换。

const W := 480.0
const H := 270.0
const FLOOR_Y := 236.0
const CENTER_X := 240.0
## 吊炉悬挂中心高度：落在标题 Logo 下方与菜单上方之间，形成垂直仪式轴线。
const CENSER_PIVOT_Y := 0.0
const CENSER_LEN := 130.0
## 角落里那扇门的可点击区域（比门本身略大一点，方便点到）。
const DOOR_CLICK_RECT := Rect2(10, 174, 36, 64)

const COL_BG := Color("0b090a")
const COL_IRON_DARK := Color("181415")
const COL_IRON := Color("2b2325")
const COL_IRON_HI := Color("433739")
const COL_BONE := Color("e8dcc5")
const COL_GOLD := Color("d4a246")
const COL_GOLD_DIM := Color("6e5122")
const COL_EMBER := Color("f08a3c")
const COL_CRIMSON := Color("c93836")
const COL_CRIMSON_BRIGHT := Color("e8564c")
const COL_ASH := Color("9e9486")

var time := 0.0
var door_hovered := false
var door_hover := 0.0
var dim := 0.0
var dim_target := 0.0
## 主页双面彩蛋：false = 顺面（旧金/骨白），true = 逆面（暗绯红/烬白）。
var defiant_mode := false
var defiant_blend := 0.0

var _motes: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _smoke_timer := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5A17
	var crimson_ratio := clampf(0.10 + float(GameState.deaths_total) * 0.07, 0.10, 0.48)
	for i in 26:
		var roll := rng.randf()
		var kind := "ash"
		if roll < crimson_ratio:
			kind = "crimson"
		elif roll < 0.62:
			kind = "gold"
		elif roll < 0.80:
			kind = "ember"
		# 火星集中在画面中轴光锥附近，保留两侧大片安静黑底
		var spread := rng.randfn(0.0, 72.0)
		var px := clampf(CENTER_X + spread, 20.0, W - 20.0)
		_motes.append({
			"pos": Vector2(px, rng.randf_range(0.0, FLOOR_Y)),
			"speed": rng.randf_range(4.5, 11.5),
			"phase": rng.randf_range(0.0, TAU),
			"sway": rng.randf_range(3.0, 8.0),
			"size": 1.0 if rng.randf() < 0.78 else 2.0,
			"kind": kind,
			"alpha": rng.randf_range(0.22, 0.65),
		})


func _accent_color() -> Color:
	return COL_GOLD.lerp(COL_CRIMSON, defiant_blend)


func _ember_color() -> Color:
	return COL_EMBER.lerp(COL_CRIMSON_BRIGHT, defiant_blend)


func _censer_pos() -> Vector2:
	var sway_x := sin(time * 0.75) * 3.0
	return Vector2(CENTER_X + sway_x, CENSER_LEN)


func _process(delta: float) -> void:
	time += delta
	door_hover = move_toward(door_hover, 1.0 if door_hovered else 0.0, delta * 5.0)
	dim = move_toward(dim, dim_target, delta * 5.0)
	defiant_blend = move_toward(defiant_blend, 1.0 if defiant_mode else 0.0, delta * 4.0)

	for m in _motes:
		var pos: Vector2 = m["pos"]
		pos.y -= float(m["speed"]) * delta
		pos.x += sin(time * 0.9 + float(m["phase"])) * float(m["sway"]) * delta
		if pos.y < -4.0:
			var reset_x := CENTER_X + sin(time * 3.1 + float(m["phase"])) * 78.0
			pos = Vector2(clampf(reset_x, 28.0, W - 28.0), FLOOR_Y - 1.0)
		m["pos"] = pos

	_smoke_timer -= delta
	while _smoke_timer <= 0.0:
		_smoke_timer += 0.22
		_spawn_smoke()
	var i := _smoke.size() - 1
	while i >= 0:
		var s: Dictionary = _smoke[i]
		s["life"] = float(s["life"]) + delta
		var p: Vector2 = s["pos"]
		p.y -= float(s["rise"]) * delta
		p.x += sin(time * 1.1 + float(s["phase"])) * float(s["sway"]) * delta
		s["pos"] = p
		if float(s["life"]) >= float(s["max_life"]):
			_smoke.remove_at(i)
		i -= 1
	queue_redraw()


func _spawn_smoke() -> void:
	var cp := _censer_pos()
	_smoke.append({
		"pos": Vector2(cp.x + randf_range(-2.0, 2.0), cp.y - 6.0),
		"life": 0.0,
		"max_life": randf_range(2.8, 4.2),
		"rise": randf_range(9.0, 14.0),
		"sway": randf_range(2.5, 5.5),
		"phase": randf_range(0.0, TAU),
		"size": randf_range(2.0, 3.0),
		"alpha": 0.14,
	})


func _draw() -> void:
	_draw_void_and_light()
	_draw_floor()
	_draw_door()
	_draw_chain_and_censer()
	_draw_smoke()
	_draw_motes()
	if dim > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0.0, 0.0, 0.0, 0.68 * dim))


# ---------------------------------------------------------------- 空间与主光

func _draw_void_and_light() -> void:
	# 极暗底色
	var bg := COL_BG.lerp(Color("0f0809"), defiant_blend)
	draw_rect(Rect2(0, 0, W, H), bg)

	# 极克制的垂直光锥：由顶部散开至地面，烘出纵深而不抢标题
	var accent := _accent_color()
	var sway := sin(time * 0.75) * 3.0
	draw_colored_polygon(PackedVector2Array([
		Vector2(CENTER_X - 24.0, 0.0),
		Vector2(CENTER_X + 24.0, 0.0),
		Vector2(CENTER_X + 128.0 + sway * 1.4, FLOOR_Y),
		Vector2(CENTER_X - 128.0 + sway * 1.4, FLOOR_Y),
	]), Color(accent.r, accent.g, accent.b, 0.028))

	draw_colored_polygon(PackedVector2Array([
		Vector2(CENTER_X - 10.0, 0.0),
		Vector2(CENTER_X + 10.0, 0.0),
		Vector2(CENTER_X + 74.0 + sway * 1.2, FLOOR_Y),
		Vector2(CENTER_X - 74.0 + sway * 1.2, FLOOR_Y),
	]), Color(accent.r, accent.g, accent.b, 0.024))

	# 远处极淡的对称铁柱剪影（几乎融入黑底，只在极近处感到空间边界）
	draw_rect(Rect2(68, 0, 8, FLOOR_Y), Color(0.08, 0.068, 0.072, 0.55))
	draw_rect(Rect2(404, 0, 8, FLOOR_Y), Color(0.08, 0.068, 0.072, 0.55))


func _draw_floor() -> void:
	# 深黑石地与一条利落的单像素高光地平线
	draw_rect(Rect2(0, FLOOR_Y, W, H - FLOOR_Y), Color("110d0e"))
	draw_rect(Rect2(0, FLOOR_Y, W, 1), Color("2b2324"))
	# 承接吊炉微光的地面暖光池（随吊炉缓慢平移）
	var accent := _accent_color()
	var cx := CENTER_X + sin(time * 0.75) * 4.5
	var flick := 0.88 + 0.12 * sin(time * 5.2)
	_fill_ellipse(Vector2(cx, FLOOR_Y + 3.0), 86.0, 7.0, Color(accent.r, accent.g, accent.b, 0.07 * flick))
	_fill_ellipse(Vector2(cx, FLOOR_Y + 1.0), 42.0, 3.0, Color(accent.r, accent.g, accent.b, 0.09 * flick))
	draw_rect(Rect2(roundf(cx - 28.0), FLOOR_Y, 56.0, 1.0), Color(accent.r, accent.g, accent.b, 0.24 * flick))


# ---------------------------------------------------------------- 视觉焦点：铁链与血金吊炉

func _draw_chain_and_censer() -> void:
	var cp := _censer_pos()
	var steps := 24
	# 铁链从顶部正中垂下，穿过「祭品」两字之间，直抵吊炉环扣
	for i in steps:
		var t := float(i) / float(steps)
		var lx := roundf(lerpf(CENTER_X, cp.x, t))
		var ly := roundf(lerpf(0.0, cp.y - 10.0, t))
		if i % 2 == 0:
			# 正面铁环
			draw_rect(Rect2(lx - 2.0, ly, 4.0, 4.0), COL_IRON_DARK)
			draw_rect(Rect2(lx - 1.0, ly + 1.0, 2.0, 2.0), COL_BG)
			draw_rect(Rect2(lx - 2.0, ly, 1.0, 3.0), COL_IRON)
		else:
			# 侧面铁环
			draw_rect(Rect2(lx - 1.0, ly, 2.0, 4.0), COL_IRON)
			draw_rect(Rect2(lx - 1.0, ly, 1.0, 2.0), COL_IRON_HI)

	var x := roundf(cp.x)
	var y := roundf(cp.y)
	var accent := _accent_color()
	var ember := _ember_color()
	var flick := 0.80 + 0.20 * sin(time * 6.4)

	# 炉火微弱光晕（克制、柔和，不刺眼）
	_fill_ellipse(Vector2(x, y - 3.0), 22.0, 16.0, Color(accent.r, accent.g, accent.b, 0.09 * flick))
	_fill_ellipse(Vector2(x, y - 4.0), 10.0, 8.0, Color(ember.r, ember.g, ember.b, 0.14 * flick))

	# 三股短吊链扣住炉沿
	draw_line(Vector2(x, y - 10), Vector2(x - 6, y - 2), COL_IRON_HI, 1.0)
	draw_line(Vector2(x, y - 10), Vector2(x + 6, y - 2), COL_IRON_HI, 1.0)
	draw_rect(Rect2(x - 1, y - 10, 2, 3), COL_GOLD_DIM)

	# 炉内余烬火心
	draw_rect(Rect2(x - 3, y - 4, 6, 3), ember)
	draw_rect(Rect2(x - 2, y - 5, 4, 2), Color("ffe6a3").lerp(Color("ff9e8e"), defiant_blend))
	draw_rect(Rect2(x - 1 + roundf(sin(time * 8.0) * 0.8), y - 6, 2, 1), Color("fff3cf").lerp(Color("ffc2b8"), defiant_blend))

	# 尖底血金吊炉主体（硬边像素剪影）
	var rim_col := COL_GOLD.lerp(Color("c95a50"), defiant_blend)
	var body_col := Color("3b2c1a").lerp(Color("3a1a1b"), defiant_blend)
	draw_rect(Rect2(x - 7, y - 2, 14, 2), rim_col)
	draw_rect(Rect2(x - 6, y, 12, 3), body_col)
	draw_rect(Rect2(x - 4, y + 3, 8, 2), body_col)
	draw_rect(Rect2(x - 2, y + 5, 4, 2), COL_IRON_DARK)
	draw_rect(Rect2(x - 1, y + 7, 2, 3), rim_col)
	# 金属肋条高光
	draw_rect(Rect2(x - 5, y, 1, 3), COL_GOLD_DIM)
	draw_rect(Rect2(x + 4, y, 1, 3), COL_GOLD_DIM)
	draw_rect(Rect2(x - 1, y, 2, 4), rim_col)


# ---------------------------------------------------------------- 隐藏暗门（左下角彩蛋）

func _draw_door() -> void:
	var r := Rect2(14, 180, 24, 56)
	# 平时几乎融进左侧暗影，只有悬停时门缝与门把透出极细暖光
	var frame_col := Color("151112").lerp(Color("2b211f"), door_hover)
	var panel_col := Color("0f0c0d").lerp(Color("1c1514"), door_hover)
	draw_rect(Rect2(r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 3), frame_col)
	draw_rect(r, panel_col)
	# 门缝光（悬停渐亮）
	if door_hover > 0.01:
		var accent := _accent_color()
		_fill_ellipse(Vector2(26, 210), 22.0, 32.0, Color(accent.r, accent.g, accent.b, 0.06 * door_hover))
		draw_rect(Rect2(r.position.x, r.position.y, 1, r.size.y), Color(accent.r, accent.g, accent.b, 0.45 * door_hover))
		draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color(accent.r, accent.g, accent.b, 0.40 * door_hover))
	# 极小门把（平时微弱反光）
	var knob_base := Color("3d3020")
	var knob_hi := _accent_color()
	draw_rect(Rect2(r.position.x + 18, r.position.y + 28, 2, 2), knob_base.lerp(knob_hi, door_hover))


# ---------------------------------------------------------------- 烟雾与余烬

func _draw_smoke() -> void:
	for s in _smoke:
		var t := clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var a := float(s["alpha"]) * sin(PI * t)
		var sz := roundf(float(s["size"]) * (1.0 + t * 1.4))
		var p: Vector2 = s["pos"]
		draw_rect(Rect2(roundf(p.x - sz * 0.5), roundf(p.y - sz * 0.5), sz, sz), Color(0.76, 0.72, 0.66, a))


func _draw_motes() -> void:
	var gold_col := _accent_color()
	var ember_col := _ember_color()
	for m in _motes:
		var p: Vector2 = m["pos"]
		var a: float = float(m["alpha"]) * (0.55 + 0.45 * sin(time * 2.1 + float(m["phase"])))
		var kind: String = m["kind"]
		var col := COL_ASH
		if kind == "crimson":
			col = COL_CRIMSON_BRIGHT
		elif kind == "gold":
			col = gold_col
		elif kind == "ember":
			col = ember_col
		var sz: float = m["size"]
		draw_rect(Rect2(roundf(p.x), roundf(p.y), sz, sz), Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))


func _fill_ellipse(center: Vector2, rx: float, ry: float, color: Color, points: int = 24) -> void:
	var pts := PackedVector2Array()
	for i in points:
		var a := TAU * float(i) / float(points)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)
