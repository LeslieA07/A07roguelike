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
    _check(GameState.offering_total == 0, "本局祭品从 0 开始")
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
    _check(GameState.offering_total == 1, "命中 +1 祭品")
    _check(Engine.time_scale < 1.0 and Juice.is_hitstop_active(), "命中触发停顿")
    _check(camera != null and camera.is_shaking(), "命中触发镜头震动")

    # 换面内爆：+2 祭品，范围伤害 6，清空偏执
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "换到逆面")
    _check(enemy.hp == 12, "内爆命中（18 - 6 = 12）")
    _check(GameState.offering_total == 4, "内爆 +2 与命中 +1（累计 4）")

    # 逆面普攻击杀：伤害 8，命中 +1、击杀 +5
    enemy.position = player.position + Vector2(20, 0)
    player._light_attack()
    _check(enemy.hp == 4, "逆面普攻命中（12 - 8 = 4）")
    enemy.position = player.position + Vector2(20, 0)
    player._light_attack()
    _check(enemy.dead, "假人被击杀")
    _check(GameState.offering_total == 11, "命中 +1 与击杀 +5（累计 11）")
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

    var offering_before := GameState.offering_total
    var hp_before := player.hp
    player.take_damage(10, player.position + Vector2(20, 0))
    _check(player.hp == hp_before, "完美格挡不掉血")
    _check(GameState.offering_total == offering_before + 4, "完美格挡 +4 祭品")
    _check(target._stagger_t > 0.9, "完美格挡硬直敌人")
    await _wait_physics(2)
    _check(player.state != Player.State.BLOCK, "松开 K 退出格挡")

    # 每满 100 祭品献祭：触发信号、眩晕全场敌人
    var altar_events: Array[int] = []
    var record_altar_offering := func(total: int) -> void: altar_events.append(total)
    EventBus.altar_offering.connect(record_altar_offering)
    var offering_before_altar := GameState.offering_total
    var expected_altars := floori((offering_before_altar + 100) / 100.0) - floori(offering_before_altar / 100.0)
    GameState.add_offering(GameState.FACE_DEVOUT, 100)
    EventBus.altar_offering.disconnect(record_altar_offering)
    _check(altar_events.size() == expected_altars and expected_altars >= 1, "祭品跨过整百触发献祭")
    _check(not altar_events.is_empty() and altar_events[-1] % 100 == 0, "献祭额度是整百")
    _check(target._stagger_t > 1.0, "献祭眩晕近处敌人")
    _check((enemies[2] as DummyEnemy)._stagger_t > 1.0, "献祭眩晕远处敌人")

    # 出口门判定
    var arena: GrayboxArena = main.get("_arena")
    _check(arena != null and arena.is_at_exit(440.0), "出口门在右侧可达")
    _check(arena != null and not arena.is_at_exit(100.0), "场地左侧不算出口")

    # 命中停顿自动结束，恢复正常速度（等到献祭音效播完再退出，避免退出时音频泄漏）
    await get_tree().create_timer(1.2, true, false, true).timeout
    _check(is_equal_approx(Engine.time_scale, 1.0), "停顿结束后 time_scale 恢复 1.0")

    # ---------- 主页 ----------
    _check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/home.tscn", "主场景是主页")
    var home_scene: PackedScene = load("res://scenes/home.tscn")
    _check(home_scene != null, "主页场景可加载")
    var home: Home = home_scene.instantiate()
    add_child(home)
    await get_tree().process_frame
    _check(home.MENU_LABELS.size() == 3 and home.MENU_LABELS[0] == "开始朝圣" and home.MENU_LABELS[1] == "操作说明" and home.MENU_LABELS[2] == "离开祭坛", "主页三个菜单项")
    _check(home.phase == Home.Phase.IDLE and home.selected == 0, "主页初始待机并选中第一项")
    _check(home.item_at(home.get_menu_item_rect(1).get_center()) == 1, "菜单点击热区命中")
    _check(home.item_at(Vector2(4, 4)) == -1, "菜单外不命中")
    home._move_selection(1)
    home._move_selection(1)
    _check(home.selected == 2, "下键移到第三项")
    home._move_selection(1)
    _check(home.selected == 0, "下键在末尾循环回第一项")
    home._open_help()
    _check(home.phase == Home.Phase.HELP, "操作说明可打开")
    home._close_help()
    _check(home.phase == Home.Phase.IDLE, "操作说明可关闭")
    home._begin_start()
    _check(home.phase == Home.Phase.FADING_START, "确认开始进入淡出")
    home.phase = Home.Phase.IDLE
    home.phase_time = 0.0
    home.fade = 0.0

    # 备份存档与局外字段，主页测试结束后原样还原，避免污染玩家存档。
    var save_global := ProjectSettings.globalize_path("user://save.json")
    var had_save := FileAccess.file_exists(save_global)
    var save_backup := ""
    if had_save:
        save_backup = FileAccess.get_file_as_string(save_global)
    var door_flag_before := GameState.left_through_door
    var meta_before := GameState.meta_offering
    var altar_before := GameState.altar_level
    var runs_before := GameState.runs_started
    GameState.left_through_door = false
    home._begin_door_leave()
    _check(home.phase == Home.Phase.DOOR_FADE_OUT, "点击暗门进入淡出")
    home._process(Home.DOOR_FADE_TIME + 0.01)
    _check(home.phase == Home.Phase.DOOR_TEXT, "暗门淡出后进入黑屏文字")
    home._continue_from_door_text()
    _check(home.phase == Home.Phase.DOOR_TEXT, "黑屏 0.8 秒内按键无效")
    home._process(Home.DOOR_TEXT_MIN_TIME + 0.01)
    home._continue_from_door_text()
    _check(home.phase == Home.Phase.DOOR_FADE_IN, "黑屏后按键返回")
    _check(GameState.left_through_door, "离开暗门被记住")
    var saved_after_door: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_global))
    _check(typeof(saved_after_door) == TYPE_DICTIONARY and bool((saved_after_door as Dictionary).get("left_through_door", false)), "暗门记忆写入存档")
    home._process(Home.DOOR_RETURN_FADE_TIME + 0.01)
    _check(home.phase == Home.Phase.IDLE and home.came_back_timer > 0.0, "返回后回到主页并显示「你回来了」")
    home.queue_free()
    await get_tree().process_frame

    GameState.left_through_door = door_flag_before
    GameState.meta_offering = meta_before
    GameState.altar_level = altar_before
    GameState.runs_started = runs_before
    if had_save:
        var restore_file := FileAccess.open(save_global, FileAccess.WRITE)
        if restore_file != null:
            restore_file.store_string(save_backup)
            restore_file.close()
    else:
        DirAccess.remove_absolute(save_global)
    _check(GameState.left_through_door == door_flag_before, "主页测试已还原局外状态")

    # ---------- 改名迁移：旧存档的 meta_incense（香火）读入为 meta_offering（祭品） ----------
    var endings_before: Array = GameState.endings_seen.duplicate()
    var legacy_file := FileAccess.open(save_global, FileAccess.WRITE)
    if legacy_file != null:
        legacy_file.store_string('{"meta_incense": 7, "altar_level": 2, "runs_started": 3, "endings_seen": [], "left_through_door": true}')
        legacy_file.close()
    GameState.load_meta()
    _check(GameState.meta_offering == 7 and GameState.altar_level == 2 and GameState.left_through_door, "旧存档 meta_incense 兼容读入为祭品")
    GameState.save_meta()
    var rewritten: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_global))
    _check(typeof(rewritten) == TYPE_DICTIONARY and (rewritten as Dictionary).has("meta_offering") and not (rewritten as Dictionary).has("meta_incense"), "存档改写为 meta_offering")
    if had_save:
        var restore_legacy := FileAccess.open(save_global, FileAccess.WRITE)
        if restore_legacy != null:
            restore_legacy.store_string(save_backup)
            restore_legacy.close()
        GameState.load_meta()
    else:
        DirAccess.remove_absolute(save_global)
        GameState.meta_offering = meta_before
        GameState.altar_level = altar_before
        GameState.runs_started = runs_before
        GameState.left_through_door = door_flag_before
        GameState.endings_seen = endings_before

    # 等主页测试触发的占位音效播完再退出（offering 约 0.9s），避免退出时报告资源泄漏。
    await get_tree().create_timer(1.2, true, false, true).timeout

    _finish()


func _finish() -> void:
    if _failures.is_empty():
        print("SMOKE_TEST_OK")
        get_tree().quit(0)
    else:
        print("SMOKE_TEST_FAILED: ", _failures)
        get_tree().quit(1)
