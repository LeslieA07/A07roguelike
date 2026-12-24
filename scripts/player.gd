extends CharacterBody2D
class_name Player
## v0.2 主角：一具身体，两个面，一把力法杖（形如长柄斧）。
## 顺面：左键挥斧普攻；长按左键接挥斧重击；右键/K 按住格挡；E 杖芒贯穿。
## 逆面：拆下两片刀刃成双刀；左键双刀普攻；长按左键双刃重斩；右键/K 按下瞬间弹刀（可弹近战与飞行物）；E 旋刃。
## 保留：偏执（每 2.5 秒 +1 层，上限 5，换面清空并内爆）、跳跃、冲刺。
## 拼刀：逆面重刀普攻的判定窗口与敌人普攻判定窗口重叠且彼此在武器范围内时触发。

signal died

enum Face { DEVOUT, DEFIANT }
enum State { NORMAL, ATTACK, BLOCK, PARRY, DASH, HURT, DEAD }

# —— 共通 ——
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
const HEAVY_HOLD_TIME := 0.30
const SKILL_COOLDOWN := 4.0
const OFFERING_PARRY := 4
const CLASH_SELF_DAMAGE := 4

# —— 顺面 ——
const BLOCK_PARRY_WINDOW := 0.18
const BLOCK_CHIP_RATIO := 0.2
const BLOCK_MOVE_SPEED := 44.0
const AXE_LIGHT_REACH := 44.0
const AXE_LIGHT_DAMAGE := 12.0
const AXE_LIGHT_WINDUP := 0.05
const AXE_LIGHT_DURATION := 0.24
const AXE_LIGHT_KNOCKBACK := 80.0
const AXE_LIGHT_CD := 0.32
const AXE_REACH := 58.0
const AXE_DAMAGE := 20.0
const AXE_WINDUP := 0.10
const AXE_KNOCKBACK := 170.0
const AXE_CD := 0.70
const BEAM_SPEED := 480.0
const BEAM_RANGE := 176.0
const BEAM_DAMAGE := 18.0
const BEAM_STAGGER := 0.55

# —— 逆面 ——
const BLADE_REACH := 36.0
const BLADE_DAMAGE := 7.0
const BLADE_DURATION := 0.16
const BLADE_ACTIVE := 0.09
const BLADE_CD := 0.20
const DUAL_HEAVY_REACH := 48.0
const DUAL_HEAVY_DAMAGE := 16.0
const DUAL_HEAVY_CD := 0.55
const PARRY_WINDOW := 0.18
const PARRY_RECOVERY := 0.34
const SPIN_RADIUS := 54.0
const SPIN_DAMAGE := 15.0
const SPIN_KNOCKBACK := 170.0

var face: int = Face.DEVOUT
var state: int = State.NORMAL
var facing: int = 1
## 动态最大生命：基础 MAX_HP + 大厅赎罪券「多一截香灰」+ 本局恩典「余烬」。
var max_hp: int = MAX_HP
var hp: int = MAX_HP
var obsession_stacks: int = 0

var _obsession_timer := 0.0
var _state_timer := 0.0
var _attack_kind := ""
var _active_t := 0.0
var _attack_cd := 0.0
var _heavy_cd := 0.0
var _skill_cd := 0.0
var _dash_cd := 0.0
var _dash_charges := 1
var _dash_max_charges := 1
var _switch_cd := 0.0
var _invuln := 0.0
var _block_parry_timer := 0.0
var _parry_timer := 0.0
var _flash := 0.0
var _swing_t := 0.0
var _swing_radius := 0.0
var _swing_color := Color.WHITE
var _burst_t := 0.0
var _burst_radius := 0.0
var _hold_time := 0.0
var _hold_armed := false
var _hold_consumed := false
var _hit_ids: Dictionary = {}
var _axe_pending := -1.0
var _beam_pending := -1.0
var _spin_t := 0.0
var _clash_lock := 0.0
var _parry_flash_t := 0.0
var _anim_t := 0.0


func _ready() -> void:
    add_to_group("player")
    collision_layer = 2
    collision_mask = 1
    var shape := RectangleShape2D.new()
    shape.size = Vector2(14, 34)
    var col := CollisionShape2D.new()
    col.shape = shape
    add_child(col)
    # 大厅战前准备：赎罪券与恩典在开局时结算成这一局的数值。
    max_hp = MAX_HP + GameState.max_hp_bonus()
    hp = max_hp
    _dash_max_charges = 1 + GameState.extra_dash_charges()
    _dash_charges = _dash_max_charges
    EventBus.player_health_changed.emit(hp, max_hp)
    EventBus.face_changed.emit(face)


func is_dead() -> bool:
    return state == State.DEAD


func dash_charges() -> int:
    ## 当前可用冲刺次数（「第二口气」让它多于 1）。
    return _dash_charges


func max_dash_charges() -> int:
    return _dash_max_charges


func skill_name() -> String:
    return "杖芒贯穿" if face == Face.DEVOUT else "旋刃"


func skill_ready() -> bool:
    return _skill_cd <= 0.0 and state != State.DEAD


func skill_cooldown_left() -> float:
    return _skill_cd


func _physics_process(delta: float) -> void:
    _anim_t += delta
    _attack_cd = maxf(_attack_cd - delta, 0.0)
    _heavy_cd = maxf(_heavy_cd - delta, 0.0)
    _skill_cd = maxf(_skill_cd - delta, 0.0)
    if _dash_charges < _dash_max_charges:
        # 冲刺充能：每 DASH_COOLDOWN 秒回一格；回满后才重新开始计时。
        _dash_cd = maxf(_dash_cd - delta, 0.0)
        if _dash_cd <= 0.0:
            _dash_charges += 1
            if _dash_charges < _dash_max_charges:
                _dash_cd = DASH_COOLDOWN
    else:
        _dash_cd = 0.0
    _switch_cd = maxf(_switch_cd - delta, 0.0)
    _invuln = maxf(_invuln - delta, 0.0)
    _flash = maxf(_flash - delta, 0.0)
    _swing_t = maxf(_swing_t - delta, 0.0)
    _burst_t = maxf(_burst_t - delta, 0.0)
    _spin_t = maxf(_spin_t - delta, 0.0)
    _clash_lock = maxf(_clash_lock - delta, 0.0)
    _parry_flash_t = maxf(_parry_flash_t - delta, 0.0)

    if state == State.DEAD:
        velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
        if not is_on_floor():
            velocity.y += GRAVITY * delta
        move_and_slide()
        queue_redraw()
        return

    _tick_obsession(delta)
    _update_hold(delta)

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
            velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)
            if _state_timer <= 0.0:
                state = State.NORMAL
        State.ATTACK:
            _process_attack(delta)
        State.BLOCK:
            _block_parry_timer = maxf(_block_parry_timer - delta, 0.0)
            if dir != 0.0:
                facing = int(signf(dir))
                velocity.x = facing * BLOCK_MOVE_SPEED
            else:
                velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
            if not Input.is_action_pressed("guard"):
                state = State.NORMAL
        State.PARRY:
            velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
            _parry_timer -= delta
            if _parry_timer <= 0.0:
                _enter_parry_recovery()
        _:
            if dir != 0.0:
                facing = int(signf(dir))
                var speed := (DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED) * GameState.move_speed_mult()
                velocity.x = dir * speed
            else:
                velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
            if Input.is_action_just_pressed("jump") and is_on_floor():
                velocity.y = JUMP_VELOCITY

    if not is_on_floor():
        velocity.y += GRAVITY * delta

    if state == State.NORMAL:
        _handle_actions()
        if state == State.NORMAL and _hold_armed and not _hold_consumed and _hold_time >= HEAVY_HOLD_TIME and _heavy_cd <= 0.0:
            _start_heavy()

    move_and_slide()
    queue_redraw()


func _handle_actions() -> void:
    if Input.is_action_just_pressed("dash") and _dash_charges > 0:
        _start_dash()
        return
    if Input.is_action_just_pressed("switch_face") and _switch_cd <= 0.0:
        _hold_armed = false
        _switch_face()
        return
    if Input.is_action_just_pressed("skill") and _skill_cd <= 0.0:
        _start_skill()
        return
    if Input.is_action_just_pressed("guard"):
        _hold_armed = false
        if face == Face.DEVOUT:
            _start_block()
        else:
            _start_parry()
        return
    if Input.is_action_just_pressed("attack") and _attack_cd <= 0.0:
        _start_light()
        _hold_armed = true
        _hold_time = 0.0
        _hold_consumed = false


func _update_hold(delta: float) -> void:
    if not Input.is_action_pressed("attack"):
        _hold_armed = false
        _hold_time = 0.0
        _hold_consumed = false
        return
    if _hold_armed:
        _hold_time += delta


func _start_dash() -> void:
    _hold_armed = false
    state = State.DASH
    _state_timer = DASH_TIME
    _dash_charges = maxi(_dash_charges - 1, 0)
    if _dash_charges < _dash_max_charges and _dash_cd <= 0.0:
        _dash_cd = DASH_COOLDOWN
    _invuln = maxf(_invuln, DASH_TIME + 0.03)
    velocity.y = 0.0
    Sfx.play("dash", -15.0, randf_range(0.95, 1.05))


func _tick_obsession(delta: float) -> void:
    _obsession_timer += delta
    while _obsession_timer >= OBSESSION_TICK:
        _obsession_timer -= OBSESSION_TICK
        if obsession_stacks < OBSESSION_MAX:
            obsession_stacks += 1
            EventBus.obsession_changed.emit(obsession_stacks, OBSESSION_MAX)


func _scaled_damage(base: float) -> int:
    return int(round(base * (1.0 + 0.10 * obsession_stacks) * GameState.damage_mult()))


func _switch_face() -> void:
    var stacks := obsession_stacks
    face = Face.DEFIANT if face == Face.DEVOUT else Face.DEVOUT
    _switch_cd = SWITCH_COOLDOWN
    _invuln = maxf(_invuln, 0.14)
    obsession_stacks = 0
    _obsession_timer = 0.0
    _hold_armed = false
    _swing_t = 0.0
    _spin_t = 0.0
    EventBus.face_changed.emit(face)
    EventBus.obsession_changed.emit(0, OBSESSION_MAX)

    _burst_radius = 34.0 + 6.0 * stacks
    _burst_t = 0.22
    Sfx.play("burst", -5.0, randf_range(0.96, 1.04))
    Juice.shake(2.5, 0.14)
    GameState.add_offering(face, 2 + stacks)
    var hits := _hit_enemies_radius(_burst_radius, 6.0 + 6.0 * stacks, 150.0)
    if hits > 0:
        _hit_feedback(0.055, 3.0)


func _start_light() -> void:
    _attack_kind = ""
    _hit_ids.clear()
    _axe_pending = -1.0
    _beam_pending = -1.0
    _spin_t = 0.0
    state = State.ATTACK
    velocity.x *= 0.3
    if face == Face.DEVOUT:
        _attack_kind = "axe_light"
        _attack_cd = AXE_LIGHT_CD
        _state_timer = AXE_LIGHT_DURATION
        _active_t = 0.0
        _axe_pending = AXE_LIGHT_WINDUP
        _swing_t = 0.08
        _swing_radius = AXE_LIGHT_REACH
        _swing_color = Color(1.0, 0.86, 0.46)
        velocity.x = facing * 36.0
        Sfx.play("swing_devout", -11.0, randf_range(1.05, 1.15))
    else:
        _attack_kind = "blade"
        # 赎罪券「快半拍的双刃」：冷却、动作与判定窗口一起加快。
        var blade_hurry := GameState.blade_speed_mult()
        _attack_cd = BLADE_CD / blade_hurry
        _state_timer = BLADE_DURATION / blade_hurry
        _active_t = BLADE_ACTIVE / blade_hurry
        _swing_t = 0.10
        _swing_radius = BLADE_REACH
        _swing_color = Color(0.92, 0.34, 0.24)
        Sfx.play("swing_defiant", -11.0, randf_range(0.95, 1.08))


func _start_heavy() -> void:
    if _heavy_cd > 0.0:
        return
    _hold_consumed = true
    _attack_kind = ""
    _hit_ids.clear()
    _axe_pending = -1.0
    _beam_pending = -1.0
    _spin_t = 0.0
    state = State.ATTACK
    if face == Face.DEVOUT:
        _attack_kind = "axe"
        _heavy_cd = AXE_CD
        _state_timer = 0.40
        _axe_pending = AXE_WINDUP
        _swing_t = 0.26
        _swing_radius = AXE_REACH
        _swing_color = Color(1.0, 0.80, 0.34)
        velocity.x = facing * 70.0
        Sfx.play("swing_devout", -9.0, 0.75)
    else:
        _attack_kind = "dual_heavy"
        _heavy_cd = DUAL_HEAVY_CD / GameState.blade_speed_mult()
        _state_timer = 0.30
        _active_t = 0.10
        _swing_t = 0.24
        _swing_radius = DUAL_HEAVY_REACH
        _swing_color = Color(1.0, 0.42, 0.26)
        velocity.x = facing * 130.0
        Sfx.play("swing_defiant", -9.0, 0.80)


func _start_skill() -> void:
    if _skill_cd > 0.0:
        return
    _skill_cd = SKILL_COOLDOWN
    _hold_armed = false
    _attack_kind = ""
    _hit_ids.clear()
    _axe_pending = -1.0
    _beam_pending = -1.0
    _spin_t = 0.0
    state = State.ATTACK
    if face == Face.DEVOUT:
        _attack_kind = "beam"
        _state_timer = 0.28
        _active_t = 0.0
        _beam_pending = 0.07
        _swing_t = 0.18
        _swing_radius = 24.0
        _swing_color = Color(1.0, 0.90, 0.55)
        velocity.x = facing * 40.0
        Sfx.play("burst", -10.0, 1.25)
    else:
        _attack_kind = "spin"
        _state_timer = 0.34
        _active_t = 0.10
        _spin_t = 0.34
        _invuln = maxf(_invuln, 0.20)
        velocity.x = facing * 120.0
        Sfx.play("burst", -8.0, 0.85)
        Sfx.play("swing_defiant", -6.0, 0.75)


func _start_block() -> void:
    if face != Face.DEVOUT:
        return
    state = State.BLOCK
    _block_parry_timer = BLOCK_PARRY_WINDOW
    _hold_armed = false


func _start_parry() -> void:
    if face != Face.DEFIANT:
        return
    state = State.PARRY
    _parry_timer = PARRY_WINDOW
    _swing_t = 0.0
    _hold_armed = false


func _enter_parry_recovery() -> void:
    state = State.HURT
    _state_timer = PARRY_RECOVERY
    _parry_timer = 0.0
    _flash = 0.08
    _spawn_text("硬直", global_position + Vector2(0.0, -32.0), Color(0.82, 0.76, 0.66))


func _process_attack(delta: float) -> void:
    _state_timer -= delta
    match _attack_kind:
        "blade":
            if _active_t > 0.0:
                _scan_blade_light()
                if state != State.ATTACK:
                    return
                _active_t = maxf(_active_t - delta, 0.0)
        "dual_heavy":
            if _active_t > 0.0:
                _scan_dual_heavy()
                _active_t = maxf(_active_t - delta, 0.0)
        "axe_light":
            if _axe_pending > 0.0:
                _axe_pending -= delta
                if _axe_pending <= 0.0:
                    _axe_pending = 0.0
                    _do_axe_light_hit()
        "axe":
            if _axe_pending > 0.0:
                _axe_pending -= delta
                if _axe_pending <= 0.0:
                    _axe_pending = 0.0
                    _do_axe_hit()
        "beam":
            if _beam_pending > 0.0:
                _beam_pending -= delta
                if _beam_pending <= 0.0:
                    _beam_pending = 0.0
                    _fire_beam()
        "spin":
            if _active_t > 0.0:
                _active_t = 0.0
                _do_spin_hit()
    if is_on_floor():
        if _attack_kind == "dual_heavy":
            velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)
        else:
            velocity.x = move_toward(velocity.x, 0.0, 1100.0 * delta)
    if _state_timer <= 0.0 and state == State.ATTACK:
        state = State.NORMAL
        _attack_kind = ""


func _fire_beam() -> void:
    var p := Projectile.new()
    p.team = Projectile.Team.PLAYER
    p.kind = Projectile.Kind.BEAM
    p.damage = float(_scaled_damage(BEAM_DAMAGE))
    p.velocity = Vector2(facing * BEAM_SPEED, 0.0)
    p.life = BEAM_RANGE * GameState.staff_range_mult() / BEAM_SPEED
    p.radius = 6.0
    p.pierce = true
    p.source_face = face
    p.knockback = 90.0
    p.stagger = BEAM_STAGGER
    get_parent().add_child(p)
    p.global_position = global_position + Vector2(facing * 20.0, -10.0)
    Sfx.play("swing_devout", -6.0, 1.25)
    Juice.shake(2.5, 0.14)


func _scan_blade_light() -> void:
    var dmg := _scaled_damage(BLADE_DAMAGE)
    var hits := 0
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var id := node.get_instance_id()
        if _hit_ids.has(id):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        var diff := enemy.global_position - global_position
        if absf(diff.y) > 28.0:
            continue
        var forward := diff.x * facing
        if forward < -4.0 or forward > BLADE_REACH + 10.0:
            continue
        if can_clash_with(node):
            resolve_clash(node)
            return
        _hit_ids[id] = true
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, 70.0, face)
            hits += 1
    if hits > 0:
        _hit_feedback(0.035, 1.5)
        Sfx.play("hit", -5.0, randf_range(0.94, 1.06))


func _scan_dual_heavy() -> void:
    var dmg := _scaled_damage(DUAL_HEAVY_DAMAGE)
    var hits := 0
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var id := node.get_instance_id()
        if _hit_ids.has(id):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        var diff := enemy.global_position - global_position
        if absf(diff.y) > 30.0:
            continue
        var forward := diff.x * facing
        if forward < -4.0 or forward > DUAL_HEAVY_REACH + 12.0:
            continue
        _hit_ids[id] = true
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, 150.0, face)
            hits += 1
    if hits > 0:
        _hit_feedback(0.06, 3.5)
        Sfx.play("hit", -4.0, 0.86)


func _do_axe_light_hit() -> void:
    _swing_t = 0.11
    _swing_radius = AXE_LIGHT_REACH
    _swing_color = Color(1.0, 0.84, 0.42)
    var hits := _hit_enemies_front(AXE_LIGHT_REACH, AXE_LIGHT_DAMAGE, AXE_LIGHT_KNOCKBACK, 32.0)
    if hits > 0:
        _hit_feedback(0.045, 2.5)
        Sfx.play("hit", -5.0, randf_range(1.02, 1.12))


func _do_axe_hit() -> void:
    Sfx.play("slam", -7.0, randf_range(0.92, 1.02))
    Juice.shake(3.5, 0.16)
    _swing_t = 0.18
    _swing_radius = AXE_REACH
    _swing_color = Color(1.0, 0.82, 0.38)
    var hits := _hit_enemies_front(AXE_REACH, AXE_DAMAGE, AXE_KNOCKBACK, 34.0)
    if hits > 0:
        _hit_feedback(0.07, 4.5)
        Sfx.play("hit", -4.0, 0.88)


func _do_spin_hit() -> void:
    var dmg := _scaled_damage(SPIN_DAMAGE)
    var hits := 0
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        var diff := enemy.global_position - global_position
        if diff.length() > SPIN_RADIUS:
            continue
        var dir := 1 if diff.x >= 0.0 else -1
        if node.has_method("take_damage"):
            node.take_damage(dmg, dir, SPIN_KNOCKBACK, face)
            hits += 1
    if hits > 0:
        _hit_feedback(0.07, 4.0)
        Sfx.play("hit", -4.0, 0.9)
    else:
        Juice.shake(1.5, 0.1)


func can_clash_with(enemy: Node) -> bool:
    ## 双方都在普攻判定窗口内，且彼此都在对方普攻范围内（逆面双刀普攻专属）。
    if state != State.ATTACK or _attack_kind != "blade" or _active_t <= 0.0 or _clash_lock > 0.0:
        return false
    if enemy == null or not is_instance_valid(enemy):
        return false
    var enemy2d := enemy as Node2D
    if enemy2d == null:
        return false
    if not enemy.has_method("is_striking") or not enemy.has_method("can_strike_point"):
        return false
    if not enemy.is_striking():
        return false
    var diff := enemy2d.global_position - global_position
    if absf(diff.y) > 28.0:
        return false
    var forward := diff.x * facing
    if forward < -4.0 or forward > BLADE_REACH + 10.0:
        return false
    return enemy.can_strike_point(global_position)


func resolve_clash(enemy: Node) -> void:
    ## 拼刀：双方各掉一点血、被弹开；不给祭品。
    if _clash_lock > 0.0 or enemy == null or not is_instance_valid(enemy):
        return
    _clash_lock = 0.35
    var dir := 1 if (enemy as Node2D).global_position.x >= global_position.x else -1
    _active_t = 0.0
    _swing_t = 0.0
    _attack_kind = ""
    _hold_armed = false
    _apply_damage(CLASH_SELF_DAMAGE)
    if enemy.has_method("on_clash"):
        enemy.on_clash(global_position)
    if state == State.DEAD:
        return
    state = State.HURT
    _state_timer = 0.20
    _invuln = maxf(_invuln, 0.35)
    velocity.x = -dir * 170.0
    if is_on_floor():
        velocity.y = -80.0
    _parry_flash_t = 0.25
    _hit_feedback(0.06, 3.5)
    Sfx.play("parry", -2.0, 0.80)
    _spawn_text("拼刀!", global_position + Vector2(0.0, -36.0), Color(1.0, 0.86, 0.52))


func _hit_enemies_front(reach: float, base_damage: float, knockback: float, half_height: float) -> int:
    var hits := 0
    var dmg := _scaled_damage(base_damage)
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        var diff := enemy.global_position - global_position
        if absf(diff.y) > half_height:
            continue
        var forward := diff.x * facing
        if forward < -6.0 or forward > reach + 12.0:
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
        if node.has_method("is_dead") and node.is_dead():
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


func _spawn_text(text: String, pos: Vector2, color: Color) -> void:
    CombatText.spawn(get_parent(), pos, text, color)


func take_damage(amount: int, from_pos: Vector2) -> void:
    if state == State.DEAD or _invuln > 0.0 or state == State.DASH:
        return
    var src_dir := 0
    if from_pos.x > global_position.x:
        src_dir = 1
    elif from_pos.x < global_position.x:
        src_dir = -1

    if state == State.PARRY:
        if _parry_timer > 0.0:
            _parry_timer = 0.0
            _parry_success(from_pos, "弹刀!")
            state = State.NORMAL
            _stagger_attacker(from_pos, 1.0)
            return

    if state == State.BLOCK and (src_dir == facing or src_dir == 0):
        if _block_parry_timer > 0.0:
            _block_parry_timer = 0.0
            _parry_success(from_pos, "完美格挡!")
            _stagger_attacker(from_pos, 1.0)
            return
        _hit_feedback(0.03, 2.0)
        Sfx.play("block", -5.0, randf_range(0.95, 1.05))
        _apply_damage(int(ceil(amount * BLOCK_CHIP_RATIO)))
        _invuln = maxf(_invuln, 0.20)
        return

    _take_full_hit(amount, src_dir, from_pos)


func receive_projectile(p: Projectile) -> String:
    ## 敌人的飞行物命中玩家：返回 "parried" / "dodged" / "perfect_block" / "blocked" / "hit"。
    if state == State.DEAD or _invuln > 0.0 or state == State.DASH:
        return "dodged"
    var src_dir := 0
    if p.global_position.x > global_position.x:
        src_dir = 1
    elif p.global_position.x < global_position.x:
        src_dir = -1

    if state == State.PARRY and _parry_timer > 0.0:
        _parry_timer = 0.0
        _parry_success(p.global_position, "弹刀!")
        state = State.NORMAL
        return "parried"

    if state == State.BLOCK and (src_dir == facing or src_dir == 0):
        if _block_parry_timer > 0.0:
            _block_parry_timer = 0.0
            _parry_success(p.global_position, "完美格挡!")
            return "perfect_block"
        _hit_feedback(0.03, 2.0)
        Sfx.play("block", -5.0, randf_range(0.95, 1.05))
        _apply_damage(int(ceil(p.damage * BLOCK_CHIP_RATIO)))
        _invuln = maxf(_invuln, 0.20)
        return "blocked"

    _take_full_hit(int(round(p.damage)), src_dir, p.global_position)
    return "hit"


func _parry_success(at_pos: Vector2, label: String) -> void:
    _invuln = maxf(_invuln, 0.25)
    _flash = 0.14
    _parry_flash_t = 0.25
    _hit_feedback(0.085, 3.0)
    Sfx.play("parry", -3.0, randf_range(0.97, 1.05))
    GameState.add_offering(face, OFFERING_PARRY)
    _spawn_text(label, global_position + Vector2(0.0, -36.0), Color(1.0, 0.88, 0.55))
    # at_pos 仅用于锚定特效位置，飘字固定在头顶
    if at_pos.x == -999999.0:
        pass


func _take_full_hit(amount: int, src_dir: int, _from_pos: Vector2) -> void:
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
    _attack_kind = ""
    _hold_armed = false


func _apply_damage(value: int) -> void:
    hp = maxi(hp - value, 0)
    _flash = 0.12
    EventBus.player_health_changed.emit(hp, max_hp)
    if hp <= 0:
        state = State.DEAD
        _attack_kind = ""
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
    if best != null and best_dist < 56.0 and best.has_method("stagger"):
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
        draw_arc(Vector2(0, -26), 8.5, 0.0, TAU, 16, Color(0.95, 0.82, 0.40, 0.75), 1.5)
        _draw_staff()
    else:
        draw_arc(Vector2(0, -26), 8.5, PI + 0.35, TAU - 0.35, 12, Color(0.85, 0.30, 0.22, 0.85), 1.5)
        _draw_blades()

    if state == State.BLOCK:
        var b0 := -1.15 if facing == 1 else PI - 1.15
        var b1 := 1.15 if facing == 1 else PI + 1.15
        draw_arc(Vector2(facing * 4, -2), 21.0, b0, b1, 12, Color(0.98, 0.86, 0.50, 0.9), 3.0)
    if state == State.PARRY:
        var p0 := -0.95 if facing == 1 else PI - 0.95
        var p1 := 0.95 if facing == 1 else PI + 0.95
        draw_arc(Vector2(facing * 4, -2), 24.0, p0, p1, 10, Color(1.0, 0.55, 0.35, 0.9), 2.5)
        draw_arc(Vector2(facing * 4, -2), 28.0, p0, p1, 10, Color(1.0, 0.90, 0.75, 0.4), 1.0)

    if _parry_flash_t > 0.0:
        var ft := clampf(1.0 - _parry_flash_t / 0.25, 0.0, 1.0)
        var cx := facing * 16.0
        for i in 4:
            var a := PI * 0.25 * float(i)
            var d := 4.0 + 10.0 * ft
            draw_line(Vector2(cx, -2) + Vector2(cos(a), sin(a)) * d, Vector2(cx, -2) - Vector2(cos(a), sin(a)) * d, Color(1.0, 0.92, 0.72, 1.0 - ft), 1.5)

    if _swing_t > 0.0:
        var a0 := -0.9 if facing == 1 else PI - 0.9
        var a1 := 0.9 if facing == 1 else PI + 0.9
        draw_arc(Vector2(facing * 4.0, -2.0), _swing_radius, a0, a1, 12, _swing_color, 3.0)
    if _spin_t > 0.0:
        var ang := _spin_t * 24.0
        for i in 2:
            var start := ang + float(i) * PI
            draw_arc(Vector2.ZERO, SPIN_RADIUS * 0.82, start, start + 1.6, 8, Color(1.0, 0.55, 0.32, 0.9), 3.0)
            draw_arc(Vector2.ZERO, SPIN_RADIUS * 0.55, start + PI, start + PI + 1.2, 8, Color(1.0, 0.82, 0.6, 0.65), 2.0)
    if _burst_t > 0.0:
        var t := 1.0 - (_burst_t / 0.22)
        var r := _burst_radius * (0.4 + 0.6 * t)
        draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, Color(1.0, 0.9, 0.7, 1.0 - t), 2.0)


func _draw_staff() -> void:
    var sx := float(facing) * 12.0
    draw_line(Vector2(sx, -30.0), Vector2(sx, 17.0), Color(0.85, 0.68, 0.34), 2.0)
    var tip := Vector2(sx, -29.0)
    var pts := PackedVector2Array([
        tip + Vector2(-facing * 1.0, -3.0),
        tip + Vector2(facing * 12.0, -4.0),
        tip + Vector2(facing * 16.0, 4.0),
        tip + Vector2(facing * 9.0, 9.0),
        tip + Vector2(-facing * 1.0, 5.0),
    ])
    draw_colored_polygon(pts, Color(0.92, 0.92, 0.88))
    draw_line(tip + Vector2(facing * 12.0, -4.0), tip + Vector2(facing * 16.0, 4.0), Color(1.0, 1.0, 1.0, 0.9), 1.0)
    draw_rect(Rect2(sx - 2.0, -30.5, 4.0, 4.0), Color(0.78, 0.58, 0.25))
    var glow := 0.65 + 0.35 * sin(_anim_t * 5.0)
    draw_circle(tip + Vector2(0.0, -5.0), 2.8, Color(1.0, 0.88, 0.48, 0.30 + 0.25 * glow))
    draw_circle(tip + Vector2(0.0, -5.0), 1.4, Color(1.0, 0.96, 0.78))


func _draw_blades() -> void:
    var steel := Color(0.93, 0.90, 0.84)
    var edge := Color(1.0, 0.55, 0.30)
    var h1 := Vector2(facing * 9.0, -1.0)
    var t1 := Vector2(facing * 24.0, -11.0)
    var h2 := Vector2(-facing * 7.0, 2.0)
    var t2 := Vector2(facing * 4.0, 13.0)
    _draw_blade(h1, t1, steel, edge)
    _draw_blade(h2, t2, steel, edge)
    draw_circle(h1, 2.0, Color(0.78, 0.58, 0.25))
    draw_circle(h2, 2.0, Color(0.78, 0.58, 0.25))


func _draw_blade(hand: Vector2, tip: Vector2, steel: Color, edge: Color) -> void:
    var dir := tip - hand
    var n := Vector2(-dir.y, dir.x).normalized()
    var mid := hand + dir * 0.45
    var pts := PackedVector2Array([
        hand + dir * 0.22 + n * 2.0,
        tip,
        mid - n * 2.0,
    ])
    draw_colored_polygon(pts, steel)
    draw_line(hand, tip, steel, 2.0)
    draw_line(hand + dir.normalized() * dir.length() * 0.35, tip, edge, 1.0)
    draw_circle(tip, 1.2, edge)
