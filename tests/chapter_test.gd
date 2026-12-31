extends Node
## 第一章（无缝 2D 大地图 + 竖井立体探索 + v0.4 局内成长）专项回归：
## 覆盖：2D 镜头跟随/边界夹紧/下探微移、单张 2880×960 无缝大图探索、竖井攀爬与薄板下穿、
## 晦龛诅咒遗物、支路静堂无名供台（一次耗尽）、仅诛灭双精英解锁终门与三选一（开坛/请灵）、
## 动态坠落判定、火力全开系统与 6 件常规道具。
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


func _step_frames(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame
		await get_tree().process_frame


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
	await _wait_physics(3)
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


func _park_enemies(chapter: Node) -> void:
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.set_ai_frozen(true)
			enemy.velocity = Vector2.ZERO
			enemy.global_position = Vector2(-3600.0, -3600.0)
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


func _kill_elites_only(chapter: Node) -> int:
	var killed := 0
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy) and not enemy.is_dead() and enemy.elite:
			enemy.take_damage(9999, 1, 0.0, Player.Face.DEVOUT)
			killed += 1
	return killed


func _find_abyss_pit_info(chapter: Node) -> Dictionary:
	var floor_top_y: float = chapter.room_height() - ChapterGen.FLOOR_THICKNESS
	var bottom_solids: Array[Rect2] = []
	for s_v in chapter._room.get("solids", []):
		var r: Rect2 = s_v
		if absf(r.position.y - floor_top_y) <= 1.0 and absf(r.size.y - ChapterGen.FLOOR_THICKNESS) <= 1.0:
			bottom_solids.append(r)
	bottom_solids.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	for i in range(bottom_solids.size() - 1):
		var a := bottom_solids[i]
		var b := bottom_solids[i + 1]
		var gap := b.position.x - a.end.x
		if gap < 32.0 or gap > ChapterGen.MAX_SAFE_GAP_WIDTH + 1.0:
			continue
		var probe := Rect2(a.end.x + 2.0, floor_top_y - 24.0, gap - 4.0, ChapterGen.FLOOR_THICKNESS + 32.0)
		var blocked := false
		for s_v in chapter._room.get("solids", []):
			var r: Rect2 = s_v
			if r.intersects(probe):
				blocked = true
				break
		if not blocked:
			return {
				"pit_x": (a.end.x + b.position.x) * 0.5,
				"ledge_x": maxf(a.position.x + 36.0, a.end.x - 64.0),
				"floor_y": a.position.y,
			}
	return {}


# ───────────────────────── 无缝 2D 大图与 2D 镜头流程测试 ─────────────────────────

func _test_chapter_flow() -> void:
	var chapter = await _new_chapter(20261225)
	var player: Player = chapter._player
	var cam: GameCamera = chapter._camera
	var canvas = chapter._hud.get_child(0)
	var ui = chapter._ui

	var map_w: float = chapter.room_width()
	var map_h: float = chapter.room_height()
	var cells: Array = chapter._room.get("cells", [])
	var enemies: Array = chapter.get_enemies()
	var elite_count := 0
	var normal_count := 0
	var melee_count := 0
	var ranged_count := 0
	for enemy in enemies:
		if enemy.elite:
			elite_count += 1
		else:
			normal_count += 1
		if enemy.ranged:
			ranged_count += 1
		else:
			melee_count += 1

	_check(chapter._rooms.size() == 1 and chapter.room_index == 0 and chapter.current_phase_name() == "combat", "第一章加载为单张无缝连通 2D 大图（rooms.size() == 1）")
	_check(_near(map_w, 2880.0, 0.1) and _near(map_h, 960.0, 0.1), "大地图尺寸为 2880×960（6×4 宏观网格）")
	_check(cells.size() >= 14 and cells.size() <= 18, "宏观网格生成 14~18 个连通房间格（实际 %d）" % cells.size())
	_check(elite_count == 2 and normal_count >= 22 and normal_count <= 32 and melee_count >= 6 and ranged_count >= 4, "全图分布 2 名精英 + 22~32 只混合近远程普通怪（精英 %d，普通 %d）" % [elite_count, normal_count])
	_check(chapter._platforms.size() >= 15 and chapter._ladders.size() >= 6, "实例化多层单向薄平台（%d）与高差竖井/高阁梯道（%d）" % [chapter._platforms.size(), chapter._ladders.size()])
	_check(chapter._shrines.size() >= 1 and chapter._shrines.size() <= 2, "生成 1~2 座诅咒遗物晦龛（实际 %d）" % chapter._shrines.size())
	_check(_near(chapter.fall_limit_y(), map_h + 80.0, 0.1), "动态坠落判定高度适配 room_height + 80（%.0f）" % chapter.fall_limit_y())
	_check(GameState.fire_enabled and GameState.spirit_media == 0 and GameState.run_items.is_empty(), "进章后开启火力并重置本局灵媒/道具")
	_check(player.is_on_floor() and player.hp == 100, "玩家在起点前厅安全落地、满血")
	_check(canvas.show_bots_chip == false and canvas.spirit_media_text() == "灵媒 × 0", "章节 HUD 隐藏假人提示条并显示灵媒计数")
	_check(chapter.is_bgm_playing() and chapter.is_bgm_looping(), "第一章加载并自动循环播放专属背景音乐")
	chapter._process(0.6)
	_check(_near(chapter.bgm_linear_volume(), chapter.BGM_TARGET_LINEAR, 0.001) and chapter.BGM_TARGET_LINEAR <= 0.35, "第一章背景音乐渐入至偏轻基准音量（%.2f）" % chapter.bgm_linear_volume())

	# 旧的满百献祭硬控在第一章已停用
	_freeze(chapter)
	var e0 = enemies[0]
	e0._stagger_t = 0.0
	GameState.add_offering(Player.Face.DEVOUT, 100)
	_check(e0._stagger_t == 0.0 and not e0.is_dead(), "祭品越过整百不再定身全场")

	# ── 2D 镜头测试：防眩晕平台吸附 Y 锁定、宽擂台水平死区、四边夹紧、整像素迟滞防抖、下键微探 ──
	_park_enemies(chapter)
	_check(_near(cam.position.x, 240.0, 0.01), "镜头初始 X 夹在左边界 240")
	var start_expected_y := roundf(clampf(player.global_position.y, 135.0, map_h - 135.0))
	_check(_near(cam.position.y, start_expected_y, 1.0), "镜头初始 Y 跟随起点所在层（%.0f），解除 135 焊死" % cam.position.y)

	# 跨层落稳到另一高度地面（如无名供台静堂）时，镜头 X/Y 柔和收敛且全程严格整像素
	var probe_altar: Vector2 = chapter._room["altar_pos"]
	player.reset_for_room(Vector2(probe_altar.x, probe_altar.y - 17.0), 0.0)
	await _step_frames(3)
	var pixel_snapped_always := true
	for i in 54:
		cam.step_follow(1.0 / 60.0)
		if not _near(cam.position.x, roundf(cam.position.x), 0.0001) or not _near(cam.position.y, roundf(cam.position.y), 0.0001):
			pixel_snapped_always = false
	var target_goal_x := clampf(probe_altar.x, 240.0, map_w - 240.0)
	var target_goal_y := clampf(probe_altar.y - 17.0, 135.0, map_h - 135.0)
	_check(pixel_snapped_always, "2D 镜头平滑过渡全程严格保持整像素取整（无亚像素抖动）")
	_check(absf(cam.position.x - target_goal_x) <= GameCamera.DEADZONE_X + 2.0 and absf(cam.position.y - target_goal_y) <= GameCamera.DEADZONE_Y + 2.0, "跨层落稳后 2D 镜头柔和收敛至目标死区内（cam=%s）" % str(cam.position))

	# 防眩晕专项 A：小范围格斗拉扯（±22px < DEADZONE_X 26px）镜头 X 轴完全静止如擂台
	var start_pos: Vector2 = chapter._room.get("start", Vector2(84.0, 431.0))
	var arena_probe := Vector2(300.0, start_pos.y)
	player.reset_for_room(arena_probe, 0.0)
	await _step_frames(3)
	cam.snap_to_follow()
	var locked_arena_x := cam.position.x
	var arena_x_steady := true
	for shift_x: float in [18.0, -22.0, 24.0, -16.0]:
		player.position = Vector2(300.0 + shift_x, start_pos.y)
		for _k in 8:
			cam.step_follow(1.0 / 60.0)
			if not _near(cam.position.x, locked_arena_x, 0.01):
				arena_x_steady = false
	_check(arena_x_steady, "防眩晕宽水平死区：原地 ±24px 左右拉扯时镜头 X 轴完全静止不晃眼")

	# 防眩晕专项 B：平地完整满跳期间镜头 Y 轴零上下颠簸，且四角 HUD 保持稳固视觉锚点
	player.reset_for_room(arena_probe, 0.0)
	await _step_frames(4)
	cam.snap_to_follow()
	var locked_floor_cam_y := cam.position.y
	var max_jump_apex := 0.0
	var max_cam_y_drift := 0.0
	var max_hud_jump_bounce := 0.0
	Input.action_press("jump")
	for f in 52:
		if f == 24:
			Input.action_release("jump")
		await _step_frames(1)
		max_jump_apex = maxf(max_jump_apex, arena_probe.y - player.position.y)
		max_cam_y_drift = maxf(max_cam_y_drift, absf(cam.position.y - locked_floor_cam_y))
		max_hud_jump_bounce = maxf(max_hud_jump_bounce, absf(float(canvas.ui_offsets()["vitals"].y)))
		if f > 6 and player.is_on_floor():
			break
	Input.action_release("jump")
	_check(max_jump_apex >= 46.0 and max_cam_y_drift == 0.0, "防眩晕平台吸附 Y 锁定：平地满跳（净高 %.1fpx）期间镜头 Y 轴 0 像素颠簸" % max_jump_apex)
	_check(canvas.steady_scroll_mode and max_hud_jump_bounce == 0.0, "防眩晕稳固 HUD 锚点：2D 大地图平地跳跃时血条面板不再上下弹跳")

	# 左上与右下四角边界夹紧
	player.position = Vector2(30.0, 40.0)
	cam.snap_to_follow()
	_check(_near(cam.position.x, 240.0, 0.01) and _near(cam.position.y, 135.0, 0.01), "2D 镜头左上角夹紧在 (240, 135)")
	player.position = Vector2(map_w - 20.0, map_h - 20.0)
	cam.snap_to_follow()
	_check(_near(cam.position.x, map_w - 240.0, 0.01) and _near(cam.position.y, map_h - 135.0, 0.01), "2D 镜头右下角夹紧在 (%.0f, %.0f)" % [map_w - 240.0, map_h - 135.0])

	# 地面静止按住下键微探 36~48px，松手平滑回弹
	player.reset_for_room(start_pos, 0.0)
	await _step_frames(4)
	cam.snap_to_follow()
	var base_cam_y := cam.position.y
	Input.action_press("move_down")
	for i in 52:
		cam.step_follow(1.0 / 60.0)
	var peek_delta := cam.position.y - base_cam_y
	_check(peek_delta >= 36.0 and peek_delta <= 48.0, "地面静止按住下键镜头向下微探 36~48px（实测 +%.1fpx）" % peek_delta)
	Input.action_release("move_down")
	for i in 48:
		cam.step_follow(1.0 / 60.0)
	_check(_near(cam.position.y, base_cam_y, 1.0) and _near(cam.peek_offset_y(), 0.0, 0.5), "松开下键后镜头微探平滑回弹归零")

	# 默认参数 room_height=270.0 向后兼容校验
	cam.follow_target(player, 960.0)
	_check(_near(cam.position.y, 135.0, 0.01), "follow_target 省略 room_height 时默认锁在单屏 135（灰盒兼容）")
	cam.follow_target(player, map_w, map_h)

	# ── 竖井真实攀爬与单向薄板下穿校验 ──
	var test_ladder: Dictionary = chapter._room["ladders"][0]
	var lx := float(test_ladder["x"])
	var ltop := float(test_ladder["top_y"])
	var lbot := float(test_ladder["bottom_y"])
	var climb_max_frames := int(ceil((lbot - ltop) / Player.LADDER_CLIMB_SPEED * 60.0)) + 30
	player.reset_for_room(Vector2(lx, lbot - 17.0), 0.0)
	await _step_frames(4)
	Input.action_press("move_up")
	var reached_top := false
	for i in climb_max_frames:
		await _step_frames(1)
		if player.is_on_floor() and absf((player.position.y + 17.0) - ltop) <= 2.5:
			reached_top = true
			break
	Input.action_release("move_up")
	_check(reached_top, "竖井铁梯可顺畅从底端爬上顶端齐平薄平台（y=%.0f→%.0f，上限 %d 帧）" % [lbot, ltop, climb_max_frames])

	# 从该薄平台按 ↓+跳 下穿回到底部承接面
	Input.action_press("move_down")
	Input.action_press("jump")
	await _step_frames(2)
	Input.action_release("jump")
	Input.action_release("move_down")
	var dropped_below := false
	for i in 60:
		await _step_frames(1)
		if player.position.y + 17.0 > ltop + 18.0 and player.is_on_floor():
			dropped_below = true
			break
	_check(dropped_below and player.hp == 100, "单向薄平台按 ↓+跳 顺畅下穿并安全落在下层承接面上")

	# ── 终门未杀精英前紧锁检查 ──
	var exit_pos: Vector2 = chapter._room["exit_pos"]
	player.reset_for_room(Vector2(exit_pos.x, exit_pos.y - 17.0), 0.0)
	cam.snap_to_follow()
	await _step_frames(3)
	_check(not chapter.is_exit_unlocked() and not chapter._backdrop.exit_open(), "精英存活时终门处于紧闭锁定态")
	_check(ui.prompt_text().contains("终门紧锁"), "靠近紧锁终门时显示明确状态提示（%s）" % ui.prompt_text())
	chapter._unhandled_input(_key(KEY_F))
	await get_tree().process_frame
	_check(chapter.current_phase_name() == "combat" and ui.toast_text().contains("终门紧锁"), "未诛灭精英时按 F 不可通关并弹出提示")

	# ── 晦龛（Cursed Shrine）交互测试 ──
	var shrine0: Dictionary = chapter._shrines[0]
	var expected_curse_id := str(shrine0["item_id"])
	player.reset_for_room(Vector2(float(shrine0["x"]), float(shrine0["surface_y"]) - 17.0), 0.0)
	await _step_frames(3)
	_check(ui.prompt_text().contains("端详晦龛"), "靠近支路死胡同晦龛显示 F · 端详晦龛")
	chapter._unhandled_input(_key(KEY_F))
	_check(chapter.current_phase_name() == "curse" and get_tree().paused and ui.mode == "curse", "按 F 打开晦龛诅咒遗物弹窗并暂停")
	chapter._process(0.4)
	_check(_near(chapter.bgm_linear_volume(), chapter.BGM_MODAL_LINEAR, 0.001) and chapter.is_bgm_playing(), "章节弹窗暂停期间背景音乐保持播放并柔和压低（%.2f）" % chapter.bgm_linear_volume())
	# 先选第二项「离开」，遗物不入栏且晦龛仍可再次端详
	chapter.ui_select(1)
	chapter.ui_confirm()
	_check(chapter.current_phase_name() == "combat" and not GameState.has_item(expected_curse_id) and not bool(chapter._shrines[0]["taken"]), "晦龛选「离开」不拾取遗物且保留石座可再次交互")
	chapter._process(0.4)
	_check(_near(chapter.bgm_linear_volume(), chapter.BGM_TARGET_LINEAR, 0.001), "关闭章节弹窗回到探索后背景音乐平滑恢复基准音量")
	# 再次打开选第一项「收下」
	chapter._unhandled_input(_key(KEY_F))
	chapter.ui_select(0)
	chapter.ui_confirm()
	_check(GameState.has_item(expected_curse_id) and bool(chapter._shrines[0]["taken"]) and not get_tree().paused, "晦龛选「收下」获得诅咒遗物并标记已取走")

	# ── 支路静堂无名供台（Event Altar）交互 + 开坛/请灵测试 ──
	var altar_pos: Vector2 = chapter._room["altar_pos"]
	player.reset_for_room(Vector2(altar_pos.x, altar_pos.y - 17.0), 0.0)
	await _step_frames(3)
	_check(ui.prompt_text().contains("无名供台"), "靠近静堂供台显示 F · 参拜无名供台")
	chapter._unhandled_input(_key(KEY_F))
	_check(chapter.current_phase_name() == "event" and get_tree().paused and GameState.fire_paused and ui.mode == "event" and ui.choices.size() == 3, "按 F 打开无名供台 3 选事件弹窗并暂停战斗/火力")
	_check(not chapter._hud.visible and ui.prompt_text() == "", "事件面板打开时隐藏战斗 HUD 与移动提示")
	chapter._unhandled_input(_key(KEY_D))
	_check(chapter._event_selected == 1 and ui.selected == 1, "事件面板 D 键切换选项")
	chapter._unhandled_input(_key(KEY_A))
	_check(chapter._event_selected == 0, "事件面板 A 键切回第一项")
	# 选择第一项「请下供品」：+10 灵媒并转入一次道具三选一
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.spirit_media == 10 and chapter.current_phase_name() == "reward" and ui.mode == "reward", "供台选项一：先得 10 灵媒并进入道具三选一")
	var initial_event_ids := _option_ids(ui.options)
	_check(initial_event_ids.size() == 3 and _unique_count(initial_event_ids) == 3, "三选一给出 3 张互不相同卡片")

	# 开坛重随（10 灵媒）与余额不足校验
	chapter._unhandled_input(_key(KEY_C))
	var rerolled_ids := _option_ids(ui.options)
	_check(GameState.spirit_media == 0 and not _same_id_set(rerolled_ids, initial_event_ids), "开坛重随消耗 10 灵媒并换一组 3 张卡")
	chapter.reward_reroll()
	_check(GameState.spirit_media == 0 and _same_id_set(_option_ids(ui.options), rerolled_ids) and ui.toast_text().contains("不足"), "灵媒不足 10 时开坛拒绝且卡片不变")

	# 请灵额外再选一次（25 灵媒）
	chapter.reward_buy_extra_pick()
	_check(chapter._reward_extra_remaining == 0, "灵媒不足 25 时请灵失败")
	GameState.add_spirit_media(30)
	chapter._unhandled_input(_key(KEY_X))
	_check(GameState.spirit_media == 5 and chapter._reward_extra_remaining == 1, "请灵消耗 25 灵媒并获得 1 次额外选择（30→5）")
	chapter._unhandled_input(_key(KEY_X))
	_check(GameState.spirit_media == 5 and chapter._reward_extra_remaining == 1, "同轮奖励不可重复购买请灵")
	var altar_pick_a: String = ui.options[0]["id"]
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.has_item(altar_pick_a) and chapter.current_phase_name() == "reward" and ui.options.size() == 2, "请灵首抽后保持面板从剩余 2 张卡中再选")
	var altar_pick_b: String = ui.options[0]["id"]
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.has_item(altar_pick_b) and altar_pick_a != altar_pick_b, "请灵次抽完成，两件常规道具均已入栏")
	_check(chapter.current_phase_name() == "combat" and not get_tree().paused and chapter._hud.visible, "无缝大图下供台奖励领完后回到地图继续自由探索（不提前强退整局）")
	_check(chapter.is_altar_used() and chapter._backdrop.altar_used(), "无名供台交互一次后标记已耗尽")
	await _step_frames(2)
	_check(ui.prompt_text() == "", "已耗尽的供台不再显示参拜提示")
	chapter._unhandled_input(_key(KEY_F))
	_check(chapter.current_phase_name() == "combat", "已耗尽的供台再次按 F 不会重复触发")

	# ── 仅击杀全部精英怪（无需清光全图普通怪）：自动弹 3 选 1 并解锁终门 ──
	var alive_normals_before: int = int(chapter._alive_count()) - 2
	var elites_killed: int = _kill_elites_only(chapter)
	_check(elites_killed == 2 and chapter._alive_count() == alive_normals_before and alive_normals_before >= 20, "仅诛灭 2 名精英怪，场上仍保留 %d 只普通怪无需全清" % chapter._alive_count())
	_check(chapter.current_phase_name() == "reward" and get_tree().paused and ui.mode == "reward", "双精英全灭瞬间自动弹出 3 选 1 奖励弹窗")
	_check(GameState.spirit_media == 15, "诛灭精英发放 +10 灵媒（5→15）")
	_check(chapter.is_exit_unlocked() and chapter._backdrop.exit_open(), "双精英全灭后终门立即开启")

	# 暂停期间玩家纹丝不动
	var paused_x: float = player.position.x
	Input.action_press("move_right")
	await _wait_physics(10)
	Input.action_release("move_right")
	_check(not player.can_process() and _near(player.position.x, paused_x, 0.001), "奖励弹窗暂停期间输入移动无效")

	var elite_pick: String = ui.options[0]["id"]
	_check(not _option_ids(ui.options).has(altar_pick_a) and not _option_ids(ui.options).has(altar_pick_b), "精英三选一自动排除已拥有的两件常规道具")
	chapter._unhandled_input(_key(KEY_ENTER))
	_check(GameState.has_item(elite_pick) and chapter.current_phase_name() == "combat" and not get_tree().paused, "领完精英奖励关闭弹窗恢复自由探索")

	# 再击杀普通怪不会二次弹出精英奖励
	for enemy in chapter.get_enemies():
		if is_instance_valid(enemy) and not enemy.is_dead():
			enemy.take_damage(9999, 1, 0.0, Player.Face.DEVOUT)
			break
	_check(chapter.current_phase_name() == "combat", "精英奖励一局仅触发一次，后续击杀普通怪不再重复弹窗")

	# ── 前往已开启的 exit_pos 按 F 通关结算 ──
	player.reset_for_room(Vector2(exit_pos.x, exit_pos.y - 17.0), 0.0)
	await _step_frames(3)
	_check(ui.prompt_text().contains("迈入终门"), "靠近已开启终门显示 F · 迈入终门（完成本章）")
	var meta_before_settle: int = GameState.meta_offering
	var total_at_finish: int = GameState.offering_total
	var media_at_finish: int = GameState.spirit_media
	chapter._unhandled_input(_key(KEY_F))
	_check(chapter.current_phase_name() == "finished" and chapter.finished_kind() == "cleared" and chapter.is_settled(), "在 exit_pos 按 F 通关第一章并进入结算")
	chapter._process(0.4)
	_check(_near(chapter.bgm_linear_volume(), chapter.BGM_FINISHED_LINEAR, 0.001), "章节结算面板打开时背景音乐进一步柔和收敛（%.2f）" % chapter.bgm_linear_volume())
	_check(get_tree().paused and GameState.fire_paused and ui.mode == "result" and ui.result_kind == "cleared", "章节结算显示 result 面板并暂停")
	_check(ui.result_media == media_at_finish and ui.result_offering == total_at_finish and ui.result_items.size() == 4, "结算面板展示本局灵媒、祭品与全部 4 件局内遗物/道具")
	_check(GameState.last_run_kind == "cleared" and GameState.last_run_result == "cleared" and GameState.last_run_offering == total_at_finish and GameState.last_run_room == 4, "通关记录 cleared 与阶段数")
	_check(GameState.deaths_total == 0 and GameState.meta_offering == meta_before_settle + total_at_finish, "通关不增死亡次数并将本局祭品并入局外账本")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	_check(saved is Dictionary and int(saved.get("meta_offering", -1)) == GameState.meta_offering, "settle_run 写入 save.json 的 meta_offering 正确")
	_check(saved is Dictionary and not saved.has("spirit_media") and not saved.has("run_items") and not saved.has("fire_gauge"), "局内灵媒/道具/火力不写入存档")

	var meta_before_dup: int = GameState.meta_offering
	chapter._finish_run("cleared")
	chapter._finish_run("died")
	_check(GameState.meta_offering == meta_before_dup and chapter.finished_kind() == "cleared", "重复结算被防重入拦截")
	chapter._unhandled_input(_key(KEY_ESCAPE))
	_check(ui.mode == "none" and not get_tree().paused and not GameState.fire_paused and not GameState.fire_enabled, "结算后按 Esc 清理暂停准备返回大厅")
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
	_park_enemies(chapter)
	GameState.set_process(false)

	var view: Dictionary = canvas.fire_gauge_view()
	_check(view.has("value") and view.has("active") and view.has("remaining") and view.has("lockout"), "HUD 提供火力槽状态视图")
	_check(view["value"] == 0.0 and view["active"] == false, "HUD 初始火力槽为空且未激活")
	var fire_rect: Rect2 = view["rect"]
	_check(fire_rect.position.x >= 174.0 and fire_rect.end.x <= 294.0 and fire_rect.position.y >= 4.0, "火力槽位于 HUD 安全区")
	_check(player._scaled_damage(10.0) == 10, "未开火力时伤害不加成")

	_fire_reset()
	_check(GameState.add_fire(80.0) and _near(GameState.fire_gauge, 80.0, 0.001) and not GameState.is_fire_active(), "80 点火力仅蓄槽不触发")
	_tick_seconds(2.4)
	_check(_near(GameState.fire_gauge, 80.0, 0.02), "获取后 2.4 秒内不衰减")
	_check(GameState.add_fire(5.0) and _near(GameState.fire_gauge, 85.0, 0.001), "蓄槽期间可继续获取火力（80→85）")
	_tick_seconds(0.2)
	_check(_near(GameState.fire_gauge, 85.0, 0.02), "新获取刷新保留计时")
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
	_check(GameState.fire_gauge == 0.0 and not GameState.is_fire_active() and GameState.fire_lockout == 0.0, "未满槽火力自然衰减清零")
	_check(GameState.add_fire(10.0), "衰减清零后可重新蓄槽")
	_fire_reset()

	var triggers_before: int = _fire_triggered_count
	_check(GameState.add_fire(95.0) and not GameState.is_fire_active() and _fire_triggered_count == triggers_before, "蓄槽到 95 仍未触发")
	canvas._on_run_event("终门已启 · 寻路前往出口大门（F）")
	_check(GameState.add_fire(5.0) and _fire_triggered_count == triggers_before + 1, "从 95 补到 100 触发火力全开")
	_check(GameState.fire_active and GameState.fire_gauge == 100.0 and _near(GameState.fire_time_left, 8.0, 0.001), "满槽：激活并给予 8 秒持续")
	_check(GameState.is_fire_active() and canvas.fire_flash_active(), "HUD 收到火力触发并开始大号提示")
	_check(canvas._banner_timer == 0.0, "火力全开大号提示出现时收起普通横幅")
	canvas._on_run_event("供台烛火已尽")
	_check(canvas._banner_timer == 0.0, "火力全开大号提示仍在时，新横幅不会叠上来")
	var active_view: Dictionary = canvas.fire_gauge_view()
	_check(active_view["active"] == true and _near(float(active_view["remaining"]), 8.0, 0.05), "HUD 火力槽读取激活态与剩余时间")
	_check(_near(GameState.fire_damage_mult(), 1.2, 0.0001) and _near(GameState.fire_cooldown_mult(), 0.5, 0.0001), "火力期间伤害倍率 1.20、技能冷却倍率 0.5")
	_check(player._scaled_damage(10.0) == 12, "火力全开：基础 10 伤害变为 12")
	_check(not GameState.add_fire(5.0) and GameState.fire_gauge == 100.0, "激活期间不再蓄槽")
	GameState.on_skill_effect()
	GameState.on_parry_success()
	_check(GameState.fire_gauge == 100.0, "激活期间技能/弹刀不再叠加蓄槽")

	var arena_y: float = chapter._room.get("start", Vector2(100.0, 431.0)).y
	_reset_player_for_test(player, Player.Face.DEVOUT, arena_y)
	player._start_skill()
	_check(player._attack_kind == "beam" and _near(player._skill_cd, 2.0, 0.03), "火力全开：原本 4 秒的技能冷却缩短为 2 秒")
	_reset_player_for_test(player, Player.Face.DEVOUT, arena_y)

	# 真实帧推进与供台事件弹窗暂停冻结
	GameState.set_process(true)
	var remaining_before: float = GameState.fire_time_left
	await _wait_physics(8)
	_check(GameState.fire_time_left < remaining_before and GameState.fire_active and _near(GameState.fire_gauge, 100.0, 0.001), "激活后真实时间推进，持续时间递减")
	var altar_pos: Vector2 = chapter._room["altar_pos"]
	player.reset_for_room(Vector2(altar_pos.x, altar_pos.y - 17.0), 0.0)
	await _step_frames(2)
	chapter._try_open_altar()
	_check(chapter.current_phase_name() == "event" and get_tree().paused and GameState.fire_paused, "打开无名供台事件面板时火力计时被暂停")
	var frozen_remaining: float = GameState.fire_time_left
	for i in 6:
		await get_tree().physics_frame
	_check(_near(GameState.fire_time_left, frozen_remaining, 0.000001) and GameState.fire_active, "暂停期间真实帧不消耗火力持续时间")
	GameState.tick_fire(GameState.fire_time_left + 0.05)
	_check(not GameState.fire_active and not GameState.is_fire_active() and GameState.fire_gauge == 0.0 and GameState.fire_time_left == 0.0, "8 秒结束：火力消退清零")
	_check(_near(GameState.fire_lockout, 3.0, 0.001), "结束后进入 3 秒封锁")
	_check(player._scaled_damage(10.0) == 10, "结束后伤害加成消失")
	get_tree().paused = false
	GameState.set_fire_paused(false)
	_check(not GameState.add_fire(20.0) and GameState.fire_gauge == 0.0, "封锁期间无法蓄槽")
	GameState.tick_fire(1.5)
	_check(not GameState.add_fire(20.0) and _near(GameState.fire_lockout, 1.5, 0.01), "封锁倒计时中仍禁止蓄槽")
	GameState.tick_fire(1.6)
	_check(GameState.fire_lockout == 0.0 and GameState.add_fire(20.0) and _near(GameState.fire_gauge, 20.0, 0.001), "封锁 3 秒后解除并恢复蓄槽")

	# 击杀连杀蓄能
	_fire_reset()
	_check(GameState.add_fire(0.0) == false and GameState.fire_gauge == 0.0, "0 或负数不产生火力")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 8.0, 0.001), "首杀 +8")
	GameState.on_enemy_killed(Player.Face.DEVOUT)
	_check(_near(GameState.fire_gauge, 18.0, 0.001), "3 秒内第 2 杀 +10（8→18）")
	GameState.on_enemy_killed(Player.Face.DEFIANT)
	_check(_near(GameState.fire_gauge, 30.0, 0.001), "第 3 杀 +12（18→30）")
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

	var meta_before: int = GameState.meta_offering
	GameState.grant_item("xiangwu")
	GameState.add_fire(50.0)
	GameState.reset_run()
	_check(GameState.spirit_media == 0 and GameState.run_items.is_empty(), "reset_run 清空灵媒与道具")
	_check(GameState.fire_gauge == 0.0 and not GameState.fire_active and GameState.fire_time_left == 0.0 and GameState.fire_lockout == 0.0, "reset_run 清空火力槽/持续/封锁")
	_check(not GameState.fire_enabled and GameState.meta_offering == meta_before, "reset_run 默认关闭火力且不触碰局外祭品")
	await _free_chapter(chapter)


# ───────────────────────── 道具效果 ─────────────────────────

func _reset_player_for_test(player, face_value: int = 0, stand_y: float = 221.0) -> void:
	player.position = Vector2(100.0, stand_y)
	var parent_node = player.get_parent()
	if parent_node != null and "_camera" in parent_node and parent_node._camera != null:
		parent_node._camera.snap_to_follow()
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
			_stage_target(enemy, Vector2(-3200.0 - float(slot) * 32.0, -3200.0), 500)
			slot += 1


func _begin_item(items: Array, _face_value: int) -> void:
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

	# 借用起点前厅平坦无墙开阔区做 6 件常规道具逐项物理判定校验
	var py: float = chapter._room.get("start", Vector2(84.0, 431.0)).y
	var ey: float = py + 2.0

	# ── 香雾
	_begin_item(["xiangwu"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[0], Vector2(150.0, ey), 500)
	_stage_target(enemies[1], Vector2(70.0, ey), 500)
	player._parry_success(player.position + Vector2(0.0, -30.0), "弹刀!")
	_check(player._xiangwu_ready, "香雾：弹刀成功后进入就绪态")
	player._start_light()
	_check(player._xiangwu_pending and not player._xiangwu_ready, "香雾：下一次普攻消耗就绪并挂载追加伤害")
	player._do_axe_light_hit()
	_check(enemies[0].hp == 500 - 12 - 12 and enemies[1].hp == 500 - 12, "香雾：正面目标 12+12=24，身后 56 半径内目标 12")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	player._start_light()
	_check(not player._xiangwu_pending, "香雾：追加伤害只属于被标记的那一次普攻")
	player._do_axe_light_hit()
	_check(enemies[0].hp == 500 - 24 - 12 and enemies[1].hp == 500 - 12, "香雾：下一次普攻恢复普通 12 伤害且不再溅射")
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[0], Vector2(150.0, ey), 500)
	player._parry_success(player.position + Vector2(0.0, -30.0), "弹刀!")
	player._start_heavy(0)
	_check(player._xiangwu_ready and not player._xiangwu_pending, "香雾：重击不消耗就绪态")
	player._do_axe_hit()
	_check(enemies[0].hp == 500 - 20 and player._xiangwu_ready, "香雾：重击仍是普通 20 伤害、就绪保留")

	# ── 分光
	_begin_item(["fenguang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, ey), 500)
	_stage_target(enemies[3], Vector2(200.0, ey), 500)
	player._start_skill()
	_check(player._attack_kind == "beam" and _near(player._skill_cd, 4.0, 0.001), "分光：未开火力时杖芒冷却 4 秒")
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 40:
		await get_tree().physics_frame
		if player._fenguang_cd > 0.0:
			break
	_check(player._beam_hit_ids.size() == 2 and enemies[2].hp == 482 and enemies[3].hp == 482, "分光：杖芒贯穿 2 个不同敌人各 18 伤害")
	_check(player._skill_cd == 0.0 and player._fenguang_cd > 2.7 and player._fenguang_cd <= 3.0, "分光：贯穿 2 人清零技能冷却并进入 3s 内置冷却")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	player._skill_cd = 4.0
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 40:
		await get_tree().physics_frame
		if player._beam_hit_ids.size() == 2:
			break
	_check(enemies[2].hp == 464 and enemies[3].hp == 464 and player._fenguang_cd > 0.0 and player._skill_cd > 3.0, "分光：内置冷却未好时贯穿 2 人不刷新冷却")
	_begin_item(["fenguang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, ey), 500)
	player._start_skill()
	player._fire_beam()
	player._beam_pending = -1.0
	for i in 30:
		await get_tree().physics_frame
		if enemies[2].hp <= 482:
			break
	_check(enemies[2].hp == 482 and player._fenguang_cd == 0.0 and player._skill_cd > 0.0, "分光：只命中 1 人不返还冷却")
	await _wait_physics(20)

	# ── 血涌
	_begin_item(["xueyong"], Player.Face.DEFIANT)
	_reset_player_for_test(player, Player.Face.DEFIANT, py)
	_bury_targets(enemies)
	_stage_target(enemies[4], Vector2(140.0, ey), 1)
	player._start_light()
	_check(player._attack_kind == "blade" and not player._xueyong_pending, "血涌：未击杀前无附加")
	player._scan_blade_light()
	_check(enemies[4].is_dead() and _near(player._xueyong_t, 3.0, 0.01), "血涌：逆面击杀进入 3 秒窗口")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	_bury_targets(enemies)
	_stage_target(enemies[5], Vector2(135.0, ey), 500)
	_stage_target(enemies[6], Vector2(70.0, ey), 500)
	player._start_light()
	_check(player._xueyong_pending and player._xueyong_t == 0.0, "血涌：下次逆面普攻兑现并清空窗口")
	player._scan_blade_light()
	_check(enemies[5].hp == 500 - 7 - 10 and enemies[6].hp == 500 - 10, "血涌：主目标 7+10=17，身后 40 半径内目标 10")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	player._hit_ids.clear()
	player._start_light()
	player._scan_blade_light()
	_check(not player._xueyong_pending and enemies[5].hp == 500 - 17 - 7 and enemies[6].hp == 500 - 10, "血涌：附魔只兑现一次")
	player.state = Player.State.NORMAL
	player._attack_kind = ""
	player._invuln = 0.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	player._xueyong_t = 0.08
	await _wait_physics(10)
	_check(player._xueyong_t == 0.0, "血涌：窗口超时自动清零")
	player.on_enemy_killed(Player.Face.DEVOUT)
	_check(player._xueyong_t == 0.0, "血涌：只有逆面击杀才刷新窗口")
	await _wait_physics(20)

	# ── 抢拍
	_begin_item(["qiangpai"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, ey), 500)
	player.state = Player.State.ATTACK
	player._attack_kind = "blade"
	player._clash_lock = 0.0
	player._skill_cd = 4.0
	player.resolve_clash(enemies[2])
	_check(player.hp == 100 and _near(player._qiangpai_cd, 3.0, 0.01) and _near(player._skill_cd, 0.0, 0.0001), "抢拍：拼刀不扣血并刷新技能冷却")
	player.state = Player.State.ATTACK
	player._attack_kind = "blade"
	player._clash_lock = 0.0
	player._invuln = 0.0
	player._skill_cd = 4.0
	player.position = Vector2(100.0, py)
	player.velocity = Vector2.ZERO
	player.resolve_clash(enemies[2])
	_check(player.hp == 96 and _near(player._skill_cd, 4.0, 0.0001), "抢拍：内置冷却中拼刀自损 4 且不刷新冷却")

	# ── 代偿
	_begin_item(["daichang"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, ey), 500)
	player._take_full_hit(20, 1, enemies[2].position)
	_check(player.hp == 80, "代偿对照：不满 3 层照常吃满伤害")
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	player.hp = 80
	player.obsession_stacks = 3
	player._take_full_hit(20, 1, enemies[2].position)
	_check(player.hp == 80 and player.obsession_stacks == 1 and _near(player._daichang_cd, 4.0, 0.01), "代偿：满 3 层抵消整次伤害并扣 2 层")

	# ── 同坛
	_begin_item(["tongtan"], Player.Face.DEVOUT)
	_reset_player_for_test(player, Player.Face.DEVOUT, py)
	_bury_targets(enemies)
	_stage_target(enemies[2], Vector2(150.0, ey), 500)
	player.obsession_stacks = 2
	player._switch_face()
	_check(player.face == Player.Face.DEFIANT and _near(player._burst_radius, 64.4, 0.001) and enemies[2].hp == 482 and GameState.offering_total == 1, "同坛：换面内爆半径 ×1.4 且取消自身祭品奖励")
	await _free_chapter(chapter)


# ───────────────────────── 动态坠落 / 死亡 / 中途离开 ─────────────────────────

func _test_falls_and_settlement() -> void:
	var chapter = await _new_chapter(55)
	_park_enemies(chapter)
	var player = chapter._player
	var canvas = chapter._hud.get_child(0)

	var pit_info := _find_abyss_pit_info(chapter)
	_check(not pit_info.is_empty(), "坠落测试：无缝大图最底层包含无底深渊裂隙（x=%.1f）" % float(pit_info.get("pit_x", -1.0)))
	var pit_x := float(pit_info["pit_x"])
	var ledge_x := float(pit_info["ledge_x"])
	var floor_y := float(pit_info["floor_y"])

	# 先在裂隙旁实心地面站稳，刷新 _last_safe_pos
	player.reset_for_room(Vector2(ledge_x, floor_y - 17.0), 0.0)
	await _step_frames(5)
	_check(player.is_on_floor() and player.hp == 100, "角色在深渊裂隙旁实心地面站稳")

	# 落入深渊裂隙越过动态坠落线（height + 80 = 1040）
	player.position = Vector2(pit_x, floor_y)
	player.velocity = Vector2.ZERO
	for i in 120:
		await get_tree().physics_frame
		if player.hp < 100:
			break
	_check(player.hp == 90, "跌出动态坠落线（%.0f）扣 10 生命" % chapter.fall_limit_y())
	_check(absf((player.position.y + 17.0) - floor_y) <= 2.0 and player.is_on_floor(), "坠落存活后被拉回深渊旁安全地面")
	_check(player._invuln > 0.0 and chapter.current_phase_name() == "combat", "坠落拉回附带短暂无敌且探索继续")
	await _wait_physics(2)
	_check(canvas.hp_lag_ratio() >= 0.0, "坠落扣血后 HUD 正常更新")

	player.hp = 5
	player.position = Vector2(pit_x, floor_y)
	player.velocity = Vector2.ZERO
	for i in 120:
		await get_tree().physics_frame
		if chapter.current_phase_name() == "finished":
			break
	_check(player.is_dead() and chapter.current_phase_name() == "finished" and chapter.finished_kind() == "died", "坠落致死后进入死亡结算")
	_check(chapter.is_settled() and get_tree().paused and GameState.last_run_kind == "died" and chapter._ui.mode == "result" and chapter._ui.result_kind == "died", "死亡结算已入账并显示 result 面板")
	chapter._go_hub()
	_check(not get_tree().paused and chapter._ui.mode == "none" and not GameState.fire_enabled, "死亡结算后清理暂停")
	await _free_chapter(chapter)

	# 战斗死亡结算
	var death_chapter = await _new_chapter(99)
	_park_enemies(death_chapter)
	var death_player = death_chapter._player
	GameState.add_offering(Player.Face.DEVOUT, 23)
	GameState.add_spirit_media(7)
	_check(GameState.grant_item("xiangwu") and GameState.grant_item("fenguang"), "死亡测试预置两件局内道具")
	death_player.hp = 5
	death_player._invuln = 0.0
	var meta_before_death: int = GameState.meta_offering
	var deaths_before_death: int = GameState.deaths_total
	death_player._apply_damage(10)
	_check(death_player.is_dead() and death_chapter.current_phase_name() == "finished" and death_chapter.finished_kind() == "died", "生命归零触发死亡结算")
	_check(GameState.deaths_total == deaths_before_death + 1 and GameState.last_run_result == "died", "死亡累计次数 +1 并记录 died 结果")
	_check(GameState.meta_offering == meta_before_death + 23, "死亡后祭品 23 并入局外")
	death_chapter._unhandled_input(_key(KEY_ESCAPE))
	_check(death_chapter._ui.mode == "none" and not get_tree().paused and not GameState.fire_enabled, "死亡后 Esc 清理状态返回大厅")
	await _free_chapter(death_chapter)

	# 中途离开结算
	var left_chapter = await _new_chapter(101)
	_park_enemies(left_chapter)
	GameState.add_offering(Player.Face.DEFIANT, 17)
	var meta_before_left: int = GameState.meta_offering
	left_chapter._abandon_run()
	_check(left_chapter.current_phase_name() == "finished" and left_chapter.finished_kind() == "left", "探索中途 Esc 走中途离开结算")
	_check(GameState.meta_offering == meta_before_left + 17 and GameState.last_run_kind == "left", "中途离开把已有 17 祭品并入局外")
	left_chapter._go_hub()
	await _free_chapter(left_chapter)


func _run() -> void:
	_release_inputs()
	_backup_save()
	EventBus.fire_triggered.connect(_on_fire_triggered)
	await _test_chapter_flow()
	await _test_fire_system()
	await _test_items()
	await _test_falls_and_settlement()
	var event_data: Dictionary = ChapterData.EVENT
	_check(event_data.get("choices", []).size() == 3, "无名供台事件数据包含 3 个分支")
	EventBus.fire_triggered.disconnect(_on_fire_triggered)
	_release_inputs()
	_restore_meta()
	# 等待 AudioServer 混音线程排空已停止的章节 BGM / 音效播放队列，避免无头退出时报告资源引用残留。
	await get_tree().create_timer(0.2, true, false, true).timeout
	print("")
	if _failures.is_empty():
		print("CHAPTER_TEST_OK  (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		print("CHAPTER_TEST_FAILED  (%d checks, %d failed)" % [_checks, _failures.size()])
		for label in _failures:
			print("  - ", label)
		get_tree().quit(1)
