extends Node
## 跳跃手感与深坑回拉专项回归：真实 CharacterBody2D 物理、真实输入动作、真实第一章房间。
## 运行：godot --headless --path . res://tests/movement_feel_test.tscn

const CHAPTER_SCENE := "res://scenes/chapter.tscn"
const CHAPTER_SCRIPT := preload("res://scripts/chapter.gd")
const SAVE_PATH := "user://save.json"
const PLAYER_HALF_WIDTH := 7.0

var _checks := 0
var _failures: Array[String] = []
var _stage: Node2D
var _player: Player
var _save_existed := false
var _save_text := ""
var _meta_snapshot: Dictionary = {}


func _ready() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		_failures.append(label)


func _near(a: float, b: float, eps: float = 0.02) -> bool:
	return absf(a - b) <= eps


func _step() -> void:
	# physics_frame 在节点处理之前发出；再等本次空闲帧，才能读到这一物理帧结算后的状态。
	await get_tree().physics_frame
	await get_tree().process_frame


func _wait_physics(frames: int) -> void:
	for i in frames:
		await _step()


func _release_inputs() -> void:
	for action in ["move_left", "move_right", "move_down", "jump", "dash", "attack", "guard", "skill", "switch_face", "interact", "toggle_bots"]:
		Input.action_release(action)


func _run() -> void:
	_backup_save()
	_test_down_key_mapping()
	await _test_variable_jump_and_apex()
	await _test_coyote_time()
	await _test_jump_buffer()
	await _test_fall_gravity_and_fast_fall()
	await _test_corner_correction()
	await _clear_stage()
	await _test_cliff_respawn()
	_release_inputs()
	get_tree().paused = false
	GameState.fire_paused = false
	GameState.fire_enabled = false
	_restore_meta()
	if _failures.is_empty():
		print("MOVEMENT_FEEL_TEST_OK  (%d checks)" % _checks)
	else:
		print("MOVEMENT_FEEL_TEST_FAILED  (%d checks, %d failed)" % [_checks, _failures.size()])
		for failure in _failures:
			print("  - ", failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


# ───────────────────────── 独立方形测试场 ─────────────────────────

func _add_solid(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.position = rect.position + rect.size * 0.5
	body.add_child(collision)
	_stage.add_child(body)


func _make_stage(solids: Array[Rect2], spawn: Vector2, settle_frames: int = 5) -> Player:
	await _clear_stage()
	_stage = Node2D.new()
	add_child(_stage)
	for rect in solids:
		_add_solid(rect)
	_player = Player.new()
	_player.position = spawn
	_stage.add_child(_player)
	await _wait_physics(settle_frames)
	return _player


func _clear_stage() -> void:
	_release_inputs()
	if _stage != null and is_instance_valid(_stage):
		_stage.queue_free()
		_stage = null
		_player = null
		await get_tree().process_frame
		await get_tree().physics_frame


# ───────────────────────── 输入映射 ─────────────────────────

func _test_down_key_mapping() -> void:
	var has_s := false
	var has_down := false
	_check(InputMap.has_action("move_down"), "输入表包含 move_down 动作")
	if InputMap.has_action("move_down"):
		for event in InputMap.action_get_events("move_down"):
			if event is InputEventKey:
				var key := event as InputEventKey
				if key.physical_keycode == KEY_S or key.keycode == KEY_S:
					has_s = true
				if key.physical_keycode == KEY_DOWN or key.keycode == KEY_DOWN:
					has_down = true
	_check(has_s, "速降 S 键已绑定到 move_down")
	_check(has_down, "速降 ↓ 键已绑定到 move_down")


# ───────────────────────── 变高、切断、顶点悬停 ─────────────────────────

func _jump_profile(player: Player, hold_frames: int, max_frames: int = 110) -> Dictionary:
	_release_inputs()
	await _wait_physics(2)
	var start_y := player.position.y
	var vys: Array[float] = []
	var ys: Array[float] = []
	var min_y := start_y
	Input.action_press("jump")
	for i in range(max_frames):
		if i == hold_frames:
			Input.action_release("jump")
		await _step()
		# 只记录腾空物理帧；落地那帧速度为 0，不能混进重力曲线统计。
		if i > 0 and player.is_on_floor():
			break
		vys.append(player.velocity.y)
		ys.append(player.position.y)
		min_y = minf(min_y, player.position.y)
	Input.action_release("jump")
	return {"start_y": start_y, "min_y": min_y, "height": start_y - min_y, "vys": vys, "ys": ys}


func _test_variable_jump_and_apex() -> void:
	var solids: Array[Rect2] = [Rect2(-100.0, 300.0, 500.0, 80.0)]
	var player := await _make_stage(solids, Vector2(100.0, 283.0))
	_check(player.is_on_floor(), "跳跃测试：角色先稳定站在测试地面")

	var short := await _jump_profile(player, 3)
	var medium := await _jump_profile(player, 9)
	var full := await _jump_profile(player, 28)
	var short_vys: Array[float] = short["vys"]
	var full_vys: Array[float] = full["vys"]
	var short_h: float = short["height"]
	var medium_h: float = medium["height"]
	var full_h: float = full["height"]
	print("      [数据] 跳跃高度(px) 短=%.2f 中=%.2f 满=%.2f" % [short_h, medium_h, full_h])
	_check(short_h > 8.0 and medium_h > short_h + 8.0 and full_h > medium_h + 3.0, "按住越久跳得越高：短跳 < 中按 < 满跳")
	_check(full_h > 48.0 and short_h < 34.0, "满跳接近原始设计高度，轻点只跳一小段")
	_check(short_vys.size() > 4 and short_vys[2] < -300.0 and short_vys[3] >= Player.JUMP_CUT_VELOCITY - 0.1 and short_vys[3] < Player.JUMP_CUT_VELOCITY + 30.0, "松手后的第一个物理帧立刻把上升速度压到切断值附近")
	_check(full_vys.size() > 4 and full_vys[3] < -280.0, "按住不放时上升不会被提前切断")

	# 用真实逐帧速度差验证：上升普通段 1600、顶点附近 800、下落普通段 2560（px/s²）。
	# 顶点悬停会延续到刚过顶点的一小段下落，终端封顶后增量为 0，因此只取各阶段中间帧。
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var regular_rise_deltas: Array[float] = []
	var apex_deltas: Array[float] = []
	var fall_deltas: Array[float] = []
	var apex_index := -1
	for i in range(1, full_vys.size()):
		var prev_v := full_vys[i - 1]
		var delta_v := full_vys[i] - prev_v
		if apex_index == -1 and full_vys[i] >= 0.0:
			apex_index = i
		if prev_v < -Player.APEX_HANG_SPEED and full_vys[i] < 0.0:
			regular_rise_deltas.append(delta_v)
		elif prev_v < 0.0 and absf(prev_v) < Player.APEX_HANG_SPEED and full_vys[i] < 0.0:
			apex_deltas.append(delta_v)
		elif prev_v >= Player.APEX_HANG_SPEED and prev_v < Player.MAX_FALL_SPEED - 0.5 and full_vys[i] < Player.MAX_FALL_SPEED - 0.01:
			fall_deltas.append(delta_v)
	var regular_rise := _average(regular_rise_deltas)
	var apex := _average(apex_deltas)
	var falling := _average(fall_deltas)
	print("      [数据] 每帧增速 普通上升=%.3f 顶点半重力=%.3f 下落=%.3f；顶点半重力帧=%d，上升帧=%d，下落帧=%d" % [
		regular_rise, apex, falling, apex_deltas.size(), apex_index + 1, full["vys"].size() - apex_index,
	])
	_check(regular_rise_deltas.size() >= 3 and _near(regular_rise, Player.GRAVITY * dt, 0.8), "上升段使用普通上升重力")
	_check(apex_deltas.size() >= 8 and _near(apex, Player.GRAVITY * Player.APEX_HANG_GRAVITY_MULT * dt, 0.5), "最高点附近重力实际减半并持续多帧悬停")
	_check(fall_deltas.size() >= 3 and _near(falling, Player.FALL_GRAVITY * dt, 1.0), "下落普通段实际重力明显大于上升段")
	_check(falling > regular_rise * 1.5 and apex < regular_rise * 0.55, "下落比上升更急，顶点附近每帧增速约为上升的一半")
	var rise_frames := apex_index + 1
	var fall_frames: int = full["vys"].size() - apex_index
	_check(fall_frames < rise_frames, "同样一段跳跃中，下落所用物理帧比上升更少")


func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


# ───────────────────────── 土狼时间 ─────────────────────────

func _coyote_try(extra_wait_frames: int) -> Dictionary:
	var solids: Array[Rect2] = [Rect2(0.0, 200.0, 200.0, 60.0), Rect2(-100.0, 620.0, 700.0, 60.0)]
	var player := await _make_stage(solids, Vector2(120.0, 183.0))
	Input.action_press("move_right")
	var left_tick := -1
	for i in range(90):
		await _step()
		if not player.is_on_floor():
			left_tick = player._physics_tick
			break
	Input.action_release("move_right")
	if left_tick < 0:
		return {"left": false}
	# 此刻已是离地第 1 个物理帧；额外等 extra_wait_frames 后再按跳。
	for i in range(extra_wait_frames):
		await _step()
	Input.action_press("jump")
	await _step()
	var jump_tick := player._physics_tick
	var jumped: bool = player.velocity.y < -250.0 and not player.is_on_floor()
	var vy := player.velocity.y
	Input.action_release("jump")
	await _wait_physics(2)
	return {"left": true, "jumped": jumped, "air_frames_before_try": jump_tick - left_tick, "vy": vy}


func _test_coyote_time() -> void:
	var within := await _coyote_try(4)
	var expired := await _coyote_try(5)
	_check(bool(within.get("left", false)), "土狼测试：角色实际走出平台边缘")
	_check(bool(within.get("jumped", false)), "离开平台后的 0.1 秒内（第 %d 个离地帧）仍能起跳" % (int(within.get("air_frames_before_try", -1)) + 1))
	_check(int(within.get("air_frames_before_try", -1)) == Player.COYOTE_TICKS - 1, "土狼窗口边界：离地第 %d 个物理帧仍能起跳" % Player.COYOTE_TICKS)
	_check(bool(expired.get("left", false)) and not bool(expired.get("jumped", true)), "超过 0.1 秒土狼窗口后再按跳不会凭空二段跳")
	_check(int(expired.get("air_frames_before_try", -1)) == Player.COYOTE_TICKS, "土狼窗口边界：离地第 %d 个物理帧（超过 0.1 秒）已不能起跳" % (Player.COYOTE_TICKS + 1))


# ───────────────────────── 落地缓冲 ─────────────────────────

func _buffered_landing_try(drop_height: float, hold_frames: int, press_after_fall_frames: int) -> Dictionary:
	var solids: Array[Rect2] = [Rect2(-100.0, 300.0, 500.0, 80.0)]
	var player := await _make_stage(solids, Vector2(100.0, 283.0))
	var land_y := player.position.y
	# 把已稳定站立的角色抬到空中，先真实下落若干帧让土狼窗口自然过期，再提前按跳。
	player.position.y = land_y - drop_height
	player.velocity = Vector2(0.0, 1.0)
	# 原地抬升且速度为零时引擎会保留旧的着地状态，给一点向下速度让 is_on_floor 刷新。
	for i in range(press_after_fall_frames):
		await _step()
	var airborne_on_press := not player.is_on_floor() and player.velocity.y > 0.0
	var coyote_expired_on_press := player._physics_tick > player._coyote_until_tick
	Input.action_press("jump")
	var press_tick := player._physics_tick + 1
	var vys: Array[float] = []
	var min_y := land_y
	var landed_tick := -1
	var first_landed_tick := -1
	var saw_upward := false
	var launched := false
	var jump_tick := -1
	for i in range(100):
		if i == hold_frames:
			Input.action_release("jump")
		await _step()
		vys.append(player.velocity.y)
		var now_tick := player._physics_tick
		if first_landed_tick < 0 and now_tick > press_tick and player.is_on_floor() and player.velocity.y >= 0.0:
			first_landed_tick = now_tick
		if not launched and player.velocity.y < 0.0:
			launched = true
			jump_tick = player._physics_tick
			min_y = land_y
		if player.velocity.y < -30.0:
			saw_upward = true
		if launched:
			min_y = minf(min_y, player.position.y)
		if launched and player.is_on_floor() and player.velocity.y >= 0.0:
			landed_tick = player._physics_tick
			break
	Input.action_release("jump")
	# press_tick 是按键被玩家物理帧消费的那一帧。
	return {
		"land_y": land_y,
		"airborne_on_press": airborne_on_press,
		"coyote_expired_on_press": coyote_expired_on_press,
		"rise": (land_y - min_y) if launched else 0.0,
		"saw_upward": saw_upward,
		"ticks": vys.size(),
		"press": press_tick,
		"jump": jump_tick,
		"landed": first_landed_tick if first_landed_tick >= 0 else landed_tick,
		"final_landed": landed_tick,
	}


func _test_jump_buffer() -> void:
	# 提前约 5 帧按跳，只按 2 帧就松开：落地仍自动起跳（松手缓冲是短跳）。
	var released := await _buffered_landing_try(60.0, 2, 7)
	print("      [数据] 松手缓冲：自动起跳=%s，离地高度=%.2fpx" % [str(released["saw_upward"]), released["rise"]])
	_check(bool(released["airborne_on_press"]) and bool(released["coyote_expired_on_press"]), "缓冲测试：按下跳跃时角色仍在空中，且已超过土狼窗口（不是离地起跳）")
	_check(bool(released["saw_upward"]) and float(released["rise"]) > 4.0, "落地前提前几帧轻点跳，落地瞬间仍自动起跳（按键不被吞）")
	_check(int(released["jump"]) > int(released["landed"]), "松手缓冲在角色真实落地之后才起跳，不提前消耗按键")
	# 提前约 6 帧按住不放：落地自动接满跳。
	var held := await _buffered_landing_try(60.0, 80, 7)
	print("      [数据] 按住缓冲：自动起跳=%s，离地高度=%.2fpx" % [str(held["saw_upward"]), held["rise"]])
	_check(bool(held["saw_upward"]) and float(held["rise"]) > 45.0, "落地前按住跳，落地自动接上完整高度")
	_check(int(held["jump"]) > int(held["landed"]), "按住缓冲也在真实落地后才起跳")
	# 更高处提前 12 帧按：超过 8 帧记忆窗口，不应在落地时误触发。
	var expired := await _buffered_landing_try(96.0, 1, 7)
	print("      [数据] 过期缓冲：自动起跳=%s，离地高度=%.2fpx，从按键到落地=%d 帧" % [str(expired["saw_upward"]), expired["rise"], int(expired["landed"]) - int(expired["press"])])
	_check(bool(expired["airborne_on_press"]) and bool(expired["coyote_expired_on_press"]), "过期缓冲测试：按键时同样已在空中且土狼窗口已过期")
	_check(not bool(expired["saw_upward"]) and float(expired["rise"]) < 0.6, "超过缓冲窗口的旧按键不会被无限记住，落地后不会迟到的自动跳")
	_check(int(expired["landed"]) - int(expired["press"]) > Player.JUMP_BUFFER_TICKS, "缓冲过期用例确实是提前超过 %d 帧按下的" % Player.JUMP_BUFFER_TICKS)


# ───────────────────────── 下落速度与速降 ─────────────────────────

func _fall_terminal_velocity(down_held: bool) -> Dictionary:
	var solids: Array[Rect2] = [Rect2(-100.0, 1500.0, 500.0, 80.0)]
	var player := await _make_stage(solids, Vector2(100.0, 80.0), 0)
	if down_held:
		Input.action_press("move_down")
	var max_down := 0.0
	var early_speed := 0.0
	var start_y := player.position.y
	for i in range(70):
		await _step()
		max_down = maxf(max_down, player.velocity.y)
		if i == 5:
			early_speed = player.velocity.y
	if down_held:
		Input.action_release("move_down")
	return {"max_down": max_down, "early_speed": early_speed, "fall_distance": player.position.y - start_y, "on_floor": player.is_on_floor()}


func _test_fall_gravity_and_fast_fall() -> void:
	var normal := await _fall_terminal_velocity(false)
	var fast := await _fall_terminal_velocity(true)
	print("      [数据] 终端下落速度 普通=%.1f 速降=%.1f；第 6 帧速度 普通=%.1f 速降=%.1f" % [
		normal["max_down"], fast["max_down"], normal["early_speed"], fast["early_speed"],
	])
	_check(not bool(normal["on_floor"]) and _near(float(normal["max_down"]), Player.MAX_FALL_SPEED, 0.2), "普通下落最终封顶在 %.0f px/s" % Player.MAX_FALL_SPEED)
	_check(not bool(fast["on_floor"]) and _near(float(fast["max_down"]), Player.FAST_FALL_MAX_SPEED, 0.2), "按住 S/↓ 时最大下落速度提高到 %.0f px/s" % Player.FAST_FALL_MAX_SPEED)
	_check(Player.FAST_FALL_MAX_SPEED > Player.MAX_FALL_SPEED + 150.0, "速降上限比普通下落明显更高")
	_check(float(fast["early_speed"]) > float(normal["early_speed"]) * 1.35, "按住速降从下落开始就更快加速")
	_check(float(fast["fall_distance"]) > float(normal["fall_distance"]) * 1.25, "同样时间内按住速降会下落更多距离")


# ───────────────────────── 四像素撞角修正 ─────────────────────────

func _corner_jump_try(overlap: int) -> Dictionary:
	var center_x := 100.0
	var floor_rect := Rect2(-100.0, 400.0, 500.0, 80.0)
	# 角色宽 14px：砖块左沿放在 body 右边内 overlap 像素处，只蹭到砖角。
	var brick_left: float = center_x + PLAYER_HALF_WIDTH - float(overlap)
	var ceiling := Rect2(brick_left, 300.0, 170.0, 30.0)
	var solids: Array[Rect2] = [floor_rect, ceiling]
	var player := await _make_stage(solids, Vector2(center_x, 383.0))
	player.facing = -1
	var min_y := player.position.y
	Input.action_press("jump")
	for i in range(44):
		if i == 28:
			Input.action_release("jump")
		await _step()
		min_y = minf(min_y, player.position.y)
	Input.action_release("jump")
	await _wait_physics(2)
	return {"x": player.position.x, "min_y": min_y, "rise": 383.0 - min_y, "ceiling_bottom": 330.0, "brick_left": brick_left, "on_floor": player.is_on_floor()}


func _test_corner_correction() -> void:
	for overlap in range(1, Player.CORNER_CORRECTION_PX + 1):
		var result := await _corner_jump_try(overlap)
		var shift: float = 100.0 - float(result["x"])
		print("      [数据] 撞角 %dpx：自动横移=%.1fpx，最高点中心 y=%.2f" % [overlap, shift, float(result["min_y"])])
		_check(_near(shift, float(overlap), 0.05), "擦到砖角 %dpx（≤4px）时自动向空侧让开 %dpx" % [overlap, overlap])
		_check(float(result["min_y"]) < 340.0, "擦到砖角 %dpx 后保留上升，顺利越过原来会顶头的砖沿" % overlap)
		_check(bool(result["on_floor"]), "撞角修正 %dpx 后仍正常落回地面" % overlap)
	var blocked := await _corner_jump_try(Player.CORNER_CORRECTION_PX + 1)
	var blocked_shift: float = 100.0 - float(blocked["x"])
	print("      [数据] 撞角 5px：自动横移=%.2fpx，最高点中心 y=%.2f（天花板底 330，角色顶=中心-17）" % [blocked_shift, float(blocked["min_y"])])
	_check(absf(blocked_shift) < 0.05, "擦到砖角 5px（超过 4px）时不会强行穿模或瞬移")
	_check(float(blocked["min_y"]) >= 346.5, "超过修正上限时仍被天花板挡住，头顶不穿过砖块")
	_check(bool(blocked["on_floor"]), "顶到宽天花板后正常落回地面")


# ───────────────────────── 深坑回拉与闪烁无敌 ─────────────────────────

func _backup_save() -> void:
	_save_existed = FileAccess.file_exists(SAVE_PATH)
	if _save_existed:
		_save_text = FileAccess.get_file_as_string(SAVE_PATH)
	_meta_snapshot = {
		"meta_offering": GameState.meta_offering,
		"altar_level": GameState.altar_level,
		"runs_started": GameState.runs_started,
		"endings_seen": GameState.endings_seen.duplicate(),
		"left_through_door": GameState.left_through_door,
		"upgrades": GameState.upgrades.duplicate(true),
		"blessing_id": GameState.blessing_id,
		"last_run_kind": GameState.last_run_kind,
		"last_run_offering": GameState.last_run_offering,
	}
	GameState.meta_offering = 0
	GameState.altar_level = 0
	GameState.runs_started = 0
	GameState.endings_seen = []
	GameState.left_through_door = false
	GameState.upgrades = {}
	GameState.blessing_id = ""
	GameState.last_run_kind = ""
	GameState.last_run_offering = 0


func _restore_meta() -> void:
	get_tree().paused = false
	GameState.fire_paused = false
	GameState.fire_enabled = false
	for key in _meta_snapshot.keys():
		GameState.set(key, _meta_snapshot[key])
	if _save_existed:
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if file != null:
			file.store_string(_save_text)
			file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _park_enemies(chapter: Node) -> void:
	# 不击杀、不触发清场奖励；把敌人移出房间并停掉 AI 与碰撞，只测地形与重生。
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy):
			enemy.set_ai_frozen(true)
			enemy.velocity = Vector2.ZERO
			enemy.collision_layer = 0
			enemy.collision_mask = 0
			enemy.global_position = Vector2(-4000.0, -4000.0)
	chapter._clear_projectiles()


func _test_cliff_respawn() -> void:
	var chapter: Node = load(CHAPTER_SCENE).instantiate()
	chapter.debug_seed = 20261225
	chapter.debug_block_scene_change = true
	add_child(chapter)
	await get_tree().process_frame
	await _wait_physics(3)
	_park_enemies(chapter)
	await _wait_physics(2)
	var player: Player = chapter._player
	_check(player.is_on_floor() and not player.is_respawn_blinking(), "正常进入第一章不会触发坠落回拉的闪烁")

	# 从第一间右侧实地 720 开始（该平台顶 y=238，右沿 x=840，坑 840..896）。
	player.reset_for_room(Vector2(720.0, 221.0), 0.0)
	await _wait_physics(6)
	var start_hp := player.hp
	_check(player.is_on_floor() and _near(player.position.x, 720.0, 0.5), "回拉测试：角色已在悬崖前实地站稳")
	_check(_near(chapter._last_safe_pos.x, 720.0, 0.5), "站定后安全点跟随角色当前站立位置")
	var edge_candidate: Vector2 = chapter._safe_ground_at(Vector2(839.0, 221.0))
	_check(_near(edge_candidate.x, 840.0 - 32.0, 0.01) and _near(edge_candidate.y, 221.0, 0.01), "台沿内侧 32px 的安全落点生效，而不是记录脚下悬空的台沿")

	Input.action_press("move_right")
	var farthest_x := player.position.x
	var lowest_y := player.position.y
	var fell_tick := -1
	for i in range(240):
		await _step()
		if player.hp < start_hp:
			fell_tick = i
			break
		farthest_x = maxf(farthest_x, player.position.x)
		lowest_y = maxf(lowest_y, player.position.y)
	print("      [数据] 一直按右走入深坑：最远 x=%.1f，最低 y=%.1f，第 %d 帧触发回拉" % [farthest_x, lowest_y, fell_tick])
	_check(fell_tick >= 0 and farthest_x > 840.0 and lowest_y > 260.0, "按住右方向确实一路走进第一间 840..896 的深坑")

	var respawn_pos := player.position
	var hp_after_fall := player.hp
	var invuln_at_respawn := player._invuln
	var remaining_blink := player._respawn_blink_until_tick - player._physics_tick
	print("      [数据] 回拉落点=(%.1f, %.1f)，扣血=%d，无敌=%.3fs，闪烁剩余=%d 物理帧" % [respawn_pos.x, respawn_pos.y, start_hp - hp_after_fall, invuln_at_respawn, remaining_blink])
	_check(hp_after_fall == start_hp - 10 and not player.is_dead(), "跌入深坑仍按原规则扣 10 血且不直接死亡")
	_check(respawn_pos.x > 720.0 and respawn_pos.x <= 840.0 - 32.0 + 0.1, "回拉落点就在刚刚走过的平台内侧，不退回起点、也不落回危险台沿")
	_check(_near(respawn_pos.x, 840.0 - 32.0, 0.6) and _near(respawn_pos.y, 221.0, 0.2) and player.is_on_floor(), "回拉后站在悬崖旁实地，离台沿留出 32px 余量")
	_check(invuln_at_respawn > 0.5 and invuln_at_respawn <= 0.6, "回拉后获得约 0.6 秒的短无敌，而不是过长或没有")
	_check(player.is_respawn_blinking() and remaining_blink >= 30 and remaining_blink <= 36, "回拉同时启动短暂的整身闪烁计时")
	player.take_damage(9, player.position + Vector2(20.0, 0.0))
	_check(player.hp == hp_after_fall, "闪烁无敌期间伤害会被挡下，生命不再扣")

	# 真实输入一直按着右超过 1 秒：必须等方向键先松开才恢复移动，避免连续再次走进同一个坑。
	var seen_visible := not player.is_respawn_blink_hidden()
	var seen_hidden := player.is_respawn_blink_hidden()
	var stayed_grounded := true
	var max_drift := 0.0
	var hp_while_holding := player.hp
	var blink_end_frame := -1
	var hold_frames := 78
	for i in range(hold_frames):
		await _step()
		stayed_grounded = stayed_grounded and player.is_on_floor()
		max_drift = maxf(max_drift, absf(player.position.x - respawn_pos.x))
		if blink_end_frame < 0 and not player.is_respawn_blinking():
			blink_end_frame = i + 1
		if player.is_respawn_blink_hidden():
			seen_hidden = true
		else:
			seen_visible = true
	_check(stayed_grounded and max_drift < 0.05, "一直按住右方向超过 1 秒，回拉后的恢复保护让角色站稳，不会再次走下同一个坑")
	_check(player.hp == hp_while_holding and absf(player.position.x - respawn_pos.x) < 0.05, "持续按住方向期间没有二次坠落、扣血或偷偷滑动")
	_check(seen_visible and seen_hidden, "回拉期间角色在实际明暗交替闪烁（隐藏相位与可见相位都出现）")
	_check(blink_end_frame >= 33 and blink_end_frame <= 37 and not player.is_respawn_blinking() and not player.is_respawn_blink_hidden(), "闪烁在短时间内自然结束（约 %.1f 秒），不会永久隐身" % CHAPTER_SCRIPT.FALL_RESPAWN_INVULN)
	_check(player._invuln <= 0.001, "回拉无敌只持续约 %.1f 秒，没有变成永久无敌" % CHAPTER_SCRIPT.FALL_RESPAWN_INVULN)

	# 松开方向后解除“等待松键”的门闩，再按一次即可正常行走。
	Input.action_release("move_right")
	await _wait_physics(2)
	_check(player.is_on_floor() and absf(player.position.x - respawn_pos.x) < 0.05, "松开方向后角色安全停在回拉落点")
	Input.action_press("move_right")
	var moved_after_release := 0.0
	for i in range(10):
		await _step()
		moved_after_release = maxf(moved_after_release, player.position.x - respawn_pos.x)
	Input.action_release("move_right")
	_check(moved_after_release > 12.0 and player.is_on_floor() and player.hp == hp_while_holding, "松开并重新按方向后角色恢复正常行走，没有被永久定身或扣血")
	await _wait_physics(2)
	var hp_before_hit := player.hp
	# 受击伤害会按现有偏执层数正常放大；这里只确认保护结束后不再免伤。
	var expected_damage := int(ceil(3.0 * (1.0 + 0.08 * float(player.obsession_stacks))))
	player.take_damage(3, player.position + Vector2(20.0, 0.0))
	_check(hp_before_hit - player.hp == expected_damage, "保护结束后恢复正常受击（按当前偏执层数正常结算伤害）")

	_release_inputs()
	get_tree().paused = false
	GameState.fire_paused = false
	chapter.queue_free()
	await get_tree().process_frame
	await _wait_physics(1)
