extends Node
## 主角动作框架无头测试：验证跑跳状态迁移、顺逆双武器姿态切换与外部精灵表加载/回退。
## 运行：godot --headless --path . res://tests/hero_anim_test.tscn

var _failures: Array[String] = []


func _ready() -> void:
    _test_locomotion_transitions()
    _test_dual_weapon_poses()
    _test_manifest_hot_reload_and_fallback()
    _finish()


func _test_locomotion_transitions() -> void:
    var anim := HeroAnim.new()
    anim.reset(true)

    anim.update(0.1, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true})
    _check(anim.body_clip == HeroAnim.CLIP_IDLE, "地面静止进入 idle")
    _check(anim.weapon_set == HeroAnim.WEAPON_AXE, "顺面默认持长柄斧 (axe)")

    anim.update(0.12, {"on_floor": true, "vx": 120.0, "vy": 0.0, "devout": true})
    _check(anim.body_clip == HeroAnim.CLIP_RUN, "地面水平移动进入 run")
    _check(anim.weapon_clip == HeroAnim.WCLIP_RUN, "移动时武器同步进入 run 持握")

    var start_frame := anim.body_frame
    anim.update(0.25, {"on_floor": true, "vx": 120.0, "vy": 0.0, "devout": true})
    _check(anim.body_frame != start_frame, "持续奔跑推进动画帧")

    anim.update(0.05, {"on_floor": false, "vx": 120.0, "vy": -260.0, "devout": true})
    _check(anim.body_clip == HeroAnim.CLIP_JUMP_UP, "离地上升进入 jump_up")
    _check(anim.body_offset_px().y < 0.0, "起跳回退偏移向上抬起")

    anim.update(0.05, {"on_floor": false, "vx": 120.0, "vy": 180.0, "devout": true})
    _check(anim.body_clip == HeroAnim.CLIP_JUMP_FALL, "空中下落进入 jump_fall")
    _check(anim.body_offset_px().y > 0.0, "下落回退偏移向下沉坠")

    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true, "dash": true})
    _check(anim.body_clip == HeroAnim.CLIP_DASH, "冲刺状态进入 dash")

    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true, "hurt": true})
    _check(anim.body_clip == HeroAnim.CLIP_HURT, "受击状态进入 hurt")

    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true, "dead": true})
    _check(anim.body_clip == HeroAnim.CLIP_DEAD, "死亡状态进入 dead")


func _test_dual_weapon_poses() -> void:
    var anim := HeroAnim.new()
    anim.reset(true)

    # 顺面长柄斧：待机 vs 蓄力 vs 重击
    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true})
    var axe_idle := anim.weapon_pose()
    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true, "charging": true, "charge_stage": 2})
    var axe_charge := anim.weapon_pose()
    _check(anim.weapon_clip == HeroAnim.WCLIP_CHARGE, "顺面蓄力进入 charge")
    _check(float(axe_charge["angle"]) < float(axe_idle["angle"]), "长柄斧蓄力后仰角与待机有区分")

    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": true, "attack_kind": "axe", "swing_ratio": 0.9})
    var axe_heavy := anim.weapon_pose()
    _check(anim.weapon_clip == HeroAnim.WCLIP_ATTACK_HEAVY, "顺面重击进入 attack_heavy")
    _check(float(axe_heavy["angle"]) > float(axe_idle["angle"]), "长柄斧重击前挥角与待机有区分")

    # 切到逆面双刀：验证武器集切换与奔跑/弹刀姿态
    anim.update(0.10, {"on_floor": true, "vx": 150.0, "vy": 0.0, "devout": false})
    _check(anim.weapon_set == HeroAnim.WEAPON_DUAL, "逆面切换为双刀 (dual)")
    var dual_run := anim.weapon_pose()
    _check(dual_run.has("main_offset") and dual_run.has("off_offset"), "双刀姿态同时提供主副手挂点偏移")

    anim.update(0.05, {"on_floor": true, "vx": 0.0, "vy": 0.0, "devout": false, "parrying": true})
    var dual_parry := anim.weapon_pose()
    _check(anim.weapon_clip == HeroAnim.WCLIP_PARRY, "逆面弹刀进入 parry")
    _check(not is_zero_approx(float(dual_parry["main_angle"])), "双刀弹刀姿态改变主手刀角")


func _test_manifest_hot_reload_and_fallback() -> void:
    # 未放置外部精灵表时应干净回退，不报错
    HeroArt.reload_anim_manifest(HeroArt.MANIFEST_PATH)
    _check(not HeroArt.has_sheet("body", HeroAnim.CLIP_RUN), "未放置外部精灵表时 has_sheet 返回 false 并走回退")

    # 直接注入 manifest 字典验证元数据解析与缓存重置
    HeroArt.load_anim_manifest_dict({
        "version": 1,
        "layers": {
            "body": {
                "run": {"sheet": "body_run.png", "frames": 8, "frame_width": 24, "frame_height": 38, "fps": 12.0, "loop": true}
            },
            "weapon_dual": {
                "attack_light": {"sheet": "weapon_dual_attack_light.png", "frames": 4, "frame_width": 32, "frame_height": 38, "fps": 16.0, "loop": false}
            }
        }
    })
    var body_meta := HeroArt.clip_meta("body", HeroAnim.CLIP_RUN)
    var dual_meta := HeroArt.clip_meta("weapon_dual", HeroAnim.WCLIP_ATTACK_LIGHT)
    _check(int(body_meta.get("frames", 0)) == 8 and is_equal_approx(float(body_meta.get("fps", 0.0)), 12.0), "HeroArt 正确解析身体层 manifest 元数据")
    _check(int(dual_meta.get("frames", 0)) == 4 and not bool(dual_meta.get("loop", true)), "HeroArt 正确解析双刀武器层 manifest 元数据")
    HeroArt.reload_anim_manifest(HeroArt.MANIFEST_PATH)


func _check(cond: bool, label: String) -> void:
    print(("[PASS] " if cond else "[FAIL] ") + label)
    if not cond:
        _failures.append(label)


func _finish() -> void:
    if _failures.is_empty():
        print("HERO_ANIM_TEST_OK")
        get_tree().quit(0)
    else:
        print("HERO_ANIM_TEST_FAILED: ", _failures)
        get_tree().quit(1)
