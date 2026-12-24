extends CharacterBody2D
class_name DummyEnemy
## 灰盒假人：靠近、蓄力、挥一下。用来试双面手感。

const GRAVITY := 980.0
const WINDUP_TIME := 0.34

var hp := 30
var max_hp := 30
var speed := 48.0
var damage := 10
var aggro_range := 230.0
var attack_range := 26.0
var attack_cooldown := 1.1

var facing := -1
var dead := false
var _attack_cd := 0.4
var _windup := -1.0
var _stagger_t := 0.0
var _flash_t := 0.0
var _player: Player


func _ready() -> void:
    add_to_group("enemies")
    collision_layer = 4
    collision_mask = 1
    var shape := RectangleShape2D.new()
    shape.size = Vector2(14, 30)
    var col := CollisionShape2D.new()
    col.shape = shape
    add_child(col)


func _physics_process(delta: float) -> void:
    if dead:
        return
    if not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player

    _attack_cd = maxf(_attack_cd - delta, 0.0)
    _stagger_t = maxf(_stagger_t - delta, 0.0)
    _flash_t = maxf(_flash_t - delta, 0.0)
    if not is_on_floor():
        velocity.y += GRAVITY * delta

    if _stagger_t > 0.0:
        _windup = -1.0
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

    if _windup >= 0.0:
        velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
        _windup -= delta
        if _windup < 0.0:
            Sfx.play("swing_defiant", -13.0, 0.8)
            if player_alive:
                var diff2 := _player.global_position - global_position
                if absf(diff2.x) <= attack_range + 14.0 and absf(diff2.y) <= 28.0:
                    _player.take_damage(damage, global_position)
            _attack_cd = attack_cooldown
        move_and_slide()
        queue_redraw()
        return

    var adx := absf(to_player)
    if player_alive and adx < aggro_range and dy < 40.0:
        if adx > attack_range:
            facing = 1 if to_player > 0.0 else -1
            velocity.x = facing * speed
        elif _attack_cd <= 0.0:
            facing = 1 if to_player > 0.0 else -1
            velocity.x = 0.0
            _windup = WINDUP_TIME
            Sfx.play("warn", -14.0, 1.0)
        else:
            velocity.x = 0.0
    else:
        velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)

    move_and_slide()
    queue_redraw()


func take_damage(amount: int, dir: int, knockback: float, face: int) -> void:
    if dead:
        return
    hp -= amount
    _flash_t = 0.1
    GameState.add_offering(face, 1)
    velocity.x = dir * knockback
    if is_on_floor():
        velocity.y = -70.0
    if hp <= 0:
        dead = true
        Sfx.play("enemy_die", -4.0, randf_range(0.95, 1.05))
        GameState.add_offering(face, 5)
        EventBus.enemy_died.emit(global_position)
        queue_free()
        return
    queue_redraw()


func stagger(seconds: float) -> void:
    _stagger_t = maxf(_stagger_t, seconds)
    _windup = -1.0
    velocity.x = 0.0


func is_dead() -> bool:
    return dead


func _draw() -> void:
    draw_rect(Rect2(-10, 16, 20, 3), Color(0.0, 0.0, 0.0, 0.35))
    var body := Color(0.36, 0.34, 0.33)
    if _flash_t > 0.0:
        body = Color(1.0, 1.0, 1.0)
    elif _windup >= 0.0:
        # 预警：红白脉冲，越接近出手闪得越快
        var pulse := 0.5 + 0.5 * sin(_windup * 70.0)
        body = Color(0.85 + 0.15 * pulse, 0.22 + 0.55 * pulse, 0.18 + 0.35 * pulse)
    elif _stagger_t > 0.0:
        body = Color(0.50, 0.47, 0.42)
    draw_rect(Rect2(-6, -14, 12, 28), body)
    draw_circle(Vector2(0, -18), 6.0, body.lightened(0.12))
    draw_rect(Rect2(facing * 2 - 3, -20, 2, 2), Color(1.0, 0.85, 0.4))
    if _windup >= 0.0:
        # 头顶感叹号 + 攻击范围指示，给玩家格挡/闪避的读条
        var warn := Color(1.0, 0.42, 0.30, 0.9)
        draw_rect(Rect2(-1.5, -46, 3.0, 7.0), warn)
        draw_rect(Rect2(-1.5, -37, 3.0, 3.0), warn)
        var span := attack_range + 14.0
        var arc_x := 6.0 if facing > 0 else -(span + 6.0)
        draw_rect(Rect2(arc_x, 14.0, span, 2.0), Color(1.0, 0.35, 0.22, 0.45 + 0.25 * sin(_windup * 70.0)))
    # 血条
    var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
    draw_rect(Rect2(-12, -32, 24, 3), Color(0.0, 0.0, 0.0, 0.6))
    draw_rect(Rect2(-12, -32, 24.0 * ratio, 3), Color(0.80, 0.30, 0.22))
