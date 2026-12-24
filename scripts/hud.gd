extends CanvasLayer
class_name GrayboxHud


func _ready() -> void:
    var canvas := HudCanvas.new()
    add_child(canvas)


class HudCanvas extends Control:
    const HELP_TEXT := "A/D 移动  空格 跳  Shift 冲刺  左键/J 普攻  右键/K 重击·格挡  Q 换面  E 交互  R 重开  Esc 主页"
    const OFFERING_FLASH_TIME := 1.3

    var _font: SystemFont
    var _player: Player
    var _banner := ""
    var _banner_timer := 0.0
    var _offering_timer := 0.0

    func _ready() -> void:
        size = Vector2(480, 270)
        _font = SystemFont.new()
        _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
        EventBus.run_event.connect(_on_run_event)
        EventBus.incense_offering.connect(_on_incense_offering)

    func _on_run_event(text: String) -> void:
        _banner = text
        _banner_timer = 8.0

    func _on_incense_offering(_total: int) -> void:
        _offering_timer = OFFERING_FLASH_TIME

    func _process(delta: float) -> void:
        _banner_timer = maxf(_banner_timer - delta, 0.0)
        _offering_timer = maxf(_offering_timer - delta, 0.0)
        if not is_instance_valid(_player):
            _player = get_tree().get_first_node_in_group("player") as Player
        queue_redraw()

    func _draw() -> void:
        # 操作提示
        draw_string(_font, Vector2(0, 12), HELP_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 472, 8, Color(0.78, 0.74, 0.66, 0.85))

        if is_instance_valid(_player):
            var is_devout := _player.face == Player.Face.DEVOUT
            var accent := Color(0.91, 0.71, 0.29) if is_devout else Color(0.75, 0.25, 0.18)
            draw_rect(Rect2(8, 18, 210, 50), Color(0.0, 0.0, 0.0, 0.45))
            draw_string(_font, Vector2(14, 31), "顺面 · 仪仗" if is_devout else "逆面 · 链锤", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent)

            # 血条
            var hp_ratio := clampf(float(_player.hp) / float(Player.MAX_HP), 0.0, 1.0)
            draw_rect(Rect2(14, 36, 120, 7), Color(0.15, 0.13, 0.12))
            draw_rect(Rect2(14, 36, 120.0 * hp_ratio, 7), Color(0.85, 0.80, 0.70))
            draw_string(_font, Vector2(138, 43), "%d" % _player.hp, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.9, 0.86, 0.78))

            # 偏执
            draw_string(_font, Vector2(14, 61), "偏执", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.80, 0.76, 0.70))
            for i in 5:
                var rect := Rect2(44 + i * 11, 52, 8, 9)
                if i < _player.obsession_stacks:
                    draw_rect(rect, accent)
                else:
                    draw_rect(rect, Color(0.25, 0.23, 0.21))
            if _player.obsession_stacks > 0:
                draw_string(_font, Vector2(102, 61), "+%d%% 伤害 / +%d%% 受伤" % [_player.obsession_stacks * 10, _player.obsession_stacks * 8], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.85, 0.65, 0.55))

            draw_rect(Rect2(6, 73, 180, 14), Color(0.0, 0.0, 0.0, 0.35))
            draw_string(_font, Vector2(8, 84), "局外香火 %d  ·  坛位 %d  ·  第 %d 局" % [GameState.meta_incense, GameState.altar_level, GameState.runs_started], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.66, 0.62, 0.56))

        # 香火槽：一个总数，两色染色
        var total := GameState.incense_total
        var bar_pos := Vector2(140, 250)
        var bar_size := Vector2(200, 10)
        draw_rect(Rect2(bar_pos - Vector2(2, 2), bar_size + Vector2(4, 4)), Color(0.10, 0.09, 0.08, 0.9))
        draw_rect(Rect2(bar_pos, bar_size), Color(0.22, 0.19, 0.17))
        if total > 0:
            var to_next := total % 100
            var fill_units := 100 if to_next == 0 else to_next
            var ratio := float(fill_units) / 100.0
            var devout_ratio := float(GameState.incense_devout) / float(total)
            var w_total := bar_size.x * ratio
            var w_devout := w_total * devout_ratio
            draw_rect(Rect2(bar_pos.x, bar_pos.y, w_devout, bar_size.y), Color(0.91, 0.71, 0.29))
            draw_rect(Rect2(bar_pos.x + w_devout, bar_pos.y, w_total - w_devout, bar_size.y), Color(0.75, 0.25, 0.18))
        draw_string(_font, Vector2(bar_pos.x, bar_pos.y - 5), "香火 %d" % total, HORIZONTAL_ALIGNMENT_CENTER, bar_size.x, 10, Color(0.95, 0.90, 0.80))
        draw_string(_font, Vector2(bar_pos.x, 267), "顺 %d" % GameState.incense_devout, HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.91, 0.71, 0.29))
        draw_string(_font, Vector2(bar_pos.x, 267), "逆 %d" % GameState.incense_defiant, HORIZONTAL_ALIGNMENT_RIGHT, bar_size.x, 7, Color(0.80, 0.34, 0.26))

        if _banner_timer > 0.0 and _banner != "":
            draw_rect(Rect2(0, 104, 480, 34), Color(0.0, 0.0, 0.0, 0.72))
            draw_string(_font, Vector2(0, 126), _banner, HORIZONTAL_ALIGNMENT_CENTER, 480, 11, Color(0.98, 0.93, 0.82))

        # 上香：每满 100 香火的全屏短闪
        if _offering_timer > 0.0:
            var alpha := clampf(_offering_timer / OFFERING_FLASH_TIME, 0.0, 1.0)
            draw_rect(Rect2(0, 0, 480, 270), Color(0.95, 0.75, 0.30, 0.12 * alpha))
            draw_rect(Rect2(0, 0, 480, 3), Color(1.0, 0.86, 0.50, 0.8 * alpha))
            draw_rect(Rect2(0, 267, 480, 3), Color(1.0, 0.86, 0.50, 0.8 * alpha))
            draw_string(_font, Vector2(0, 154), "上  香", HORIZONTAL_ALIGNMENT_CENTER, 480, 30, Color(1.0, 0.90, 0.60, alpha))
            draw_string(_font, Vector2(0, 174), "香火满百 · 全场一滞", HORIZONTAL_ALIGNMENT_CENTER, 480, 10, Color(1.0, 0.92, 0.72, 0.9 * alpha))
