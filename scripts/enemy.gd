extends CharacterBody2D
class_name DummyEnemy
## 灰盒假人：靠近、蓄力、挥一下。用来试双面手感。
## v0.2：近战出手带约 4 帧判定窗口（用于拼刀）；可切换为远程投掷假人（发射可被弹刀反射的飞行物）。

const GRAVITY := 980.0
const WINDUP_TIME := 0.34
const CAST_WINDUP := 0.50
const STRIKE_WINDOW := 0.08
const CLASH_DAMAGE := 4
const RESUME_GRACE := 0.45
const FALL_OUT_Y := 300.0

var hp := 30
var max_hp := 30
var speed := 48.0
var damage := 10
var aggro_range := 230.0
var attack_range := 26.0
var attack_cooldown := 1.1
## true = 投掷假人（远程飞行物）
var ranged := false
var projectile_speed := 150.0
## true = 测试定身：不移动、不蓄力、不出手，但仍可被玩家命中。
var ai_frozen := false
## 第一章：这只怪允许活动的横向范围（站在地面时生效，防止自己走下平台）。
var patrol_min_x := -1000000000.0
var patrol_max_x := 1000000000.0
## 精英房里的金色标记：只影响表现，数值由章节生成时的覆盖决定。
var elite := false

var facing := -1
var dead := false
var _attack_cd := 0.4
var _windup := -1.0
var _windup_kind := "melee"
var _strike_t := 0.0
var _strike_done := true
var _stagger_t := 0.0
var _flash_t := 0.0
var _player: Player
var _last_hit_face := 0


func _ready() -> void:
    add_to_group("enemies")
    collision_layer = 4
    collision_mask = 1
    var shape := RectangleShape2D.new()
    shape.size = Vector2(14, 30)
    var col := CollisionShape2D.new()
    col.shape = shape
    add_child(col)
    if ranged:
        attack_cooldown = 1.9
        _attack_cd = 0.9


func _physics_process(delta: float) -> void:
    if dead:
        return
    if not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player

    _attack_cd = maxf(_attack_cd - delta, 0.0)
    _stagger_t = maxf(_stagger_t - delta, 0.0)
    _flash_t = maxf(_flash_t - delta, 0.0)

    if global_position.y > FALL_OUT_Y:
        # 被击退掉进坑里：按上一次命中者的面结算击杀（给祭品、算清场、计火力）。
        _die(true, _last_hit_face)
        return

    if ai_frozen:
        _cancel_attack()
        velocity = Vector2.ZERO
        queue_redraw()
        return

    if not is_on_floor():
        velocity.y += GRAVITY * delta

    if _stagger_t > 0.0:
        _windup = -1.0
        _strike_t = 0.0
        _strike_done = true
        velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
        move_and_slide()
        queue_redraw()
        return

    var to_player := 0.0
    var dy := 999.0
    var player_alive := is_instance_valid(_player) and not _player.is_dead()
    if player_alive:
        var diff := _player.global_position - global_position
        to_player = diff.x
        dy = absf(diff.y)

    # 近战出手判定窗口：每帧检查拼刀 / 命中
    if _strike_t > 0.0:
        _strike_t = maxf(_strike_t - delta, 0.0)
        velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
        if not _strike_done and player_alive:
            if _player.can_clash_with(self):
                _strike_done = true
                _strike_t = 0.0
                _player.resolve_clash(self)
            elif can_strike_point(_player.global_position):
                _strike_done = true
                _strike_t = 0.0
                _player.take_damage(damage, global_position)
        move_and_slide()
        queue_redraw()
        return

    if _windup >= 0.0:
        velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
        _windup -= delta
        if _windup < 0.0:
            _windup = -1.0
            if _windup_kind == "shot":
                if player_alive:
                    _fire_projectile()
            else:
                _strike_t = STRIKE_WINDOW
                _strike_done = false
                _attack_cd = attack_cooldown
                Sfx.play("swing_defiant", -13.0, 0.8)
        move_and_slide()
        queue_redraw()
        return

    var adx := absf(to_player)
    if player_alive and adx < aggro_range and dy < 40.0:
        facing = 1 if to_player > 0.0 else -1
        if ranged:
            if adx < 92.0:
                velocity.x = _steer_x(-facing * speed)
            elif adx > 156.0:
                velocity.x = _steer_x(facing * speed)
            else:
                velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
            if _attack_cd <= 0.0 and adx < 250.0:
                velocity.x = 0.0
                _windup = CAST_WINDUP
                _windup_kind = "shot"
                Sfx.play("warn", -14.0, 1.15)
        else:
            if adx > attack_range:
                velocity.x = _steer_x(facing * speed)
            elif _attack_cd <= 0.0:
                velocity.x = 0.0
                _windup = WINDUP_TIME
                _windup_kind = "melee"
                Sfx.play("warn", -14.0, 1.0)
            else:
                velocity.x = 0.0
    else:
        velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)

    move_and_slide()
    queue_redraw()


func _steer_x(want: float) -> float:
    if not is_on_floor():
        return want
    if want < 0.0 and global_position.x <= patrol_min_x + 1.0:
        return 0.0
    if want > 0.0 and global_position.x >= patrol_max_x - 1.0:
        return 0.0
    return want


func _fire_projectile() -> void:
    if not is_instance_valid(_player):
        return
    var origin := global_position + Vector2(facing * 10.0, -12.0)
    var target := _player.global_position + Vector2(0.0, -4.0)
    var dir := (target - origin).normalized()
    var p := Projectile.new()
    p.team = Projectile.Team.ENEMY
    p.kind = Projectile.Kind.ORB
    p.damage = float(damage)
    p.velocity = dir * projectile_speed
    p.life = 3.0
    p.radius = 5.0
    get_parent().add_child(p)
    p.global_position = origin
    Sfx.play("swing_devout", -10.0, 0.7)


func is_striking() -> bool:
    return _strike_t > 0.0 and not _strike_done


func _cancel_attack() -> void:
    _windup = -1.0
    _strike_t = 0.0
    _strike_done = true


func set_ai_frozen(frozen: bool) -> void:
    if dead or ai_frozen == frozen:
        return
    ai_frozen = frozen
    if ai_frozen:
        _cancel_attack()
        velocity = Vector2.ZERO
    else:
        # 解冻后先缓冲一下，避免贴脸恢复的瞬间就出手。
        _attack_cd = maxf(_attack_cd, RESUME_GRACE)
    queue_redraw()


func can_strike_point(point: Vector2) -> bool:
    if not is_striking():
        return false
    var dx := point.x - global_position.x
    var forward := dx * facing
    if forward < -6.0 or forward > attack_range + 14.0:
        return false
    return absf(point.y - global_position.y) <= 28.0


func on_clash(from_pos: Vector2) -> void:
    ## 拼刀对方视角：自己被弹开、掉一点血（不给祭品）。
    if dead:
        return
    _windup = -1.0
    _strike_t = 0.0
    _strike_done = true
    _stagger_t = maxf(_stagger_t, 0.25)
    var dir := 1 if global_position.x >= from_pos.x else -1
    if not ai_frozen:
        velocity.x = dir * 180.0
        if is_on_floor():
            velocity.y = -60.0
    _flash_t = 0.1
    hp -= CLASH_DAMAGE
    if hp <= 0:
        _die(false, 0)
    else:
        queue_redraw()


func take_damage(amount: int, dir: int, knockback: float, face: int) -> void:
    if dead:
        return
    _last_hit_face = face
    hp -= amount
    _flash_t = 0.1
    GameState.add_offering(face, 1)
    if not ai_frozen:
        velocity.x = dir * knockback
        if is_on_floor():
            velocity.y = -70.0
    if hp <= 0:
        _die(true, face)
        return
    queue_redraw()


func _die(award_offering: bool, face: int) -> void:
    if dead:
        return
    dead = true
    if award_offering:
        GameState.add_offering(face, 5)
        # v0.4：击杀是火力全开的来源；逆面击杀同时给「血涌」开 3 秒窗口。
        GameState.on_enemy_killed(face)
        var killer: Node = get_tree().get_first_node_in_group("player")
        if killer != null and killer.has_method("on_enemy_killed"):
            killer.on_enemy_killed(face)
    Sfx.play("enemy_die", -4.0, randf_range(0.95, 1.05))
    EventBus.enemy_died.emit(global_position)
    queue_free()


func stagger(seconds: float) -> void:
    _stagger_t = maxf(_stagger_t, seconds)
    _windup = -1.0
    _strike_t = 0.0
    _strike_done = true
    velocity.x = 0.0


func is_dead() -> bool:
    return dead


func _draw() -> void:
    draw_rect(Rect2(-10, 16, 20, 3), Color(0.0, 0.0, 0.0, 0.35))
    var body := Color(0.38, 0.33, 0.48) if ranged else Color(0.36, 0.34, 0.33)
    if _flash_t > 0.0:
        body = Color(1.0, 1.0, 1.0)
    elif ai_frozen:
        body = Color(0.35, 0.54, 0.62) if ranged else Color(0.36, 0.52, 0.56)
    elif _windup >= 0.0:
        # 预警：红白（远程：紫白）脉冲，越接近出手闪得越快
        var pulse := 0.5 + 0.5 * sin(_windup * 70.0)
        if ranged:
            body = Color(0.55 + 0.20 * pulse, 0.35 + 0.30 * pulse, 0.78 + 0.15 * pulse)
        else:
            body = Color(0.85 + 0.15 * pulse, 0.22 + 0.55 * pulse, 0.18 + 0.35 * pulse)
    elif _stagger_t > 0.0:
        body = Color(0.50, 0.47, 0.42) if not ranged else Color(0.46, 0.42, 0.52)
    draw_rect(Rect2(-6, -14, 12, 28), body)
    draw_circle(Vector2(0, -18), 6.0, body.lightened(0.12))
    if ranged:
        # 兜帽 + 法杖
        draw_colored_polygon(PackedVector2Array([
            Vector2(-7, -18), Vector2(0, -27), Vector2(7, -18),
        ]), body.darkened(0.22))
        draw_line(Vector2(facing * 9.0, -14.0), Vector2(facing * 9.0, 14.0), Color(0.55, 0.45, 0.62), 2.0)
        draw_circle(Vector2(facing * 9.0, -15.0), 2.5, Color(0.88, 0.62, 0.90))
    draw_rect(Rect2(facing * 2 - 3, -20, 2, 2), Color(1.0, 0.85, 0.4))
    if elite:
        var trim := Color(0.95, 0.76, 0.34, 0.92)
        draw_rect(Rect2(-7, -15, 14, 30), Color(0.95, 0.76, 0.34, 0.50), false, 1.0)
        draw_rect(Rect2(-8, -30, 16, 2), trim)
        draw_rect(Rect2(-8, -33, 2, 3), trim)
        draw_rect(Rect2(-1, -35, 2, 5), trim)
        draw_rect(Rect2(6, -33, 2, 3), trim)

    if _windup >= 0.0:
        var warn := Color(1.0, 0.42, 0.30, 0.9)
        draw_rect(Rect2(-1.5, -46, 3.0, 7.0), warn)
        draw_rect(Rect2(-1.5, -37, 3.0, 3.0), warn)
        if _windup_kind == "melee":
            # 攻击范围指示，给玩家格挡 / 拼刀 / 闪避的读条
            var span := attack_range + 14.0
            var arc_x := 6.0 if facing > 0 else -(span + 6.0)
            draw_rect(Rect2(arc_x, 14.0, span, 2.0), Color(1.0, 0.35, 0.22, 0.45 + 0.25 * sin(_windup * 70.0)))
        else:
            draw_line(Vector2(facing * 10.0, -12.0), Vector2(facing * 54.0, -8.0), Color(0.95, 0.55, 0.85, 0.55), 1.0)
    elif is_striking():
        # 判定窗口：刀刃亮起
        var span2 := attack_range + 20.0
        var arc_x2 := 6.0 if facing > 0 else -(span2 + 6.0)
        draw_rect(Rect2(arc_x2, 12.0, span2, 3.0), Color(1.0, 0.62, 0.34, 0.85))

    var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
    draw_rect(Rect2(-12, -38, 24, 3), Color(0.0, 0.0, 0.0, 0.6))
    draw_rect(Rect2(-12, -38, 24.0 * ratio, 3), Color(0.93, 0.72, 0.32) if elite else Color(0.80, 0.30, 0.22))
