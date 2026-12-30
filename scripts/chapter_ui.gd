extends CanvasLayer
class_name ChapterUi
## 第一章的局内弹层：道具三选一（含重随/请灵）、事件选择、结算画面、交互提示。
## 不自己改游戏状态：只显示 Chapter 传进来的数据；输入由 Chapter._unhandled_input 路由到 ui_* 方法。

const MODE_NONE := "none"
const MODE_REWARD := "reward"
const MODE_EVENT := "event"
const MODE_CURSE := "curse"
const MODE_RESULT := "result"

var mode := MODE_NONE
var options: Array[Dictionary] = []
var choices: Array[Dictionary] = []
var selected := 0
var extra_remaining := 0
var media := 0
var event_title := ""
var event_subtitle := ""
var event_body := ""
var curse_item: Dictionary = {}
var result_kind := ""
var result_offering := 0
var result_media := 0
var result_items: Array[String] = []

var _prompt := ""
var _toast := ""
var _toast_t := 0.0
var _fade := 0.0
var _time := 0.0
var _board: Board


func _ready() -> void:
    layer = 20
    process_mode = Node.PROCESS_MODE_ALWAYS
    _board = Board.new()
    _board.ui = self
    add_child(_board)


func _process(delta: float) -> void:
    _time += delta
    if _toast_t > 0.0:
        _toast_t = maxf(_toast_t - delta, 0.0)
        if _toast_t <= 0.0:
            _toast = ""
    if _board != null:
        _board.queue_redraw()


func hide_modal() -> void:
    mode = MODE_NONE
    options.clear()
    choices.clear()
    _toast = ""
    _toast_t = 0.0
    _redraw()


func show_reward(opts: Array[Dictionary], selected_index: int, extra_left: int, media_now: int) -> void:
    mode = MODE_REWARD
    options.clear()
    for o in opts:
        options.append(o)
    choices.clear()
    selected = clampi(selected_index, 0, maxi(options.size() - 1, 0))
    extra_remaining = extra_left
    media = media_now
    _toast = ""
    _toast_t = 0.0
    _redraw()


func show_event(data: Dictionary, selected_index: int, media_now: int) -> void:
    mode = MODE_EVENT
    options.clear()
    choices.clear()
    var list: Array = data.get("choices", [])
    for c in list:
        choices.append(c)
    event_title = str(data.get("title", ""))
    event_subtitle = str(data.get("subtitle", ""))
    event_body = str(data.get("body", ""))
    selected = clampi(selected_index, 0, maxi(choices.size() - 1, 0))
    media = media_now
    _toast = ""
    _toast_t = 0.0
    _redraw()


func show_curse(item: Dictionary, selected_index: int) -> void:
    mode = MODE_CURSE
    options.clear()
    choices.clear()
    curse_item = item
    selected = clampi(selected_index, 0, 1)
    _toast = ""
    _toast_t = 0.0
    _redraw()


func show_result(kind: String, offering_now: int, media_now: int, items: Array[String]) -> void:
    mode = MODE_RESULT
    options.clear()
    choices.clear()
    result_kind = kind
    result_offering = offering_now
    result_media = media_now
    result_items = items.duplicate()
    _toast = ""
    _toast_t = 0.0
    _redraw()


func toast(text: String, seconds: float = 1.8) -> void:
    _toast = text
    _toast_t = seconds
    _redraw()


func set_prompt(text: String) -> void:
    if _prompt == text:
        return
    _prompt = text
    _redraw()


func prompt_text() -> String:
    return _prompt


func toast_text() -> String:
    return _toast


func set_fade(alpha: float) -> void:
    _fade = clampf(alpha, 0.0, 1.0)
    _redraw()


func _redraw() -> void:
    if _board != null:
        _board.queue_redraw()


class Board extends Control:
    var ui: ChapterUi
    var _font: SystemFont

    func _ready() -> void:
        size = Vector2(480, 270)
        mouse_filter = Control.MOUSE_FILTER_IGNORE
        process_mode = Node.PROCESS_MODE_ALWAYS
        _font = SystemFont.new()
        _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])

    func _draw() -> void:
        if ui == null:
            return
        match ui.mode:
            ChapterUi.MODE_REWARD:
                _draw_reward()
            ChapterUi.MODE_EVENT:
                _draw_event()
            ChapterUi.MODE_CURSE:
                _draw_curse()
            ChapterUi.MODE_RESULT:
                _draw_result()
        _draw_prompt()
        if ui._fade > 0.001:
            draw_rect(Rect2(0, 0, 480, 270), Color(0.02, 0.015, 0.02, ui._fade))

    func _draw_prompt() -> void:
        if ui._prompt == "":
            return
        var size := 9
        var tw := _font.get_string_size(ui._prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
        var r := Rect2(roundf(240.0 - (tw + 22.0) * 0.5), 46.0, roundf(tw + 22.0), 18.0)
        draw_rect(r, Color(0.045, 0.038, 0.032, 0.88))
        draw_rect(r, Color(0.93, 0.76, 0.46, 0.78), false, 1.0)
        draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1.0), Color(0.98, 0.86, 0.58, 0.9))
        draw_string(_font, Vector2(r.position.x, r.position.y + 13.0), ui._prompt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, Color(0.98, 0.92, 0.80))

    func _draw_reward() -> void:
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.62))
        var panel := Rect2(38, 18, 404, 234)
        draw_rect(Rect2(panel.position.x + 3.0, panel.position.y + 3.0, panel.size.x, panel.size.y), Color(0.0, 0.0, 0.0, 0.36))
        draw_rect(panel, Color(0.060, 0.050, 0.048, 0.985))
        draw_rect(panel, Color(0.56, 0.44, 0.30, 0.92), false, 1.0)
        draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), Color(0.95, 0.78, 0.46, 0.88))
        # 四角小饰线
        for corner in [Vector2(panel.position.x, panel.position.y), Vector2(panel.end.x, panel.position.y), Vector2(panel.position.x, panel.end.y), Vector2(panel.end.x, panel.end.y)]:
            var sx := 1.0 if corner.x < 240.0 else -1.0
            var sy := 1.0 if corner.y < 130.0 else -1.0
            draw_rect(Rect2(corner.x if sx > 0.0 else corner.x - 9.0, corner.y + (0.0 if sy > 0.0 else -1.0), 9.0, 1.0), Color(0.95, 0.80, 0.52, 0.7))
        var heading := "道具三选一" if ui.extra_remaining <= 0 else "请灵 · 再选一项"
        draw_string(_font, Vector2(0, 39), heading, HORIZONTAL_ALIGNMENT_CENTER, 480, 14, Color(1.0, 0.92, 0.74))
        draw_string(_font, Vector2(52, 53), "从本次奖励中择一 · 仅本局生效", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.67, 0.60))
        draw_string(_font, Vector2(0, 53), "灵媒 × %d" % ui.media, HORIZONTAL_ALIGNMENT_RIGHT, 428, 9, Color(0.66, 0.86, 0.92))
        var n := ui.options.size()
        var card_w := 118.0
        var gap := 10.0
        var total := float(n) * card_w + float(maxi(n - 1, 0)) * gap
        var start_x := roundf(240.0 - total * 0.5)
        for i in n:
            var rect := Rect2(start_x + float(i) * (card_w + gap), 63.0, card_w, 116.0)
            _draw_card(i, ui.options[i], rect, i == ui.selected)
        var line_color := Color(0.62, 0.88, 0.94) if ui.extra_remaining > 0 else Color(0.95, 0.84, 0.66)
        var line1 := "请灵已启 · 本次还可再选 %d 项" % ui.extra_remaining if ui.extra_remaining > 0 else "A/D 选择 · Enter / F 确认 · 1/2/3 直选"
        draw_string(_font, Vector2(0, 197), line1, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, line_color)
        var line2 := "C 开坛·重随（%d 灵媒）    X 请灵·额外再选（%d 灵媒）" % [GameState.ITEM_REROLL_COST, GameState.ITEM_EXTRA_COST]
        draw_string(_font, Vector2(0, 211), line2, HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.74, 0.69, 0.62))
        if ui._toast != "":
            draw_string(_font, Vector2(0, 228), ui._toast, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(1.0, 0.84, 0.56))
        else:
            draw_string(_font, Vector2(0, 228), "道具只在第一章生效 · 离开或重开后清空", HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.56, 0.52, 0.47))

    func _type_color(kind: String) -> Color:
        match kind:
            "恩典":
                return Color(0.96, 0.80, 0.50)
            "妄念":
                return Color(0.94, 0.52, 0.42)
            "一体":
                return Color(0.62, 0.82, 0.94)
            "补给":
                return Color(0.66, 0.86, 0.66)
            "诅咒":
                return Color(0.84, 0.44, 0.62)
            _:
                return Color(0.80, 0.76, 0.70)

    func _draw_card(index: int, opt: Dictionary, rect: Rect2, is_selected: bool) -> void:
        var kind := str(opt.get("type", ""))
        var accent := _type_color(kind)
        var x := rect.position.x
        var y := rect.position.y
        var w := rect.size.x
        var h := rect.size.y
        var lift := -2.0 if is_selected else 0.0
        draw_rect(Rect2(x, y + lift + 2.0, w, h), Color(0.0, 0.0, 0.0, 0.30))
        draw_rect(Rect2(x, y + lift, w, h), Color(0.145, 0.112, 0.086, 0.99) if is_selected else Color(0.084, 0.072, 0.064, 0.97))
        if is_selected:
            draw_rect(Rect2(x, y + lift, w, h), Color(1.0, 0.84, 0.50, 0.98), false, 2.0)
            draw_rect(Rect2(x, y + lift, w, 2.0), Color(1.0, 0.92, 0.66, 0.92))
            draw_rect(Rect2(x + 7.0, y + lift + h - 4.0, w - 14.0, 1.0), Color(accent.r, accent.g, accent.b, 0.75))
        else:
            draw_rect(Rect2(x, y, w, h), Color(0.34, 0.29, 0.24, 0.92), false, 1.0)
        draw_rect(Rect2(x + 8.0, y + lift + 8.0, 3.0, 3.0), accent)
        draw_string(_font, Vector2(x + 14.0, y + lift + 13.0), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, accent)
        draw_string(_font, Vector2(x + w - 18.0, y + lift + 13.0), str(index + 1), HORIZONTAL_ALIGNMENT_RIGHT, 10.0, 8, Color(0.62, 0.57, 0.50))
        draw_string(_font, Vector2(x + 8.0, y + lift + 40.0), str(opt.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.95, 0.84) if is_selected else Color(0.92, 0.87, 0.78))
        draw_rect(Rect2(x + 8.0, y + lift + 49.0, w - 16.0, 1.0), Color(accent.r, accent.g, accent.b, 0.38))
        var lines := _wrap(str(opt.get("desc", "")), 12)
        var ty := y + lift + 64.0
        for i in lines.size():
            var col := Color(0.92, 0.88, 0.80) if is_selected else Color(0.78, 0.74, 0.68)
            draw_string(_font, Vector2(x + 8.0, ty + float(i) * 12.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, w - 12.0, 8, col)
        if is_selected:
            # 选中标记：左上角的小金色菱形
            draw_rect(Rect2(x - 3.0, y + lift + 8.0, 3.0, 3.0), Color(1.0, 0.88, 0.56))

    func _wrap(text: String, max_chars: int) -> Array[String]:
        var lines: Array[String] = []
        var cur := ""
        var count := 0
        var no_line_start := "，。、；：）！？…」』"
        for i in text.length():
            var ch := text.substr(i, 1)
            if ch == "\n":
                lines.append(cur)
                cur = ""
                count = 0
                continue
            if count >= max_chars and not no_line_start.contains(ch):
                lines.append(cur)
                cur = ""
                count = 0
            cur += ch
            count += 1
        if cur != "" or lines.is_empty():
            lines.append(cur)
        return lines

    func _draw_event() -> void:
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.64))
        var panel := Rect2(48, 26, 384, 220)
        draw_rect(Rect2(panel.position.x + 3.0, panel.position.y + 3.0, panel.size.x, panel.size.y), Color(0.0, 0.0, 0.0, 0.34))
        draw_rect(panel, Color(0.064, 0.056, 0.072, 0.985))
        draw_rect(panel, Color(0.58, 0.50, 0.42, 0.90), false, 1.0)
        draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), Color(0.82, 0.74, 0.60, 0.85))
        draw_string(_font, Vector2(0, 47), ui.event_title, HORIZONTAL_ALIGNMENT_CENTER, 480, 13, Color(0.98, 0.92, 0.80))
        draw_string(_font, Vector2(0, 60), ui.event_subtitle, HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.68, 0.64, 0.70))
        draw_rect(Rect2(panel.position.x + 18.0, 67.0, panel.size.x - 36.0, 1.0), Color(0.55, 0.48, 0.42, 0.45))
        var body_lines: Array[String] = []
        for raw in ui.event_body.split("\n"):
            var piece := _wrap(str(raw), 38)
            for p in piece:
                body_lines.append(p)
        var by := 85.0
        for i in mini(body_lines.size(), 4):
            draw_string(_font, Vector2(panel.position.x + 16.0, by + float(i) * 13.0), body_lines[i], HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 32.0, 9, Color(0.86, 0.83, 0.82))
        var top := 131.0
        for i in ui.choices.size():
            var c: Dictionary = ui.choices[i]
            var row := Rect2(64.0, top + float(i) * 36.0, 352.0, 34.0)
            var is_selected := i == ui.selected
            draw_rect(row, Color(0.16, 0.13, 0.125, 0.96) if is_selected else Color(0.085, 0.073, 0.076, 0.92))
            draw_rect(row, Color(0.95, 0.80, 0.52, 0.95) if is_selected else Color(0.28, 0.25, 0.25, 0.90), false, 1.0)
            if is_selected:
                draw_rect(Rect2(row.position.x, row.position.y, 3.0, row.size.y), Color(0.95, 0.80, 0.52, 0.95))
            var name_col := Color(1.0, 0.92, 0.74) if is_selected else Color(0.88, 0.82, 0.72)
            draw_string(_font, Vector2(row.position.x + 12.0, row.position.y + 13.0), str(c.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, name_col)
            var desc_col := Color(0.88, 0.85, 0.82) if is_selected else Color(0.66, 0.63, 0.62)
            draw_string(_font, Vector2(row.position.x + 12.0, row.position.y + 27.0), str(c.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 24.0, 8, desc_col)
        draw_string(_font, Vector2(0, 259), "A/D 选择 · Enter / F 确认 · 灵媒 × %d" % ui.media, HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.72, 0.69, 0.68))

    func _draw_curse() -> void:
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.72))
        var accent := Color(0.84, 0.44, 0.62)
        var panel := Rect2(76, 28, 328, 214)
        draw_rect(Rect2(panel.position.x + 3.0, panel.position.y + 3.0, panel.size.x, panel.size.y), Color(0.0, 0.0, 0.0, 0.40))
        draw_rect(panel, Color(0.052, 0.040, 0.052, 0.985))
        draw_rect(panel, Color(accent.r, accent.g, accent.b, 0.72), false, 1.0)
        draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), accent)
        var item_name := str(ui.curse_item.get("name", ""))
        draw_string(_font, Vector2(0, 50), "晦龛 · 诅咒遗物", HORIZONTAL_ALIGNMENT_CENTER, 480, 9, accent)
        draw_string(_font, Vector2(0, 72), item_name, HORIZONTAL_ALIGNMENT_CENTER, 480, 17, Color(0.98, 0.92, 0.94))
        draw_rect(Rect2(panel.position.x + 28.0, 81.0, panel.size.x - 56.0, 1.0), Color(accent.r, accent.g, accent.b, 0.36))
        var quote_lines := str(ui.curse_item.get("quote", "")).split("\n")
        var qy := 100.0
        for i in mini(quote_lines.size(), 4):
            draw_string(_font, Vector2(0, qy + float(i) * 14.0), quote_lines[i], HORIZONTAL_ALIGNMENT_CENTER, 480, 10, Color(0.94, 0.88, 0.90))
        draw_rect(Rect2(panel.position.x + 48.0, 155.0, panel.size.x - 96.0, 1.0), Color(0.45, 0.35, 0.40, 0.45))
        var desc_lines := str(ui.curse_item.get("desc", "")).split("\n")
        for i in mini(desc_lines.size(), 2):
            var col := Color(0.82, 0.88, 0.78) if i == 0 else Color(0.94, 0.62, 0.60)
            draw_string(_font, Vector2(0, 171.0 + float(i) * 13.0), desc_lines[i], HORIZONTAL_ALIGNMENT_CENTER, 480, 8, col)
        var labels := ["收下", "离开"]
        for i in 2:
            var btn := Rect2(142.0 + float(i) * 108.0, 198.0, 88.0, 26.0)
            var is_sel := i == ui.selected
            draw_rect(btn, Color(0.20, 0.11, 0.16, 0.98) if is_sel else Color(0.08, 0.065, 0.075, 0.94))
            draw_rect(btn, accent if is_sel else Color(0.32, 0.26, 0.30, 0.90), false, 1.5 if is_sel else 1.0)
            draw_string(_font, Vector2(btn.position.x, btn.position.y + 17.0), labels[i], HORIZONTAL_ALIGNMENT_CENTER, btn.size.x, 10, Color(1.0, 0.95, 0.96) if is_sel else Color(0.72, 0.66, 0.70))
        draw_string(_font, Vector2(0, 256), "A/D 切换 · Enter / F 确认 · Esc 离开", HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.72, 0.66, 0.70))

    func _draw_result() -> void:
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.74))
        var accent := Color(0.95, 0.78, 0.46)
        var title := "第一章 · 结束"
        var subtitle := "（占位结局 · 暂无 Boss）· 焚值已记账"
        var offering_line := "焚值 +%d 已记账" % ui.result_offering
        var offering_font_size := 14
        if ui.result_kind == "died":
            accent = Color(0.88, 0.38, 0.32)
            title = "躯壳报废"
            subtitle = "残蜡与道具随旧肉清空 · 双臂与赎罪券已回收"
            offering_line = "躯壳报废 · 双臂已回收 · 焚值 +%d 已记账" % ui.result_offering
            offering_font_size = 11
        elif ui.result_kind == "left":
            accent = Color(0.70, 0.68, 0.64)
            title = "你离开了"
            subtitle = "这一趟到此为止 · 焚值仍已记账"
        var panel := Rect2(68, 60, 344, 150)
        draw_rect(Rect2(panel.position.x + 3.0, panel.position.y + 3.0, panel.size.x, panel.size.y), Color(0.0, 0.0, 0.0, 0.36))
        draw_rect(panel, Color(0.060, 0.050, 0.048, 0.985))
        draw_rect(panel, Color(accent.r, accent.g, accent.b, 0.72), false, 1.0)
        draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), Color(accent.r, accent.g, accent.b, 0.90))
        draw_string(_font, Vector2(0, 96), title, HORIZONTAL_ALIGNMENT_CENTER, 480, 24, accent)
        draw_string(_font, Vector2(0, 117), subtitle, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.72, 0.68, 0.62))
        draw_rect(Rect2(panel.position.x + 34.0, 127.0, panel.size.x - 68.0, 1.0), Color(accent.r, accent.g, accent.b, 0.35))
        draw_string(_font, Vector2(0, 149), offering_line, HORIZONTAL_ALIGNMENT_CENTER, 480, offering_font_size, Color(0.98, 0.92, 0.80))
        draw_string(_font, Vector2(0, 167), "本局残蜡 × %d  ·  道具 %d 件" % [ui.result_media, ui.result_items.size()], HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.64, 0.82, 0.88))
        draw_string(_font, Vector2(0, 193), "Enter / Esc 返回大厅    R 重来一次", HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.92, 0.84, 0.68))
