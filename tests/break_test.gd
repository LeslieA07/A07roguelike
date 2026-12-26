extends Node
## 顺面破招专项回归：用真实攻击输入、真实物理帧与项目里的 Player / DummyEnemy 验证
## 「只认金框」「空挥有代价」「普通 / 精英 / Boss 收益与抗性不同」。
## 运行：godot --headless --path . res://tests/break_test.tscn

const FLOOR_Y := 300.0
const PLAYER_START := Vector2(140.0, 283.0)
const ENEMY_START := Vector2(190.0, 283.0)
const DT := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []
var _world: Node2D
var _player: Player
var _snapshot: Dictionary = {}


func _ready() -> void:
    _run.call_deferred()


func _check(cond: bool, label: String) -> void:
    _checks += 1
    if cond:
        print("[PASS] ", label)
    else:
        print("[FAIL] ", label)
        _failures.append(label)


func _near(a: float, b: float, eps: float = 0.015) -> bool:
    return absf(a - b) <= eps


func _wait_physics(frames: int) -> void:
    for i in frames:
        await get_tree().physics_frame


func _wait_until(cond: Callable, max_frames: int) -> bool:
    for i in max_frames:
        if cond.call():
            return true
        await get_tree().physics_frame
    return cond.call()


func _release_inputs() -> void:
    for action in ["move_left", "move_right", "jump", "dash", "attack", "guard", "skill", "switch_face", "interact", "toggle_bots"]:
        Input.action_release(action)


func _backup_state() -> void:
    _snapshot = {
        "upgrades": GameState.upgrades.duplicate(true),
        "blessing_id": GameState.blessing_id,
        "fire_enabled": GameState.fire_enabled,
        "fire_paused": GameState.fire_paused,
        "fire_gauge": GameState.fire_gauge,
        "fire_active": GameState.fire_active,
        "fire_time_left": GameState.fire_time_left,
        "fire_lockout": GameState.fire_lockout,
        "_fire_since_gain": GameState._fire_since_gain,
        "_fire_chain_t": GameState._fire_chain_t,
        "_fire_chain_count": GameState._fire_chain_count,
        "offering_total": GameState.offering_total,
        "offering_devout": GameState.offering_devout,
        "offering_defiant": GameState.offering_defiant,
        "spirit_media": GameState.spirit_media,
    }
    GameState.upgrades = {}
    GameState.blessing_id = ""
    _reset_economy()


func _restore_state() -> void:
    for key in _snapshot.keys():
        GameState.set(key, _snapshot[key])


func _reset_economy() -> void:
    GameState.fire_enabled = true
    GameState.fire_paused = false
    GameState.fire_gauge = 0.0
    GameState.fire_active = false
    GameState.fire_time_left = 0.0
    GameState.fire_lockout = 0.0
    GameState._fire_since_gain = 0.0
    GameState._fire_chain_t = -1.0
    GameState._fire_chain_count = 0
    GameState.offering_total = 0
    GameState.offering_devout = 0
    GameState.offering_defiant = 0
    GameState.spirit_media = 0


func _clear_world() -> void:
    _release_inputs()
    if is_instance_valid(_world):
        _world.queue_free()
    _world = null
    _player = null
    await get_tree().process_frame
    await get_tree().physics_frame


func _new_world(defs: Array) -> Array:
    await _clear_world()
    _reset_economy()
    _world = Node2D.new()
    _world.name = "BreakTestWorld"
    add_child(_world)
    var floor_body := StaticBody2D.new()
    floor_body.collision_layer = 1
    floor_body.collision_mask = 0
    floor_body.position = Vector2(600.0, FLOOR_Y + 20.0)
    var floor_shape := CollisionShape2D.new()
    var floor_rect := RectangleShape2D.new()
    floor_rect.size = Vector2(2000.0, 40.0)
    floor_shape.shape = floor_rect
    floor_body.add_child(floor_shape)
    _world.add_child(floor_body)

    _player = Player.new()
    _player.position = PLAYER_START
    _world.add_child(_player)
    var enemies: Array = []
    for def in defs:
        var enemy := DummyEnemy.new()
        enemy.position = def.get("pos", ENEMY_START)
        enemy.hp = int(def.get("hp", 100))
        enemy.max_hp = int(def.get("hp", 100))
        enemy.damage = int(def.get("damage", 10))
        enemy.speed = float(def.get("speed", 48.0))
        enemy.ranged = bool(def.get("ranged", false))
        enemy.moveset = str(def.get("moveset", ""))
        enemy.elite = bool(def.get("elite", false))
        enemy.is_boss = bool(def.get("boss", false))
        _world.add_child(enemy)
        enemy.ai_frozen = true
        enemies.append(enemy)
    await _wait_physics(3)
    return [_player, enemies]


func _hold_to_stage(player: Player, target_stage: int) -> bool:
    # 先在远处蓄力：真实长按起手会先打出一记普攻，不能让它误伤后面的破招靶子。
    # 清零随时间自然累积的执念，让基准伤害固定为一段 26 / 二段 35；执念倍率本身不在本测试范围。
    player.obsession_stacks = 0
    player._obsession_timer = 0.0
    player.position = Vector2(70.0, PLAYER_START.y)
    player.velocity = Vector2.ZERO
    Input.action_press("attack")
    for i in 150:
        await get_tree().physics_frame
        if player.state == Player.State.DEAD:
            break
        if player.is_charging() and player.charge_stage() >= target_stage:
            player.position = PLAYER_START
            player.velocity = Vector2.ZERO
            return true
    Input.action_release("attack")
    return false


func _wait_player_ready(player: Player, max_frames: int = 150) -> bool:
    return await _wait_until(func() -> bool:
        return player.state == Player.State.NORMAL and player._heavy_cd <= 0.0 and player._attack_cd <= 0.0
    , max_frames)


func _start_move(enemy: DummyEnemy, move_id: String) -> bool:
    var found := -1
    for i in enemy._moves.size():
        if str(enemy._moves[i].get("id", "")) == move_id:
            found = i
            break
    if found < 0:
        return false
    enemy._cancel_attack()
    enemy._move_index = (found - 1 + enemy._moves.size()) % enemy._moves.size()
    enemy.ai_frozen = false
    enemy._attack_cd = 0.0
    enemy._begin_next_move()
    return true


func _refresh_positions(player: Player, enemy: DummyEnemy) -> void:
    player.position = PLAYER_START
    player.velocity = Vector2.ZERO
    enemy.position = ENEMY_START
    enemy.velocity = Vector2.ZERO


## 玩家已经蓄到指定段数：等敌人金框临近命中时刻再松开真实 attack 动作。
## 松手到命中约 0.14 秒，因此提前这么多帧量松手，命中落在金框而非金框之前。
func _release_into_window(player: Player, enemy: DummyEnemy) -> bool:
    var hp_before := enemy.hp
    var threshold: float = enemy._break_tail + Player.HEAVY_RELEASE_LOCK + Player.AXE_WINDUP - 0.028
    var released := false
    for i in 180:
        await get_tree().physics_frame
        if not released:
            if enemy.has_break_tag() and enemy._windup <= threshold:
                Input.action_release("attack")
                released = true
        elif enemy.hp < hp_before:
            return true
    Input.action_release("attack")
    return false


func _run() -> void:
    _backup_state()
    await _test_table_contracts()
    await _test_nonwindow_hits()
    await _test_normal_break_and_economy()
    await _test_multi_target_economy_and_stage_gate()
    await _test_ranged_window()
    await _test_whiff_cost_and_lock()
    await _test_elite_resistance()
    await _test_boss_poise_and_reform()
    await _clear_world()
    _release_inputs()
    _restore_state()
    print("BREAK_TEST checks=%d failures=%d" % [_checks, _failures.size()])
    if _failures.is_empty():
        print("BREAK_TEST_OK")
    else:
        print("BREAK_TEST_FAILED: ", _failures)
    get_tree().quit(0 if _failures.is_empty() else 1)


func _test_table_contracts() -> void:
    print("--- 招式表：可破标签只挂在明确的长前摇招上 ---")
    _check(DummyEnemy.MOVE_TABLE["brute_cleave"].has("break_tail"), "近战重劈带可破招标签")
    _check(DummyEnemy.MOVE_TABLE["adept_charged_orb"].has("break_tail"), "远程蓄能重弹带可破招标签")
    _check(DummyEnemy.MOVE_TABLE["elite_cleave"].has("break_tail") and DummyEnemy.MOVE_TABLE["elite_hex"].has("break_tail"), "精英近战与远程各有一个长前摇金框招")
    _check(DummyEnemy.MOVE_TABLE["boss_cleave"].has("break_tail") and DummyEnemy.MOVE_TABLE["boss_charge"].has("break_tail"), "Boss 近战与远程各有一个长前摇金框招")
    _check(not DummyEnemy.MOVE_TABLE["slash"].has("break_tail") and not DummyEnemy.MOVE_TABLE["elite_slash"].has("break_tail") and not DummyEnemy.MOVE_TABLE["boss_rend"].has("break_tail") and not DummyEnemy.MOVE_TABLE["boss_bolt"].has("break_tail"), "快挥 / 快斩 / Boss 快招不带可破标签")
    _check(not DummyEnemy.MOVE_CYCLES["brute"].has("slash") and DummyEnemy.MOVE_CYCLES["brute"].count("brute_cleave") == 1, "普通重击怪一轮只有一次金框重劈，中间夹快挥")
    _check(DummyEnemy.MOVE_CYCLES["elite_warrior"].count("elite_slash") >= 2 and DummyEnemy.MOVE_CYCLES["boss_warrior"].count("boss_rend") >= 2, "精英 / Boss 的金框之后紧接不可破快招")
    for set_name in DummyEnemy.MOVE_CYCLES.keys():
        var valid := true
        var tagged := 0
        for move_id in DummyEnemy.MOVE_CYCLES[set_name]:
            if not DummyEnemy.MOVE_TABLE.has(move_id):
                valid = false
            elif DummyEnemy.MOVE_TABLE[move_id].has("break_tail"):
                tagged += 1
        if str(set_name).begins_with("basic_"):
            _check(valid and tagged == 0, "%s 基础模板全部有定义且不设金框" % set_name)
        else:
            _check(valid and tagged >= 1, "%s 轮转全部有定义且至少含一个金框招" % set_name)
    _check(GameState.FIRE_SKILL_GAIN >= DummyEnemy.BREAK_FIRE_GAIN and GameState.FIRE_PARRY_GAIN >= DummyEnemy.BREAK_FIRE_GAIN, "破招给的火力不是最高档资源来源（不高于技能 / 弹反）")
    _check(DummyEnemy.ELITE_BREAK_FIRE_GAINS[1] < DummyEnemy.ELITE_BREAK_FIRE_GAINS[0] and DummyEnemy.ELITE_BREAK_FIRE_GAINS[0] <= DummyEnemy.BREAK_FIRE_GAIN, "精英连破第二次收益递减")
    _check(DummyEnemy.ELITE_BREAK_DURATIONS[1] < DummyEnemy.ELITE_BREAK_DURATIONS[0] and DummyEnemy.BOSS_BREAK_DURATION > DummyEnemy.ELITE_BREAK_DURATIONS[0], "精英连破破绽缩短，Boss 破绽更长但不是无代价连抢")


func _test_nonwindow_hits() -> void:
    print("--- 命中不等于破招：无标签的快招、带标签但未亮金框都只算普通命中 ---")
    var pair: Array = await _new_world([{"moveset": "basic_melee", "hp": 100, "damage": 10}])
    var p: Player = pair[0]
    var e: DummyEnemy = pair[1][0]
    _check(await _hold_to_stage(p, 1), "快挥怪：真实长按蓄到一段")
    _check(_start_move(e, "slash"), "快挥怪开始无标签快挥")
    _check(not e.has_break_tag() and not e.is_break_window_open(), "普通快挥从未亮金框")
    var hp0 := e.hp
    Input.action_release("attack")
    var hit := await _wait_until(func() -> bool: return e.hp < hp0, 20)
    _check(hit and e.hp == hp0 - 26, "一段重击命中无标签快挥仍造成正常伤害 26")
    _check(not e.is_in_breakdown() and not e.dead and e._windup > 0.0, "无标签快挥不被硬直打断，继续出招")
    _check(e._break_resist == 0 and _near(GameState.fire_gauge, 0.0) and GameState.spirit_media == 0, "无标签命中不给破招资源或灵媒")
    Input.action_release("attack")

    pair = await _new_world([{"moveset": "brute", "hp": 100, "damage": 10}])
    p = pair[0]
    e = pair[1][0]
    _check(await _hold_to_stage(p, 1), "重劈怪：真实长按蓄到一段")
    _check(_start_move(e, "brute_cleave"), "重劈怪开始举斧重劈")
    _check(e.has_break_tag() and not e.is_break_window_open(), "重劈已有可破招标签，但前摇刚开始尚未亮金框")
    hp0 = e.hp
    Input.action_release("attack")
    hit = await _wait_until(func() -> bool: return e.hp < hp0, 20)
    _check(hit and e.hp == hp0 - 26, "金框之前命中：照常造成伤害 26")
    _check(not e.is_in_breakdown() and not e.dead and e._windup > 0.0 and not e.is_break_window_open(), "金框之前命中：不进破绽、不清空后续出招")
    _check(_near(GameState.fire_gauge, 0.0) and GameState.spirit_media == 0 and _near(p._heavy_whiff_penalty, 0.0), "金框之前命中：不给破招资源、不算空挥；非破招命中只有普通后摇")
    # 这次攻击确实命中敌人，不是空挥：从松手到恢复应为原有约 0.43 秒，没有额外 0.18 秒。
    var frames := 0
    while p.state == Player.State.ATTACK and frames < 60:
        await get_tree().physics_frame
        frames += 1
    _check(frames < 31, "命中但未破招仍只吃重击原有后摇，不追加空挥罚时")
    e.set_ai_frozen(true)


func _test_normal_break_and_economy() -> void:
    print("--- 普通怪：一段金框破招、资源克制、完整破绽 ---")
    var pair: Array = await _new_world([{"moveset": "brute", "hp": 100, "damage": 10}])
    var p: Player = pair[0]
    var e: DummyEnemy = pair[1][0]
    var hp0 := e.hp
    _check(_start_move(e, "brute_cleave"), "普通重击怪举斧重劈")
    # 重劈 0.86 秒，蓄力 0.26 秒进二段：晚约 0.08 秒起手，松手命中时才还停留在一段。
    await _wait_physics(5)
    _check(await _hold_to_stage(p, 1), "普通重击怪：真实长按蓄到一段")
    var hit := await _release_into_window(p, e)
    _check(hit, "金框亮起时松开真实重击并命中")
    _check(e.is_in_breakdown() and not e.dead, "普通怪命中金框进入完整破绽")
    _check(_near(e._breakdown_t, DummyEnemy.BREAK_DURATION_NORMAL, 0.025), "普通怪破绽时长约 0.55 秒")
    _check(e._windup < 0.0 and not e.is_striking() and e._current_move.is_empty(), "破绽取消了尚未结算的重劈")
    _check(e.hp == hp0 - 26, "一段破招保持原伤害 26，没有暗改倍率")
    _check(_near(GameState.fire_gauge, 4.0, 0.01), "普通怪首次破招只给 4 点火力")
    _check(_near(GameState.spirit_media, 0.0) and GameState.offering_total == 1, "破招不回灵媒、不额外给祭品（只有本次普通命中 1 祭品）")
    _check(_near(p._heavy_whiff_penalty, 0.0), "成功破招不叠空挥罚时")
    # 破绽期间玩家继续输入也不能续杯，敌人只有自己的计时结束才恢复。
    p._invuln = 0.0
    var was_broken := true
    var recovered := await _wait_until(func() -> bool: return not e.is_in_breakdown(), 70)
    _check(was_broken and recovered and e.break_tier() == "normal", "普通怪破绽自行结束，不需要额外按键")
    _check(e._attack_cd > 0.0 and not e.has_break_tag() and _near(GameState.fire_gauge, 4.0, 0.05), "破绽结束进入恢复空窗，资源仅在破绽成立时发一次")
    e.set_ai_frozen(true)
    _check(_near(p._state_timer, 0.0, 0.06) or p.state == Player.State.NORMAL, "成功破招的玩家按正常重击后摇收招")


func _test_ranged_window() -> void:
    print("--- 远程抬手：可读的蓄能重弹同样有金框，但普通邪术弹没有 ---")
    var pair: Array = await _new_world([{"moveset": "adept", "ranged": true, "hp": 100, "damage": 10}])
    var p: Player = pair[0]
    var e: DummyEnemy = pair[1][0]
    _check(e.ranged and not e.is_boss and not e.elite, "构造出普通远程术士")
    _check(_start_move(e, "adept_charged_orb"), "远程术士开始蓄能重弹")
    _check(await _hold_to_stage(p, 1), "远程术士：真实长按蓄到一段")
    _check(e.has_break_tag() and e._windup_kind == "shot", "蓄能重弹带可破标签且属于远程抬手")
    var hp0 := e.hp
    var hit := await _release_into_window(p, e)
    _check(hit and e.is_in_breakdown(), "真实重击在蓄能重弹的金框命中并破招")
    _check(e.hp == hp0 - 26 and _near(GameState.fire_gauge, 4.0, 0.01), "破远程金框同样只给少量资源")
    var projectile_count := 0
    for child in _world.get_children():
        if child is Projectile:
            projectile_count += 1
    _check(projectile_count == 0 and e._windup < 0.0, "蓄能弹被打断，没有在破绽后照样发射")
    e.set_ai_frozen(true)


func _test_multi_target_economy_and_stage_gate() -> void:
    print("--- 单挥多目标与零段边界：破招火力每挥只发一次，未到一段只算普通重击 ---")
    var pair: Array = await _new_world([
        {"moveset": "brute", "hp": 100, "pos": Vector2(190.0, 283.0)},
        {"moveset": "brute", "hp": 100, "pos": Vector2(202.0, 283.0)},
    ])
    var p: Player = pair[0]
    var e1: DummyEnemy = pair[1][0]
    var e2: DummyEnemy = pair[1][1]
    # 两只重劈怪同时在金框内；直接触发玩家真实重击结算，避免先后起手造成帧差。
    for enemy in pair[1]:
        _check(_start_move(enemy, "brute_cleave"), "多目标：重劈怪起手")
        enemy._windup = enemy._break_tail - 0.02
    p._heavy_stage = 1
    p._do_axe_hit()
    _check(e1.is_in_breakdown() and e2.is_in_breakdown() and e1.hp == 74 and e2.hp == 74, "两只目标都吃到正常伤害与各自破绽")
    _check(_near(GameState.fire_gauge, 4.0, 0.01) and _near(GameState.spirit_media, 0.0), "同挥双破招不叠成 8 火力，仍不加灵媒（当前火 %.2f / 灵媒 %.2f）" % [GameState.fire_gauge, GameState.spirit_media])
    _check(GameState.offering_total == 2, "同挥双破招的祭品仅为两次普通命中，没有额外奖励")

    pair = await _new_world([{"moveset": "brute", "hp": 100}])
    p = pair[0]
    var e: DummyEnemy = pair[1][0]
    _check(_start_move(e, "brute_cleave"), "零段边界：重劈怪起手")
    e._windup = e._break_tail - 0.02
    p._heavy_stage = 0
    p._do_axe_hit()
    _check(e.hp == 80, "零段松手的重击仍是普通 20 伤害，即使敌人正亮金框")
    _check(not e.is_in_breakdown() and e._windup > 0.0 and e.is_break_window_open(), "零段命中不打断金框招式，敌人继续原动作")
    _check(_near(GameState.fire_gauge, 0.0) and _near(GameState.spirit_media, 0.0) and _near(p._heavy_whiff_penalty, 0.0), "零段命中金框不给破招资源、灵媒或空挥罚时")


func _test_whiff_cost_and_lock() -> void:
    print("--- 空挥代价：真实输入长按后打空，追加后摇且期间格挡 / 闪避 / 换面均不可取消 ---")
    var pair: Array = await _new_world([])
    var p: Player = pair[0]
    var expected_stage1_frames := int(round((0.43 + Player.AXE_WHIFF_RECOVERY[1]) / DT))
    _check(await _hold_to_stage(p, 1), "空场：真实长按到一段")
    var face0 := p.face
    var dash0 := p.dash_charges()
    Input.action_release("attack")
    _check(await _wait_until(func() -> bool: return p.state == Player.State.ATTACK, 6), "松开后进入重击攻击态（起手 + 命中）")
    var read_lock := false
    var frames1 := 0
    Input.action_press("guard")
    Input.action_press("dash")
    Input.action_press("switch_face")
    while p.state == Player.State.ATTACK and frames1 < 100:
        await get_tree().physics_frame
        frames1 += 1
        if p.state == Player.State.ATTACK:
            read_lock = read_lock or (p._attack_kind == "axe" and not p.is_charging())
        if p.state == Player.State.ATTACK and p._heavy_whiff_penalty <= 0.0 and frames1 > 10:
            break
    _release_inputs()
    _check(_near(p._heavy_whiff_penalty, Player.AXE_WHIFF_RECOVERY[1]), "一段空挥记录追加锁定 0.18 秒")
    _check(p.state == Player.State.NORMAL, "空挥重罚结束后才回到自由态")
    _check(frames1 >= expected_stage1_frames - 2 and frames1 <= expected_stage1_frames + 3, "一段空挥实测收招约 %.2fs（%d 帧；无罚时应约 26 帧）" % [(0.43 + Player.AXE_WHIFF_RECOVERY[1]), frames1])
    _check(p.face == face0 and p.dash_charges() == dash0, "重击锁定期间或结束后，乱按换面 / 闪避没有生效")
    _check(read_lock, "松手后按原样处于不可取消的重击态")
    _check(_near(p._state_timer, 0.0) and p._attack_kind == "", "回到 NORMAL 时计时已耗尽")

    _check(await _wait_player_ready(p), "空挥结束后等待重击冷却回到可用")
    _check(await _hold_to_stage(p, 2), "空场：真实长按到二段满蓄")
    Input.action_release("attack")
    _check(await _wait_until(func() -> bool: return p.state == Player.State.ATTACK, 6), "二段松开进入更长的重击动作")
    var frames2 := 0
    while p.state == Player.State.ATTACK and frames2 < 110:
        await get_tree().physics_frame
        frames2 += 1
        if p.state == Player.State.ATTACK and p._heavy_whiff_penalty <= 0.0 and frames2 > 10:
            break
    var expected_stage2_frames := int(round((0.46 + Player.AXE_WHIFF_RECOVERY[2]) / DT))
    _check(_near(p._heavy_whiff_penalty, Player.AXE_WHIFF_RECOVERY[2]), "二段空挥追加锁定增到 0.22 秒")
    _check(frames2 >= expected_stage2_frames - 2 and frames2 <= expected_stage2_frames + 3, "二段空挥实测收招约 %.2fs（%d 帧）" % [(0.46 + Player.AXE_WHIFF_RECOVERY[2]), frames2])
    _check(Player.AXE_WHIFF_RECOVERY[2] > Player.AXE_WHIFF_RECOVERY[1] and Player.AXE_WHIFF_RECOVERY[1] > Player.AXE_WHIFF_RECOVERY[0], "空挥罚时随蓄力段数递增，而非靠概率")
    _check(GameState.fire_gauge == 0.0 and _near(GameState.spirit_media, 0.0), "空挥不给任何资源")


func _test_elite_resistance() -> void:
    print("--- 精英：首次破绽长、第二次缩短且资源减半、封顶后只截招不硬直 ---")
    var pair: Array = await _new_world([{"moveset": "elite_warrior", "hp": 600, "damage": 10}])
    var p: Player = pair[0]
    var e: DummyEnemy = pair[1][0]
    _check(e.elite and not e.is_boss and e.break_tier() == "elite", "构造出精英近战，独立于 Boss")
    _check(e._moves.size() == 4 and e._moves[1]["id"] == "elite_cleave", "精英近战轮转含快斩与一次重劈金框，不循环重劈")

    # 第 1 次：一段，0.52 秒，4 火力。
    _check(_start_move(e, "elite_cleave"), "精英第 1 次：断罪重劈")
    _check(await _hold_to_stage(p, 1), "精英第 1 次：真实长按到一段")
    var hp0 := e.hp
    var hit := await _release_into_window(p, e)
    _check(hit and e.is_in_breakdown(), "精英第 1 次金框命中成立破绽")
    _check(e.hp == hp0 - 26 and _near(e._breakdown_t, DummyEnemy.ELITE_BREAK_DURATIONS[0], 0.025), "精英第一次破绽约 0.52 秒，伤害保持 26")
    _check(e.break_resist_stacks() == 1 and e.break_reset_time_left() > 7.5, "精英第一次破招后记 1 层抗性并启动 8 秒衰减")
    _check(_near(GameState.fire_gauge, 4.0, 0.01) and GameState.offering_total == 1 and _near(GameState.spirit_media, 0.0), "精英第一次破招给 4 火力，无额外祭品 / 灵媒")
    _check(await _wait_player_ready(p) and not e.is_in_breakdown(), "精英第一次破绽结束，玩家完成正常后摇")
    e.set_ai_frozen(true)

    # 第 2 次：二段，0.34 秒，2 火力。
    _refresh_positions(p, e)
    _check(await _hold_to_stage(p, 2), "精英第 2 次：真实长按到二段")
    _check(_start_move(e, "elite_cleave"), "精英第 2 次仍在抗性期内遇到金框")
    hp0 = e.hp
    hit = await _release_into_window(p, e)
    _check(hit and e.is_in_breakdown(), "精英第 2 次金框命中仍可破招，但窗口变短")
    _check(e.hp == hp0 - 35 and _near(e._breakdown_t, DummyEnemy.ELITE_BREAK_DURATIONS[1], 0.025), "精英第二次破绽约 0.34 秒，二段伤害 35")
    _check(e.break_resist_stacks() == 2 and _near(GameState.fire_gauge, 6.0, 0.02), "精英第二次只追加 2 火力（不超过首次 4 点），抗性累到 2 层")
    _check(await _wait_player_ready(p) and not e.is_in_breakdown(), "精英第二次破绽与后摇结束")
    e.set_ai_frozen(true)

    # 第 3 次：抗性封顶。照常吃伤害，但只截招；不破绽、不发资源、不拖长硬直。
    _refresh_positions(p, e)
    _check(await _hold_to_stage(p, 2), "精英第 3 次：真实长按到二段")
    _check(_start_move(e, "elite_cleave"), "精英第 3 次：抗性封顶时再次遇到金框")
    hp0 = e.hp
    var fire_before: float = GameState.fire_gauge
    var offering_before: int = GameState.offering_total
    hit = await _release_into_window(p, e)
    _check(hit and e.hp == hp0 - 35, "精英抗性封顶仍照常吃二段伤害 35")
    _check(not e.is_in_breakdown() and e.break_resist_stacks() == 3, "第三次不进入破绽，不刷新硬直，只把抗性记到封顶")
    _check(e._windup < 0.0 and not e.is_striking() and e._current_move.is_empty(), "第三次只截掉当前已亮框的那一招")
    _check(e._attack_cd > 0.2 and e._attack_cd <= DummyEnemy.ELITE_INTERCEPT_GRACE + 0.001, "截招只留短促出手延迟，不变成可连压的硬直")
    _check(_near(GameState.fire_gauge, fire_before, 0.01) and GameState.offering_total == offering_before + 1 and _near(GameState.spirit_media, 0.0), "截招不给火力 / 灵媒 / 额外祭品，仅普通命中 1 祭品")

    # 截招后自然轮转：下一招必须是无标签快斩，不存在把同一金框按住反复抢的循环。
    var started := await _wait_until(func() -> bool: return e.has_break_tag() or e._windup > 0.0, 120)
    _check(started and e.current_move_name() == "裁罚快斩", "精英截招后自然轮转到快斩「裁罚快斩」")
    _check(started and not e.has_break_tag() and not e.is_break_window_open(), "精英快斩不带可破标签，金框不会亮起")
    e.set_ai_frozen(true)

    # 抗性衰减：不靠连续抢招，等 8 秒脱战后恢复首次规则。
    _check(e.break_reset_time_left() > 0.0, "精英抗性在封顶后仍会随时间衰减")
    e._break_reset_t = 0.04
    await _wait_physics(5)
    _check(e.break_resist_stacks() == 0 and e.break_reset_time_left() <= 0.0, "抗性计时归零后层数清空")
    _reset_economy()
    _check(await _wait_player_ready(p), "精英第 4 次前等待玩家重击冷却")
    _refresh_positions(p, e)
    _check(await _hold_to_stage(p, 1), "精英冷却结束后再次真实蓄到一段")
    _check(_start_move(e, "elite_cleave"), "冷却后再遇精英重劈金框")
    hp0 = e.hp
    hit = await _release_into_window(p, e)
    _check(hit and e.is_in_breakdown() and e.break_resist_stacks() == 1 and _near(e._breakdown_t, DummyEnemy.ELITE_BREAK_DURATIONS[0], 0.025), "抗性清零后首发破绽时长与收益规则恢复")
    _check(_near(GameState.fire_gauge, 4.0, 0.01), "抗性清零后首次破招重新给 4 火力")
    e.set_ai_frozen(true)


func _test_boss_poise_and_reform() -> void:
    print("--- Boss：架势条分三次金框削空，破绽后强制重整，只出无标签快招 ---")
    var pair: Array = await _new_world([{"moveset": "boss_warrior", "hp": 1000, "damage": 10, "speed": 55.0}])
    var p: Player = pair[0]
    var e: DummyEnemy = pair[1][0]
    _check(e.is_boss and e.elite and e.break_tier() == "boss", "构造出 Boss 原型（独立于正式四房流程）")
    _check(_near(e.poise, 100.0) and _near(e.poise_max, 100.0), "Boss 开局满架势 100/100")

    # 第 1 次：一段 26 伤害，削架势 35。未破架势只截招，不给资源。
    _check(_start_move(e, "boss_cleave"), "Boss 第 1 次：坠日重斩")
    _check(await _hold_to_stage(p, 1), "Boss 第 1 次：真实长按到一段")
    var hp0 := e.hp
    var hit := await _release_into_window(p, e)
    _check(hit and e.hp == hp0 - 26, "Boss 一架：金框命中造成一段伤害 26")
    _check(_near(e.poise, 65.0, 0.01) and not e.is_in_breakdown() and not e.is_reforming(), "Boss 一段金框削 35 架势到 65，不直接硬直")
    _check(_near(GameState.fire_gauge, 0.0) and _near(GameState.spirit_media, 0.0) and e._windup < 0.0, "Boss 架势未破只截招，不给破招资源也不亮破绽")
    _check(e._attack_cd > 0.3 and e._attack_cd <= DummyEnemy.BOSS_STANCE_RECOIL_GRACE + 0.001, "Boss 削势后只有约 0.42 秒再出手延迟，不能无限压招")
    # 削势之后让 AI 自然选招：必须立刻进入快攻轮转。
    var started := await _wait_until(func() -> bool: return e._windup > 0.0 or e.has_break_tag(), 150)
    _check(started and e.current_move_name() == "掠影" and not e.has_break_tag(), "Boss 被削势后自然轮转到无标签快招「掠影」")
    _check(not e.is_break_window_open(), "Boss 快招期间不是可破窗口")
    e.set_ai_frozen(true)

    # 第 2 次：一段换成二段，架势 65 → 15，仍不破。
    _check(await _wait_player_ready(p), "Boss 第二次前玩家重击冷却完毕")
    _refresh_positions(p, e)
    _check(await _hold_to_stage(p, 2), "Boss 第 2 次：真实长按到二段")
    _check(_start_move(e, "boss_cleave"), "Boss 第 2 次：再次金框重斩")
    hp0 = e.hp
    hit = await _release_into_window(p, e)
    _check(hit and e.hp == hp0 - 35, "Boss 二架：金框命中造成二段伤害 35")
    _check(_near(e.poise, 15.0, 0.01) and not e.is_in_breakdown(), "Boss 二段金框削 50 架势到 15，仍未破")
    _check(e._windup < 0.0 and _near(GameState.fire_gauge, 0.0), "架势未破的二段也只截招且不发资源")
    _check(await _wait_player_ready(p), "Boss 第三次前玩家回到自由态并完成重击冷却")
    e.set_ai_frozen(true)

    # 第 3 次：二段 50 削空最后 15，进入 0.85 秒破绽并只在此刻给 4 火力。
    _refresh_positions(p, e)
    _check(await _hold_to_stage(p, 2), "Boss 第 3 次：真实长按到二段")
    _check(_start_move(e, "boss_cleave"), "Boss 第 3 次：架势见底时命中金框")
    hp0 = e.hp
    var offering_before: int = GameState.offering_total
    hit = await _release_into_window(p, e)
    _check(hit and e.hp == hp0 - 35, "Boss 三架：仍按正常伤害结算")
    _check(_near(e.poise, 0.0, 0.01) and e.is_in_breakdown() and not e.dead, "架势归零，Boss 进入真正破绽")
    _check(_near(e._breakdown_t, DummyEnemy.BOSS_BREAK_DURATION, 0.025), "Boss 破绽约 0.85 秒，不与普通 / 精英共享短硬直")
    _check(_near(GameState.fire_gauge, 4.0, 0.02) and GameState.offering_total == offering_before + 1 and _near(GameState.spirit_media, 0.0), "Boss 架势削空才首次给 4 火力，无额外祭品 / 灵媒")
    _check(not e.has_break_tag() and e._windup < 0.0 and not e.is_striking(), "Boss 进入破绽时当前金框重斩已取消")
    # 通用眩晕不能把 Boss 破绽续长，也不能刷新。
    e.stagger(2.0)
    _check(_near(e._stagger_t, 0.0) and _near(e._breakdown_t, DummyEnemy.BOSS_BREAK_DURATION, 0.025), "通用眩晕 2 秒不能延长 Boss 破绽")
    _check(not e.is_reforming() and not e.is_break_window_open(), "破绽期内不可再次触发金框或重整标签")

    # 玩家后续 P 可以是任意输入，但 Boss 破绽只按自己的计时结束。
    var recovered := await _wait_until(func() -> bool: return not e.is_in_breakdown(), 90)
    _check(recovered and e.is_reforming(), "Boss 破绽自然结束后立刻进入重整")
    _check(e.is_reforming() and _near(e._reform_t, DummyEnemy.BOSS_REFORM_TIME, 0.035) and _near(e.poise, 100.0), "Boss 重整约 2.4 秒并回满架势 100")
    e.stagger(1.0)
    _check(_near(e._stagger_t, 0.0) and e.is_reforming(), "通用眩晕不能取消或延长 Boss 重整")
    _check(not e.has_break_tag() and not e.is_break_window_open(), "重整期间不开放金框")

    # 让 AI 在真实重整计时内出招，采样每一招名字，确认全部是无标签快招，同时保证玩家存活以完成观测。
    p.hp = p.max_hp
    var seen: Array[String] = []
    var in_windup := false
    var leaked_tag := false
    var reform_samples := 0
    for i in 240:
        await get_tree().physics_frame
        if not e.is_reforming():
            break
        reform_samples += 1
        p.hp = p.max_hp
        if e._windup > 0.0:
            if not in_windup:
                in_windup = true
                var move_name := e.current_move_name()
                if not seen.has(move_name):
                    seen.append(move_name)
            if e.has_break_tag() or e.is_break_window_open():
                leaked_tag = true
        else:
            in_windup = false
        if p.state == Player.State.DEAD:
            break
    _check(reform_samples > 100 and not e.is_reforming(), "真实物理帧跑完整个 Boss 重整计时")
    _check(not seen.is_empty() and not seen.has("坠日重斩") and leaked_tag == false, "重整期间 AI 只出无标签快招（未提前回到可破重斩）")
    _check(seen.has("掠影"), "重整期间实际观测到快招「掠影」")

    # 重整结束，玩家继续存活并让 AI 自然轮转；金框必须重新出现。
    var tag_back := false
    for i in 420:
        await get_tree().physics_frame
        p.hp = p.max_hp
        if e.has_break_tag():
            tag_back = true
            break
    _check(tag_back and e.current_move_name() == "坠日重斩", "重整结束后自然轮转重新出现带金框的重斩")
    _check(not e.has_break_tag() or e.break_resist_stacks() == 0, "Boss 不沿用精英次数抗性；难度由架势与重整承担")
    _check(e._moves.size() == 4 and e._moves[3]["id"] == "boss_rend", "Boss 轮转收尾仍落在无标签快招")
    e.set_ai_frozen(true)
