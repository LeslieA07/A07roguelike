extends CanvasLayer
class_name GrayboxHud
## 局内 HUD：
## 左上角是血条 + 偏执；底部中间是祭品计数（按个数累计，带 +N 飘字）；右下角是 E 技能冷却。
## 右上角的蓄力条显示顺面段数 / 逆面强化待发。
## 整组 HUD 像挂在同一副弹簧支架上：受击 / 重击时先向内一沉再回弹；玩家起跳时血条向上弹起，落地时向下轻压。
## 血条另有受击延迟残血与短暂亮边，反馈节奏参考《守望先锋》的惯性 HUD，而不是逐帧随机乱跳。
## v0.4：祭品满百不再打断战斗；顶部中间改为「火力全开」蓄热槽（满 100 自动触发时的全屏短闪也走这里）。


func _ready() -> void:
    add_child(HudCanvas.new())


class Floater:
    var amount := 0
    var t := 0.0


class HudCanvas extends Control:
    const OFFERING_FLASH_TIME := 1.3
    const FIRE_FLASH_TIME := 1.15
    const FLOAT_LIFE := 0.9
    const CHARGE_UI_FADE_SPEED := 9.0
    const HP_LAG_HOLD := 0.32
    const HP_LAG_DRAIN_SPEED := 0.55
    const BOTS_CHIP_RECT := Rect2(176.0, 8.0, 116.0, 18.0)

    class UiSpring:
        ## 像素 HUD 的二阶弹簧：位置连续演化，绘制时再取整到像素。
        ## 用速度冲量驱动（kick），不靠逐帧随机数，所以每次回弹都有清楚的起势、过冲与收束。
        var pos := Vector2.ZERO
        var vel := Vector2.ZERO
        var stiffness := 160.0
        var damping := 13.0
        var max_shift := 7.0

        func _init(p_stiffness: float, p_damping: float, p_max_shift: float) -> void:
            stiffness = p_stiffness
            damping = p_damping
            max_shift = p_max_shift

        func kick(impulse: Vector2) -> void:
            vel = (vel + impulse).limit_length(420.0)

        func advance(delta: float) -> void:
            if not active():
                return
            var left := delta
            while left > 0.000001:
                var h := minf(left, 1.0 / 120.0)
                vel += (-stiffness * pos - damping * vel) * h
                pos += vel * h
                left -= h
            if pos.length() > max_shift:
                var normal := pos.normalized()
                pos = normal * max_shift
                var outward := vel.dot(normal)
                if outward > 0.0:
                    vel -= normal * outward
            if pos.length_squared() < 0.0081 and vel.length_squared() < 0.36:
                pos = Vector2.ZERO
                vel = Vector2.ZERO

        func active() -> bool:
            return pos != Vector2.ZERO or vel != Vector2.ZERO

        func pixel_offset() -> Vector2:
            return Vector2(roundf(pos.x), roundf(pos.y))

    var _font: SystemFont
    var _player: Player
    var _banner := ""
    var _banner_timer := 0.0
    var _offering_timer := 0.0
    var _shown_total := 0
    var _floaters: Array[Floater] = []
    var _vitals_spring: UiSpring
    var _skill_spring: UiSpring
    var _offering_spring: UiSpring
    var _charge_spring: UiSpring
    var _vitals_offset := Vector2.ZERO
    var _skill_offset := Vector2.ZERO
    var _offering_offset := Vector2.ZERO
    var _charge_offset := Vector2.ZERO
    var _charge_ui_alpha := 0.0
    var _charge_view_charging := false
    var _charge_view_defiant := false
    var _charge_view_empowered_ready := false
    var _charge_view_stage := 0
    var _charge_view_flash := 0.0
    var _charge_view_progress := 0.0
    var _ui_time := 0.0
    var _kick_serial := 0
    var _tracking_player := false
    var _was_on_floor := true
    var _airborne_from_jump := false
    var _jump_bounce_count := 0
    var _land_bounce_count := 0
    var _last_hp := -1
    var _last_max_hp := -1
    var _last_hp_ratio := 1.0
    var _hp_lag_ratio := 1.0
    var _hp_lag_hold := 0.0
    var _hp_flash := 0.0
    var _bots_passive := false
    var _fire_flash_timer := 0.0
    ## 章节里没有「假人定身」测试开关，隐藏顶部中间那块提示。
    var show_bots_chip := true
    ## 2D 大地图防眩晕稳固锚点模式：关闭普通起跳/落地的四角 HUD 上下弹跳，并大幅收敛轻冲击晃动。
    var steady_scroll_mode := false

    func _ready() -> void:
        size = Vector2(480, 270)
        _font = SystemFont.new()
        _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
        _vitals_spring = UiSpring.new(160.0, 12.6, 8.0)
        _skill_spring = UiSpring.new(175.0, 14.4, 5.0)
        _offering_spring = UiSpring.new(170.0, 14.4, 5.0)
        _charge_spring = UiSpring.new(150.0, 12.2, 7.0)
        _shown_total = GameState.offering_total
        EventBus.run_event.connect(_on_run_event)
        EventBus.fire_triggered.connect(_on_fire_triggered)
        EventBus.offering_changed.connect(_on_offering_changed)
        EventBus.bots_passive_changed.connect(_on_bots_passive_changed)
        Juice.ui_shake_requested.connect(_on_ui_shake)

    func _on_ui_shake(strength: float, _duration: float) -> void:
        if strength <= 0.0 or _duration <= 0.0:
            return
        var power := clampf(strength, 0.0, 6.0)
        if steady_scroll_mode:
            if power < 2.2:
                power *= 0.32
            else:
                power *= 0.65
        var side := 1.0 if _kick_serial % 2 == 0 else -1.0
        _kick_serial += 1
        _vitals_spring.kick(Vector2(side * power * 9.0, power * 19.0))
        _charge_spring.kick(Vector2(side * power * 10.0, power * 18.0))
        _offering_spring.kick(Vector2(side * power * 5.5, -power * 13.0))
        _skill_spring.kick(Vector2(side * power * 5.0, -power * 12.0))

    func _update_ui_shake_offsets() -> void:
        _vitals_offset = _vitals_spring.pixel_offset()
        _skill_offset = _skill_spring.pixel_offset()
        _offering_offset = _offering_spring.pixel_offset()
        _charge_offset = _charge_spring.pixel_offset()

    func ui_offsets() -> Dictionary:
        return {
            "vitals": _vitals_offset,
            "skill": _skill_offset,
            "offering": _offering_offset,
            "charge": _charge_offset,
        }

    func is_ui_shaking() -> bool:
        return _vitals_spring.active() or _skill_spring.active() or _offering_spring.active() or _charge_spring.active()

    func vitals_bounce_offset() -> Vector2:
        return _vitals_spring.pos

    func vitals_bounce_velocity() -> Vector2:
        return _vitals_spring.vel

    func jump_bounce_count() -> int:
        return _jump_bounce_count

    func land_bounce_count() -> int:
        return _land_bounce_count

    func hp_lag_ratio() -> float:
        return _hp_lag_ratio

    func charge_meter_visible() -> bool:
        return _charge_ui_alpha > 0.01


    func bots_passive() -> bool:
        return _bots_passive


    func bots_status_text() -> String:
        return "假人定身 · B 恢复" if _bots_passive else "假人活动 · B 定身"


    func charge_meter_view() -> Dictionary:
        ## 蓄力条正在绘制的内容；淡出时保留释放前最后一帧，避免空条又写着「蓄力中」。
        return {
            "charging": _charge_view_charging,
            "defiant": _charge_view_defiant,
            "empowered_ready": _charge_view_empowered_ready,
            "stage": _charge_view_stage,
            "flash": _charge_view_flash,
            "progress": _charge_view_progress,
        }

    func fire_gauge_view() -> Dictionary:
        return {
            "value": GameState.fire_gauge,
            "active": GameState.is_fire_active(),
            "remaining": GameState.fire_time_left,
            "lockout": GameState.fire_lockout,
            "rect": _fire_panel_rect(),
        }

    func fire_flash_active() -> bool:
        return _fire_flash_timer > 0.0

    func spirit_media_text() -> String:
        return "灵媒 × %d" % GameState.spirit_media

    func _on_run_event(text: String) -> void:
        # 火力全开的大号提示还在屏幕上时不叠普通横幅（例如满槽击杀清场后紧接着关闭奖励面板）。
        if _fire_flash_timer > 0.0:
            return
        _banner = text
        _banner_timer = 8.0

    func _on_fire_triggered() -> void:
        _fire_flash_timer = FIRE_FLASH_TIME
        # 大号「火力全开」有自己的横幅；此刻若还有清场/请灵提示，两者会叠成两层字。
        _banner_timer = 0.0
        queue_redraw()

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


    func _on_bots_passive_changed(passive: bool) -> void:
        _bots_passive = passive
        queue_redraw()


    func _process(delta: float) -> void:
        # 弹簧 UI 与蓄力条淡入淡出走真实时间：命中停顿期间界面仍会按自己的节奏回弹，不跟着世界冻结。
        var real_delta := delta / maxf(Engine.time_scale, 0.05)
        _ui_time += real_delta
        var step_delta := minf(real_delta, 0.05)
        if not is_instance_valid(_player):
            _player = get_tree().get_first_node_in_group("player") as Player
            if is_instance_valid(_player):
                _init_player_tracking()
        if is_instance_valid(_player):
            if not _tracking_player:
                _init_player_tracking()
            _track_player_motion()
            _track_vitals(step_delta)
        _vitals_spring.advance(step_delta)
        _skill_spring.advance(step_delta)
        _offering_spring.advance(step_delta)
        _charge_spring.advance(step_delta)
        _update_ui_shake_offsets()
        _hp_flash = maxf(_hp_flash - step_delta * 3.6, 0.0)
        var showing_charge := is_instance_valid(_player) and (_player.is_charging() or _player.empowered_light_ready())
        if showing_charge:
            _capture_charge_view()
        _charge_ui_alpha = move_toward(_charge_ui_alpha, 1.0 if showing_charge else 0.0, real_delta * CHARGE_UI_FADE_SPEED)
        _banner_timer = maxf(_banner_timer - delta, 0.0)
        _offering_timer = maxf(_offering_timer - delta, 0.0)
        _fire_flash_timer = maxf(_fire_flash_timer - real_delta, 0.0)
        var i := _floaters.size() - 1
        while i >= 0:
            _floaters[i].t += delta
            if _floaters[i].t >= FLOAT_LIFE:
                _floaters.remove_at(i)
            i -= 1
        queue_redraw()

    func _capture_charge_view() -> void:
        _charge_view_charging = _player.is_charging()
        _charge_view_defiant = _player.face == Player.Face.DEFIANT
        _charge_view_empowered_ready = _player.empowered_light_ready()
        _charge_view_stage = _player.charge_stage()
        _charge_view_flash = _player.charge_flash_strength() if _charge_view_charging else 0.0
        _charge_view_progress = clampf(_player.charge_progress(), 0.0, 1.0) if _charge_view_charging else 1.0

    func _init_player_tracking() -> void:
        _tracking_player = true
        _was_on_floor = _player.is_on_floor()
        _airborne_from_jump = false
        _last_hp = _player.hp
        _last_max_hp = _player.max_hp
        _last_hp_ratio = _current_hp_ratio()
        _hp_lag_ratio = _last_hp_ratio
        _hp_lag_hold = 0.0
        _hp_flash = 0.0

    func _current_hp_ratio() -> float:
        return clampf(float(_player.hp) / float(maxf(_player.max_hp, 1)), 0.0, 1.0)

    func _track_player_motion() -> void:
        # 只在「主动离地起跳 / 跳起后真正落地」时触发惯性，受伤弹起、走下台阶不会误判成跳跃。
        var floor_now := _player.is_on_floor()
        if _player.state == Player.State.DEAD:
            _airborne_from_jump = false
            _was_on_floor = floor_now
            return
        if _was_on_floor and not floor_now and _player.velocity.y < -100.0:
            _airborne_from_jump = true
            _jump_bounce_count += 1
            if not steady_scroll_mode:
                _vitals_spring.kick(Vector2(0.0, -112.0))
                _charge_spring.kick(Vector2(0.0, -32.0))
                _offering_spring.kick(Vector2(0.0, -26.0))
                _skill_spring.kick(Vector2(0.0, -24.0))
        elif _airborne_from_jump and floor_now:
            _airborne_from_jump = false
            _land_bounce_count += 1
            if not steady_scroll_mode:
                _vitals_spring.kick(Vector2(0.0, 74.0))
        _was_on_floor = floor_now

    func _track_vitals(real_delta: float) -> void:
        var hp_ratio := _current_hp_ratio()
        var max_hp_now := _player.max_hp
        if max_hp_now != _last_max_hp:
            _hp_lag_ratio = hp_ratio
            _hp_lag_hold = 0.0
        elif _player.hp < _last_hp:
            # 掉血：旧血量的差值先留作一条暖色残条，随后才慢慢排空；血条本体同步向下沉一下。
            _hp_lag_ratio = maxf(_hp_lag_ratio, _last_hp_ratio)
            _hp_lag_hold = HP_LAG_HOLD
            _hp_flash = 1.0
            var loss := clampf(float(_last_hp - _player.hp) / maxf(float(max_hp_now), 1.0), 0.0, 1.0)
            _vitals_spring.kick(Vector2(0.0, 34.0 + 48.0 * sqrt(loss)))
        if _hp_lag_ratio > hp_ratio:
            if _hp_lag_hold > 0.0:
                _hp_lag_hold = maxf(_hp_lag_hold - real_delta, 0.0)
            else:
                _hp_lag_ratio = maxf(hp_ratio, _hp_lag_ratio - real_delta * HP_LAG_DRAIN_SPEED)
        else:
            _hp_lag_ratio = hp_ratio
        _last_hp = _player.hp
        _last_max_hp = max_hp_now
        _last_hp_ratio = hp_ratio

    func _draw() -> void:
        if is_instance_valid(_player):
            draw_set_transform(_vitals_offset, 0.0, Vector2.ONE)
            _draw_vitals()
            draw_set_transform(_skill_offset, 0.0, Vector2.ONE)
            _draw_skill_hint()
            draw_set_transform(_offering_offset, 0.0, Vector2.ONE)
            _draw_offering_counter()
            _draw_floaters()
            draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
            _draw_charge_meter()
        else:
            draw_set_transform(_offering_offset, 0.0, Vector2.ONE)
            _draw_offering_counter()
            _draw_floaters()
            draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

        _draw_fire_gauge()
        _draw_bots_status()

        if _banner_timer > 0.0 and _banner != "":
            draw_rect(Rect2(0, 104, 480, 34), Color(0.0, 0.0, 0.0, 0.72))
            draw_string(_font, Vector2(0, 126), _banner, HORIZONTAL_ALIGNMENT_CENTER, 480, 11, Color(0.98, 0.93, 0.82))

        # 火力全开：槽满自动触发时的全屏短闪（只是表现，不再让时间变慢，也不硬控敌人）
        if _fire_flash_timer > 0.0:
            var alpha := clampf(_fire_flash_timer / FIRE_FLASH_TIME, 0.0, 1.0)
            draw_rect(Rect2(0, 0, 480, 270), Color(1.0, 0.55, 0.18, 0.14 * alpha))
            draw_rect(Rect2(0, 0, 480, 3), Color(1.0, 0.78, 0.40, 0.85 * alpha))
            draw_rect(Rect2(0, 267, 480, 3), Color(1.0, 0.78, 0.40, 0.85 * alpha))
            draw_string(_font, Vector2(0, 154), "火 力 全 开", HORIZONTAL_ALIGNMENT_CENTER, 480, 30, Color(1.0, 0.93, 0.72, alpha))
            draw_string(_font, Vector2(0, 174), "伤害 +20% · 技能冷却 -50%", HORIZONTAL_ALIGNMENT_CENTER, 480, 10, Color(1.0, 0.86, 0.64, 0.92 * alpha))

    func _draw_vitals() -> void:
        # 左上角只留：血条 + 偏执
        var is_devout := _player.face == Player.Face.DEVOUT
        var accent := Color(0.91, 0.71, 0.29) if is_devout else Color(0.78, 0.28, 0.20)
        draw_rect(Rect2(8, 8, 164, 36), Color(0.0, 0.0, 0.0, 0.48))
        draw_rect(Rect2(8, 8, 164, 1), Color(accent.r, accent.g, accent.b, 0.7))

        var hp_ratio := clampf(float(_player.hp) / float(maxf(_player.max_hp, 1)), 0.0, 1.0)
        var lag_ratio := clampf(_hp_lag_ratio, hp_ratio, 1.0)
        # 条体收窄到 108，把完整生命数字留在面板内，不再被右侧火力槽压住。
        draw_rect(Rect2(14, 14, 108, 8), Color(0.15, 0.13, 0.12))
        if lag_ratio > hp_ratio + 0.002:
            draw_rect(Rect2(14, 14, 108.0 * lag_ratio, 8), Color(0.96, 0.55, 0.29, 0.95))
            draw_rect(Rect2(14.0 + 108.0 * lag_ratio - 1.0, 14, 1.0, 8), Color(1.0, 0.91, 0.74, 0.92))
        draw_rect(Rect2(14, 14, 108.0 * hp_ratio, 8), Color(0.90, 0.86, 0.76))
        if _hp_flash > 0.0:
            draw_rect(Rect2(14, 14, 108.0 * hp_ratio, 8), Color(1.0, 0.96, 0.84, 0.50 * _hp_flash))
            draw_rect(Rect2(14, 14, 108, 1), Color(1.0, 0.96, 0.86, 0.55 * _hp_flash))
        draw_rect(Rect2(14, 22, 108, 1), Color(accent.r, accent.g, accent.b, 0.55))
        draw_string(_font, Vector2(127, 22), "%d/%d" % [_player.hp, _player.max_hp], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.92, 0.88, 0.80))

        draw_string(_font, Vector2(14, 38), "偏执", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.80, 0.76, 0.70))
        for i in Player.OBSESSION_MAX:
            var rect := Rect2(42 + i * 11, 29, 8, 9)
            if i < _player.obsession_stacks:
                draw_rect(rect, accent)
            else:
                draw_rect(rect, Color(0.25, 0.23, 0.21))

    func _draw_offering_counter() -> void:
        # 底部中间：祭品 × N（按个数获得与计算）
        # 底部统一垫一层很淡的暗带，避免亮地板/特效经过时吞掉小字。
        draw_rect(Rect2(0, 242, 480, 28), Color(0.02, 0.015, 0.012, 0.42))
        var total := GameState.offering_total
        var label := "祭品 × %d" % total
        var text_w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
        var ix := roundf(240.0 - (text_w + 14.0) * 0.5)
        var iy := 256.0
        # 小香炉图标
        draw_rect(Rect2(ix + 1, iy - 9, 1.5, 7), Color("c9a24a"))
        draw_rect(Rect2(ix + 5, iy - 10, 1.5, 8), Color("e8b44a"))
        draw_rect(Rect2(ix, iy - 2, 8, 2), Color("8a6a34"))
        draw_rect(Rect2(ix + 1, iy, 6, 3), Color("6b5a3c"))
        draw_rect(Rect2(ix + 3, iy + 3, 2, 1.5), Color("4a3a28"))
        draw_string(_font, Vector2(ix + 14, iy + 1), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.91, 0.80))
        draw_string(_font, Vector2(0, 267), "顺 %d  ·  逆 %d" % [GameState.offering_devout, GameState.offering_defiant], HORIZONTAL_ALIGNMENT_CENTER, 480, 8, Color(0.78, 0.72, 0.62, 0.95))
        _draw_spirit_media_counter()


    func _draw_spirit_media_counter() -> void:
        # 右下角、技能的上一行：本局临时货币「灵媒」。
        var label := spirit_media_text()
        var color := Color(0.72, 0.86, 0.92, 0.94)
        draw_string(_font, Vector2(0, 257), label, HORIZONTAL_ALIGNMENT_RIGHT, 472, 10, color)
        var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
        var ix := 472.0 - w - 9.0
        draw_rect(Rect2(ix, 250, 5, 5), Color(0.62, 0.82, 0.88, 0.9))
        draw_rect(Rect2(ix + 1, 249, 3, 7), Color(0.62, 0.82, 0.88, 0.9))


    func _draw_bots_status() -> void:
        # 顶部中间的测试开关状态：活动时低调，定身时用冷色提示同时解释 B 的作用。
        if not show_bots_chip:
            return
        var accent := Color(0.46, 0.82, 0.88) if _bots_passive else Color(0.78, 0.68, 0.50)
        var fill := Color(0.035, 0.085, 0.105, 0.88) if _bots_passive else Color(0.0, 0.0, 0.0, 0.48)
        var ink := Color(0.80, 0.95, 0.97) if _bots_passive else Color(0.92, 0.86, 0.74)
        draw_rect(BOTS_CHIP_RECT, fill)
        draw_rect(BOTS_CHIP_RECT, Color(accent.r, accent.g, accent.b, 0.50 if _bots_passive else 0.30), false, 1.0)
        draw_rect(Rect2(BOTS_CHIP_RECT.position.x, BOTS_CHIP_RECT.position.y, BOTS_CHIP_RECT.size.x, 1.0), Color(accent.r, accent.g, accent.b, 0.88))
        draw_string(_font, Vector2(BOTS_CHIP_RECT.position.x, 21.0), bots_status_text(), HORIZONTAL_ALIGNMENT_CENTER, BOTS_CHIP_RECT.size.x, 9, ink)


    func _fire_panel_rect() -> Rect2:
        return Rect2(176.0, 8.0 if not show_bots_chip else 30.0, 116.0, 30.0)


    func _draw_fire_gauge() -> void:
        # 顶部中间：火力全开槽。灰盒测试场未启用时不画，避免占位。
        if not GameState.fire_enabled and _fire_flash_timer <= 0.0:
            return
        var rect := _fire_panel_rect()
        var x := rect.position.x
        var y := rect.position.y
        var w := rect.size.x
        var active := GameState.is_fire_active()
        var lockout := GameState.fire_lockout > 0.0
        var pulse := 0.5 + 0.5 * sin(_ui_time * 9.0)
        var accent := Color(1.0, 0.64, 0.24) if active else Color(0.76, 0.57, 0.34)
        if lockout:
            accent = Color(0.48, 0.46, 0.50)
        var ink := Color(1.0, 0.94, 0.82) if not lockout else Color(0.70, 0.69, 0.68)
        draw_rect(rect, Color(0.06, 0.045, 0.035, 0.86))
        draw_rect(rect, Color(accent.r, accent.g, accent.b, 0.90 if active else 0.42), false, 1.0)
        draw_rect(Rect2(x, y, w, 1.0), Color(accent.r, accent.g, accent.b, 0.92 if active else 0.48))
        if active:
            draw_rect(rect.grow(1.0 + pulse), Color(1.0, 0.58, 0.20, 0.30 + 0.25 * pulse), false, 1.0)
        var status := "%d%%" % int(floorf(GameState.fire_progress() * 100.0 + 0.001))
        if active:
            status = "%.1fs" % GameState.fire_time_left
        elif lockout:
            status = "封锁 %.1fs" % GameState.fire_lockout
        draw_string(_font, Vector2(x + 8, y + 12), "火力全开", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ink if active else Color(0.92, 0.82, 0.66, 0.96))
        draw_string(_font, Vector2(x + 8, y + 12), status, HORIZONTAL_ALIGNMENT_RIGHT, w - 16, 9, accent if active or lockout else ink)
        var bar := Rect2(x + 8, y + 17, w - 16, 7)
        draw_rect(bar, Color(0.16, 0.12, 0.09, 0.96))
        var filled := bar.size.x * GameState.fire_progress()
        if filled > 0.0:
            var fill_color := Color(1.0, 0.66, 0.26, 0.98) if active else Color(0.88, 0.58, 0.29, 0.94)
            draw_rect(Rect2(bar.position.x, bar.position.y + 1, filled, bar.size.y - 2), fill_color)
            draw_rect(Rect2(bar.position.x, bar.position.y + 1, filled, 1), Color(1.0, 0.88, 0.66, 0.50))
            if active:
                var sweep := fmod(_ui_time * 72.0, bar.size.x + 20.0) - 10.0
                var sx0 := maxf(bar.position.x, bar.position.x + sweep)
                var sx1 := minf(bar.position.x + filled, bar.position.x + sweep + 14.0)
                if sx1 > sx0:
                    draw_rect(Rect2(sx0, bar.position.y + 1, sx1 - sx0, bar.size.y - 2), Color(1.0, 0.96, 0.80, 0.62))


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

    func _draw_charge_meter() -> void:
        # 顺面：蓄力条 + 一段刻度 + 二段满蓄扫光；逆面：触发即完成，松开后切到「强化普攻待发」。
        if _charge_ui_alpha <= 0.01:
            return
        var a := _charge_ui_alpha
        var charging := _charge_view_charging
        var defiant := _charge_view_defiant
        var stage := _charge_view_stage
        var flash := _charge_view_flash
        var pulse := 0.5 + 0.5 * sin(_ui_time * 8.0)
        var accent := Color(0.96, 0.76, 0.36)
        var title := "顺面 · 蓄力"
        var status := "蓄力中"
        var footer := "松开释放 · 一段起可破金框"
        var ready := false
        if defiant:
            accent = Color(1.0, 0.49, 0.25)
            ready = true
            if charging:
                title = "逆面 · 蓄力"
                status = "蓄力完成"
                footer = "松开突刺 · 强化普攻已待发" if _charge_view_empowered_ready else "松开突刺 · 下一击普攻强化"
            else:
                title = "逆面 · 强化普攻"
                status = "待发"
                footer = "下一次左键释放强化斩"
        elif charging:
            if stage >= 2:
                accent = Color(1.0, 0.91, 0.62)
                status = "二段 · 满蓄"
                ready = true
            elif stage == 1:
                accent = Color(1.0, 0.82, 0.44)
                status = "一段"
                ready = true
            if stage >= 1:
                footer = "可破金框 · 空挥受重罚"
        if ready:
            accent = accent.lerp(Color(1.0, 0.97, 0.85), 0.12 + 0.18 * pulse)
        if flash > 0.0:
            accent = accent.lerp(Color(1.0, 0.98, 0.88), 0.72 * flash)
        accent.a = 1.0
        # 放在右上角留白区：不遮挡角色、敌人、挥砍弧光与突刺拖尾。
        var panel := Rect2(296.0, 8.0, 176.0, 44.0)
        var bar_x := 306.0
        var bar_w := 156.0
        draw_set_transform(_charge_offset, 0.0, Vector2.ONE)
        draw_rect(panel, Color(0.045, 0.038, 0.032, 0.82 * a))
        draw_rect(panel, Color(accent.r, accent.g, accent.b, (0.58 + 0.32 * pulse if ready else 0.45) * a), false, 1.0)
        draw_rect(Rect2(panel.position.x, panel.position.y, panel.size.x, 2.0), Color(accent.r, accent.g, accent.b, 0.88 * a))
        if flash > 0.0:
            draw_rect(panel.grow(1.5 + 2.5 * flash), Color(accent.r, accent.g, accent.b, 0.58 * flash * a), false, 1.0)
        draw_string(_font, Vector2(bar_x, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.95, 0.86, a))
        var status_color := Color(accent.r, accent.g, accent.b, a) if ready else Color(0.86, 0.80, 0.69, a)
        draw_string(_font, Vector2(bar_x, 22), status, HORIZONTAL_ALIGNMENT_RIGHT, bar_w, 9, status_color)
        draw_rect(Rect2(bar_x, 28, bar_w, 7), Color(0.13, 0.11, 0.09, 0.96 * a))
        var progress := _charge_view_progress if charging else (1.0 if ready else 0.0)
        var filled := bar_w * progress
        if filled > 0.0:
            draw_rect(Rect2(bar_x, 29, filled, 5), Color(accent.r, accent.g, accent.b, 0.96 * a))
        if charging and not defiant and stage < 2:
            draw_rect(Rect2(bar_x, 29, filled, 1), Color(1.0, 0.98, 0.86, 0.52 * a))
        if not defiant:
            var tick_x := bar_x + bar_w * Player.AXE_CHARGE_STAGE_1 / Player.AXE_CHARGE_STAGE_2
            draw_rect(Rect2(roundf(tick_x), 27, 1, 9), Color(0.93, 0.86, 0.70, 0.55 * a))
        # 满蓄 / 逆面亮条：一条沿进度条扫过的高光。
        var full_ready := ready and (defiant or stage >= 2)
        if full_ready and filled > 0.0:
            var sweep := fmod(_ui_time * 68.0, bar_w + 24.0) - 12.0
            var shim_y := 29.0 if charging and flash >= 0.15 else 32.0
            var shim_h := 5.0 if shim_y == 29.0 else 2.0
            var x_start := maxf(bar_x, bar_x + sweep)
            var x_end := minf(bar_x + filled, bar_x + sweep + 18.0)
            if x_end > x_start:
                var shimmer_alpha := clampf(0.36 + 0.30 * pulse + 0.25 * flash, 0.0, 0.9)
                draw_rect(Rect2(x_start, shim_y, x_end - x_start, shim_h), Color(1.0, 0.98, 0.88, shimmer_alpha * a))
        if flash > 0.0:
            draw_rect(Rect2(bar_x, 29, filled, 5), Color(1.0, 0.98, 0.88, 0.56 * flash * a))
            draw_rect(Rect2(bar_x - 3.0, 26, 3, 11), Color(accent.r, accent.g, accent.b, 0.70 * flash * a))
            draw_rect(Rect2(bar_x + bar_w, 26, 3, 11), Color(accent.r, accent.g, accent.b, 0.70 * flash * a))
        draw_string(_font, Vector2(bar_x, 45), footer, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.82 + 0.08 * flash, 0.75 + 0.08 * flash, 0.64 + 0.08 * flash, 0.96 * a))
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

    func _draw_skill_hint() -> void:
        # 右下角：E 技能与冷却（不影响左上角只留血条与偏执）
        var text := "E %s" % _player.skill_name()
        var color := Color(0.92, 0.86, 0.74, 0.92)
        if not _player.skill_ready() and _player.state != Player.State.DEAD:
            text += "  %.1fs" % _player.skill_cooldown_left()
            color = Color(0.66, 0.62, 0.56, 0.85)
        draw_string(_font, Vector2(0, 267), text, HORIZONTAL_ALIGNMENT_RIGHT, 472, 9, color)
