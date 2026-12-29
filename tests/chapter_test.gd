extends Node
## 第一章（v0.4 局内成长）专项回归：真实物理跑图 + 房间流程 + 火力/道具/结算。
## 运行：godot --headless --path . res://tests/chapter_test.tscn

const CHAPTER_SCENE := "res://scenes/chapter.tscn"
const SAVE_PATH := "user://save.json"

var _checks := 0
var _failures: Array[String] = []
var _fire_triggered_count := 0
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


func _wait_physics(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.keycode = code as Key
	event.pressed = true
	return event


func _release_inputs() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "jump", "dash", "attack", "guard", "skill", "switch_face", "interact", "toggle_bots"]:
		Input.action_release(action)


func _on_fire_triggered() -> void:
	_fire_triggered_count += 1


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
		"deaths_total": GameState.deaths_total,
		"last_run_room": GameState.last_run_room,
		"last_run_prev_room": GameState.last_run_prev_room,
		"last_run_time_sec": GameState.last_run_time_sec,
		"last_run_result": GameState.last_run_result,
		"last_run_devout": GameState.last_run_devout,
		"last_run_defiant": GameState.last_run_defiant,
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
	GameState.deaths_total = 0
	GameState.last_run_room = 0
	GameState.last_run_prev_room = 0
	GameState.last_run_time_sec = 0.0
	GameState.last_run_result = ""
	GameState.last_run_devout = 0
	GameState.last_run_defiant = 0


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


func _new_chapter(seed_value: int = 4242) -> Node:
	var chapter: Node = load(CHAPTER_SCENE).instantiate()
	chapter.debug_seed = seed_value
	chapter.debug_block_scene_change = true
	add_child(chapter)
	await get_tree().process_frame
	await _wait_physics(2)
	return chapter


func _free_chapter(chapter: Node) -> void:
	_release_inputs()
	get_tree().paused = false
	GameState.fire_paused = false
	if is_instance_valid(chapter):
		chapter.queue_free()
	await get_tree().process_frame
	await _wait_physics(1)


func _freeze(chapter: Node) -> void:
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.set_ai_frozen(true)
	chapter._clear_projectiles()


func _option_ids(options: Array) -> Array[String]:
	var ids: Array[String] = []
	for option in options:
		ids.append(str(option.get("id", "")))
	return ids


func _unique_count(ids: Array) -> int:
	var seen: Dictionary = {}
	for id in ids:
		seen[id] = true
	return seen.size()


func _same_id_set(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for id in a:
		if not b.has(id):
			return false
	return true


func _kill_all(chapter: Node) -> void:
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.take_damage(9999, 1, 0.0, Player.Face.DEVOUT)


# ───────────────────────── 地形跑图 ─────────────────────────

func _has_ground_below(chapter: Node, probe_x: float, feet_y: float) -> bool:
	for data in chapter._room.get("solids", []):
		var rect: Rect2 = data
		if probe_x >= rect.position.x and probe_x <= rect.end.x and rect.position.y >= feet_y - 0.5:
			return true
	for data in chapter._room.get("platforms", []):
		var rect: Rect2 = data
		if probe_x >= rect.position.x and probe_x <= rect.end.x and rect.position.y >= feet_y - 0.5:
			return true
	return false


func _find_first_pit_x(chapter: Node) -> float:
	var sorted: Array[Rect2] = []
	for s_v in chapter._room.get("solids", []):
		sorted.append(s_v as Rect2)
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	for i in range(sorted.size() - 1):
		if sorted[i + 1].position.x - sorted[i].end.x >= 32.0:
			return (sorted[i].end.x + sorted[i + 1].position.x) * 0.5
	return -1.0


func _drive_right(chapter: Node, stop_x: float, max_frames: int = 1600) -> Dictionary:
	var player = chapter._player
	var jump_frames := 0
	var jumps := 0
	var frames := 0
	Input.action_press("move_right")
	while frames < max_frames and player.position.x < stop_x:
		if player.is_on_floor() and jump_frames == 0:
			var need_jump: bool = player.is_on_wall()
			if not need_jump:
				var feet: float = player.position.y + 17.0
				if not _has_ground_below(chapter, player.position.x + 17.0, feet):
					need_jump = true
			if need_jump:
				Input.action_press("jump")
				# 可变跳高后，跑图驱动要像真人一样按住跳跃键跳满；3 帧是刚离地的短跳。
				jump_frames = 20
				jumps += 1
		elif not player.is_on_floor() and jump_frames == 0 and player.velocity.y > 40.0 and player.air_jumps_left() > 0:
			var feet_air: float = player.position.y + 17.0
			if not _has_ground_below(chapter, player.position.x + 14.0, feet_air) or player.is_on_wall():
				Input.action_press("jump")
				jump_frames = 14
				jumps += 1
		await get_tree().physics_frame
		frames += 1
		if jump_frames > 0:
			jump_frames -= 1
			if jump_frames == 0:
				Input.action_release("jump")
	_release_inputs()
	return {"x": player.position.x, "frames": frames, "jumps": jumps}


func _finish_room_check(chapter: Node, room_after: int, min_width_after: float) -> void:
	chapter._unhandled_input(_key(KEY_F))
	await _wait_physics(2)
	_check(chapter.room_index == room_after and chapter.room_width() >= min_width_after, "按 F 进入下一间（room_index=%d，宽 %.0f）" % [room_after, chapter.room_width()])


# ───────────────────────── 流程测试 ─────────────────────────

func _test_chapter_flow() -> void:
	var chapter = await _new_chapter(20261225)
	var player = chapter._player
	var canvas = chapter._hud.get_child(0)
	var ui = chapter._ui

	_check(chapter.room_index == 0 and chapter.current_phase_name() == "combat", "第一章从第 1 间战斗房开始")
	var r0_count: int = chapter.get_enemies().size()
	var r0_width: float = chapter.room_width()
	_check(r0_count >= 6 and r0_count <= 8, "战斗房 1 按槽位生成 6~8 个敌人（实际 %d）" % r0_count)
	_check(r0_width >= 880.0 and player.position.x < 60.0, "战斗房 1 为 Chunk 随机拼接宽房（%.0f）、玩家从左端出生" % r0_width)
	_check(chapter._platforms.size() >= 1 and chapter._ladders.size() >= 1, "战斗房 1 实例化了单向薄平台（%d）与梯子（%d）" % [chapter._platforms.size(), chapter._ladders.size()])
	_check(GameState.fire_enabled and GameState.spirit_media == 0 and GameState.run_items.is_empty(), "进章后开启火力并重置本局灵媒/道具")
	_check(player.is_on_floor() and player.hp == 100, "玩家落在起始地面、满血")
	_check(canvas.show_bots_chip == false, "章节 HUD 隐藏假人定身提示条")
	_check(canvas.spirit_media_text() == "灵媒 × 0", "HUD 显示灵媒计数")
	_check(_near(chapter._camera.position.x, 240.0, 0.01), "镜头初始夹在房间左边界（视口中心 240）")

	# 旧的满百献祭硬控已废除。
	_freeze(chapter)
	var e0 = chapter.get_enemies()[0]
	e0._stagger_t = 0.0
	GameState.add_offering(Player.Face.DEVOUT, 100)
	_check(e0._stagger_t == 0.0 and not e0.is_dead(), "祭品越过整百不再定身全场（旧硬控移除）")

	# 镜头横向跟随滚动并被边界夹住。
	var scroll_ok := true
	for frac: float in [0.40, 0.55, 0.68]:
		var probe_x: float = roundf(r0_width * frac)
		player.position = Vector2(probe_x, 120.0)
		player.velocity = Vector2.ZERO
		await get_tree().process_frame
		await get_tree().process_frame
		var expected_cam_x: float = roundf(clampf(player.global_position.x, 240.0, r0_width - 240.0))
		if not _near(chapter._camera.position.x, expected_cam_x, 0.01):
			scroll_ok = false
	var exit_y0: float = float(chapter._room.get("exit_y", 238.0))
	player.position = Vector2(r0_width - 50.0, exit_y0 - 17.0)
	player.velocity = Vector2.ZERO
	await _wait_physics(2)
	await get_tree().process_frame
	_check(scroll_ok, "横向滚动：镜头 x 跟随玩家中段坐标")
	_check(_near(chapter._camera.position.x, r0_width - 240.0, 0.01), "横向滚动：右侧镜头夹在 %.0f-240=%.0f" % [r0_width, r0_width - 240.0])
	_check(player.is_on_floor(), "战斗房 1 出口收尾段可稳定站立")

	# 真实输入跑图：台阶、深坑都靠跳跃/二段跳通过。
	chapter._enter_room(0)
	await _wait_physics(2)
	_freeze(chapter)
	player = chapter._player
	var run0: Dictionary = await _drive_right(chapter, r0_width - 18.0)
	_check(run0["x"] >= r0_width - 30.0, "战斗房 1 真实跑图可达最右侧出口区（x=%.1f / %.0f）" % [run0["x"], r0_width])
	_check(run0["jumps"] >= 1, "战斗房 1 途中需要起跳跨过地形（%d 次）" % run0["jumps"])
	_check(player.hp == 100, "战斗房 1 跑图未坠落受伤")
	chapter._try_exit()
	_check(chapter.room_index == 0 and chapter.current_phase_name() == "combat", "未清场时出口不生效")
	await get_tree().process_frame
	_check(ui.prompt_text() == "", "未清场时不显示出口交互提示")

	_kill_all(chapter)
	_check(chapter.current_phase_name() == "cleared" and GameState.spirit_media == 5, "战斗房 1 清场：进入 cleared 并奖励 5 灵媒")
	_check(player.hp == 100, "清场不会回血")
	await get_tree().process_frame
	_check(ui.prompt_text().contains("进入下一间"), "清场并站在出口内后出现 F 提示")
	await _finish_room_check(chapter, 1, 1000.0)
	var room1_enemies = chapter.get_enemies()
	var melee_count := 0
	var ranged_count := 0
	for enemy in room1_enemies:
		if enemy.ranged:
			ranged_count += 1
		else:
			melee_count += 1
	_check(room1_enemies.size() >= 8 and room1_enemies.size() <= 10 and melee_count >= 2 and ranged_count >= 1, "战斗房 2 生成 8~10 个混合近远程敌人（%d 近战 + %d 远程）" % [melee_count, ranged_count])
	_check(player.position.x < 60.0 and player.hp == 100, "换房后玩家从左端出生、保留生命")
	_check(_near(chapter._camera.position.x, 240.0, 0.01), "换房后镜头回到新房间左边界")

	_freeze(chapter)
	var r1_width: float = chapter.room_width()
	var run1: Dictionary = await _drive_right(chapter, r1_width - 18.0)
	_check(run1["x"] >= r1_width - 30.0, "战斗房 2 真实跑图可达最右侧出口区（x=%.1f / %.0f）" % [run1["x"], r1_width])
	_check(run1["jumps"] >= 1, "战斗房 2 的深坑与台阶都需要起跳（%d 次）" % run1["jumps"])
	_check(player.hp == 100, "战斗房 2 跑图未坠落受伤")
	_kill_all(chapter)
	_check(chapter.current_phase_name() == "cleared" and GameState.spirit_media == 10, "战斗房 2 清场：奖励 5 灵媒（累计 10）")
	await get_tree().process_frame
	await _finish_room_check(chapter, 2, 1000.0)
	var elite_room_enemies = chapter.get_enemies()
	var gold_count := 0
	for enemy in elite_room_enemies:
		if enemy.elite:
			gold_count += 1
	_check(elite_room_enemies.size() >= 8 and elite_room_enemies.size() <= 10 and gold_count == 2, "精英房生成 8~10 个敌人且恰有 2 个精英（共 %d，精英 %d）" % [elite_room_enemies.size(), gold_count])
	_freeze(chapter)
	var r2_width: float = chapter.room_width()
	var run2: Dictionary = await _drive_right(chapter, r2_width - 18.0)
	_check(run2["x"] >= r2_width - 30.0, "精英房真实跑图可达最右侧出口区（x=%.1f / %.0f）" % [run2["x"], r2_width])
	_check(run2["jumps"] >= 1, "精英房地形需要起跳通过（%d 次）" % run2["jumps"])
	_check(player.hp == 100, "精英房跑图未坠落受伤")
	_kill_all(chapter)
	_check(chapter.current_phase_name() == "reward", "精英房清场后直接进入奖励三选一（无 Boss）")
	_check(GameState.spirit_media == 20, "精英房清场奖励 10 灵媒（累计 20）")
	_check(get_tree().paused and GameState.fire_paused, "奖励面板打开时暂停战斗与火力计时")
	_check(ui.mode == "reward" and ui.options.size() == 3 and ui.extra_remaining == 0 and ui.media == 20, "奖励面板给出 3 张卡并读取当前灵媒")
	_check(not chapter._hud.visible, "奖励面板打开时隐藏战斗 HUD，底部提示不被祭品/灵媒读数遮挡")
	var paused_x: float = player.position.x
	Input.action_press("move_right")
	await _wait_physics(12)
	Input.action_release("move_right")
	_check(not player.can_process() and player.position.x == paused_x, "奖励面板暂停时按住右移，玩家也纹丝不动")
	var elite_ids := _option_ids(ui.options)
	var all_real := true
	for id in elite_ids:
		if not ["xiangwu", "fenguang", "xueyong", "qiangpai", "tongtan", "daichang"].has(id):
			all_real = false
	_check(elite_ids.size() == 3 and _unique_count(elite_ids) == 3 and all_real, "首轮池子未耗尽时三选一为 3 个互不相同的真实道具")
	chapter._try_exit()
	_check(chapter.room_index == 2 and chapter.current_phase_name() == "reward", "奖励面板期间 F 不能跳过选择")
	chapter._unhandled_input(_key(KEY_D))
	_check(chapter._reward_selected == 1 and ui.selected == 1, "奖励面板 D 键右移选中项")
	chapter._unhandled_input(_key(KEY_A))
	_check(chapter._reward_selected == 0, "奖励面板 A 键左移选中项")
	var elite_pick: String = ui.options[0]["id"]
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.has_item(elite_pick) and GameState.run_items.size() == 1, "Enter 确认领取精英房道具并写入本局道具栏")
	_check(chapter.current_phase_name() == "cleared" and not get_tree().paused and not GameState.fire_paused and ui.mode == "none", "未请灵时选完即关闭面板并恢复战斗")
	_check(chapter._hud.visible, "关闭奖励面板后恢复战斗 HUD")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(ui.prompt_text().contains("进入下一间"), "精英房选完奖励后出口重新可用")
	chapter._unhandled_input(_key(KEY_F))
	await get_tree().process_frame
	_check(chapter.room_index == 3 and chapter.current_phase_name() == "event", "F 进入事件房（暂替 Boss 的第二次三选一）")
	_check(get_tree().paused and GameState.fire_paused and ui.mode == "event" and ui.choices.size() == 3, "事件房打开 3 选事件面板并暂停")
	_check(not chapter._hud.visible, "事件面板打开时隐藏战斗 HUD，给事件文本与底部操作提示留出完整空间")
	_check(ui.prompt_text() == "", "事件/奖励面板打开时不显示移动提示")
	_check(GameState.spirit_media == 20, "进入事件房时尚未发放事件灵媒")
	chapter._unhandled_input(_key(KEY_D))
	_check(chapter._event_selected == 1 and ui.selected == 1, "事件面板 D 键切换选项")
	chapter._unhandled_input(_key(KEY_A))
	_check(chapter._event_selected == 0, "事件面板 A 键切回")
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.spirit_media == 30, "事件选项一：先获得 10 灵媒（20→30）")
	_check(chapter.current_phase_name() == "reward" and ui.mode == "reward" and get_tree().paused, "事件选项一：打开道具三选一且保持暂停")
	var event_ids := _option_ids(ui.options)
	_check(event_ids.size() == 3 and _unique_count(event_ids) == 3 and not event_ids.has(elite_pick), "事件三选一给出 3 张不同卡并排除已拥有道具")

	# 开坛：10 灵媒重随，余额不足拒绝且不扣费。
	chapter._unhandled_input(_key(KEY_C))
	_check(GameState.spirit_media == 20, "开坛重随消耗 10 灵媒（30→20）")
	var ids_after_reroll1 := _option_ids(ui.options)
	_check(ids_after_reroll1.size() == 3 and _unique_count(ids_after_reroll1) == 3 and not _same_id_set(ids_after_reroll1, event_ids), "开坛后换成另一组 3 张不同卡")
	_check(ui.selected == 0, "开坛后选中项重置为第一张")
	chapter.reward_reroll()
	_check(GameState.spirit_media == 10, "第二次开坛再消耗 10 灵媒（20→10）")
	var ids_after_reroll2 := _option_ids(ui.options)
	_check(ids_after_reroll2.size() == 3 and not _same_id_set(ids_after_reroll2, ids_after_reroll1), "第二次开坛又换了一组")
	# 构造余额不足：把剩余 10 灵媒花光后再开坛，应被拒绝且不改变选项。
	GameState.spend_spirit_media(GameState.spirit_media)
	chapter.reward_reroll()
	_check(GameState.spirit_media == 0 and _same_id_set(_option_ids(ui.options), ids_after_reroll2), "灵媒不足 10 时开坛失败且选项不变")
	_check(ui.toast_text().contains("不足"), "开坛失败给出灵媒不足提示")

	# 请灵：25 灵媒额外再选一次。
	chapter.reward_buy_extra_pick()
	_check(GameState.spirit_media == 0 and chapter._reward_extra_remaining == 0, "灵媒不足 25 时请灵失败")
	GameState.add_spirit_media(40)
	chapter._unhandled_input(_key(KEY_X))
	_check(GameState.spirit_media == 15 and chapter._reward_extra_remaining == 1 and ui.extra_remaining == 1, "请灵消耗 25 灵媒并获得一次额外选择（40→15）")
	chapter._unhandled_input(_key(KEY_X))
	_check(GameState.spirit_media == 15 and chapter._reward_extra_remaining == 1, "同一次奖励不能重复购买请灵")
	var pick_a: String = ui.options[0]["id"]
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.has_item(pick_a) and GameState.run_items.size() == 2, "请灵后第一次确认领取道具")
	_check(chapter.current_phase_name() == "reward" and get_tree().paused and chapter._reward_extra_remaining == 0 and ui.extra_remaining == 0, "请灵余次未用完时保持奖励面板与暂停")
	_check(ui.mode == "reward" and ui.options.size() == 2, "请灵后从剩余卡片中再选")
	_check(not _option_ids(ui.options).has(pick_a) and not _option_ids(ui.options).has(elite_pick), "请灵后的候选不包含已领取/已拥有道具")
	var meta_before_settle: int = GameState.meta_offering
	var total_at_finish: int = GameState.offering_total
	var media_at_finish: int = GameState.spirit_media
	chapter.ui_select(1)
	var pick_b: String = ui.options[1]["id"]
	chapter.ui_confirm()
	_check(GameState.run_items.size() == 3 and GameState.has_item(pick_b) and pick_a != pick_b, "请灵第二次领取成功，本局共 3 件道具")
	_check(chapter.current_phase_name() == "finished" and chapter.finished_kind() == "cleared" and chapter.is_settled(), "事件房领完道具后第一章结算完成")
	_check(get_tree().paused and GameState.fire_paused and ui.mode == "result" and ui.result_kind == "cleared", "章节结算显示 result 面板并暂停")
	_check(ui.result_media == media_at_finish and ui.result_offering == total_at_finish and ui.result_items.size() == 3, "结算面板展示本局灵媒、祭品与 3 件道具")
	_check(GameState.last_run_kind == "cleared" and GameState.last_run_result == "cleared" and GameState.last_run_offering == total_at_finish and GameState.last_run_room == 4, "章节完成记录 cleared、房间数与焚值数")
	_check(GameState.deaths_total == 0, "通关不增加死亡次数")
	_check(GameState.meta_offering == meta_before_settle + total_at_finish, "完成后把本局祭品并入局外祭品")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_check(saved is Dictionary and int(saved.get("meta_offering", -1)) == GameState.meta_offering, "settle_run 写入 save.json 的 meta_offering 正确")
	_check(saved is Dictionary and not saved.has("spirit_media") and not saved.has("run_items") and not saved.has("fire_gauge") and not saved.has("fire_active"), "灵媒/道具/火力只属于本局，不写入存档")
	var meta_before_dup: int = GameState.meta_offering
	chapter._finish_run("cleared")
	chapter._finish_run("died")
	_check(GameState.meta_offering == meta_before_dup and chapter.finished_kind() == "cleared", "已结算后重复调用不会二次入账或改写结局")
	_check(GameState.spirit_media == media_at_finish and GameState.run_items.size() == 3, "结算不清空本局灵媒/道具（供结算面板展示）")
	chapter._unhandled_input(_key(KEY_ESCAPE))
	_check(ui.mode == "none" and not get_tree().paused and not GameState.fire_paused and not GameState.fire_enabled, "结算后 Esc 清理暂停并回到可进大厅状态")
	await _free_chapter(chapter)


# ───────────────────────── 火力全开 ─────────────────────────

func _tick_seconds(seconds: float) -> void:
	var steps: int = int(round(seconds * 60.0))
	for i in steps:
		GameState.tick_fire(1.0 / 60.0)


func _fire_reset() -> void:
	GameState.set_fire_enabled(false)
	GameState.set_fire_enabled(true)


func _test_fire_system() -> void:
	var chapter = await _new_chapter(777)
	var player = chapter._player
	var canvas = chapter._hud.get_child(0)
	_freeze(chapter)
	# 本段先用确定性步进校验衰减曲线，暂停自动 _process，避免与手动 tick_fire 叠加。
	GameState.set_process(false)

	var view: Dictionary = canvas.fire_gauge_view()
	_check(view.has("value") and view.has("active") and view.has("remaining") and view.has("lockout"), "HUD 提供火力槽状态视图")
	_check(view["value"] == 0.0 and view["active"] == false, "HUD 初始火力槽为空且未激活")
	var fire_rect: Rect2 = view["rect"]
	_check(fire_rect.position.x >= 174.0 and fire_rect.end.x <= 294.0 and fire_rect.position.y >= 4.0, "火力槽位于 HUD 安全区、不与生命/偏执面板重叠")
	_check(player._scaled_damage(10.0) == 10, "未开火力时伤害不加成")

	# 保留延迟、慢衰减、快衰减、连续获取刷新计时。
	_fire_reset()
	_check(GameState.add_fire(80.0) and _near(GameState.fire_gauge, 80.0, 0.001) and not GameState.is_fire_active(), "80 点火力仅蓄槽不触发")
	_tick_seconds(2.4)
	_check(_near(GameState.fire_gauge, 80.0, 0.02), "获取后 2.4 秒内不衰减")
	_check(GameState.add_fire(5.0) and _near(GameState.fire_gauge, 85.0, 0.001), "蓄槽期间可继续获取火力（80→85）")
	_tick_seconds(0.2)
	_check(_near(GameState.fire_gauge, 85.0, 0.02), "新获取刷新保留计时（0.2 秒后仍未衰减）")
	_tick_seconds(2.3)
	_check(GameState.fire_gauge <= 85.0 and GameState.fire_gauge > 84.99, "2.5 秒节点之前不提前衰减")
	_tick_seconds(0.25)
	_check(GameState.fire_gauge > 83.2 and GameState.fire_gauge < 84.0, "2.5 秒后进入慢衰减（6/秒）")
	_fire_reset()
	GameState.add_fire(80.0)
	_tick_seconds(2.9)
	_check(_near(GameState.fire_gauge, 80.0 - 6.0 * 0.4, 0.12), "慢衰减速率约 6/秒")
	_tick_seconds(2.3)
	_check(_near(GameState.fire_gauge, 80.0 - 15.0 - 12.0 * 0.2, 0.4), "5 秒后进入快衰减（12/秒）")
	var gauge_before_quick: float = GameState.fire_gauge
	_tick_seconds(0.5)
	_check(_near(gauge_before_quick - GameState.fire_gauge, 6.0, 0.2), "快衰减 0.5 秒下降约 6 点")
	_tick_seconds(12.0)
	_check(GameState.fire_gauge == 0.0 and not GameState.is_fire_active() and GameState.fire_lockout == 0.0, "未满槽火力自然衰减清零，不触发也不封锁")
	_check(GameState.add_fire(10.0), "衰减清零后可重新蓄槽")
	_fire_reset()

	# 满槽触发。
	var triggers_before: int = _fire_triggered_count
	_check(GameState.add_fire(95.0) and not GameState.is_fire_active() and _fire_triggered_count == triggers_before, "蓄槽到 95 仍未触发")
	canvas._on_run_event("请灵已启 · 向右前往出口（F）")
	_check(GameState.add_fire(5.0) and _fire_triggered_count == triggers_before + 1, "从 95 补到 100 触发火力全开并发出一次 fire_triggered")
	_check(GameState.fire_active and GameState.fire_gauge == 100.0 and _near(GameState.fire_time_left, 8.0, 0.001), "满槽：激活并给予 8 秒持续")
	_check(GameState.is_fire_active() and canvas.fire_flash_active(), "HUD 收到火力触发并开始大号提示")
	_check(canvas._banner_timer == 0.0, "火力全开大号提示出现时收起普通横幅，避免两层文字叠加")
	canvas._on_run_event("清场 · 灵媒 +5")
	_check(canvas._banner_timer == 0.0, "火力全开大号提示仍在时，新的清场/请灵横幅不会叠上来")
	var active_view: Dictionary = canvas.fire_gauge_view()
	_check(active_view["active"] == true and _near(float(active_view["remaining"]), 8.0, 0.05), "HUD 火力槽读取激活态与剩余时间")
	_check(_near(GameState.fire_damage_mult(), 1.2, 0.0001) and _near(GameState.fire_cooldown_mult(), 0.5, 0.0001), "火力期间伤害倍率 1.20、技能冷却倍率 0.5")
	_check(player._scaled_damage(10.0) == 12, "火力全开：基础 10 伤害变为 12")
	_check(not GameState.add_fire(5.0) and GameState.fire_gauge == 100.0, "激活期间不再蓄槽")
	GameState.on_skill_effect()
	GameState.on_parry_success()
	_check(GameState.fire_gauge == 100.0, "激活期间技能/弹刀不再叠加蓄槽")
	_reset_player_for_test(player, Player.Face.DEVOUT)
	player._start_skill()
	_check(player._attack_kind == "beam" and _near(player._skill_cd, 2.0, 0.03), "火力全开：原本 4 秒的技能冷却缩短为 2 秒")
	_reset_player_for_test(player, Player.Face.DEVOUT)

	# 真实帧推进、跨房保留、暂停冻结。
	GameState.set_process(true)
	var remaining_before: float = GameState.fire_time_left
	await _wait_physics(8)
	_check(GameState.fire_time_left < remaining_before and GameState.fire_active and _near(GameState.fire_gauge, 100.0, 0.001), "激活后真实时间推进，持续时间递减且槽保持满格")
	var remaining_before_room: float = GameState.fire_time_left
	chapter._enter_room(1)
	_freeze(chapter)
	_check(chapter.room_index == 1 and GameState.fire_active and GameState.fire_time_left > 0.0 and GameState.fire_time_left <= remaining_before_room + 0.0001, "换房后火力全开继续生效且不会被刷新")
	chapter._enter_room(3)
	_check(chapter.current_phase_name() == "event" and get_tree().paused and GameState.fire_paused, "进入事件房时火力计时被暂停")
	var frozen_remaining: float = GameState.fire_time_left
	for i in 6:
		await get_tree().physics_frame
	_check(_near(GameState.fire_time_left, frozen_remaining, 0.000001) and GameState.fire_active, "暂停期间真实帧不消耗火力持续时间")
	GameState.tick_fire(GameState.fire_time_left + 0.05)
	_check(not GameState.fire_active and not GameState.is_fire_active() and GameState.fire_gauge == 0.0 and GameState.fire_time_left == 0.0, "8 秒结束：火力消退、槽值与剩余时间清零")
	_check(_near(GameState.fire_lockout, 3.0, 0.001), "结束后进入 3 秒封锁")
	_check(player._scaled_damage(10.0) == 10, "结束后伤害加成消失")
	get_tree().paused = false
	GameState.set_fire_paused(false)
	_check(not GameState.add_fire(20.0) and GameState.fire_gauge == 0.0, "封锁期间无法蓄槽")
	GameState.tick_fire(1.5)
	_check(not GameState.add_fire(20.0) and _near(GameState.fire_lockout, 1.5, 0.01), "封锁倒计时中仍禁止蓄槽")
	GameState.tick_fire(1.6)
	_check(GameState.fire_lockout == 0.0, "封锁 3 秒后解除")
	_check(GameState.add_fire(20.0) and _near(GameState.fire_gauge, 20.0, 0.001), "封锁解除后恢复蓄槽（20）")

	# 击杀蓄能：首杀 +8，3 秒内连杀每多一杀 +2、上限 +6；超时重置。
	_fire_reset()
	_check(GameState.add_fire(0.0) == false and GameState.fire_gauge == 0.0, "0 或负数不产生火力")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 8.0, 0.001), "击杀 +8")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 18.0, 0.001), "3 秒内第 2 杀 +10（8→18）")
	GameState.on_enemy_killed(Player.Face.DEFIANT)
	_check(_near(GameState.fire_gauge, 30.0, 0.001), "第 3 杀 +12（18→30），正逆面都可蓄火力")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 44.0, 0.001), "第 4 杀 +14（30→44）")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 58.0, 0.001), "第 5 杀仍 +14（连杀加成封顶 +6）")
	GameState.tick_fire(3.1)
	_check(GameState._fire_chain_count == 0 and GameState._fire_chain_t < 0.0, "超过 3 秒连杀窗口重置")
	var gauge_before_kill: float = GameState.fire_gauge
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge - gauge_before_kill, 8.0, 0.05), "连杀断档后回到 +8")
	_fire_reset()
	GameState.on_skill_effect()
	_check(_near(GameState.fire_gauge, 6.0, 0.001), "技能命中 +6 火力")
	GameState.on_parry_success()
	_check(_near(GameState.fire_gauge, 12.0, 0.001), "弹刀/完美格挡成功 +6 火力")

	# 局末重置：本局成长清零，不触碰局外祭品。
	var meta_before: int = GameState.meta_offering
	GameState.grant_item("xiangwu")
	GameState.add_fire(50.0)
	GameState.reset_run()
	_check(GameState.spirit_media == 0 and GameState.run_items.is_empty(), "reset_run 清空灵媒与道具")
	_check(GameState.fire_gauge == 0.0 and not GameState.fire_active and GameState.fire_time_left == 0.0 and GameState.fire_lockout == 0.0, "reset_run 清空火力槽/持续/封锁")
	_check(not GameState.fire_enabled, "reset_run 默认关闭火力，等待新章节开启")
	_check(GameState.meta_offering == meta_before, "reset_run 不触碰局外祭品")
	await _free_chapter(chapter)


# ───────────────────────── 道具效果 ─────────────────────────

func _reset_player_for_test(player, face_value: int = 0) -> void:
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player.face = face_value
	player.facing = 1
	player.state = Player.State.NORMAL
	player.obsession_stacks = 0
	player.hp = player.max_hp
	player._obsession_timer = 0.0
	player._state_timer = 0.0
	player._attack_kind = ""
	player._active_t = 0.0
	player._attack_cd = 0.0
	player._heavy_cd = 0.0
	player._skill_cd = 0.0
	player._dash_cd = 0.0
	player._dash_charges = player._dash_max_charges
	player._switch_cd = 0.0
	player._invuln = 0.0
	player._block_parry_timer = 0.0
	player._parry_timer = 0.0
	player._flash = 0.0
	player._swing_t = 0.0
	player._burst_t = 0.0
	player._hold_time = 0.0
	player._hold_armed = false
	player._hold_consumed = false
	player._hit_ids.clear()
	player._axe_pending = -1.0
	player._beam_pending = -1.0
	player._spin_t = 0.0
	player._clash_lock = 0.0
	player._charging = false
	player._charge_time = 0.0
	player._charge_stage = 0
	player._attack_empowered = false
	player._empowered_light = false
	player._lunge_left = 0.0
	player._recoil_t = 0.0
	player._muzzle_t = 0.0
	player._spin_shock_t = 0.0
	player._trail_points.clear()
	player._trail_ages.clear()
	player._xiangwu_ready = false
	player._xiangwu_pending = false
	player._xueyong_t = 0.0
	player._xueyong_pending = false
	player._light_extras_done = false
	player._fenguang_cd = 0.0
	player._beam_hit_ids.clear()
	player._qiangpai_cd = 0.0
	player._daichang_cd = 0.0


func _stage_target(enemy, pos: Vector2, hp: int = 500) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	enemy.hp = hp
	enemy.max_hp = maxi(hp, 30)
	enemy.dead = false
	enemy.position = pos
	enemy.velocity = Vector2.ZERO
	enemy._stagger_t = 0.0
	enemy._windup = -1.0
	enemy._windup_kind = "melee"
	enemy._strike_t = 0.0
	enemy._strike_done = true
	enemy._attack_cd = 99.0
	enemy._flash_t = 0.0
	enemy.facing = -1


func _bury_targets(enemies: Array) -> void:
	var slot := 0
	for enemy in enemies:
		if enemy != null and is_instance_valid(enemy) and not enemy.is_dead():
			_stage_target(enemy, Vector2(640.0 + float(slot) * 26.0, 223.0), 500)
			slot += 1


func _begin_item(items: Array, face_value: int) -> void:
	GameState.reset_run()
	GameState.set_fire_enabled(true)
	for item_id in items:
		GameState.grant_item(item_id)


func _test_items() -> void:
	var chapter = await _new_chapter(4242)
	var player = chapter._player
	var enemies: Array = chapter.get_enemies()
	_freeze(chapter)
	await _wait_physics(2)

	# ── 香雾：弹刀/完美格挡后，下一次普攻附带一次半径 56、伤害 12 的追加伤害。
	_begin_item(["xiangwu"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[0], Vector2(150.0, 223.0), 500)
	_stage_target(enemies[1], Vector2(70.0, 223.0), 500)
	player._parry_success(player.position + Vector2(0.0, -30.0), "弹刀!")
	_check(player._xiangwu_ready, "香雾：弹刀成功后进入就绪态")
	player._start_light()
	_check(player._xiangwu_pending and not player._xiangwu_ready, "香雾：下一次普攻消耗就绪并挂载追加伤害")
	player._do_axe_light_hit()
	_check(enemies[0].hp == 500 - 12 - 12 and enemies[1].hp == 500 - 12, "香雾：正面目标 12+12=24，身后 56 半径内目标 12")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player._start_light()
	_check(not player._xiangwu_pending, "香雾：追加伤害只属于被标记的那一次普攻")
	player._do_axe_light_hit()
	_check(enemies[0].hp == 500 - 24 - 12 and enemies[1].hp == 500 - 12, "香雾：下一次普攻恢复普通 12 伤害且不再溅射")
	# 重击不消耗普攻附魔。
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[0], Vector2(150.0, 223.0), 500)
	player._parry_success(player.position + Vector2(0.0, -30.0), "弹刀!")
	player._start_heavy(0)
	_check(player._xiangwu_ready and not player._xiangwu_pending, "香雾：重击不消耗就绪态")
	player._do_axe_hit()
	_check(enemies[0].hp == 500 - 20 and player._xiangwu_ready, "香雾：重击仍是普通 20 伤害、就绪保留")

	# ── 分光：杖芒一次穿过至少 2 个敌人时返还技能冷却（内置 3 秒冷却）。
	_begin_item(["fenguang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	_stage_target(enemies[3], Vector2(200.0, 223.0), 500)
	player._start_skill()
	_check(player._attack_kind == "beam" and _near(player._skill_cd, 4.0, 0.001), "分光：未开火力时杖芒冷却 4 秒")
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 40:
		await get_tree().physics_frame
		if player._fenguang_cd > 0.0:
			break
	_check(player._beam_hit_ids.size() == 2 and enemies[2].hp == 482 and enemies[3].hp == 482, "分光：杖芒贯穿 2 个不同敌人各 18 伤害")
	_check(player._skill_cd == 0.0, "分光：一杖穿过 2 人时技能冷却清零")
	_check(player._fenguang_cd > 2.7 and player._fenguang_cd <= 3.0, "分光：内置 3 秒触发冷却")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player._skill_cd = 4.0
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 40:
		await get_tree().physics_frame
		if player._beam_hit_ids.size() == 2:
			break
	_check(enemies[2].hp == 464 and enemies[3].hp == 464, "分光：第二次杖芒同样命中两人")
	_check(player._fenguang_cd > 0.0 and player._skill_cd > 3.0, "分光：内置冷却未好时穿过 2 人不刷新技能冷却")
	# 只命中一人不触发。
	_begin_item(["fenguang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player._start_skill()
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 30:
		await get_tree().physics_frame
		if enemies[2].hp <= 482:
			break
	_check(enemies[2].hp == 482 and player._fenguang_cd == 0.0, "分光：只命中 1 人造成 18 伤害且不进入触发冷却")
	_check(player._skill_cd > 0.0, "分光：只命中 1 人不返还技能冷却")
	await _wait_physics(20)

	# ── 血涌：逆面击杀后 3 秒内下一次逆面普攻附带范围伤害。
	_begin_item(["xueyong"], Player.Face.DEFIANT)
	_reset_player_for_test(player, Player.Face.DEFIANT)
	_bury_targets(enemies)
	_stage_target(enemies[4], Vector2(140.0, 223.0), 1)
	player._start_light()
	_check(player._attack_kind == "blade" and not player._xueyong_pending, "血涌：尚未击杀时逆面普攻没有附加")
	player._scan_blade_light()
	_check(enemies[4].is_dead() and _near(player._xueyong_t, 3.0, 0.01), "血涌：逆面击杀后进入 3 秒血涌窗口")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	_bury_targets(enemies)
	_stage_target(enemies[5], Vector2(135.0, 223.0), 500)
	_stage_target(enemies[6], Vector2(70.0, 223.0), 500)
	player._start_light()
	_check(player._xueyong_pending and player._xueyong_t == 0.0, "血涌：下一次逆面普攻兑现并清空窗口")
	player._scan_blade_light()
	_check(enemies[5].hp == 500 - 7 - 10 and enemies[6].hp == 500 - 10, "血涌：主目标吃 7+10=17，身后 40 半径内目标吃 10")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player._hit_ids.clear()
	player._start_light()
	_check(not player._xueyong_pending, "血涌：附魔只兑现一次")
	player._scan_blade_light()
	_check(enemies[5].hp == 500 - 17 - 7 and enemies[6].hp == 500 - 10, "血涌：下一次逆面普攻恢复普通伤害")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player._xueyong_t = 0.08
	await _wait_physics(10)
	_check(player._xueyong_t == 0.0, "血涌：窗口计时会随时间耗尽")
	player._start_light()
	_check(not player._xueyong_pending, "血涌：超过 3 秒后下一次普攻不再附带")
	player.on_enemy_killed(Player.Face.DEVOUT)
	_check(player._xueyong_t == 0.0, "血涌：只有逆面击杀才刷新窗口")
	await _wait_physics(20)

	# ── 抢拍：拼刀成功不扣血并瞬间刷新技能冷却（内置 3 秒冷却）。
	_begin_item(["qiangpai"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player.state = Player.State.ATTACK
	player._attack_kind = "blade"
	player._clash_lock = 0.0
	player._skill_cd = 4.0
	player.resolve_clash(enemies[2])
	_check(player.hp == 100, "抢拍：拼刀反转伤害，生命不扣")
	_check(_near(player._qiangpai_cd, 3.0, 0.01), "抢拍：触发后进入 3 秒内置冷却")
	_check(_near(player._skill_cd, 0.0, 0.0001), "抢拍：拼刀成功瞬间刷新技能冷却")
	player.state = Player.State.ATTACK
	player._attack_kind = "blade"
	player._clash_lock = 0.0
	player._invuln = 0.0
	player._skill_cd = 4.0
	player.position = Vector2(100.0, 221.0)
	player.velocity = Vector2.ZERO
	player.resolve_clash(enemies[2])
	_check(player.hp == 96 and _near(player._skill_cd, 4.0, 0.0001) and player._qiangpai_cd > 2.0, "抢拍：内置冷却中拼刀仍然自损 4 且不刷新技能冷却")
	_begin_item([], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player.state = Player.State.ATTACK
	player._attack_kind = "blade"
	player._clash_lock = 0.0
	player._skill_cd = 4.0
	player.resolve_clash(enemies[2])
	_check(player.hp == 96 and _near(player._skill_cd, 4.0, 0.0001), "对照：没有抢拍时拼刀自损 4 且不刷新技能冷却")

	# ── 代偿：偏执满 3 层时抵消一次受伤（-2 层，内置 4 秒冷却）；对削韧伤害同样生效。
	_begin_item(["daichang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player._take_full_hit(20, 1, enemies[2].position)
	_check(player.hp == 80, "代偿对照：不满 3 层时照常吃满 20 伤害")
	_reset_player_for_test(player, Player.Face.DEVOUT)
	player.hp = 80
	player.obsession_stacks = 3
	player._take_full_hit(20, 1, enemies[2].position)
	_check(player.hp == 80 and player.obsession_stacks == 1, "代偿：3 层时抵消整次 20 伤害，偏执 3→1")
	_check(_near(player._daichang_cd, 4.0, 0.01) and player.state == Player.State.NORMAL and player._invuln >= 0.3, "代偿：触发后 4 秒冷却、不受击硬直并附带短暂无敌")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.hp = 80
	player.obsession_stacks = 3
	player._take_full_hit(20, 1, enemies[2].position)
	_check(player.hp == 55 and player.obsession_stacks == 3, "代偿：4 秒冷却中照常受伤（20×1.24=25）且不消耗层数")
	player._daichang_cd = 0.0
	player._invuln = 0.0
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player.hp = 80
	player.obsession_stacks = 3
	player._apply_damage(5)
	_check(player.hp == 80 and player.obsession_stacks == 1 and player._daichang_cd > 3.9, "代偿：对削韧/拼刀等其他扣血也生效")

	# ── 同坛：换面内爆范围 +40%，换面本身不再给祭品（命中敌人仍按常规 +1）。
	_begin_item(["tongtan"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player.obsession_stacks = 2
	player._switch_face()
	_check(player.face == Player.Face.DEFIANT and _near(player._burst_radius, 64.4, 0.001), "同坛：换面后内爆半径 46×1.4=64.4")
	_check(enemies[2].hp == 500 - 18, "同坛：扩大后的内爆命中原本 46 半径外的目标（18）")
	_check(GameState.offering_total == 1 and GameState.offering_defiant == 1, "同坛：换面不再奖励祭品，仅保留命中敌人的常规 +1")
	_begin_item([], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, 223.0), 500)
	player.obsession_stacks = 2
	player._switch_face()
	_check(_near(player._burst_radius, 46.0, 0.001) and enemies[2].hp == 500, "对照：无同坛半径仍 46，打不到 50px 外目标")
	_check(GameState.offering_total == 4 and GameState.offering_defiant == 4, "对照：无同坛换面正常奖励 2+层数=4 祭品")
	await _free_chapter(chapter)


# ───────────────────────── 坠落 / 死亡 / 中途离开 ─────────────────────────

func _test_falls_and_settlement() -> void:
	var chapter = await _new_chapter(55)
	_freeze(chapter)
	var player = chapter._player
	var canvas = chapter._hud.get_child(0)
	_check(player.position.x < 60.0 and player.hp == 100, "坠落测试从起点开始")
	var pit_x := _find_first_pit_x(chapter)
	_check(pit_x > 0.0, "坠落测试：随机房间包含真实深坑（x=%.1f）" % pit_x)
	player.position = Vector2(pit_x, 200.0)
	player.velocity = Vector2.ZERO
	for i in 100:
		await get_tree().physics_frame
		if player.hp < 100:
			break
	_check(player.hp == 90, "跌入深坑扣 10 生命")
	_check(player.position.x < 100.0 and player.is_on_floor(), "坠落存活后被拉回最近的安全地面")
	_check(player._invuln > 0.0 and chapter.current_phase_name() == "combat", "坠落拉回附带短暂无敌且战斗继续")
	await _wait_physics(2)
	_check(canvas.hp_lag_ratio() >= 0.0, "坠落扣血后 HUD 仍正常工作")
	player.hp = 5
	player.position = Vector2(pit_x, 200.0)
	player.velocity = Vector2.ZERO
	for i in 120:
		await get_tree().physics_frame
		if chapter.current_phase_name() == "finished":
			break
	_check(player.is_dead() and chapter.current_phase_name() == "finished" and chapter.finished_kind() == "died", "坠落致死后进入死亡结算")
	_check(chapter.is_settled() and get_tree().paused and GameState.last_run_kind == "died" and chapter._ui.mode == "result" and chapter._ui.result_kind == "died", "死亡结算已入账、暂停并显示 result 面板")
	chapter._go_hub()
	_check(not get_tree().paused and chapter._ui.mode == "none" and not GameState.fire_enabled, "死亡结算后清理暂停")
	await _free_chapter(chapter)

	# 战斗死亡结算：灵媒/道具只展示不入账。
	var death_chapter = await _new_chapter(99)
	var death_canvas = death_chapter._hud.get_child(0)
	_freeze(death_chapter)
	var death_player = death_chapter._player
	death_canvas.show_bots_chip = true
	GameState.add_offering(Player.Face.DEVOUT, 23)
	GameState.add_spirit_media(7)
	_check(GameState.grant_item("xiangwu") and GameState.grant_item("fenguang"), "死亡测试预置两件局内道具")
	death_player.hp = 5
	death_player._invuln = 0.0
	var meta_before_death: int = GameState.meta_offering
	var deaths_before_death: int = GameState.deaths_total
	death_player._apply_damage(10)
	_check(death_player.is_dead() and death_chapter.current_phase_name() == "finished" and death_chapter.finished_kind() == "died", "生命归零触发死亡结算")
	_check(get_tree().paused and GameState.fire_paused and death_chapter.is_settled(), "死亡面板打开时暂停并标记已入账")
	_check(GameState.deaths_total == deaths_before_death + 1 and GameState.last_run_result == "died" and GameState.last_run_room == 1, "死亡累计次数 +1 并记录到达房间与 died 结果")
	_check(GameState.last_run_kind == "died" and GameState.last_run_offering == 23 and GameState.offering_total == 23, "死亡记录本局祭品总数 23")
	_check(GameState.meta_offering == meta_before_death + 23, "死亡后祭品 23 已并入局外")
	var death_ui = death_chapter._ui
	_check(death_ui.mode == "result" and death_ui.result_kind == "died" and death_ui.result_offering == 23, "死亡结算面板展示祭品 23")
	_check(death_ui.result_media == 7 and death_ui.result_items.size() == 2, "死亡结算仍展示本局灵媒与道具")
	var death_saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_check(death_saved is Dictionary and int(death_saved.get("meta_offering", -1)) == GameState.meta_offering and int(death_saved.get("deaths_total", -1)) == GameState.deaths_total and str(death_saved.get("last_run_result", "")) == "died", "死亡结算写入 meta_offering、deaths_total 与 last_run_result")
	_check(death_saved is Dictionary and not death_saved.has("spirit_media") and not death_saved.has("run_items") and not death_saved.has("fire_gauge"), "死亡结算不把灵媒/道具/火力写入存档")
	var meta_after_death: int = GameState.meta_offering
	death_chapter._finish_run("cleared")
	_check(GameState.meta_offering == meta_after_death and death_chapter.finished_kind() == "died", "死亡后重复结算被防重入拦截")
	_check(death_canvas.spirit_media_text() == "灵媒 × 7", "HUD 灵媒计数随本局累积更新")
	death_chapter._unhandled_input(_key(KEY_ESCAPE))
	_check(death_ui.mode == "none" and not get_tree().paused and not GameState.fire_enabled, "死亡后 Esc 清理状态返回大厅流程")
	await _free_chapter(death_chapter)

	# 中途离开：已获得的祭品仍入账。
	var left_chapter = await _new_chapter(101)
	_freeze(left_chapter)
	GameState.add_offering(Player.Face.DEFIANT, 17)
	GameState.add_spirit_media(4)
	var meta_before_left: int = GameState.meta_offering
	left_chapter._abandon_run()
	_check(left_chapter.current_phase_name() == "finished" and left_chapter.finished_kind() == "left" and left_chapter._ui.result_kind == "left", "战斗中途 Esc 走中途离开结算并显示面板")
	_check(GameState.meta_offering == meta_before_left + 17 and GameState.last_run_kind == "left", "中途离开把已有 17 祭品并入局外")
	left_chapter._go_hub()
	_check(left_chapter._ui.mode == "none" and not get_tree().paused, "离开结算后清理模态与暂停")
	await _free_chapter(left_chapter)


func _run() -> void:
	_release_inputs()
	_backup_save()
	EventBus.fire_triggered.connect(_on_fire_triggered)
	await _test_chapter_flow()
	await _test_fire_system()
	await _test_items()
	await _test_falls_and_settlement()
	var rooms: Array = ChapterData.ROOMS
	_check(rooms.size() == 4, "第一章共 4 间房")
	var expected_counts := [7, 9, 9, 0]
	var expected_widths := [1120.0, 1200.0, 1152.0, 800.0]
	var data_ok := true
	for i in rooms.size():
		var room: Dictionary = rooms[i]
		if float(room["width"]) != expected_widths[i] or int(room.get("enemies", []).size()) != expected_counts[i]:
			data_ok = false
		if i < 3:
			var solids: Array = room.get("solids", [])
			var has_raised := false
			for s in solids:
				var r: Rect2 = s
				if r.position.y < 238.0:
					has_raised = true
			if not has_raised or solids.size() < 5:
				data_ok = false
	_check(data_ok, "章节数据：3 间战斗房各有高台/台阶与滚动宽度，事件房无敌人")
	_check(str(rooms[0].get("kind", "")) == "combat" and str(rooms[2].get("reward", "")) == "item" and str(rooms[3].get("kind", "")) == "event", "房间类型：战斗→战斗→精英奖励→事件")
	var event_data: Dictionary = ChapterData.EVENT
	_check(event_data.get("choices", []).size() == 3, "事件数据包含 3 个分支")
	EventBus.fire_triggered.disconnect(_on_fire_triggered)
	_release_inputs()
	_restore_meta()
	print("")
	if _failures.is_empty():
		print("CHAPTER_TEST_OK  (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		print("CHAPTER_TEST_FAILED  (%d checks, %d failed)" % [_checks, _failures.size()])
		for label in _failures:
			print("  - ", label)
		get_tree().quit(1)
