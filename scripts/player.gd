extends CharacterBody2D
class_name Player
## v0.2 主角：一具身体，两个面，一把力法杖（形如长柄斧）。
## 顺面：左键挥斧普攻；长按进入减速蓄力（一段、二段闪焰），松开按段数挥斧重击；右键/K 按住格挡；E 杖芒贯穿。
## 逆面：拆下两片刀刃成双刀；左键双刀普攻；长按瞬发闪焰并加速奔跑（拖尾），松开突刺并让下一次普攻强化；右键/K 瞬间弹刀；E 旋刃。
## 保留：偏执（每 2.5 秒 +1 层，上限 5，换面清空并内爆）、跳跃、冲刺。
## 拼刀：逆面重刀普攻的判定窗口与敌人普攻判定窗口重叠且彼此在武器范围内时触发。

signal died

enum Face { DEVOUT, DEFIANT }
enum State { NORMAL, ATTACK, BLOCK, PARRY, DASH, HURT, DEAD, CLIMB }

# —— 碰撞层编号（Godot 1-based layer number）——
const LAYER_SOLID_BIT := 1
const LAYER_ONEWAY_BIT := 2
const LAYER_LADDER_BIT := 3
const LAYER_PLAYER_BIT := 4
const LAYER_ENEMY_BIT := 5

# —— 共通 ——
## 跳跃手感（全部按 60Hz 固定物理帧设计）：
## 上升快、下落更快；顶点半重力悬停；按住 S/↓ 进一步加速下落并抬高终端速度。
const GRAVITY := 1600.0
const FALL_GRAVITY := 2560.0
const CORPSE_GRAVITY := 980.0
const JUMP_VELOCITY := -400.0
## 二段跳（默认基础能力）：比一段跳略短，下降途中可触发并重置一次顶点悬停。
const DOUBLE_JUMP_VELOCITY := -340.0
const MAX_AIR_JUMPS := 1
const DOUBLE_JUMP_FX_TIME := 0.22
## 单向薄平台下穿：仅临时关闭 layer 2 碰撞掩码，绝不穿进 layer 1 实心地面。
const DROP_THROUGH_TIME := 0.18
## 梯子攀爬：水平吸附梯子中心、重力归零、脱离后短暂防重复吸附。
const LADDER_CLIMB_SPEED := 104.0
const LADDER_REGRAB_COOLDOWN := 0.14
const PLAYER_HALF_HEIGHT := 17.0
const PLAYER_HALF_WIDTH := 7.0
## 松手时把仍向上的速度压到这个值，按住越久跳得越高。
const JUMP_CUT_VELOCITY := -170.0
const APEX_HANG_SPEED := 160.0
const APEX_HANG_GRAVITY_MULT := 0.5
const MAX_FALL_SPEED := 360.0
const FAST_FALL_MAX_SPEED := 560.0
const FAST_FALL_GRAVITY_MULT := 1.5
## 离开地面后仍可起跳的物理帧数：6 帧 = 0.1 秒。
const COYOTE_TICKS := 6
## 落地前提前按跳的缓冲帧数：8 帧 ≈ 0.133 秒。
const JUMP_BUFFER_TICKS := 8
## 普攻、冲刺、格挡/弹刀共用物理帧输入缓冲：7 帧 ≈ 0.117 秒（6~8 帧区间），消除切状态/收招吞键。
const ACTION_BUFFER_TICKS := 7
## 空中出刀微悬停（Air Stall）：每次滞空最多触发 2 次，防止无限滞空同时保证空中连砍不坠机。
const MAX_AIR_STALLS := 2
const AIR_STALL_TIME := 0.12
const AIR_STALL_GRAVITY_MULT := 0.20
const AIR_STALL_MAX_FALL := 36.0
## 空中下砸（Ground Slam）：空中 S/↓ + 空格垂直高速下砸，穿透 layer 2 薄板、止于 layer 1 实心地面并激发冲击波。
const GROUND_SLAM_SPEED := 680.0
const GROUND_SLAM_RADIUS := 56.0
const GROUND_SLAM_DAMAGE := 10.0
const GROUND_SLAM_STAGGER := 0.38
const GROUND_SLAM_KNOCKBACK := 135.0
const GROUND_SLAM_RECOVERY := 0.10
const GROUND_SLAM_FX_TIME := 0.26
## 实心台沿自动扒边翻越（Ledge Mantle）：仅针对 layer 1 实心台沿，差 1.5~14px 且上方净空充足时平滑翻越。
const LEDGE_MANTLE_MIN_HEIGHT := 1.5
const LEDGE_MANTLE_MAX_HEIGHT := 14.0
const LEDGE_MANTLE_TIME := 0.07
const IMPACT_PARTICLE_MAX := 36
const CORNER_CORRECTION_PX := 4
const CORNER_CEILING_NORMAL_Y := 0.7
## 让路后留一丝净空：贴边也算接触，纯整数位移会让角色仍卡在砖角侧面。
const CORNER_CLEARANCE_EPSILON := 0.01
## 坠落回拉后的恢复：短暂收住水平速度；若还按着方向，须先松开才重新获得移动，
## 防止一路按住方向时反复走回同一个坑。用整帧相位做可见闪烁。
const RESPAWN_RECOVERY_LOCK := 0.25
const RESPAWN_BLINK_PHASE_TICKS := 4
const _NO_TICK := -1000000
const MAX_HP := 100
const DEVOUT_SPEED := 120.0
const DEFIANT_SPEED := 150.0
const DASH_SPEED := 330.0
const DASH_TIME := 0.14
## Shift 冲刺无敌帧：覆盖整段冲刺并在收尾多留约 3~4 帧（60Hz）容错，避免落点瞬间被擦伤。
const DASH_IFRAME_EXTRA := 0.06
const DASH_IFRAME_TIME := DASH_TIME + DASH_IFRAME_EXTRA
const DASH_GHOST_INTERVAL := 0.032
const DASH_GHOST_LIFE := 0.16
const DASH_GHOST_MAX := 6
const DASH_COOLDOWN := 0.55
const SWITCH_COOLDOWN := 0.8
const OBSESSION_TICK := 2.5
const OBSESSION_MAX := 5
const HEAVY_HOLD_TIME := 0.30
const DEVOUT_CHARGE_MOVE_MULT := 0.72
const DEFIANT_CHARGE_MOVE_MULT := 1.14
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
const AXE_CHARGE_STAGE_1 := 0.26
const AXE_CHARGE_STAGE_2 := 0.68
const AXE_CHARGE_DAMAGE_MULT: Array[float] = [1.0, 1.3, 1.75]
const AXE_CHARGE_KNOCKBACK: Array[float] = [170.0, 205.0, 240.0]
const AXE_CHARGE_REACH_BONUS: Array[float] = [0.0, 3.0, 6.0]
## 顺面重击松手后的起手延迟；加上 AXE_WINDUP 才是命中时刻。
const HEAVY_RELEASE_LOCK := 0.04
## 空挥追加的收招锁定（三段递增）；命中敌人但未破招只吃原本的完整后摇。
const AXE_WHIFF_RECOVERY: Array[float] = [0.14, 0.18, 0.22]
const AXE_CHARGE_FLASH_TIME := 0.26
const AXE_CHARGE_MAX_FLASH_TIME := 0.36
const BEAM_SPEED := 480.0
const BEAM_RANGE := 176.0
const BEAM_DAMAGE := 18.0
const BEAM_STAGGER := 0.55
const BEAM_RECOIL_SPEED := 190.0
const BEAM_RECOIL_DECEL := 800.0
const BEAM_RECOIL_TIME := 0.20
const MUZZLE_FLASH_TIME := 0.12

# —— 逆面 ——
const BLADE_REACH := 36.0
const BLADE_DAMAGE := 7.0
const BLADE_DURATION := 0.16
const BLADE_ACTIVE := 0.09
const BLADE_CD := 0.20
const DUAL_HEAVY_REACH := 48.0
const DUAL_HEAVY_DAMAGE := 16.0
const DUAL_HEAVY_CD := 0.55
const DEFIANT_CHARGE_READY_TIME := 0.16
const DEFIANT_CHARGE_FLASH_TIME := 0.28
const DUAL_LUNGE_SPEED := 620.0
const DUAL_LUNGE_DISTANCE := 86.8
const DUAL_LUNGE_TIME := DUAL_LUNGE_DISTANCE / DUAL_LUNGE_SPEED
const EMPOWERED_BLADE_DAMAGE := 14.0
const EMPOWERED_BLADE_REACH := 52.0
const EMPOWERED_BLADE_DURATION := 0.22
const EMPOWERED_BLADE_ACTIVE := 0.14
const EMPOWERED_BLADE_CD := 0.30
const EMPOWERED_BLADE_KNOCKBACK := 165.0
const TRAIL_LIFE := 0.24
const TRAIL_MAX_POINTS := 16
## 逆面蓄力残影只用这一种不透明朱红，不做逐点渐隐或多色层叠。
const TRAIL_COLOR := Color(0.86, 0.32, 0.18, 1.0)
const TRAIL_TIP_HALF := 1.2
const TRAIL_BODY_HALF := 15.0
## 蓄力抖动按整拍取一组预设的整像素偏移：每拍必变、相邻拍不重复，但不会每帧重新掷数。
const CHARGE_SHAKE_Y_LIGHT := [-1, 1, 0, 1]
const CHARGE_SHAKE_Y_HEAVY := [1, -1, 1, 0, -1, 1, -1, 1]
const CHARGE_SHAKE_Y_FULL := [2, -1, 1, -2, 1, -1]
const PARRY_WINDOW := 0.18
const PARRY_RECOVERY := 0.34
const SPIN_RADIUS := 54.0
const SPIN_DAMAGE := 15.0
const SPIN_KNOCKBACK := 170.0
const SPIN_RECOIL_SPEED := 85.0
const SPIN_RECOIL_DECEL := 520.0
const SPIN_RECOIL_TIME := 0.12

# —— v0.4 局内成长道具（第一章发放；效果纯被动）——
const XIANGWU_RADIUS := 56.0
const XIANGWU_DAMAGE := 12.0
const XIANGWU_KNOCKBACK := 90.0
const XUEYONG_TIME := 3.0
const XUEYONG_RADIUS := 40.0
const XUEYONG_DAMAGE := 10.0
const XUEYONG_KNOCKBACK := 120.0
const FENGGUANG_CD := 3.0
const QIANGPAI_CD := 3.0
const DAICHANG_CD := 4.0
const DAICHANG_STACKS := 3
const DAICHANG_COST := 2
const TONGTAN_RADIUS_MULT := 1.4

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
var _dash_invuln := 0.0
var _dash_dodge_triggered := false
var _dash_dodge_flash_t := 0.0
var _dash_ghost_cd := 0.0
var _dash_ghosts: Array[Dictionary] = []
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
var _heavy_whiff_penalty := 0.0
var _beam_pending := -1.0
var _spin_t := 0.0
var _clash_lock := 0.0
var _parry_flash_t := 0.0
var _anim_t := 0.0
## 跳跃手感状态：_physics_tick 单调递增，其余窗口用整数 tick 记录，避免浮点计时误差。
var _physics_tick := 0
var _jump_pressed_tick := _NO_TICK
var _jump_pressed_airborne := false
var _attack_pressed_tick := _NO_TICK
var _dash_pressed_tick := _NO_TICK
var _guard_pressed_tick := _NO_TICK
var _coyote_until_tick := _NO_TICK
var _jump_arc_active := false
var _jump_cut_armed := false
var _air_jumps_left: int = MAX_AIR_JUMPS
var _air_stalls_left: int = MAX_AIR_STALLS
var _air_stall_t := 0.0
var _ground_slamming := false
var _slam_fx_t := 0.0
var _slam_fx_pos := Vector2.ZERO
var _mantling := false
var _mantle_elapsed := 0.0
var _mantle_from := Vector2.ZERO
var _mantle_to := Vector2.ZERO
var _mantle_dir := 1
var _mantle_count := 0
var _impact_particles: Array[Dictionary] = []
var _drop_through_timer := 0.0
var _ladder_regrab_cd := 0.0
var _ladder_area: Area2D = null
var _ladder_x := 0.0
var _ladder_top := 0.0
var _ladder_bottom := 0.0
var _double_jump_fx_t := 0.0
var _double_jump_fx_pos := Vector2.ZERO
var _respawn_blink_until_tick := _NO_TICK
var _respawn_recovery_lock := 0.0
var _respawn_wait_for_move_release := false
var _charging := false
var _charge_time := 0.0
var _charge_stage := 0
var _charge_flash_t := 0.0
var _charge_flash_max := AXE_CHARGE_FLASH_TIME
var _charge_flash_stage := 0
var _charge_flash_color := Color(1.0, 0.86, 0.46)
var _heavy_stage := 0
var _attack_empowered := false
var _empowered_light := false
var _empowered_shake_done := false
var _lunge_left := 0.0
var _recoil_t := 0.0
var _recoil_max := 0.16
var _spin_shock_t := 0.0
var _muzzle_t := 0.0
var _jitter := Vector2.ZERO
var _trail_points: Array[Vector2] = []
var _trail_ages: Array[float] = []
var _xiangwu_ready := false
var _xiangwu_pending := false
var _xueyong_t := 0.0
var _xueyong_pending := false
var _light_extras_done := false
var _fenguang_cd := 0.0
var _beam_cast_serial := 0
var _beam_cast_id := 0
var _beam_hit_ids: Dictionary = {}
var _qiangpai_cd := 0.0
var _daichang_cd := 0.0
var _hero_anim := HeroAnim.new()


func _ready() -> void:
    add_to_group("player")
    # layer 1=实心固体，layer 2=单向薄平台，layer 3=梯子触发区，layer 4=玩家，layer 5=敌人。
    collision_layer = 1 << (LAYER_PLAYER_BIT - 1)
    collision_mask = (1 << (LAYER_SOLID_BIT - 1)) | (1 << (LAYER_ONEWAY_BIT - 1))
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


func air_jumps_left() -> int:
    return _air_jumps_left


func air_stalls_left() -> int:
    return _air_stalls_left


func is_air_stalling() -> bool:
    return _air_stall_t > 0.0


func is_ground_slamming() -> bool:
    return _ground_slamming


func ground_slam_fx_active() -> bool:
    return _slam_fx_t > 0.0


func is_mantling() -> bool:
    return _mantling


func ledge_mantle_count() -> int:
    return _mantle_count


func impact_particle_count() -> int:
    return _impact_particles.size()


func is_in_attack_recovery() -> bool:
    if state != State.ATTACK or _ground_slamming:
        return false
    if _heavy_whiff_penalty > 0.0:
        return false
    match _attack_kind:
        "axe_light", "axe":
            return _axe_pending <= 0.0
        "blade":
            return _active_t <= 0.0
        "dual_heavy":
            return _active_t <= 0.0 and _lunge_left <= 0.0
        "beam":
            return _beam_pending <= 0.0
        "spin":
            return _active_t <= 0.0
        "ground_slam_land":
            return true
        _:
            return false


func is_climbing() -> bool:
    return state == State.CLIMB


func is_dropping_through() -> bool:
    return _drop_through_timer > 0.0


func double_jump_fx_active() -> bool:
    return _double_jump_fx_t > 0.0


func is_dash_invulnerable() -> bool:
    return state != State.DEAD and (state == State.DASH or _dash_invuln > 0.0)


func dash_invuln_remaining() -> float:
    if state == State.DEAD:
        return 0.0
    return maxf(_dash_invuln, _state_timer if state == State.DASH else 0.0)


func is_invulnerable() -> bool:
    return state != State.DEAD and (_invuln > 0.0 or _dash_invuln > 0.0 or state == State.DASH)


func dash_ghost_count() -> int:
    return _dash_ghosts.size()


func current_anim_clip() -> StringName:
    return _hero_anim.body_clip


func current_weapon_set() -> StringName:
    return _hero_anim.weapon_set


func current_weapon_clip() -> StringName:
    return _hero_anim.weapon_clip


func current_anim_frame() -> int:
    return _hero_anim.body_frame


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


func is_charging() -> bool:
    return _charging


func charge_stage() -> int:
    return _charge_stage if _charging else 0


func charge_progress() -> float:
    ## HUD 蓄力条进度：顺面从 0 蓄到二段；逆面瞬间完成，只做一次跃满。
    if not _charging:
        return 0.0
    if face == Face.DEVOUT:
        return clampf(_charge_time / AXE_CHARGE_STAGE_2, 0.0, 1.0)
    return clampf(_charge_time / DEFIANT_CHARGE_READY_TIME, 0.0, 1.0)


func charge_flash_strength() -> float:
    return clampf(_charge_flash_t / maxf(_charge_flash_max, 0.001), 0.0, 1.0)


func charge_jitter() -> Vector2:
    ## 蓄力时整副身体与武器的受迫抖动：每拍保持同一整像素偏移，约 8/9/10 Hz。
    ## 初段 1px 小幅瑟缩，一段偶尔 2px 并加入纵向顿挫，二段稳定在 2px 的最大幅度。
    if not _charging:
        return Vector2.ZERO
    var stage := clampi(_charge_stage, 0, 2)
    var beat := int(floorf(_anim_t * (8.0 + float(stage))))
    var side := 1.0 if beat % 2 == 0 else -1.0
    if stage <= 0:
        return Vector2(side, float(CHARGE_SHAKE_Y_LIGHT[beat % CHARGE_SHAKE_Y_LIGHT.size()]))
    if stage == 1:
        var x_heavy := 1.0 if beat % 3 == 0 else 0.0
        return Vector2(side * (1.0 + x_heavy), float(CHARGE_SHAKE_Y_HEAVY[beat % CHARGE_SHAKE_Y_HEAVY.size()]))
    return Vector2(side * 2.0, float(CHARGE_SHAKE_Y_FULL[beat % CHARGE_SHAKE_Y_FULL.size()]))


func empowered_light_ready() -> bool:
    return _empowered_light


func is_empowered_attack() -> bool:
    return _attack_empowered


func reset_for_room(pos: Vector2, invuln_time: float = 0.8) -> void:
    ## 第一章切房：清掉上一间残留的招式/位移/连段状态，保留生命、偏执层数与局内道具。
    position = pos
    velocity = Vector2.ZERO
    state = State.NORMAL
    _state_timer = 0.0
    _heavy_whiff_penalty = 0.0
    _axe_pending = -1.0
    _beam_pending = -1.0
    _cancel_charge()
    _attack_kind = ""
    _active_t = 0.0
    _attack_cd = 0.0
    _heavy_cd = 0.0
    _swing_t = 0.0
    _burst_t = 0.0
    _spin_t = 0.0
    _clash_lock = 0.0
    _empowered_light = false
    _attack_empowered = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _hold_armed = false
    _hold_consumed = false
    _hold_time = 0.0
    _trail_points.clear()
    _trail_ages.clear()
    _light_extras_done = false
    _xiangwu_pending = false
    _xueyong_pending = false
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _attack_pressed_tick = _NO_TICK
    _dash_pressed_tick = _NO_TICK
    _guard_pressed_tick = _NO_TICK
    _coyote_until_tick = _NO_TICK
    _jump_arc_active = false
    _jump_cut_armed = false
    _air_jumps_left = MAX_AIR_JUMPS
    _air_stalls_left = MAX_AIR_STALLS
    _air_stall_t = 0.0
    _ground_slamming = false
    _slam_fx_t = 0.0
    _mantling = false
    _mantle_elapsed = 0.0
    _impact_particles.clear()
    _drop_through_timer = 0.0
    _ladder_regrab_cd = 0.0
    _ladder_area = null
    _double_jump_fx_t = 0.0
    set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    _respawn_blink_until_tick = _NO_TICK
    _respawn_recovery_lock = 0.0
    _respawn_wait_for_move_release = false
    _dash_invuln = 0.0
    _dash_dodge_triggered = false
    _dash_dodge_flash_t = 0.0
    _dash_ghost_cd = 0.0
    _dash_ghosts.clear()
    _invuln = invuln_time
    _hero_anim.reset(face == Face.DEVOUT)


func _record_ground_contact() -> void:
    ## 每次落地/站立后刷新土狼窗口、二段跳次数与空中挥刀悬停次数：接下来 6 个离地物理帧内仍可地面起跳。
    if is_on_floor() and velocity.y >= -0.01:
        _jump_arc_active = false
        _jump_cut_armed = false
        _air_jumps_left = MAX_AIR_JUMPS
        _air_stalls_left = MAX_AIR_STALLS
        _air_stall_t = 0.0
        _coyote_until_tick = _physics_tick + COYOTE_TICKS


func _has_buffered_jump() -> bool:
    return _jump_pressed_tick != _NO_TICK and _physics_tick - _jump_pressed_tick <= JUMP_BUFFER_TICKS


func _has_buffered_dash() -> bool:
    return _dash_pressed_tick != _NO_TICK and _physics_tick - _dash_pressed_tick <= ACTION_BUFFER_TICKS


func _has_buffered_guard() -> bool:
    return _guard_pressed_tick != _NO_TICK and _physics_tick - _guard_pressed_tick <= ACTION_BUFFER_TICKS


func _has_buffered_attack() -> bool:
    return _attack_pressed_tick != _NO_TICK and _physics_tick - _attack_pressed_tick <= ACTION_BUFFER_TICKS


func _can_start_jump() -> bool:
    return is_on_floor() or _physics_tick <= _coyote_until_tick


func _can_double_jump() -> bool:
    ## 仅在真正离开地面且超过土狼窗口后才允许二段跳，避免土狼时间误扣二段跳次数。
    return not is_on_floor() and _physics_tick > _coyote_until_tick and _air_jumps_left > 0


func _start_jump() -> void:
    ## 真实按键仍按住 → 全速起跳；已松手的落地缓冲 → 直接短跳，不吞键也不白送满跳。
    var held := Input.is_action_pressed("jump")
    velocity.y = JUMP_VELOCITY if held else JUMP_CUT_VELOCITY
    _jump_arc_active = true
    _jump_cut_armed = held
    _air_stall_t = 0.0
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _coyote_until_tick = _NO_TICK


func _start_double_jump() -> void:
    ## 二段跳：消耗一次空中跳跃，下降途中亦可触发，并重置一次顶点滞空。
    var held := Input.is_action_pressed("jump")
    _air_jumps_left = maxi(_air_jumps_left - 1, 0)
    velocity.y = DOUBLE_JUMP_VELOCITY if held else maxf(DOUBLE_JUMP_VELOCITY, JUMP_CUT_VELOCITY)
    _jump_arc_active = true
    _jump_cut_armed = held
    _air_stall_t = 0.0
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _coyote_until_tick = _NO_TICK
    _double_jump_fx_pos = global_position + Vector2(0.0, PLAYER_HALF_HEIGHT)
    _double_jump_fx_t = DOUBLE_JUMP_FX_TIME
    Sfx.play("dash", -17.0, 1.35)


func _start_drop_through() -> void:
    ## 单向薄平台下穿：只临时关闭 layer 2（薄平台），layer 1 实心地面与边界墙始终有效。
    _drop_through_timer = DROP_THROUGH_TIME
    set_collision_mask_value(LAYER_ONEWAY_BIT, false)
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _coyote_until_tick = _NO_TICK
    _jump_arc_active = false
    _jump_cut_armed = false
    velocity.y = maxf(velocity.y, 48.0)


func _try_consume_jump_input() -> bool:
    if not _has_buffered_jump():
        return false
    if Input.is_action_pressed("move_down"):
        if is_on_floor() and _is_standing_on_oneway():
            _start_drop_through()
            return true
        elif not is_on_floor() and _jump_pressed_airborne:
            _start_ground_slam()
            return true
    if _can_start_jump():
        _start_jump()
        return true
    if _can_double_jump():
        _start_double_jump()
        return true
    return false


func _try_trigger_air_stall() -> void:
    ## 空中出刀微悬停：清零当前下坠初速并短暂压低重力，每次滞空限触发 MAX_AIR_STALLS 次。
    if is_on_floor() or _air_stalls_left <= 0:
        return
    _air_stalls_left -= 1
    _air_stall_t = AIR_STALL_TIME
    if velocity.y > 0.0:
        velocity.y = 0.0
    elif velocity.y < -120.0:
        velocity.y *= 0.45


func _start_ground_slam() -> void:
    ## 空中下砸：穿透 layer 2 薄板垂直高速坠落，直至命中 layer 1 实心地面爆发冲击波。
    _cancel_charge()
    _hold_armed = false
    _cancel_jump_state()
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _air_stall_t = 0.0
    _mantling = false
    _ground_slamming = true
    _attack_kind = "ground_slam"
    _state_timer = 2.0
    _active_t = 0.0
    _axe_pending = -1.0
    _beam_pending = -1.0
    _lunge_left = 0.0
    _recoil_t = 0.0
    state = State.ATTACK
    set_collision_mask_value(LAYER_ONEWAY_BIT, false)
    velocity = Vector2(0.0, GROUND_SLAM_SPEED)
    Sfx.play("dash", -11.0, 0.72)


func _complete_ground_slam() -> void:
    _ground_slamming = false
    if _drop_through_timer <= 0.0 and state != State.CLIMB:
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    velocity = Vector2.ZERO
    _attack_kind = "ground_slam_land"
    _state_timer = GROUND_SLAM_RECOVERY
    var impact_pos := global_position + Vector2(0.0, PLAYER_HALF_HEIGHT)
    _slam_fx_pos = impact_pos
    _slam_fx_t = GROUND_SLAM_FX_TIME
    _spawn_slam_dust(impact_pos)
    var hits := 0
    var kills := 0
    var dmg := _scaled_damage(GROUND_SLAM_DAMAGE)
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null or (node.has_method("is_dead") and node.is_dead()):
            continue
        var enemy_pos := enemy.global_position
        var diff := enemy_pos - global_position
        if absf(diff.x) > GROUND_SLAM_RADIUS or absf(diff.y) > 34.0:
            continue
        var push_dir := 1 if diff.x > 0.0 else (-1 if diff.x < 0.0 else facing)
        if node.has_method("take_damage"):
            node.take_damage(dmg, push_dir, GROUND_SLAM_KNOCKBACK, face)
            hits += 1
        var killed: bool = not is_instance_valid(node) or (node.has_method("is_dead") and bool(node.is_dead()))
        if killed:
            kills += 1
        elif node.has_method("stagger"):
            node.stagger(GROUND_SLAM_STAGGER)
        _spawn_impact_particles(enemy_pos, Vector2(float(push_dir), -0.45), 9 if killed else 5, Color(1.0, 0.86, 0.54))
    Sfx.play("slam", -5.0, 1.04)
    if kills > 0:
        _hit_feedback(0.078, 5.6, Vector2(0.0, 1.0), 0.20)
        Juice.ui_shake(3.8, 0.20)
    elif hits > 0:
        _hit_feedback(Juice.HITSTOP_MEDIUM, 4.8, Vector2(0.0, 1.0), 0.18)
        Juice.ui_shake(3.2, 0.18)
    else:
        Juice.directional_shake(Vector2(0.0, 1.0), 3.8, 0.15)
        Juice.ui_shake(2.2, 0.14)


func _is_standing_on_oneway() -> bool:
    if not is_on_floor() or not is_inside_tree():
        return false
    var world := get_world_2d()
    if world == null:
        return false
    var space := world.direct_space_state
    var box := RectangleShape2D.new()
    box.size = Vector2(PLAYER_HALF_WIDTH * 1.8, 3.0)
    var probe := PhysicsShapeQueryParameters2D.new()
    probe.shape = box
    probe.transform = Transform2D(0.0, global_position + Vector2(0.0, PLAYER_HALF_HEIGHT + 1.5))
    probe.collide_with_bodies = true
    probe.collide_with_areas = false
    probe.exclude = [get_rid()]
    probe.collision_mask = 1 << (LAYER_SOLID_BIT - 1)
    if not space.intersect_shape(probe, 1).is_empty():
        return false
    probe.collision_mask = 1 << (LAYER_ONEWAY_BIT - 1)
    return not space.intersect_shape(probe, 1).is_empty()


func _find_overlapping_ladder(extra_bottom: float = 0.0) -> Area2D:
    if not is_inside_tree():
        return null
    var world := get_world_2d()
    if world == null:
        return null
    var space := world.direct_space_state
    var box := RectangleShape2D.new()
    box.size = Vector2(PLAYER_HALF_WIDTH * 2.0, PLAYER_HALF_HEIGHT * 2.0 + extra_bottom)
    var query := PhysicsShapeQueryParameters2D.new()
    query.shape = box
    query.transform = Transform2D(0.0, global_position + Vector2(0.0, extra_bottom * 0.5))
    query.collision_mask = 1 << (LAYER_LADDER_BIT - 1)
    query.collide_with_areas = true
    query.collide_with_bodies = false
    var hits := space.intersect_shape(query, 8)
    var best: Area2D = null
    var best_dx := INF
    for hit in hits:
        var area := hit.get("collider") as Area2D
        if area == null or not is_instance_valid(area):
            continue
        var bounds := _ladder_bounds(area)
        var dx := absf(float(bounds["x"]) - global_position.x)
        if dx < best_dx:
            best_dx = dx
            best = area
    return best


func _ladder_bounds(area: Area2D) -> Dictionary:
    if area.has_meta("ladder_x") and area.has_meta("ladder_top") and area.has_meta("ladder_bottom"):
        return {
            "x": float(area.get_meta("ladder_x")),
            "top": float(area.get_meta("ladder_top")),
            "bottom": float(area.get_meta("ladder_bottom")),
        }
    var center_x := area.global_position.x
    var top_y := area.global_position.y - 24.0
    var bottom_y := area.global_position.y + 24.0
    for child in area.get_children():
        if child is CollisionShape2D:
            var col := child as CollisionShape2D
            if col.shape is RectangleShape2D:
                var rect_shape := col.shape as RectangleShape2D
                var center := col.global_position
                center_x = center.x
                top_y = center.y - rect_shape.size.y * 0.5
                bottom_y = center.y + rect_shape.size.y * 0.5
                break
    return {"x": center_x, "top": top_y, "bottom": bottom_y}


func _enter_ladder(area: Area2D, bounds: Dictionary, from_top: bool) -> void:
    _cancel_charge()
    _hold_armed = false
    _cancel_jump_state()
    _jump_pressed_tick = _NO_TICK
    _drop_through_timer = 0.0
    _ladder_area = area
    _ladder_x = float(bounds["x"])
    _ladder_top = float(bounds["top"])
    _ladder_bottom = float(bounds["bottom"])
    _air_jumps_left = MAX_AIR_JUMPS
    _air_stalls_left = MAX_AIR_STALLS
    _air_stall_t = 0.0
    _ground_slamming = false
    _mantling = false
    state = State.CLIMB
    velocity = Vector2.ZERO
    global_position.x = _ladder_x
    if from_top:
        global_position.y = _ladder_top - PLAYER_HALF_HEIGHT + 4.0
    # 攀爬期间关闭 layer 2 单向平台碰撞，确保穿过梯顶齐平平台时上下顺畅不卡脚。
    set_collision_mask_value(LAYER_ONEWAY_BIT, false)


func _exit_ladder(with_regrab_cd: bool = true) -> void:
    if state == State.CLIMB:
        state = State.NORMAL
    _ladder_area = null
    if _drop_through_timer <= 0.0:
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    if with_regrab_cd:
        _ladder_regrab_cd = maxf(_ladder_regrab_cd, LADDER_REGRAB_COOLDOWN)


func _try_grab_ladder() -> bool:
    if _ladder_regrab_cd > 0.0 or _respawn_recovery_lock > 0.0 or _respawn_wait_for_move_release:
        return false
    var up_held := Input.is_action_pressed("move_up")
    var down_held := Input.is_action_pressed("move_down")
    var feet_y := global_position.y + PLAYER_HALF_HEIGHT
    if up_held and not down_held:
        var area := _find_overlapping_ladder(0.0)
        if area != null:
            var bounds := _ladder_bounds(area)
            # 已经站在梯顶齐平平台之上时，按住上键不重新吸进攀爬态，防止顶沿抖动。
            if feet_y > float(bounds["top"]) + 2.0:
                _enter_ladder(area, bounds, false)
                return true
    elif down_held and not up_held and is_on_floor() and not Input.is_action_pressed("jump"):
        var area_below := _find_overlapping_ladder(6.0)
        if area_below != null:
            var bounds_below := _ladder_bounds(area_below)
            if absf(feet_y - float(bounds_below["top"])) <= 6.0:
                _enter_ladder(area_below, bounds_below, true)
                return true
    return false


func _process_climb(delta: float) -> bool:
    ## 返回 true 表示本帧仍停留在攀爬态（已处理完毕）；返回 false 表示已脱离梯子继续走常规流程。
    if _ladder_area == null or not is_instance_valid(_ladder_area):
        _exit_ladder(true)
        return false

    # 战斗与机动防黏连：跳跃、攻击、格挡/弹刀、技能、冲刺、换面、交互立即脱离梯子。
    if Input.is_action_just_pressed("jump"):
        var drop_only := Input.is_action_pressed("move_down")
        _exit_ladder(true)
        _jump_pressed_tick = _NO_TICK
        if not drop_only:
            var dir := Input.get_axis("move_left", "move_right")
            if absf(dir) > 0.01:
                facing = int(signf(dir))
                var speed := (DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED) * GameState.move_speed_mult()
                velocity.x = dir * speed
            _start_jump()
        else:
            _start_drop_through()
        return false
    if _has_buffered_dash() and _dash_charges > 0:
        _exit_ladder(true)
        _start_dash()
        return false
    if Input.is_action_just_pressed("switch_face") and _switch_cd <= 0.0:
        _exit_ladder(true)
        _switch_face()
        return false
    if Input.is_action_just_pressed("skill") and _skill_cd <= 0.0:
        _exit_ladder(true)
        _start_skill()
        return false
    if _has_buffered_guard():
        _exit_ladder(true)
        if face == Face.DEVOUT:
            _start_block()
        else:
            _start_parry()
        return false
    if _has_buffered_attack() and _attack_cd <= 0.0:
        _exit_ladder(true)
        _start_light()
        if Input.is_action_pressed("attack"):
            _hold_armed = true
            _hold_time = 0.0
            _hold_consumed = false
        return false
    if Input.is_action_just_pressed("interact"):
        _exit_ladder(true)
        return false

    var hdir := Input.get_axis("move_left", "move_right")
    if absf(hdir) > 0.01:
        facing = int(signf(hdir))
    var vdir := Input.get_axis("move_up", "move_down")
    global_position.x = _ladder_x
    velocity = Vector2(0.0, vdir * LADDER_CLIMB_SPEED)
    move_and_slide()
    var feet_y := global_position.y + PLAYER_HALF_HEIGHT
    if vdir < 0.0 and feet_y <= _ladder_top + 1.5:
        # 爬到梯子顶端：自动对齐站上齐平平台，轻压贴地使本帧 is_on_floor 即刻生效，不抖动。
        global_position.y = _ladder_top - PLAYER_HALF_HEIGHT
        _exit_ladder(true)
        velocity = Vector2(0.0, 24.0)
        move_and_slide()
        if is_on_floor():
            velocity.y = 0.0
        _air_jumps_left = MAX_AIR_JUMPS
        _coyote_until_tick = _physics_tick + COYOTE_TICKS
        _record_ground_contact()
        _age_trail(delta)
        _jitter = Vector2.ZERO
        _update_hero_anim(delta)
        queue_redraw()
        return true
    if vdir > 0.0 and (is_on_floor() or feet_y >= _ladder_bottom + 2.0):
        _exit_ladder(true)
        _record_ground_contact()
        _age_trail(delta)
        _jitter = Vector2.ZERO
        _update_hero_anim(delta)
        queue_redraw()
        return true
    _age_trail(delta)
    _jitter = Vector2.ZERO
    _update_hero_anim(delta)
    queue_redraw()
    return true


func _cancel_jump_state() -> void:
    _jump_arc_active = false
    _jump_cut_armed = false
    _coyote_until_tick = _NO_TICK


func _apply_air_gravity(delta: float) -> void:
    ## 上升重力较小、下落重力较大；主动跳的顶点附近重力减半形成悬停；空中挥刀微悬停期间短暂压低重力。
    if is_on_floor():
        return
    # 松手先切断上升，再计算这一帧重力；已松手的短跳不再进入顶点悬停，避免变成漂浮跳。
    if _jump_cut_armed and not Input.is_action_pressed("jump"):
        _jump_cut_armed = false
        if velocity.y < JUMP_CUT_VELOCITY:
            velocity.y = JUMP_CUT_VELOCITY
    var down_held := Input.is_action_pressed("move_down")
    var gravity := GRAVITY if velocity.y < 0.0 else FALL_GRAVITY
    var max_fall := MAX_FALL_SPEED
    if _air_stall_t > 0.0:
        _air_stall_t = maxf(_air_stall_t - delta, 0.0)
        gravity *= AIR_STALL_GRAVITY_MULT
        max_fall = minf(max_fall, AIR_STALL_MAX_FALL)
    else:
        # 只有仍然按住跳键的自然上升弧才在顶点减半重力；主动取消的上升弧不享受悬停。
        if _jump_arc_active and _jump_cut_armed and not down_held and absf(velocity.y) < APEX_HANG_SPEED:
            gravity *= APEX_HANG_GRAVITY_MULT
        if down_held:
            max_fall = FAST_FALL_MAX_SPEED
            if velocity.y >= 0.0:
                gravity = FALL_GRAVITY * FAST_FALL_GRAVITY_MULT
    velocity.y = minf(velocity.y + gravity * delta, max_fall)


func _try_ledge_mantle() -> bool:
    ## 实心台沿自动扒边翻越：仅检测 layer 1 实心平台侧沿，脚部差台面 1.5~14px 且上方净空充足时自动平滑翻越。
    if state != State.NORMAL or _mantling or _ground_slamming or is_on_floor() or _drop_through_timer > 0.0:
        return false
    if _respawn_recovery_lock > 0.0 or _respawn_wait_for_move_release or not is_inside_tree():
        return false
    if velocity.y < -180.0:
        return false
    if Input.is_action_pressed("move_up") and _find_overlapping_ladder(0.0) != null:
        return false
    var dir := Input.get_axis("move_left", "move_right")
    if absf(dir) <= 0.1:
        return false
    var move_side := int(signf(dir))
    var world := get_world_2d()
    if world == null:
        return false
    var space := world.direct_space_state
    var solid_mask := 1 << (LAYER_SOLID_BIT - 1)
    var feet_y := global_position.y + PLAYER_HALF_HEIGHT

    # 1. 在角色小腿/脚部前方 5px 内探测 layer 1 实心侧壁（严格排除 layer 2 单向薄板）
    var wall_hit: Dictionary = {}
    for sample_dy: float in [1.5, 7.0, 13.0]:
        var ray := PhysicsRayQueryParameters2D.create(
            Vector2(global_position.x, feet_y - sample_dy),
            Vector2(global_position.x + float(move_side) * (PLAYER_HALF_WIDTH + 5.0), feet_y - sample_dy),
            solid_mask,
            [get_rid()]
        )
        var hit := space.intersect_ray(ray)
        if not hit.is_empty() and (hit["normal"] as Vector2).x * float(move_side) < -0.7:
            wall_hit = hit
            break
    if wall_hit.is_empty():
        return false
    var wall_x := float((wall_hit["position"] as Vector2).x)

    # 2. 在台沿内侧 4px 向下射线测量台面顶高；hit_from_inside=true 可直接排除高于 14px 的高墙
    var probe_x := wall_x + float(move_side) * 4.0
    var top_ray := PhysicsRayQueryParameters2D.create(
        Vector2(probe_x, feet_y - LEDGE_MANTLE_MAX_HEIGHT - 3.0),
        Vector2(probe_x, feet_y + 1.0),
        solid_mask,
        [get_rid()]
    )
    top_ray.hit_from_inside = true
    var top_hit := space.intersect_ray(top_ray)
    if top_hit.is_empty() or (top_hit["normal"] as Vector2).y > -0.7:
        return false
    var ledge_top_y := float((top_hit["position"] as Vector2).y)
    var step_up := feet_y - ledge_top_y
    if step_up < LEDGE_MANTLE_MIN_HEIGHT or step_up > LEDGE_MANTLE_MAX_HEIGHT:
        return false

    # 3. 确认落脚点实心支撑宽度充足，且上升路径与台面站立空间具备完整 14×34 净空（不穿墙/不钻矮顶）
    var target_x := wall_x + float(move_side) * (PLAYER_HALF_WIDTH + 1.5)
    var target_y := ledge_top_y - PLAYER_HALF_HEIGHT
    var support_ray := PhysicsRayQueryParameters2D.create(
        Vector2(target_x + float(move_side) * 3.0, ledge_top_y - 2.0),
        Vector2(target_x + float(move_side) * 3.0, ledge_top_y + 3.0),
        solid_mask,
        [get_rid()]
    )
    support_ray.hit_from_inside = true
    var support_hit := space.intersect_ray(support_ray)
    if support_hit.is_empty() or absf(float((support_hit["position"] as Vector2).y) - ledge_top_y) > 1.5:
        return false

    var clearance_box := RectangleShape2D.new()
    clearance_box.size = Vector2(PLAYER_HALF_WIDTH * 2.0 - 0.6, PLAYER_HALF_HEIGHT * 2.0 - 1.0)
    var check_xs: Array[float] = [global_position.x, (global_position.x + target_x) * 0.5, target_x]
    for cx in check_xs:
        var sq := PhysicsShapeQueryParameters2D.new()
        sq.shape = clearance_box
        sq.transform = Transform2D(0.0, Vector2(cx, target_y - 0.2))
        sq.collision_mask = solid_mask
        sq.collide_with_bodies = true
        sq.collide_with_areas = false
        sq.exclude = [get_rid()]
        if not space.intersect_shape(sq, 1).is_empty():
            return false

    _mantling = true
    _mantle_elapsed = 0.0
    _mantle_from = global_position
    _mantle_to = Vector2(target_x, target_y)
    _mantle_dir = move_side
    _mantle_count += 1
    facing = move_side
    velocity = Vector2.ZERO
    _cancel_jump_state()
    _air_jumps_left = MAX_AIR_JUMPS
    _air_stalls_left = MAX_AIR_STALLS
    _air_stall_t = 0.0
    return true


func _step_ledge_mantle(delta: float) -> void:
    if _has_buffered_dash() and _dash_charges > 0:
        _mantling = false
        _start_dash()
        _step_dash(delta)
        return
    if _has_buffered_jump():
        _mantling = false
        _start_jump()
        move_and_slide()
        _update_hero_anim(delta)
        queue_redraw()
        return
    var dt := maxf(delta, 0.0001)
    _mantle_elapsed = minf(_mantle_elapsed + delta, LEDGE_MANTLE_TIME)
    var t := clampf(_mantle_elapsed / maxf(LEDGE_MANTLE_TIME, 0.001), 0.0, 1.0)
    # 全程通过 velocity + move_and_slide 驱动物理体：前半程先垂直提身越过台沿顶面，后半程滑入台面并贴地落稳
    if t < 0.999:
        var desired := _mantle_from
        if t < 0.52:
            var lift_t := clampf(t / 0.52, 0.0, 1.0)
            desired = Vector2(_mantle_from.x, lerpf(_mantle_from.y, _mantle_to.y - 1.5, lift_t))
        else:
            var slide_t := clampf((t - 0.52) / 0.48, 0.0, 1.0)
            desired = Vector2(lerpf(_mantle_from.x, _mantle_to.x, slide_t), _mantle_to.y - 1.2)
        velocity = (desired - global_position) / dt
        move_and_slide()
    else:
        var settle_x_vel := (_mantle_to.x - global_position.x) / dt
        velocity = Vector2(settle_x_vel, maxf((_mantle_to.y + 2.0 - global_position.y) / dt, 120.0))
        move_and_slide()
        _mantling = false
        var dir := Input.get_axis("move_left", "move_right")
        var run_spd := (DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED) * GameState.move_speed_mult()
        velocity.x = dir * run_spd if absf(dir) > 0.01 else 0.0
        if is_on_floor():
            velocity.y = 0.0
        _record_ground_contact()
    _age_trail(delta)
    _jitter = Vector2.ZERO
    _update_hero_anim(delta)
    queue_redraw()


func _try_corner_correct(delta: float) -> void:
    ## 上升时头顶只蹭到砖角：在 4px 内找最近的可通行列，横移让路并保留上升速度。
    if velocity.y >= 0.0:
        return
    var probe := Vector2(0.0, velocity.y * delta)
    var ceiling_hit := KinematicCollision2D.new()
    # 探针用零安全边距，避免引擎默认 0.08px 的安全余量把 4px 的擦碰算成需要让 5px；
    # 真正执行移动的仍是 move_and_slide。
    if not test_move(global_transform, probe, ceiling_hit, 0.0):
        return
    if ceiling_hit.get_normal().y <= CORNER_CEILING_NORMAL_Y:
        return
    var preferred := facing
    var dir := Input.get_axis("move_left", "move_right")
    if absf(dir) > 0.01:
        preferred = int(signf(dir))
    elif absf(velocity.x) > 1.0:
        preferred = int(signf(velocity.x))
    var sides: Array[int] = [preferred, -preferred]
    for offset in range(1, CORNER_CORRECTION_PX + 1):
        for side in sides:
            var shift := Vector2(float(side) * (float(offset) + CORNER_CLEARANCE_EPSILON), 0.0)
            # 先确认横移路径净空，再确认侧移后向上这一帧也净空；绝不钻进实心墙或宽天花板。
            if test_move(global_transform, shift, null, 0.0):
                continue
            var shifted := global_transform.translated(shift)
            if test_move(shifted, probe, null, 0.0):
                continue
            global_position += shift
            return


func begin_respawn_protection(duration: float, lock_time: float = RESPAWN_RECOVERY_LOCK) -> void:
    ## 坠落回拉的短暂保护：绘制闪烁与无敌独立于普通受击/技能无敌。
    ## 水平移动先锁住最短时间，并在方向键松开前保持锁定。
    var ticks := maxi(roundi(duration * float(Engine.physics_ticks_per_second)), 1)
    _respawn_blink_until_tick = _physics_tick + ticks
    _respawn_recovery_lock = maxf(_respawn_recovery_lock, lock_time)
    _respawn_wait_for_move_release = true


func is_respawn_blinking() -> bool:
    return _respawn_blink_until_tick > _physics_tick


func is_respawn_blink_hidden() -> bool:
    if not is_respawn_blinking():
        return false
    var remaining := _respawn_blink_until_tick - _physics_tick
    return int((remaining - 1) / RESPAWN_BLINK_PHASE_TICKS) % 2 == 1


func _physics_process(delta: float) -> void:
    _physics_tick += 1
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
    _dash_invuln = maxf(_dash_invuln - delta, 0.0)
    _dash_dodge_flash_t = maxf(_dash_dodge_flash_t - delta, 0.0)
    _age_dash_ghosts(delta)
    _flash = maxf(_flash - delta, 0.0)
    _swing_t = maxf(_swing_t - delta, 0.0)
    _burst_t = maxf(_burst_t - delta, 0.0)
    _spin_t = maxf(_spin_t - delta, 0.0)
    _clash_lock = maxf(_clash_lock - delta, 0.0)
    _parry_flash_t = maxf(_parry_flash_t - delta, 0.0)
    _charge_flash_t = maxf(_charge_flash_t - delta, 0.0)
    _recoil_t = maxf(_recoil_t - delta, 0.0)
    _muzzle_t = maxf(_muzzle_t - delta, 0.0)
    _spin_shock_t = maxf(_spin_shock_t - delta, 0.0)
    _xueyong_t = maxf(_xueyong_t - delta, 0.0)
    _fenguang_cd = maxf(_fenguang_cd - delta, 0.0)
    _qiangpai_cd = maxf(_qiangpai_cd - delta, 0.0)
    _daichang_cd = maxf(_daichang_cd - delta, 0.0)
    _ladder_regrab_cd = maxf(_ladder_regrab_cd - delta, 0.0)
    _double_jump_fx_t = maxf(_double_jump_fx_t - delta, 0.0)
    _slam_fx_t = maxf(_slam_fx_t - delta, 0.0)
    _age_impact_particles(delta)
    if _drop_through_timer > 0.0:
        _drop_through_timer = maxf(_drop_through_timer - delta, 0.0)
        if _drop_through_timer <= 0.0 and state != State.CLIMB and not _ground_slamming:
            set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    _respawn_recovery_lock = maxf(_respawn_recovery_lock - delta, 0.0)
    if _respawn_wait_for_move_release and absf(Input.get_axis("move_left", "move_right")) <= 0.01:
        _respawn_wait_for_move_release = false

    if state == State.DEAD:
        velocity.x = move_toward(velocity.x, 0.0, 800.0 * delta)
        if not is_on_floor():
            velocity.y += CORPSE_GRAVITY * delta
        _trail_points.clear()
        _trail_ages.clear()
        move_and_slide()
        _update_hero_anim(delta)
        queue_redraw()
        return

    if Input.is_action_just_pressed("jump"):
        _jump_pressed_tick = _physics_tick
        _jump_pressed_airborne = not is_on_floor() and state != State.CLIMB
    if Input.is_action_just_pressed("dash"):
        _dash_pressed_tick = _physics_tick
    if Input.is_action_just_pressed("guard"):
        _guard_pressed_tick = _physics_tick
    if Input.is_action_just_pressed("attack"):
        _attack_pressed_tick = _physics_tick
    _tick_obsession(delta)
    _update_hold(delta)

    if _mantling:
        _step_ledge_mantle(delta)
        return

    if state == State.CLIMB:
        if _process_climb(delta):
            return
        # 若脱离梯子后立刻进了冲刺（如攀爬中按 Shift），本帧走冲刺步进。
        if state == State.DASH:
            _step_dash(delta)
            return

    if state == State.DASH:
        _step_dash(delta)
        return

    var dir := Input.get_axis("move_left", "move_right")
    match state:
        State.HURT:
            _state_timer -= delta
            velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)
            if _state_timer <= 0.0:
                state = State.NORMAL
        State.ATTACK:
            if _ground_slamming:
                set_collision_mask_value(LAYER_ONEWAY_BIT, false)
                velocity = Vector2(0.0, GROUND_SLAM_SPEED)
            else:
                _process_attack(delta)
                if state == State.ATTACK and is_in_attack_recovery():
                    if _try_cancel_attack_recovery():
                        if state == State.DASH:
                            _step_dash(delta)
                            return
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
            if _try_grab_ladder():
                _age_trail(delta)
                _jitter = Vector2.ZERO
                _update_hero_anim(delta)
                queue_redraw()
                return
            if _respawn_recovery_lock > 0.0 or _respawn_wait_for_move_release:
                velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
            else:
                if dir != 0.0:
                    facing = int(signf(dir))
                    var speed := (DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED) * GameState.move_speed_mult()
                    if _charging:
                        speed *= DEVOUT_CHARGE_MOVE_MULT if face == Face.DEVOUT else DEFIANT_CHARGE_MOVE_MULT
                    velocity.x = dir * speed
                else:
                    velocity.x = move_toward(velocity.x, 0.0, 1600.0 * delta)
            _try_consume_jump_input()

    if not is_on_floor() and not _ground_slamming:
        _apply_air_gravity(delta)

    if state == State.NORMAL:
        _try_consume_jump_input()
        _handle_actions()
        if state == State.DASH:
            _step_dash(delta)
            return
        if state == State.NORMAL and _charging:
            _tick_charge(delta)
            if not Input.is_action_pressed("attack"):
                _release_charge()
        elif state == State.NORMAL and _hold_armed and not _hold_consumed and _hold_time >= HEAVY_HOLD_TIME and _heavy_cd <= 0.0:
            _begin_charge()

    if velocity.y < 0.0 and not _ground_slamming:
        _try_corner_correct(delta)
    move_and_slide()
    if _ground_slamming and is_on_floor():
        _complete_ground_slam()
    if is_on_ceiling():
        # 真正顶到砖底后取消上升弧，避免贴着天花板下落时还被当成顶点而缓慢漂浮。
        _jump_arc_active = false
        _jump_cut_armed = false
    _record_ground_contact()
    if state == State.NORMAL and not is_on_floor():
        _try_ledge_mantle()
    _update_trail(delta)
    _jitter = charge_jitter()
    _update_hero_anim(delta)
    queue_redraw()


func _update_hero_anim(delta: float) -> void:
    var swing_ratio := 0.0
    if _swing_t > 0.0:
        swing_ratio = clampf(1.0 - _swing_t / 0.18, 0.0, 1.0)
    var climbing := state == State.CLIMB
    _hero_anim.update(delta, {
        "dead": state == State.DEAD,
        "hurt": state == State.HURT,
        "dash": state == State.DASH,
        "on_floor": true if climbing else is_on_floor(),
        "vx": absf(velocity.y) if climbing else velocity.x,
        "vy": 0.0 if climbing else velocity.y,
        "devout": face == Face.DEVOUT,
        "charging": _charging,
        "charge_stage": _charge_stage,
        "blocking": state == State.BLOCK,
        "parrying": state == State.PARRY,
        "attack_kind": _attack_kind if state == State.ATTACK else "",
        "swing_ratio": swing_ratio,
        "idle_bob": false,
    })


func _handle_actions() -> void:
    if _has_buffered_dash() and _dash_charges > 0:
        _start_dash()
        return
    if Input.is_action_just_pressed("switch_face") and _switch_cd <= 0.0:
        _hold_armed = false
        _switch_face()
        return
    if Input.is_action_just_pressed("skill") and _skill_cd <= 0.0:
        _start_skill()
        return
    if _has_buffered_guard():
        _hold_armed = false
        if face == Face.DEVOUT:
            _start_block()
        else:
            _start_parry()
        return
    if _has_buffered_attack() and _attack_cd <= 0.0:
        _start_light()
        if Input.is_action_pressed("attack"):
            _hold_armed = true
            _hold_time = 0.0
            _hold_consumed = false


func _abort_attack_recovery() -> void:
    _ground_slamming = false
    if _drop_through_timer <= 0.0 and state != State.CLIMB:
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    _attack_kind = ""
    _state_timer = 0.0
    _active_t = 0.0
    _axe_pending = -1.0
    _beam_pending = -1.0
    _lunge_left = 0.0
    _recoil_t = 0.0
    _spin_t = 0.0
    _swing_t = 0.0
    _attack_empowered = false
    _empowered_shake_done = false
    _air_stall_t = 0.0


func _try_cancel_attack_recovery() -> bool:
    ## 后摇取消优先级：冲刺（Dash） > 格挡/弹刀（Block/Parry）；保留有效伤害判定帧、拼刀与重击空挥惩罚。
    if _has_buffered_dash() and _dash_charges > 0:
        var cancel_dir := Input.get_axis("move_left", "move_right")
        if absf(cancel_dir) > 0.01:
            facing = int(signf(cancel_dir))
        _abort_attack_recovery()
        _start_dash()
        return true
    if _has_buffered_guard():
        var guard_dir := Input.get_axis("move_left", "move_right")
        if absf(guard_dir) > 0.01:
            facing = int(signf(guard_dir))
        _abort_attack_recovery()
        _hold_armed = false
        if face == Face.DEVOUT:
            _start_block()
        else:
            _start_parry()
        return true
    if _attack_kind == "ground_slam_land" and _has_buffered_jump():
        _abort_attack_recovery()
        state = State.NORMAL
        _try_consume_jump_input()
        return true
    return false


func _update_hold(delta: float) -> void:
    if not Input.is_action_pressed("attack"):
        _hold_armed = false
        _hold_time = 0.0
        _hold_consumed = false
        return
    if _hold_armed:
        _hold_time += delta


func _begin_charge() -> void:
    if _charging or _heavy_cd > 0.0 or state != State.NORMAL or not Input.is_action_pressed("attack"):
        return
    _charging = true
    _charge_time = 0.0
    _charge_stage = 0
    _hold_consumed = true
    _trail_points.clear()
    _trail_ages.clear()
    if face == Face.DEVOUT:
        Sfx.play("warn", -20.0, 0.72)
    else:
        _charge_stage = 1
        _trigger_charge_flash(1)


func _tick_charge(delta: float) -> void:
    _charge_time += delta
    if face == Face.DEFIANT:
        _charge_stage = 1
        return
    var reached := 0
    if _charge_time >= AXE_CHARGE_STAGE_2:
        reached = 2
    elif _charge_time >= AXE_CHARGE_STAGE_1:
        reached = 1
    if reached > _charge_stage:
        _charge_stage = reached
        _trigger_charge_flash(reached)


func _trigger_charge_flash(stage: int) -> void:
    _charge_flash_stage = stage
    if face == Face.DEVOUT and stage >= 2:
        _charge_flash_max = AXE_CHARGE_MAX_FLASH_TIME
        _charge_flash_color = Color(1.0, 0.97, 0.78)
        Sfx.play("charge_max", -4.0, 1.0)
        Juice.shake(1.2, 0.10)
        Juice.ui_shake(2.4, 0.22)
    elif face == Face.DEVOUT:
        _charge_flash_max = AXE_CHARGE_FLASH_TIME
        _charge_flash_color = Color(1.0, 0.86, 0.46)
        Sfx.play("charge_ready", -6.0, 1.0)
        Juice.ui_shake(1.4, 0.16)
    else:
        _charge_flash_max = DEFIANT_CHARGE_FLASH_TIME
        _charge_flash_color = Color(1.0, 0.62, 0.32)
        Sfx.play("charge_ready", -5.0, 1.22)
        Juice.shake(1.4, 0.10)
        Juice.ui_shake(2.4, 0.22)
    _charge_flash_t = _charge_flash_max


func _cancel_charge(clear_flash: bool = true) -> void:
    _charging = false
    _charge_time = 0.0
    _charge_stage = 0
    if clear_flash:
        _charge_flash_t = 0.0
        _charge_flash_stage = 0
    _jitter = Vector2.ZERO


func _release_charge() -> void:
    if not _charging:
        return
    var stage := _charge_stage
    _cancel_charge()
    _hold_consumed = true
    _start_heavy(stage)


func _start_dash() -> void:
    _cancel_charge()
    _hold_armed = false
    _cancel_jump_state()
    _jump_pressed_tick = _NO_TICK
    _jump_pressed_airborne = false
    _dash_pressed_tick = _NO_TICK
    _air_stall_t = 0.0
    _ground_slamming = false
    _mantling = false
    if _drop_through_timer <= 0.0:
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    state = State.DASH
    _state_timer = DASH_TIME
    _dash_charges = maxi(_dash_charges - 1, 0)
    if _dash_charges < _dash_max_charges and _dash_cd <= 0.0:
        _dash_cd = DASH_COOLDOWN
    _dash_invuln = DASH_IFRAME_TIME
    _invuln = maxf(_invuln, DASH_IFRAME_TIME)
    _dash_dodge_triggered = false
    _dash_ghost_cd = DASH_GHOST_INTERVAL
    _spawn_dash_ghost()
    velocity = Vector2(facing * DASH_SPEED, 0.0)
    Sfx.play("dash", -15.0, randf_range(0.95, 1.05))


func _step_dash(delta: float) -> void:
    velocity = Vector2(facing * DASH_SPEED, 0.0)
    _dash_ghost_cd -= delta
    if _dash_ghost_cd <= 0.0:
        _dash_ghost_cd += DASH_GHOST_INTERVAL
        _spawn_dash_ghost()
    _state_timer -= delta
    move_and_slide()
    _record_ground_contact()
    if _state_timer <= 0.0:
        state = State.NORMAL
        # 冲刺收尾零停顿衔接跑动、跳跃/二段跳或已缓冲的出刀/弹刀
        var exit_dir := Input.get_axis("move_left", "move_right")
        if absf(exit_dir) > 0.01 and _respawn_recovery_lock <= 0.0 and not _respawn_wait_for_move_release:
            facing = int(signf(exit_dir))
            var run_spd := (DEVOUT_SPEED if face == Face.DEVOUT else DEFIANT_SPEED) * GameState.move_speed_mult()
            velocity.x = exit_dir * run_spd
        else:
            velocity.x *= 0.35
        _try_consume_jump_input()
        if state == State.NORMAL:
            _handle_actions()
    _age_trail(delta)
    _update_hero_anim(delta)
    queue_redraw()


func _tick_obsession(delta: float) -> void:
    _obsession_timer += delta
    while _obsession_timer >= OBSESSION_TICK:
        _obsession_timer -= OBSESSION_TICK
        if obsession_stacks < OBSESSION_MAX:
            obsession_stacks += 1
            EventBus.obsession_changed.emit(obsession_stacks, OBSESSION_MAX)


func _scaled_damage(base: float) -> int:
    return int(round(base * (1.0 + 0.10 * obsession_stacks) * GameState.damage_mult() * GameState.fire_damage_mult()))


func _switch_face() -> void:
    var stacks := obsession_stacks
    _cancel_charge()
    _empowered_light = false
    _attack_empowered = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _trail_points.clear()
    _trail_ages.clear()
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

    var tongtan := GameState.has_item("tongtan")
    _burst_radius = (34.0 + 6.0 * stacks) * (TONGTAN_RADIUS_MULT if tongtan else 1.0)
    _burst_t = 0.22
    Sfx.play("burst", -5.0, randf_range(0.96, 1.04))
    Juice.shake(2.5, 0.14)
    Juice.ui_shake(1.8, 0.12)
    # 「同坛」：内爆范围 +40%，代价是不再获得祭品。
    if not tongtan:
        GameState.add_offering(face, 2 + stacks)
    var hits := _hit_enemies_radius(_burst_radius, 6.0 + 6.0 * stacks, 150.0)
    if hits > 0:
        _hit_feedback(0.055, 3.0)


func _start_light() -> void:
    _cancel_charge()
    _attack_pressed_tick = _NO_TICK
    _ground_slamming = false
    _attack_empowered = false
    _empowered_shake_done = false
    _heavy_stage = 0
    _heavy_whiff_penalty = 0.0
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _attack_kind = ""
    _hit_ids.clear()
    _axe_pending = -1.0
    _beam_pending = -1.0
    _spin_t = 0.0
    state = State.ATTACK
    _try_trigger_air_stall()
    velocity.x *= 0.3
    # 普攻附带的道具效果在这里兑现一次；重击 / 技能不消耗它们。
    _xiangwu_pending = false
    _xueyong_pending = false
    _light_extras_done = false
    if GameState.has_item("xiangwu") and _xiangwu_ready:
        _xiangwu_ready = false
        _xiangwu_pending = true
    if face == Face.DEFIANT and _xueyong_t > 0.0 and GameState.has_item("xueyong"):
        _xueyong_t = 0.0
        _xueyong_pending = true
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
        # 逆面蓄力后的「下一次普攻」在这里兑现：只吃一次，换面或死亡会清掉。
        var empowered := _empowered_light
        _empowered_light = false
        _attack_empowered = empowered
        if empowered:
            _attack_cd = EMPOWERED_BLADE_CD / blade_hurry
            _state_timer = EMPOWERED_BLADE_DURATION / blade_hurry
            _active_t = EMPOWERED_BLADE_ACTIVE / blade_hurry
            _swing_t = 0.16
            _swing_radius = EMPOWERED_BLADE_REACH
            _swing_color = Color(1.0, 0.78, 0.38)
            velocity.x = facing * 105.0
            Sfx.play("swing_defiant", -8.0, 0.72)
        else:
            _attack_cd = BLADE_CD / blade_hurry
            _state_timer = BLADE_DURATION / blade_hurry
            _active_t = BLADE_ACTIVE / blade_hurry
            _swing_t = 0.10
            _swing_radius = BLADE_REACH
            _swing_color = Color(0.92, 0.34, 0.24)
            Sfx.play("swing_defiant", -11.0, randf_range(0.95, 1.08))


func _start_heavy(stage: int = 0) -> void:
    if _heavy_cd > 0.0:
        return
    _cancel_charge()
    _hold_consumed = true
    _attack_empowered = false
    _empowered_shake_done = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _heavy_stage = clampi(stage, 0, 2)
    _heavy_whiff_penalty = 0.0
    _attack_kind = ""
    _hit_ids.clear()
    _axe_pending = -1.0
    _beam_pending = -1.0
    _spin_t = 0.0
    state = State.ATTACK
    if face == Face.DEVOUT:
        _attack_kind = "axe"
        _heavy_cd = AXE_CD
        _state_timer = 0.40 + 0.03 * _heavy_stage
        # 松手后先僵一小拍再挥出；攻击中不可格挡、闪避或换面取消。
        _axe_pending = HEAVY_RELEASE_LOCK + AXE_WINDUP
        _swing_t = 0.26 + 0.02 * _heavy_stage
        _swing_radius = AXE_REACH + AXE_CHARGE_REACH_BONUS[_heavy_stage]
        _swing_color = Color(1.0, 0.80 + 0.03 * _heavy_stage, 0.34 + 0.08 * _heavy_stage)
        velocity.x = facing * (70.0 + 15.0 * _heavy_stage)
        Sfx.play("swing_devout", -9.0 + float(_heavy_stage), 0.75 - 0.06 * _heavy_stage)
    else:
        _attack_kind = "dual_heavy"
        _heavy_stage = 1
        _heavy_cd = DUAL_HEAVY_CD / GameState.blade_speed_mult()
        _state_timer = 0.36
        _active_t = DUAL_LUNGE_TIME + 0.03
        _lunge_left = DUAL_LUNGE_DISTANCE
        _swing_t = 0.26
        _swing_radius = DUAL_HEAVY_REACH + 6.0
        _swing_color = Color(1.0, 0.48, 0.28)
        _empowered_light = true
        velocity.x = 0.0
        Sfx.play("swing_defiant", -8.0, 0.72)
        Juice.shake(2.8, 0.16)
        Juice.ui_shake(2.8, 0.18)


func _start_skill() -> void:
    if _skill_cd > 0.0:
        return
    _cancel_charge()
    _attack_empowered = false
    _empowered_shake_done = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _skill_cd = SKILL_COOLDOWN * GameState.fire_cooldown_mult()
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
        velocity.x = 0.0
        Sfx.play("burst", -10.0, 1.25)
    else:
        _attack_kind = "spin"
        _state_timer = 0.34
        _active_t = 0.10
        _spin_t = 0.34
        _invuln = maxf(_invuln, 0.20)
        velocity.x = 0.0
        Sfx.play("burst", -8.0, 0.85)
        Sfx.play("swing_defiant", -6.0, 0.75)


func _start_block() -> void:
    if face != Face.DEVOUT:
        return
    _guard_pressed_tick = _NO_TICK
    _cancel_charge()
    state = State.BLOCK
    _block_parry_timer = BLOCK_PARRY_WINDOW
    _hold_armed = false


func _start_parry() -> void:
    if face != Face.DEFIANT:
        return
    _guard_pressed_tick = _NO_TICK
    _cancel_charge()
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
                if _attack_empowered and not _empowered_shake_done:
                    _empowered_shake_done = true
                    Juice.shake(4.2, 0.22)
                    Juice.ui_shake(3.8, 0.22)
                _detonate_light_extras()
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
    if _attack_kind == "dual_heavy":
        # 突刺：按固定距离推进，结束时瞬间收脚，不靠地面摩擦滑行。
        if _lunge_left > 0.0:
            var step := minf(DUAL_LUNGE_SPEED * delta, _lunge_left)
            velocity.x = facing * (step / maxf(delta, 0.0001))
            _lunge_left = maxf(_lunge_left - step, 0.0)
        elif velocity.x * facing > 0.0:
            velocity.x = 0.0
    elif _attack_kind == "beam" and _recoil_t > 0.0:
        velocity.x = move_toward(velocity.x, 0.0, BEAM_RECOIL_DECEL * delta)
    elif _attack_kind == "spin" and _recoil_t > 0.0:
        velocity.x = move_toward(velocity.x, 0.0, SPIN_RECOIL_DECEL * delta)
    elif is_on_floor():
        velocity.x = move_toward(velocity.x, 0.0, 1100.0 * delta)
    if _state_timer <= 0.0 and state == State.ATTACK:
        state = State.NORMAL
        _attack_kind = ""
        _attack_empowered = false
        _empowered_shake_done = false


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
    _beam_cast_serial += 1
    _beam_cast_id = _beam_cast_serial
    _beam_hit_ids.clear()
    p.cast_id = _beam_cast_id
    get_parent().add_child(p)
    p.global_position = global_position + Vector2(facing * 20.0, -10.0)
    # 杖芒出手：施法者被向后推一小段，屏幕与 HUD 同时吃到后坐力。
    _recoil_t = BEAM_RECOIL_TIME
    _recoil_max = BEAM_RECOIL_TIME
    _muzzle_t = MUZZLE_FLASH_TIME
    velocity.x = -facing * BEAM_RECOIL_SPEED
    Sfx.play("swing_devout", -6.0, 1.25)
    Juice.shake(4.8, 0.22)
    Juice.ui_shake(4.2, 0.24)


func _scan_blade_light() -> void:
    # 香雾 / 血涌的追加伤害绑定「下一次普攻」：逆面轻击同样要在这里兑现一次。
    _detonate_light_extras()
    var dmg := _scaled_damage(EMPOWERED_BLADE_DAMAGE if _attack_empowered else BLADE_DAMAGE)
    var reach := EMPOWERED_BLADE_REACH if _attack_empowered else BLADE_REACH
    var half_height := 30.0 if _attack_empowered else 28.0
    var hits := 0
    var kills := 0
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
        var enemy_pos := enemy.global_position
        var diff := enemy_pos - global_position
        if absf(diff.y) > half_height:
            continue
        var forward := diff.x * facing
        if forward < -4.0 or forward > reach + 10.0:
            continue
        if can_clash_with(node):
            resolve_clash(node)
            return
        _hit_ids[id] = true
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, EMPOWERED_BLADE_KNOCKBACK if _attack_empowered else 70.0, face)
            hits += 1
            var killed: bool = not is_instance_valid(node) or (node.has_method("is_dead") and bool(node.is_dead()))
            if killed:
                kills += 1
            var pcol := Color(1.0, 0.80, 0.42) if _attack_empowered else Color(0.96, 0.42, 0.30)
            _spawn_impact_particles(enemy_pos, Vector2(float(facing), -0.30), 11 if (killed or _attack_empowered) else 4, pcol)
    if hits > 0:
        if _attack_empowered:
            _hit_feedback(0.09, 5.4, Vector2(float(facing), 0.0), 0.18)
            Juice.ui_shake(4.8, 0.24)
            Sfx.play("hit", -2.0, 0.82)
            _spawn_text("强化斩!", global_position + Vector2(0.0, -40.0), Color(1.0, 0.82, 0.45))
        elif kills > 0:
            _hit_feedback(0.075, 4.8, Vector2(float(facing), 0.0), 0.16)
            Juice.ui_shake(2.8, 0.16)
            Sfx.play("hit", -3.0, 0.90)
        else:
            _hit_feedback(Juice.HITSTOP_LIGHT, 1.4, Vector2(float(facing), 0.0), 0.10)
            Sfx.play("hit", -5.0, randf_range(0.94, 1.06))


func _scan_dual_heavy() -> void:
    var dmg := _scaled_damage(DUAL_HEAVY_DAMAGE)
    var hits := 0
    var kills := 0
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
        var enemy_pos := enemy.global_position
        var diff := enemy_pos - global_position
        if absf(diff.y) > 30.0:
            continue
        var forward := diff.x * facing
        if forward < -4.0 or forward > DUAL_HEAVY_REACH + 12.0:
            continue
        _hit_ids[id] = true
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, 150.0, face)
            hits += 1
            var killed: bool = not is_instance_valid(node) or (node.has_method("is_dead") and bool(node.is_dead()))
            if killed:
                kills += 1
            _spawn_impact_particles(enemy_pos, Vector2(float(facing), -0.28), 11 if killed else 8, Color(1.0, 0.56, 0.32))
    if hits > 0:
        var stop := 0.08 if kills > 0 else 0.065
        var shk := 5.0 if kills > 0 else 4.2
        _hit_feedback(stop, shk, Vector2(float(facing), 0.0), 0.16)
        Juice.ui_shake(3.4, 0.20)
        Sfx.play("hit", -4.0, 0.86)


func _detonate_light_extras() -> void:
    ## 普攻附带的道具追加伤害：每次普攻最多结算一次（重击 / 技能不走这里）。
    if _light_extras_done:
        return
    _light_extras_done = true
    if _xiangwu_pending:
        _xiangwu_pending = false
        _burst_radius = XIANGWU_RADIUS
        _burst_t = 0.16
        Sfx.play("burst", -9.0, 1.18)
        _hit_enemies_radius(XIANGWU_RADIUS, XIANGWU_DAMAGE, XIANGWU_KNOCKBACK)
        _spawn_text("香雾", global_position + Vector2(0.0, -40.0), Color(0.96, 0.90, 0.72))
    if _xueyong_pending:
        _xueyong_pending = false
        _burst_radius = XUEYONG_RADIUS
        _burst_t = 0.16
        Sfx.play("burst", -8.0, 0.88)
        _hit_enemies_radius(XUEYONG_RADIUS, XUEYONG_DAMAGE, XUEYONG_KNOCKBACK)
        _spawn_text("血涌!", global_position + Vector2(0.0, -40.0), Color(0.96, 0.44, 0.34))


func _do_axe_light_hit() -> void:
    _swing_t = 0.11
    _swing_radius = AXE_LIGHT_REACH
    _swing_color = Color(1.0, 0.84, 0.42)
    var outcome := _hit_enemies_front_detailed(AXE_LIGHT_REACH, AXE_LIGHT_DAMAGE, AXE_LIGHT_KNOCKBACK, 32.0, Color(1.0, 0.86, 0.46), 5)
    var hits: int = outcome["hits"]
    var kills: int = outcome["kills"]
    _detonate_light_extras()
    if hits > 0:
        if kills > 0:
            _hit_feedback(0.078, 5.0, Vector2(float(facing), 0.0), 0.16)
            Juice.ui_shake(2.8, 0.16)
        else:
            _hit_feedback(0.032, 1.8, Vector2(float(facing), 0.0), 0.11)
        Sfx.play("hit", -5.0, randf_range(1.02, 1.12))


func _do_axe_hit() -> void:
    var stage := clampi(_heavy_stage, 0, 2)
    var reach := AXE_REACH + AXE_CHARGE_REACH_BONUS[stage]
    Sfx.play("slam", -7.0 + float(stage), randf_range(0.92, 1.02) - 0.04 * stage)
    Juice.shake(3.8 + 1.2 * stage, 0.16 + 0.04 * stage, Vector2(float(facing), 0.18))
    Juice.ui_shake(2.6 + 1.2 * stage, 0.18 + 0.03 * stage)
    _swing_t = 0.18 + 0.02 * stage
    _swing_radius = reach
    _swing_color = Color(1.0, 0.82 + 0.02 * stage, 0.38 + 0.06 * stage)
    var result := _scan_axe_break_hit(reach, AXE_DAMAGE * AXE_CHARGE_DAMAGE_MULT[stage], AXE_CHARGE_KNOCKBACK[stage], 34.0 + 2.0 * stage, stage)
    var hits: int = result["hits"]
    if hits <= 0:
        # 空挥：吃完整收招并追加锁定；这段期间玩家仍在 ATTACK 态，不能格挡 / 闪避 / 换面。
        var extra: float = AXE_WHIFF_RECOVERY[stage]
        _state_timer += extra
        _heavy_whiff_penalty = extra
        _spawn_text("空挥!", global_position + Vector2(0.0, -42.0), Color(1.0, 0.62, 0.34))
        return

    var broken: int = result["broken"]
    var intercepted: int = result["intercepted"]
    var poise_hits: int = result["poise_hits"]
    var gain: int = result["fire_gain"]
    var stop := minf(0.075 + 0.015 * float(stage) + (0.015 if broken > 0 else 0.0), Juice.HITSTOP_MAX)
    var shake := 5.2 + 0.8 * float(stage) + (1.2 if broken > 0 else 0.0)
    _hit_feedback(stop, shake, Vector2(float(facing), 0.22), 0.18 + 0.02 * float(stage))
    Sfx.play("hit", -4.0 + float(stage), 0.88 - 0.05 * stage)
    if stage >= 2:
        _spawn_text("二段重击!", global_position + Vector2(0.0, -42.0), Color(1.0, 0.90, 0.56))

    if broken > 0:
        # 一次挥击即使同时破招多个敌人，也只发一份资源；只加火力，不加灵媒或额外祭品。
        var granted := false
        if gain > 0:
            granted = GameState.add_fire(float(gain))
        var text := "破招!"
        if str(result["broken_tier"]) == "boss":
            text = "破绽!"
        if granted:
            text += " 火力 +%d" % gain
        _spawn_text(text, result["last_pos"], Color(1.0, 0.88, 0.42))
        Sfx.play("parry", -4.0 + float(stage), 0.72)
        Juice.ui_shake(2.8 + float(stage), 0.18)
    elif intercepted > 0:
        _spawn_text("截招 · 抗性封顶", result["last_pos"], Color(0.78, 0.86, 0.92))
        Sfx.play("block", -5.0, 0.82)
    elif poise_hits > 0:
        _spawn_text("削势 -%d" % roundi(float(result["poise_damage"])), result["last_pos"], Color(1.0, 0.78, 0.42))
        Sfx.play("charge_ready", -7.0, 0.72)


## 顺面蓄力重击专用：以命中当帧逐敌判定是否处在可破招金框，并汇总这一挥的结果。
func _scan_axe_break_hit(reach: float, base_damage: float, knockback: float, half_height: float, stage: int) -> Dictionary:
    var summary := {
        "hits": 0, "broken": 0, "intercepted": 0, "poise_hits": 0,
        "fire_gain": 0, "poise_damage": 0.0, "broken_tier": "", "last_pos": global_position + Vector2(0.0, -42.0),
    }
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
        if not node.has_method("take_damage"):
            continue
        var enemy_pos := enemy.global_position
        summary["hits"] += 1
        var broke_this := false
        if stage >= 1 and node.has_method("take_break_hit"):
            var outcome: Dictionary = node.take_break_hit(dmg, facing, knockback, face, stage)
            match str(outcome.get("result", "normal")):
                "broken":
                    broke_this = true
                    summary["broken"] += 1
                    summary["fire_gain"] = maxi(int(summary["fire_gain"]), int(outcome.get("fire_gain", 0)))
                    summary["broken_tier"] = str(outcome.get("tier", "normal"))
                    summary["last_pos"] = enemy_pos + Vector2(0.0, -48.0)
                "intercepted":
                    summary["intercepted"] += 1
                    if int(summary["broken"]) == 0:
                        summary["last_pos"] = enemy_pos + Vector2(0.0, -48.0)
                "poise":
                    summary["poise_hits"] += 1
                    summary["poise_damage"] = maxf(float(summary["poise_damage"]), float(outcome.get("poise_damage", 0.0)))
                    if int(summary["broken"]) == 0 and int(summary["intercepted"]) == 0:
                        summary["last_pos"] = enemy_pos + Vector2(0.0, -56.0)
                _:
                    pass
        else:
            node.take_damage(dmg, facing, knockback, face)
        var shard_col := Color(1.0, 0.92, 0.52) if broke_this else Color(1.0, 0.80, 0.38)
        _spawn_impact_particles(enemy_pos, Vector2(float(facing), -0.32), 14 if broke_this else (10 + stage * 2), shard_col)
    return summary


func _do_spin_hit() -> void:
    var dmg := _scaled_damage(SPIN_DAMAGE)
    var hits := 0
    _recoil_t = SPIN_RECOIL_TIME
    _recoil_max = SPIN_RECOIL_TIME
    _spin_shock_t = 0.20
    velocity.x = -facing * SPIN_RECOIL_SPEED
    Juice.shake(4.4, 0.20)
    Juice.ui_shake(3.8, 0.22)
    var targets: Array[Node] = []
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
        targets.append(node)
    if not targets.is_empty():
        # 旋刃只要转中敌人就算「打出效果」：在结算伤害（可能进结算面板）之前记火力。
        GameState.on_skill_effect()
    for node in targets:
        if not is_instance_valid(node):
            continue
        var target := node as Node2D
        if target == null or (node.has_method("is_dead") and node.is_dead()):
            continue
        var target_diff := target.global_position - global_position
        var dir := 1 if target_diff.x >= 0.0 else -1
        if node.has_method("take_damage"):
            node.take_damage(dmg, dir, SPIN_KNOCKBACK, face)
            hits += 1
    if hits > 0:
        _hit_feedback(0.07, 4.4)
        Sfx.play("hit", -4.0, 0.9)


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
    var reach := EMPOWERED_BLADE_REACH if _attack_empowered else BLADE_REACH
    if forward < -4.0 or forward > reach + 10.0:
        return false
    return enemy.can_strike_point(global_position)


func resolve_clash(enemy: Node) -> void:
    ## 拼刀：双方各掉一点血、被弹开；不给祭品。
    if _clash_lock > 0.0 or enemy == null or not is_instance_valid(enemy):
        return
    _clash_lock = 0.35
    var dir := 1 if (enemy as Node2D).global_position.x >= global_position.x else -1
    _cancel_charge()
    _attack_empowered = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _active_t = 0.0
    _swing_t = 0.0
    _attack_kind = ""
    _hold_armed = false
    var qiangpai_triggered := false
    if GameState.has_item("qiangpai") and _qiangpai_cd <= 0.0:
        # 「抢拍」：拼刀不掉血，并立刻刷新 E 的冷却；之后 3 秒内不再触发（照常受伤）。
        _qiangpai_cd = QIANGPAI_CD
        _skill_cd = 0.0
        qiangpai_triggered = true
    else:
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
    Juice.ui_shake(3.2, 0.20)
    Sfx.play("parry", -2.0, 0.80)
    _spawn_text("拼刀!", global_position + Vector2(0.0, -36.0), Color(1.0, 0.86, 0.52))
    if qiangpai_triggered:
        _spawn_text("抢拍!", global_position + Vector2(0.0, -50.0), Color(1.0, 0.72, 0.48))


func _hit_enemies_front(reach: float, base_damage: float, knockback: float, half_height: float) -> int:
    return int(_hit_enemies_front_detailed(reach, base_damage, knockback, half_height, Color(1.0, 0.84, 0.44), 4)["hits"])


func _hit_enemies_front_detailed(reach: float, base_damage: float, knockback: float, half_height: float, spark_col: Color, base_sparks: int) -> Dictionary:
    var hits := 0
    var kills := 0
    var dmg := _scaled_damage(base_damage)
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        var enemy_pos := enemy.global_position
        var diff := enemy_pos - global_position
        if absf(diff.y) > half_height:
            continue
        var forward := diff.x * facing
        if forward < -6.0 or forward > reach + 12.0:
            continue
        if node.has_method("take_damage"):
            node.take_damage(dmg, facing, knockback, face)
            hits += 1
            var killed: bool = not is_instance_valid(node) or (node.has_method("is_dead") and bool(node.is_dead()))
            if killed:
                kills += 1
            _spawn_impact_particles(enemy_pos, Vector2(float(facing), -0.28), 11 if killed else base_sparks, spark_col)
    return {"hits": hits, "kills": kills}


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


func _hit_feedback(stop_seconds: float, shake_strength: float, dir: Vector2 = Vector2.ZERO, shake_duration: float = 0.14) -> void:
    Juice.hitstop(stop_seconds)
    Juice.shake(shake_strength, shake_duration, dir)


func on_enemy_killed(kill_face: int) -> void:
    ## 敌人死亡时由 DummyEnemy 通知；「血涌」只认逆面造成的击杀。
    if kill_face == Face.DEFIANT and state != State.DEAD and GameState.has_item("xueyong"):
        _xueyong_t = XUEYONG_TIME


func on_beam_hit(projectile: Projectile, enemy: Node) -> void:
    ## 每次施放的杖芒共享 cast_id；同一敌人在同一次施放里只计一次命中。
    if projectile == null or projectile.kind != Projectile.Kind.BEAM or projectile.team != Projectile.Team.PLAYER:
        return
    if projectile.cast_id != _beam_cast_id or _beam_cast_id <= 0:
        return
    if enemy == null or not is_instance_valid(enemy):
        return
    var id := enemy.get_instance_id()
    if _beam_hit_ids.has(id):
        return
    _beam_hit_ids[id] = true
    if _beam_hit_ids.size() == 1:
        GameState.on_skill_effect()
    if _beam_hit_ids.size() >= 2 and GameState.has_item("fenguang") and _fenguang_cd <= 0.0:
        _fenguang_cd = FENGGUANG_CD
        _skill_cd = 0.0
        _spawn_text("分光!", global_position + Vector2(0.0, -44.0), Color(1.0, 0.92, 0.62))
        Juice.ui_shake(2.2, 0.14)
        Sfx.play("charge_ready", -6.0, 1.3)


func _spawn_text(text: String, pos: Vector2, color: Color) -> void:
    CombatText.spawn(get_parent(), pos, text, color)


func _on_dash_iframe_dodge() -> void:
    if _dash_dodge_triggered:
        return
    _dash_dodge_triggered = true
    _dash_dodge_flash_t = 0.14
    Sfx.play("dash", -12.0, 1.35)
    _spawn_text("闪避!", global_position + Vector2(0.0, -36.0), Color(0.76, 0.92, 1.0))


func take_damage(amount: int, from_pos: Vector2) -> void:
    if state == State.DEAD:
        return
    if is_dash_invulnerable():
        _on_dash_iframe_dodge()
        return
    if _invuln > 0.0:
        return
    if state == State.CLIMB:
        _exit_ladder(true)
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
    if state == State.DEAD:
        return "dodged"
    if is_dash_invulnerable():
        _on_dash_iframe_dodge()
        return "dodged"
    if _invuln > 0.0:
        return "dodged"
    if state == State.CLIMB:
        _exit_ladder(true)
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
    var push_dir := Vector2(float(facing), -0.18)
    if at_pos.x > -900000.0:
        var dx := at_pos.x - global_position.x
        if absf(dx) > 0.5:
            push_dir = Vector2(signf(dx), -0.18)
    _hit_feedback(0.088, 5.0, push_dir, 0.18)
    _spawn_impact_particles(global_position + Vector2(float(facing) * 14.0, -4.0), push_dir, 10, Color(1.0, 0.90, 0.58))
    Juice.ui_shake(2.8, 0.16)
    Sfx.play("parry", -3.0, randf_range(0.97, 1.05))
    GameState.add_offering(face, OFFERING_PARRY)
    GameState.on_parry_success()
    if GameState.has_item("xiangwu") and state != State.DEAD:
        _xiangwu_ready = true
    _spawn_text(label, global_position + Vector2(0.0, -36.0), Color(1.0, 0.88, 0.55))


func _try_daichang_consume() -> bool:
    ## 「代偿」：偏执不少于 3 层时消耗 2 层抵消这次伤害；4 秒内最多一次。
    if state == State.DEAD or _daichang_cd > 0.0 or obsession_stacks < DAICHANG_STACKS or not GameState.has_item("daichang"):
        return false
    _daichang_cd = DAICHANG_CD
    obsession_stacks = maxi(obsession_stacks - DAICHANG_COST, 0)
    EventBus.obsession_changed.emit(obsession_stacks, OBSESSION_MAX)
    _invuln = maxf(_invuln, 0.30)
    _flash = 0.10
    Juice.ui_shake(2.6, 0.16)
    Sfx.play("parry", -7.0, 0.70)
    _spawn_text("代偿!", global_position + Vector2(0.0, -38.0), Color(0.80, 0.86, 0.96))
    return true


func _take_full_hit(amount: int, src_dir: int, _from_pos: Vector2) -> void:
    if _try_daichang_consume():
        return
    if state == State.CLIMB:
        _exit_ladder(true)
    var scaled := int(ceil(amount * (1.0 + 0.08 * obsession_stacks)))
    _cancel_charge()
    _ground_slamming = false
    _mantling = false
    _air_stall_t = 0.0
    if _drop_through_timer <= 0.0:
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
    _attack_empowered = false
    _lunge_left = 0.0
    _recoil_t = 0.0
    _muzzle_t = 0.0
    _spin_shock_t = 0.0
    _cancel_jump_state()
    var hurt_dir := Vector2(-float(src_dir), 0.15) if src_dir != 0 else Vector2(-float(facing), 0.15)
    _hit_feedback(0.05, 4.2, hurt_dir, 0.16)
    Juice.ui_shake(3.4, 0.22)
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
    if value > 0 and _try_daichang_consume():
        return
    hp = maxi(hp - value, 0)
    _flash = 0.12
    EventBus.player_health_changed.emit(hp, max_hp)
    if hp <= 0:
        if state == State.CLIMB:
            _exit_ladder(false)
        _drop_through_timer = 0.0
        _ground_slamming = false
        _mantling = false
        _air_stall_t = 0.0
        set_collision_mask_value(LAYER_ONEWAY_BIT, true)
        state = State.DEAD
        _cancel_jump_state()
        _jump_pressed_tick = _NO_TICK
        _attack_pressed_tick = _NO_TICK
        _dash_pressed_tick = _NO_TICK
        _guard_pressed_tick = _NO_TICK
        _attack_kind = ""
        _cancel_charge()
        _empowered_light = false
        _attack_empowered = false
        _lunge_left = 0.0
        _xiangwu_ready = false
        _xiangwu_pending = false
        _xueyong_t = 0.0
        _xueyong_pending = false
        _dash_invuln = 0.0
        _dash_dodge_triggered = false
        _dash_dodge_flash_t = 0.0
        _dash_ghost_cd = 0.0
        _dash_ghosts.clear()
        _trail_points.clear()
        _trail_ages.clear()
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


func _spawn_dash_ghost() -> void:
    _dash_ghosts.append({
        "pos": global_position,
        "facing": facing,
        "age": 0.0,
        "devout": face == Face.DEVOUT,
    })
    while _dash_ghosts.size() > DASH_GHOST_MAX:
        _dash_ghosts.pop_front()


func _age_dash_ghosts(delta: float) -> void:
    var i := _dash_ghosts.size() - 1
    while i >= 0:
        var g: Dictionary = _dash_ghosts[i]
        var age := float(g.get("age", 0.0)) + delta
        if age >= DASH_GHOST_LIFE:
            _dash_ghosts.remove_at(i)
        else:
            g["age"] = age
        i -= 1


func _draw_dash_ghosts() -> void:
    for g in _dash_ghosts:
        var age := float(g.get("age", 0.0))
        var alpha := clampf(1.0 - age / DASH_GHOST_LIFE, 0.0, 1.0) * 0.42
        if alpha <= 0.01:
            continue
        var offset := (g.get("pos", global_position) as Vector2) - global_position
        var ghost_facing := int(g.get("facing", facing))
        var ghost_tint := Color(0.76, 0.90, 1.0, alpha) if bool(g.get("devout", true)) else Color(1.0, 0.72, 0.74, alpha)
        HeroArt.draw_standing(self, ghost_facing, offset + Vector2(0.0, 17.0), ghost_tint, true)


func _spawn_impact_particles(origin: Vector2, main_dir: Vector2, count: int, base_col: Color) -> void:
    var dir_n := main_dir.normalized() if main_dir.length_squared() > 0.001 else Vector2(float(facing), -0.25).normalized()
    var base_angle := dir_n.angle()
    for i in count:
        var spread := (float(i) / maxf(float(count - 1), 1.0) - 0.5) * 0.92 + randf_range(-0.14, 0.14)
        var spd := randf_range(95.0, 235.0)
        var life := randf_range(0.16, 0.28)
        _impact_particles.append({
            "pos": origin + Vector2(randf_range(-3.0, 3.0), randf_range(-8.0, 4.0)),
            "vel": Vector2(cos(base_angle + spread), sin(base_angle + spread)) * spd,
            "age": 0.0,
            "life": life,
            "size": 2.0 if i % 3 == 0 else 1.5,
            "col": base_col.lightened(0.20) if i % 2 == 0 else base_col,
            "gravity": 460.0,
        })
    while _impact_particles.size() > IMPACT_PARTICLE_MAX:
        _impact_particles.pop_front()


func _spawn_slam_dust(origin: Vector2) -> void:
    var dust_col := Color(0.86, 0.80, 0.68, 0.92)
    for side: float in [-1.0, 1.0]:
        for i in 5:
            var spd := 64.0 + float(i) * 28.0
            _impact_particles.append({
                "pos": origin + Vector2(side * (4.0 + float(i) * 2.0), -1.0),
                "vel": Vector2(side * spd, -24.0 - float(i % 3) * 18.0),
                "age": 0.0,
                "life": 0.20 + float(i % 2) * 0.06,
                "size": 2.0,
                "col": dust_col,
                "gravity": 260.0,
            })
    while _impact_particles.size() > IMPACT_PARTICLE_MAX:
        _impact_particles.pop_front()


func _age_impact_particles(delta: float) -> void:
    var i := _impact_particles.size() - 1
    while i >= 0:
        var p: Dictionary = _impact_particles[i]
        var age := float(p.get("age", 0.0)) + delta
        var life := float(p.get("life", 0.2))
        if age >= life:
            _impact_particles.remove_at(i)
        else:
            var vel: Vector2 = p.get("vel", Vector2.ZERO)
            vel.y += float(p.get("gravity", 420.0)) * delta
            vel.x = move_toward(vel.x, 0.0, 320.0 * delta)
            p["vel"] = vel
            p["pos"] = (p.get("pos", global_position) as Vector2) + vel * delta
            p["age"] = age
        i -= 1


func _draw_impact_particles() -> void:
    for p in _impact_particles:
        var age := float(p.get("age", 0.0))
        var life := maxf(float(p.get("life", 0.2)), 0.001)
        var alpha := clampf(1.0 - age / life, 0.0, 1.0)
        var col: Color = p.get("col", Color.WHITE)
        col.a *= alpha
        var rel := (p.get("pos", global_position) as Vector2) - global_position
        var sz := float(p.get("size", 2.0))
        draw_rect(Rect2(roundf(rel.x), roundf(rel.y), sz, sz), col)


func _draw_ground_slam_fx() -> void:
    if _ground_slamming:
        var streak_col := Color(1.0, 0.88, 0.56, 0.82) if face == Face.DEVOUT else Color(1.0, 0.46, 0.28, 0.85)
        for i in 3:
            var sx := float(i - 1) * 5.0
            draw_line(Vector2(sx, -24.0 - float(i % 2) * 8.0), Vector2(sx, 14.0), streak_col, 1.5)
    if _slam_fx_t <= 0.0:
        return
    var progress := 1.0 - clampf(_slam_fx_t / GROUND_SLAM_FX_TIME, 0.0, 1.0)
    var alpha := 1.0 - progress
    var origin := _slam_fx_pos - global_position
    var span := roundf(14.0 + (GROUND_SLAM_RADIUS - 8.0) * progress)
    var wave_col := Color(1.0, 0.88, 0.52, alpha * 0.88) if face == Face.DEVOUT else Color(1.0, 0.52, 0.32, alpha * 0.88)
    draw_rect(Rect2(roundf(origin.x - span), roundf(origin.y - 2.0), span * 2.0, 2.0), wave_col)
    draw_arc(origin, span * 0.68, PI + 0.18, TAU - 0.18, 14, Color(1.0, 0.95, 0.80, alpha * 0.65), 1.6)


func _age_trail(delta: float) -> void:
    var i := _trail_ages.size() - 1
    while i >= 0:
        _trail_ages[i] += delta
        if _trail_ages[i] >= TRAIL_LIFE:
            _trail_ages.remove_at(i)
            _trail_points.remove_at(i)
        i -= 1


func _update_trail(delta: float) -> void:
    _age_trail(delta)
    if _charging and face == Face.DEFIANT and absf(velocity.x) > 24.0:
        _trail_points.append(global_position)
        _trail_ages.append(0.0)
        while _trail_points.size() > TRAIL_MAX_POINTS:
            _trail_points.pop_front()
            _trail_ages.pop_front()


func _draw() -> void:
    if state == State.DEAD:
        # 倒地仍使用同一张立绘：以脚底为轴朝面向倒下并压暗，不再退回灰盒矩形。
        draw_set_transform(Vector2(0.0, 6.0) + _jitter, PI * 0.5, Vector2(float(facing), 1.0))
        draw_texture_rect(
            HeroArt.TEXTURE,
            Rect2(-HeroArt.SIZE.x * 0.5, -HeroArt.SIZE.y, HeroArt.SIZE.x, HeroArt.SIZE.y),
            false,
            HeroArt.FALLEN_TINT
        )
        draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
        return

    if is_respawn_blink_hidden():
        # 坠落回拉后的整副角色闪烁：暗相位整帧不绘制，与普通受击无敌的半透明区分。
        return

    _draw_dash_ghosts()
    _draw_charge_trail()
    _draw_double_jump_fx()
    _draw_ground_slam_fx()
    _draw_impact_particles()
    _draw_lunge_streaks()
    _draw_recoil_streaks()
    draw_rect(Rect2(-9, 16, 18, 3), Color(0.0, 0.0, 0.0, 0.35))
    # 手绘立绘/逐帧精灵表用于主角身体；武器层优先读外部像素序列帧，未提供时回退程序武器并跟随动作姿态。
    var hit_flash := _flash > 0.0
    var hero_tint := Color.WHITE if hit_flash else HeroArt.tint_for_face(face == Face.DEVOUT)
    var dash_iframe := is_dash_invulnerable()
    if not hit_flash and dash_iframe:
        hero_tint = hero_tint.lerp(Color(0.84, 0.94, 1.0, 1.0), 0.35)
        hero_tint.a = 0.50
    elif not hit_flash and _invuln > 0.0:
        hero_tint.a = 0.75
    var feet := Vector2(0.0, 17.0) + _jitter
    HeroArt.draw_body(self, _hero_anim, facing, feet, hero_tint, hit_flash)
    var drew_weapon_sprite := HeroArt.draw_weapon_layer(self, _hero_anim, facing, feet, hero_tint, hit_flash)
    draw_set_transform(_jitter, 0.0, Vector2.ONE)
    if _dash_dodge_flash_t > 0.0:
        var df := clampf(_dash_dodge_flash_t / 0.14, 0.0, 1.0)
        draw_arc(Vector2(0.0, -4.0), 16.0 + 10.0 * (1.0 - df), 0.0, TAU, 20, Color(0.76, 0.92, 1.0, 0.75 * df), 1.6)

    if face == Face.DEVOUT:
        draw_arc(Vector2(0, -26) + _hero_anim.body_offset_px(), 8.5, 0.0, TAU, 16, Color(0.95, 0.82, 0.40, 0.75), 1.5)
        if not drew_weapon_sprite:
            _draw_staff()
    else:
        draw_arc(Vector2(0, -26) + _hero_anim.body_offset_px(), 8.5, PI + 0.35, TAU - 0.35, 12, Color(0.85, 0.30, 0.22, 0.85), 1.5)
        if not drew_weapon_sprite:
            _draw_blades()

    if _charging:
        _draw_charge_aura()
        _draw_charge_flash()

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
        var center := Vector2(facing * 4.0, -2.0)
        if _attack_kind == "blade" and _attack_empowered:
            # 强化普攻：更宽、更亮的金色三层斩弧，压过普通双刀的小红弧。
            draw_arc(center, _swing_radius + 4.0, a0 - 0.08, a1 + 0.08, 16, Color(1.0, 0.52, 0.22, 0.82), 5.5)
            draw_arc(center, _swing_radius, a0 - 0.13, a1 + 0.13, 16, Color(1.0, 0.94, 0.72, 0.96), 2.8)
            draw_arc(center, _swing_radius - 7.0, a0 + 0.12, a1 - 0.12, 12, Color(1.0, 0.76, 0.38, 0.7), 1.8)
        elif _attack_kind == "axe" and _heavy_stage > 0:
            # 蓄力重击：在斧刃主弧之外叠能量弧与向外的金色冲击线。
            var extra := 3.0 * float(_heavy_stage)
            draw_arc(center, _swing_radius + extra, a0 - 0.10, a1 + 0.10, 18, Color(1.0, 0.90, 0.56, 0.58), 1.5 + 0.6 * _heavy_stage)
            for j in range(-2, 3):
                var angle := float(j) * 0.32
                var ray_dir := Vector2(facing * cos(angle), sin(angle))
                var inner := center + ray_dir * (_swing_radius - 2.0)
                var outer := center + ray_dir * (_swing_radius + 7.0 + 4.0 * float(_heavy_stage))
                draw_line(inner, outer, Color(1.0, 0.93, 0.68, 0.86), 1.5)
            draw_arc(center, _swing_radius, a0, a1, 12, Color(1.0, 0.98, 0.86, 0.95), 3.5 + 0.5 * _heavy_stage)
        elif _attack_kind == "dual_heavy":
            draw_arc(center, _swing_radius + 5.0, a0 - 0.10, a1 + 0.10, 16, Color(1.0, 0.84, 0.58, 0.72), 2.0)
        else:
            draw_arc(center, _swing_radius, a0, a1, 12, _swing_color, 3.0)
    if _spin_t > 0.0:
        var ang := _spin_t * 24.0
        for i in 2:
            var start := ang + float(i) * PI
            draw_arc(Vector2.ZERO, SPIN_RADIUS * 0.82, start, start + 1.6, 8, Color(1.0, 0.55, 0.32, 0.9), 3.0)
            draw_arc(Vector2.ZERO, SPIN_RADIUS * 0.55, start + PI, start + PI + 1.2, 8, Color(1.0, 0.82, 0.6, 0.65), 2.0)
    if _spin_shock_t > 0.0:
        var shock_t := 1.0 - clampf(_spin_shock_t / 0.20, 0.0, 1.0)
        var shock_r := SPIN_RADIUS * (0.4 + 0.72 * shock_t)
        draw_arc(Vector2.ZERO, shock_r, 0.0, TAU, 28, Color(1.0, 0.76, 0.46, 1.0 - shock_t), 2.0 + 1.5 * (1.0 - shock_t))
        draw_arc(Vector2.ZERO, shock_r * 0.72, PI * 0.2, PI * 1.2, 12, Color(1.0, 0.95, 0.82, 0.65 * (1.0 - shock_t)), 1.2)
    if _burst_t > 0.0:
        var t := 1.0 - (_burst_t / 0.22)
        var r := _burst_radius * (0.4 + 0.6 * t)
        draw_arc(Vector2.ZERO, r, 0.0, TAU, 24, Color(1.0, 0.9, 0.7, 1.0 - t), 2.0)
    _draw_muzzle_flash()
    draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_charge_aura() -> void:
    var pulse := 0.5 + 0.5 * sin(_anim_t * 21.0)
    if face == Face.DEVOUT:
        var ratio := clampf(_charge_time / AXE_CHARGE_STAGE_2, 0.0, 1.0)
        var ring := Color(1.0, 0.72 + 0.15 * ratio, 0.30 + 0.22 * ratio, 0.30 + 0.28 * ratio)
        draw_arc(Vector2(0.0, -8.0), 20.0 + 2.0 * pulse + 2.0 * _charge_stage, 0.0, TAU, 24, ring, 1.5)
        if _charge_stage >= 1:
            var swirl := _anim_t * 2.4
            draw_arc(Vector2(0.0, -8.0), 26.0 + 2.0 * pulse, swirl, swirl + 1.55, 10, Color(1.0, 0.93, 0.66, 0.72), 1.8)
            draw_arc(Vector2(0.0, -8.0), 26.0 + 2.0 * pulse, swirl + PI, swirl + PI + 1.55, 10, Color(1.0, 0.93, 0.66, 0.72), 1.8)
        if _charge_stage >= 2:
            for i in 4:
                var ang := _anim_t * 5.0 + float(i) * PI * 0.5
                var gp := Vector2(cos(ang) * 27.0, -8.0 + sin(ang) * 12.0)
                draw_circle(gp, 1.4 + 0.8 * pulse, Color(1.0, 0.95, 0.72, 0.62 + 0.3 * pulse))
    else:
        draw_arc(Vector2(0.0, -8.0), 21.0 + 2.0 * pulse, 0.0, TAU, 24, Color(1.0, 0.48, 0.22, 0.32 + 0.24 * pulse), 1.8)
        draw_arc(Vector2(0.0, -8.0), 26.0 + 3.0 * pulse, -2.75, -0.55, 10, Color(1.0, 0.74, 0.34, 0.62), 1.6)
        draw_arc(Vector2(0.0, -8.0), 26.0 + 3.0 * pulse, PI - 2.75, PI - 0.55, 10, Color(1.0, 0.74, 0.34, 0.62), 1.6)


func _draw_charge_flash() -> void:
    if _charge_flash_t <= 0.0:
        return
    var f := charge_flash_strength()
    var t := 1.0 - f
    var col := _charge_flash_color
    var maxed := face == Face.DEVOUT and _charge_flash_stage >= 2
    var center := Vector2(facing * 16.0, -34.0) if face == Face.DEVOUT else Vector2(facing * 6.0, -14.0)
    var size_mul := 1.25 if maxed else 1.0
    var halo_r := (18.0 + 24.0 * t) * size_mul
    draw_circle(center, halo_r, Color(col.r, col.g, col.b, 0.22 * f))
    draw_circle(center, halo_r * 0.52, Color(1.0, 0.94, 0.80, 0.34 * f))
    draw_arc(center, (8.0 + 34.0 * t) * size_mul, 0.0, TAU, 30, Color(col.r, col.g, col.b, f), 2.0 + 1.5 * f)
    if maxed:
        draw_arc(center, (18.0 + 40.0 * t) * size_mul, 0.0, TAU, 32, Color(1.0, 0.97, 0.84, 0.68 * f), 1.6)
    var rays := 8 if maxed else 4
    var long_len := (12.0 + 19.0 * t) * size_mul
    for i in rays:
        var ang := TAU * float(i) / float(rays) + _anim_t * 0.6
        var dv := Vector2(cos(ang), sin(ang))
        var inner := 2.5 + 2.0 * t
        var outer := long_len * (1.0 if i % 2 == 0 else 0.64)
        draw_line(center + dv * inner, center + dv * outer, Color(1.0, 0.97, 0.87, 0.15 + 0.85 * f), 2.0 if maxed else 1.5)
    draw_circle(center, 2.0 + 4.5 * f, Color(1.0, 1.0, 0.96, minf(1.0, f + 0.2)))


func _draw_charge_trail() -> void:
    var count := _trail_points.size()
    if count < 2:
        return
    # 一条连续的纯色残影带：尾尖窄、靠身体渐宽；每一段都是同一种颜色、同一不透明度。
    # 不按年龄改 alpha、不画多层矩形/圆，旧点到期直接裁掉，所以不会叠出渐变或深浅条纹。
    for i in range(1, count):
        var a := _trail_points[i - 1] - global_position + Vector2(0.0, -7.0)
        var b := _trail_points[i] - global_position + Vector2(0.0, -7.0)
        var tangent := b - a
        if tangent.length_squared() < 0.0001:
            continue
        var normal := Vector2(-tangent.y, tangent.x).normalized()
        var u0 := float(i - 1) / float(count - 1)
        var u1 := float(i) / float(count - 1)
        var half0 := lerpf(TRAIL_TIP_HALF, TRAIL_BODY_HALF, pow(u0, 0.85))
        var half1 := lerpf(TRAIL_TIP_HALF, TRAIL_BODY_HALF, pow(u1, 0.85))
        draw_colored_polygon(PackedVector2Array([
            a + normal * half0, b + normal * half1,
            b - normal * half1, a - normal * half0,
        ]), TRAIL_COLOR)


func _draw_double_jump_fx() -> void:
    if _double_jump_fx_t <= 0.0:
        return
    var progress := 1.0 - clampf(_double_jump_fx_t / DOUBLE_JUMP_FX_TIME, 0.0, 1.0)
    var alpha := 1.0 - progress
    var origin := _double_jump_fx_pos - global_position
    var ring_w := roundf(10.0 + 18.0 * progress)
    var ring_h := roundf(maxf(2.0, 4.0 - 2.0 * progress))
    var core_col := Color(1.0, 0.94, 0.76, alpha * 0.9) if face == Face.DEVOUT else Color(1.0, 0.68, 0.54, alpha * 0.9)
    var rim_col := Color(0.95, 0.80, 0.44, alpha * 0.72) if face == Face.DEVOUT else Color(0.92, 0.36, 0.24, alpha * 0.72)
    draw_rect(Rect2(roundf(origin.x - ring_w * 0.5), roundf(origin.y - ring_h * 0.5), ring_w, ring_h), rim_col, false, 1.0)
    draw_rect(Rect2(roundf(origin.x - ring_w * 0.32), roundf(origin.y - 1.0), maxf(2.0, roundf(ring_w * 0.64)), 2.0), core_col)
    for i in 4:
        var side := -1.0 if i < 2 else 1.0
        var tier := 1.0 if i % 2 == 0 else 0.55
        var px := roundf(origin.x + side * (5.0 + 13.0 * progress * tier))
        var py := roundf(origin.y + (1.0 + 4.0 * progress) * tier)
        draw_rect(Rect2(px, py, 2.0, 2.0), core_col)


func _draw_lunge_streaks() -> void:
    if _attack_kind != "dual_heavy" or _lunge_left <= 0.0:
        return
    var k := clampf(1.0 - _lunge_left / DUAL_LUNGE_DISTANCE, 0.0, 1.0)
    for i in 5:
        var y := -23.0 + float(i) * 6.0
        var length := 16.0 + 22.0 * k + float(i % 3) * 6.0
        var start := Vector2(-facing * 8.0, y)
        var finish := Vector2(-facing * (8.0 + length), y + 1.0)
        # 突刺速度线沿用残影的同一朱红纯色，突刺中也保持干净的剪影。
        draw_line(start, finish, TRAIL_COLOR, 1.5 if i % 2 == 0 else 1.0)


func _draw_recoil_streaks() -> void:
    if _recoil_t <= 0.0 or (_attack_kind != "beam" and _attack_kind != "spin"):
        return
    var rk := clampf(_recoil_t / maxf(_recoil_max, 0.001), 0.0, 1.0)
    for i in 3:
        var y := -24.0 + float(i) * 8.0
        var start := Vector2(facing * (12.0 + float(i) * 3.0), y)
        var finish := Vector2(facing * (24.0 + float(i) * 6.0 + 12.0 * rk), y)
        draw_line(start, finish, Color(1.0, 0.92, 0.68, 0.55 * rk), 1.5)


func _draw_muzzle_flash() -> void:
    if _muzzle_t <= 0.0:
        return
    var m := clampf(_muzzle_t / MUZZLE_FLASH_TIME, 0.0, 1.0)
    var mc := Vector2(facing * 28.0, -12.0)
    draw_circle(mc, 2.0 + 5.0 * m, Color(1.0, 0.94, 0.72, 0.78 * m))
    for i in 3:
        var ang := float(i - 1) * 0.50
        var dv := Vector2(facing * cos(ang), sin(ang))
        draw_line(mc + dv * 3.0, mc + dv * (12.0 + 17.0 * m), Color(1.0, 0.93, 0.68, 0.92 * m), 2.0)


func _draw_staff() -> void:
    var pose := _hero_anim.weapon_pose()
    var off: Vector2 = pose.get("offset", Vector2.ZERO)
    var angle: float = float(pose.get("angle", 0.0)) * float(facing)
    var dir_x := float(facing)
    var pivot := Vector2(dir_x * 10.0, -4.0) + Vector2(off.x * dir_x, off.y)

    var base: Vector2 = pivot + Vector2(dir_x * 2.0, 21.0).rotated(angle)
    var top: Vector2 = pivot + Vector2(dir_x * 2.0, -26.0).rotated(angle)
    draw_line(top, base, Color(0.85, 0.68, 0.34), 2.0)
    var tip_local := Vector2(dir_x * 2.0, -25.0)
    var pts := PackedVector2Array([
        pivot + (tip_local + Vector2(-dir_x * 1.0, -3.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 12.0, -4.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 16.0, 4.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 9.0, 9.0)).rotated(angle),
        pivot + (tip_local + Vector2(-dir_x * 1.0, 5.0)).rotated(angle),
    ])
    draw_colored_polygon(pts, Color(0.92, 0.92, 0.88))
    draw_line(
        pivot + (tip_local + Vector2(dir_x * 12.0, -4.0)).rotated(angle),
        pivot + (tip_local + Vector2(dir_x * 16.0, 4.0)).rotated(angle),
        Color(1.0, 1.0, 1.0, 0.9),
        1.0
    )
    var collar: Vector2 = pivot + (tip_local + Vector2(0.0, 0.5)).rotated(angle)
    draw_rect(Rect2(collar.x - 2.0, collar.y - 2.0, 4.0, 4.0), Color(0.78, 0.58, 0.25))
    var glow := 0.65 + 0.35 * sin(_anim_t * 5.0)
    var gem: Vector2 = pivot + (tip_local + Vector2(0.0, -5.0)).rotated(angle)
    draw_circle(gem, 2.8, Color(1.0, 0.88, 0.48, 0.30 + 0.25 * glow))
    draw_circle(gem, 1.4, Color(1.0, 0.96, 0.78))


func _draw_blades() -> void:
    var pose := _hero_anim.weapon_pose()
    var main_off: Vector2 = pose.get("main_offset", Vector2.ZERO)
    var off_off: Vector2 = pose.get("off_offset", Vector2.ZERO)
    var main_ang: float = float(pose.get("main_angle", 0.0)) * float(facing)
    var off_ang: float = float(pose.get("off_angle", 0.0)) * float(facing)

    var steel := Color(0.93, 0.90, 0.84)
    var edge := Color(1.0, 0.55, 0.30)
    var h1 := Vector2(facing * 9.0, -1.0) + Vector2(main_off.x * float(facing), main_off.y)
    var t1 := h1 + Vector2(facing * 15.0, -10.0).rotated(main_ang)
    var h2 := Vector2(-facing * 7.0, 2.0) + Vector2(off_off.x * float(facing), off_off.y)
    var t2 := h2 + Vector2(facing * 11.0, 11.0).rotated(off_ang)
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
