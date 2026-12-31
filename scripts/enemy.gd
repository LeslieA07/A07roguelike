extends CharacterBody2D
class_name DummyEnemy
## 敌人假人：靠近、蓄力、挥一下。用来试双面手感。
## v0.2：近战出手带约 4 帧判定窗口（用于拼刀）；可切换为远程投掷假人（发射可被弹刀反射的飞行物）。
## 顺面破招：只有招式末尾亮金框的「可破招」窗口能被蓄力重击（一段起）打断。
## 普通怪吃完整破绽；精英抗性递增；Boss 先削架势，架势归零才进入破绽并随后重整。

const GRAVITY := 980.0
const WINDUP_TIME := 0.34
const CAST_WINDUP := 0.50
const STRIKE_WINDOW := 0.08
const CLASH_DAMAGE := 4
const RESUME_GRACE := 0.45
const FALL_OUT_Y := 300.0
const HIT_FLASH_FRAMES := 2
const HIT_FLINCH_TIME := 0.14
## 敌人前摇进入可格挡 / 可弹刀窗口前的高对比度 `!` 闪光预警提前量（对齐主角 0.18s 弹刀/完美格挡窗）。
const PARRY_ALERT_WINDOW := 0.22
const PARRY_ALERT_POP_TIME := 0.12

# —— 破招数值 ——
const BREAK_DURATION_NORMAL := 0.55
const ELITE_BREAK_DURATIONS := [0.52, 0.34]
const ELITE_BREAK_FIRE_GAINS := [4, 2]
const ELITE_BREAK_RESIST_CAP := 2
const BREAK_RESET_TIME := 8.0
const BREAK_RECOVERY_GRACE := 0.55
const ELITE_INTERCEPT_GRACE := 0.45
const BOSS_POISE_MAX := 100.0
const BOSS_POISE_DAMAGE := [0.0, 35.0, 50.0]
const BOSS_BREAK_DURATION := 0.85
const BOSS_REFORM_TIME := 2.4
const BOSS_STANCE_RECOIL_GRACE := 0.42
const BREAK_FIRE_GAIN := 4

## 招式数据：break_tail > 0 的招式只在蓄力末尾 break_tail 秒亮金框。
## damage_mult 乘到 enemy.damage；cooldown_mult 乘到 attack_cooldown，于招式结算时开始计时。
const MOVE_TABLE := {
    "slash": {"id": "slash", "name": "快挥", "windup": 0.34, "damage_mult": 1.0, "cooldown_mult": 1.0, "kind": "melee"},
    "orb": {"id": "orb", "name": "投掷光弹", "windup": 0.50, "damage_mult": 1.0, "cooldown_mult": 1.0, "kind": "shot"},
    "brute_slash": {"id": "brute_slash", "name": "横扫", "windup": 0.34, "damage_mult": 1.0, "cooldown_mult": 1.0, "kind": "melee"},
    "brute_cleave": {"id": "brute_cleave", "name": "举斧重劈", "windup": 0.86, "break_tail": 0.32, "damage_mult": 1.35, "cooldown_mult": 1.25, "kind": "melee"},
    "adept_bolt": {"id": "adept_bolt", "name": "邪术弹", "windup": 0.46, "damage_mult": 1.0, "cooldown_mult": 1.0, "kind": "shot"},
    "adept_charged_orb": {"id": "adept_charged_orb", "name": "蓄能重弹", "windup": 0.96, "break_tail": 0.34, "damage_mult": 1.4, "cooldown_mult": 1.15, "kind": "shot", "orb_speed_mult": 1.15, "orb_radius": 6.5},
    "elite_slash": {"id": "elite_slash", "name": "裁罚快斩", "windup": 0.36, "damage_mult": 1.0, "cooldown_mult": 0.9, "kind": "melee"},
    "elite_cleave": {"id": "elite_cleave", "name": "断罪重劈", "windup": 1.0, "break_tail": 0.34, "damage_mult": 1.4, "cooldown_mult": 1.2, "kind": "melee"},
    "elite_volley": {"id": "elite_volley", "name": "亵光", "windup": 0.56, "damage_mult": 1.0, "cooldown_mult": 0.95, "kind": "shot", "orb_speed_mult": 1.15},
    "elite_hex": {"id": "elite_hex", "name": "聚祟重术", "windup": 1.08, "break_tail": 0.38, "damage_mult": 1.4, "cooldown_mult": 1.2, "kind": "shot", "orb_speed_mult": 1.05, "orb_radius": 6.5},
    "boss_rend": {"id": "boss_rend", "name": "掠影", "windup": 0.42, "damage_mult": 0.85, "cooldown_mult": 0.8, "kind": "melee"},
    "boss_cleave": {"id": "boss_cleave", "name": "坠日重斩", "windup": 1.16, "break_tail": 0.40, "damage_mult": 1.55, "cooldown_mult": 1.05, "kind": "melee"},
    "boss_bolt": {"id": "boss_bolt", "name": "幽火", "windup": 0.50, "damage_mult": 0.9, "cooldown_mult": 0.8, "kind": "shot"},
    "boss_charge": {"id": "boss_charge", "name": "聚魂炮", "windup": 1.14, "break_tail": 0.40, "damage_mult": 1.5, "cooldown_mult": 1.1, "kind": "shot", "orb_speed_mult": 1.1, "orb_radius": 7.0},
}
## 出招轮转：金框招之后紧接若干不可破的快招。即使金框招被破/截，也推进到下一招，不能连抢同一招。
const MOVE_CYCLES := {
    "basic_melee": ["slash"],
    "basic_ranged": ["orb"],
    "brute": ["brute_slash", "brute_cleave"],
    "adept": ["adept_bolt", "adept_charged_orb"],
    "elite_warrior": ["elite_slash", "elite_cleave", "elite_slash", "elite_slash"],
    "elite_mage": ["elite_volley", "elite_hex"],
    "boss_warrior": ["boss_rend", "boss_cleave", "boss_rend", "boss_rend"],
    "boss_mage": ["boss_bolt", "boss_charge", "boss_bolt", "boss_bolt"],
}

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
## 坠落出界阈值：默认兼容 270px 单屏灰盒测试场，2D 多层大地图由 Chapter 按动态高度覆盖。
var fall_out_y := FALL_OUT_Y
## 精英房里的金色标记；数值由章节生成时的覆盖决定。
var elite := false
## Boss 不进入现有四房流程，是可供后续关卡配置的敌人原型。
var is_boss := false
## 出招模板。留空 / "basic" 时按精英、Boss、近远程自动选基础模板。
var moveset := ""
var poise := 100.0
var poise_max := 100.0

var facing := -1
var dead := false
var _attack_cd := 0.4
var _windup := -1.0
var _windup_kind := "melee"
var _windup_total := 0.0
var _windup_damage_mult := 1.0
var _windup_cd_mult := 1.0
var _break_tail := 0.0
var _strike_t := 0.0
var _strike_done := true
var _strike_damage := 10
var _stagger_t := 0.0
var _hitstun_t := 0.0
var _flash_t := 0.0
var _hit_flash_frames := 0
var _hit_flash_armed_frame := -1
var _hit_recoil_x := 0.0
var _parry_alert_pop_t := 0.0
var _parry_alert_shown := false
var _break_resist := 0
var _break_reset_t := 0.0
var _breakdown_t := 0.0
var _reform_t := 0.0
var _moves: Array[Dictionary] = []
var _move_index := -1
var _current_move: Dictionary = {}
var _player: Player
var _last_hit_face := 0
static var _break_font: SystemFont


func _ready() -> void:
    add_to_group("enemies")
    # 碰撞层约定：layer 1=实心固体，layer 2=单向薄平台，layer 3=梯子触发区，layer 4=玩家，layer 5=敌人。
    collision_layer = 16
    collision_mask = 3
    var shape := RectangleShape2D.new()
    shape.size = Vector2(14, 30)
    var col := CollisionShape2D.new()
    col.shape = shape
    add_child(col)
    if ranged:
        attack_cooldown = 1.9
        _attack_cd = 0.9
    _configure_moveset()


func _configure_moveset() -> void:
    if moveset.begins_with("boss_"):
        is_boss = true
        elite = true
    elif moveset.begins_with("elite_"):
        elite = true
    if is_boss:
        elite = true
    if moveset == "" or moveset == "basic":
        if is_boss:
            moveset = "boss_mage" if ranged else "boss_warrior"
        elif elite:
            moveset = "elite_mage" if ranged else "elite_warrior"
        else:
            moveset = "basic_ranged" if ranged else "basic_melee"
    poise_max = BOSS_POISE_MAX
    poise = poise_max
    _moves.clear()
    if not MOVE_CYCLES.has(moveset):
        moveset = "basic_ranged" if ranged else "basic_melee"
    for move_id in MOVE_CYCLES[moveset]:
        if MOVE_TABLE.has(move_id):
            _moves.append((MOVE_TABLE[move_id] as Dictionary).duplicate(true))
    if is_boss:
        # Boss 的空窗更紧凑，但每轮金框之间必有不可破的快招与重整。
        attack_cooldown = 1.75 if ranged else 1.5
        _attack_cd = minf(_attack_cd, 0.8)


func _physics_process(delta: float) -> void:
    if dead:
        return
    if not is_instance_valid(_player):
        _player = get_tree().get_first_node_in_group("player") as Player

    _attack_cd = maxf(_attack_cd - delta, 0.0)
    _stagger_t = maxf(_stagger_t - delta, 0.0)
    _hitstun_t = maxf(_hitstun_t - delta, 0.0)
    _hit_recoil_x = move_toward(_hit_recoil_x, 0.0, 24.0 * delta)
    _parry_alert_pop_t = maxf(_parry_alert_pop_t - delta, 0.0)
    if _flash_t <= 0.0:
        _hit_flash_frames = 0
    elif _hit_flash_frames > 0:
        if Engine.get_physics_frames() > _hit_flash_armed_frame:
            _hit_flash_frames -= 1
            if _hit_flash_frames <= 0:
                _flash_t = 0.0
    else:
        _flash_t = maxf(_flash_t - delta, 0.0)
    if _break_reset_t > 0.0 and not is_boss:
        _break_reset_t = maxf(_break_reset_t - delta, 0.0)
        if _break_reset_t <= 0.0 and not dead:
            _break_resist = 0
    if _reform_t > 0.0:
        _reform_t = maxf(_reform_t - delta, 0.0)
        if _reform_t <= 0.0:
            poise = poise_max
            _break_reset_t = 0.0

    if global_position.y > fall_out_y:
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

    # 完整破绽：自己的独立计时，不吃通用眩晕延长，也不被再次破招刷新。
    if _breakdown_t > 0.0:
        _breakdown_t = maxf(_breakdown_t - delta, 0.0)
        if _breakdown_t <= 0.0:
            _finish_breakdown()
        velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
        move_and_slide()
        queue_redraw()
        return

    if _stagger_t > 0.0:
        _cancel_attack()
        velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
        move_and_slide()
        queue_redraw()
        return

    if _hitstun_t > 0.0:
        velocity.x = move_toward(velocity.x, 0.0, 780.0 * delta)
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
                _player.take_damage(_strike_damage, global_position)
        move_and_slide()
        queue_redraw()
        return

    if _windup >= 0.0:
        velocity.x = move_toward(velocity.x, 0.0, 1200.0 * delta)
        if not _parry_alert_shown and _windup <= PARRY_ALERT_WINDOW:
            _parry_alert_shown = true
            _parry_alert_pop_t = PARRY_ALERT_POP_TIME
        _windup -= delta
        if _windup < 0.0:
            _resolve_windup(player_alive)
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
                _begin_next_move()
        else:
            if adx > attack_range:
                velocity.x = _steer_x(facing * speed)
            elif _attack_cd <= 0.0:
                _begin_next_move()
            else:
                velocity.x = 0.0
    else:
        velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)

    move_and_slide()
    queue_redraw()


func _select_next_move() -> Dictionary:
    if _moves.is_empty():
        return {}
    for _step in range(_moves.size()):
        _move_index = (_move_index + 1) % _moves.size()
        var candidate: Dictionary = _moves[_move_index]
        if _reform_t > 0.0 and float(candidate.get("break_tail", 0.0)) > 0.0:
            continue
        return candidate
    _move_index = (_move_index + 1) % _moves.size()
    return _moves[_move_index]


func _begin_next_move() -> void:
    var move := _select_next_move()
    if move.is_empty():
        return
    velocity.x = 0.0
    _current_move = move
    _windup = float(move.get("windup", WINDUP_TIME))
    _windup_total = _windup
    _break_tail = float(move.get("break_tail", 0.0))
    _windup_kind = str(move.get("kind", "melee"))
    _windup_damage_mult = float(move.get("damage_mult", 1.0))
    _windup_cd_mult = float(move.get("cooldown_mult", 1.0))
    _strike_t = 0.0
    _strike_done = true
    _parry_alert_shown = _windup <= PARRY_ALERT_WINDOW
    _parry_alert_pop_t = PARRY_ALERT_POP_TIME if _parry_alert_shown else 0.0
    var pitch := 1.15 if _windup_kind == "shot" else 1.0
    if _break_tail > 0.0:
        pitch = 0.88 if _windup_kind == "melee" else 1.08
    Sfx.play("warn", -14.0, pitch)
    queue_redraw()


func _resolve_windup(player_alive: bool) -> void:
    var was_tagged := _break_tail > 0.0
    var finished_kind := _windup_kind
    var finished_damage := maxi(1, roundi(float(damage) * _windup_damage_mult))
    var finished_cd_mult := _windup_cd_mult
    var move := _current_move
    _windup = -1.0
    _windup_total = 0.0
    _break_tail = 0.0
    _current_move = {}
    _windup_damage_mult = 1.0
    _windup_cd_mult = 1.0
    _parry_alert_shown = false
    _parry_alert_pop_t = 0.0
    _attack_cd = attack_cooldown * finished_cd_mult
    if was_tagged and not is_boss:
        # 精英完整打出一次可破招而未被打断：清空连破抗性。
        _break_resist = 0
        _break_reset_t = 0.0
    if finished_kind == "shot":
        if player_alive:
            _fire_projectile(finished_damage, float(move.get("orb_speed_mult", 1.0)), float(move.get("orb_radius", 5.0)))
    else:
        _strike_t = STRIKE_WINDOW
        _strike_done = false
        _strike_damage = finished_damage
        Sfx.play("swing_defiant", -13.0, 0.8)
    queue_redraw()


func _steer_x(want: float) -> float:
    if not is_on_floor():
        return want
    if want < 0.0 and global_position.x <= patrol_min_x + 1.0:
        return 0.0
    if want > 0.0 and global_position.x >= patrol_max_x - 1.0:
        return 0.0
    return want


func _fire_projectile(shot_damage: int = -1, speed_mult: float = 1.0, orb_radius: float = 5.0) -> void:
    if not is_instance_valid(_player):
        return
    var origin := global_position + Vector2(facing * 10.0, -12.0)
    var target := _player.global_position + Vector2(0.0, -4.0)
    var dir := (target - origin).normalized()
    var p := Projectile.new()
    p.team = Projectile.Team.ENEMY
    p.kind = Projectile.Kind.ORB
    p.damage = float(damage if shot_damage < 0 else shot_damage)
    p.velocity = dir * projectile_speed * speed_mult
    p.life = 3.0
    p.radius = orb_radius
    get_parent().add_child(p)
    p.global_position = origin
    Sfx.play("swing_devout", -10.0, 0.7)


func is_striking() -> bool:
    return _strike_t > 0.0 and not _strike_done


func _cancel_attack() -> void:
    _windup = -1.0
    _windup_total = 0.0
    _break_tail = 0.0
    _current_move = {}
    _windup_damage_mult = 1.0
    _windup_cd_mult = 1.0
    _strike_t = 0.0
    _strike_done = true
    _parry_alert_shown = false
    _parry_alert_pop_t = 0.0


func _trigger_hit_flash() -> void:
    _hit_flash_frames = HIT_FLASH_FRAMES
    _hit_flash_armed_frame = Engine.get_physics_frames()
    _flash_t = float(HIT_FLASH_FRAMES) / 60.0 + 0.001


func is_hit_flashing() -> bool:
    return _hit_flash_frames > 0 or _flash_t > 0.0


func hit_flash_frames_left() -> int:
    return _hit_flash_frames


func is_hitstunned() -> bool:
    return _hitstun_t > 0.0 or _stagger_t > 0.0


func is_parry_alert_active() -> bool:
    return not dead and not ai_frozen and _breakdown_t <= 0.0 and _stagger_t <= 0.0 \
        and ((_windup >= 0.0 and _windup <= PARRY_ALERT_WINDOW) or is_striking())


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
    _cancel_attack()
    _stagger_t = maxf(_stagger_t, 0.25)
    var dir := 1 if global_position.x >= from_pos.x else -1
    if not ai_frozen:
        velocity.x = dir * 180.0
        if is_on_floor():
            velocity.y = -60.0
    _trigger_hit_flash()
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
    _trigger_hit_flash()
    GameState.add_offering(face, 1)
    if not ai_frozen:
        _hit_recoil_x = float(dir) * 2.5
        if _windup < 0.0 and not is_striking():
            var push := maxf(knockback, 96.0) if not is_boss else knockback * 0.55
            velocity.x = float(dir) * push
            if is_on_floor():
                velocity.y = -72.0
            if not elite and not is_boss and _breakdown_t <= 0.0:
                _hitstun_t = maxf(_hitstun_t, HIT_FLINCH_TIME)
                _attack_cd = maxf(_attack_cd, HIT_FLINCH_TIME + 0.04)
        else:
            # 出招前摇中受普通命中不打断蓄力（破招仅认金框重击），但保留可见微退反馈
            velocity.x = float(dir) * (knockback * 0.55 if not is_boss else knockback * 0.25)
    if hp <= 0:
        _die(true, face)
        return
    queue_redraw()


# ---------------------------------------------------------------- 顺面破招

func break_tier() -> String:
    if is_boss:
        return "boss"
    if elite:
        return "elite"
    return "normal"


## 只有招式末尾金框、且不在破绽/重整/眩晕时为 true。一段起蓄力重击的命中以此为准。
func is_break_window_open() -> bool:
    return not dead and not ai_frozen and _windup > 0.0 and _break_tail > 0.0 \
        and _windup <= _break_tail + 0.0001 and _breakdown_t <= 0.0 \
        and _reform_t <= 0.0 and _stagger_t <= 0.0


## 当前招式带「可破招」标签，已进入蓄势但尚未亮金框（用于表现）。
func has_break_tag() -> bool:
    return _windup > 0.0 and _break_tail > 0.0


func is_in_breakdown() -> bool:
    return _breakdown_t > 0.0


func is_reforming() -> bool:
    return is_boss and _reform_t > 0.0


func break_resist_stacks() -> int:
    return _break_resist


func break_reset_time_left() -> float:
    return _break_reset_t


func current_move_name() -> String:
    return str(_current_move.get("name", ""))


## 顺面蓄力重击（stage 1/2）命中时的唯一入口。判定用的是命中当帧，不是松手瞬间。
## 返回 result: normal / kill / broken / intercepted / poise；奖励只在这里认定，由 Player 每挥至多加一次。
func take_break_hit(amount: int, dir: int, knockback: float, face: int, stage: int) -> Dictionary:
    var out := {
        "result": "normal", "tier": break_tier(), "fire_gain": 0,
        "break_duration": 0.0, "poise_damage": 0.0, "poise_remaining": poise,
    }
    if dead:
        out["result"] = "dead"
        return out
    if stage < 1 or not is_break_window_open():
        take_damage(amount, dir, knockback, face)
        out["result"] = "dead" if dead else "normal"
        return out

    # 金框命中：普通伤害照常、只加普通命中的 1 祭品；破招本身不回灵媒、不额外给祭品。
    _last_hit_face = face
    hp -= amount
    _trigger_hit_flash()
    if not ai_frozen:
        _hit_recoil_x = float(dir) * 3.0
    GameState.add_offering(face, 1)
    if hp <= 0:
        _die(true, face)
        out["result"] = "kill"
        return out

    var tier := break_tier()
    if tier == "normal":
        _enter_breakdown(BREAK_DURATION_NORMAL)
        out["result"] = "broken"
        out["break_duration"] = BREAK_DURATION_NORMAL
        out["fire_gain"] = BREAK_FIRE_GAIN
    elif tier == "elite":
        var stack := _break_resist
        _break_resist = mini(_break_resist + 1, ELITE_BREAK_RESIST_CAP + 1)
        _break_reset_t = BREAK_RESET_TIME
        _cancel_attack()
        if stack < ELITE_BREAK_DURATIONS.size():
            var duration: float = ELITE_BREAK_DURATIONS[stack]
            var gain: int = ELITE_BREAK_FIRE_GAINS[stack]
            _enter_breakdown(duration)
            out["result"] = "broken"
            out["break_duration"] = duration
            out["fire_gain"] = gain
        else:
            # 抗性封顶：只取消这一次已亮框的招，不进破绽、不给资源，也不拖入硬直。
            _attack_cd = maxf(_attack_cd, ELITE_INTERCEPT_GRACE)
            out["result"] = "intercepted"
    else:
        var index := clampi(stage, 1, 2)
        var poise_damage: float = BOSS_POISE_DAMAGE[index]
        var before := poise
        poise = maxf(poise - poise_damage, 0.0)
        out["poise_damage"] = before - poise
        out["poise_remaining"] = poise
        if poise <= 0.0001:
            poise = 0.0
            _enter_breakdown(BOSS_BREAK_DURATION)
            out["result"] = "broken"
            out["break_duration"] = BOSS_BREAK_DURATION
            out["fire_gain"] = BREAK_FIRE_GAIN
        else:
            # 架势未破：仅截下当前金框招、削架势；不进入破绽，不算破招成功资源。
            _cancel_attack()
            _attack_cd = maxf(_attack_cd, BOSS_STANCE_RECOIL_GRACE)
            out["result"] = "poise"
    queue_redraw()
    return out


func _enter_breakdown(duration: float) -> void:
    _cancel_attack()
    _stagger_t = 0.0
    velocity.x = 0.0
    _breakdown_t = maxf(_breakdown_t, duration)
    queue_redraw()


func _finish_breakdown() -> void:
    _breakdown_t = 0.0
    _attack_cd = maxf(_attack_cd, BREAK_RECOVERY_GRACE)
    if is_boss:
        # Boss 破绽只是窗口；起身后统一进入短暂重整，架势回满且只出无标签的快招。
        poise = poise_max
        _reform_t = BOSS_REFORM_TIME
        _stagger_t = 0.0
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
    if dead:
        return
    # Boss 的破招硬直和重整是受保护的：通用眩晕不能把破绽续成长控。
    if is_boss and (_breakdown_t > 0.0 or _reform_t > 0.0):
        return
    _stagger_t = maxf(_stagger_t, seconds)
    _cancel_attack()
    velocity.x = 0.0


func is_dead() -> bool:
    return dead


static func _get_break_font() -> Font:
    if _break_font == null:
        _break_font = SystemFont.new()
        _break_font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
    return _break_font


func _draw() -> void:
    draw_rect(Rect2(-10, 16, 20, 3), Color(0.0, 0.0, 0.0, 0.35))
    var gold_open := is_break_window_open()
    var tagged_windup := _windup > 0.0 and _break_tail > 0.0
    var broken := _breakdown_t > 0.0
    var reforming := is_reforming()
    var hit_flashing := is_hit_flashing()
    var rx := 0.0 if ai_frozen else roundf(_hit_recoil_x)
    var _gold_pulse := 0.5 + 0.5 * sin(_windup * 70.0)
    var _breakdown_pulse := 0.5 + 0.5 * sin(_breakdown_t * 42.0)
    var body := Color(0.38, 0.33, 0.48) if ranged else Color(0.36, 0.34, 0.33)
    if hit_flashing:
        body = Color(1.0, 1.0, 1.0)
    elif ai_frozen:
        body = Color(0.35, 0.54, 0.62) if ranged else Color(0.36, 0.52, 0.56)
    elif broken:
        var break_pulse := 0.5 + 0.5 * sin(_breakdown_t * 42.0)
        body = Color(1.0, 0.83 + 0.10 * break_pulse, 0.46 + 0.20 * break_pulse)
    elif reforming:
        body = Color(0.40, 0.49, 0.57)
    elif _windup >= 0.0:
        var pulse := 0.5 + 0.5 * sin(_windup * 70.0)
        if gold_open:
            # 可破招金框：由暗金蓄势突然亮成金白。
            body = Color(1.0, 0.78 + 0.16 * pulse, 0.25 + 0.30 * pulse)
        elif tagged_windup:
            # 已有「可破招」标签但还没到窗口：暗金蓄势，不是可打断状态。
            body = Color(0.64, 0.42, 0.22).lerp(Color(0.90, 0.67, 0.28), 0.35 + 0.30 * pulse)
        elif ranged:
            body = Color(0.55 + 0.20 * pulse, 0.35 + 0.30 * pulse, 0.78 + 0.15 * pulse)
        else:
            body = Color(0.85 + 0.15 * pulse, 0.22 + 0.55 * pulse, 0.18 + 0.35 * pulse)
    elif _stagger_t > 0.0 or _hitstun_t > 0.0:
        body = Color(0.50, 0.47, 0.42) if not ranged else Color(0.46, 0.42, 0.52)
    draw_rect(Rect2(-6.0 + rx, -14.0, 12.0, 28.0), body)
    draw_circle(Vector2(rx, -18.0), 6.0, Color.WHITE if hit_flashing else body.lightened(0.12))
    if ranged:
        # 兜帽 + 法杖（受击 2 帧纯白闪期间整副剪影纯白）
        var hood_col := Color.WHITE if hit_flashing else body.darkened(0.22)
        var staff_col := Color.WHITE if hit_flashing else Color(0.55, 0.45, 0.62)
        var tip_col := Color.WHITE if hit_flashing else Color(0.88, 0.62, 0.90)
        draw_colored_polygon(PackedVector2Array([
            Vector2(-7.0 + rx, -18.0), Vector2(rx, -27.0), Vector2(7.0 + rx, -18.0),
        ]), hood_col)
        draw_line(Vector2(facing * 9.0 + rx, -14.0), Vector2(facing * 9.0 + rx, 14.0), staff_col, 2.0)
        draw_circle(Vector2(facing * 9.0 + rx, -15.0), 2.5, tip_col)
    if not hit_flashing:
        draw_rect(Rect2(facing * 2 - 3 + rx, -20, 2, 2), Color(1.0, 0.85, 0.4))
    if elite:
        var trim := Color.WHITE if hit_flashing else Color(0.95, 0.76, 0.34, 0.92)
        draw_rect(Rect2(-7.0 + rx, -15.0, 14.0, 30.0), Color.WHITE if hit_flashing else Color(0.95, 0.76, 0.34, 0.50), false, 1.0)
        draw_rect(Rect2(-8.0 + rx, -30.0, 16.0, 2.0), trim)
        draw_rect(Rect2(-8.0 + rx, -33.0, 2.0, 3.0), trim)
        draw_rect(Rect2(-1.0 + rx, -35.0, 2.0, 5.0), trim)
        draw_rect(Rect2(6.0 + rx, -33.0, 2.0, 3.0), trim)

    var gold := Color(1.0, 0.86, 0.30)
    if gold_open or broken:
        # 清楚的金色外框：亮起即表示可以被顺面重击破招（破绽则提示可安全追打）。
        var frame_pulse := _breakdown_pulse if broken else _gold_pulse
        draw_rect(Rect2(-13, -31, 26, 49), Color(gold.r, gold.g, gold.b, 0.22 * frame_pulse), false, 4.0)
        draw_rect(Rect2(-13, -31, 26, 49), gold, false, 2.0)

    if _windup >= 0.0:
        var warn := Color(1.0, 0.42, 0.30, 0.9)
        if gold_open:
            warn = gold
        elif tagged_windup:
            warn = Color(1.0, 0.68, 0.28, 0.9)
        var parry_alert := is_parry_alert_active()
        var bang_base_y := -58.0 if is_boss else -46.0
        if gold_open:
            bang_base_y -= 12.0
        if parry_alert:
            # 进入可格挡/可弹刀前夕：高对比度底衬 + 亮白/赤金脉冲 `!` + 十字闪芒，清晰对齐弹刀/格挡按下时机
            var alert_pulse := 0.5 + 0.5 * sin(_windup * 95.0)
            var pop_k := clampf(_parry_alert_pop_t / PARRY_ALERT_POP_TIME, 0.0, 1.0)
            var rim_col := gold if gold_open else Color(1.0, 0.28, 0.20).lerp(Color(1.0, 0.96, 0.82), 0.45 + 0.55 * alert_pulse)
            var glyph_col := Color(1.0, 1.0, 0.96) if (pop_k > 0.25 or alert_pulse > 0.45) else rim_col
            var box_rect := Rect2(-5.0, bang_base_y - 11.0, 10.0, 15.0)
            draw_rect(box_rect, Color(0.05, 0.04, 0.06, 0.90))
            draw_rect(box_rect, rim_col, false, 1.0)
            draw_rect(Rect2(-1.5, bang_base_y - 9.0, 3.0, 7.0), glyph_col)
            draw_rect(Rect2(-1.5, bang_base_y - 0.5, 3.0, 2.5), glyph_col)
            var star_center := Vector2(0.0, bang_base_y - 4.0)
            var ray_outer := 8.0 + 6.0 * pop_k + 2.0 * alert_pulse
            var ray_alpha := clampf(0.45 + 0.55 * maxf(pop_k, alert_pulse), 0.0, 1.0)
            var ray_col := Color(1.0, 0.96, 0.84, ray_alpha) if not gold_open else Color(1.0, 0.92, 0.52, ray_alpha)
            draw_line(star_center + Vector2(-ray_outer, 0.0), star_center + Vector2(-5.5, 0.0), ray_col, 1.5)
            draw_line(star_center + Vector2(5.5, 0.0), star_center + Vector2(ray_outer, 0.0), ray_col, 1.5)
            if pop_k > 0.05:
                var diag := 5.0 + 4.0 * pop_k
                draw_line(star_center + Vector2(-diag, -diag), star_center + Vector2(-3.0, -3.0), ray_col, 1.0)
                draw_line(star_center + Vector2(3.0, -3.0), star_center + Vector2(diag, -diag), ray_col, 1.0)
                draw_line(star_center + Vector2(-diag, diag), star_center + Vector2(-3.0, 3.0), ray_col, 1.0)
                draw_line(star_center + Vector2(3.0, 3.0), star_center + Vector2(diag, diag), ray_col, 1.0)
        else:
            # 远早于弹刀窗的起手蓄势阶段：仅画低压暗框提示正在抬手，等闪光一亮即按格挡/弹刀
            draw_rect(Rect2(-3.0, bang_base_y - 9.0, 6.0, 12.0), Color(0.05, 0.04, 0.06, 0.55))
            draw_rect(Rect2(-1.0, bang_base_y - 8.0, 2.0, 6.0), Color(warn.r, warn.g, warn.b, 0.52))
            draw_rect(Rect2(-1.0, bang_base_y, 2.0, 2.0), Color(warn.r, warn.g, warn.b, 0.52))
        if _windup_kind == "melee":
            # 攻击范围指示，给玩家格挡 / 拼刀 / 闪避 / 抢金框的读条
            var span := attack_range + 14.0
            var arc_x := 6.0 if facing > 0 else -(span + 6.0)
            var arc_color := Color(warn.r, warn.g, warn.b, 0.55 + 0.30 * sin(_windup * 70.0))
            draw_rect(Rect2(arc_x, 14.0, span, 2.0), arc_color)
            if tagged_windup:
                # 可破招近战招的额外读条：暗金在蓄，金框一亮就是抢招点。
                draw_rect(Rect2(arc_x, 17.0, span, 1.0), Color(gold.r, gold.g, gold.b, 0.35 if not gold_open else 0.95))
        else:
            var beam_col := Color(gold.r, gold.g, gold.b, 0.70) if gold_open else Color(0.95, 0.55, 0.85, 0.55)
            if tagged_windup and not gold_open:
                beam_col = Color(0.95, 0.68, 0.40, 0.50)
            draw_line(Vector2(facing * 10.0, -12.0), Vector2(facing * 54.0, -8.0), beam_col, 2.0 if gold_open else 1.0)
            if tagged_windup:
                # 法杖顶端聚能圈：金框期亮起，提示远程抬手也有可抢窗口。
                var orb_pos := Vector2(facing * 10.0, -15.0)
                var charge_ratio := clampf(1.0 - _windup / maxf(_windup_total, 0.001), 0.0, 1.0)
                draw_arc(orb_pos, 4.0 + 4.0 * charge_ratio, 0.0, TAU, 18, Color(gold.r, gold.g, gold.b, 0.95 if gold_open else 0.48), 2.0 if gold_open else 1.0)
    elif is_striking():
        # 判定窗口：刀刃亮起
        var span2 := attack_range + 20.0
        var arc_x2 := 6.0 if facing > 0 else -(span2 + 6.0)
        draw_rect(Rect2(arc_x2, 12.0, span2, 3.0), Color(1.0, 0.62, 0.34, 0.85))

    var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
    draw_rect(Rect2(-12, -38, 24, 3), Color(0.0, 0.0, 0.0, 0.6))
    draw_rect(Rect2(-12, -38, 24.0 * ratio, 3), Color(0.93, 0.72, 0.32) if elite else Color(0.80, 0.30, 0.22))

    if is_boss:
        # 架势条：真正的Boss资源，只有金框蓄力重击会削；归零才破绽。
        var poise_ratio := clampf(poise / maxf(poise_max, 1.0), 0.0, 1.0)
        var poise_col := Color(0.56, 0.83, 0.94) if reforming else Color(0.98, 0.72, 0.28)
        draw_rect(Rect2(-13, -45, 26, 4), Color(0.0, 0.0, 0.0, 0.72))
        draw_rect(Rect2(-12, -44, 24.0 * poise_ratio, 2), poise_col)
        draw_string(_get_break_font(), Vector2(-42, -48), "架势 %.0f/%.0f" % [poise, poise_max], HORIZONTAL_ALIGNMENT_CENTER, 84, 8, poise_col)

    var label := ""
    var label_color := gold
    var label_y := -58.0 if is_boss else -48.0
    if broken:
        label = "破绽!"
        label_color = Color(1.0, 0.93, 0.56)
    elif gold_open:
        label = "可破招!"
    elif reforming:
        label = "重整 · 不可破"
        label_color = Color(0.67, 0.86, 0.96)
    if label != "":
        draw_string(_get_break_font(), Vector2(-52, label_y), label, HORIZONTAL_ALIGNMENT_CENTER, 104, 9, label_color)
