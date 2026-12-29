extends Node2D
class_name HubOverlay
## 大厅叠加层：站点字幕 / 交互提示气泡 / 顶栏与底栏 / 面板 / 回大厅提示 / 吐司 / 侧门黑屏 / 淡入淡出。
## 只读 hub 的状态；点击与按键由 hub.gd 的 _unhandled_input 处理。

var hub: Hub
var _font: SystemFont
var _font_bold: SystemFont


func _ready() -> void:
    _font = _make_font(false)
    _font_bold = _make_font(true)


func _make_font(bold: bool) -> SystemFont:
    var f := SystemFont.new()
    f.font_names = PackedStringArray([
        "Microsoft YaHei", "SimHei", "Noto Sans SC", "Noto Sans CJK SC", "PingFang SC", "sans-serif",
    ])
    f.font_weight = 700 if bold else 400
    return f


func _process(_delta: float) -> void:
    queue_redraw()


func _draw() -> void:
    if hub == null:
        return
    if hub.mode == Hub.Mode.DOOR_TEXT:
        _draw_door_text()
        return
    _draw_captions()
    if hub.mode == Hub.Mode.WALK:
        _draw_prompt()
    _draw_top_bar()
    _draw_bottom_bar()
    if hub.mode == Hub.Mode.PANEL:
        _draw_panel()
    if hub._notice_timer > 0.0 and hub._notice_text != "":
        _draw_notice()
    if hub._toast_timer > 0.0 and hub._toast_text != "":
        _draw_toast()
    var dark := 0.0
    if hub.is_fading():
        dark = hub._fade_t
    dark = maxf(dark, hub._appear)
    if dark > 0.001:
        draw_rect(Rect2(0.0, 0.0, 480.0, 270.0), Color(0.02, 0.018, 0.015, clampf(dark, 0.0, 1.0)))


# ---------------------------------------------------------------- 字幕与交互提示

func _draw_captions() -> void:
    var labels := {
        "priest": "焊坛老僧", "altar": "祭坛", "shadow": "废片", "vendor": "灰市执事", "gate": "朝圣之门",
    }
    for st in Hub.STATIONS:
        if bool(st.get("hidden", false)):
            continue
        var id := str(st["id"])
        if not labels.has(id):
            continue
        var near := hub.near_id == id and hub.mode == Hub.Mode.WALK
        var label: String = labels[id]
        var col := Color(1.0, 0.90, 0.70, 0.96) if near else Color(0.70, 0.64, 0.55, 0.80)
        _text(label, float(st["x"]), 246.5, 8, col, 1, Color(0.03, 0.025, 0.02, 0.85))
        if near:
            var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
            draw_rect(Rect2(roundf(float(st["x"]) - w * 0.5), 249.5, roundf(w), 1.0), Color(0.91, 0.71, 0.29, 0.85))


func _draw_prompt() -> void:
    var st := hub.near_station()
    if st.is_empty() or bool(st.get("hidden", false)):
        return
    var prompt := str(st.get("prompt", ""))
    if prompt == "":
        return
    var text := "F · " + prompt
    var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
    var box_w := roundf(w + 16.0)
    var cx := clampf(float(st["x"]), box_w * 0.5 + 4.0, 480.0 - box_w * 0.5 - 4.0)
    var cy := float(st["bubble_y"]) + sin(hub._time * 4.0) * 1.2
    var rect := Rect2(roundf(cx - box_w * 0.5), roundf(cy - 9.0), box_w, 18.0)
    draw_rect(Rect2(rect.position + Vector2(1.0, 2.0), rect.size), Color(0.0, 0.0, 0.0, 0.35))
    draw_rect(rect, Color(0.075, 0.062, 0.052, 0.95))
    draw_rect(rect, Color(0.91, 0.71, 0.29, 0.85), false, 1.0)
    var tip_x := clampf(float(st["x"]), rect.position.x + 8.0, rect.end.x - 8.0)
    draw_colored_polygon(PackedVector2Array([
        Vector2(tip_x - 4.0, rect.end.y), Vector2(tip_x + 4.0, rect.end.y), Vector2(tip_x, rect.end.y + 4.0),
    ]), Color(0.91, 0.71, 0.29, 0.85))
    _text(text, cx, rect.position.y + 12.5, 9, Color(0.98, 0.93, 0.82))


# ---------------------------------------------------------------- 顶栏与底栏

func _draw_top_bar() -> void:
    draw_rect(Rect2(0.0, 0.0, 480.0, 21.0), Color(0.035, 0.028, 0.024, 0.86))
    draw_rect(Rect2(0.0, 21.0, 480.0, 1.0), Color(0.48, 0.38, 0.26, 0.45))
    var ix := 10.0
    var iy := 15.0
    draw_rect(Rect2(ix + 1.0, iy - 8.0, 1.5, 7.0), Color("c9a24a"))
    draw_rect(Rect2(ix + 5.0, iy - 9.0, 1.5, 8.0), Color("e8b44a"))
    draw_rect(Rect2(ix, iy - 1.0, 8.0, 2.0), Color("8a6a34"))
    draw_rect(Rect2(ix + 2.0, iy + 1.0, 4.0, 3.0), Color("6b5a3c"))
    var meta := "焚值 × %d" % GameState.meta_offering
    draw_string(_font, Vector2(24.0, 15.0), meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.96, 0.88, 0.68))
    var mw := _font.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
    draw_string(_font, Vector2(24.0 + mw + 9.0, 15.0), "坛位 %d" % GameState.altar_level, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.80, 0.73, 0.60))
    _text("祭坛大厅", 240.0, 15.0, 9, Color(0.80, 0.74, 0.62, 0.92), 1, Color(0.03, 0.025, 0.02, 0.8))
    var bl := "恩典：未领"
    var bcol := Color(0.68, 0.63, 0.55, 0.9)
    if GameState.blessing_id != "":
        bl = "恩典：" + GameState.blessing_name()
        bcol = Color(0.96, 0.84, 0.56)
    draw_string(_font, Vector2(0.0, 15.0), bl, HORIZONTAL_ALIGNMENT_RIGHT, 470.0, 9, bcol)


func _draw_bottom_bar() -> void:
    draw_rect(Rect2(0.0, 252.0, 480.0, 18.0), Color(0.02, 0.016, 0.014, 0.62))
    draw_rect(Rect2(0.0, 252.0, 480.0, 1.0), Color(0.42, 0.34, 0.24, 0.30))
    var hint := "A/D 走动 · F 交互 · Q 翻面 · Esc 回主页"
    if hub.mode == Hub.Mode.PANEL:
        hint = "↑↓ / W S 选择 · Enter 或点击确认 · Esc 关闭"
    _text(hint, 240.0, 264.5, 8, Color(0.78, 0.72, 0.63, 0.9))


# ---------------------------------------------------------------- 面板

func _draw_panel() -> void:
    draw_rect(Rect2(0.0, 0.0, 480.0, 270.0), Color(0.0, 0.0, 0.0, 0.52))
    var panel := Hub.PANEL_RECT
    draw_rect(Rect2(panel.position + Vector2(2.0, 3.0), panel.size), Color(0.0, 0.0, 0.0, 0.45))
    draw_rect(panel, Color(0.075, 0.062, 0.054, 0.97))
    draw_rect(panel, Color("6b5a3c"), false, 1.0)
    draw_rect(Rect2(panel.position + Vector2(3.0, 3.0), panel.size - Vector2(6.0, 6.0)), Color(0.42, 0.35, 0.25, 0.40), false, 1.0)
    _text(hub.panel_title(), 240.0, 56.0, 14, Color("e8b44a"), 2, Color(0.03, 0.02, 0.02, 0.8))
    var right := hub.panel_header_right()
    if right != "":
        draw_string(_font, Vector2(0.0, 55.0), right, HORIZONTAL_ALIGNMENT_RIGHT, 410.0, 8, Color(0.82, 0.74, 0.60))
    draw_rect(Rect2(82.0, 64.0, 316.0, 1.0), Color(0.45, 0.36, 0.25, 0.55))

    var y := 80.0
    for line in hub.panel_blurb():
        draw_string(_font, Vector2(84.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.84, 0.79, 0.70))
        y += 12.0

    match hub.panel_kind:
        "priest":
            _draw_priest_rows()
        "vendor":
            _draw_vendor_rows()
        "altar":
            _draw_altar_body()
        "shadow":
            _draw_shadow_body()
    _text(hub.panel_hint(), 240.0, Hub.HINT_Y, 8, Color(0.62, 0.58, 0.50, 0.92))


func _draw_row_bg(i: int, selected: bool) -> void:
    var r := hub.panel_row_rect(i)
    if selected:
        draw_rect(r, Color(0.91, 0.71, 0.29, 0.13))
        draw_rect(Rect2(r.position.x, r.position.y, 2.0, r.size.y), Color(0.91, 0.71, 0.29, 0.95))
        draw_rect(r, Color(0.91, 0.71, 0.29, 0.45), false, 1.0)
    else:
        draw_rect(r, Color(1.0, 1.0, 1.0, 0.025))


func _draw_priest_rows() -> void:
    var rows := hub.panel_rows()
    for i in rows.size():
        var row: Dictionary = rows[i]
        var r := hub.panel_row_rect(i)
        var base_y := hub.panel_row_baseline(i)
        var sel := i == hub.panel_index
        _draw_row_bg(i, sel)
        var name_col := Color(1.0, 0.92, 0.72) if sel else Color(0.90, 0.85, 0.74)
        draw_string(_font_bold, Vector2(r.position.x + 10.0, base_y), str(row["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, name_col)
        var id := str(row["id"])
        var chosen := (id == "none" and GameState.blessing_id == "") or (id != "none" and GameState.blessing_id == id)
        if chosen:
            draw_string(_font, Vector2(0.0, base_y), "已选", HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - 10.0, 8, Color(0.91, 0.71, 0.29, 0.95))
        draw_string(_font, Vector2(r.position.x + 10.0, base_y + 11.0), str(row["desc"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.67, 0.59))


func _draw_vendor_rows() -> void:
    var rows := hub.panel_rows()
    for i in rows.size():
        var row: Dictionary = rows[i]
        var r := hub.panel_row_rect(i)
        var base_y := hub.panel_row_baseline(i)
        var sel := i == hub.panel_index
        _draw_row_bg(i, sel)
        var id := str(row["id"])
        var lv := GameState.upgrade_level(id)
        var max_lv := GameState.upgrade_max_level(id)
        var cost := GameState.upgrade_cost(id)
        var name_col := Color(1.0, 0.92, 0.72) if sel else Color(0.90, 0.85, 0.74)
        var title := "%s  Lv %d/%d" % [str(row["name"]), lv, max_lv]
        draw_string(_font_bold, Vector2(r.position.x + 10.0, base_y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, name_col)
        if cost < 0:
            draw_string(_font, Vector2(0.0, base_y), "已到顶", HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - 10.0, 8, Color(0.62, 0.57, 0.50))
        else:
            var afford := GameState.meta_offering >= cost
            var ccol := Color(0.97, 0.80, 0.42) if afford else Color(0.85, 0.42, 0.34)
            draw_string(_font, Vector2(0.0, base_y), "焚值 %d" % cost, HORIZONTAL_ALIGNMENT_RIGHT, r.end.x - 10.0, 9, ccol)
        draw_string(_font, Vector2(r.position.x + 10.0, base_y + 11.0), str(row["desc"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.67, 0.59))


func _draw_altar_body() -> void:
    var y := 86.0
    for pair in hub.altar_lines():
        draw_string(_font, Vector2(84.0, y), str(pair[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.62, 0.57, 0.50))
        draw_string(_font, Vector2(150.0, y), str(pair[1]), HORIZONTAL_ALIGNMENT_LEFT, 250.0, 9, Color(0.90, 0.84, 0.72))
        y += 17.0
    draw_rect(Rect2(84.0, 178.0, 312.0, 1.0), Color(0.45, 0.36, 0.25, 0.35))
    _text("“顺面逆面，都记在同一本账上。”", 240.0, 196.0, 9, Color(0.72, 0.65, 0.55, 0.92))


func _draw_shadow_body() -> void:
    var y := 84.0
    for line in hub.shadow_lines():
        if line == "":
            y += 7.0
            continue
        draw_string(_font, Vector2(84.0, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.84, 0.79, 0.70, 0.96))
        y += 14.0


# ---------------------------------------------------------------- 侧门黑屏、提示、吐司

func _draw_door_text() -> void:
    draw_rect(Rect2(0.0, 0.0, 480.0, 270.0), Color(0.02, 0.018, 0.015))
    var t := hub._door_text_t
    var a := clampf(t / 0.6, 0.0, 1.0)
    _text("你离开了。祭坛还在那里。", 240.0, 136.0, 14, Color(0.91, 0.86, 0.76, a), 2, Color(0.0, 0.0, 0.0, 0.6))
    if t >= Hub.DOOR_TEXT_MIN_TIME:
        var hint_a := clampf((t - Hub.DOOR_TEXT_MIN_TIME) / 0.5, 0.0, 1.0) * (0.6 + 0.3 * sin(hub._time * 3.0))
        _text("按任意键 / 点击，回到标题", 240.0, 160.0, 8, Color(0.62, 0.58, 0.50, hint_a))


func _draw_notice() -> void:
    var a := 1.0
    if hub._notice_timer > Hub.NOTICE_TIME - 0.35:
        a = clampf((Hub.NOTICE_TIME - hub._notice_timer) / 0.35, 0.0, 1.0)
    elif hub._notice_timer < 0.6:
        a = clampf(hub._notice_timer / 0.6, 0.0, 1.0)
    var text := hub._notice_text
    var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 28.0
    var rect := Rect2(roundf(240.0 - w * 0.5), 28.0, roundf(w), 21.0)
    draw_rect(rect, Color(0.04, 0.032, 0.026, 0.86 * a))
    draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 1.0), Color(0.91, 0.71, 0.29, 0.7 * a))
    _text(text, 240.0, 42.5, 9, Color(0.98, 0.92, 0.80, a))


func _draw_toast() -> void:
    var a := clampf(hub._toast_timer / 0.35, 0.0, 1.0)
    var text := hub._toast_text
    var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 24.0
    var top := 30.0
    if hub._notice_timer > 0.0 and hub._notice_text != "":
        top = 54.0
    var rect := Rect2(roundf(240.0 - w * 0.5), top, roundf(w), 20.0)
    draw_rect(rect, Color(0.05, 0.042, 0.034, 0.92 * a))
    draw_rect(rect, Color(0.91, 0.71, 0.29, 0.55 * a), false, 1.0)
    _text(text, 240.0, top + 13.5, 9, Color(0.98, 0.92, 0.80, a))


# ---------------------------------------------------------------- 文字工具

func _text(text: String, cx: float, baseline: float, size: int, color: Color, outline_size: int = 0, outline_color: Color = Color.BLACK) -> void:
    var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
    var pos := Vector2(roundf(cx - w * 0.5), baseline)
    if outline_size > 0:
        draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_size, outline_color)
    draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
