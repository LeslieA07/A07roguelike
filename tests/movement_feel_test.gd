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
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "attack", "guard", "skill", "switch_face", "interact", "toggle_bots"]:
		Input.action_release(action)


func _run() -> void:
	_backup_save()
	_test_down_key_mapping()
	_test_up_key_mapping()
	await _test_variable_jump_and_apex()
	await _test_coyote_time()
	await _test_double_jump()
	await _test_jump_buffer()
	await _test_fall_gravity_and_fast_fall()
	await _test_corner_correction()
	await _test_oneway_platform_drop_through()
	await _test_ladder_climbing()
	await _test_dash_iframes()
	await _test_action_input_buffers()
	await _test_recovery_cancels_and_dash_chain()
	await _test_air_stall_and_ground_slam()
	await _test_ledge_mantle()
	await _clear_stage()
	await _test_cliff_respawn()
	_release_inputs()
	get_tree().paused = false
	GameState.fire_paused = false
	GameState.fire_enabled = false
	_restore_meta()
	await get_tree().create_timer(0.6, true, false, true).timeout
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


func _add_platform(rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = rect.position + rect.size * 0.5
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true
	collision.one_way_collision_margin = 4.0
	body.add_child(collision)
	_stage.add_child(body)
	return body


func _add_ladder(center_x: float, top_y: float, bottom_y: float, width: float = 18.0) -> Area2D:
	var h := maxf(bottom_y - top_y, 8.0)
	var area := Area2D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.position = Vector2(center_x, top_y + h * 0.5)
	area.set_meta("ladder_x", center_x)
	area.set_meta("ladder_top", top_y)
	area.set_meta("ladder_bottom", bottom_y)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, h)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	area.add_child(collision)
	_stage.add_child(area)
	return area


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


func _test_up_key_mapping() -> void:
	var has_w := false
	var has_up := false
	_check(InputMap.has_action("move_up"), "输入表包含 move_up 动作")
	if InputMap.has_action("move_up"):
		for event in InputMap.action_get_events("move_up"):
			if event is InputEventKey:
				var key := event as InputEventKey
				if key.physical_keycode == KEY_W or key.keycode == KEY_W:
					has_w = true
				if key.physical_keycode == KEY_UP or key.keycode == KEY_UP:
					has_up = true
	_check(has_w, "上梯 W 键已绑定到 move_up")
	_check(has_up, "上梯 ↑ 键已绑定到 move_up")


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

func _coyote_try(extra_wait_frames: int, preset_air_jumps: int = Player.MAX_AIR_JUMPS) -> Dictionary:
	var solids: Array[Rect2] = [Rect2(0.0, 200.0, 200.0, 60.0), Rect2(-100.0, 620.0, 700.0, 60.0)]
	var player := await _make_stage(solids, Vector2(120.0, 183.0))
	Input.action_press("move_right")
	var left_tick := -1
	for i in range(90):
		await _step()
		if not player.is_on_floor():
			left_tick = player._physics_tick
			player._air_jumps_left = preset_air_jumps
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
	var air_left := player.air_jumps_left()
	Input.action_release("jump")
	await _wait_physics(2)
	return {"left": true, "jumped": jumped, "air_frames_before_try": jump_tick - left_tick, "vy": vy, "air_left": air_left}


func _test_coyote_time() -> void:
	var within := await _coyote_try(4, Player.MAX_AIR_JUMPS)
	var expired_with_dj := await _coyote_try(5, Player.MAX_AIR_JUMPS)
	var expired_no_dj := await _coyote_try(5, 0)
	_check(bool(within.get("left", false)), "土狼测试：角色实际走出平台边缘")
	_check(bool(within.get("jumped", false)), "离开平台后的 0.1 秒内（第 %d 个离地帧）仍能地面/土狼起跳" % (int(within.get("air_frames_before_try", -1)) + 1))
	_check(int(within.get("air_frames_before_try", -1)) == Player.COYOTE_TICKS - 1, "土狼窗口边界：离地第 %d 个物理帧仍能起跳" % Player.COYOTE_TICKS)
	_check(int(within.get("air_left", -1)) == Player.MAX_AIR_JUMPS and float(within.get("vy", 0.0)) < -350.0, "土狼时间内起跳走一段跳，不误扣二段跳次数")
	_check(bool(expired_with_dj.get("left", false)) and bool(expired_with_dj.get("jumped", false)) and int(expired_with_dj.get("air_left", -1)) == 0, "超过 0.1 秒土狼窗口后的空中按跳才消耗二段跳次数")
	_check(float(expired_with_dj.get("vy", 0.0)) > -355.0 and float(expired_with_dj.get("vy", 0.0)) < -290.0, "超土狼窗口后的空中起跳使用二段跳初速（DOUBLE_JUMP_VELOCITY）")
	_check(bool(expired_no_dj.get("left", false)) and not bool(expired_no_dj.get("jumped", true)), "二段跳已用完且超过土狼窗口后不能凭空再跳")
	_check(int(expired_no_dj.get("air_frames_before_try", -1)) == Player.COYOTE_TICKS, "土狼窗口边界：离地第 %d 个物理帧（超过 0.1 秒）土狼窗口已过期" % (Player.COYOTE_TICKS + 1))


# ───────────────────────── 二段跳（含下降重置顶点滞空 / 刷新） ─────────────────────────

func _test_double_jump() -> void:
	var solids: Array[Rect2] = [Rect2(-100.0, 360.0, 600.0, 80.0)]
	var player := await _make_stage(solids, Vector2(100.0, 343.0))
	var ladder := _add_ladder(200.0, 260.0, 360.0, 18.0)
	_check(ladder != null and player.air_jumps_left() == Player.MAX_AIR_JUMPS, "二段跳测试：落地初始拥有 1 次空中二段跳")

	# 1. 一段满跳进入下降途中再按二段跳：验证可触发、产生气环反馈、重置一次顶点滞空、不能三段跳。
	var start_y := player.position.y
	var min_y := start_y
	Input.action_press("jump")
	var fell_into_descent := false
	for i in range(45):
		await _step()
		min_y = minf(min_y, player.position.y)
		if i > 10 and player.velocity.y > 40.0:
			fell_into_descent = true
			break
	var single_peak := start_y - min_y
	Input.action_release("jump")
	await _step()
	_check(fell_into_descent and player.air_jumps_left() == 1, "一段跳自然越过顶点进入下降段，尚未消耗二段跳")

	var vy_before_dj := player.velocity.y
	var y_before_dj := player.position.y
	Input.action_press("jump")
	await _step()
	var vy_after_dj := player.velocity.y
	var fx_active := player.double_jump_fx_active()
	var dj_apex_deltas: Array[float] = []
	var dj_min_y := y_before_dj
	var prev_vy := vy_after_dj
	for i in range(36):
		await _step()
		dj_min_y = minf(dj_min_y, player.position.y)
		if prev_vy < 0.0 and absf(prev_vy) < Player.APEX_HANG_SPEED and player.velocity.y < 0.0:
			dj_apex_deltas.append(player.velocity.y - prev_vy)
		prev_vy = player.velocity.y
		if player.velocity.y > 80.0:
			break
	Input.action_release("jump")
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var dj_apex_avg := _average(dj_apex_deltas)
	print("      [数据] 下降途中二段跳：触发前 vy=%.1f，触发后 vy=%.1f，二段净升=%.2fpx，顶点半重力帧=%d(avg=%.2f)" % [
		vy_before_dj, vy_after_dj, y_before_dj - dj_min_y, dj_apex_deltas.size(), dj_apex_avg,
	])
	_check(vy_before_dj > 0.0 and vy_after_dj < -280.0 and player.air_jumps_left() == 0, "下降途中可触发二段跳并消耗唯一空中跳跃次数")
	_check(fx_active, "触发二段跳时激活像素气环/尘埃反馈")
	_check(y_before_dj - dj_min_y > 32.0 and single_peak > 48.0, "二段跳提供明显额外高度（>32px）")
	_check(dj_apex_deltas.size() >= 6 and _near(dj_apex_avg, Player.GRAVITY * Player.APEX_HANG_GRAVITY_MULT * dt, 0.6), "二段跳重置一次顶点滞空（APEX_HANG 半重力生效）")

	# 空中尝试三段跳应无效
	await _step()
	var vy_before_third := player.velocity.y
	Input.action_press("jump")
	await _step()
	var third_jumped := player.velocity.y < vy_before_third - 50.0
	Input.action_release("jump")
	_check(not third_jumped and player.air_jumps_left() == 0, "二段跳消耗后空中再按跳不会触发三段跳")

	# 落地后刷新二段跳次数
	for i in range(60):
		await _step()
		if player.is_on_floor():
			break
	_check(player.is_on_floor() and player.air_jumps_left() == Player.MAX_AIR_JUMPS, "落地后自动刷新二段跳次数")

	# 空中耗尽二段跳后贴近梯子按上：上梯立即刷新二段跳次数
	player.position = Vector2(200.0, 305.0)
	player.velocity = Vector2(0.0, 20.0)
	await _step()
	player._air_jumps_left = 0
	Input.action_press("move_up")
	await _step()
	Input.action_release("move_up")
	_check(player.is_climbing() and player.air_jumps_left() == Player.MAX_AIR_JUMPS, "空中抓梯进入攀爬时刷新二段跳次数")
	_release_inputs()


# ───────────────────────── 落地缓冲 ─────────────────────────

func _buffered_landing_try(drop_height: float, hold_frames: int, press_after_fall_frames: int) -> Dictionary:
	var solids: Array[Rect2] = [Rect2(-100.0, 300.0, 500.0, 80.0)]
	var player := await _make_stage(solids, Vector2(100.0, 283.0))
	var land_y := player.position.y
	# 把已稳定站立的角色抬到空中，先真实下落若干帧让土狼窗口自然过期并已用完空中二段跳，再提前按跳测试落地缓冲。
	player.position.y = land_y - drop_height
	player.velocity = Vector2(0.0, 1.0)
	player._air_jumps_left = 0
	# 原地抬升且速度为零时引擎会保留旧的着地状态，给一点向下速度让 is_on_floor 刷新。
	for i in range(press_after_fall_frames):
		await _step()
	player._air_jumps_left = 0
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


# ───────────────────────── 单向薄平台与下穿 ─────────────────────────

func _test_oneway_platform_drop_through() -> void:
	var solids: Array[Rect2] = [Rect2(-100.0, 320.0, 600.0, 80.0)]
	var player := await _make_stage(solids, Vector2(120.0, 303.0))
	var plat_rect := Rect2(60.0, 276.0, 160.0, 6.0)
	_add_platform(plat_rect)
	await _wait_physics(2)

	# 1. 从下方起跳穿过薄平台并落到顶面（顶面 y=276，站立中心 y=259）。
	Input.action_press("jump")
	for i in range(24):
		await _step()
	Input.action_release("jump")
	for i in range(30):
		await _step()
		if player.is_on_floor():
			break
	_check(player.is_on_floor() and _near(player.position.y, 276.0 - 17.0, 0.8), "从薄平台下方起跳可向上穿过并稳稳站上顶面")

	# 2. 只按住 move_down 不按 jump 不会自动下穿。
	Input.action_press("move_down")
	await _wait_physics(8)
	_check(player.is_on_floor() and _near(player.position.y, 276.0 - 17.0, 0.8), "站在薄平台上只按 S/↓（不按跳）不下穿")

	# 3. 踩在薄平台上按 move_down + jump：临时关闭 layer 2 mask 下穿，安全落到实心地面且随后 mask 恢复。
	Input.action_press("jump")
	await _step()
	var mask_disabled_during_drop := not player.get_collision_mask_value(Player.LAYER_ONEWAY_BIT)
	var solid_still_enabled := player.get_collision_mask_value(Player.LAYER_SOLID_BIT)
	Input.action_release("jump")
	for i in range(28):
		await _step()
		if player.position.y > 295.0 and player.is_on_floor():
			break
	Input.action_release("move_down")
	await _wait_physics(15)
	_check(mask_disabled_during_drop and solid_still_enabled, "薄平台下穿时仅关闭 layer 2 掩码，layer 1 实心碰撞始终保持开启")
	_check(player.is_on_floor() and _near(player.position.y, 320.0 - 17.0, 0.8), "下穿薄平台后稳稳落在下方实心地面，未穿地")
	_check(player.get_collision_mask_value(Player.LAYER_ONEWAY_BIT), "下穿定时器结束后自动恢复 layer 2 薄平台碰撞掩码")

	# 4. 站在实心地面上按 move_down + jump：绝不穿进底部实心地面。
	var floor_y := player.position.y
	Input.action_press("move_down")
	Input.action_press("jump")
	await _step()
	var mask_on_solid := player.get_collision_mask_value(Player.LAYER_ONEWAY_BIT)
	var min_y_below := player.position.y
	for i in range(12):
		await _step()
		min_y_below = maxf(min_y_below, player.position.y)
	Input.action_release("jump")
	Input.action_release("move_down")
	_check(mask_on_solid and min_y_below <= floor_y + 1.0, "踩在实心地面上按 S/↓+空格 绝不触发下穿或陷入实心地面")


# ───────────────────────── 梯子攀爬与防黏连 ─────────────────────────

func _test_ladder_climbing() -> void:
	var solids: Array[Rect2] = [Rect2(-100.0, 320.0, 600.0, 80.0)]
	var player := await _make_stage(solids, Vector2(146.0, 303.0))
	var top_y := 240.0
	var bottom_y := 320.0
	_add_platform(Rect2(90.0, top_y, 130.0, 6.0))
	_add_ladder(150.0, top_y, bottom_y, 18.0)
	await _wait_physics(2)

	# 1. 重叠梯子按 move_up 进入攀爬：水平吸附到中心 150、重力归零、匀速向上。
	Input.action_press("move_up")
	await _step()
	_check(player.is_climbing() and _near(player.position.x, 150.0, 0.2), "重叠梯子按 W/↑ 进入攀爬并水平吸附到梯子中心")
	var y_after_1 := player.position.y
	await _wait_physics(10)
	var climbed_dy := y_after_1 - player.position.y
	_check(player.is_climbing() and climbed_dy > 14.0 and climbed_dy < 22.0, "攀爬期间重力归零、按匀速向上移动（10 帧上升 %.1fpx）" % climbed_dy)

	# 2. 松开按键悬停在梯子上不下坠。
	Input.action_release("move_up")
	var hover_y := player.position.y
	await _wait_physics(8)
	_check(player.is_climbing() and _near(player.position.y, hover_y, 0.05), "攀爬松手后重力归零悬停在梯子上不下坠")

	# 3. 继续按住 move_up 爬到顶端，自动站上齐平薄平台且继续按住 move_up 零抖动。
	Input.action_press("move_up")
	for i in range(60):
		await _step()
		if not player.is_climbing():
			break
	var stood_y := player.position.y
	var stable_on_top := not player.is_climbing() and player.is_on_floor() and _near(stood_y, top_y - 17.0, 0.8)
	var max_jitter := 0.0
	var stayed_standing := true
	for i in range(12):
		await _step()
		if player.is_climbing() or not player.is_on_floor():
			stayed_standing = false
		max_jitter = maxf(max_jitter, absf(player.position.y - stood_y))
	Input.action_release("move_up")
	_check(stable_on_top, "爬到梯子顶端自动站上齐平薄平台（y=%.1f）" % stood_y)
	_check(stayed_standing and max_jitter < 0.2, "站上梯顶后继续按住 W/↑ 保持稳立不抖动（抖动=%.3fpx）" % max_jitter)

	# 4. 在梯顶齐平薄平台上按 move_down 进入梯子向下爬，爬到底端自动退出落地。
	await _wait_physics(10)
	Input.action_press("move_down")
	await _step()
	_check(player.is_climbing() and player.position.y > top_y - 17.0, "站在梯顶齐平薄平台上按 S/↓ 可向下进入攀爬")
	for i in range(70):
		await _step()
		if not player.is_climbing():
			break
	Input.action_release("move_down")
	_check(not player.is_climbing() and player.is_on_floor() and _near(player.position.y, bottom_y - 17.0, 0.8), "向下爬到梯子底端自动退出攀爬并稳稳落地")

	# 5. 战斗防黏连：攀爬中按 jump（顺便起跳）、attack、dash、switch_face、interact、受击均立即脱离梯子。
	# 5a. jump 脱离并起跳
	await _wait_physics(10)
	Input.action_press("move_up")
	await _wait_physics(8)
	Input.action_release("move_up")
	_check(player.is_climbing(), "防黏连前置：再次进入攀爬态")
	Input.action_press("jump")
	await _step()
	var jump_detached := not player.is_climbing() and player.velocity.y < -300.0
	Input.action_release("jump")
	_check(jump_detached, "攀爬中按跳跃立即脱离梯子并给一次起跳")

	# 5b. attack 脱离并出招
	for i in range(40):
		await _step()
		if player.is_on_floor():
			break
	await _wait_physics(10)
	player.position = Vector2(150.0, 285.0)
	Input.action_press("move_up")
	await _wait_physics(2)
	Input.action_release("move_up")
	Input.action_press("attack")
	await _step()
	var attack_detached := not player.is_climbing() and player.state == Player.State.ATTACK
	Input.action_release("attack")
	_check(attack_detached, "攀爬中按攻击立即脱离梯子并出招，不黏连")

	# 5c. dash 脱离
	await _wait_physics(25)
	player.position = Vector2(150.0, 285.0)
	Input.action_press("move_up")
	await _wait_physics(2)
	Input.action_release("move_up")
	Input.action_press("dash")
	await _step()
	var dash_detached := not player.is_climbing() and player.state == Player.State.DASH
	Input.action_release("dash")
	_check(dash_detached, "攀爬中按冲刺立即脱离梯子并冲刺")

	# 5d. switch_face 脱离
	await _wait_physics(20)
	player.position = Vector2(150.0, 285.0)
	player._switch_cd = 0.0
	Input.action_press("move_up")
	await _wait_physics(2)
	Input.action_release("move_up")
	var face_before := player.face
	Input.action_press("switch_face")
	await _step()
	var switch_detached := not player.is_climbing() and player.face != face_before
	Input.action_release("switch_face")
	_check(switch_detached, "攀爬中按换面立即脱离梯子并完成换面")

	# 5e. interact 脱离
	await _wait_physics(12)
	player.position = Vector2(150.0, 285.0)
	Input.action_press("move_up")
	await _wait_physics(2)
	Input.action_release("move_up")
	Input.action_press("interact")
	await _step()
	var interact_detached := not player.is_climbing()
	Input.action_release("interact")
	_check(interact_detached, "攀爬中按交互键立即脱离梯子")

	# 5f. 受击脱离
	await _wait_physics(12)
	player.position = Vector2(150.0, 285.0)
	player._invuln = 0.0
	Input.action_press("move_up")
	await _wait_physics(2)
	Input.action_release("move_up")
	player.take_damage(5, player.position + Vector2(20.0, 0.0))
	_check(not player.is_climbing() and player.state == Player.State.HURT, "攀爬中受击立即脱离梯子并进入受击硬直")
	_release_inputs()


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

	# 动态寻找无缝 2D 大地图最底层（靠近 room_height 底界）的无底深渊裂隙。
	var floor_top_y: float = chapter.room_height() - ChapterGen.FLOOR_THICKNESS
	var bottom_solids: Array[Rect2] = []
	for s_v in chapter._room.get("solids", []):
		var r: Rect2 = s_v
		if absf(r.position.y - floor_top_y) <= 1.0 and absf(r.size.y - ChapterGen.FLOOR_THICKNESS) <= 1.0:
			bottom_solids.append(r)
	bottom_solids.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	var cliff_solid := Rect2()
	var pit_right := 0.0
	for i in range(bottom_solids.size() - 1):
		var a := bottom_solids[i]
		var b := bottom_solids[i + 1]
		var gap := b.position.x - a.end.x
		if gap < 32.0 or gap > ChapterGen.MAX_SAFE_GAP_WIDTH + 1.0 or a.size.x < 80.0:
			continue
		var probe := Rect2(a.end.x + 2.0, floor_top_y - 24.0, gap - 4.0, ChapterGen.FLOOR_THICKNESS + 32.0)
		var blocked := false
		for s_v in chapter._room.get("solids", []):
			var r: Rect2 = s_v
			if r.intersects(probe):
				blocked = true
				break
		if not blocked:
			cliff_solid = a
			pit_right = b.position.x
			break
	_check(cliff_solid.size.x >= 80.0, "无缝大图底层包含可测试深渊裂隙（左台 [%.0f..%.0f]，坑右沿 %.0f）" % [cliff_solid.position.x, cliff_solid.end.x, pit_right])
	var cliff_edge := cliff_solid.end.x
	var stand_y := cliff_solid.position.y - 17.0
	var start_x := maxf(cliff_solid.position.x + 36.0, cliff_edge - 96.0)
	player.reset_for_room(Vector2(start_x, stand_y), 0.0)
	await _wait_physics(6)
	var start_hp := player.hp
	_check(player.is_on_floor() and _near(player.position.x, start_x, 0.5), "回拉测试：角色已在悬崖前实地站稳")
	_check(_near(chapter._last_safe_pos.x, start_x, 0.5), "站定后安全点跟随角色当前站立位置")
	var edge_candidate: Vector2 = chapter._safe_ground_at(Vector2(cliff_edge - 1.0, stand_y))
	_check(_near(edge_candidate.x, cliff_edge - 32.0, 0.01) and _near(edge_candidate.y, stand_y, 0.01), "台沿内侧 32px 的安全落点生效，而不是记录脚下悬空的台沿")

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
	_check(fell_tick >= 0 and farthest_x > cliff_edge and lowest_y > 260.0, "按住右方向确实一路走进第一间 %.0f..%.0f 的深坑" % [cliff_edge, pit_right])

	var respawn_pos := player.position
	var hp_after_fall := player.hp
	var invuln_at_respawn := player._invuln
	var remaining_blink := player._respawn_blink_until_tick - player._physics_tick
	print("      [数据] 回拉落点=(%.1f, %.1f)，扣血=%d，无敌=%.3fs，闪烁剩余=%d 物理帧" % [respawn_pos.x, respawn_pos.y, start_hp - hp_after_fall, invuln_at_respawn, remaining_blink])
	_check(hp_after_fall == start_hp - 10 and not player.is_dead(), "跌入深坑仍按原规则扣 10 血且不直接死亡")
	_check(respawn_pos.x > start_x and respawn_pos.x <= cliff_edge - 32.0 + 0.1, "回拉落点就在刚刚走过的平台内侧，不退回起点、也不落回危险台沿")
	_check(_near(respawn_pos.x, cliff_edge - 32.0, 0.6) and _near(respawn_pos.y, stand_y, 0.2) and player.is_on_floor(), "回拉后站在悬崖旁实地，离台沿留出 32px 余量")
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


func _test_dash_iframes() -> void:
	print("  -- 8. Shift 冲刺无敌帧与闪避反馈 --")
	var solids: Array[Rect2] = [Rect2(0.0, 220.0, 640.0, 24.0)]
	var player := await _make_stage(solids, Vector2(120.0, 203.0), 4)
	player._invuln = 0.0
	player._dash_invuln = 0.0
	player.obsession_stacks = 0
	var hp0 := player.hp

	# 1. 按下 Shift（dash）立即进入冲刺并开启无敌帧与残影。
	Input.action_press("dash")
	await _step()
	Input.action_release("dash")
	_check(player.state == Player.State.DASH, "按 Shift 立即进入冲刺状态")
	_check(player.is_dash_invulnerable() and player.dash_invuln_remaining() >= Player.DASH_IFRAME_TIME - 0.03, "冲刺瞬间激活 Shift 无敌帧（含收尾容错窗口）")
	_check(player.dash_ghost_count() >= 1, "冲刺无敌期间生成残影视觉反馈")

	# 2. 冲刺中遭遇近战攻击：免伤、不进入受击硬直、触发闪避反馈。
	await _wait_physics(2)
	player.take_damage(15, player.global_position + Vector2(18.0, 0.0))
	_check(player.hp == hp0 and player.state == Player.State.DASH, "冲刺无敌帧内近战攻击零伤害且不打断冲刺")
	_check(player._dash_dodge_triggered, "冲刺无敌躲避攻击后触发闪避反馈状态")

	# 3. 冲刺中遭遇敌方飞行物：返回 dodged 且不扣血。
	var orb := Projectile.new()
	orb.team = Projectile.Team.ENEMY
	orb.kind = Projectile.Kind.ORB
	orb.damage = 14.0
	_stage.add_child(orb)
	orb.global_position = player.global_position
	var proj_res := player.receive_projectile(orb)
	_check(proj_res == "dodged" and player.hp == hp0, "冲刺无敌帧内敌方飞行物被直接穿过（dodged）且零伤害")
	orb.queue_free()

	# 4. 冲刺动作刚结束时仍在收尾无敌容错窗口内，继续免伤。
	var waited := 0
	while player.state == Player.State.DASH and waited < 20:
		await _step()
		waited += 1
	_check(player.state != Player.State.DASH and player.is_dash_invulnerable(), "冲刺位移刚结束时保留短暂收尾无敌帧")
	player.take_damage(12, player.global_position + Vector2(18.0, 0.0))
	_check(player.hp == hp0, "冲刺收尾无敌帧内依旧免伤")

	# 5. 无敌帧彻底结束后恢复正常受击。
	await _wait_physics(8)
	_check(not player.is_dash_invulnerable() and player._invuln <= 0.001, "冲刺无敌帧自然结束，不会变成永久无敌")
	player.take_damage(10, player.global_position + Vector2(18.0, 0.0))
	_check(player.hp < hp0, "冲刺无敌帧结束后恢复正常受伤结算")


# ───────────────────────── 全动作输入缓冲与后摇取消 ─────────────────────────

func _spawn_test_enemy(pos: Vector2, hp_val: int = 80, frozen: bool = false) -> DummyEnemy:
	var e := DummyEnemy.new()
	e.position = pos
	e.max_hp = hp_val
	e.hp = hp_val
	e.ai_frozen = frozen
	e.aggro_range = 0.0
	e.fall_out_y = 1200.0
	_stage.add_child(e)
	return e


func _test_action_input_buffers() -> void:
	print("  -- 9. 普攻 / 冲刺 / 格挡弹刀输入缓冲 --")
	var solids: Array[Rect2] = [Rect2(0.0, 260.0, 640.0, 40.0)]
	var player := await _make_stage(solids, Vector2(140.0, 243.0), 4)
	Juice.reset()

	# 1. 普攻输入缓冲：受击硬直结束前 4 帧（<= ACTION_BUFFER_TICKS）轻点攻击，恢复瞬间自动出刀不吞键。
	player.state = Player.State.HURT
	player._state_timer = 4.0 / 60.0
	player._attack_cd = 0.0
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	_check(player.state == Player.State.HURT, "攻击缓冲前置：按下攻击时角色仍处于受击硬直中")
	var buffered_attack_fired := false
	for _i in 6:
		await _step()
		if player.state == Player.State.ATTACK:
			buffered_attack_fired = true
			break
	_check(buffered_attack_fired, "硬直结束前 %d 帧内轻点普攻，恢复瞬间自动衔接出刀（不吞键）" % Player.ACTION_BUFFER_TICKS)

	# 超过 ACTION_BUFFER_TICKS 的过期普攻不会迟到误触发
	for _i in 24:
		await _step()
		if player.state == Player.State.NORMAL and player._attack_cd <= 0.0:
			break
	player.state = Player.State.HURT
	player._state_timer = 13.0 / 60.0
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	var stale_attack_fired := false
	for _i in 16:
		await _step()
		if player.state == Player.State.ATTACK:
			stale_attack_fired = true
	_check(not stale_attack_fired and player.state == Player.State.NORMAL, "超过缓冲窗口的旧普攻输入不会迟到误触发")

	# 2. 冲刺输入缓冲：硬直结束前 4 帧轻点 Shift，恢复瞬间自动触发冲刺。
	player.state = Player.State.HURT
	player._state_timer = 4.0 / 60.0
	player._dash_charges = 1
	Input.action_press("dash")
	await _step()
	Input.action_release("dash")
	var buffered_dash_fired := false
	for _i in 6:
		await _step()
		if player.state == Player.State.DASH:
			buffered_dash_fired = true
			break
	_check(buffered_dash_fired, "硬直收尾前夕提前轻点冲刺，恢复瞬间自动冲刺")
	for _i in 20:
		await _step()
		if player.state == Player.State.NORMAL:
			break

	# 3. 弹刀输入缓冲：逆面在硬直收尾前 4 帧轻点右键/K，恢复瞬间自动进入弹刀窗口。
	player.face = Player.Face.DEFIANT
	player.state = Player.State.HURT
	player._state_timer = 4.0 / 60.0
	Input.action_press("guard")
	await _step()
	Input.action_release("guard")
	var buffered_parry_fired := false
	for _i in 6:
		await _step()
		if player.state == Player.State.PARRY:
			buffered_parry_fired = true
			break
	_check(buffered_parry_fired, "逆面状态切换前夕提前轻点格挡键，恢复瞬间自动展开弹刀窗口")
	_release_inputs()


func _test_recovery_cancels_and_dash_chain() -> void:
	print("  -- 10. 冲刺/弹刀/格挡打断攻击后摇与冲刺收尾零停顿衔接 --")
	var solids: Array[Rect2] = [Rect2(0.0, 260.0, 720.0, 40.0)]
	var player := await _make_stage(solids, Vector2(140.0, 243.0), 4)
	var dummy := _spawn_test_enemy(Vector2(172.0, 245.0), 120, true)
	await _wait_physics(2)
	Juice.reset()

	# 1. 顺面挥斧命中进入后摇后，按冲刺立即打断漫长收招（保留有效伤害判定）。
	player.face = Player.Face.DEVOUT
	player.facing = 1
	player._dash_max_charges = 2
	player._dash_charges = 2
	var hp_before := dummy.hp
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	var hit_entered_recovery := false
	for _i in 10:
		await _step()
		if dummy.hp < hp_before and player.is_in_attack_recovery():
			hit_entered_recovery = true
			break
	Juice.reset()
	var remaining_recovery := player._state_timer
	Input.action_press("dash")
	await _step()
	Input.action_release("dash")
	_check(hit_entered_recovery and dummy.hp == hp_before - 12, "后摇取消前置：顺面挥斧有效命中帧已完整结算伤害")
	_check(remaining_recovery > 0.12 and player.state == Player.State.DASH, "冲刺可在攻击后摇阶段随时打断收招（无需等完剩余 %.2fs 后摇）" % remaining_recovery)
	for _i in 20:
		await _step()
		if player.state == Player.State.NORMAL:
			break

	# 2. 逆面双刀快斩命中进入后摇后，按弹刀立即打断收招进入 PARRY。
	Juice.reset()
	player.face = Player.Face.DEFIANT
	player.facing = 1
	player.position = Vector2(144.0, 243.0)
	player._attack_cd = 0.0
	dummy.position = Vector2(170.0, 245.0)
	var hp_before_blade := dummy.hp
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	var blade_recovery_ready := false
	for _i in 12:
		await _step()
		if player.is_in_attack_recovery():
			blade_recovery_ready = true
			break
	Juice.reset()
	Input.action_press("guard")
	await _step()
	Input.action_release("guard")
	_check(blade_recovery_ready and dummy.hp == hp_before_blade - 7 and player.state == Player.State.PARRY, "弹刀可在逆面普攻后摇阶段立即打断收招转入弹刀态")
	player.state = Player.State.NORMAL
	player._parry_timer = 0.0

	# 3. 顺面挥斧后摇按住格挡立即打断收招进入 BLOCK。
	player.face = Player.Face.DEVOUT
	player._attack_cd = 0.0
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	for _i in 10:
		await _step()
		if player.is_in_attack_recovery():
			break
	Juice.reset()
	Input.action_press("guard")
	await _step()
	_check(player.state == Player.State.BLOCK, "顺面格挡可在攻击后摇阶段立即打断收招举盾")
	Input.action_release("guard")
	await _step()

	# 4. 冲刺结尾零停顿衔接跑动与空中二段跳（冲刺收尾前 3 帧预输入跳跃 + 按住方向）。
	Juice.reset()
	player.position = Vector2(140.0, 180.0)
	player.velocity = Vector2(0.0, 20.0)
	await _wait_physics(2)
	player._coyote_until_tick = Player._NO_TICK
	player._air_jumps_left = 1
	player._dash_charges = 1
	Input.action_press("move_right")
	Input.action_press("dash")
	await _step()
	Input.action_release("dash")
	_check(player.state == Player.State.DASH and not player.is_on_floor(), "冲刺衔接测试：角色在空中进入冲刺")
	var pressed_buffered_dj := false
	var chained_dj_on_exit := false
	var exit_vx := 0.0
	for _i in 20:
		if player.state == Player.State.DASH and player._state_timer <= 3.5 / 60.0 and not pressed_buffered_dj:
			pressed_buffered_dj = true
			Input.action_press("jump")
		await _step()
		if player.state != Player.State.DASH:
			chained_dj_on_exit = player.air_jumps_left() == 0 and player.velocity.y < -260.0
			exit_vx = player.velocity.x
			break
	Input.action_release("jump")
	Input.action_release("move_right")
	_check(pressed_buffered_dj and chained_dj_on_exit and exit_vx > 100.0, "冲刺收尾直接无缝衔接二段跳与水平跑动，无零速硬停顿（vx=%.1f）" % exit_vx)
	Juice.reset()


# ───────────────────────── 空中微悬停、空中下砸与分级打击/敌人预警 ─────────────────────────

func _test_air_stall_and_ground_slam() -> void:
	print("  -- 11. 空中挥刀微悬停、空中下砸穿薄板冲击波与敌人白闪/预警 --")
	var solids: Array[Rect2] = [Rect2(-100.0, 360.0, 800.0, 60.0)]
	var player := await _make_stage(solids, Vector2(200.0, 343.0), 4)
	Juice.reset()

	# 1. 对照组：不挥刀时从 y=140 以初速 vy=200 下落 6 帧的距离
	player.position = Vector2(200.0, 140.0)
	player.velocity = Vector2(0.0, 200.0)
	await _wait_physics(6)
	var free_drop := player.position.y - 140.0

	# 实验组：同样从 y=140 以初速 vy=200 下落时空中出刀，触发微悬停（限 MAX_AIR_STALLS 次）
	player.reset_for_room(Vector2(200.0, 343.0), 0.0)
	await _wait_physics(3)
	player.face = Player.Face.DEFIANT
	player.position = Vector2(200.0, 140.0)
	player.velocity = Vector2(0.0, 200.0)
	await _step()
	var y_at_swing := player.position.y
	Input.action_press("attack")
	await _step()
	Input.action_release("attack")
	var stalled_first := player.is_air_stalling() and player.air_stalls_left() == Player.MAX_AIR_STALLS - 1 and player.velocity.y <= Player.AIR_STALL_MAX_FALL + 1.0
	await _wait_physics(5)
	var stall_drop := player.position.y - y_at_swing
	_check(stalled_first and stall_drop < free_drop * 0.35, "空中挥刀触发微悬停，明显抑制下坠（悬停下落 %.1fpx << 自由下落 %.1fpx）" % [stall_drop, free_drop])

	# 耗尽第 2 次微悬停后，同一次滞空的第 3 刀不再无限滞空
	player._attack_cd = 0.0
	player.state = Player.State.NORMAL
	player.velocity.y = 180.0
	player._start_light()
	_check(player.air_stalls_left() == 0 and player.is_air_stalling(), "同次滞空第 2 刀消耗最后一次微悬停配额")
	player._air_stall_t = 0.0
	player._attack_cd = 0.0
	player.state = Player.State.NORMAL
	player.velocity.y = 190.0
	player._start_light()
	_check(not player.is_air_stalling() and player.velocity.y >= 180.0, "超出配额后第 3 刀不再触发悬停，杜绝无限滞空")
	for _i in 45:
		await _step()
		if player.is_on_floor():
			break
	_check(player.is_on_floor() and player.air_stalls_left() == Player.MAX_AIR_STALLS, "落地后自动重置空中微悬停配额")

	# 2. 空中下砸（Ground Slam）：穿透中间 layer 2 单向薄板、止于底部 layer 1 实心地面并爆发冲击波与方向震屏
	var cam := GameCamera.new()
	_stage.add_child(cam)
	cam.make_current()
	_add_platform(Rect2(130.0, 250.0, 180.0, 6.0))
	var slam_enemy := _spawn_test_enemy(Vector2(234.0, 345.0), 80, false)
	await _wait_physics(3)
	Juice.reset()

	player.position = Vector2(200.0, 170.0)
	player.velocity = Vector2(0.0, 20.0)
	await _step()
	_check(not player.is_on_floor() and player.position.y < 230.0, "下砸前置：角色位于单向薄板（y=250）上方的空中")
	var enemy_hp0 := slam_enemy.hp
	Input.action_press("move_down")
	Input.action_press("jump")
	await _step()
	var slam_started := player.is_ground_slamming() and player.velocity.y >= Player.GROUND_SLAM_SPEED - 1.0 and not player.get_collision_mask_value(Player.LAYER_ONEWAY_BIT)
	Input.action_release("jump")
	Input.action_release("move_down")
	var passed_thin_platform := false
	var landed_on_solid := false
	var min_solid_overshoot := 0.0
	for _i in 30:
		await _step()
		Juice.reset()
		if player.position.y + Player.PLAYER_HALF_HEIGHT > 262.0:
			passed_thin_platform = true
		min_solid_overshoot = maxf(min_solid_overshoot, (player.position.y + Player.PLAYER_HALF_HEIGHT) - 360.0)
		if not player.is_ground_slamming() and player.is_on_floor():
			landed_on_solid = true
			break
	_check(slam_started, "空中按 S/↓+空格 立即进入高速垂直下砸并临时关闭 layer 2 碰撞")
	_check(passed_thin_platform and landed_on_solid and _near(player.position.y, 360.0 - 17.0, 1.0) and min_solid_overshoot <= 1.0, "下砸直接穿透中间单向薄板，但稳稳停在 layer 1 实心地面绝不穿地")
	_check(player.get_collision_mask_value(Player.LAYER_ONEWAY_BIT), "下砸落地后自动恢复 layer 2 单向薄板碰撞掩码")
	_check(player.ground_slam_fx_active() and player.impact_particle_count() > 0, "下砸落地激发冲击波与地面尘土粒子")
	_check(slam_enemy.hp < enemy_hp0 and slam_enemy._stagger_t > 0.1, "下砸落地冲击波对近身敌人造成轻微伤害与短暂硬直")
	_check(_near(cam.last_shake_dir().y, 1.0, 0.05), "下砸落地触发垂直向下的方向性镜头震屏")

	# 3. 敌人受击 2 帧纯白闪、微退/小怪硬直、头顶 `!` 闪光预警与轻重顿帧梯度
	slam_enemy._stagger_t = 0.0
	slam_enemy._hitstun_t = 0.0
	slam_enemy._flash_t = 0.0
	await _wait_physics(2)
	Juice.reset()
	cam.reset_shake()
	var ex_before := slam_enemy.position.x
	player.state = Player.State.NORMAL
	player.face = Player.Face.DEFIANT
	player.facing = 1
	player.position = Vector2(slam_enemy.position.x - 24.0, 343.0)
	player._attack_cd = 0.0
	player._start_light()
	player._scan_blade_light()
	var light_stop := Juice.last_hitstop_duration()
	var light_dir := cam.last_shake_dir()
	Juice.reset()
	var flash_f0 := slam_enemy.is_hit_flashing() and slam_enemy.hit_flash_frames_left() == 2
	var hitstun_triggered := slam_enemy.is_hitstunned() and slam_enemy.velocity.x > 40.0
	await _step()
	var flash_f1 := slam_enemy.is_hit_flashing() and slam_enemy.hit_flash_frames_left() == 1
	await _step()
	var flash_f2 := not slam_enemy.is_hit_flashing() and slam_enemy.hit_flash_frames_left() == 0
	_check(flash_f0 and flash_f1 and flash_f2, "敌人受击触发精确 2 帧纯白闪，第 3 帧准时熄灭")
	_check(hitstun_triggered and slam_enemy.position.x > ex_before + 1.0, "普通小怪非蓄力受击产生明显受击微退与短硬直")

	Juice.reset()
	player.face = Player.Face.DEVOUT
	player.state = Player.State.NORMAL
	player._heavy_stage = 1
	player.position = Vector2(slam_enemy.position.x - 32.0, 343.0)
	player._do_axe_hit()
	var heavy_stop := Juice.last_hitstop_duration()
	Juice.reset()
	_check(light_stop >= 0.024 and light_stop <= 0.036 and heavy_stop >= 0.07 and heavy_stop <= 0.115 and heavy_stop > light_stop * 2.0, "轻重打击顿帧梯度分明：轻击 %.3fs vs 重斧 %.3fs" % [light_stop, heavy_stop])
	_check(light_dir.x > 0.8, "水平挥砍命中触发朝向挥击方向的方向性震屏")

	# 头顶 `!` 闪光预警时机校验：长前摇起手初期不亮强闪，进入可格挡/弹刀前夕（<= PARRY_ALERT_WINDOW）准时亮起
	slam_enemy._stagger_t = 0.0
	slam_enemy._hitstun_t = 0.0
	slam_enemy.moveset = "brute"
	slam_enemy._configure_moveset()
	slam_enemy._move_index = 0
	slam_enemy._begin_next_move() # brute_cleave (windup = 0.86s)
	var early_alert := slam_enemy.is_parry_alert_active()
	slam_enemy._windup = DummyEnemy.PARRY_ALERT_WINDOW - 0.02
	await _step()
	var late_alert := slam_enemy.is_parry_alert_active()
	_check(not early_alert and late_alert, "敌人长前摇初段低调蓄势，进入格挡/弹刀窗口前夕准时点亮头顶高对比度 `!` 闪光预警")


# ───────────────────────── 实心台沿自动扒边翻越 ─────────────────────────

func _test_ledge_mantle() -> void:
	print("  -- 12. 实心台沿自动扒边翻越（防穿墙 / 不吸薄板 / 不干扰爬梯） --")
	# 1. 真实一段满跳（净高约 59px，禁二段跳）跳向高 70px 的 layer 1 实心高台（脚部在顶点差台面约 11px，处于 10~14px 区间）→ 自动平滑翻越上台
	var solids: Array[Rect2] = [
		Rect2(-100.0, 320.0, 700.0, 60.0),
		Rect2(220.0, 250.0, 140.0, 70.0),
	]
	var player := await _make_stage(solids, Vector2(182.0, 303.0), 4)
	player._air_jumps_left = 0
	Input.action_press("move_right")
	Input.action_press("jump")
	var saw_mantling := false
	var finished_on_ledge := false
	for _i in 42:
		await _step()
		player._air_jumps_left = 0
		if player.is_mantling():
			saw_mantling = true
		if not player.is_mantling() and player.ledge_mantle_count() >= 1 and player.is_on_floor() and player.position.y < 240.0:
			finished_on_ledge = true
			break
	Input.action_release("jump")
	Input.action_release("move_right")
	print("      [数据] 扒边翻越：高差 70px（单跳差 ~11px）saw=%s finished=%s count=%d pos=%s floor=%s" % [
		str(saw_mantling), str(finished_on_ledge), player.ledge_mantle_count(), str(player.position), str(player.is_on_floor()),
	])
	_check(saw_mantling and finished_on_ledge and _near(player.position.y, 250.0 - 17.0, 1.0) and player.position.x > 226.0, "单跳差台面约 11px（10~14px 区间）时自动平滑扒边翻越上实心高台并站稳")

	# 2. 台面上方存在低矮实心顶棚（净空仅 20px < 角色高 34px）→ 拒绝翻越，绝不穿墙卡死
	var cramped_solids: Array[Rect2] = [
		Rect2(-100.0, 320.0, 700.0, 60.0),
		Rect2(220.0, 250.0, 140.0, 70.0),
		Rect2(216.0, 214.0, 140.0, 16.0), # 顶棚底边 y=230，距台面 250 仅 20px 净空
	]
	player = await _make_stage(cramped_solids, Vector2(182.0, 303.0), 4)
	player._air_jumps_left = 0
	Input.action_press("move_right")
	Input.action_press("jump")
	for _i in 36:
		await _step()
		player._air_jumps_left = 0
	Input.action_release("jump")
	Input.action_release("move_right")
	_check(player.ledge_mantle_count() == 0 and player.position.x < 220.0, "台面上方站立净空不足时绝不强行翻越或穿入顶棚")

	# 3. 单向薄板（layer 2）侧边贴近时绝不误吸触发扒边
	var thin_only_solids: Array[Rect2] = [Rect2(-100.0, 320.0, 700.0, 60.0)]
	player = await _make_stage(thin_only_solids, Vector2(212.5, 262.0 - Player.PLAYER_HALF_HEIGHT), 0)
	_add_platform(Rect2(220.0, 250.0, 140.0, 6.0))
	player.velocity = Vector2(90.0, 15.0)
	Input.action_press("move_right")
	for _i in 10:
		await _step()
	Input.action_release("move_right")
	_check(player.ledge_mantle_count() == 0, "贴近 layer 2 单向薄板侧沿时绝不误触发实心扒边吸附")

	# 4. 攀爬熟铁梯经过实心台沿时不干扰爬梯状态
	var ladder_solids: Array[Rect2] = [
		Rect2(-100.0, 320.0, 700.0, 60.0),
		Rect2(220.0, 240.0, 140.0, 80.0),
	]
	player = await _make_stage(ladder_solids, Vector2(208.0, 303.0), 4)
	_add_platform(Rect2(190.0, 240.0, 30.0, 6.0))
	_add_ladder(208.0, 240.0, 320.0, 18.0)
	await _wait_physics(2)
	Input.action_press("move_up")
	await _wait_physics(4)
	Input.action_press("move_right")
	var hijacked_climb := false
	for _i in 20:
		await _step()
		if player.is_mantling():
			hijacked_climb = true
	_release_inputs()
	_check(not hijacked_climb and player.ledge_mantle_count() == 0, "爬梯状态下按方向键贴近实心台沿不会被扒边翻越劫持")
