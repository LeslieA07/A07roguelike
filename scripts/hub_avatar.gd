extends Node2D
class_name HubAvatar
## 大厅里的可走动小人：原点在脚下，面朝左右。
## 身体使用与关卡共用的手绘立绘；大厅里翻面只换外观（顺面原色持杖 / 逆面暗红调双刃），不带任何战斗数值。

var face: int = Player.Face.DEVOUT
var facing: int = 1
var moving := false
var anim_t := 0.0
var switch_t := 0.0
var _hero_anim := HeroAnim.new()


func _process(delta: float) -> void:
    anim_t += delta
    switch_t = maxf(switch_t - delta, 0.0)
    _hero_anim.update(delta, {
        "on_floor": true,
        "moving": moving,
        "vx": 120.0 * float(facing) if moving else 0.0,
        "vy": 0.0,
        "devout": face == Player.Face.DEVOUT,
        "idle_bob": true,
    })
    queue_redraw()


func flip_face() -> void:
    face = Player.Face.DEFIANT if face == Player.Face.DEVOUT else Player.Face.DEVOUT
    switch_t = 0.26


func _draw() -> void:
    # 脚下投影
    _ellipse(Vector2(0, 1), 12.0, 3.2, Color(0.0, 0.0, 0.0, 0.42))

    var tint := HeroArt.tint_for_face(face == Player.Face.DEVOUT)
    HeroArt.draw_body(self, _hero_anim, facing, Vector2.ZERO, tint)
    var drew_weapon_sprite := HeroArt.draw_weapon_layer(self, _hero_anim, facing, Vector2.ZERO, tint)
    var y0 := _hero_anim.body_offset_px().y

    if face == Player.Face.DEVOUT:
        # 光环
        draw_arc(Vector2(0.0, -45.0 + y0), 8.5, 0.0, TAU, 16, Color(0.95, 0.82, 0.40, 0.78), 1.5)
        if not drew_weapon_sprite:
            _draw_staff()
    else:
        # 残环
        draw_arc(Vector2(0.0, -45.0 + y0), 8.5, PI + 0.35, TAU - 0.35, 12, Color(0.85, 0.30, 0.22, 0.88), 1.5)
        if not drew_weapon_sprite:
            _draw_blades()

    # 翻面时一圈短促的波纹（纯外观）
    if switch_t > 0.0:
        var t := 1.0 - switch_t / 0.26
        var ring_col := Color(0.95, 0.80, 0.40, (1.0 - t) * 0.75) if face == Player.Face.DEVOUT else Color(0.95, 0.45, 0.30, (1.0 - t) * 0.75)
        draw_arc(Vector2(0.0, -26.0 + y0), 14.0 + t * 12.0, 0.0, TAU, 22, ring_col, 1.6)


func _draw_staff() -> void:
    var pose := _hero_anim.weapon_pose()
    var off: Vector2 = pose.get("offset", Vector2.ZERO)
    var angle: float = float(pose.get("angle", 0.0)) * float(facing)
    var dir_x := float(facing)
    var pivot := Vector2(dir_x * 11.0, -21.0) + Vector2(off.x * dir_x, off.y)

    draw_line(
        pivot + Vector2(dir_x * 2.0, -29.0).rotated(angle),
        pivot + Vector2(dir_x * 2.0, 22.0).rotated(angle),
        Color(0.85, 0.68, 0.34),
        2.0
    )
    var tip_local := Vector2(dir_x * 2.0, -27.0)
    # 斧形杖头（与战斗中的力法杖同款）
    draw_colored_polygon(PackedVector2Array([
        pivot + (tip_local + Vector2(-dir_x * 1.0, -3.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 10.0, -4.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 14.0, 3.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 8.0, 8.0)).rotated(angle),
        pivot + (tip_local + Vector2(-dir_x * 1.0, 5.0)).rotated(angle),
    ]), Color(0.92, 0.92, 0.88))
    draw_line(
        pivot + (tip_local + Vector2(dir_x * 10.0, -4.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 14.0, 3.0)).rotated(angle),
        Color(1.0, 1.0, 1.0, 0.9),
        1.0
    )
    var collar: Vector2 = pivot + (tip_local + Vector2(0.0, 0.5)).rotated(angle)
    draw_rect(Rect2(collar.x - 2.0, collar.y - 2.0, 4.0, 4.0), Color(0.78, 0.58, 0.25))
    var gem: Vector2 = pivot + (tip_local + Vector2(0.0, -3.0)).rotated(angle)
    draw_circle(gem, 2.8, Color(1.0, 0.88, 0.48, 0.30))
    draw_circle(gem, 1.4, Color(1.0, 0.96, 0.78))


func _draw_blades() -> void:
    var pose := _hero_anim.weapon_pose()
    var main_off: Vector2 = pose.get("main_offset", Vector2.ZERO)
    var off_off: Vector2 = pose.get("off_offset", Vector2.ZERO)
    var main_ang: float = float(pose.get("main_angle", 0.0)) * float(facing)
    var off_ang: float = float(pose.get("off_angle", 0.0)) * float(facing)

    var steel := Color(0.93, 0.90, 0.84)
    var edge := Color(1.0, 0.55, 0.30)
    var h1 := Vector2(float(facing) * 8.0, -19.0) + Vector2(main_off.x * float(facing), main_off.y)
    var t1 := h1 + Vector2(float(facing) * 13.0, -9.0).rotated(main_ang)
    var h2 := Vector2(-float(facing) * 6.0, -16.0) + Vector2(off_off.x * float(facing), off_off.y)
    var t2 := h2 + Vector2(float(facing) * 11.0, 11.0).rotated(off_ang)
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
