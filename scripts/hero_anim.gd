extends RefCounted
class_name HeroAnim
## 主角分层动作状态机（身体动作 + 双武器动作）。
## 由玩法状态（地面/速度/招式/换面）驱动，不直接读输入；战斗 Player 与大厅 HubAvatar 共用。
## 当 assets/sprites/player/anim/ 下放入对应精灵表时自动播放逐帧动画；
## 未放美术帧时自动回退到 HeroArt 母版 + 整像素跑跳/持武姿态偏移。

const WEAPON_AXE: StringName = &"axe"
const WEAPON_DUAL: StringName = &"dual"

const CLIP_IDLE: StringName = &"idle"
const CLIP_RUN: StringName = &"run"
const CLIP_JUMP_UP: StringName = &"jump_up"
const CLIP_JUMP_FALL: StringName = &"jump_fall"
const CLIP_DASH: StringName = &"dash"
const CLIP_HURT: StringName = &"hurt"
const CLIP_DEAD: StringName = &"dead"

const WCLIP_IDLE: StringName = &"idle"
const WCLIP_RUN: StringName = &"run"
const WCLIP_JUMP_UP: StringName = &"jump_up"
const WCLIP_JUMP_FALL: StringName = &"jump_fall"
const WCLIP_CHARGE: StringName = &"charge"
const WCLIP_ATTACK_LIGHT: StringName = &"attack_light"
const WCLIP_ATTACK_HEAVY: StringName = &"attack_heavy"
const WCLIP_BLOCK: StringName = &"block"
const WCLIP_PARRY: StringName = &"parry"
const WCLIP_SKILL: StringName = &"skill"
const WCLIP_DASH: StringName = &"dash"
const WCLIP_HURT: StringName = &"hurt"
const WCLIP_DEAD: StringName = &"dead"

## 默认动画节拍（无 manifest.json 覆盖时生效）
const DEFAULT_BODY_SPECS := {
    CLIP_IDLE: {"fps": 6.0, "loop": true, "frames": 4},
    CLIP_RUN: {"fps": 10.0, "loop": true, "frames": 6},
    CLIP_JUMP_UP: {"fps": 10.0, "loop": false, "frames": 2},
    CLIP_JUMP_FALL: {"fps": 10.0, "loop": true, "frames": 2},
    CLIP_DASH: {"fps": 16.0, "loop": false, "frames": 2},
    CLIP_HURT: {"fps": 12.0, "loop": false, "frames": 2},
    CLIP_DEAD: {"fps": 6.0, "loop": false, "frames": 1},
}

const DEFAULT_WEAPON_SPECS := {
    WCLIP_IDLE: {"fps": 6.0, "loop": true, "frames": 4},
    WCLIP_RUN: {"fps": 10.0, "loop": true, "frames": 6},
    WCLIP_JUMP_UP: {"fps": 10.0, "loop": false, "frames": 2},
    WCLIP_JUMP_FALL: {"fps": 10.0, "loop": true, "frames": 2},
    WCLIP_CHARGE: {"fps": 10.0, "loop": true, "frames": 4},
    WCLIP_ATTACK_LIGHT: {"fps": 16.0, "loop": false, "frames": 4},
    WCLIP_ATTACK_HEAVY: {"fps": 14.0, "loop": false, "frames": 5},
    WCLIP_BLOCK: {"fps": 8.0, "loop": true, "frames": 2},
    WCLIP_PARRY: {"fps": 16.0, "loop": false, "frames": 3},
    WCLIP_SKILL: {"fps": 14.0, "loop": false, "frames": 4},
    WCLIP_DASH: {"fps": 16.0, "loop": false, "frames": 2},
    WCLIP_HURT: {"fps": 12.0, "loop": false, "frames": 2},
    WCLIP_DEAD: {"fps": 6.0, "loop": false, "frames": 1},
}

const RUN_SPEED_THRESHOLD := 12.0
const JUMP_VY_THRESHOLD := -15.0

var body_clip: StringName = CLIP_IDLE
var weapon_set: StringName = WEAPON_AXE
var weapon_clip: StringName = WCLIP_IDLE

var body_time: float = 0.0
var weapon_time: float = 0.0
var body_frame: int = 0
var weapon_frame: int = 0

var _charge_stage: int = 0
var _swing_ratio: float = 0.0
var _use_idle_bob: bool = false


func reset(devout: bool = true) -> void:
    body_clip = CLIP_IDLE
    weapon_set = WEAPON_AXE if devout else WEAPON_DUAL
    weapon_clip = WCLIP_IDLE
    body_time = 0.0
    weapon_time = 0.0
    body_frame = 0
    weapon_frame = 0
    _charge_stage = 0
    _swing_ratio = 0.0


func update(delta: float, params: Dictionary) -> void:
    var devout: bool = bool(params.get("devout", true))
    var next_weapon_set: StringName = WEAPON_AXE if devout else WEAPON_DUAL
    var next_body: StringName = _resolve_body_clip(params)
    var next_weapon: StringName = _resolve_weapon_clip(params, next_body, devout)

    _charge_stage = int(params.get("charge_stage", 0))
    _swing_ratio = clampf(float(params.get("swing_ratio", 0.0)), 0.0, 1.0)
    _use_idle_bob = bool(params.get("idle_bob", false))

    if next_body != body_clip:
        body_clip = next_body
        body_time = 0.0
    else:
        body_time += maxf(delta, 0.0)

    if next_weapon_set != weapon_set or next_weapon != weapon_clip:
        weapon_set = next_weapon_set
        weapon_clip = next_weapon
        weapon_time = 0.0
    else:
        weapon_time += maxf(delta, 0.0)

    var body_spec := _get_body_spec(body_clip)
    body_frame = _sample_frame(body_time, float(body_spec["fps"]), int(body_spec["frames"]), bool(body_spec["loop"]))

    var weapon_spec := _get_weapon_spec(weapon_set, weapon_clip)
    weapon_frame = _sample_frame(weapon_time, float(weapon_spec["fps"]), int(weapon_spec["frames"]), bool(weapon_spec["loop"]))


func _resolve_body_clip(params: Dictionary) -> StringName:
    if bool(params.get("dead", false)):
        return CLIP_DEAD
    if bool(params.get("hurt", false)):
        return CLIP_HURT
    if bool(params.get("dash", false)):
        return CLIP_DASH
    var on_floor: bool = bool(params.get("on_floor", true))
    var vy: float = float(params.get("vy", 0.0))
    if not on_floor:
        return CLIP_JUMP_UP if vy < JUMP_VY_THRESHOLD else CLIP_JUMP_FALL
    var vx: float = absf(float(params.get("vx", 0.0)))
    var moving: bool = bool(params.get("moving", false))
    if moving or vx > RUN_SPEED_THRESHOLD:
        return CLIP_RUN
    return CLIP_IDLE


func _resolve_weapon_clip(params: Dictionary, resolved_body: StringName, devout: bool) -> StringName:
    if resolved_body == CLIP_DEAD:
        return WCLIP_DEAD
    if resolved_body == CLIP_HURT:
        return WCLIP_HURT
    if resolved_body == CLIP_DASH:
        return WCLIP_DASH
    if bool(params.get("blocking", false)):
        return WCLIP_BLOCK
    if bool(params.get("parrying", false)):
        return WCLIP_PARRY
    var attack_kind: String = str(params.get("attack_kind", ""))
    if attack_kind != "":
        if attack_kind == "beam" or attack_kind == "spin":
            return WCLIP_SKILL
        if attack_kind == "axe" or attack_kind == "dual_heavy":
            return WCLIP_ATTACK_HEAVY
        return WCLIP_ATTACK_LIGHT
    if bool(params.get("charging", false)):
        return WCLIP_CHARGE
    if resolved_body == CLIP_JUMP_UP:
        return WCLIP_JUMP_UP
    if resolved_body == CLIP_JUMP_FALL:
        return WCLIP_JUMP_FALL
    if resolved_body == CLIP_RUN:
        return WCLIP_RUN
    return WCLIP_IDLE if devout or not devout else WCLIP_IDLE


func _get_body_spec(clip: StringName) -> Dictionary:
    var meta := HeroArt.clip_meta("body", clip)
    if not meta.is_empty():
        return meta
    return DEFAULT_BODY_SPECS.get(clip, DEFAULT_BODY_SPECS[CLIP_IDLE])


func _get_weapon_spec(wset: StringName, clip: StringName) -> Dictionary:
    var meta := HeroArt.clip_meta("weapon_" + String(wset), clip)
    if not meta.is_empty():
        return meta
    return DEFAULT_WEAPON_SPECS.get(clip, DEFAULT_WEAPON_SPECS[WCLIP_IDLE])


static func _sample_frame(elapsed: float, fps: float, frame_count: int, loop: bool) -> int:
    var count := maxi(frame_count, 1)
    if count == 1 or fps <= 0.0:
        return 0
    var idx := int(floorf(elapsed * fps))
    if loop:
        return posmod(idx, count)
    return clampi(idx, 0, count - 1)


func body_offset_px() -> Vector2:
    ## 回退母版使用时的整像素位移（不缩放、不产生半像素模糊）。
    match body_clip:
        CLIP_RUN:
            # 6 帧步态起伏：0, -1, -2, 0, -1, -2
            var pattern := [0.0, -1.0, -2.0, 0.0, -1.0, -2.0]
            return Vector2(0.0, pattern[posmod(body_frame, pattern.size())])
        CLIP_JUMP_UP:
            return Vector2(0.0, -2.0)
        CLIP_JUMP_FALL:
            return Vector2(0.0, 1.0)
        CLIP_DASH:
            return Vector2(0.0, -1.0)
        CLIP_IDLE:
            if _use_idle_bob:
                var y_bob := -1.0 if posmod(body_frame, 4) >= 2 else 0.0
                return Vector2(0.0, y_bob)
            return Vector2.ZERO
        _:
            return Vector2.ZERO


func weapon_pose() -> Dictionary:
    ## 输出两种武器在当前动作下的整像素挂点偏移与摆动角（朝右为基准，绘制时按 facing 镜像）。
    var body_off := body_offset_px()
    if weapon_set == WEAPON_AXE:
        return _axe_pose(body_off)
    return _dual_pose(body_off)


func _axe_pose(body_off: Vector2) -> Dictionary:
    var offset := body_off
    var angle := 0.0
    match weapon_clip:
        WCLIP_RUN:
            var bob := [-1.0, 0.0, 1.0, 0.0, -1.0, 0.0]
            var tilt := [-0.14, -0.06, 0.08, 0.14, 0.04, -0.08]
            var i := posmod(weapon_frame, bob.size())
            offset += Vector2(bob[i], -1.0)
            angle = tilt[i]
        WCLIP_JUMP_UP:
            offset += Vector2(-1.0, -2.0)
            angle = -0.26
        WCLIP_JUMP_FALL:
            offset += Vector2(1.0, 1.0)
            angle = 0.22
        WCLIP_CHARGE:
            var stage := clampi(_charge_stage, 0, 2)
            offset += Vector2(-2.0 - float(stage), -2.0)
            angle = -0.35 - 0.14 * float(stage)
        WCLIP_ATTACK_LIGHT:
            angle = lerpf(-0.55, 1.05, _swing_ratio)
            offset += Vector2(2.0, 0.0)
        WCLIP_ATTACK_HEAVY:
            angle = lerpf(-0.95, 1.35, _swing_ratio)
            offset += Vector2(3.0, -1.0)
        WCLIP_BLOCK:
            offset += Vector2(3.0, -1.0)
            angle = 0.18
        WCLIP_SKILL:
            offset += Vector2(4.0, -2.0)
            angle = 1.45
        WCLIP_DASH:
            offset += Vector2(-3.0, 0.0)
            angle = -0.35
        _:
            offset += Vector2(0.0, 0.0)
            angle = 0.0
    return {
        "offset": offset.round(),
        "angle": angle,
    }


func _dual_pose(body_off: Vector2) -> Dictionary:
    var main_off := body_off
    var off_off := body_off
    var main_ang := 0.0
    var off_ang := 0.0
    match weapon_clip:
        WCLIP_RUN:
            var swing := [-2.0, -1.0, 1.0, 2.0, 1.0, -1.0]
            var i := posmod(weapon_frame, swing.size())
            main_off += Vector2(swing[i], -1.0)
            off_off += Vector2(-swing[i], 0.0)
            main_ang = swing[i] * 0.10
            off_ang = -swing[i] * 0.12
        WCLIP_JUMP_UP:
            main_off += Vector2(1.0, -3.0)
            off_off += Vector2(-1.0, -2.0)
            main_ang = -0.32
            off_ang = 0.28
        WCLIP_JUMP_FALL:
            main_off += Vector2(2.0, 1.0)
            off_off += Vector2(-2.0, 2.0)
            main_ang = 0.25
            off_ang = -0.25
        WCLIP_CHARGE:
            main_off += Vector2(-2.0, -1.0)
            off_off += Vector2(-3.0, 1.0)
            main_ang = -0.40
            off_ang = 0.45
        WCLIP_ATTACK_LIGHT:
            main_ang = lerpf(-0.65, 0.95, _swing_ratio)
            off_ang = lerpf(0.55, -0.75, _swing_ratio)
            main_off += Vector2(2.0, -1.0)
        WCLIP_ATTACK_HEAVY:
            main_ang = 0.18
            off_ang = -0.18
            main_off += Vector2(4.0, -1.0)
            off_off += Vector2(3.0, 1.0)
        WCLIP_PARRY:
            main_off += Vector2(3.0, -2.0)
            off_off += Vector2(2.0, -1.0)
            main_ang = -0.55
            off_ang = 0.55
        WCLIP_SKILL:
            var spin := weapon_time * 18.0
            main_ang = spin
            off_ang = spin + PI
        WCLIP_DASH:
            main_off += Vector2(-2.0, 0.0)
            off_off += Vector2(-3.0, 1.0)
            main_ang = -0.35
            off_ang = 0.35
        _:
            pass
    return {
        "main_offset": main_off.round(),
        "main_angle": main_ang,
        "off_offset": off_off.round(),
        "off_angle": off_ang,
    }
