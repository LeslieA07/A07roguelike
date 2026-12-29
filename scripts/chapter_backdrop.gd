extends Node2D
class_name ChapterBackdrop
## 第一章的程序化背景：整间房一次性画在世界坐标里，靠 GameCamera 横向滚动展示。
## 只画不碰：不建碰撞、不读玩家；地形实体由 Chapter 生成 StaticBody。所有装饰都用整数矩形，保持像素感。

const VIEW_H := 270.0

var _room: Dictionary = {}
var _exit_open := false
var _time := 0.0


func _ready() -> void:
    z_index = -10


func setup(room: Dictionary) -> void:
    _room = room
    _exit_open = false
    _time = 0.0
    queue_redraw()


func set_exit_open(open: bool) -> void:
    if _exit_open == open:
        return
    _exit_open = open
    queue_redraw()


func exit_open() -> bool:
    return _exit_open


func _process(delta: float) -> void:
    if _room.is_empty():
        return
    _time += delta
    queue_redraw()


func _draw() -> void:
    if _room.is_empty():
        return
    var w: float = float(_room.get("width", 480.0))
    var pal := _palette(str(_room.get("palette", "hall")))
    _draw_wall(w, pal)
    _draw_shafts_and_windows(w, pal)
    _draw_pillars(w, pal)
    _draw_lanterns(w, pal)
    if bool(_room.get("altar", false)):
        _draw_altar(w, pal)
    _draw_solids(pal)
    _draw_ladders(pal)
    _draw_platforms(pal)
    if bool(_room.get("exit", true)):
        _draw_door(w, pal)
    _draw_motes(w, pal)


func _hash(a: int, b: int, c: int) -> float:
    return fposmod(sin(float(a) * 12.9898 + float(b) * 78.233 + float(c) * 37.719) * 43758.5453, 1.0)


func _draw_wall(w: float, pal: Dictionary) -> void:
    draw_rect(Rect2(0, 0, w, VIEW_H), pal["bg"])
    for i in 7:
        var t := float(i) / 7.0
        var strip := (pal["bg"] as Color).lerp(pal["wall_near"] as Color, t * 0.9)
        draw_rect(Rect2(0, i * 38.0, w, 39.0), strip)
    # 大块远处的石砖纹理：只是若隐若现的线，不能抢角色与敌人的可读性。
    var rows := 7
    for row in rows:
        var y := 14.0 + row * 32.0
        var offset := 22.0 if row % 2 == 1 else 0.0
        var col := -1
        while true:
            var x := offset + col * 44.0
            if x > w:
                break
            var shade := 0.020 + 0.022 * _hash(col, row, 11)
            draw_rect(Rect2(x + 1.0, y + 1.0, 42.0, 30.0), Color(1.0, 0.92, 0.82, shade))
            draw_rect(Rect2(x + 1.0, y + 1.0, 42.0, 30.0), Color(0.0, 0.0, 0.0, 0.16), false, 1.0)
            col += 1
    # 靠近地板处压暗，形成纵向纵深。
    for i in 4:
        draw_rect(Rect2(0, 196.0 + i * 12.0, w, 12.0), Color(0.0, 0.0, 0.0, 0.05 + i * 0.035))


func _window_xs(w: float) -> Array[float]:
    var xs: Array[float] = []
    var px := 58.0
    while px + 50.0 < w - 30.0:
        xs.append(px)
        px += 192.0
    return xs


func _draw_shafts_and_windows(w: float, pal: Dictionary) -> void:
    var xs := _window_xs(w)
    var glow := 0.5 + 0.5 * sin(_time * 1.3)
    for wx in xs:
        var wy := 62.0
        # 斜照进房间的光柱（半透明，会在人物/地形后面）。
        var shaft_a := 0.040 + 0.018 * glow
        draw_colored_polygon(PackedVector2Array([
            Vector2(wx + 6.0, wy + 14.0), Vector2(wx + 42.0, wy + 14.0),
            Vector2(wx + 94.0, 250.0), Vector2(wx + 8.0, 250.0),
        ]), Color((pal["accent"] as Color).r, (pal["accent"] as Color).g, (pal["accent"] as Color).b, shaft_a))
        draw_colored_polygon(PackedVector2Array([
            Vector2(wx + 16.0, wy + 14.0), Vector2(wx + 32.0, wy + 14.0),
            Vector2(wx + 58.0, 250.0), Vector2(wx + 34.0, 250.0),
        ]), Color((pal["accent"] as Color).r, (pal["accent"] as Color).g, (pal["accent"] as Color).b, 0.030))
        # 窗框与拱顶
        var frame: Color = pal["pillar_dark"]
        draw_rect(Rect2(wx - 5.0, wy - 3.0, 58.0, 94.0), (frame as Color).lightened(0.05))
        draw_rect(Rect2(wx - 2.0, wy - 9.0, 52.0, 6.0), pal["pillar_top"])
        draw_rect(Rect2(wx + 6.0, wy - 15.0, 36.0, 6.0), pal["pillar_top"])
        draw_rect(Rect2(wx + 14.0, wy - 19.0, 20.0, 4.0), pal["pillar_top"])
        draw_rect(Rect2(wx, wy, 48.0, 86.0), pal["glass_a"])
        # 彩色玻璃：上拱、中段、下段的色块拼花
        draw_rect(Rect2(wx + 6.0, wy, 36.0, 10.0), pal["glass_b"])
        draw_rect(Rect2(wx + 14.0, wy - 9.0, 20.0, 9.0), pal["glass_b"])
        draw_rect(Rect2(wx + 4.0, wy + 14.0, 17.0, 30.0), pal["glass_c"])
        draw_rect(Rect2(wx + 27.0, wy + 14.0, 17.0, 30.0), pal["glass_a"])
        draw_rect(Rect2(wx + 4.0, wy + 48.0, 17.0, 32.0), pal["glass_b"])
        draw_rect(Rect2(wx + 27.0, wy + 48.0, 17.0, 32.0), pal["glass_c"])
        draw_rect(Rect2(wx + 21.0, wy + 12.0, 2.0, 68.0), frame)
        draw_rect(Rect2(wx, wy + 44.0, 48.0, 2.0), frame)
        draw_rect(Rect2(wx + 4.0, wy + 16.0, 2.0, 26.0), Color(1.0, 1.0, 0.94, 0.10 + 0.08 * glow))
        # 窗台
        draw_rect(Rect2(wx - 8.0, wy + 86.0, 64.0, 4.0), pal["pillar"])
        draw_rect(Rect2(wx - 8.0, wy + 86.0, 64.0, 1.0), pal["pillar_top"])
        # 窗玻璃整体的微弱辉光
        draw_rect(Rect2(wx - 2.0, wy - 2.0, 52.0, 90.0), Color((pal["accent"] as Color).r, (pal["accent"] as Color).g, (pal["accent"] as Color).b, 0.045 + 0.03 * glow), false, 1.0)


func _draw_pillars(w: float, pal: Dictionary) -> void:
    var px := 30.0
    while px + 24.0 < w - 8.0:
        # 柱身
        draw_rect(Rect2(px, 50.0, 24.0, 192.0), pal["pillar"])
        draw_rect(Rect2(px, 50.0, 3.0, 192.0), (pal["pillar"] as Color).lightened(0.10))
        draw_rect(Rect2(px + 21.0, 50.0, 3.0, 192.0), (pal["pillar"] as Color).darkened(0.22))
        draw_rect(Rect2(px + 8.0, 58.0, 1.0, 178.0), Color(0.0, 0.0, 0.0, 0.18))
        draw_rect(Rect2(px + 15.0, 58.0, 1.0, 178.0), Color(0.0, 0.0, 0.0, 0.18))
        # 柱头与柱础
        draw_rect(Rect2(px - 5.0, 42.0, 34.0, 9.0), pal["pillar_top"])
        draw_rect(Rect2(px - 5.0, 42.0, 34.0, 2.0), (pal["pillar_top"] as Color).lightened(0.16))
        draw_rect(Rect2(px - 2.0, 51.0, 28.0, 3.0), (pal["pillar"] as Color).darkened(0.10))
        draw_rect(Rect2(px - 4.0, 228.0, 32.0, 10.0), pal["pillar_top"])
        draw_rect(Rect2(px - 2.0, 224.0, 28.0, 4.0), (pal["pillar"] as Color).lightened(0.06))
        # 柱身刻痕：用坐标做种子，刷新不会变
        for k in 3:
            var cy := 84.0 + k * 46.0 + _hash(int(px), k, 5) * 12.0
            draw_rect(Rect2(px + 4.0, cy, 16.0, 1.0), Color(0.0, 0.0, 0.0, 0.20))
            draw_rect(Rect2(px + 6.0 + k * 2.0, cy + 1.0, 1.0, 5.0), Color(0.0, 0.0, 0.0, 0.16))
        px += 192.0


func _draw_lanterns(w: float, pal: Dictionary) -> void:
    var px := 30.0
    var idx := 0
    while px + 24.0 < w - 8.0:
        var cx := px + 12.0
        var sway := roundf(sin(_time * 1.1 + float(idx) * 0.9) * 1.0)
        draw_rect(Rect2(cx - 1.0, 0.0, 2.0, 52.0), pal["pillar_dark"])
        var lx := cx - 6.0 + sway
        var pulse := 0.5 + 0.5 * sin(_time * 3.2 + float(idx) * 1.7)
        var lantern: Color = pal["lantern"]
        draw_circle(Vector2(lx + 6.0, 61.0), 15.0 + 3.0 * pulse, Color(lantern.r, lantern.g, lantern.b, 0.055 + 0.04 * pulse))
        draw_circle(Vector2(lx + 6.0, 61.0), 8.0 + 1.5 * pulse, Color(lantern.r, lantern.g, lantern.b, 0.075 + 0.05 * pulse))
        draw_rect(Rect2(lx + 1.0, 50.0, 10.0, 2.0), pal["pillar_dark"])
        draw_rect(Rect2(lx + 2.0, 52.0, 8.0, 16.0), (lantern as Color).darkened(0.35))
        draw_rect(Rect2(lx + 3.0, 54.0, 6.0, 12.0), lantern)
        draw_rect(Rect2(lx + 4.0, 56.0, 4.0, 8.0), (lantern as Color).lerp(Color(1.0, 1.0, 0.92), 0.45 + 0.25 * pulse))
        draw_rect(Rect2(lx + 2.0, 68.0, 8.0, 2.0), pal["pillar_dark"])
        draw_rect(Rect2(lx + 5.0, 70.0, 2.0, 3.0), pal["pillar_dark"])
        px += 192.0
        idx += 1


func _draw_altar(w: float, pal: Dictionary) -> void:
    # 事件房的供台剪影：在画面正中央，被弹窗遮住大半，只露出一圈烛光。
    var cx := roundf(w * 0.5)
    var pulse := 0.5 + 0.5 * sin(_time * 4.2)
    draw_circle(Vector2(cx, 198.0), 46.0 + 4.0 * pulse, Color(0.86, 0.74, 1.0, 0.035))
    draw_circle(Vector2(cx, 198.0), 24.0 + 3.0 * pulse, Color(0.98, 0.86, 1.0, 0.06))
    draw_rect(Rect2(cx - 34.0, 212.0, 68.0, 26.0), (pal["pillar"] as Color).darkened(0.25))
    draw_rect(Rect2(cx - 40.0, 206.0, 80.0, 6.0), pal["pillar_top"])
    draw_rect(Rect2(cx - 40.0, 206.0, 80.0, 1.0), (pal["pillar_top"] as Color).lightened(0.22))
    draw_rect(Rect2(cx - 12.0, 196.0, 24.0, 10.0), pal["pillar"])
    draw_rect(Rect2(cx - 16.0, 193.0, 32.0, 4.0), pal["pillar_top"])
    # 中央大烛 + 两侧小烛
    for k in 3:
        var ox := -26.0 if k == 0 else (26.0 if k == 1 else 0.0)
        var hor := 12.0 if k == 2 else 8.0
        var base_y := 190.0 if k == 2 else 200.0
        var f := 0.5 + 0.5 * sin(_time * 5.0 + float(k) * 2.1)
        draw_rect(Rect2(cx + ox - 2.0, base_y, 4.0, 16.0), Color(0.86, 0.82, 0.74))
        draw_circle(Vector2(cx + ox, base_y - 4.0), hor, Color(1.0, 0.78, 0.52, 0.07 + 0.05 * f))
        draw_rect(Rect2(cx + ox - 1.0, base_y - 5.0 - f * 2.0, 2.0, 5.0 + f * 2.0), Color(1.0, 0.86, 0.56, 0.95))
        draw_rect(Rect2(cx + ox - 1.0, base_y - 2.0, 1.0, 2.0), Color(1.0, 0.98, 0.86, 0.9))


func _draw_solids(pal: Dictionary) -> void:
    var solids: Array = _room.get("solids", [])
    for r_v in solids:
        var r: Rect2 = r_v
        var x := r.position.x
        var top := r.position.y
        var w := r.size.x
        var h_to_bottom := maxf(VIEW_H - top, 0.0)
        # 主体
        draw_rect(Rect2(x, top, w, h_to_bottom), pal["stone_dark"])
        draw_rect(Rect2(x, top + 3.0, w, maxf(h_to_bottom - 3.0, 0.0)), pal["stone"])
        # 顶面：一条亮边 + 2px 顶盖，让可站立的表面一眼可读
        draw_rect(Rect2(x, top, w, 3.0), pal["stone_light"])
        draw_rect(Rect2(x, top, w, 1.0), (pal["stone_light"] as Color).lerp(pal["accent"], 0.28))
        # 侧立面明暗
        draw_rect(Rect2(x, top + 3.0, 1.0, maxf(h_to_bottom - 3.0, 0.0)), Color(1.0, 0.95, 0.86, 0.16))
        draw_rect(Rect2(x + w - 2.0, top + 3.0, 2.0, maxf(h_to_bottom - 3.0, 0.0)), Color(0.0, 0.0, 0.0, 0.22))
        # 石砖缝
        var row := 0
        var y := top + 15.0
        while y < VIEW_H:
            draw_rect(Rect2(x + 1.0, y, w - 3.0, 1.0), Color(0.0, 0.0, 0.0, 0.19))
            draw_rect(Rect2(x + 1.0, y + 1.0, w - 3.0, 1.0), Color(1.0, 0.95, 0.86, 0.025))
            var bx := x + (13.0 if row % 2 == 1 else 0.0)
            while bx < x + w - 2.0:
                if bx > x + 2.0:
                    draw_rect(Rect2(bx, y - 11.0, 1.0, 11.0), Color(0.0, 0.0, 0.0, 0.16))
                bx += 26.0
            row += 1
            y += 12.0
        # 顶盖下方的阴刻回纹
        var mx := x + 10.0
        var marks := 0
        while mx + 8.0 < x + w - 4.0 and marks < 14:
            draw_rect(Rect2(mx, top + 6.0, 6.0, 1.0), Color((pal["accent"] as Color).r, (pal["accent"] as Color).g, (pal["accent"] as Color).b, 0.32))
            draw_rect(Rect2(mx + 6.0, top + 7.0, 1.0, 3.0), Color((pal["accent"] as Color).r, (pal["accent"] as Color).g, (pal["accent"] as Color).b, 0.22))
            mx += 24.0
            marks += 1
        # 平台正面的小壁灯：只在高台/独立方柱上出现，帮助玩家读出高低
        if top < 237.0 and w >= 60.0:
            var lx := x + roundf(w * 0.5) - 1.0
            var pulse := 0.5 + 0.5 * sin(_time * 2.8 + x * 0.03)
            var light: Color = pal["lantern"]
            draw_circle(Vector2(lx + 1.0, top + 28.0), 10.0 + 1.5 * pulse, Color(light.r, light.g, light.b, 0.06 + 0.035 * pulse))
            draw_rect(Rect2(lx, top + 23.0, 3.0, 7.0), (light as Color).darkened(0.2))
            draw_rect(Rect2(lx + 1.0, top + 24.0, 1.0, 4.0), (light as Color).lerp(Color.WHITE, 0.25 + 0.2 * pulse))
            draw_rect(Rect2(lx - 2.0, top + 21.0, 7.0, 1.0), pal["stone_dark"])
            draw_rect(Rect2(lx - 1.0, top + 30.0, 5.0, 1.0), pal["stone_dark"])


func _draw_ladders(pal: Dictionary) -> void:
    ## 可攀爬梯子：双侧熟铁竖轨 + 等距亮铜横档 + 顶端挂钩，视觉清晰区别于背景柱体。
    var ladders: Array = _room.get("ladders", [])
    var accent: Color = pal["accent"]
    var rail_dark: Color = Color(0.10, 0.08, 0.07)
    var rail_main: Color = (pal["pillar_top"] as Color).lerp(Color(0.56, 0.44, 0.30), 0.45)
    var rail_hi: Color = rail_main.lerp(accent, 0.42)
    var rung_col: Color = Color(0.84, 0.72, 0.48).lerp(accent, 0.30)
    for l_v in ladders:
        var l: Dictionary = l_v
        var cx := roundf(float(l.get("x", 0.0)))
        var top_y := roundf(float(l.get("top_y", 174.0)))
        var bottom_y := roundf(float(l.get("bottom_y", 238.0)))
        var half_w := 7.0
        var h := maxf(bottom_y - top_y, 8.0)
        # 梯背后轻微压暗条，增强在石砖背景前的可读性
        draw_rect(Rect2(cx - half_w + 1.0, top_y, half_w * 2.0 - 2.0, h), Color(0.0, 0.0, 0.0, 0.22))
        # 左右竖轨（2px 宽 + 1px 暗描边）
        for side: float in [-1.0, 1.0]:
            var rx: float = cx + side * half_w - 1.0
            draw_rect(Rect2(rx - 1.0, top_y - 1.0, 4.0, h + 1.0), rail_dark)
            draw_rect(Rect2(rx, top_y, 2.0, h), rail_main)
            draw_rect(Rect2(rx, top_y, 1.0, h), rail_hi)
            # 顶端挂钩（与上方薄平台顶面齐平）
            draw_rect(Rect2(rx - 1.0, top_y - 2.0, 4.0, 2.0), rung_col)
        # 等距横档（每隔 10px 一根，顶端留 3px 起步）
        var ry := top_y + 4.0
        while ry <= bottom_y - 4.0:
            draw_rect(Rect2(cx - half_w + 1.0, ry + 2.0, half_w * 2.0 - 2.0, 1.0), rail_dark)
            draw_rect(Rect2(cx - half_w + 1.0, ry, half_w * 2.0 - 2.0, 2.0), rung_col)
            draw_rect(Rect2(cx - half_w + 1.0, ry, half_w * 2.0 - 2.0, 1.0), Color(1.0, 0.96, 0.84, 0.55))
            ry += 10.0


func _draw_platforms(pal: Dictionary) -> void:
    ## 单向薄平台：镂空铁木栈板（总厚 6px，下方透出背景），与厚重实心石柱一眼区分。
    var platforms: Array = _room.get("platforms", [])
    var accent: Color = pal["accent"]
    var top_edge: Color = Color(0.92, 0.78, 0.52).lerp(accent, 0.35)
    var plank: Color = Color(0.46, 0.33, 0.22).lerp(pal["pillar_top"] as Color, 0.35)
    var iron: Color = Color(0.16, 0.14, 0.15)
    for p_v in platforms:
        var r: Rect2 = p_v
        var x := roundf(r.position.x)
        var y := roundf(r.position.y)
        var w := roundf(r.size.x)
        var h := maxf(roundf(r.size.y), 6.0)
        # 底部细阴影（悬空感）
        draw_rect(Rect2(x + 2.0, y + h, maxf(w - 4.0, 0.0), 2.0), Color(0.0, 0.0, 0.0, 0.32))
        # 主体薄板：1px 亮铜顶沿 + 3px 木铁板身 + 2px 暗铁底托
        draw_rect(Rect2(x, y, w, h), iron)
        draw_rect(Rect2(x + 1.0, y + 1.0, maxf(w - 2.0, 0.0), maxf(h - 3.0, 2.0)), plank)
        draw_rect(Rect2(x, y, w, 2.0), top_edge)
        draw_rect(Rect2(x, y, w, 1.0), Color(1.0, 0.96, 0.86, 0.65))
        # 铆钉与板缝，强化“可穿透薄栈板”的视觉纹理
        var rx := x + 8.0
        while rx < x + w - 6.0:
            draw_rect(Rect2(rx, y + 2.0, 1.0, h - 3.0), Color(0.0, 0.0, 0.0, 0.38))
            draw_rect(Rect2(rx + 4.0, y + 3.0, 2.0, 1.0), top_edge)
            rx += 14.0
        # 两端小铁角撑（不连到底部，明确是悬空薄板）
        draw_rect(Rect2(x + 2.0, y + h, 3.0, 4.0), iron)
        draw_rect(Rect2(x + 5.0, y + h, 2.0, 2.0), iron)
        draw_rect(Rect2(x + w - 5.0, y + h, 3.0, 4.0), iron)
        draw_rect(Rect2(x + w - 7.0, y + h, 2.0, 2.0), iron)


func _draw_door(w: float, pal: Dictionary) -> void:
    var dx := w - 24.0
    var base_top := float(_room.get("exit_y", 238.0))
    var top := base_top - 58.0
    var accent: Color = pal["accent"]
    var pulse := 0.5 + 0.5 * sin(_time * 3.0)
    # 石质门框
    draw_rect(Rect2(dx - 7.0, top - 8.0, 36.0, 66.0), (pal["pillar"] as Color).darkened(0.25))
    draw_rect(Rect2(dx - 5.0, top - 5.0, 32.0, 62.0), pal["pillar_top"])
    draw_rect(Rect2(dx - 8.0, top - 11.0, 38.0, 4.0), (pal["pillar_top"] as Color).lightened(0.14))
    draw_rect(Rect2(dx - 1.0, top - 1.0, 24.0, 59.0), (pal["pillar_dark"] as Color).darkened(0.2))
    if not _exit_open:
        # 未清场：栅栏紧闭
        draw_rect(Rect2(dx, top, 22.0, 58.0), Color(0.075, 0.065, 0.065))
        for i in 5:
            draw_rect(Rect2(dx + 2.0 + i * 4.5, top, 2.0, 58.0), Color(0.24, 0.21, 0.20))
        draw_rect(Rect2(dx, top + 17.0, 22.0, 3.0), Color(0.29, 0.26, 0.24))
        draw_rect(Rect2(dx, top + 39.0, 22.0, 3.0), Color(0.29, 0.26, 0.24))
        draw_rect(Rect2(dx + 8.0, top + 26.0, 6.0, 7.0), Color(0.42, 0.34, 0.24))
        draw_rect(Rect2(dx + 10.0, top + 28.0, 2.0, 3.0), Color(0.68, 0.52, 0.32))
        return
    # 已清场：门内透出暖光与流光
    draw_circle(Vector2(dx + 11.0, top + 29.0), 34.0 + 3.0 * pulse, Color(accent.r, accent.g, accent.b, 0.085 + 0.035 * pulse))
    draw_circle(Vector2(dx + 11.0, top + 29.0), 22.0, Color(1.0, 0.88, 0.64, 0.10))
    draw_colored_polygon(PackedVector2Array([
        Vector2(dx + 1.0, top + 7.0), Vector2(dx + 1.0, top + 51.0),
        Vector2(dx - 42.0, top + 63.0), Vector2(dx - 42.0, top + 15.0),
    ]), Color(accent.r, accent.g, accent.b, 0.07 + 0.03 * pulse))
    draw_rect(Rect2(dx, top, 22.0, 58.0), (pal["door_dark"] as Color).lerp(accent, 0.25 + 0.08 * pulse))
    draw_rect(Rect2(dx + 3.0, top + 3.0, 16.0, 55.0), (accent as Color).lerp(Color(1.0, 0.95, 0.80), 0.25 + 0.12 * pulse))
    draw_rect(Rect2(dx + 7.0, top + 14.0, 8.0, 44.0), Color(1.0, 0.96, 0.82, 0.78 + 0.12 * pulse))
    for k in 4:
        var sy := top + 4.0 + fmod(_time * 26.0 + float(k) * 14.0, 54.0)
        draw_rect(Rect2(dx + 2.0, sy, 18.0, 1.0), Color(1.0, 0.98, 0.86, 0.32))
    # 门口两侧点亮的灯与飘出的光点
    for k in 2:
        var side := -1.0 if k == 0 else 1.0
        var lx := dx + 11.0 + side * 17.0
        draw_rect(Rect2(lx - 2.0, top + 2.0, 4.0, 5.0), Color(1.0, 0.88, 0.62, 0.75 + 0.2 * pulse))
        draw_circle(Vector2(lx, top + 4.0), 6.0, Color(accent.r, accent.g, accent.b, 0.12))
    for k in 3:
        var phase := fposmod(_time * 0.55 + float(k) * 0.37, 1.0)
        var mx := dx - 4.0 - phase * 20.0 - float(k) * 4.0
        var my := top + 22.0 + float(k) * 13.0 - phase * 12.0
        draw_rect(Rect2(roundf(mx), roundf(my), 1.0, 1.0), Color(1.0, 0.92, 0.70, (1.0 - phase) * 0.75))


func _draw_motes(w: float, pal: Dictionary) -> void:
    var mote: Color = pal["mote"]
    for i in 30:
        var speed_x := 3.0 + _hash(i, 9, 2) * 7.0
        var speed_y := 3.0 + _hash(i, 13, 1) * 6.0
        var x := fposmod(_hash(i, 7, 3) * w + _time * speed_x, w)
        var y := 34.0 + fposmod(_hash(i, 11, 5) * 206.0 - _time * speed_y + 412.0, 206.0)
        var a := 0.10 + 0.22 * (0.5 + 0.5 * sin(_time * 1.7 + float(i)))
        var s := 2.0 if i % 7 == 0 else 1.0
        draw_rect(Rect2(roundf(x), roundf(y), s, s), Color(mote.r, mote.g, mote.b, a))


func _palette(name: String) -> Dictionary:
    var pal := {
        "bg": Color(0.060, 0.050, 0.065),
        "wall_near": Color(0.125, 0.098, 0.088),
        "pillar": Color(0.20, 0.16, 0.13),
        "pillar_top": Color(0.30, 0.24, 0.18),
        "pillar_dark": Color(0.085, 0.068, 0.058),
        "accent": Color(0.90, 0.64, 0.34),
        "glass_a": Color(0.34, 0.20, 0.27),
        "glass_b": Color(0.72, 0.56, 0.28),
        "glass_c": Color(0.20, 0.29, 0.34),
        "lantern": Color(1.0, 0.74, 0.40),
        "stone": Color(0.23, 0.19, 0.16),
        "stone_light": Color(0.42, 0.35, 0.27),
        "stone_dark": Color(0.105, 0.09, 0.08),
        "mote": Color(0.96, 0.80, 0.56),
        "door_dark": Color(0.12, 0.09, 0.07),
    }
    if name == "gallery":
        pal["bg"] = Color(0.045, 0.055, 0.075)
        pal["wall_near"] = Color(0.090, 0.115, 0.14)
        pal["pillar"] = Color(0.15, 0.19, 0.22)
        pal["pillar_top"] = Color(0.24, 0.30, 0.33)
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
    elif name == "sanctum":
        pal["bg"] = Color(0.065, 0.045, 0.075)
        pal["wall_near"] = Color(0.13, 0.085, 0.13)
        pal["pillar"] = Color(0.22, 0.15, 0.22)
        pal["pillar_top"] = Color(0.36, 0.25, 0.33)
        pal["pillar_dark"] = Color(0.10, 0.07, 0.10)
        pal["accent"] = Color(0.94, 0.58, 0.38)
        pal["glass_a"] = Color(0.44, 0.22, 0.40)
        pal["glass_b"] = Color(0.78, 0.52, 0.34)
        pal["glass_c"] = Color(0.28, 0.34, 0.50)
        pal["lantern"] = Color(1.0, 0.68, 0.48)
        pal["stone"] = Color(0.23, 0.17, 0.22)
        pal["stone_light"] = Color(0.42, 0.31, 0.37)
        pal["stone_dark"] = Color(0.11, 0.085, 0.11)
        pal["mote"] = Color(0.98, 0.80, 0.72)
        pal["door_dark"] = Color(0.10, 0.07, 0.10)
    elif name == "event":
        pal["bg"] = Color(0.06, 0.055, 0.08)
        pal["wall_near"] = Color(0.12, 0.105, 0.14)
        pal["pillar"] = Color(0.20, 0.18, 0.24)
        pal["pillar_top"] = Color(0.32, 0.29, 0.36)
        pal["pillar_dark"] = Color(0.09, 0.08, 0.11)
        pal["accent"] = Color(0.84, 0.75, 0.62)
        pal["glass_a"] = Color(0.34, 0.26, 0.44)
        pal["glass_b"] = Color(0.62, 0.70, 0.62)
        pal["glass_c"] = Color(0.78, 0.62, 0.46)
        pal["lantern"] = Color(0.88, 0.86, 1.0)
        pal["stone"] = Color(0.20, 0.19, 0.22)
        pal["stone_light"] = Color(0.38, 0.36, 0.40)
        pal["stone_dark"] = Color(0.10, 0.095, 0.115)
        pal["mote"] = Color(0.88, 0.88, 1.0)
        pal["door_dark"] = Color(0.10, 0.09, 0.12)
    return pal
