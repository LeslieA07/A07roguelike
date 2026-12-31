extends CanvasLayer
class_name ChapterUi
## 第一章的局内弹层：道具三选一（含重随/请灵）、事件选择、晦龛诅咒、结算画面、交互提示。
## 不自己改游戏状态：只显示 Chapter 传进来的数据；键鼠输入由 Chapter._unhandled_input 路由。

const MODE_NONE := "none"
const MODE_REWARD := "reward"
const MODE_EVENT := "event"
const MODE_CURSE := "curse"
const MODE_RESULT := "result"

const MODAL_OPEN_TIME := 0.14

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
var _modal_t := 0.0
var _board: Board


func _ready() -> void:
    layer = 20
    process_mode = Node.PROCESS_MODE_ALWAYS
    _board = Board.new()
    _board.ui = self
    add_child(_board)


func _process(delta: float) -> void:
    _time += delta
    if mode != MODE_NONE:
        _modal_t += delta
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
    _modal_t = 0.0
    _redraw()


func show_reward(opts: Array[Dictionary], selected_index: int, extra_left: int, media_now: int) -> void:
    var was_same := mode == MODE_REWARD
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
    if not was_same:
        _modal_t = 0.0
    _redraw()


func show_event(data: Dictionary, selected_index: int, media_now: int) -> void:
    var was_same := mode == MODE_EVENT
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
    if not was_same:
        _modal_t = 0.0
    _redraw()


func show_curse(item: Dictionary, selected_index: int) -> void:
    var was_same := mode == MODE_CURSE
    mode = MODE_CURSE
    options.clear()
    choices.clear()
    curse_item = item
    selected = clampi(selected_index, 0, 1)
    _toast = ""
    _toast_t = 0.0
    if not was_same:
        _modal_t = 0.0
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
    _modal_t = 0.0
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


func reward_card_rect(index: int) -> Rect2:
    var n := options.size()
    if n <= 0 or index < 0 or index >= n:
        return Rect2()
    var card_w := 118.0
    var gap := 10.0
    var total := float(n) * card_w + float(maxi(n - 1, 0)) * gap
    var start_x := roundf(240.0 - total * 0.5)
    return Rect2(start_x + float(index) * (card_w + gap), 63.0, card_w, 116.0)


func reward_reroll_rect() -> Rect2:
    return Rect2(68.0, 200.0, 166.0, 17.0)


func reward_extra_rect() -> Rect2:
    return Rect2(246.0, 200.0, 166.0, 17.0)


func hit_reward_card(pos: Vector2) -> int:
    for i in options.size():
        if reward_card_rect(i).has_point(pos):
            return i
    return -1


func hit_reward_action(pos: Vector2) -> String:
    if reward_reroll_rect().has_point(pos):
        return "reroll"
    if reward_extra_rect().has_point(pos):
        return "extra"
    return ""


func event_choice_rect(index: int) -> Rect2:
    return Rect2(64.0, 131.0 + float(index) * 36.0, 352.0, 34.0)


func hit_event_choice(pos: Vector2) -> int:
    for i in choices.size():
        if event_choice_rect(i).has_point(pos):
            return i
    return -1


func curse_button_rect(index: int) -> Rect2:
    return Rect2(142.0 + float(index) * 108.0, 198.0, 88.0, 26.0)


func hit_curse_button(pos: Vector2) -> int:
    for i in 2:
        if curse_button_rect(i).has_point(pos):
            return i
    return -1


func _redraw() -> void:
    if _board != null:
        _board.queue_redraw()


class Board extends Control:
    var ui: ChapterUi
    var _font: Font
    var _font_bold: Font

    func _ready() -> void:
        size = Vector2(480, 270)
        mouse_filter = Control.MOUSE_FILTER_IGNORE
        process_mode = Node.PROCESS_MODE_ALWAYS
        _font = UiStyle.font()
        _font_bold = UiStyle.font_bold()

    func _modal_open_alpha() -> float:
        return clampf(ui._modal_t / ChapterUi.MODAL_OPEN_TIME, 0.0, 1.0)

    func _modal_slide_y() -> float:
        var k := _modal_open_alpha()
        var ease_out := 1.0 - (1.0 - k) * (1.0 - k)
        return roundf((1.0 - ease_out) * 5.0)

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
        var font_size := 10
        var tw := _font.get_string_size(ui._prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
        var r := Rect2(roundf(240.0 - (tw + 22.0) * 0.5), 46.0, roundf(tw + 22.0), 18.0)
        UiStyle.draw_compact_box(self, r, UiStyle.COL_GOLD, 0.96, Color(0.045, 0.036, 0.030, 0.90))
        UiStyle.draw_text_shadow(self, _font, Vector2(r.position.x, r.position.y + 13.0), ui._prompt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, font_size, UiStyle.COL_INK)

    func _draw_reward() -> void:
        var a := _modal_open_alpha()
        var dy := _modal_slide_y()
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.64 * a))
        var panel := Rect2(38, 18 + dy, 404, 234)
        UiStyle.draw_altar_panel(self, panel, UiStyle.COL_GOLD, a)
        var heading := "道具三选一" if ui.extra_remaining <= 0 else "请灵 · 再选一项"
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(0, 39 + dy), heading, HORIZONTAL_ALIGNMENT_CENTER, 480, 14, Color(1.0, 0.92, 0.74, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(52, 53 + dy), "从本次奖励中择一 · 仅本局生效", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.72, 0.67, 0.60, a))
        var media_label := "灵媒 × %d" % ui.media
        var mw := _font.get_string_size(media_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
        UiStyle.draw_icon(self, "icon_spirit_media", Vector2(428.0 - mw - 12.0, 43.0 + dy), Color(1, 1, 1, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 53 + dy), media_label, HORIZONTAL_ALIGNMENT_RIGHT, 428, 9, Color(UiStyle.COL_MEDIA.r, UiStyle.COL_MEDIA.g, UiStyle.COL_MEDIA.b, a))
        var n := ui.options.size()
        for i in n:
            var rect := ui.reward_card_rect(i)
            rect.position.y += dy
            _draw_card(i, ui.options[i], rect, i == ui.selected, a)
        var line_color := Color(0.62, 0.88, 0.94, a) if ui.extra_remaining > 0 else Color(0.95, 0.84, 0.66, a)
        var line1 := "请灵已启 · 本次还可再选 %d 项" % ui.extra_remaining if ui.extra_remaining > 0 else "A/D 或点击选择 · Enter / F 确认 · 1/2/3 直选"
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 194 + dy), line1, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, line_color)
        # 可点击的开坛/请灵按钮条
        var mouse := get_viewport().get_mouse_position()
        var reroll_r := ui.reward_reroll_rect()
        var extra_r := ui.reward_extra_rect()
        reroll_r.position.y += dy
        extra_r.position.y += dy
        var reroll_ok := ui.media >= GameState.ITEM_REROLL_COST
        var extra_ok := ui.media >= GameState.ITEM_EXTRA_COST and ui.extra_remaining <= 0
        var reroll_hov := reroll_r.has_point(mouse)
        var extra_hov := extra_r.has_point(mouse)
        UiStyle.draw_compact_box(self, reroll_r, UiStyle.COL_GOLD if (reroll_ok and reroll_hov) else UiStyle.COL_BRONZE_DIM, a, Color(0.11, 0.09, 0.075, 0.94) if reroll_hov else Color(0.065, 0.055, 0.048, 0.90))
        UiStyle.draw_text_shadow(self, _font, Vector2(reroll_r.position.x, reroll_r.position.y + 12.0), "C 开坛·重随（%d 灵媒）" % GameState.ITEM_REROLL_COST, HORIZONTAL_ALIGNMENT_CENTER, reroll_r.size.x, 8, Color(0.96, 0.88, 0.72, a) if reroll_ok else Color(0.55, 0.50, 0.46, a))
        UiStyle.draw_compact_box(self, extra_r, UiStyle.COL_MEDIA if (extra_ok and extra_hov) else UiStyle.COL_BRONZE_DIM, a, Color(0.09, 0.11, 0.12, 0.94) if extra_hov else Color(0.065, 0.055, 0.048, 0.90))
        UiStyle.draw_text_shadow(self, _font, Vector2(extra_r.position.x, extra_r.position.y + 12.0), "X 请灵·再选一项（%d 灵媒）" % GameState.ITEM_EXTRA_COST, HORIZONTAL_ALIGNMENT_CENTER, extra_r.size.x, 8, Color(0.76, 0.92, 0.96, a) if extra_ok else Color(0.55, 0.50, 0.46, a))
        if ui._toast != "":
            UiStyle.draw_text_shadow(self, _font, Vector2(0, 232 + dy), ui._toast, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(1.0, 0.84, 0.56, a))
        else:
            UiStyle.draw_text_shadow(self, _font, Vector2(0, 232 + dy), "道具只在第一章生效 · 离开或重开后清空", HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.56, 0.52, 0.47, a))

    func _draw_card(index: int, opt: Dictionary, rect: Rect2, is_selected: bool, a: float) -> void:
        var kind := str(opt.get("type", ""))
        var accent := UiStyle.type_color(kind)
        var x := rect.position.x
        var y := rect.position.y
        var w := rect.size.x
        var h := rect.size.y
        var lift := -2.0 if is_selected else 0.0
        var pulse := 0.5 + 0.5 * sin(ui._time * 5.0)
        var card_r := Rect2(x, y + lift, w, h)
        if is_selected:
            draw_rect(card_r.grow(1.0), Color(UiStyle.COL_GOLD.r, UiStyle.COL_GOLD.g, UiStyle.COL_GOLD.b, (0.20 + 0.16 * pulse) * a), false, 1.0)
            UiStyle.draw_altar_panel(self, card_r, UiStyle.COL_GOLD_BRIGHT, a, Color(0.145, 0.112, 0.086, 0.99))
            draw_rect(Rect2(x + 7.0, y + lift + h - 4.0, w - 14.0, 1.0), Color(accent.r, accent.g, accent.b, 0.82 * a))
        else:
            UiStyle.draw_compact_box(self, card_r, Color(0.38, 0.32, 0.26), a, Color(0.084, 0.072, 0.064, 0.97))
        UiStyle.draw_icon(self, UiStyle.relic_icon_name(kind), Vector2(x + 8.0, y + lift + 7.0), Color(1, 1, 1, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(x + 21.0, y + lift + 15.0), kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(accent.r, accent.g, accent.b, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(x + w - 18.0, y + lift + 15.0), str(index + 1), HORIZONTAL_ALIGNMENT_RIGHT, 10.0, 9, Color(0.62, 0.57, 0.50, a))
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(x + 8.0, y + lift + 39.0), str(opt.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 14, Color(1.0, 0.95, 0.84, a) if is_selected else Color(0.92, 0.87, 0.78, a))
        draw_rect(Rect2(x + 8.0, y + lift + 47.0, w - 16.0, 1.0), Color(accent.r, accent.g, accent.b, 0.42 * a))
        var lines := _wrap(str(opt.get("desc", "")), 11)
        var ty := y + lift + 61.0
        for i in mini(lines.size(), 4):
            var col := Color(0.92, 0.88, 0.80, a) if is_selected else Color(0.78, 0.74, 0.68, a)
            UiStyle.draw_text_shadow(self, _font, Vector2(x + 8.0, ty + float(i) * 12.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, w - 14.0, 9, col, 0.6)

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
        var a := _modal_open_alpha()
        var dy := _modal_slide_y()
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.66 * a))
        var panel := Rect2(48, 24 + dy, 384, 222)
        UiStyle.draw_altar_panel(self, panel, Color(0.84, 0.74, 0.56), a, Color(0.062, 0.054, 0.068, 0.985))
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(0, 45 + dy), ui.event_title, HORIZONTAL_ALIGNMENT_CENTER, 480, 14, Color(0.98, 0.92, 0.80, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 59 + dy), ui.event_subtitle, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.68, 0.64, 0.70, a))
        draw_rect(Rect2(panel.position.x + 18.0, 66.0 + dy, panel.size.x - 36.0, 1.0), Color(0.55, 0.48, 0.42, 0.48 * a))
        var body_lines: Array[String] = []
        for raw in ui.event_body.split("\n"):
            var piece := _wrap(str(raw), 34)
            for p in piece:
                body_lines.append(p)
        var by := 84.0 + dy
        for i in mini(body_lines.size(), 4):
            UiStyle.draw_text_shadow(self, _font, Vector2(panel.position.x + 16.0, by + float(i) * 13.0), body_lines[i], HORIZONTAL_ALIGNMENT_LEFT, panel.size.x - 32.0, 9, Color(0.86, 0.83, 0.82, a))
        for i in ui.choices.size():
            var c: Dictionary = ui.choices[i]
            var row := ui.event_choice_rect(i)
            row.position.y += dy
            var is_selected := i == ui.selected
            UiStyle.draw_compact_box(self, row, UiStyle.COL_GOLD if is_selected else Color(0.30, 0.27, 0.26), a, Color(0.16, 0.13, 0.125, 0.96) if is_selected else Color(0.085, 0.073, 0.076, 0.92))
            if is_selected:
                draw_rect(Rect2(row.position.x + 1.0, row.position.y + 1.0, 3.0, row.size.y - 2.0), Color(0.95, 0.80, 0.52, 0.95 * a))
            var name_col := Color(1.0, 0.92, 0.74, a) if is_selected else Color(0.88, 0.82, 0.72, a)
            UiStyle.draw_text_shadow(self, _font_bold, Vector2(row.position.x + 12.0, row.position.y + 13.0), str(c.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, name_col)
            var desc_col := Color(0.88, 0.85, 0.82, a) if is_selected else Color(0.66, 0.63, 0.62, a)
            UiStyle.draw_text_shadow(self, _font, Vector2(row.position.x + 12.0, row.position.y + 27.0), str(c.get("desc", "")), HORIZONTAL_ALIGNMENT_LEFT, row.size.x - 24.0, 9, desc_col)
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 260), "A/D 或点击选择 · Enter / F 确认 · 灵媒 × %d" % ui.media, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.72, 0.69, 0.68, a))

    func _draw_curse() -> void:
        var a := _modal_open_alpha()
        var dy := _modal_slide_y()
        # 晦龛暗角聚光：比普通奖励更压抑的仪式暗幕
        draw_rect(Rect2(0, 0, 480, 270), Color(0.015, 0.008, 0.018, 0.78 * a))
        draw_rect(Rect2(0, 0, 480, 22), Color(0.01, 0.004, 0.012, 0.45 * a))
        draw_rect(Rect2(0, 248, 480, 22), Color(0.01, 0.004, 0.012, 0.45 * a))
        var accent := UiStyle.COL_CURSE
        var panel := Rect2(72, 26 + dy, 336, 216)
        UiStyle.draw_curse_panel(self, panel, a, ui._time)
        var item_name := str(ui.curse_item.get("name", ""))
        UiStyle.draw_icon(self, "icon_relic_curse", Vector2(235.0, 35.0 + dy), Color(1, 1, 1, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 56 + dy), "晦龛 · 诅咒遗物", HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(accent.r, accent.g, accent.b, a))
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(0, 76 + dy), item_name, HORIZONTAL_ALIGNMENT_CENTER, 480, 16, Color(0.98, 0.92, 0.94, a))
        draw_rect(Rect2(panel.position.x + 28.0, 84.0 + dy, panel.size.x - 56.0, 1.0), Color(accent.r, accent.g, accent.b, 0.42 * a))
        # 诗意台词逐行柔和淡入，强化晦龛仪式感
        var quote_lines := str(ui.curse_item.get("quote", "")).split("\n")
        var qy := 102.0 + dy
        for i in mini(quote_lines.size(), 4):
            var line_a := clampf((ui._modal_t - float(i) * 0.10) / 0.22, 0.0, 1.0) * a
            UiStyle.draw_text_shadow(self, _font, Vector2(0, qy + float(i) * 14.0), quote_lines[i], HORIZONTAL_ALIGNMENT_CENTER, 480, 10, Color(0.95, 0.88, 0.91, line_a))
        draw_rect(Rect2(panel.position.x + 48.0, 156.0 + dy, panel.size.x - 96.0, 1.0), Color(0.48, 0.36, 0.44, 0.48 * a))
        var desc_lines := str(ui.curse_item.get("desc", "")).split("\n")
        for i in mini(desc_lines.size(), 2):
            var col := Color(0.80, 0.88, 0.76, a) if i == 0 else Color(0.96, 0.60, 0.58, a)
            UiStyle.draw_text_shadow(self, _font, Vector2(0, 172.0 + dy + float(i) * 13.0), desc_lines[i], HORIZONTAL_ALIGNMENT_CENTER, 480, 9, col)
        var labels := ["收下", "离开"]
        for i in 2:
            var btn := ui.curse_button_rect(i)
            btn.position.y += dy
            var is_sel := i == ui.selected
            UiStyle.draw_compact_box(self, btn, accent if is_sel else Color(0.34, 0.28, 0.32), a, Color(0.22, 0.11, 0.17, 0.98) if is_sel else Color(0.08, 0.065, 0.075, 0.94))
            UiStyle.draw_text_shadow(self, _font_bold if is_sel else _font, Vector2(btn.position.x, btn.position.y + 17.0), labels[i], HORIZONTAL_ALIGNMENT_CENTER, btn.size.x, 10, Color(1.0, 0.95, 0.96, a) if is_sel else Color(0.72, 0.66, 0.70, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 258), "A/D 或点击切换 · Enter / F 确认 · Esc 离开", HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.72, 0.66, 0.70, a))

    func _draw_result() -> void:
        var a := _modal_open_alpha()
        var dy := _modal_slide_y()
        draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.76 * a))
        var accent := UiStyle.COL_GOLD
        var title := "第一章 · 结束"
        var subtitle := "（占位结局 · 暂无 Boss）· 焚值已记账"
        var offering_line := "焚值 +%d 已记账" % ui.result_offering
        var offering_font_size := 13
        if ui.result_kind == "died":
            accent = UiStyle.COL_CRIMSON
            title = "躯壳报废"
            subtitle = "灵媒与道具随旧肉清空 · 双臂与赎罪券已回收"
            offering_line = "躯壳报废 · 双臂已回收 · 焚值 +%d 已记账" % ui.result_offering
            offering_font_size = 11
        elif ui.result_kind == "left":
            accent = Color(0.70, 0.68, 0.64)
            title = "你离开了"
            subtitle = "这一趟到此为止 · 焚值仍已记账"
        var panel := Rect2(66, 58 + dy, 348, 154)
        UiStyle.draw_altar_panel(self, panel, accent, a)
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(0, 94 + dy), title, HORIZONTAL_ALIGNMENT_CENTER, 480, 22, Color(accent.r, accent.g, accent.b, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 115 + dy), subtitle, HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.72, 0.68, 0.62, a))
        draw_rect(Rect2(panel.position.x + 34.0, 125.0 + dy, panel.size.x - 68.0, 1.0), Color(accent.r, accent.g, accent.b, 0.38 * a))
        UiStyle.draw_text_shadow(self, _font_bold, Vector2(0, 148 + dy), offering_line, HORIZONTAL_ALIGNMENT_CENTER, 480, offering_font_size, Color(0.98, 0.92, 0.80, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 167 + dy), "本局灵媒 × %d  ·  道具 %d 件" % [ui.result_media, ui.result_items.size()], HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(UiStyle.COL_MEDIA.r, UiStyle.COL_MEDIA.g, UiStyle.COL_MEDIA.b, a))
        UiStyle.draw_text_shadow(self, _font, Vector2(0, 194 + dy), "Enter / Esc 返回大厅    R 重来一次", HORIZONTAL_ALIGNMENT_CENTER, 480, 9, Color(0.92, 0.84, 0.68, a))
