extends CanvasLayer
class_name GrayboxHud
## 局内 HUD（v0.2）：
## 左上角只留血条 + 偏执；底部中间是祭品计数（按个数累计，带 +N 飘字）；右下角是 E 技能冷却。
## 每满 100 祭品触发全屏「献祭」短闪与提示；局末/重开提示显示在横幅里。


func _ready() -> void:
    add_child(HudCanvas.new())


class Floater:
    var amount := 0
    var t := 0.0


class HudCanvas extends Control:
    const OFFERING_FLASH_TIME := 1.3
    const FLOAT_LIFE := 0.9

    var _font: SystemFont
    var _player: Player
    var _banner := ""
    var _banner_timer := 0.0
    var _offering_timer := 0.0
    var _shown_total := 0
    var _floaters: Array[Floater] = []

    func _ready() -> void:
        size = Vector2(480, 270)
        _font = SystemFont.new()
        _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
        _shown_total = GameState.offering_total
        EventBus.run_event.connect(_on_run_event)
        EventBus.altar_offering.connect(_on_altar_offering)
        EventBus.offering_changed.connect(_on_offering_changed)

    func _on_run_event(text: String) -> void:
        _banner = text
        _banner_timer = 8.0

    func _on_altar_offering(_total: int) -> void:
        _offering_timer = OFFERING_FLASH_TIME

    func _on_offering_changed(total: int, _devout: int, _defiant: int) -> void:
        if total > _shown_total:
            var delta := total - _shown_total
            var merged := false
            if not _floaters.is_empty() and _floaters[-1].t < 0.18:
                _floaters[-1].amount += delta
                merged = true
            if not merged:
                var floater := Floater.new()
                floater.amount = delta
                _floaters.append(floater)
        _shown_total = total

    func _process(delta: float) -> void:
        _banner_timer = maxf(_banner_timer - delta, 0.0)
        _offering_timer = maxf(_offering_timer - delta, 0.0)
        var i := _floaters.size() - 1
        while i >= 0:
            _floaters[i].t += delta
            if _floaters[i].t >= FLOAT_LIFE:
                _floaters.remove_at(i)
            i -= 1
        if not is_instance_valid(_player):
            _player = get_tree().get_first_node_in_group("player") as Player
        queue_redraw()

    func _draw() -> void:
        if is_instance_valid(_player):
            _draw_vitals()
            _draw_skill_hint()
        _draw_offering_counter()
        _draw_floaters()

        if _banner_timer > 0.0 and _banner != "":
            draw_rect(Rect2(0, 104, 480, 34), Color(0.0, 0.0, 0.0, 0.72))
            draw_string(_font, Vector2(0, 126), _banner, HORIZONTAL_ALIGNMENT_CENTER, 480, 11, Color(0.98, 0.93, 0.82))

        # 献祭：每满 100 祭品的全屏短闪
        if _offering_timer > 0.0:
            var alpha := clampf(_offering_timer / OFFERING_FLASH_TIME, 0.0, 1.0)
            draw_rect(Rect2(0, 0, 480, 270), Color(0.95, 0.75, 0.30, 0.12 * alpha))
            draw_rect(Rect2(0, 0, 480, 3), Color(1.0, 0.86, 0.50, 0.8 * alpha))
            draw_rect(Rect2(0, 267, 480, 3), Color(1.0, 0.86, 0.50, 0.8 * alpha))
            draw_string(_font, Vector2(0, 154), "献  祭", HORIZONTAL_ALIGNMENT_CENTER, 480, 30, Color(1.0, 0.90, 0.60, alpha))
            draw_string(_font, Vector2(0, 174), "祭品满百 · 全场一滞", HORIZONTAL_ALIGNMENT_CENTER, 480, 10, Color(1.0, 0.92, 0.72, 0.9 * alpha))

    func _draw_vitals() -> void:
        # 左上角只留：血条 + 偏执
        var is_devout := _player.face == Player.Face.DEVOUT
        var accent := Color(0.91, 0.71, 0.29) if is_devout else Color(0.78, 0.28, 0.20)
        draw_rect(Rect2(8, 8, 164, 36), Color(0.0, 0.0, 0.0, 0.48))
        draw_rect(Rect2(8, 8, 164, 1), Color(accent.r, accent.g, accent.b, 0.7))

        var hp_ratio := clampf(float(_player.hp) / float(maxf(_player.max_hp, 1)), 0.0, 1.0)
        draw_rect(Rect2(14, 14, 124, 8), Color(0.15, 0.13, 0.12))
        draw_rect(Rect2(14, 14, 124.0 * hp_ratio, 8), Color(0.86, 0.82, 0.72))
        draw_rect(Rect2(14, 22, 124, 1), Color(accent.r, accent.g, accent.b, 0.55))
        draw_string(_font, Vector2(143, 22), "%d/%d" % [_player.hp, _player.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.92, 0.88, 0.80))

        draw_string(_font, Vector2(14, 38), "偏执", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.80, 0.76, 0.70))
        for i in Player.OBSESSION_MAX:
            var rect := Rect2(42 + i * 11, 29, 8, 9)
            if i < _player.obsession_stacks:
                draw_rect(rect, accent)
            else:
                draw_rect(rect, Color(0.25, 0.23, 0.21))

    func _draw_offering_counter() -> void:
        # 底部中间：祭品 × N（按个数获得与计算）
        var total := GameState.offering_total
        var label := "祭品 × %d" % total
        var text_w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
        var ix := roundf(240.0 - (text_w + 14.0) * 0.5)
        var iy := 259.0
        # 小香炉图标
        draw_rect(Rect2(ix + 1, iy - 9, 1.5, 7), Color("c9a24a"))
        draw_rect(Rect2(ix + 5, iy - 10, 1.5, 8), Color("e8b44a"))
        draw_rect(Rect2(ix, iy - 2, 8, 2), Color("8a6a34"))
        draw_rect(Rect2(ix + 1, iy, 6, 3), Color("6b5a3c"))
        draw_rect(Rect2(ix + 3, iy + 3, 2, 1.5), Color("4a3a28"))
        draw_string(_font, Vector2(ix + 14, iy + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.91, 0.80))
        draw_string(_font, Vector2(0, 268), "顺 %d  ·  逆 %d" % [GameState.offering_devout, GameState.offering_defiant], HORIZONTAL_ALIGNMENT_CENTER, 480, 7, Color(0.66, 0.62, 0.56, 0.9))

    func _draw_floaters() -> void:
        for i in _floaters.size():
            var floater := _floaters[i]
            var k := clampf(floater.t / FLOAT_LIFE, 0.0, 1.0)
            var y := 242.0 - 20.0 * (1.0 - (1.0 - k) * (1.0 - k))
            var alpha := 1.0 - k * k
            var text := "+%d" % floater.amount
            var pos := Vector2(0, y)
            draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 480, 11, 2, Color(0.05, 0.04, 0.03, 0.8 * alpha))
            draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 480, 11, Color(1.0, 0.86, 0.48, alpha))

    func _draw_skill_hint() -> void:
        # 右下角：E 技能与冷却（不影响左上角只留血条与偏执）
        var text := "E %s" % _player.skill_name()
        var color := Color(0.92, 0.86, 0.74, 0.92)
        if not _player.skill_ready() and _player.state != Player.State.DEAD:
            text += "  %.1fs" % _player.skill_cooldown_left()
            color = Color(0.66, 0.62, 0.56, 0.85)
        draw_string(_font, Vector2(0, 268), text, HORIZONTAL_ALIGNMENT_RIGHT, 472, 8, color)
