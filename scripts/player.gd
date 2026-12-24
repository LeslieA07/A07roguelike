extends CharacterBody2D
class_name Player
## 灰盒主角：一具身体，两个面。

signal died

enum Face { DEVOUT, DEFIANT }
enum State { NORMAL, ATTACK, BLOCK, DASH, HURT, DEAD }

const GRAVITY := 980.0
const MAX_HP := 100
const DEVOUT_SPEED := 120.0
const DEFIANT_SPEED := 150.0
const JUMP_VELOCITY := -335.0
const DASH_SPEED := 330.0
const DASH_TIME := 0.14
const DASH_COOLDOWN := 0.55
const SWITCH_COOLDOWN := 0.8
const OBSESSION_TICK := 2.5
const OBSESSION_MAX := 5
const PARRY_WINDOW := 0.18

var face: int = Face.DEVOUT
var state: int = State.NORMAL
var facing: int = 1
var hp: int = MAX_HP
var obsession_stacks: int = 0

var _obsession_timer := 0.0
var _state_timer := 0.0
var _attack_cd := 0.0
var _heavy_cd := 0.0
var _dash_cd := 0.0
var _switch_cd := 0.0
var _invuln := 0.0
var _parry_timer := 0.0
var _flash := 0.0
var _swing_t := 0.0
var _swing_radius := 0.0
var _swing_color := Color.WHITE
var _burst_t := 0.0
var _burst_radius := 0.0


func _ready() -> void:
    add_to_group("player")
    collision_layer = 2
    collision_mask = 1
    var shape := RectangleShape2D.new()
    shape.size = Vector2(14, 34)
    var col := CollisionShape2D.new()
    col.shape = shape
    add_child(col)
    EventBus.player_health_changed.emit(hp, MAX_HP)
    EventBus.face_changed.emit(face)


func is_dead() -> bool:
    return state == State.DEAD


func _physics_process(delta: float) -> void:
    _attack_cd = maxf(_attack_cd - delta, 0.0)
    _heavy_cd = maxf(_heavy_cd - delta, 0.0)
    _dash_cd = maxf(_dash_cd - delta, 0.0)
    _switch_cd = maxf(_switch_cd - delta, 0.0)
    _invuln = maxf(_invuln - delta, 0.0)
    _flash = maxf(_flash - delta, 0.0)
    _swing_t = maxf(_swing_t - delta, 0.0)
    _burst_t = maxf(_burst_t - delta, 0.0)

    if state == State.DEAD:
        velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
        if not is_on_floor():
            velocity.y += GRAVITY * delta
        move_and_slide()
        queue_redraw()
        return

    _tick_obsession(delta)

    if state == State.DASH:
        velocity = Vector2(facing * DASH_SPEED, 0.0)
        _state_timer -= delta
        if _state_timer <= 0.0:
            state = State.NORMAL
        move_and_slide()
        queue_redraw()
        return

    var dir := Input.get_axis("move_left", "move_right")
    match state:
        State.HURT:
            _state_timer -= delta
            velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
            if _state_timer <= 0.0:
                state = State.NORMAL
        State.ATTACK:
            _state_timer -= delta
            velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
            if _state_timer <= 0.0:
                state = State.NORMAL
        State.BLOCK:
            _parry_timer = maxf(_parry_timer - delta, 0.0)
            if dir != 0.0:
                facing = int(signf(dir))
            velocity.x = dir * 40.0
            if not Input.is_action_pressed("heavy"):
                state = State.NORMAL
        _:
            if dir != 0.0:
                facing = int(signf(dir))
                var speed := DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED
                velocity.x = dir * speed
            else:
                velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
            if Input.is_action_just_pressed("jump") and is_on_floor():
                velocity.y = JUMP_VELOCITY

    if not is_on_floor():
        velocity.y += GRAVITY * delta

    if state == State.NORMAL:
        if Input.is_action_just_pressed("dash") and _dash_cd <= 0.0:
            state = State.DASH
            _state_timer = DASH_TIME
            _dash_cd = DASH_COOLDOWN
            _invuln = maxf(_invuln, DASH_TIME + 0.03)
            velocity.y = 0.0
            Sfx.play("dash", -15.0, randf_range(0.95, 1.05))
            move_and_slide()
            queue_redraw()
            return
        if Input.is_action_just_pressed("switch_face") and _switch_cd <= 0.0:
            _switch_face()
        elif Input.is_action_just_pressed("attack") and _attack_cd <= 0.0:
            _light_attack()
        elif Input.is_action_just_pressed("heavy") and _heavy_cd <= 0.0:
            if face == Face.DEVOUT:
                _start_block()
            else:
                _defiant_slam()

    move_and_slide()
    queue_redraw()


func _tick_obsession(delta: float) -> void:
    _obsession_timer += delta
    while _obsession_timer >= OBSESSION_TICK:
        _obsession_timer -= OBSESSION_TICK
        if obsession_stacks < OBSESSION_MAX:
            obsession_stacks += 1
            EventBus.obsession_changed.emit(obsession_stacks, OBSESSION_MAX)


func _scaled_damage(base: float) -> int:
    return int(round(base * (1.0 + 0.10 * obsession_stacks)))


func _switch_face() -> void:
    var stacks := obsession_stacks
    face = Face.DEFIANT if face == Face.DEVOUT else Face.DEVOUT
    _switch_cd = SWITCH_COOLDOWN
    _invuln = maxf(_invuln, 0.14)
    obsession_stacks = 0
    _obsession_timer = 0.0
    EventBus.face_changed.emit(face)
    EventBus.obsession_changed.emit(0, OBSESSION_MAX)

    _burst_radius = 34.0 + 6.0 * stacks
    _burst_t = 0.22
    _swing_t = 0.0
    Sfx.play("burst", -5.0, randf_range(0.96, 1.04))
    Juice.shake(2.5, 0.14)
    GameState.add_offering(face, 2 + stacks)
    var hits := _hit_enemies_radius(_burst_radius, 6.0 + 6.0 * stacks, 150.0)
    if hits > 0:
        _hit_feedback(0.055, 3.0)


func _light_attack() -> void:
    var reach: float
    var base: float
    var knockback: float
    var duration: float
    var cooldown: float
    if face == Face.DEVOUT:
        reach = 46.0
        base = 12.0
        knockback = 90.0
        duration = 0.26
        cooldown = 0.34
        _swing_color = Color(0.95, 0.78, 0.35)
    else:
        reach = 38.0
        base = 8.0
        knockback = 50.0
        duration = 0.16
        cooldown = 0.22
        _swing_color = Color(0.90, 0.30, 0.22)
    _attack_cd = cooldown
    state = State.ATTACK
    _state_timer = duration
    _swing_t = 0.12
    _swing_radius = reach
    if face == Face.DEVOUT:
        Sfx.play("swing_devout", -11.0, randf_range(0.95, 1.05))
    else:
        Sfx.play("swing_defiant", -11.0, randf_range(0.95, 1.08))
    var hits := _hit_enemies_front(reach, base, knockback)
    if hits > 0:
        _hit_feedback(0.035, 1.5)
        Sfx.play("hit", -5.0, randf_range(0.94, 1.06))


func _start_block() -> void:
    state = State.BLOCK
    _parry_timer = PARRY_WINDOW


func _defiant_slam() -> void:
    _heavy_cd = 0.75
    state = State.ATTACK
    _state_timer = 0.26
    velocity.x = facing * 150.0
    _swing_t = 0.16
    _swing_radius = 40.0
    _swing_color = Color(0.95, 0.35, 0.20)
    Sfx.play("slam", -5.0, randf_range(0.96, 1.04))
    Juice.shake(3.0, 0.16)
    var hits := _hit_enemies_radius(56.0, 20.0, 180.0)
    if hits > 0:
        _hit_feedback(0.065, 4.5)
        Sfx.play("hit", -4.0, 0.9)


func _hit_enemies_front(reach: float, base_damage: float, knockback: float) -> int:
    var hits := 0
    var dmg := _scaled_damage(base_damage)
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        var diff := enemy.global_position - global_position
        if absf(diff.y) > 28.0:
            continue
        var forward := diff.x * float(facing)
        if forward < -6.0 or forward > reach + 10.0:
            continue
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, knockback, face)
            hits += 1
    return hits


func _hit_enemies_radius(radius: float, base_damage: float, knockback: float) -> int:
    var hits := 0
    var dmg := _scaled_damage(base_damage)
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        var diff := enemy.global_position - global_position
        if diff.length() > radius:
            continue
        var dir := 1 if diff.x >= 0.0 else -1
        if node.has_method("take_damage"):
            node.take_damage(dmg, dir, knockback, face)
            hits += 1
    return hits


func _hit_feedback(stop_seconds: float, shake_strength: float) -> void:
    Juice.hitstop(stop_seconds)
    Juice.shake(shake_strength, 0.14)


func take_damage(amount: int, from_pos: Vector2) -> void:
    if state == State.DEAD or _invuln > 0.0 or state == State.DASH:
        return
    var src_dir := 0
    if from_pos.x > global_position.x:
        src_dir = 1
    elif from_pos.x < global_position.x:
        src_dir = -1
    if state == State.BLOCK and (src_dir == facing or src_dir == 0):
        if _parry_timer > 0.0:
            _parry_timer = 0.0
            _invuln = 0.2
            _flash = 0.15
            _hit_feedback(0.085, 3.0)
            Sfx.play("parry", -3.0, randf_range(0.97, 1.05))
            GameState.add_offering(face, 4)
            _stagger_attacker(from_pos, 1.0)
            return
        _hit_feedback(0.03, 2.0)
        Sfx.play("block", -5.0, randf_range(0.95, 1.05))
        _apply_damage(int(ceil(amount * 0.2)))
        _invuln = 0.25
        return

    var scaled := int(ceil(amount * (1.0 + 0.08 * obsession_stacks)))
    _hit_feedback(0.05, 4.0)
    Sfx.play("hurt", -3.0, randf_range(0.95, 1.05))
    _apply_damage(scaled)
    if state == State.DEAD:
        return
    var push := -1.0
    if src_dir != 0:
        push = -float(src_dir)
    velocity.x = push * 150.0
    if is_on_floor():
        velocity.y = -90.0
    state = State.HURT
    _state_timer = 0.2
    _invuln = 0.55


func _apply_damage(value: int) -> void:
    hp = maxi(hp - value, 0)
    _flash = 0.12
    EventBus.player_health_changed.emit(hp, MAX_HP)
    if hp <= 0:
        state = State.DEAD
        velocity = Vector2(-facing * 70.0, -130.0)
        died.emit()


func _stagger_attacker(pos: Vector2, seconds: float) -> void:
    var best: Node = null
    var best_dist := 9999.0
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        var dist := enemy.global_position.distance_to(pos)
        if dist < best_dist:
            best_dist = dist
            best = node
    if best != null and best_dist < 48.0 and best.has_method("stagger"):
        best.stagger(seconds)


func _draw() -> void:
    var body := Color(0.90, 0.76, 0.42) if face == Face.DEVOUT else Color(0.68, 0.24, 0.18)
    if _flash > 0.0:
        body = Color(1.0, 1.0, 1.0)
    elif _invuln > 0.0:
        body.a = 0.75

    if state == State.DEAD:
        draw_rect(Rect2(-16, 10, 32, 7), body.darkened(0.2))
        return

    draw_rect(Rect2(-9, 16, 18, 3), Color(0.0, 0.0, 0.0, 0.35))
    draw_rect(Rect2(-6, 4, 5, 13), body.darkened(0.35))
    draw_rect(Rect2(1, 4, 5, 13), body.darkened(0.35))
    draw_rect(Rect2(-7, -10, 14, 16), body)
    draw_circle(Vector2(0, -17), 7.0, body.lightened(0.15))
    draw_rect(Rect2(facing * 3 - 1, -19, 2, 2), Color(0.1, 0.08, 0.06))

    if face == Face.DEVOUT:
        draw_arc(Vector2(0, -17), 10.0, 0.0, TAU, 16, Color(0.95, 0.82, 0.40, 0.5), 1.0)
        draw_line(Vector2(facing * 10, -8), Vector2(facing * 10, 14), Color(0.85, 0.68, 0.32), 2.0)
        draw_rect(Rect2(facing * 10 - 4, 13, 8, 6), Color(0.78, 0.58, 0.25))
    else:
        var anchor := Vector2(facing * 9, 0)
        for i in 4:
            var p := anchor + Vector2(facing * (4.0 + i * 3.0), 7.0 + float(i % 2) * 2.0)
            draw_circle(p, 1.5, Color(0.55, 0.50, 0.45))
        draw_circle(anchor + Vector2(facing * 16.0, 11.0), 4.5, Color(0.72, 0.25, 0.18))

    if _swing_t > 0.0:
        var a0 := -0.9 if facing == 1 else PI - 0.9
        var a1 := 0.9 if facing == 1 else PI + 0.9
        draw_arc(Vector2(facing * 4.0, -2.0), _swing_radius, a0, a1, 10, _swing_color, 3.0)

    if state == State.BLOCK:
        var b0 := -1.1 if facing == 1 else PI - 1.1
        var b1 := 1.1 if facing == 1 else PI + 1.1
        draw_arc(Vector2(0.0, -2.0), 20.0, b0, b1, 12, Color(0.98, 0.86, 0.50, 0.85), 3.0)

    if _burst_t > 0.0:
        var t := 1.0 - (_burst_t / 0.22)
        var r := _burst_radius * (0.4 + 0.6 * t)
        draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, Color(1.0, 0.9, 0.7, 1.0 - t), 2.0)
