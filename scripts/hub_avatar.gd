extends Node2D
class_name HubAvatar
## 大厅里的可走动小人：原点在脚下，面朝左右。
## 大厅里翻面只换外观（顺面金袍持杖 / 逆面红袍双刃），不带任何战斗数值。

var face: int = Player.Face.DEVOUT
var facing: int = 1
var moving := false
var anim_t := 0.0
var switch_t := 0.0


func _process(delta: float) -> void:
    anim_t += delta
    switch_t = maxf(switch_t - delta, 0.0)
    queue_redraw()


func flip_face() -> void:
    face = Player.Face.DEFIANT if face == Player.Face.DEVOUT else Player.Face.DEVOUT
    switch_t = 0.26


func _draw() -> void:
    var body := Color(0.90, 0.76, 0.42) if face == Player.Face.DEVOUT else Color(0.68, 0.24, 0.18)
    # 脚下投影
    _ellipse(Vector2(0, 1), 12.0, 3.2, Color(0.0, 0.0, 0.0, 0.42))

    var walk := sin(anim_t * 11.0) if moving else 0.0
    var bob := (absf(walk) * 1.4) if moving else (0.6 + 0.6 * sin(anim_t * 1.9))
    var y0 := -bob
    var stride := walk * 2.4
    var leg_dark := body.darkened(0.42)

    # 腿（走路时前后错开）
    draw_rect(Rect2(-6.0 + stride, -13.0 + y0, 5.0, 13.0), leg_dark)
    draw_rect(Rect2(1.0 - stride, -13.0 + y0, 5.0, 13.0), leg_dark)
    draw_rect(Rect2(-7.0 + stride, -2.0 + y0, 6.0, 2.0), leg_dark.darkened(0.3))
    draw_rect(Rect2(1.0 - stride, -2.0 + y0, 6.0, 2.0), leg_dark.darkened(0.3))

    # 躯干与头
    draw_rect(Rect2(-7.0, -29.0 + y0, 14.0, 16.0), body)
    draw_rect(Rect2(-7.0, -29.0 + y0, 14.0, 2.0), body.lightened(0.18))
    draw_rect(Rect2(-7.0, -15.0 + y0, 14.0, 2.0), body.darkened(0.25))
    draw_circle(Vector2(0.0, -36.0 + y0), 7.0, body.lightened(0.15))
    # 眼睛随朝向
    draw_rect(Rect2(float(facing) * 3.0 - 1.0, -38.0 + y0, 2.0, 2.0), Color(0.1, 0.08, 0.06))

    if face == Player.Face.DEVOUT:
        # 光环
        draw_arc(Vector2(0.0, -45.0 + y0), 8.5, 0.0, TAU, 16, Color(0.95, 0.82, 0.40, 0.78), 1.5)
        _draw_staff(y0)
    else:
        # 残环
        draw_arc(Vector2(0.0, -45.0 + y0), 8.5, PI + 0.35, TAU - 0.35, 12, Color(0.85, 0.30, 0.22, 0.88), 1.5)
        _draw_blades(y0)

    # 翻面时一圈短促的波纹（纯外观）
    if switch_t > 0.0:
        var t := 1.0 - switch_t / 0.26
        var ring_col := Color(0.95, 0.80, 0.40, (1.0 - t) * 0.75) if face == Player.Face.DEVOUT else Color(0.95, 0.45, 0.30, (1.0 - t) * 0.75)
        draw_arc(Vector2(0.0, -26.0 + y0), 14.0 + t * 12.0, 0.0, TAU, 22, ring_col, 1.6)


func _draw_staff(y0: float) -> void:
    var sx := float(facing) * 13.0
    draw_line(Vector2(sx, -50.0 + y0), Vector2(sx, 1.0 + y0), Color(0.85, 0.68, 0.34), 2.0)
    var tip := Vector2(sx, -48.0 + y0)
    # 斧形杖头（与战斗中的力法杖同款）
    draw_colored_polygon(PackedVector2Array([
        tip + Vector2(-float(facing) * 1.0, -3.0),
        tip + Vector2(float(facing) * 10.0, -4.0),
        tip + Vector2(float(facing) * 14.0, 3.0),
        tip + Vector2(float(facing) * 8.0, 8.0),
        tip + Vector2(-float(facing) * 1.0, 5.0),
    ]), Color(0.92, 0.92, 0.88))
    draw_line(tip + Vector2(float(facing) * 10.0, -4.0), tip + Vector2(float(facing) * 14.0, 3.0), Color(1.0, 1.0, 1.0, 0.9), 1.0)
    draw_rect(Rect2(sx - 2.0, -49.5 + y0, 4.0, 4.0), Color(0.78, 0.58, 0.25))
    draw_circle(tip + Vector2(0.0, -3.0), 2.8, Color(1.0, 0.88, 0.48, 0.30))
    draw_circle(tip + Vector2(0.0, -3.0), 1.4, Color(1.0, 0.96, 0.78))


func _draw_blades(y0: float) -> void:
    var steel := Color(0.93, 0.90, 0.84)
    var edge := Color(1.0, 0.55, 0.30)
    var h1 := Vector2(float(facing) * 8.0, -19.0 + y0)
    var t1 := Vector2(float(facing) * 21.0, -28.0 + y0)
    var h2 := Vector2(-float(facing) * 6.0, -16.0 + y0)
    var t2 := Vector2(float(facing) * 5.0, -5.0 + y0)
    _draw_blade(h1, t1, steel, edge)
    _draw_blade(h2, t2, steel, edge)
    draw_circle(h1, 1.8, Color(0.78, 0.58, 0.25))
    draw_circle(h2, 1.8, Color(0.78, 0.58, 0.25))


func _draw_blade(hand: Vector2, tip: Vector2, steel: Color, edge: Color) -> void:
    var dir := tip - hand
    var n := Vector2(-dir.y, dir.x).normalized()
    var mid := hand + dir * 0.45
    draw_colored_polygon(PackedVector2Array([
        hand + dir * 0.22 + n * 2.0,
        tip,
        mid - n * 2.0,
    ]), steel)
    draw_line(hand, tip, steel, 2.0)
    draw_line(hand + dir.normalized() * dir.length() * 0.35, tip, edge, 1.0)
    draw_circle(tip, 1.2, edge)


func _ellipse(center: Vector2, rx: float, ry: float, color: Color, points: int = 20) -> void:
    var pts := PackedVector2Array()
    for i in points:
        var a := TAU * float(i) / float(points)
        pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
    draw_colored_polygon(pts, color)
