extends Node2D
class_name HubBackdrop
## 大厅背景：夜色机工礼拜堂（程序绘制，480×270 单屏）。
## 从左到右：
##   最左端阴影：未标侧门（无提示无箭头）
##   左侧：焊坛老僧 + 祭坛底座（靠在一起、焊在底座上）
##   底座右沿：醒来点地面蜡渍与线头
##   中偏左（电缆阴影）：废片
##   右侧：灰市执事摊位
##   最右端：朝圣之门

const W := 480.0
const H := 270.0
const FLOOR_Y := 218.0
const SIDE_DOOR_X := 24.0
const PRIEST_X := 76.0
const ALTAR_X := 126.0
const WAKE_X := 168.0
const SHADOW_X := 218.0
const VENDOR_X := 358.0
const DOOR_X := 434.0

const GOLD := Color(0.91, 0.71, 0.29)
const RED := Color(0.85, 0.30, 0.22)

var time := 0.0
var near_id := ""
var shadow_attention := 0.0
var buy_flash := 0.0

var _smoke: Array[Dictionary] = []
var _motes: Array[Dictionary] = []
var _smoke_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
    _rng.seed = 20261224
    for i in 26:
        _motes.append({
            "x": _rng.randf_range(8.0, W - 8.0),
            "y": _rng.randf_range(14.0, 240.0),
            "base": _rng.randf_range(0.16, 0.46),
            "phase": _rng.randf_range(0.0, TAU),
            "speed": _rng.randf_range(0.25, 0.7),
            "size": 1.0 if _rng.randf() < 0.7 else 2.0,
            "warm": _rng.randf() < 0.6,
        })


func _process(delta: float) -> void:
    time += delta
    buy_flash = maxf(buy_flash - delta, 0.0)
    _smoke_timer -= delta
    if _smoke_timer <= 0.0:
        _smoke_timer = 0.16
        _smoke.append({
            "x": ALTAR_X + _rng.randf_range(-3.0, 3.0),
            "y": 153.0,
            "vx": _rng.randf_range(-4.0, 4.0),
            "vy": _rng.randf_range(-17.0, -11.0),
            "life": 0.0,
            "max_life": _rng.randf_range(2.2, 3.4),
            "radius": _rng.randf_range(2.4, 4.4),
        })
    var i := _smoke.size() - 1
    while i >= 0:
        var s: Dictionary = _smoke[i]
        s["life"] = float(s["life"]) + delta
        s["x"] = float(s["x"]) + float(s["vx"]) * delta + sin(time * 1.3 + float(s["life"]) * 2.0) * 5.0 * delta
        s["y"] = float(s["y"]) + float(s["vy"]) * delta
        if float(s["life"]) >= float(s["max_life"]):
            _smoke.remove_at(i)
        i -= 1
    for m in _motes:
        m["y"] = float(m["y"]) - float(m["speed"]) * delta
        if float(m["y"]) < 10.0:
            m["y"] = 250.0
    queue_redraw()


func _draw() -> void:
    _draw_wall()
    _draw_side_door()
    _draw_window()
    _draw_banners()
    _draw_hanging_lamp(180.0, 35.0, 37.0)
    _draw_hanging_lamp(298.0, 27.0, 29.0)
    _draw_door()
    _draw_floor()
    _draw_wake_traces()
    _draw_altar()
    _draw_priest()
    _draw_shadow()
    _draw_vendor()
    _draw_smoke()
    _draw_motes()


# ---------------------------------------------------------------- 墙面与彩窗

func _draw_wall() -> void:
    var top := Color("110e0c")
    var bottom := Color("261c16")
    var bands := 8
    for i in bands:
        var t := float(i) / float(bands - 1)
        draw_rect(Rect2(0.0, FLOOR_Y * float(i) / float(bands), W, FLOOR_Y / float(bands) + 1.0), top.lerp(bottom, t))
    # 最左端角落压暗阴影（未标侧门隐在暗影里）
    draw_rect(Rect2(0.0, 7.0, 44.0, FLOOR_Y - 7.0), Color(0.015, 0.012, 0.012, 0.52))
    draw_rect(Rect2(44.0, 7.0, 14.0, FLOOR_Y - 7.0), Color(0.015, 0.012, 0.012, 0.24))
    # 石砖缝
    for row in 9:
        var y := 20.0 + row * 22.0
        if y > FLOOR_Y - 4.0:
            break
        draw_rect(Rect2(0.0, y, W, 1.0), Color(0.03, 0.025, 0.02, 0.35))
        var x := 26.0 if row % 2 == 0 else 0.0
        while x < W:
            draw_rect(Rect2(x, y + 1.0, 1.0, 21.0), Color(0.03, 0.025, 0.02, 0.28))
            x += 52.0
    # 顶梁
    draw_rect(Rect2(0.0, 0.0, W, 7.0), Color("0a0807"))
    draw_rect(Rect2(0.0, 7.0, W, 1.0), Color(0.32, 0.25, 0.18, 0.5))
    # 两根壁柱（隔开左侧祭坛区、中偏左电缆阴影区与右侧摊位区）
    for px in [46.0, 282.0]:
        draw_rect(Rect2(px, 7.0, 14.0, FLOOR_Y - 7.0), Color(0.09, 0.075, 0.065, 0.55))
        draw_rect(Rect2(px, 7.0, 2.0, FLOOR_Y - 7.0), Color(0.34, 0.27, 0.2, 0.35))
        draw_rect(Rect2(px + 12.0, 7.0, 2.0, FLOOR_Y - 7.0), Color(0.0, 0.0, 0.0, 0.4))
        draw_rect(Rect2(px - 3.0, 14.0, 20.0, 5.0), Color("2c231c"))
        draw_rect(Rect2(px - 3.0, 14.0, 20.0, 1.0), Color(0.50, 0.40, 0.28, 0.55))
        draw_rect(Rect2(px - 3.0, 40.0, 20.0, 2.0), Color("241c16"))
        draw_rect(Rect2(px - 3.0, FLOOR_Y - 10.0, 20.0, 10.0), Color("2c231c"))
        draw_rect(Rect2(px - 3.0, FLOOR_Y - 10.0, 20.0, 1.0), Color(0.50, 0.40, 0.28, 0.5))


func _draw_side_door() -> void:
    ## 最左端阴影里的未标侧门：无标牌、无箭头、无发光引导。
    var cx := SIDE_DOOR_X
    var door_w := 20.0
    var door_h := 58.0
    var top_y := FLOOR_Y - door_h
    var left_x := cx - door_w * 0.5
    # 暗铁框
    draw_rect(Rect2(left_x - 2.0, top_y - 2.0, door_w + 4.0, door_h + 2.0), Color(0.03, 0.025, 0.024, 0.92))
    draw_rect(Rect2(left_x - 2.0, top_y - 2.0, door_w + 4.0, 1.0), Color(0.16, 0.14, 0.13, 0.45))
    # 门扇
    draw_rect(Rect2(left_x, top_y, door_w, door_h), Color(0.075, 0.068, 0.066, 0.96))
    draw_rect(Rect2(left_x + 2.0, top_y + 4.0, door_w - 4.0, 22.0), Color(0.055, 0.05, 0.048, 0.9))
    draw_rect(Rect2(left_x + 2.0, top_y + 30.0, door_w - 4.0, 22.0), Color(0.055, 0.05, 0.048, 0.9))
    # 极暗门缝与把手
    draw_rect(Rect2(left_x + door_w - 1.0, top_y, 1.0, door_h), Color(0.01, 0.01, 0.01, 0.9))
    draw_rect(Rect2(left_x + door_w - 5.0, top_y + 31.0, 3.0, 1.5), Color(0.26, 0.24, 0.22, 0.55))


func _draw_window() -> void:
    var cx := ALTAR_X
    var lv := clampf(float(GameState.altar_level), 0.0, 8.0)
    var pulse := 0.5 + 0.5 * sin(time * 0.9)
    var flash := clampf(buy_flash / 0.6, 0.0, 1.0)
    var glow := 0.05 + 0.04 * pulse + 0.02 * lv + 0.2 * flash

    # 尖拱外框 → 石框 → 玻璃底
    draw_colored_polygon(_arch_points(cx, 44.0, 20.0, 118.0, 34.0, 10), Color("080706"))
    draw_colored_polygon(_arch_points(cx, 41.0, 24.0, 115.0, 31.0, 10), Color("2e261f"))
    draw_colored_polygon(_arch_points(cx, 39.0, 26.0, 114.0, 30.0, 10), Color("4a3d2f"))
    var inner := _arch_points(cx, 36.0, 29.0, 112.0, 28.0, 10)
    draw_colored_polygon(inner, Color("0c1014"))

    # 下段彩色玻璃：4 列 × 3 行
    var palette: Array[Color] = [Color("1f4a55"), Color("8a5620"), Color("5e211d"), Color("34264e")]
    var col_w := 70.0 / 4.0
    for col in 4:
        for row in 3:
            var idx := (col * 2 + row) % 4
            var col_v := palette[idx]
            var bright := 0.82 + 0.18 * float((col + row) % 3) / 2.0
            var x0 := cx - 35.0 + col * col_w
            var y0 := 60.0 + row * 17.0
            draw_rect(Rect2(x0 + 0.5, y0 + 0.5, col_w - 1.0, 16.0), col_v.darkened(1.0 - bright))
            draw_rect(Rect2(x0 + 2.5, y0 + 3.0, col_w - 7.0, 10.0), col_v.lightened(0.12 * bright + 0.05))

    # 上段尖拱玻璃
    draw_colored_polygon(_arch_points(cx, 34.0, 32.0, 62.0, 26.0, 8), Color("1c4450"))
    draw_colored_polygon(_arch_points(cx, 24.0, 38.0, 62.0, 18.0, 8), Color("7a4a1e"))
    draw_colored_polygon(_arch_points(cx, 14.0, 45.0, 62.0, 10.0, 8), Color("9c6a26"))
    draw_polyline(_closed(_arch_points(cx, 34.0, 32.0, 62.0, 26.0, 8)), Color(0.04, 0.035, 0.03, 0.9), 1.5)
    draw_polyline(_closed(_arch_points(cx, 24.0, 38.0, 62.0, 18.0, 8)), Color(0.04, 0.035, 0.03, 0.9), 1.5)
    draw_polyline(_closed(_arch_points(cx, 14.0, 45.0, 62.0, 10.0, 8)), Color(0.04, 0.035, 0.03, 0.9), 1.2)

    # 铅条分格
    for k in 3:
        var lx := cx - 35.0 + col_w * float(k + 1)
        draw_rect(Rect2(lx - 0.5, 60.0, 1.0, 51.0), Color(0.04, 0.035, 0.03, 0.95))
    draw_rect(Rect2(cx - 35.0, 77.0, 70.0, 1.0), Color(0.04, 0.035, 0.03, 0.95))
    draw_rect(Rect2(cx - 35.0, 94.0, 70.0, 1.0), Color(0.04, 0.035, 0.03, 0.95))
    draw_rect(Rect2(cx - 35.0, 60.0, 70.0, 1.0), Color(0.04, 0.035, 0.03, 0.95))

    # 中央圆徽：金环 + 炉火
    draw_circle(Vector2(cx, 80.0), 17.0, Color("120f0d"))
    draw_arc(Vector2(cx, 80.0), 16.0, 0.0, TAU, 28, GOLD, 2.0)
    draw_arc(Vector2(cx, 80.0), 12.5, 0.0, TAU, 24, Color(0.55, 0.42, 0.22, 0.8), 1.0)
    for i in 8:
        var a := TAU * float(i) / 8.0 + time * 0.12
        draw_circle(Vector2(cx, 80.0) + Vector2(cos(a), sin(a)) * 14.2, 1.0, Color(1.0, 0.86, 0.52, 0.85))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx, 72.0), Vector2(cx + 5.0, 80.0), Vector2(cx + 3.5, 86.0),
        Vector2(cx - 3.5, 86.0), Vector2(cx - 5.0, 80.0),
    ]), Color(0.94, 0.58, 0.24, 0.95))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx, 77.0), Vector2(cx + 2.2, 82.5), Vector2(cx, 85.0), Vector2(cx - 2.2, 82.5),
    ]), Color(1.0, 0.90, 0.62, 0.95))
    draw_circle(Vector2(cx, 80.0), 30.0, Color(GOLD.r, GOLD.g, GOLD.b, glow))

    # 整面窗的内透光与斜落光柱
    draw_colored_polygon(inner, Color(1.0, 0.78, 0.42, 0.08 + 0.05 * pulse + 0.03 * lv + 0.25 * flash))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx - 30.0, 113.0), Vector2(cx + 30.0, 113.0), Vector2(cx + 62.0, FLOOR_Y), Vector2(cx - 12.0, FLOOR_Y),
    ]), Color(1.0, 0.82, 0.5, 0.035 + 0.02 * pulse + 0.01 * lv + 0.08 * flash))


func _draw_banners() -> void:
    _draw_banner(258.0, 26.0, 16.0, 50.0, 0.0)
    _draw_banner(306.0, 26.0, 16.0, 50.0, 1.7)


func _draw_banner(x: float, y: float, w: float, h: float, phase: float) -> void:
    var sway := sin(time * 1.1 + phase) * 1.0
    draw_rect(Rect2(x - 3.0, y - 2.0, w + 6.0, 2.0), Color("8a6a3a"))
    draw_circle(Vector2(x - 3.0, y - 1.0), 1.4, GOLD)
    draw_circle(Vector2(x + w + 3.0, y - 1.0), 1.4, GOLD)
    draw_colored_polygon(PackedVector2Array([
        Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h),
        Vector2(x + w * 0.5 + sway, y + h - 7.0), Vector2(x, y + h),
    ]), Color("4c1714"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(x + w * 0.5, y), Vector2(x + w, y), Vector2(x + w, y + h),
        Vector2(x + w * 0.5 + sway, y + h - 7.0),
    ]), Color("3a100e"))
    draw_rect(Rect2(x + 1.0, y + 1.0, 1.0, h - 3.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.65))
    draw_rect(Rect2(x + w - 2.0, y + 1.0, 1.0, h - 3.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.5))
    var cx := x + w * 0.5
    draw_arc(Vector2(cx, y + 17.0), 5.0, 0.0, TAU, 14, Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 1.4)
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx, y + 13.0), Vector2(cx + 2.2, y + 17.5), Vector2(cx, y + 21.0), Vector2(cx - 2.2, y + 17.5),
    ]), Color(0.95, 0.82, 0.45, 0.9))
    draw_rect(Rect2(cx - 0.5, y + 25.0, 1.0, 14.0), Color(GOLD.r, GOLD.g, GOLD.b, 0.45))


func _draw_hanging_lamp(x: float, chain_bottom: float, lamp_y: float) -> void:
    draw_rect(Rect2(x - 0.5, 7.0, 1.5, chain_bottom - 7.0), Color("3a3028"))
    var cy := 12.0
    while cy < chain_bottom - 1.0:
        draw_rect(Rect2(x - 1.5, cy, 3.0, 2.0), Color("5a4a36"))
        cy += 6.0
    var flick := sin(time * 6.3 + x) * 1.0
    draw_colored_polygon(PackedVector2Array([
        Vector2(x - 6.0, lamp_y), Vector2(x + 6.0, lamp_y), Vector2(x + 4.0, lamp_y + 6.0), Vector2(x - 4.0, lamp_y + 6.0),
    ]), Color("4a3a28"))
    draw_rect(Rect2(x - 7.0, lamp_y - 1.0, 14.0, 2.0), Color("8a6a3a"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(x - 3.0, lamp_y - 1.0), Vector2(x + 3.0, lamp_y - 1.0), Vector2(x, lamp_y - 5.0),
    ]), Color("6a563c"))
    draw_circle(Vector2(x, lamp_y + 8.0), 17.0 + flick, Color(1.0, 0.72, 0.32, 0.08))
    draw_colored_polygon(PackedVector2Array([
        Vector2(x - 2.0, lamp_y + 8.0), Vector2(x + 2.0, lamp_y + 8.0), Vector2(x + flick * 0.6, lamp_y + 2.0),
    ]), Color(1.0, 0.70, 0.30, 0.95))
    draw_circle(Vector2(x, lamp_y + 7.0), 1.4, Color(1.0, 0.93, 0.72))


# ---------------------------------------------------------------- 朝圣之门

func _draw_door() -> void:
    var cx := DOOR_X
    var near := 1.0 if near_id == "gate" else 0.0
    var pulse := 0.5 + 0.5 * sin(time * 2.4)
    draw_colored_polygon(_arch_points(cx, 22.0, 128.0, FLOOR_Y, 16.0, 8), Color("1f1814"))
    draw_colored_polygon(_arch_points(cx, 19.5, 131.0, FLOOR_Y, 15.0, 8), Color("3e3024"))
    draw_colored_polygon(_arch_points(cx, 15.5, 134.5, FLOOR_Y, 13.0, 8), Color("170f0b"))
    draw_rect(Rect2(cx - 15.0, 150.0, 14.0, FLOOR_Y - 150.0), Color("3f2b1d"))
    draw_rect(Rect2(cx + 1.0, 150.0, 14.0, FLOOR_Y - 150.0), Color("3f2b1d"))
    draw_colored_polygon(_arch_points(cx, 15.0, 136.0, 156.0, 12.0, 8), Color("34241a"))
    for i in 3:
        draw_rect(Rect2(cx - 12.0 + i * 4.5, 153.0, 1.0, FLOOR_Y - 155.0), Color(0.12, 0.08, 0.06, 0.75))
        draw_rect(Rect2(cx + 3.5 + i * 4.5, 153.0, 1.0, FLOOR_Y - 155.0), Color(0.12, 0.08, 0.06, 0.75))
    draw_rect(Rect2(cx - 15.0, 172.0, 14.0, 2.0), Color("2a1c13"))
    draw_rect(Rect2(cx + 1.0, 172.0, 14.0, 2.0), Color("2a1c13"))
    draw_rect(Rect2(cx - 15.0, 200.0, 14.0, 2.0), Color("2a1c13"))
    draw_rect(Rect2(cx + 1.0, 200.0, 14.0, 2.0), Color("2a1c13"))
    var leak := 0.30 + 0.22 * pulse + 0.40 * near
    draw_rect(Rect2(cx - 1.0, 142.0, 2.0, FLOOR_Y - 145.0), Color(1.0, 0.78, 0.36, 0.20 + 0.35 * leak))
    draw_rect(Rect2(cx - 15.0, FLOOR_Y - 3.0, 30.0, 3.0), Color(1.0, 0.82, 0.42, 0.25 + 0.45 * leak))
    draw_arc(Vector2(cx - 4.0, 182.0), 3.0, 0.0, TAU, 10, Color("c9a24a"), 1.2)
    draw_arc(Vector2(cx + 4.0, 182.0), 3.0, 0.0, TAU, 10, Color("c9a24a"), 1.2)
    draw_rect(Rect2(cx - 24.0, FLOOR_Y - 1.0, 48.0, 5.0), Color("4a3c2e"))
    draw_rect(Rect2(cx - 24.0, FLOOR_Y - 1.0, 48.0, 1.0), Color(0.66, 0.55, 0.4, 0.6))

    draw_circle(Vector2(cx, 90.0), 15.0, Color("0a0807"))
    draw_circle(Vector2(cx, 90.0), 13.0, Color("2e261f"))
    draw_circle(Vector2(cx, 90.0), 10.0, Color("5a2420"))
    draw_rect(Rect2(cx - 10.0, 89.0, 20.0, 2.0), Color("0c0a09"))
    draw_rect(Rect2(cx - 1.0, 80.0, 2.0, 20.0), Color("0c0a09"))
    draw_circle(Vector2(cx, 90.0), 10.0, Color(1.0, 0.7, 0.35, 0.10 + 0.06 * pulse))

    _draw_sconce(cx - 27.0, 158.0)
    _draw_sconce(cx + 27.0, 158.0)
    draw_circle(Vector2(cx, 188.0), 36.0, Color(1.0, 0.74, 0.34, 0.04 + 0.05 * pulse + 0.10 * near))


func _draw_sconce(x: float, y: float) -> void:
    draw_rect(Rect2(x - 4.0, y, 8.0, 2.0), Color("2a2019"))
    draw_rect(Rect2(x - 2.5, y - 5.0, 5.0, 6.0), Color("6b5a3c"))
    draw_rect(Rect2(x - 3.0, y - 6.0, 6.0, 1.5), Color("a58448"))
    var flick := sin(time * 6.7 + x * 0.5) * 1.2
    draw_circle(Vector2(x, y - 10.0), 15.0 + flick, Color(1.0, 0.72, 0.32, 0.07))
    draw_colored_polygon(PackedVector2Array([
        Vector2(x - 2.2, y - 6.0), Vector2(x + 2.2, y - 6.0), Vector2(x + sin(time * 5.1 + x) * 1.3, y - 12.0 - flick * 0.6),
    ]), Color(1.0, 0.66, 0.28, 0.95))
    draw_circle(Vector2(x, y - 8.0), 1.3, Color(1.0, 0.93, 0.72))


# ---------------------------------------------------------------- 地面与醒来痕迹

func _draw_floor() -> void:
    draw_rect(Rect2(0.0, FLOOR_Y, W, H - FLOOR_Y), Color("1f1612"))
    draw_rect(Rect2(0.0, FLOOR_Y, W, 2.0), Color("0c0908"))
    draw_rect(Rect2(0.0, FLOOR_Y + 2.0, W, 1.0), Color(0.42, 0.34, 0.26, 0.35))
    for i in 3:
        draw_rect(Rect2(0.0, FLOOR_Y + 12.0 + i * 14.0, W, 1.0), Color(0.05, 0.04, 0.03, 0.5))
    for i in 10:
        var x := 18.0 + i * 52.0 + (i % 3) * 9.0
        draw_rect(Rect2(x, FLOOR_Y + 2.0, 1.0, 12.0), Color(0.05, 0.04, 0.03, 0.4))
        draw_rect(Rect2(x + 22.0, FLOOR_Y + 14.0, 1.0, 12.0), Color(0.05, 0.04, 0.03, 0.4))
        draw_rect(Rect2(x - 8.0, FLOOR_Y + 26.0, 1.0, 14.0), Color(0.05, 0.04, 0.03, 0.4))

    # 红毯：从醒来点右侧铺到朝圣之门
    var rx := 184.0
    var rw := 292.0
    var ry := FLOOR_Y + 3.0
    draw_rect(Rect2(rx, ry, rw, 13.0), Color("3c1714"))
    draw_rect(Rect2(rx, ry, rw, 1.0), Color(0.78, 0.58, 0.28, 0.55))
    draw_rect(Rect2(rx, ry + 12.0, rw, 1.0), Color(0.78, 0.58, 0.28, 0.45))
    draw_rect(Rect2(rx + 4.0, ry + 2.5, rw - 8.0, 1.0), Color(0.55, 0.22, 0.16, 0.6))
    draw_rect(Rect2(rx + 4.0, ry + 9.5, rw - 8.0, 1.0), Color(0.55, 0.22, 0.16, 0.6))
    var x := rx + 14.0
    while x < rx + rw - 10.0:
        draw_colored_polygon(PackedVector2Array([
            Vector2(x, ry + 6.5), Vector2(x + 4.0, ry + 3.5), Vector2(x + 8.0, ry + 6.5),
            Vector2(x + 4.0, ry + 9.5),
        ]), Color(0.78, 0.58, 0.28, 0.30))
        x += 22.0
    draw_rect(Rect2(rx - 2.0, ry - 1.0, 2.0, 15.0), Color(0.75, 0.56, 0.28, 0.5))
    draw_rect(Rect2(rx + rw, ry - 1.0, 2.0, 15.0), Color(0.75, 0.56, 0.28, 0.5))


func _draw_wake_traces() -> void:
    ## 老僧与祭坛底座旁的醒来点：地面少量蜡渍与线头细节。
    var wx := WAKE_X
    var y := FLOOR_Y + 2.0
    # 淡米黄冷却蜡渍
    _ellipse(Vector2(wx - 7.0, y + 3.0), 6.5, 2.2, Color(0.84, 0.78, 0.63, 0.42))
    _ellipse(Vector2(wx + 6.0, y + 6.0), 4.5, 1.7, Color(0.80, 0.74, 0.58, 0.36))
    _ellipse(Vector2(wx + 1.0, y + 2.0), 3.0, 1.2, Color(0.90, 0.85, 0.70, 0.45))
    draw_rect(Rect2(wx - 13.0, y + 5.0, 2.0, 1.0), Color(0.82, 0.76, 0.60, 0.38))
    # 剪断的缝合线头（深红与黑线）
    draw_polyline(PackedVector2Array([
        Vector2(wx - 4.0, y + 7.0), Vector2(wx - 1.0, y + 5.5), Vector2(wx + 2.0, y + 8.0),
    ]), Color(0.56, 0.16, 0.14, 0.78), 1.0)
    draw_polyline(PackedVector2Array([
        Vector2(wx + 8.0, y + 3.0), Vector2(wx + 11.5, y + 4.5), Vector2(wx + 13.0, y + 3.0),
    ]), Color(0.10, 0.08, 0.08, 0.85), 1.0)
    draw_line(Vector2(wx - 10.0, y + 2.0), Vector2(wx - 8.0, y + 4.5), Color(0.45, 0.14, 0.12, 0.70), 1.0)


# ---------------------------------------------------------------- 左侧：祭坛底座与焊坛老僧

func _draw_altar() -> void:
    var cx := ALTAR_X
    var lv := GameState.altar_level
    var pulse := 0.5 + 0.5 * sin(time * 2.0)
    var flash := clampf(buy_flash / 0.6, 0.0, 1.0)
    var base_y := FLOOR_Y - 8.0

    # 连体石座与铁焊延伸座（向左一直包到焊坛老僧脚下，体现“焊在底座上”）
    draw_rect(Rect2(PRIEST_X - 18.0, FLOOR_Y - 5.0, (cx + 34.0) - (PRIEST_X - 18.0), 7.0), Color("28211c"))
    draw_rect(Rect2(PRIEST_X - 18.0, FLOOR_Y - 5.0, (cx + 34.0) - (PRIEST_X - 18.0), 1.0), Color(0.45, 0.37, 0.29, 0.55))
    # 焊接铁板与铆钉（把老僧和祭坛底座焊成一个整体）
    draw_rect(Rect2(PRIEST_X - 14.0, base_y - 4.0, 36.0, 8.0), Color("302a26"))
    draw_rect(Rect2(PRIEST_X - 14.0, base_y - 4.0, 36.0, 1.0), Color(0.52, 0.44, 0.36, 0.6))
    for rx in [PRIEST_X - 10.0, PRIEST_X - 2.0, PRIEST_X + 6.0, PRIEST_X + 14.0]:
        draw_rect(Rect2(rx, base_y - 2.0, 2.0, 2.0), Color("645646"))
    # 焊缝与输油管线
    draw_line(Vector2(PRIEST_X + 12.0, base_y - 20.0), Vector2(cx - 24.0, base_y - 12.0), Color("1f1b19"), 2.5)
    draw_line(Vector2(PRIEST_X + 10.0, base_y - 10.0), Vector2(cx - 24.0, base_y - 6.0), Color("3c2f24"), 2.0)
    draw_line(Vector2(PRIEST_X + 18.0, base_y - 4.0), Vector2(cx - 26.0, base_y - 4.0), Color(0.76, 0.42, 0.18, 0.55), 1.2)

    # 祭坛台阶
    draw_rect(Rect2(cx - 32.0, base_y, 64.0, 4.0), Color("3a3029"))
    draw_rect(Rect2(cx - 32.0, base_y, 64.0, 1.0), Color(0.52, 0.43, 0.33, 0.6))

    # 台身与雕板
    draw_rect(Rect2(cx - 26.0, base_y - 26.0, 52.0, 26.0), Color("3f362d"))
    draw_rect(Rect2(cx - 26.0, base_y - 26.0, 52.0, 2.0), Color("564a3c"))
    draw_rect(Rect2(cx - 26.0, base_y - 2.0, 52.0, 2.0), Color("2a231e"))
    for px in [cx - 22.0, cx + 8.0]:
        draw_rect(Rect2(px, base_y - 21.0, 14.0, 15.0), Color(0.2, 0.16, 0.13, 0.9))
        draw_rect(Rect2(px, base_y - 21.0, 14.0, 15.0), Color(0.55, 0.45, 0.32, 0.35), false, 1.0)
    # 台面
    draw_rect(Rect2(cx - 30.0, base_y - 31.0, 60.0, 6.0), Color("5e5244"))
    draw_rect(Rect2(cx - 30.0, base_y - 31.0, 60.0, 1.0), Color("7d6f5b"))
    draw_rect(Rect2(cx - 30.0, base_y - 26.0, 60.0, 1.0), Color("241d18"))

    # 祭布：坛位越高垂得越长
    var cloth_h := 22.0 + minf(float(lv), 6.0) * 1.5
    draw_rect(Rect2(cx - 8.0, base_y - 26.0, 16.0, cloth_h), Color("6d221c"))
    draw_rect(Rect2(cx - 8.0, base_y - 26.0, 2.0, cloth_h), Color("c9a24a"))
    draw_rect(Rect2(cx + 6.0, base_y - 26.0, 2.0, cloth_h), Color("c9a24a"))
    draw_rect(Rect2(cx - 1.0, base_y - 16.0, 2.0, 10.0), Color(0.95, 0.82, 0.45, 0.85))
    draw_rect(Rect2(cx - 4.0, base_y - 13.0, 8.0, 2.0), Color(0.95, 0.82, 0.45, 0.85))

    # 香炉
    var top_y := base_y - 31.0
    var bowl_y := top_y - 13.0
    draw_line(Vector2(cx - 7.0, bowl_y + 8.0), Vector2(cx - 9.0, top_y), Color("5a4a32"), 2.0)
    draw_line(Vector2(cx + 7.0, bowl_y + 8.0), Vector2(cx + 9.0, top_y), Color("5a4a32"), 2.0)
    draw_line(Vector2(cx, bowl_y + 11.0), Vector2(cx, top_y), Color("4a3c28"), 2.0)
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx - 11.0, bowl_y), Vector2(cx + 11.0, bowl_y), Vector2(cx + 8.0, bowl_y + 9.0),
        Vector2(cx + 4.0, bowl_y + 12.0), Vector2(cx - 4.0, bowl_y + 12.0), Vector2(cx - 8.0, bowl_y + 9.0),
    ]), Color("6b5a3c"))
    draw_rect(Rect2(cx - 12.0, bowl_y - 2.0, 24.0, 3.0), Color("c9a24a"))
    draw_rect(Rect2(cx - 12.0, bowl_y - 2.0, 24.0, 1.0), Color("f0d489"))
    draw_rect(Rect2(cx - 11.0, bowl_y + 3.0, 22.0, 1.0), Color(0.92, 0.76, 0.4, 0.5))
    draw_arc(Vector2(cx - 13.0, bowl_y + 2.0), 3.2, -PI * 0.5, PI * 0.6, 8, Color("c9a24a"), 1.6)
    draw_arc(Vector2(cx + 13.0, bowl_y + 2.0), 3.2, PI * 0.4, PI * 1.5, 8, Color("c9a24a"), 1.6)
    if lv >= 2:
        draw_rect(Rect2(cx - 10.0, bowl_y + 5.0, 20.0, 1.5), Color(0.92, 0.76, 0.4, 0.8))
    if lv >= 4:
        draw_circle(Vector2(cx - 10.0, bowl_y + 12.0), 1.5, GOLD)
        draw_circle(Vector2(cx + 10.0, bowl_y + 12.0), 1.5, GOLD)

    # 炉火
    var flick := sin(time * 9.0) * 1.2
    draw_circle(Vector2(cx, bowl_y - 3.0), 9.0 + minf(float(lv), 6.0) * 0.5, Color(1.0, 0.62, 0.25, 0.10 + 0.025 * minf(float(lv), 8.0) + 0.05 * pulse + 0.25 * flash))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx - 5.0, bowl_y - 1.0), Vector2(cx + 5.0, bowl_y - 1.0), Vector2(cx + 2.0 + flick * 0.5, bowl_y - 9.0),
        Vector2(cx + flick, bowl_y - 13.0), Vector2(cx - 2.0 + flick * 0.5, bowl_y - 8.0),
    ]), Color(1.0, 0.58, 0.24, 0.9))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx - 2.5, bowl_y - 1.0), Vector2(cx + 2.5, bowl_y - 1.0), Vector2(cx + flick * 0.4, bowl_y - 7.0),
    ]), Color(1.0, 0.9, 0.6, 0.95))

    # 蜡烛：随坛位点亮更多
    var candle_xs: Array[float] = [cx - 22.0, cx + 22.0, cx - 26.0, cx + 26.0, cx - 18.0, cx + 18.0]
    var lit := clampi(2 + lv, 2, candle_xs.size())
    for i in candle_xs.size():
        var px := candle_xs[i]
        var ch := 6.0 + float(i % 3) * 1.5
        draw_rect(Rect2(px - 1.5, top_y - 16.0 - ch, 3.0, ch), Color("cfc6b6"))
        if i < lit:
            var fy := top_y - 17.0 - ch
            draw_circle(Vector2(px, fy - 1.0), 8.0 + minf(float(lv), 5.0) * 0.5, Color(1.0, 0.72, 0.32, 0.10 + 0.04 * pulse + 0.15 * flash))
            draw_colored_polygon(PackedVector2Array([
                Vector2(px - 1.4, fy + 1.0), Vector2(px + 1.4, fy + 1.0), Vector2(px + sin(time * 8.0 + i) * 0.5, fy - 3.0),
            ]), Color(1.0, 0.78, 0.36, 0.95))
            draw_circle(Vector2(px, fy), 1.3, Color("ffe9a8"))

    # 坛位 ≥ 3：香炉背后浮起一圈淡金弧光
    if lv >= 3:
        var halo := clampf(float(lv - 2) / 6.0, 0.0, 1.0)
        draw_arc(Vector2(cx, base_y - 44.0), 24.0, PI * 1.08, PI * 1.92, 20, Color(GOLD.r, GOLD.g, GOLD.b, 0.20 + 0.35 * halo + 0.10 * pulse), 1.5)
        draw_arc(Vector2(cx, base_y - 44.0), 29.0, PI * 1.16, PI * 1.84, 20, Color(GOLD.r, GOLD.g, GOLD.b, 0.10 + 0.20 * halo), 1.0)


func _draw_priest() -> void:
    ## 焊坛老僧：半截身子焊在祭坛左侧铁座上，缠着输油管与念经磁带。
    var bob := 0.8 if sin(time * 1.2) > 0.6 else 0.0
    var breath := sin(time * 1.5) * 0.6
    draw_set_transform(Vector2(PRIEST_X, FLOOR_Y - 10.0), 0.0, Vector2.ONE)
    # 焊接底座环箍（固定不动）
    draw_rect(Rect2(-13.0, -4.0, 26.0, 8.0), Color("3c342e"))
    draw_rect(Rect2(-13.0, -4.0, 26.0, 1.0), Color("706252"))
    draw_rect(Rect2(-11.0, 2.0, 22.0, 2.0), Color("1f1916"))
    draw_set_transform(Vector2(PRIEST_X, FLOOR_Y - 10.0 - bob), 0.0, Vector2.ONE)

    # 上半身僧袍（嵌进焊座）
    draw_colored_polygon(PackedVector2Array([
        Vector2(-12.0, 0.0), Vector2(12.0, 0.0), Vector2(10.0 + breath * 0.3, -36.0),
        Vector2(7.0, -45.0), Vector2(-7.0, -45.0), Vector2(-10.0 - breath * 0.3, -36.0),
    ]), Color("5c2a25"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(-4.0, 0.0), Vector2(4.0, 0.0), Vector2(3.5, -36.0), Vector2(0.0, -41.0), Vector2(-3.5, -36.0),
    ]), Color("7e3a30"))
    # 圣带与缠绕的黑色磁带/油管
    draw_rect(Rect2(-8.0, -45.0, 16.0, 3.0), Color("c9a24a"))
    draw_rect(Rect2(1.0, -42.0, 3.0, 38.0), Color(0.79, 0.64, 0.29, 0.65))
    draw_line(Vector2(-10.0, -28.0), Vector2(10.0, -18.0), Color("1d1a18"), 2.0)
    draw_line(Vector2(-9.0, -14.0), Vector2(11.0, -8.0), Color("2c2620"), 1.6)
    # 双臂
    draw_line(Vector2(-9.0, -38.0), Vector2(-14.0, -26.0), Color("5c2a25"), 4.0)
    draw_line(Vector2(-14.0, -26.0), Vector2(-9.0, -20.0), Color("5c2a25"), 4.0)
    draw_circle(Vector2(-8.5, -19.0), 2.2, Color("e0c4a0"))
    draw_line(Vector2(9.0, -38.0), Vector2(14.0, -24.0), Color("5c2a25"), 4.0)
    draw_circle(Vector2(14.5, -23.0), 2.2, Color("e0c4a0"))
    # 牧杖 + 提灯
    draw_line(Vector2(16.0, -62.0), Vector2(15.0, 2.0), Color("8a6a3a"), 2.4)
    draw_line(Vector2(16.0, -62.0), Vector2(15.0, 2.0), Color("b08a4f"), 1.0)
    draw_arc(Vector2(10.0, -62.0), 6.0, -PI * 0.2, PI * 0.95, 8, Color("8a6a3a"), 2.0)
    draw_rect(Rect2(5.0, -58.0, 1.2, 6.0), Color("c9a24a"))
    var lantern_glow := 0.5 + 0.5 * sin(time * 3.1)
    draw_circle(Vector2(5.0, -47.0), 14.0 + lantern_glow * 2.0, Color(1.0, 0.74, 0.34, 0.09 + 0.04 * lantern_glow))
    draw_rect(Rect2(1.0, -52.0, 8.0, 10.0), Color("c9a24a"))
    draw_rect(Rect2(2.2, -50.8, 5.6, 7.6), Color(0.96, 0.78, 0.38, 0.92))
    draw_circle(Vector2(5.0, -47.0), 2.0, Color(1.0, 0.95, 0.75))
    draw_rect(Rect2(0.0, -53.5, 10.0, 1.8), Color("8a6a34"))
    draw_rect(Rect2(2.0, -42.0, 6.0, 1.2), Color("8a6a34"))
    # 兜帽、脸与长须
    draw_circle(Vector2(-1.0, -58.0), 10.0, Color("3e211e"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(-8.0, -63.0), Vector2(-2.0, -76.0), Vector2(5.0, -64.0),
    ]), Color("3e211e"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(-6.0, -64.0), Vector2(-2.0, -73.0), Vector2(3.0, -64.0),
    ]), Color("4c2a26"))
    _ellipse(Vector2(1.0, -57.5), 5.4, 6.4, Color("17100e"))
    draw_rect(Rect2(-1.5, -58.5, 1.6, 1.6), Color(0.96, 0.82, 0.48, 0.95))
    draw_rect(Rect2(2.5, -58.5, 1.6, 1.6), Color(0.96, 0.82, 0.48, 0.95))
    draw_rect(Rect2(-3.5, -65.0, 9.0, 1.5), Color(0.79, 0.64, 0.29, 0.85))
    draw_colored_polygon(PackedVector2Array([
        Vector2(-3.0, -52.0), Vector2(5.0, -52.0), Vector2(4.0, -43.0), Vector2(1.0, -36.0), Vector2(-2.0, -43.0),
    ]), Color("c9bfae"))
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- 中偏左（电缆阴影）：废片

func _draw_shadow() -> void:
    var cx := SHADOW_X
    # 独立电缆阴影与垂落电缆束
    _ellipse(Vector2(cx, 178.0), 26.0, 42.0, Color(0.015, 0.014, 0.02, 0.46))
    for i in 5:
        var bx := cx - 18.0 + float(i) * 9.0
        var sag := 10.0 + float(i % 3) * 7.0
        var end_y := 146.0 + float((i * 19) % 42)
        var pts := PackedVector2Array([
            Vector2(bx, 7.0),
            Vector2(bx - 3.0 + float(i % 2) * 6.0, end_y * 0.55),
            Vector2(bx + sin(time * 0.7 + float(i)) * 1.2, end_y + sag * 0.2),
        ])
        draw_polyline(pts, Color(0.06, 0.06, 0.07, 0.92), 2.0 if i % 2 == 0 else 1.2)
        draw_polyline(pts, Color(0.24, 0.26, 0.28, 0.25), 1.0)
    # 电缆横挂弧线
    draw_arc(Vector2(cx, 118.0), 24.0, 0.15 * PI, 0.85 * PI, 12, Color(0.05, 0.05, 0.06, 0.85), 1.8)
    draw_arc(Vector2(cx + 4.0, 128.0), 20.0, 0.18 * PI, 0.82 * PI, 12, Color(0.08, 0.09, 0.10, 0.75), 1.2)

    # 废片轮廓
    var attention := 1.0 if near_id == "shadow" else 0.0
    var a := 0.42 + 0.07 * sin(time * 1.6 + 0.5) + 0.14 * shadow_attention + 0.10 * attention
    var ink := Color(0.02, 0.015, 0.022)
    var drift := sin(time * 0.8) * 1.2
    draw_circle(Vector2(cx + drift, 151.0), 9.0, Color(ink.r, ink.g, ink.b, a + 0.12))
    draw_colored_polygon(PackedVector2Array([
        Vector2(cx - 7.0, 156.0), Vector2(cx + 8.0, 156.0),
        Vector2(cx + 13.0 + sin(time * 1.1) * 1.5, 188.0), Vector2(cx + 16.0, 209.0),
        Vector2(cx + 8.0, 205.0), Vector2(cx + 3.0, 213.0), Vector2(cx - 3.0, 206.0),
        Vector2(cx - 9.0, 213.0), Vector2(cx - 14.0, 206.0),
        Vector2(cx - 12.0 + sin(time * 1.3) * 1.5, 186.0),
    ]), Color(ink.r, ink.g, ink.b, a))
    draw_arc(Vector2(cx - 15.0, 176.0), 8.0 + sin(time * 1.7) * 1.5, PI * 0.4, PI * 1.5, 10, Color(ink.r, ink.g, ink.b, a * 0.8), 2.0)
    draw_arc(Vector2(cx + 18.0, 168.0), 7.0 + sin(time * 2.1) * 1.5, -PI * 0.5, PI * 0.6, 10, Color(ink.r, ink.g, ink.b, a * 0.8), 2.0)
    # 两点眼睛：一金一红
    var blink := 1.0 if fmod(time, 4.7) > 0.12 else 0.15
    var eye_a := clampf((0.55 + 0.25 * sin(time * 2.6)) * (1.0 + 0.6 * maxf(attention, shadow_attention)) * blink, 0.0, 1.0)
    draw_rect(Rect2(cx - 5.0, 149.0, 3.0, 2.0), Color(0.95, 0.76, 0.36, eye_a))
    draw_rect(Rect2(cx + 1.0, 149.0, 3.0, 2.0), Color(0.9, 0.32, 0.24, eye_a))
    if maxf(attention, shadow_attention) > 0.0:
        draw_circle(Vector2(cx, 162.0), 24.0, Color(0.4, 0.25, 0.3, 0.06 * maxf(attention, shadow_attention)))


# ---------------------------------------------------------------- 右侧：灰市执事

func _draw_vendor() -> void:
    var bob := 0.6 if sin(time * 1.7 + 0.8) > 0.55 else 0.0
    draw_set_transform(Vector2(VENDOR_X, FLOOR_Y), 0.0, Vector2.ONE)
    _ellipse(Vector2(0.0, 2.0), 42.0, 5.0, Color(0.0, 0.0, 0.0, 0.40))

    draw_rect(Rect2(-41.0, -104.0, 3.0, 104.0), Color("3a2a1f"))
    draw_rect(Rect2(38.0, -104.0, 3.0, 104.0), Color("3a2a1f"))
    draw_rect(Rect2(-41.0, -104.0, 1.0, 104.0), Color(0.55, 0.42, 0.28, 0.45))

    draw_set_transform(Vector2(VENDOR_X, FLOOR_Y - bob), 0.0, Vector2.ONE)
    draw_rect(Rect2(-11.0, -40.0, 22.0, 16.0), Color("2f3a3a"))
    draw_rect(Rect2(-9.0, -41.0, 18.0, 4.0), Color("8e2a21"))
    draw_line(Vector2(-9.0, -36.0), Vector2(-17.0, -35.0), Color("2f3a3a"), 3.5)
    draw_circle(Vector2(-18.0, -35.0), 2.2, Color("d8b98c"))
    draw_circle(Vector2(0.0, -46.0), 8.5, Color("d8b98c"))
    draw_rect(Rect2(-4.5, -48.0, 2.4, 2.0), Color("241a14"))
    draw_rect(Rect2(1.8, -48.0, 2.4, 2.0), Color("241a14"))
    draw_line(Vector2(-4.5, -50.0), Vector2(-2.0, -50.8), Color("3a2a20"), 1.0)
    draw_line(Vector2(1.8, -50.8), Vector2(4.4, -50.0), Color("3a2a20"), 1.0)
    draw_rect(Rect2(-2.0, -43.0, 5.0, 1.2), Color("5a3a2a"))
    draw_rect(Rect2(2.5, -43.8, 1.5, 1.0), Color("5a3a2a"))
    draw_rect(Rect2(-16.0, -54.5, 32.0, 3.5), Color("241b18"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(-9.0, -54.0), Vector2(-7.0, -67.0), Vector2(8.0, -67.0), Vector2(10.0, -54.0),
    ]), Color("2e221d"))
    draw_rect(Rect2(-9.0, -57.5, 19.0, 2.0), Color("8e2a21"))
    draw_rect(Rect2(-8.0, -63.0, 4.5, 4.5), Color("e8c15a"))
    draw_rect(Rect2(-7.0, -62.0, 2.5, 2.5), Color("a8241c"))

    draw_rect(Rect2(-39.0, -28.0, 78.0, 28.0), Color("4a3323"))
    draw_rect(Rect2(-39.0, -28.0, 78.0, 2.0), Color("2c1d14"))
    for px in [-30.0, -21.0, -3.0, 12.0, 21.0, 30.0]:
        draw_rect(Rect2(px, -26.0, 1.0, 26.0), Color(0.12, 0.08, 0.06, 0.55))
    draw_rect(Rect2(-43.0, -34.0, 86.0, 6.0), Color("6a4a30"))
    draw_rect(Rect2(-43.0, -34.0, 86.0, 1.0), Color("8a6544"))
    draw_rect(Rect2(-43.0, -28.0, 86.0, 1.0), Color("241811"))
    for px in [-35.0, 7.0]:
        draw_rect(Rect2(px, -23.0, 28.0, 16.0), Color("3a271b"))
        draw_rect(Rect2(px, -23.0, 28.0, 16.0), Color(0.72, 0.52, 0.32, 0.35), false, 1.0)
    draw_circle(Vector2(0.0, -15.0), 5.0, Color("c9a24a"))
    draw_circle(Vector2(0.0, -15.0), 3.0, Color("8e2a21"))
    draw_rect(Rect2(-1.0, -17.0, 2.0, 4.0), Color(0.96, 0.86, 0.55, 0.9))

    draw_rect(Rect2(-33.0, -39.0, 15.0, 5.0), Color("7a2a22"))
    draw_rect(Rect2(-33.0, -39.0, 15.0, 1.0), Color("c9a24a"))
    draw_rect(Rect2(-33.0, -34.0, 15.0, 1.0), Color("2a1a14"))
    for i in 3:
        var tx := 15.0 - float(i) * 1.5
        var ty := -39.0 - float(i) * 4.0
        draw_rect(Rect2(tx, ty, 14.0, 4.5), Color("e8c15a") if i % 2 == 0 else Color("d4a441"))
        draw_rect(Rect2(tx + 2.0, ty + 1.2, 2.2, 2.2), Color("a8241c"))
        draw_rect(Rect2(tx + 5.5, ty + 1.6, 6.5, 0.9), Color(0.4, 0.28, 0.1, 0.65))
    draw_rect(Rect2(3.0, -45.0, 2.6, 5.0), Color("cfc6b6"))
    draw_circle(Vector2(4.3, -46.8), 6.0, Color(1.0, 0.72, 0.32, 0.12))
    draw_circle(Vector2(4.3, -47.0), 1.5, Color("ffe9a8"))
    draw_rect(Rect2(-20.0, -36.5, 9.0, 1.2), Color(0.8, 0.62, 0.32, 0.5))

    draw_rect(Rect2(-45.0, -104.0, 90.0, 5.0), Color("3a2a1f"))
    draw_rect(Rect2(-45.0, -104.0, 90.0, 1.0), Color(0.55, 0.42, 0.28, 0.5))
    var stripes := 8
    var sw := 86.0 / float(stripes)
    for i in stripes:
        var sx := -43.0 + sw * float(i)
        var col := Color("6a201c") if i % 2 == 0 else Color("c8b48a")
        draw_rect(Rect2(sx, -100.0, sw + 0.5, 8.0), col)
        var ccx := sx + sw * 0.5
        var pts := PackedVector2Array()
        for k in 9:
            var a := PI * float(k) / 8.0
            pts.append(Vector2(ccx + cos(a) * sw * 0.5, -92.0 + sin(a) * 4.5))
        draw_colored_polygon(pts, col.darkened(0.08))
    draw_rect(Rect2(-43.0, -93.0, 86.0, 1.2), Color(0.91, 0.71, 0.29, 0.65))
    draw_circle(Vector2(0.0, -106.0), 3.0, Color("c9a24a"))
    draw_circle(Vector2(0.0, -106.0), 1.2, Color("ffe9a8"))

    draw_rect(Rect2(-12.0, -84.0, 1.0, 5.0), Color("3a2a1f"))
    draw_rect(Rect2(11.0, -84.0, 1.0, 5.0), Color("3a2a1f"))
    draw_rect(Rect2(-20.0, -80.0, 40.0, 12.0), Color("2c1f17"))
    draw_rect(Rect2(-20.0, -80.0, 40.0, 1.0), Color("c9a24a"))
    draw_rect(Rect2(-20.0, -69.0, 40.0, 1.0), Color("8a6a34"))
    draw_rect(Rect2(-15.0, -76.0, 4.0, 4.0), Color("e8c15a"))
    draw_rect(Rect2(-14.2, -75.2, 2.4, 2.4), Color("a8241c"))
    draw_rect(Rect2(-8.0, -75.0, 9.0, 1.2), Color(0.78, 0.64, 0.38, 0.8))
    draw_rect(Rect2(-8.0, -72.5, 6.0, 1.2), Color(0.78, 0.64, 0.38, 0.55))
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- 烟与尘

func _draw_smoke() -> void:
    for s in _smoke:
        var life := float(s["life"])
        var max_life := float(s["max_life"])
        var t := clampf(life / max_life, 0.0, 1.0)
        var alpha := 0.16 * sin(PI * t)
        var radius := float(s["radius"]) * (1.0 + t * 2.0)
        draw_circle(Vector2(float(s["x"]), float(s["y"])), radius, Color(0.78, 0.72, 0.62, alpha))


func _draw_motes() -> void:
    for m in _motes:
        var a := float(m["base"]) * (0.65 + 0.35 * sin(time * 2.0 + float(m["phase"])))
        var col := Color(0.96, 0.82, 0.5) if bool(m["warm"]) else Color(0.72, 0.70, 0.66)
        var sz := float(m["size"])
        draw_rect(Rect2(roundf(float(m["x"])), roundf(float(m["y"])), sz, sz), Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))


# ---------------------------------------------------------------- 绘图小工具

func _arch_points(cx: float, half_w: float, top: float, bottom: float, shoulder_drop: float, steps: int = 6) -> PackedVector2Array:
    var shoulder := top + shoulder_drop
    var pts := PackedVector2Array()
    pts.append(Vector2(cx - half_w, bottom))
    pts.append(Vector2(cx - half_w, shoulder))
    var ctrl_l := Vector2(cx - half_w * 0.92, top + shoulder_drop * 0.18)
    var apex := Vector2(cx, top)
    for i in range(1, steps + 1):
        var t := float(i) / float(steps)
        pts.append(_quad(Vector2(cx - half_w, shoulder), ctrl_l, apex, t))
    var ctrl_r := Vector2(cx + half_w * 0.92, top + shoulder_drop * 0.18)
    for i in range(1, steps + 1):
        var t := float(i) / float(steps)
        pts.append(_quad(apex, ctrl_r, Vector2(cx + half_w, shoulder), t))
    pts.append(Vector2(cx + half_w, bottom))
    return pts


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
    var out := PackedVector2Array(pts)
    out.append(pts[0])
    return out


func _quad(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
    return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color, points: int = 24) -> void:
    var pts := PackedVector2Array()
    for i in points:
        var a := TAU * float(i) / float(points)
        pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
    draw_colored_polygon(pts, color)
