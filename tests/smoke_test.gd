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


func _hold_attack_until_charging(player: Player, max_frames: int = 50) -> bool:
    if not Input.is_action_pressed("attack"):
        Input.action_press("attack")
    for i in max_frames:
        await _wait_physics(1)
        if player.is_charging():
            return true
    return false


func _stage_dummy(target: DummyEnemy, pos: Vector2, hp: int) -> void:
    target.hp = hp
    target.position = pos
    target.velocity = Vector2.ZERO
    target._stagger_t = 0.0
    target._windup = -1.0
    target._windup_kind = "melee"
    target._strike_t = 0.0
    target._strike_done = true
    target._attack_cd = 0.0
    target.facing = -1


func _reset_combat_test_state(player: Player) -> void:
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._skill_cd = 0.0
    player._hold_armed = false
    player._hold_consumed = false
    player._hold_time = 0.0
    player._charging = false
    player._jitter = Vector2.ZERO
    player._attack_empowered = false
    player._empowered_shake_done = false
    player._lunge_left = 0.0
    player._recoil_t = 0.0
    player._muzzle_t = 0.0
    player._spin_shock_t = 0.0
    player._axe_pending = -1.0
    player._beam_pending = -1.0
    player._spin_t = 0.0
    player._hit_ids.clear()
    player._trail_points.clear()
    player._trail_ages.clear()
    player.velocity = Vector2.ZERO
    player.obsession_stacks = 0
    player._obsession_timer = 0.0


func _action_has_mouse_button(action: StringName, button: MouseButton) -> bool:
    for event in InputMap.action_get_events(action):
        if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == button:
            return true
    return false


func _action_has_key(action: StringName, physical_keycode: int) -> bool:
    for event in InputMap.action_get_events(action):
        if event is InputEventKey and int((event as InputEventKey).physical_keycode) == physical_keycode:
            return true
    return false


func _press_toggle_bots(main: Node) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_B
    event.pressed = true
    main._unhandled_input(event)


func _measure_charge_jitter(player: Player, stage: int) -> Dictionary:
    ## 用 480 个采样模拟一秒：抖动应当按低频节拍跳变并保持整拍，而不是每帧都乱跳。
    var saved_t := player._anim_t
    var saved_stage := player._charge_stage
    var saved_time := player._charge_time
    var saved_face := player.face
    var saved_charging := player._charging
    player._charging = true
    player.face = Player.Face.DEVOUT
    player._charge_stage = stage
    player._charge_time = 0.0
    player._anim_t = 0.0
    var previous := player.charge_jitter()
    var changes := 0
    var nonzero := 0
    for i in range(1, 481):
        player._anim_t = float(i) / 480.0
        var value := player.charge_jitter()
        if value != previous:
            changes += 1
            previous = value
        if value != Vector2.ZERO:
            nonzero += 1
    player._anim_t = saved_t
    player._charge_stage = saved_stage
    player._charge_time = saved_time
    player.face = saved_face
    player._charging = saved_charging
    return {"changes": changes, "nonzero": nonzero}


func _advance_hud(hud_canvas: Variant, frames: int = 3, delta: float = 1.0 / 60.0) -> void:
    for i in frames:
        hud_canvas._process(delta)


func _run() -> void:
    # ---------- 备份并清零局外状态：战斗断言不受真实存档里的赎罪券/恩典影响 ----------
    var save_global := ProjectSettings.globalize_path("user://save.json")
    var had_save := FileAccess.file_exists(save_global)
    var save_backup := ""
    if had_save:
        save_backup = FileAccess.get_file_as_string(save_global)
    var door_flag_before := GameState.left_through_door
    var meta_before := GameState.meta_offering
    var altar_before := GameState.altar_level
    var runs_before := GameState.runs_started
    var endings_before: Array = GameState.endings_seen.duplicate()
    var upgrades_before: Dictionary = GameState.upgrades.duplicate(true)
    var blessing_before := GameState.blessing_id
    var deaths_before := GameState.deaths_total
    var last_room_before := GameState.last_run_room
    var last_prev_room_before := GameState.last_run_prev_room
    var last_time_before := GameState.last_run_time_sec
    var last_offering_before := GameState.last_run_offering
    var last_result_before := GameState.last_run_result
    var last_devout_before := GameState.last_run_devout
    var last_defiant_before := GameState.last_run_defiant
    GameState.left_through_door = false
    GameState.meta_offering = 0
    GameState.altar_level = 0
    GameState.runs_started = 0
    GameState.endings_seen = []
    GameState.upgrades = {}
    GameState.blessing_id = ""
    GameState.deaths_total = 0
    GameState.last_run_room = 0
    GameState.last_run_prev_room = 0
    GameState.last_run_time_sec = 0.0
    GameState.last_run_offering = 0
    GameState.last_run_result = ""
    GameState.last_run_devout = 0
    GameState.last_run_defiant = 0
    GameState.last_run_kind = ""

    # ---------- 输入映射 ----------
    for action in ["move_left", "move_right", "jump", "dash", "attack", "guard", "skill", "switch_face", "interact", "toggle_bots", "restart"]:
        _check(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(), "输入映射: " + action)
    _check(not InputMap.has_action("heavy"), "旧的 heavy 动作已移除")
    _check(_action_has_mouse_button("attack", MOUSE_BUTTON_LEFT), "输入映射: 鼠标左键普攻")
    _check(_action_has_mouse_button("guard", MOUSE_BUTTON_RIGHT), "输入映射: 鼠标右键格挡/弹刀")
    _check(_action_has_key("skill", KEY_E), "输入映射: E 键技能")
    _check(_action_has_key("interact", KEY_F), "输入映射: F 键交互")
    _check(_action_has_key("toggle_bots", KEY_B), "输入映射: B 键切换假人定身")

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
    _check(GameState.offering_devout + GameState.offering_defiant == GameState.offering_total, "顺/逆祭品拆分之和等于总数")
    _check(Juice != null and Sfx != null, "手感与音效自动加载存在")
    var camera := get_viewport().get_camera_2d()
    _check(camera is GameCamera, "镜头已创建并生效")
    _check(Sfx.has_sound("hit") and Sfx.has_sound("parry") and Sfx.has_sound("offering"), "占位音效文件可加载")
    var has_hud := false
    var hud_canvas = null
    for child in main.get_children():
        if child is GrayboxHud:
            has_hud = true
            hud_canvas = child.get_child(0)
    _check(has_hud, "灰盒 HUD 已挂载")
    _check(hud_canvas != null and hud_canvas.has_method("ui_offsets"), "HUD 抖动画布已就绪")

    var enemies: Array = get_tree().get_nodes_in_group("enemies")
    _check(enemies.size() == 4, "场上有 3 个近战假人和 1 个远程假人")
    for e in enemies:
        e.aggro_range = 0.0   # 让假人站着不动，便于做确定性断言
    var enemy: DummyEnemy = enemies[0]
    var enemy2: DummyEnemy = enemies[2]
    var caster: DummyEnemy = enemies[3]
    _check(caster.ranged and not enemy.ranged, "第四个敌人是远程投掷假人")

    # ---------- 灰盒测试开关：B 定身 / 恢复全部假人 ----------
    var bots_arena: GrayboxArena = main.get("_arena")
    _check(not main.are_bots_passive() and not bots_arena.are_bots_passive() and not enemy.ai_frozen and not caster.ai_frozen, "假人默认活动，B 开关初始关闭")
    _check(not hud_canvas.bots_passive() and hud_canvas.bots_status_text() == "假人活动 · B 定身", "HUD 默认显示假人活动与 B 定身提示")
    _reset_combat_test_state(player)
    player.position = Vector2(80.0, 210.0)
    player.hp = player.max_hp
    var bots_player_hp := player.hp
    var bots_offering_before := GameState.offering_total
    var bots_devout_before := GameState.offering_devout
    var bots_defiant_before := GameState.offering_defiant
    _stage_dummy(enemy, player.position + Vector2(18.0, 0.0), 30)
    _stage_dummy(caster, player.position + Vector2(150.0, 0.0), 30)
    enemy.aggro_range = 230.0
    caster.aggro_range = 230.0
    await _wait_physics(2)
    _check(enemy._windup >= 0.0 and enemy._windup_kind == "melee", "定身前：近战假人正在蓄力")
    _check(caster._windup >= 0.0 and caster._windup_kind == "shot", "定身前：投掷假人正在蓄力")

    # 摆上三种飞行物：敌方光弹应被收掉，玩家方杖芒与反弹光弹必须保留。
    var bots_orb := Projectile.new()
    bots_orb.team = Projectile.Team.ENEMY
    bots_orb.kind = Projectile.Kind.ORB
    bots_orb.velocity = Vector2(-150.0, 0.0)
    bots_orb.life = 3.0
    bots_orb.position = Vector2(180.0, 190.0)
    bots_arena.add_child(bots_orb)
    var bots_beam := Projectile.new()
    bots_beam.team = Projectile.Team.PLAYER
    bots_beam.kind = Projectile.Kind.BEAM
    bots_beam.velocity = Vector2.ZERO
    bots_beam.life = 5.0
    bots_beam.position = Vector2(200.0, 110.0)
    bots_arena.add_child(bots_beam)
    var bots_reflect_orb := Projectile.new()
    bots_reflect_orb.team = Projectile.Team.PLAYER
    bots_reflect_orb.kind = Projectile.Kind.REFLECT
    bots_reflect_orb.velocity = Vector2.ZERO
    bots_reflect_orb.life = 5.0
    bots_reflect_orb.position = Vector2(220.0, 110.0)
    bots_arena.add_child(bots_reflect_orb)

    _press_toggle_bots(main)
    _check(main.are_bots_passive() and bots_arena.are_bots_passive(), "B 键把灰盒切到假人定身状态")
    _check(hud_canvas.bots_passive() and hud_canvas.bots_status_text() == "假人定身 · B 恢复", "HUD 同步显示假人定身与 B 恢复提示")
    var bots_all_frozen := true
    for bots_node in enemies:
        var bots_dummy := bots_node as DummyEnemy
        if bots_dummy == null or not bots_dummy.ai_frozen:
            bots_all_frozen = false
    _check(bots_all_frozen, "定身覆盖场上全部四个假人（含未蓄力者）")
    _check(enemy.ai_frozen and not enemy.is_striking() and enemy._windup < 0.0 and enemy._strike_t == 0.0 and enemy.velocity.x == 0.0, "B 取消近战假人的蓄力与出手并锁住水平移动")
    _check(caster.ai_frozen and caster._windup < 0.0 and caster._strike_t == 0.0 and caster.velocity.x == 0.0, "B 取消投掷假人的蓄力并锁住水平移动")
    await _wait_physics(1)
    _check(not is_instance_valid(bots_orb), "定身清掉场上已射出的敌方光弹")
    _check(is_instance_valid(bots_beam) and bots_beam.team == Projectile.Team.PLAYER and bots_beam.kind == Projectile.Kind.BEAM, "定身不误删玩家方杖芒")
    _check(is_instance_valid(bots_reflect_orb) and bots_reflect_orb.team == Projectile.Team.PLAYER and bots_reflect_orb.kind == Projectile.Kind.REFLECT, "定身不误删已弹回的玩家方光弹")

    var bots_frozen_positions: Array[Vector2] = []
    for bots_node in enemies:
        bots_frozen_positions.append((bots_node as DummyEnemy).global_position)
    await _wait_physics(48)
    var bots_all_still := true
    for bots_i in enemies.size():
        var bots_dummy := enemies[bots_i] as DummyEnemy
        if not is_instance_valid(bots_dummy) or not bots_dummy.global_position.is_equal_approx(bots_frozen_positions[bots_i]):
            bots_all_still = false
    _check(bots_all_still, "定身期间四个假人原地不动（48 帧）")
    var bots_enemy_orb_count := 0
    for bots_node in get_tree().get_nodes_in_group("projectiles"):
        if bots_node is Projectile and (bots_node as Projectile).team == Projectile.Team.ENEMY:
            bots_enemy_orb_count += 1
    _check(player.hp == bots_player_hp and enemy._windup < 0.0 and caster._windup < 0.0 and not enemy.is_striking() and not caster.is_striking(), "定身期间假人不攻击、玩家不受伤")
    _check(bots_enemy_orb_count == 0 and get_tree().get_nodes_in_group("projectiles").size() == 2, "定身期间不再产生敌方飞行物，只留下两枚玩家方飞行物")

    var bots_hit_position := enemy.global_position
    enemy.take_damage(12, 1, 170.0, Player.Face.DEVOUT)
    _check(enemy.ai_frozen and not enemy.is_dead() and enemy.hp == 18, "定身假人仍可被命中受伤（30 - 12 = 18）")
    _check(enemy.global_position.is_equal_approx(bots_hit_position) and enemy.velocity == Vector2.ZERO, "命中定身假人不产生击退位移")
    _check(GameState.offering_total == bots_offering_before + 1, "命中定身假人照常结算祭品")

    # 恢复：贴脸近战与远程都需要先走冷却缓冲，随后重新蓄力出手；普通近战应重新追击。
    _stage_dummy(enemy, player.position + Vector2(18.0, 0.0), enemy.hp)
    _stage_dummy(caster, player.position + Vector2(150.0, 0.0), caster.hp)
    _stage_dummy(enemy2, player.position + Vector2(90.0, 0.0), enemy2.hp)
    enemy.aggro_range = 230.0
    caster.aggro_range = 230.0
    enemy2.aggro_range = 230.0
    player._invuln = 5.0
    var bots_mover_start := enemy2.global_position
    _press_toggle_bots(main)
    _check(not main.are_bots_passive() and not bots_arena.are_bots_passive(), "再按 B 恢复假人活动")
    _check(not hud_canvas.bots_passive() and hud_canvas.bots_status_text() == "假人活动 · B 定身", "HUD 同步恢复假人活动提示")
    var bots_all_active := true
    for bots_node in enemies:
        var bots_dummy := bots_node as DummyEnemy
        if bots_dummy == null or bots_dummy.ai_frozen:
            bots_all_active = false
    _check(bots_all_active, "恢复覆盖全部假人并解除定身")
    _check(enemy._attack_cd >= DummyEnemy.RESUME_GRACE and caster._attack_cd >= DummyEnemy.RESUME_GRACE, "恢复时近战与远程都获得出手冷却缓冲")
    await _wait_physics(12)
    _check(enemy._attack_cd > 0.0 and caster._attack_cd > 0.0 and enemy._windup < 0.0 and caster._windup < 0.0 and enemy.velocity.x == 0.0, "冷却缓冲期间不贴脸出手、不重新蓄力")
    _check(enemy2.velocity.x < 0.0 and enemy2.global_position.x < bots_mover_start.x - 4.0, "恢复后近战假人重新追向玩家")
    await _wait_physics(21)
    _check(enemy._windup >= 0.0 and enemy._windup_kind == "melee" and not enemy.is_striking(), "恢复后近战假人重新蓄力准备出手")
    _check(caster._windup >= 0.0 and caster._windup_kind == "shot", "恢复后投掷假人重新蓄力")
    await _wait_physics(26)
    var bots_resumed_orb := false
    for bots_node in get_tree().get_nodes_in_group("projectiles"):
        if bots_node is Projectile and (bots_node as Projectile).team == Projectile.Team.ENEMY:
            bots_resumed_orb = true
    _check(bots_resumed_orb, "恢复后投掷假人完成蓄力并射出敌方光弹")

    # 收尾：清掉测试飞行物与定身，还原假人、玩家和祭品，后续既有战斗断言从干净现场开始。
    _press_toggle_bots(main)
    enemy.aggro_range = 0.0
    enemy2.aggro_range = 0.0
    caster.aggro_range = 0.0
    for bots_node in get_tree().get_nodes_in_group("projectiles"):
        if bots_node is Projectile:
            (bots_node as Projectile).queue_free()
    _press_toggle_bots(main)
    var bots_spawn_x: Array[float] = [250.0, 302.0, 354.0, 414.0]
    for bots_i in enemies.size():
        var bots_dummy := enemies[bots_i] as DummyEnemy
        _stage_dummy(bots_dummy, Vector2(bots_spawn_x[bots_i], 210.0), 30)
        bots_dummy._flash_t = 0.0
    _reset_combat_test_state(player)
    player.position = Vector2(80.0, 210.0)
    player.hp = player.max_hp
    player.obsession_stacks = 0
    player._obsession_timer = 0.0
    GameState.offering_total = bots_offering_before
    GameState.offering_devout = bots_devout_before
    GameState.offering_defiant = bots_defiant_before
    EventBus.offering_changed.emit(bots_offering_before, bots_devout_before, bots_defiant_before)
    hud_canvas._floaters.clear()
    await _wait_physics(1)
    _check(not main.are_bots_passive() and not hud_canvas.bots_passive() and get_tree().get_nodes_in_group("projectiles").is_empty(), "定身测试收尾后假人恢复活动且无残留飞行物")

    # ---------- 顺面普攻：挥斧 ----------
    enemy.hp = 30
    enemy.position = player.position + Vector2(34, 0)
    enemy.velocity = Vector2.ZERO
    enemy._stagger_t = 0.0
    enemy._windup = -1.0
    enemy._strike_t = 0.0
    enemy._strike_done = true
    enemy.facing = -1
    var far_enemy: DummyEnemy = enemies[1]
    far_enemy.hp = 30
    far_enemy.position = player.position + Vector2(96, 0)
    far_enemy.velocity = Vector2.ZERO
    far_enemy._stagger_t = 0.0
    player._start_light()
    _check(player._attack_kind == "axe_light", "顺面左键是挥斧普攻")
    _check(player.state == Player.State.ATTACK, "顺面普攻进入攻击状态")
    _check(is_equal_approx(player._attack_cd, Player.AXE_LIGHT_CD), "挥斧普攻进入冷却（0.32s）")
    await _wait_physics(1)
    _check(get_tree().get_nodes_in_group("projectiles").is_empty(), "顺面普攻不再发射杖芒飞行物")
    _check(enemy.hp == 30 and GameState.offering_total == 0, "挥斧前摇期间尚未造成伤害与祭品")
    var axe_light_hit := false
    for i in 20:
        await _wait_physics(1)
        if enemy.hp < 30:
            axe_light_hit = true
            break
    _check(axe_light_hit and enemy.hp == 18, "挥斧普攻命中（30 - 12 = 18）")
    _check(far_enemy.hp == 30, "挥斧普攻打不到远处敌人（距离 96 > 射程 44）")
    _check(GameState.offering_total == 1, "挥斧命中 +1 祭品")
    await _wait_physics(24)
    _check(player.state == Player.State.NORMAL, "挥斧普攻收招回到普通状态")
    enemy.position = Vector2(420.0, 210.0)   # 挪出场，避免被后续换面内爆波及
    enemy.velocity = Vector2.ZERO
    Juice.reset()
    player._hit_feedback(0.2, 3.0)
    _check(Engine.time_scale < 1.0 and Juice.is_hitstop_active(), "命中反馈触发停顿")
    _check(camera != null and camera.is_shaking(), "命中反馈触发镜头震动")
    Juice.reset()

    # ---------- 偏执与换面内爆（保留旧规则） ----------
    player._obsession_timer = 0.0
    player._tick_obsession(2.6)
    _check(player.obsession_stacks == 1, "偏执叠 1 层")
    player._tick_obsession(2.6)
    _check(player.obsession_stacks == 2, "偏执叠 2 层")
    _check(player._scaled_damage(10.0) == 12, "偏执 2 层时伤害 10 → 12")
    var burst_target: DummyEnemy = enemies[1]
    burst_target.hp = 30
    burst_target.position = player.position + Vector2(20, 0)
    burst_target.velocity = Vector2.ZERO
    burst_target._stagger_t = 0.0
    var offering_before := GameState.offering_total
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "换到逆面")
    _check(player.obsession_stacks == 0, "换面清空偏执")
    _check(burst_target.hp == 12, "内爆命中（30 - 18 = 12）")
    _check(GameState.offering_total == offering_before + 4 + 1, "内爆 +4 祭品与命中 +1（累计 +5）")
    _check(player._invuln > 0.0, "换面带短暂无敌")

    # ---------- 逆面双刀：普攻 / 长按重斩 / 击杀 ----------
    Juice.reset()
    burst_target.position = Vector2(440.0, 210.0)
    burst_target.velocity = Vector2.ZERO
    burst_target._stagger_t = 0.0
    enemy2.hp = 30
    enemy2.position = player.position + Vector2(20, 0)
    enemy2.velocity = Vector2.ZERO
    enemy2._stagger_t = 0.0
    enemy2._windup = -1.0
    enemy2._strike_t = 0.0
    enemy2._strike_done = true
    enemy2.facing = -1
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._clash_lock = 0.0
    player._hold_armed = false
    player.velocity = Vector2.ZERO
    offering_before = GameState.offering_total
    player._start_light()
    _check(player._attack_kind == "blade", "逆面左键是双刀普攻")
    await _wait_physics(2)
    _check(enemy2.hp == 23, "逆面双刀普攻命中（30 - 7 = 23）")
    _check(GameState.offering_total == offering_before + 1, "逆面命中 +1 祭品")

    Juice.reset()
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._hold_armed = false
    player.velocity = Vector2.ZERO
    enemy2.position = player.position + Vector2(30, 0)
    enemy2.velocity = Vector2.ZERO
    enemy2._stagger_t = 0.0
    enemy2.facing = -1
    offering_before = GameState.offering_total
    player._start_heavy()
    _check(player._attack_kind == "dual_heavy", "逆面长按左键是双刃重斩")
    await _wait_physics(5)
    _check(enemy2.hp == 7, "双刃重斩命中（23 - 16 = 7）")
    _check(GameState.offering_total == offering_before + 1, "重斩命中 +1 祭品")

    Juice.reset()
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._clash_lock = 0.0
    player._hold_armed = false
    player.velocity = Vector2.ZERO
    enemy2.position = player.position + Vector2(20, 0)
    enemy2.velocity = Vector2.ZERO
    enemy2._stagger_t = 0.0
    enemy2._windup = -1.0
    enemy2._strike_t = 0.0
    enemy2._strike_done = true
    enemy2.facing = -1
    offering_before = GameState.offering_total
    player._start_light()
    await _wait_physics(2)
    _check(not is_instance_valid(enemy2) or enemy2.dead, "双刀普攻击杀假人（7 - 7 = 0）")
    _check(GameState.offering_total == offering_before + 1 + 5, "击杀 +1 命中与 +5 击杀祭品")
    await _wait_physics(1)
    _check(not is_instance_valid(enemy2), "假人已从场景移除")

    # ---------- 换回顺面 ----------
    Juice.reset()
    for i in enemies.size():
        var e = enemies[i]
        if is_instance_valid(e):
            e.position = Vector2(380.0 + i * 25.0, 210.0)
            e.velocity = Vector2.ZERO
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEVOUT, "换回顺面")
    _check(player.obsession_stacks == 0, "换面清空偏执")

    # ---------- 长按左键 = 蓄力重击（真实输入轮询） ----------
    Juice.reset()
    for i in enemies.size():
        if is_instance_valid(enemies[i]):
            _stage_dummy(enemies[i], Vector2(410.0 + i * 12.0, 210.0), 30)
    _reset_combat_test_state(player)
    player.facing = 1
    await _wait_physics(1)
    Input.action_press("attack")
    await _wait_physics(3)
    _check(player.state == Player.State.ATTACK and player._attack_kind == "axe_light", "按住左键起手先出普通挥斧")
    var charge_started := false
    for i in 40:
        await _wait_physics(1)
        if player.is_charging():
            charge_started = true
            break
    _check(charge_started, "长按左键进入蓄力（不再瞬间出重击）")
    _check(player._heavy_cd <= 0.0 and player._attack_kind == "", "蓄力期间重击尚未释放")
    var stage1_flash_seen := false
    for i in 30:
        await _wait_physics(1)
        if player.charge_stage() >= 1 and player.charge_flash_strength() > 0.0:
            stage1_flash_seen = true
            break
    _check(stage1_flash_seen, "顺面长按到一段出现闪光提示")
    _check(player._jitter != Vector2.ZERO and player.charge_jitter() != Vector2.ZERO, "蓄力时人物抖动")
    var jitter_stage0 := _measure_charge_jitter(player, 0)
    var jitter_stage2 := _measure_charge_jitter(player, 2)
    _check(int(jitter_stage0["changes"]) >= 4 and int(jitter_stage0["changes"]) <= 10 and int(jitter_stage0["nonzero"]) == 480, "人物蓄力抖动是约 8 次/秒的低频节拍，不是逐帧高频乱颤")
    _check(int(jitter_stage2["changes"]) > int(jitter_stage0["changes"]) and int(jitter_stage2["changes"]) <= 11, "二段蓄力抖动只略微加密到约 10 次/秒")
    _check(hud_canvas.charge_meter_visible(), "蓄力时 HUD 显示蓄力条")
    Juice.reset()
    Input.action_release("attack")
    await _wait_physics(2)
    _check(not player.is_charging() and player._attack_kind == "axe" and player._heavy_stage >= 1, "松开左键释放蓄力重击并保留段数")
    _check(player._heavy_cd > 0.0, "蓄力重击释放后进入冷却")
    _check(not player._hold_armed, "松开左键后清除长按蓄力")

    # ---------- 挥斧重击 ----------
    Juice.reset()
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._hold_armed = false
    player.velocity = Vector2.ZERO
    enemy.hp = 30
    enemy.position = player.position + Vector2(30, 0)
    enemy.velocity = Vector2.ZERO
    enemy._stagger_t = 0.0
    enemy._windup = -1.0
    enemy._strike_t = 0.0
    enemy._strike_done = true
    enemy.facing = -1
    offering_before = GameState.offering_total
    player._start_heavy()
    _check(player._attack_kind == "axe", "顺面重击是挥斧")
    await _wait_physics(10)
    _check(enemy.hp == 10, "挥斧重击命中（30 - 20 = 10）")
    _check(GameState.offering_total == offering_before + 1, "挥斧命中 +1 祭品")

    # ---------- 顺面蓄力：仍可奔跑但减速、两段节奏、二段最高伤害 ----------
    Juice.reset()
    Input.action_release("attack")
    Input.action_release("move_right")
    await _wait_physics(2)
    for i in enemies.size():
        if is_instance_valid(enemies[i]):
            _stage_dummy(enemies[i], Vector2(410.0 + i * 12.0, 210.0), 30)
    _reset_combat_test_state(player)
    player.facing = 1
    await _wait_physics(1)
    Input.action_press("move_right")
    await _wait_physics(2)
    var devout_normal_speed := absf(player.velocity.x)
    Input.action_release("move_right")
    await _wait_physics(1)
    _check(devout_normal_speed > 100.0 and is_equal_approx(devout_normal_speed, Player.DEVOUT_SPEED * GameState.move_speed_mult()), "顺面基准奔跑速度")
    var devout_charged := await _hold_attack_until_charging(player)
    _check(devout_charged and player.charge_stage() == 0 and player.charge_flash_strength() <= 0.0, "顺面蓄力从零段开始，未到一段不闪光")
    Input.action_press("move_right")
    await _wait_physics(3)
    var devout_charge_speed := absf(player.velocity.x)
    Input.action_release("move_right")
    await _wait_physics(1)
    _check(devout_charge_speed > 30.0 and devout_charge_speed < devout_normal_speed, "顺面蓄力时仍能奔跑但明显减速")
    _check(is_equal_approx(devout_charge_speed, devout_normal_speed * Player.DEVOUT_CHARGE_MOVE_MULT), "顺面蓄力奔跑为常速的 72%")
    player._tick_charge(Player.AXE_CHARGE_STAGE_1 - player._charge_time + 0.001)
    _check(player.charge_stage() == 1 and player.charge_flash_strength() > 0.95 and player._charge_flash_stage == 1, "顺面蓄到一段触发闪光提示")
    _advance_hud(hud_canvas, 3)
    _check(hud_canvas.is_ui_shaking() and hud_canvas.ui_offsets()["charge"] != Vector2.ZERO and hud_canvas.ui_offsets()["vitals"] != Vector2.ZERO, "蓄力闪光带动血条与蓄力条弹簧回弹")
    player._tick_charge(Player.AXE_CHARGE_STAGE_2 - player._charge_time - 0.02)
    _check(player.charge_stage() == 1, "一段后继续蓄力，达到二段前不会提前跳段")
    player._tick_charge(0.05)
    _check(player.charge_stage() == 2 and player.charge_flash_strength() > 0.95 and player._charge_flash_stage == 2, "顺面蓄到二段再次闪光提示")
    await _wait_physics(22)
    _check(player.charge_stage() == 2 and player.charge_progress() >= 0.999 and player.charge_flash_strength() < 0.2, "二段闪光回落后仍保持满蓄状态")
    _stage_dummy(enemy, player.position + Vector2(30.0, 0.0), 60)
    player._release_charge()
    _check(not player.is_charging() and player._attack_kind == "axe" and player._heavy_stage == 2, "二段蓄满释放最高段重击")
    _advance_hud(hud_canvas, 1)
    var release_view: Dictionary = hud_canvas.charge_meter_view()
    _check(bool(release_view["charging"]) and int(release_view["stage"]) == 2 and float(release_view["progress"]) >= 0.999, "二段重击释放后的淡出保留满蓄画面，不闪回成空条「蓄力中」")
    await _wait_physics(10)
    _check(enemy.hp == 25, "二段蓄力重击伤害最高（60 - 35 = 25）")
    Input.action_release("attack")
    await _wait_physics(2)
    Juice.reset()
    for i in enemies.size():
        if is_instance_valid(enemies[i]):
            _stage_dummy(enemies[i], Vector2(410.0 + i * 12.0, 210.0), 30)
    _reset_combat_test_state(player)
    player.facing = 1
    await _wait_physics(1)
    var devout_stage1_charged := await _hold_attack_until_charging(player)
    _check(devout_stage1_charged and player.charge_stage() == 0, "顺面再次长按进入蓄力")
    player._tick_charge(Player.AXE_CHARGE_STAGE_1 - player._charge_time + 0.001)
    _check(player.charge_stage() == 1 and player.charge_flash_strength() > 0.95, "只蓄到一段时闪光不误报二段")
    _stage_dummy(enemy, player.position + Vector2(30.0, 0.0), 60)
    player._release_charge()
    _check(player._attack_kind == "axe" and player._heavy_stage == 1, "一段蓄力松开释放一段重击")
    await _wait_physics(10)
    _check(enemy.hp == 34, "一段蓄力重击增伤（60 - 26 = 34），低于二段 35 点")
    Input.action_release("attack")
    await _wait_physics(2)
    Juice.reset()

    # ---------- 逆面蓄力：即刻闪光、增速拖尾、前突、强化下一次普攻 ----------
    for i in enemies.size():
        if is_instance_valid(enemies[i]):
            _stage_dummy(enemies[i], Vector2(410.0 + i * 12.0, 210.0), 30)
    _reset_combat_test_state(player)
    player.facing = 1
    await _wait_physics(1)
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "蓄力连段测试：换到逆面")
    Juice.reset()
    await _wait_physics(2)
    Input.action_press("move_right")
    await _wait_physics(2)
    var defiant_normal_speed := absf(player.velocity.x)
    Input.action_release("move_right")
    await _wait_physics(1)
    _check(defiant_normal_speed > devout_normal_speed and is_equal_approx(defiant_normal_speed, Player.DEFIANT_SPEED * GameState.move_speed_mult()), "逆面基准奔跑速度快于顺面")
    Juice.reset()
    var defiant_charged := await _hold_attack_until_charging(player)
    _check(defiant_charged and player.is_charging() and player.charge_stage() == 1, "逆面长按左键直接触发一段蓄力")
    _check(player.charge_flash_strength() > 0.7 and player._charge_flash_stage == 1, "逆面蓄力触发瞬间出现闪光提示")
    _check(camera != null and camera.is_shaking() and hud_canvas.is_ui_shaking(), "逆面蓄力闪光带动镜头与 HUD 震动")
    _check(hud_canvas.charge_meter_visible(), "逆面蓄力时 HUD 蓄力条亮起")
    Input.action_press("move_right")
    await _wait_physics(6)
    var defiant_charge_speed := absf(player.velocity.x)
    var defiant_trail_count: int = player._trail_points.size()
    Input.action_release("move_right")
    _check(defiant_charge_speed > defiant_normal_speed and is_equal_approx(defiant_charge_speed, defiant_normal_speed * Player.DEFIANT_CHARGE_MOVE_MULT), "逆面蓄力奔跑增速到 114%")
    _check(defiant_trail_count >= 3 and player._trail_ages.size() == player._trail_points.size(), "逆面蓄力奔跑留下连续拖尾点")
    _check(is_equal_approx(Player.TRAIL_COLOR.a, 1.0) and Player.TRAIL_COLOR.r > 0.8 and Player.TRAIL_COLOR.g < 0.4, "逆面拖尾只使用一种不透明朱红纯色")
    _check(player._jitter != Vector2.ZERO, "逆面蓄力时人物同样抖动")
    await _wait_physics(1)
    Juice.reset()
    var defiant_start_x := player.position.x
    Input.action_release("attack")
    await _wait_physics(2)
    _check(not player.is_charging() and player._attack_kind == "dual_heavy", "逆面松开蓄力释放向前突刺")
    _check(player.empowered_light_ready() and not player.is_empowered_attack(), "突刺期间已标记下一次强化普攻待发")
    for i in 30:
        await _wait_physics(1)
        if player._lunge_left <= 0.0:
            break
    var defiant_lunge_distance := player.position.x - defiant_start_x
    _check(defiant_lunge_distance > 76.0 and defiant_lunge_distance < 98.0, "逆面蓄力释放向前突刺固定距离（约 87px）")
    for i in 40:
        await _wait_physics(1)
        if player.state == Player.State.NORMAL:
            break
    _check(player.state == Player.State.NORMAL and player.empowered_light_ready(), "突刺结束后强化普攻待发不会丢失")
    _stage_dummy(enemy, player.position + Vector2(40.0, 0.0), 60)
    player.obsession_stacks = 0
    player._obsession_timer = 0.0
    Juice.reset()
    await _wait_physics(1)
    Input.action_press("attack")
    await _wait_physics(2)
    _check(player.state == Player.State.ATTACK and player._attack_kind == "blade" and player.is_empowered_attack() and not player.empowered_light_ready(), "下一次普攻兑现为强化普攻且只消耗一次")
    var empowered_shake_seen := false
    for i in 4:
        if camera != null and camera.is_shaking() and hud_canvas.is_ui_shaking():
            empowered_shake_seen = true
            break
        await _wait_physics(1)
    _check(empowered_shake_seen, "强化普攻触发屏幕震动与 HUD 抖动")
    var empowered_hit_seen := enemy.hp < 60
    for i in 8:
        if empowered_hit_seen:
            break
        await _wait_physics(1)
        if enemy.hp < 60:
            empowered_hit_seen = true
    _check(empowered_hit_seen and enemy.hp == 46, "强化普攻伤害更高（60 - 14 = 46，普通双刀仅 7）")
    Juice.reset()
    Input.action_release("attack")
    await _wait_physics(2)
    for i in 24:
        await _wait_physics(1)
        if player.state == Player.State.NORMAL and player._attack_cd <= 0.0:
            break
    _check(player.state == Player.State.NORMAL and not player.empowered_light_ready(), "强化普攻结束后回到普通战斗状态")
    _stage_dummy(enemy, player.position + Vector2(28.0, 0.0), 60)
    player.obsession_stacks = 0
    player._obsession_timer = 0.0
    await _wait_physics(1)
    Input.action_press("attack")
    await _wait_physics(2)
    _check(player._attack_kind == "blade" and not player.is_empowered_attack(), "强化只作用于下一次普攻，之后恢复普通双刀")
    var normal_blade_hit_seen := enemy.hp < 60
    for i in 8:
        if normal_blade_hit_seen:
            break
        await _wait_physics(1)
        if enemy.hp < 60:
            normal_blade_hit_seen = true
    _check(normal_blade_hit_seen and enemy.hp == 53, "强化后的下一次普攻回到 7 点伤害（60 - 7 = 53）")
    Juice.reset()
    Input.action_release("attack")
    await _wait_physics(2)
    for i in enemies.size():
        if is_instance_valid(enemies[i]):
            _stage_dummy(enemies[i], Vector2(410.0 + i * 12.0, 210.0), 30)
    _reset_combat_test_state(player)
    player.facing = 1
    await _wait_physics(1)
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEVOUT, "蓄力测试收尾：换回顺面")
    Juice.reset()
    await _wait_physics(2)

    # ---------- 顺面格挡（按住） ----------
    Juice.reset()
    player.hp = Player.MAX_HP
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player.velocity = Vector2.ZERO
    player.facing = 1
    var guard_target: DummyEnemy = enemies[1]
    guard_target.position = player.position + Vector2(20, 0)
    guard_target.velocity = Vector2.ZERO
    guard_target._stagger_t = 0.0
    guard_target._windup = -1.0
    guard_target._strike_t = 0.0
    guard_target._strike_done = true
    player._start_block()
    _check(player.state == Player.State.BLOCK, "顺面右键/K 进入按住格挡")
    offering_before = GameState.offering_total
    var hp_before := player.hp
    player.take_damage(10, guard_target.global_position)
    _check(player.hp == hp_before, "完美格挡不掉血")
    _check(GameState.offering_total == offering_before + 4, "完美格挡 +4 祭品")
    _check(guard_target._stagger_t > 0.9, "完美格挡硬直敌人")
    player._invuln = 0.0
    player._block_parry_timer = 0.0
    hp_before = player.hp
    player.take_damage(10, guard_target.global_position)
    _check(player.hp == hp_before - 2, "普通格挡只受 20% 伤害（10 → 2）")
    player._invuln = 0.0
    player.hp = Player.MAX_HP
    player.state = Player.State.BLOCK
    player._block_parry_timer = 0.0
    hp_before = player.hp
    player.take_damage(10, player.global_position + Vector2(-30, 0))
    _check(player.hp == hp_before - 10, "格挡不挡背后攻击")
    player.state = Player.State.BLOCK
    player._invuln = 0.0
    await _wait_physics(2)
    _check(player.state != Player.State.BLOCK, "松开格挡键退出格挡")

    # ---------- 逆面弹刀（按下瞬间，可弹近战与飞行物） ----------
    Juice.reset()
    for i in enemies.size():
        var e2 = enemies[i]
        if is_instance_valid(e2):
            e2.position = Vector2(390.0 + i * 20.0, 210.0)
            e2.velocity = Vector2.ZERO
            e2._stagger_t = 0.0
    player.hp = Player.MAX_HP
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "换到逆面准备弹刀")
    guard_target.position = player.position + Vector2(20, 0)
    guard_target.velocity = Vector2.ZERO
    guard_target._stagger_t = 0.0
    guard_target._windup = -1.0
    guard_target._strike_t = 0.0
    guard_target._strike_done = true
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._start_parry()
    _check(player.state == Player.State.PARRY, "逆面右键/K 按下进入弹刀")
    offering_before = GameState.offering_total
    hp_before = player.hp
    player.take_damage(10, guard_target.global_position)
    _check(player.hp == hp_before, "弹刀近战成功不掉血")
    _check(GameState.offering_total == offering_before + 4, "弹刀成功 +4 祭品")
    _check(guard_target._stagger_t > 0.9, "弹刀硬直敌人")

    # 弹刀飞行物：反射并造成 12 伤害
    Juice.reset()
    player.hp = Player.MAX_HP
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player.velocity = Vector2.ZERO
    player.facing = 1
    enemy.hp = 30
    enemy.position = player.position + Vector2(90, 0)
    enemy.velocity = Vector2.ZERO
    enemy._stagger_t = 0.0
    enemy._windup = -1.0
    enemy._strike_t = 0.0
    enemy._strike_done = true
    enemy.facing = -1
    guard_target.position = Vector2(440.0, 210.0)
    guard_target.velocity = Vector2.ZERO
    player._start_parry()
    var orb := Projectile.new()
    orb.team = Projectile.Team.ENEMY
    orb.kind = Projectile.Kind.ORB
    orb.damage = 10.0
    orb.velocity = Vector2(-160.0, 0.0)
    orb.life = 2.0
    orb.radius = 5.0
    (main.get("_arena") as Node).add_child(orb)
    orb.global_position = player.global_position + Vector2(34.0, -10.0)
    offering_before = GameState.offering_total
    await _wait_physics(12)
    _check(is_instance_valid(orb) and orb.team == Projectile.Team.PLAYER and orb.kind == Projectile.Kind.REFLECT, "弹刀把飞行物反射回来")
    _check(player.hp == Player.MAX_HP, "弹刀飞行物不掉血")
    _check(GameState.offering_total == offering_before + 4, "弹刀飞行物 +4 祭品")
    if is_instance_valid(orb):
        _check(orb.velocity.x > 0.0 and orb.damage >= 12.0, "反射飞行物反向并造成 12 伤害")
    await _wait_physics(45)
    _check(enemy.hp == 18, "反射飞行物命中假人（30 - 12 = 18）")
    _check(GameState.offering_total == offering_before + 4 + 1, "反射命中 +1 祭品")

    # 弹刀按空：进入硬直，结束后恢复
    Juice.reset()
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._parry_timer = 0.0
    player._start_parry()
    _check(player.state == Player.State.PARRY, "再次进入弹刀窗口")
    await _wait_physics(14)
    _check(player.state == Player.State.HURT, "弹刀按空进入硬直")
    await _wait_physics(24)
    _check(player.state == Player.State.NORMAL, "硬直结束后恢复行动")

    # ---------- 顺面技能：杖芒贯穿 ----------
    Juice.reset()
    for i in enemies.size():
        var e3 = enemies[i]
        if is_instance_valid(e3):
            e3.position = Vector2(420.0 + i * 15.0, 210.0)
            e3.velocity = Vector2.ZERO
            e3._stagger_t = 0.0
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEVOUT, "换回顺面准备技能")
    enemy.hp = 30
    guard_target.hp = 30
    enemy.position = player.position + Vector2(55, 0)
    guard_target.position = player.position + Vector2(105, 0)
    for target in [enemy, guard_target]:
        target.velocity = Vector2.ZERO
        target._stagger_t = 0.0
        target._windup = -1.0
        target._strike_t = 0.0
        target._strike_done = true
        target.facing = -1
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._skill_cd = 0.0
    player.velocity = Vector2.ZERO
    player.facing = 1
    var beam_start_x := player.position.x
    offering_before = GameState.offering_total
    Juice.reset()
    player._start_skill()
    _check(player._attack_kind == "beam" and player._skill_cd > 3.9, "顺面 E 技能：杖芒贯穿并进入 4 秒冷却")
    var beam_recoil_seen := false
    for i in 10:
        await _wait_physics(1)
        if player._recoil_t > 0.0:
            beam_recoil_seen = true
            break
    _check(beam_recoil_seen and player.velocity.x < -20.0, "杖芒出手产生向后的后坐力")
    _check(camera != null and camera.is_shaking() and hud_canvas.is_ui_shaking(), "杖芒出手触发屏幕与 HUD 抖动")
    await _wait_physics(25)
    _check(beam_start_x - player.position.x > 8.0, "杖芒后坐力让主角实际后退一段距离")
    _check(enemy.hp == 12, "杖芒贯穿命中第一个假人（30 - 18 = 12）")
    _check(guard_target.hp == 12, "杖芒贯穿穿透命中第二个假人（30 - 18 = 12）")
    _check(enemy._stagger_t > 0.1 and guard_target._stagger_t > 0.1, "杖芒贯穿硬直敌人")
    _check(GameState.offering_total == offering_before + 2, "贯穿命中两个目标 +2 祭品")
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._start_skill()
    _check(player._skill_cd > 0.0 and player.state == Player.State.NORMAL, "技能冷却中无法再次释放")

    # ---------- 逆面技能：旋刃 ----------
    Juice.reset()
    for i in enemies.size():
        var e4 = enemies[i]
        if is_instance_valid(e4):
            e4.position = Vector2(420.0 + i * 15.0, 210.0)
            e4.velocity = Vector2.ZERO
            e4._stagger_t = 0.0
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._switch_cd = 0.0
    player._switch_face()
    _check(player.face == Player.Face.DEFIANT, "换到逆面准备技能")
    enemy.hp = 30
    guard_target.hp = 30
    enemy.position = player.position + Vector2(-30, 0)
    guard_target.position = player.position + Vector2(40, 0)
    for target2 in [enemy, guard_target]:
        target2.velocity = Vector2.ZERO
        target2._stagger_t = 0.0
        target2._windup = -1.0
        target2._strike_t = 0.0
        target2._strike_done = true
        target2.facing = -1
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._skill_cd = 0.0
    player.velocity = Vector2.ZERO
    var spin_start_x := player.position.x
    offering_before = GameState.offering_total
    Juice.reset()
    player._start_skill()
    _check(player._attack_kind == "spin" and player._invuln >= 0.19, "逆面 E 技能：旋刃（带短暂无敌）")
    await _wait_physics(3)
    _check(enemy.hp == 15 and guard_target.hp == 15, "旋刃命中前后两个假人（30 - 15 = 15）")
    _check(GameState.offering_total == offering_before + 2, "旋刃命中两个目标 +2 祭品")
    _check(player._recoil_t > 0.0 and player.velocity.x < -10.0, "旋刃出手产生向后后坐力")
    _check(camera != null and camera.is_shaking() and hud_canvas.is_ui_shaking(), "旋刃出手触发屏幕与 HUD 抖动")
    _check(player.position.x < spin_start_x - 0.5, "旋刃后坐力把主角向后推开")

    # ---------- 拼刀 ----------
    Juice.reset()
    enemy.position = Vector2(440.0, 210.0)
    enemy.velocity = Vector2.ZERO
    caster.position = Vector2(455.0, 210.0)
    caster.velocity = Vector2.ZERO
    player.hp = Player.MAX_HP
    player._invuln = 0.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._attack_cd = 0.0
    player._heavy_cd = 0.0
    player._clash_lock = 0.0
    player._hold_armed = false
    player.facing = 1
    player.velocity = Vector2.ZERO
    guard_target.hp = 30
    guard_target.position = player.position + Vector2(26, 0)
    guard_target.velocity = Vector2.ZERO
    guard_target._stagger_t = 0.0
    guard_target._windup = -1.0
    guard_target._windup_kind = "melee"
    guard_target._strike_t = DummyEnemy.STRIKE_WINDOW
    guard_target._strike_done = false
    guard_target._attack_cd = 0.0
    guard_target.facing = -1
    offering_before = GameState.offering_total
    player._start_light()
    await _wait_physics(5)
    _check(player.hp == Player.MAX_HP - Player.CLASH_SELF_DAMAGE, "拼刀主角掉 4 血")
    _check(guard_target.hp == 26, "拼刀敌人掉 4 血（30 - 4 = 26）")
    _check(player.state == Player.State.HURT, "拼刀后主角被弹开")
    _check(guard_target._stagger_t > 0.1, "拼刀后敌人被弹开")
    _check(GameState.offering_total == offering_before, "拼刀不给祭品")
    _check(player.velocity.x < 0.0 and guard_target.velocity.x > 0.0, "拼刀双方反向弹开")

    # ---------- 远程假人发射（可被弹刀的飞行物） ----------
    Juice.reset()
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._invuln = 0.0
    player.velocity = Vector2.ZERO
    player.hp = Player.MAX_HP
    guard_target.position = Vector2(440.0, 210.0)
    guard_target.velocity = Vector2.ZERO
    caster.hp = 30
    caster.position = player.position + Vector2(150, 0)
    caster.velocity = Vector2.ZERO
    caster._attack_cd = 0.0
    caster._windup = -1.0
    caster._strike_t = 0.0
    caster._strike_done = true
    caster.facing = -1
    caster.aggro_range = 230.0
    await _wait_physics(2)
    _check(caster._windup >= 0.0 and caster._windup_kind == "shot", "远程假人蓄力准备投掷")
    await _wait_physics(36)
    var enemy_orb_found := false
    for node in get_tree().get_nodes_in_group("projectiles"):
        if node is Projectile and (node as Projectile).team == Projectile.Team.ENEMY:
            enemy_orb_found = true
    _check(enemy_orb_found, "远程假人发射敌方飞行物")
    for node in get_tree().get_nodes_in_group("projectiles"):
        if node is Projectile and (node as Projectile).team == Projectile.Team.ENEMY:
            node.queue_free()
    caster.aggro_range = 0.0
    caster._windup = -1.0
    caster._windup_kind = "melee"

    # ---------- 每满 100 祭品献祭 ----------
    var altar_events: Array[int] = []
    var record_altar_offering := func(total: int) -> void: altar_events.append(total)
    EventBus.altar_offering.connect(record_altar_offering)
    var offering_before_altar := GameState.offering_total
    var expected_altars := floori((offering_before_altar + 100) / 100.0) - floori(offering_before_altar / 100.0)
    GameState.add_offering(GameState.FACE_DEVOUT, 100)
    EventBus.altar_offering.disconnect(record_altar_offering)
    _check(altar_events.size() == expected_altars and expected_altars >= 1, "祭品跨过整百触发献祭")
    _check(not altar_events.is_empty() and altar_events[-1] % 100 == 0, "献祭额度是整百")
    _check((enemies[0] as DummyEnemy)._stagger_t > 1.0, "献祭眩晕近处敌人")
    _check(caster._stagger_t > 1.0, "献祭眩晕远处敌人")

    # ---------- 出口门判定 ----------
    var arena: GrayboxArena = main.get("_arena")
    _check(arena != null and arena.is_at_exit(440.0), "出口门在右侧可达")
    _check(arena != null and not arena.is_at_exit(100.0), "场地左侧不算出口")

    # 命中停顿自动结束，恢复正常速度（等到献祭音效播完再退出，避免退出时音频泄漏）
    await get_tree().create_timer(1.2, true, false, true).timeout
    _check(is_equal_approx(Engine.time_scale, 1.0), "停顿结束后 time_scale 恢复 1.0")

    # ---------- HUD：弹簧惯性回弹、受击延迟残血、跳跃 / 落地弹动 ----------
    Juice.reset()
    player._invuln = 3.0
    player.state = Player.State.NORMAL
    player._attack_kind = ""
    player._charging = false
    player._jitter = Vector2.ZERO
    player.velocity = Vector2.ZERO
    player.position = Vector2(160.0, 210.0)
    player.hp = player.max_hp
    await _wait_physics(3)
    await get_tree().create_timer(0.95, true, false, true).timeout
    _check(not hud_canvas.is_ui_shaking(), "HUD 在上一轮冲击后已自动归位")

    Juice.ui_shake(4.0, 0.2)
    _advance_hud(hud_canvas, 2)
    var hud_offsets_now: Dictionary = hud_canvas.ui_offsets()
    _check(hud_canvas.is_ui_shaking(), "HUD 收到冲击后进入整体惯性回弹")
    _check(hud_offsets_now["vitals"].y > 0.0 and hud_offsets_now["charge"].y > 0.0 and hud_offsets_now["offering"].y < 0.0 and hud_offsets_now["skill"].y < 0.0, "冲击时上方血条 / 蓄力条向下沉，底部祭品 / 技能向上托")
    _check(hud_offsets_now["vitals"] != hud_offsets_now["offering"] and hud_offsets_now["skill"] != hud_offsets_now["charge"], "HUD 各模块因惯性不同产生不同位移")
    await get_tree().create_timer(1.25, true, false, true).timeout
    var hud_offsets_settled: Dictionary = hud_canvas.ui_offsets()
    _check(not hud_canvas.is_ui_shaking() and hud_offsets_settled["vitals"] == Vector2.ZERO and hud_offsets_settled["skill"] == Vector2.ZERO and hud_offsets_settled["offering"] == Vector2.ZERO and hud_offsets_settled["charge"] == Vector2.ZERO, "弹簧阻尼让 HUD 回落、过冲后自动归位")

    # 真实按下跳跃：HUD 捕捉离地，血条先向上弹；落地再向下压。
    var jump_before := int(hud_canvas.jump_bounce_count())
    var land_before := int(hud_canvas.land_bounce_count())
    Input.action_release("jump")
    await _wait_physics(1)
    Input.action_press("jump")
    var airborne_seen := false
    for i in 10:
        await _wait_physics(1)
        if int(hud_canvas.jump_bounce_count()) > jump_before:
            airborne_seen = true
            break
    Input.action_release("jump")
    _check(airborne_seen and not player.is_on_floor(), "真实跳跃离地被 HUD 捕捉")
    _advance_hud(hud_canvas, 3)
    _check(hud_canvas.ui_offsets()["vitals"].y < 0 and hud_canvas.vitals_bounce_velocity().y < 0.0, "起跳时血条向上弹起（负 Y，带向上速度）")
    var landed_seen := false
    for i in 90:
        await _wait_physics(1)
        if int(hud_canvas.land_bounce_count()) > land_before:
            landed_seen = true
            break
    _check(landed_seen and player.is_on_floor(), "跳跃落地被 HUD 捕捉")
    _advance_hud(hud_canvas, 3)
    _check(hud_canvas.ui_offsets()["vitals"].y > 0 and hud_canvas.vitals_bounce_velocity().y > 0.0, "落地时血条向下轻压（正 Y）再回弹")

    # 受击：血条本体下沉，同时留一段暖橙残血等待排空；受击的小弹起不算主动跳跃。
    await get_tree().create_timer(0.95, true, false, true).timeout
    player._invuln = 0.0
    player.obsession_stacks = 0
    player._obsession_timer = 0.0
    player.state = Player.State.NORMAL
    player.velocity = Vector2.ZERO
    var jumps_before_hurt := int(hud_canvas.jump_bounce_count())
    player.take_damage(24, player.position + Vector2(40.0, 0.0))
    _advance_hud(hud_canvas, 1)
    var damage_ratio := float(player.hp) / float(player.max_hp)
    _check(player.hp == player.max_hp - 24 and player.state == Player.State.HURT, "受击测试造成 24 点伤害并进入硬直")
    _check(hud_canvas.hp_lag_ratio() > damage_ratio + 0.1, "掉血后先留下暖色延迟残血")
    _check(hud_canvas.ui_offsets()["vitals"].y > 0 and hud_canvas.vitals_bounce_velocity().y > 0.0, "受击时血条先向下沉并回弹")
    _check(int(hud_canvas.jump_bounce_count()) == jumps_before_hurt, "受击小弹起不会误判为主动跳跃")
    await get_tree().create_timer(0.12, true, false, true).timeout
    _check(hud_canvas.hp_lag_ratio() > damage_ratio + 0.1, "延迟残血会短暂停留再排空")
    await get_tree().create_timer(1.05, true, false, true).timeout
    _check(absf(hud_canvas.hp_lag_ratio() - damage_ratio) < 0.01, "延迟残血最终排空到当前血量")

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
    _check(home.is_bgm_playing() and home.is_bgm_looping(), "主页加载并自动循环播放主题背景音乐")
    home._process(0.8)
    _check(is_equal_approx(home.bgm_linear_volume(), Home.BGM_TARGET_LINEAR), "主页背景音乐平滑渐入至基准音量")
    home._move_selection(1)
    home._move_selection(1)
    _check(home.selected == 2, "下键移到第三项")
    home._move_selection(1)
    _check(home.selected == 0, "下键在末尾循环回第一项")
    home._open_help()
    _check(home.phase == Home.Phase.HELP, "操作说明可打开")
    home._process(0.4)
    _check(is_equal_approx(home.bgm_linear_volume(), Home.BGM_HELP_LINEAR), "打开操作说明时背景音乐自动柔和压低（Ducking）")
    var help_text_fits := true
    for help_line in Home.HELP_LINES:
        if home._font_body.get_string_size(help_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x > 272.0:
            help_text_fits = false
    for help_line in Home.HELP_NOTE_LINES:
        if home._font_body.get_string_size(help_line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > 272.0:
            help_text_fits = false
    _check(help_text_fits, "操作说明全部行宽不超过面板内宽")
    var bots_help_found := false
    for help_line in Home.HELP_NOTE_LINES:
        if help_line.contains("B") and help_line.contains("定身") and help_line.contains("恢复"):
            bots_help_found = true
    _check(bots_help_found, "操作说明提示 B 定身 / 恢复假人")
    home._close_help()
    _check(home.phase == Home.Phase.IDLE, "操作说明可关闭")
    home._begin_start()
    _check(home.phase == Home.Phase.FADING_START, "确认开始进入淡出")
    home.phase = Home.Phase.IDLE
    home.phase_time = 0.0
    home.fade = 0.0

    # 存档与局外字段的备份已在 _run() 开头完成；主页测试结束后原样还原，避免污染玩家存档。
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
    var legacy_file := FileAccess.open(save_global, FileAccess.WRITE)
    if legacy_file != null:
        legacy_file.store_string('{"meta_incense": 7, "altar_level": 2, "runs_started": 3, "endings_seen": [], "left_through_door": true}')
        legacy_file.close()
    GameState.load_meta()
    _check(GameState.meta_offering == 7 and GameState.altar_level == 2 and GameState.left_through_door, "旧存档 meta_incense 兼容读入为祭品")
    _check(GameState.deaths_total == 0 and GameState.last_run_room == 0 and GameState.last_run_prev_room == 0 and is_equal_approx(GameState.last_run_time_sec, 0.0) and GameState.last_run_offering == 0 and GameState.last_run_result == "", "旧存档缺失死亡与战后报数字段时使用默认值")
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

    # 旧存档测试收尾后清空大厅相关局外状态，让大厅测试从干净进度开始；真实存档在最末统一还原。
    GameState.left_through_door = false
    GameState.meta_offering = 0
    GameState.altar_level = 0
    GameState.runs_started = 0
    GameState.endings_seen = []
    GameState.upgrades = {}
    GameState.blessing_id = ""
    GameState.deaths_total = 0
    GameState.last_run_room = 0
    GameState.last_run_prev_room = 0
    GameState.last_run_time_sec = 0.0
    GameState.last_run_offering = 0
    GameState.last_run_result = ""
    GameState.last_run_devout = 0
    GameState.last_run_defiant = 0
    GameState.last_run_kind = ""

    # ---------- 大厅：走动、站点布局、未标侧门、递进台词与战后报数 ----------
    _check(Home.START_SCENE == "res://scenes/hub.tscn", "主页「开始朝圣」进入大厅")
    _check(main.exit_scene() == "res://scenes/hub.tscn", "关卡退出去向是大厅")
    main.queue_free()
    await get_tree().process_frame
    var hub_scene: PackedScene = load("res://scenes/hub.tscn")
    _check(hub_scene != null, "大厅场景可加载")
    if hub_scene == null:
        _finish()
        return
    var hub: Hub = hub_scene.instantiate()
    hub.debug_block_scene_change = true
    add_child(hub)
    await get_tree().process_frame
    _check(Hub.STATIONS.size() == 6, "大厅有六个站点（含最左端隐藏的未标侧门）")
    var stations_ordered := true
    var stations_disjoint := true
    for si in range(Hub.STATIONS.size() - 1):
        var a_st: Dictionary = Hub.STATIONS[si]
        var b_st: Dictionary = Hub.STATIONS[si + 1]
        if float(a_st["x"]) >= float(b_st["x"]):
            stations_ordered = false
        if float(a_st["x"]) + float(a_st["half"]) >= float(b_st["x"]) - float(b_st["half"]):
            stations_disjoint = false
    _check(stations_ordered and stations_disjoint, "大厅站点从左到右有序且交互热区互不重叠")
    _check(hub.mode == Hub.Mode.WALK and is_equal_approx(hub.player_x, Hub.WAKE_X) and is_equal_approx(Hub.START_X, Hub.WAKE_X), "进大厅在老僧与祭坛底座旁的醒来点醒来")
    _check(hub.near_id == "", "醒来点落在热区空隙中，不误触发站点")
    _check(hub.backdrop != null and hub.avatar != null and hub.overlay != null, "大厅背景 / 小人 / 叠加层已创建")
    _check(hub.panel_kind == "" and hub.arrived_kind == "" and hub._notice_text == "", "首次进入大厅不显示结算提示")

    # 走动
    Input.action_press("move_left")
    hub._process(0.3)
    Input.action_release("move_left")
    _check(hub.player_x < Hub.START_X - 20.0, "大厅内可左右走动")
    _check(is_equal_approx(hub.avatar.position.x, roundf(hub.player_x)) and hub.avatar.moving, "小人跟随位置并播放走路")
    hub._process(0.05)
    _check(not hub.avatar.moving, "松开方向键后停下")
    hub.player_x = 126.0
    hub._update_near()
    _check(hub.near_id == "altar" and hub.backdrop.near_id == "altar", "走到祭坛前锁定站点")
    hub.player_x = Hub.WAKE_X
    hub._update_near()
    _check(hub.near_id == "", "离开站点后取消锁定")

    # 翻面
    var face_before := hub.face
    hub._flip_face()
    _check(hub.face != face_before and hub.avatar.face == hub.face, "大厅内 Q 翻面切换小人")
    hub._flip_face()
    _check(hub.face == face_before, "再翻一次回到原面")

    # 焊坛老僧：领恩典 + 死亡次数递进开场白
    hub.player_x = 76.0
    hub._update_near()
    _check(hub.near_id == "priest", "走到焊坛老僧前")
    hub._interact()
    _check(hub.mode == Hub.Mode.PANEL and hub.panel_kind == "priest", "F 打开焊坛老僧面板")
    var priest_rows: Array = hub.panel_rows()
    _check(priest_rows.size() == GameState.BLESSINGS.size() + 1 and str(priest_rows[-1]["id"]) == "none", "焊坛老僧面板列出三份恩典与不领")
    _check(hub.panel_title() == "焊坛老僧 · 领受恩典" and hub.panel_header_right().contains("未领") and hub.panel_blurb().size() == 2, "焊坛老僧面板标题 / 恩典状态 / 台词完整")
    _check(hub.near_id == "", "打开面板时清空站点锁定")
    hub._move_panel(1)
    _check(hub.panel_index == 1, "面板选择可下移")
    hub._move_panel(-1)
    _check(hub.panel_index == 0, "面板选择可上移")
    hub._confirm_panel()
    _check(GameState.blessing_id == "ember" and hub.mode == Hub.Mode.WALK and hub.panel_kind == "", "选中第一份恩典并关闭面板")
    _check(GameState.max_hp_bonus() == 20 and hub._toast_text.contains("余烬"), "恩典余烬提高最大生命并弹出反馈")
    _check(hub.near_id == "priest", "关闭面板后重新锁定站点")
    # 再开一次选取「不领恩典」清空
    hub._interact()
    hub.panel_index = priest_rows.size() - 1
    hub._confirm_panel()
    _check(GameState.blessing_id == "" and hub._toast_text.contains("空着手"), "可向焊坛老僧选「不领恩典」清空")
    hub._interact()
    hub.panel_index = 0
    hub._confirm_panel()
    _check(GameState.blessing_id == "ember", "重新领回余烬")

    # 焊坛老僧死亡次数递进原话校验
    _check(hub.priest_opening_lines(1) == ["先别动。", "肩上的蜡还没凉。"], "焊坛老僧第 1 次死亡开场白精确匹配")
    _check(hub.priest_opening_lines(2) == ["旧的那副，拿去填沟了。", "手还是这一双。"] and hub.priest_opening_lines(4) == ["旧的那副，拿去填沟了。", "手还是这一双。"], "焊坛老僧第 2–4 次死亡开场白精确匹配")
    _check(hub.priest_opening_lines(5) == ["线用掉一半了。", "你先坐着。"] and hub.priest_opening_lines(9) == ["线用掉一半了。", "你先坐着。"], "焊坛老僧第 5–9 次死亡开场白精确匹配")
    _check(hub.priest_opening_lines(10, false) == ["我记得你第一次坐在这里。", "那时候你不怎么抖。"], "焊坛老僧第 10 次及以上默认开场白精确匹配")
    _check(hub.priest_opening_lines(10, true) == ["角落那扇门没上锁。", "走的时候，把吊坠放桌上。"], "焊坛老僧高死亡次数交替开场白精确匹配")

    # 灰市执事：永久升级
    hub.player_x = 358.0
    hub._update_near()
    _check(hub.near_id == "vendor", "走到灰市执事前")
    hub._interact()
    _check(hub.mode == Hub.Mode.PANEL and hub.panel_kind == "vendor", "打开赎罪券面板")
    var vendor_rows: Array = hub.panel_rows()
    _check(vendor_rows.size() == 4 and vendor_rows.size() == GameState.UPGRADES.size(), "赎罪券面板列出四张赎罪券")
    _check(hub.panel_title() == "灰市执事" and hub.panel_header_right().contains("0"), "灰市执事面板标题与焚值数")
    hub._confirm_panel()
    _check(GameState.upgrade_level("ash") == 0 and hub._toast_text.contains("还差 30"), "焚值不够时不能买并提示差额")
    GameState.meta_offering = 30
    hub._confirm_panel()
    _check(GameState.upgrade_level("ash") == 1, "焚值足够时买到赎罪券")
    _check(GameState.meta_offering == 0 and GameState.altar_level == 1, "买赎罪券扣焚值并让坛位 +1")
    _check(hub.mode == Hub.Mode.PANEL and hub.backdrop.buy_flash > 0.0, "买完面板保持打开且祭坛闪光")
    var saved_hub: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_global))
    var saved_hub_ok := typeof(saved_hub) == TYPE_DICTIONARY
    if saved_hub_ok:
        var sd := saved_hub as Dictionary
        var su: Variant = sd.get("upgrades", {})
        saved_hub_ok = typeof(su) == TYPE_DICTIONARY and int((su as Dictionary).get("ash", 0)) == 1 and int(sd.get("altar_level", 0)) == 1
    _check(saved_hub_ok, "赎罪券与坛位写入存档")
    # 满级不能再买
    GameState.upgrades["ash"] = GameState.upgrade_max_level("ash")
    GameState.meta_offering = 999
    var ash_lv := GameState.upgrade_level("ash")
    hub._confirm_panel()
    _check(GameState.upgrade_level("ash") == ash_lv and GameState.meta_offering == 999 and hub._toast_text.contains("到顶"), "满级赎罪券不能再买")
    # 鼠标点击第二行买到更长的杖，点击面板外关闭
    var click_pos := hub.panel_row_rect(1).get_center()
    hub._handle_click(click_pos)
    _check(GameState.upgrade_level("staff") == 1 and hub.panel_index == 1, "鼠标点击面板行可购买赎罪券")
    hub._handle_click(Vector2(8.0, 8.0))
    _check(hub.mode == Hub.Mode.WALK, "点击面板外关闭面板")

    # 祭坛：查看局外进度
    hub.player_x = 126.0
    hub._update_near()
    hub._interact()
    _check(hub.mode == Hub.Mode.PANEL and hub.panel_kind == "altar", "打开祭坛面板")
    _check(hub.panel_rows().is_empty() and hub.panel_title() == "祭坛", "祭坛面板只有信息没有选项")
    var altar_lines: Array = hub.altar_lines()
    var altar_text := ""
    for pair in altar_lines:
        altar_text += str(pair[0]) + str(pair[1])
    _check(altar_lines.size() >= 5 and altar_text.contains("余烬") and altar_text.contains("多一截香灰"), "祭坛面板列出当前恩典与赎罪券")
    _check(hub.panel_hint().contains("关闭"), "信息面板提示可关闭")
    hub._confirm_panel()
    _check(hub.mode == Hub.Mode.WALK, "祭坛面板确认后关闭")

    # 废片：电缆阴影独立站点 + 死亡次数递进 + 战后报数
    hub.player_x = 218.0
    hub._update_near()
    _check(hub.near_id == "shadow" and hub.backdrop.shadow_attention > 0.5, "靠近废片时废片注视")
    hub._interact()
    _check(hub.mode == Hub.Mode.PANEL and hub.panel_kind == "shadow" and hub.panel_title() == "废片", "按 F 打开废片对话面板")
    _check(hub.shadow_lines().size() >= 2 and hub.panel_rows().is_empty(), "废片有台词但无可选项")
    hub._close_panel()
    _check(hub.mode == Hub.Mode.WALK and hub.near_id == "shadow", "关闭对话回到站点范围")

    # 废片死亡递进与随机吊坠原话校验
    _check(hub.shadow_death_lines(1) == ["拖回来的时候，你的手还攥着。", "现在松开了。"], "废片第 1 次死亡台词精确匹配")
    _check(hub.shadow_death_lines(2) == ["这次停了很久。", "比上一次久。"] and hub.shadow_death_lines(4) == ["这次停了很久。", "比上一次久。"], "废片第 2–4 次死亡台词精确匹配")
    _check(hub.shadow_death_lines(5) == ["线头露出来了。", "左边。"] and hub.shadow_death_lines(9) == ["线头露出来了。", "左边。"], "废片第 5–9 次死亡台词精确匹配")
    _check(hub.shadow_death_lines(10) == ["上一具的眉毛有点歪。", "这一具没有。"], "废片第 10 次及以上死亡台词精确匹配")
    _check(hub.shadow_death_lines(3, true) == ["刚才我听见吊坠响了一声。", "这里本来没有那种声音。"], "废片随机吊坠台词精确匹配")

    # 废片战后报数校验
    _check(Hub.format_run_time(35.0) == "不到一分钟" and Hub.format_run_time(724.0) == "12分04秒", "战后报数时间格式化正确")
    GameState.last_run_result = "died"
    GameState.last_run_room = 3
    GameState.last_run_prev_room = 2
    GameState.last_run_time_sec = 724.0
    GameState.last_run_offering = 48
    GameState.last_run_devout = 30
    GameState.last_run_defiant = 18
    _check(hub.shadow_report_lines() == ["第 3 间。", "12分04秒。", "48。", "比上次多了一间。"], "废片普通报数与比上次多走一间精确匹配")
    _check(hub.shadow_ratio_lines(60, 40) == ["顺面 60%，逆面 40%。", "都进同一个炉子了。"], "废片顺逆占比预留接口精确匹配")
    GameState.last_run_room = 1
    GameState.last_run_prev_room = 2
    GameState.last_run_time_sec = 12.0
    GameState.last_run_offering = 0
    _check(hub.shadow_report_lines() == ["第一间。", "不到一分钟。", "零。"], "废片零收获 / 刚出门即死报数精确匹配")
    GameState.last_run_result = "door"
    _check(hub.shadow_report_lines() == ["这次没有数。", "线是空的。"], "废片未标侧门离开后报数精确匹配")

    # 最左端未标侧门：无提示、交互后黑屏离开并写入存档
    GameState.left_through_door = false
    GameState.last_run_result = "died"
    hub.player_x = 24.0
    hub._update_near()
    _check(hub.near_id == "side_door" and bool(hub.near_station().get("hidden", false)) and str(hub.near_station().get("prompt", "")) == "", "最左端未标侧门无文字提示与标签")
    hub._interact()
    _check(hub.mode == Hub.Mode.DOOR_FADE_OUT and hub.is_fading(), "未标侧门按 F 进入黑屏淡出")
    hub._process(Hub.DOOR_FADE_TIME + 0.05)
    _check(hub.mode == Hub.Mode.DOOR_TEXT and GameState.left_through_door and GameState.last_run_result == "door", "未标侧门黑屏并记录离开与 door 状态")
    var saved_side_door: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_global))
    _check(typeof(saved_side_door) == TYPE_DICTIONARY and bool((saved_side_door as Dictionary).get("left_through_door", false)) and str((saved_side_door as Dictionary).get("last_run_result", "")) == "door", "未标侧门离开状态写入 save.json")
    hub.mode = Hub.Mode.WALK
    hub._fade_t = 0.0

    # 朝圣之门与回主页的淡出
    hub.player_x = 434.0
    hub._update_near()
    _check(hub.near_id == "gate", "走到朝圣之门")
    hub._interact()
    _check(hub.mode == Hub.Mode.FADING_RUN and hub.is_fading() and hub.fade_target_scene() == "res://scenes/chapter.tscn", "进门淡出去第一章")
    hub.mode = Hub.Mode.WALK
    hub._fade_t = 0.0
    hub.player_x = 434.0
    hub._update_near()
    hub._leave_to_home()
    _check(hub.mode == Hub.Mode.FADING_HOME and hub.fade_target_scene() == "res://scenes/home.tscn", "Esc 淡出回主页")
    hub.mode = Hub.Mode.WALK
    hub._fade_t = 0.0
    hub._update_near()
    hub.queue_free()
    await get_tree().process_frame

    # 回大厅：死亡结算新文案 & 在老僧和底座旁醒来
    GameState.last_run_kind = "died"
    GameState.last_run_result = "died"
    GameState.last_run_offering = 42
    var hub2: Hub = hub_scene.instantiate()
    add_child(hub2)
    await get_tree().process_frame
    _check(hub2._notice_text == "躯壳报废 · 双臂已回收 · 焚值 +42 已记账" and hub2._notice_timer > 0.0, "死亡回大厅提示新结算文案")
    _check(is_equal_approx(hub2.player_x, Hub.WAKE_X), "死亡回大厅在老僧与底座旁边醒来")
    _check(GameState.last_run_kind == "" and hub2.arrived_kind == "died" and GameState.last_run_offering == 42, "到账提示只弹一次且保留 last_run_offering 供废片报数")
    _check(hub2.result_text("left", 0).contains("两手空空") and hub2.result_text("cleared", 5).contains("+5"), "结算文案覆盖清空与空手离开")
    _check(hub2.panel_blurb().is_empty(), "未知面板不产生残留内容")
    hub2.queue_free()
    await get_tree().process_frame

    # 局外加成汇总
    GameState.upgrades = {"ash": 1, "blade": 2, "staff": 2, "breath": 1}
    GameState.blessing_id = "blaze"
    _check(is_equal_approx(GameState.staff_range_mult(), 1.3) and is_equal_approx(GameState.blade_speed_mult(), 1.2), "赎罪券射程 / 攻速倍率生效")
    _check(GameState.extra_dash_charges() == 1 and GameState.max_hp_bonus() == 20, "冲刺次数与生命上限加成")
    _check(is_equal_approx(GameState.damage_mult(), 1.1), "恩典灼刃提高伤害")
    GameState.set_blessing("haste")
    _check(is_equal_approx(GameState.move_speed_mult(), 1.1), "恩典疾行提高移速")
    GameState.set_blessing("")
    _check(is_equal_approx(GameState.damage_mult(), 1.0) and is_equal_approx(GameState.move_speed_mult(), 1.0) and GameState.blessing_name() == "未领", "清空恩典后倍率复原")

    # 带着赎罪券与恩典重新进入关卡
    GameState.upgrades = {"ash": 1, "blade": 2, "staff": 2, "breath": 1}
    GameState.blessing_id = "ember"
    var main2: Node = scene.instantiate()
    add_child(main2)
    await _wait_physics(30)
    var p2: Player = get_tree().get_first_node_in_group("player")
    _check(p2 != null and p2 != player, "带着赎罪券重新进入关卡")
    if p2 != null:
        _check(p2.max_hp == 140 and p2.hp == 140, "余烬 + 多一截香灰使开局 140 血")
        _check(p2.dash_charges() == 2 and p2.max_dash_charges() == 2, "第二口气多一次冲刺")
        p2._start_dash()
        p2._start_dash()
        _check(p2.dash_charges() == 0, "两次冲刺耗尽充能")
        p2._physics_process(Player.DASH_COOLDOWN + 0.01)
        _check(p2.dash_charges() == 1, "冲刺充能按冷却逐次恢复（第一次）")
        p2._physics_process(Player.DASH_COOLDOWN + 0.01)
        _check(p2.dash_charges() == 2, "冲刺充能按冷却逐次恢复（第二次）")
        _check(p2._scaled_damage(10.0) == 10, "无偏执无灼刃时伤害 10 → 10")
        p2.face = Player.Face.DEVOUT
        p2.state = Player.State.NORMAL
        p2._attack_kind = ""
        p2._attack_cd = 0.0
        p2._heavy_cd = 0.0
        p2._skill_cd = 0.0
        var beam2: Projectile = null
        p2._start_skill()
        for i in 10:
            await _wait_physics(1)
            for node in get_tree().get_nodes_in_group("projectiles"):
                if node is Projectile and (node as Projectile).kind == Projectile.Kind.BEAM:
                    beam2 = node as Projectile
            if beam2 != null:
                break
        var expected_range := Player.BEAM_RANGE * GameState.staff_range_mult()
        var beam_range := beam2.life * absf(beam2.velocity.x) if beam2 != null else -1.0
        _check(beam2 != null and beam2.pierce and absf(beam_range - expected_range) <= Player.BEAM_SPEED / 30.0, "更长的杖让杖芒贯穿射程 +30%")
        p2.face = Player.Face.DEFIANT
        p2._attack_cd = 0.0
        p2._heavy_cd = 0.0
        p2._start_light()
        _check(p2._attack_cd < Player.BLADE_CD and is_equal_approx(p2._attack_cd, Player.BLADE_CD / 1.2), "快半拍的双刃让逆面攻速 +20%")
    GameState.blessing_id = "blaze"
    if p2 != null:
        _check(p2._scaled_damage(10.0) == 11, "恩典灼刃让伤害 10 → 11")
    main2.queue_free()
    await get_tree().process_frame

    # ---------- 还原真实存档与局外状态 ----------
    GameState.left_through_door = door_flag_before
    GameState.meta_offering = meta_before
    GameState.altar_level = altar_before
    GameState.runs_started = runs_before
    GameState.endings_seen = endings_before
    GameState.upgrades = upgrades_before
    GameState.blessing_id = blessing_before
    GameState.deaths_total = deaths_before
    GameState.last_run_room = last_room_before
    GameState.last_run_prev_room = last_prev_room_before
    GameState.last_run_time_sec = last_time_before
    GameState.last_run_offering = last_offering_before
    GameState.last_run_result = last_result_before
    GameState.last_run_devout = last_devout_before
    GameState.last_run_defiant = last_defiant_before
    GameState.last_run_kind = ""
    if had_save:
        var restore_final := FileAccess.open(save_global, FileAccess.WRITE)
        if restore_final != null:
            restore_final.store_string(save_backup)
            restore_final.close()
    else:
        DirAccess.remove_absolute(save_global)
    _check(GameState.upgrades == upgrades_before and GameState.blessing_id == blessing_before, "测试已还原局外状态")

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
