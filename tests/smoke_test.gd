extends Node
## 无窗口冒烟测试：实例化主场景，检查核心机制是否按设计运行。
## 运行：godot --headless --path . res://tests/smoke_test.tscn

var _failures: Array[String] = []


func _ready() -> void:
    _run.call_deferred()


func _check(cond: bool, label: String) -> void:
    print(("[PASS] " if cond else "[FAIL] ") + label)
    if not cond:
        _failures.append(label)


func _wait_physics(frames: int) -> void:
    for i in frames:
        await get_tree().physics_frame


func _action_has_mouse_button(action: StringName, button: MouseButton) -> bool:
    for event in InputMap.action_get_events(action):
        if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == button:
            return true
    return false


func _run() -> void:
    # 输入映射
    for action in ["move_left", "move_right", "jump", "dash", "attack", "heavy", "switch_face", "interact", "restart"]:
        _check(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(), "输入映射: " + action)
    _check(_action_has_mouse_button("attack", MOUSE_BUTTON_LEFT), "输入映射: 鼠标左键普攻")
    _check(_action_has_mouse_button("heavy", MOUSE_BUTTON_RIGHT), "输入映射: 鼠标右键重击/格挡")

    var scene: PackedScene = load("res://scenes/main.tscn")
    _check(scene != null, "主场景可加载")
    if scene == null:
        _finish()
        return
    var main := scene.instantiate()
    add_child(main)
    await _wait_physics(30)

    var player: Player = get_tree().get_first_node_in_group("player")
    _check(player != null, "玩家存在")
    if player == null:
        _finish()
        return
    _check(player.is_on_floor(), "玩家落在平地上")
    _check(player.face == Player.Face.DEVOUT, "初始为顺面")
    _check(player.hp == Player.MAX_HP, "初始满血")
    _check(GameState.incense_total == 0, "本局香火从 0 开始")
    _check(Juice != null and Sfx != null, "手感与音效自动加载存在")
    var camera := get_viewport().get_camera_2d()
    _check(camera is GameCamera, "镜头已创建并生效")
    _check(Sfx.has_sound("hit") and Sfx.has_sound("parry") and Sfx.has_sound("offering"), "占位音效文件可加载")

    var enemies: Array = get_tree().get_nodes_in_group("enemies")
    _check(enemies.size() == 3, "场上有 3 个假人")
    for e in enemies:
        e.aggro_range = 0.0   # 让假人站着不动，便于做确定性断言
    var enemy: DummyEnemy = enemies[0]

    # 顺面普攻：命中 +1，伤害 12
    enemy.position = player.position + Vector2(20, 0)
    player._light_attack()
    _check(enemy.hp == 18, "顺面普攻命中（30 - 12 = 18）")
    _check(GameState.incense_total == 1, "命中 +1 香火")
    _check(Engine.time_scale < 1.0 and Juice.is_hitstop_active(), "命中触发停顿")
    _check(camera != null and camera.is_shaking(), "命中触发镜头震动")

    # 换面内爆：+2 香火，范围伤害 6，清空偏执
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "换到逆面")
    _check(enemy.hp == 12, "内爆命中（18 - 6 = 12）")
    _check(GameState.incense_total == 4, "内爆 +2 与命中 +1（累计 4）")

    # 逆面普攻击杀：伤害 8，命中 +1、击杀 +5
    enemy.position = player.position + Vector2(20, 0)
    player._light_attack()
    _check(enemy.hp == 4, "逆面普攻命中（12 - 8 = 4）")
    enemy.position = player.position + Vector2(20, 0)
    player._light_attack()
    _check(enemy.dead, "假人被击杀")
    _check(GameState.incense_total == 11, "命中 +1 与击杀 +5（累计 11）")
    await _wait_physics(1)
    _check(not is_instance_valid(enemy), "假人已从场景移除")

    # 偏执
    player._obsession_timer = 0.0
    player._tick_obsession(2.6)
    _check(player.obsession_stacks == 1, "偏执叠 1 层")
    player._tick_obsession(2.6)
    _check(player.obsession_stacks == 2, "偏执叠 2 层")
    _check(player._scaled_damage(10.0) == 12, "偏执 2 层时伤害 10 → 12")

    # 换回顺面，清空偏执
    player._switch_face()
    _check(player.face == Player.Face.DEVOUT, "换回顺面")
    _check(player.obsession_stacks == 0, "换面清空偏执")

    # 顺面按住 K 进入格挡，并在窗口内触发完美格挡
    var target: DummyEnemy = enemies[1]
    target.position = player.position + Vector2(20, 0)
    target.velocity = Vector2.ZERO
    target._stagger_t = 0.0
    player._invuln = 0.0
    player._start_block()
    _check(player.state == Player.State.BLOCK, "顺面可进入格挡状态")

    var incense_before := GameState.incense_total
    var hp_before := player.hp
    player.take_damage(10, player.position + Vector2(20, 0))
    _check(player.hp == hp_before, "完美格挡不掉血")
    _check(GameState.incense_total == incense_before + 4, "完美格挡 +4 香火")
    _check(target._stagger_t > 0.9, "完美格挡硬直敌人")
    await _wait_physics(2)
    _check(player.state != Player.State.BLOCK, "松开 K 退出格挡")

    # 每满 100 香火上香：触发信号、眩晕全场敌人
    var offerings: Array[int] = []
    var record_offering := func(total: int) -> void: offerings.append(total)
    EventBus.incense_offering.connect(record_offering)
    var incense_before_offering := GameState.incense_total
    var expected_offerings := floori((incense_before_offering + 100) / 100.0) - floori(incense_before_offering / 100.0)
    GameState.add_incense(GameState.FACE_DEVOUT, 100)
    EventBus.incense_offering.disconnect(record_offering)
    _check(offerings.size() == expected_offerings and expected_offerings >= 1, "香火跨过整百触发上香")
    _check(not offerings.is_empty() and offerings[-1] % 100 == 0, "上香额度是整百")
    _check(target._stagger_t > 1.0, "上香眩晕近处敌人")
    _check((enemies[2] as DummyEnemy)._stagger_t > 1.0, "上香眩晕远处敌人")

    # 出口门判定
    var arena: GrayboxArena = main.get("_arena")
    _check(arena != null and arena.is_at_exit(440.0), "出口门在右侧可达")
    _check(arena != null and not arena.is_at_exit(100.0), "场地左侧不算出口")

    # 命中停顿自动结束，恢复正常速度（等到上香音效播完再退出，避免退出时音频泄漏）
    await get_tree().create_timer(1.2, true, false, true).timeout
    _check(is_equal_approx(Engine.time_scale, 1.0), "停顿结束后 time_scale 恢复 1.0")

    _finish()


func _finish() -> void:
    if _failures.is_empty():
        print("SMOKE_TEST_OK")
        get_tree().quit(0)
    else:
        print("SMOKE_TEST_FAILED: ", _failures)
        get_tree().quit(1)
