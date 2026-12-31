extends Node2D
## 第一章（坠钟修道院 · 无缝 2D 大地图版）：
## 2880×960 单张无缝连通修道院（上层钟楼 / 中层回廊 / 下层地下墓室）。
## 玩家在整张地图自由立体探索：
## - 诛灭内殿全部精英怪后立即发放灵媒、开启终门并自动弹出 3 选 1 奖励（一局一次）；
## - 靠近支路静堂 altar_pos 按 F 触发无名供台事件弹窗（一局一次，选完继续探索）；
## - 靠近死胡同 cursed_shrines 按 F 触发晦龛诅咒遗物弹窗；
## - 终门开启后靠近 exit_pos 按 F 通关第一章。

const HUB_SCENE := "res://scenes/hub.tscn"
const CHAPTER_BGM_PATH := "res://assets/audio/chapter_bgm.mp3"
## 第一章背景音乐基准线性音量（约 -11.7 dB，明显轻于主页 0.72，给战斗挥砍/格挡/预警留足空间）。
const BGM_TARGET_LINEAR := 0.26
const BGM_MODAL_LINEAR := 0.16
const BGM_FINISHED_LINEAR := 0.11
const BGM_FADE_IN_RATE := 0.65
const BGM_DUCK_RATE := 1.2
const EXIT_ZONE := 32.0
const ALTAR_ZONE := 38.0
const SHRINE_ZONE := 28.0
const INTERACT_Y_TOLERANCE := 28.0

const FALL_Y := 320.0
const FALL_MARGIN_Y := 80.0
const FALL_DAMAGE := 10
## 坠落回拉：留出离台沿的安全余量，短暂保护避免按住方向时立刻再次跌落。
const FALL_SAFE_EDGE_INSET := 32.0
const FALL_RESPAWN_INVULN := 0.6
const FLOOR_SUPPORT_TOLERANCE := 2.5
const PLAYER_HALF_WIDTH := 7.0
const PLAYER_HALF_HEIGHT := 17.0
const ONEWAY_COLLISION_MARGIN := 4.0
const REWARD_CARD_COUNT := 3
const EVENT_MEDIA := 10
const EVENT_MEDIA_ALT := 15
const EVENT_HEAL := 30
const FALLBACK_HEAL_ID := "filler_heal"
const FALLBACK_MEDIA_ID := "filler_media"
const FALLBACK_HEAL := 20
const FALLBACK_MEDIA := 8

enum Phase { COMBAT, CLEARED, REWARD, EVENT, CURSE, FINISHED }

var debug_seed: int = -1
var debug_block_scene_change := false

var phase: int = Phase.COMBAT
var room_index := 0
var _rooms: Array = []
var _room: Dictionary = {}
var _rng := RandomNumberGenerator.new()

var _camera: GameCamera
var _backdrop: ChapterBackdrop
var _shrine_visuals: ShrineVisuals
var _player: Player
var _hud # GrayboxHud
var _hud_canvas # HudCanvas（内部类）
var _ui: ChapterUi
var _bgm_player: AudioStreamPlayer
var _bgm_linear: float = 0.0

var _solids: Array[StaticBody2D] = []
var _platforms: Array[StaticBody2D] = []
var _ladders: Array[Area2D] = []
var _enemies: Array[DummyEnemy] = []
var _shrines: Array[Dictionary] = []
var _active_seed: int = 0
var _last_safe_pos := Vector2.ZERO
var _settled := false
var _finished_kind := ""
var _run_time_sec := 0.0

var _spawned_current := 0
var _total_elites_spawned := 0
var _elite_reward_claimed := false
var _altar_used := false
var _modal_prev_phase := Phase.COMBAT

var _reward_options: Array[Dictionary] = []
var _reward_selected := 0
var _reward_extra_remaining := 0
var _reward_extra_bought := false
var _reward_context := "elite"
var _event_data: Dictionary = {}
var _event_choices: Array[Dictionary] = []
var _event_selected := 0
var _curse_shrine_idx := -1
var _curse_prev_phase := Phase.COMBAT
var _curse_selected := 0
var _curse_item: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	Juice.reset()
	_run_time_sec = 0.0
	GameState.reset_run()
	GameState.set_fire_enabled(true)
	if debug_seed >= 0:
		_active_seed = debug_seed
	else:
		_rng.randomize()
		_active_seed = int(_rng.randi())
	_rng.seed = _active_seed
	_rooms = ChapterGen.generate_chapter(_active_seed)
	_build_stage()
	_setup_bgm()
	EventBus.enemy_died.connect(_on_enemy_died)
	_enter_room(0)


func _exit_tree() -> void:
	_stop_bgm()


func _stop_bgm() -> void:
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null


func _setup_bgm() -> void:
	var stream: AudioStream = null
	if ResourceLoader.exists(CHAPTER_BGM_PATH):
		stream = load(CHAPTER_BGM_PATH) as AudioStream
	elif FileAccess.file_exists(CHAPTER_BGM_PATH):
		stream = AudioStreamMP3.load_from_file(CHAPTER_BGM_PATH)
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "ChapterBgm"
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player.bus = &"Master"
	_bgm_player.stream = stream
	_bgm_linear = 0.03
	_apply_bgm_volume(_bgm_linear)
	add_child(_bgm_player)
	_bgm_player.play()


func _apply_bgm_volume(linear_val: float) -> void:
	if _bgm_player == null:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	_bgm_player.volume_db = -80.0 if clamped <= 0.001 else linear_to_db(clamped)


func _update_bgm(delta: float) -> void:
	if _bgm_player == null:
		return
	var dt := maxf(delta, 0.0)
	match phase:
		Phase.COMBAT, Phase.CLEARED:
			_bgm_linear = move_toward(_bgm_linear, BGM_TARGET_LINEAR, BGM_FADE_IN_RATE * dt)
		Phase.REWARD, Phase.EVENT, Phase.CURSE:
			_bgm_linear = move_toward(_bgm_linear, BGM_MODAL_LINEAR, BGM_DUCK_RATE * dt)
		Phase.FINISHED:
			_bgm_linear = move_toward(_bgm_linear, BGM_FINISHED_LINEAR, BGM_DUCK_RATE * dt)
	_apply_bgm_volume(_bgm_linear)


func is_bgm_playing() -> bool:
	return _bgm_player != null and _bgm_player.playing


func is_bgm_looping() -> bool:
	return _bgm_player != null and (_bgm_player.stream is AudioStreamMP3) and (_bgm_player.stream as AudioStreamMP3).loop


func bgm_linear_volume() -> float:
	return _bgm_linear


func _build_stage() -> void:
	_camera = GameCamera.new()
	_camera.name = "ChapterCamera"
	add_child(_camera)

	_backdrop = ChapterBackdrop.new()
	_backdrop.name = "Backdrop"
	add_child(_backdrop)

	_shrine_visuals = ShrineVisuals.new()
	_shrine_visuals.name = "CursedShrines"
	_shrine_visuals.chapter = self
	add_child(_shrine_visuals)

	_player = Player.new()
	_player.name = "Player"
	# 章节根节点为了在弹窗期间继续接收按键而常驻处理；战斗实体必须显式可暂停。
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_player)
	_player.died.connect(_on_player_died)

	_hud = GrayboxHud.new()
	_hud.name = "ChapterHud"
	add_child(_hud)
	_hud_canvas = _hud.get_child(0)
	_hud_canvas.show_bots_chip = false
	_hud_canvas.steady_scroll_mode = true
	_hud_canvas.queue_redraw()

	_ui = ChapterUi.new()
	_ui.name = "ChapterUi"
	add_child(_ui)


# ───────────────────────────── 地图装配 ─────────────────────────────

func _enter_room(index: int) -> void:
	get_tree().paused = false
	GameState.set_fire_paused(false)
	_ui.hide_modal()
	_ui.set_prompt("")
	_hud.visible = true
	_clear_room()
	room_index = index
	_room = _rooms[index]
	var width := room_width()
	var height := room_height()
	_elite_reward_claimed = false
	_altar_used = false

	_build_solids(width, height)
	_build_platforms()
	_build_ladders()
	_build_shrines()
	_backdrop.setup(_room)

	var start_pos: Vector2 = _room.get("start", Vector2(40.0, 221.0))
	_player.reset_for_room(start_pos)
	_player._invuln = maxf(_player._invuln, 0.8)
	_last_safe_pos = start_pos

	_camera.follow_target(_player, width, height)
	_camera.snap_to_follow()

	_total_elites_spawned = 0
	var defs: Array = _room.get("enemies", [])
	for def in defs:
		var spawned := _spawn_enemy(def)
		if spawned.elite:
			_total_elites_spawned += 1
	_spawned_current = _enemies.size()

	_backdrop.set_altar_used(false)
	_backdrop.set_exit_open(is_exit_unlocked())

	phase = Phase.COMBAT
	EventBus.run_event.emit(str(_room.get("title", "")))
	if str(_room.get("kind", "combat")) == "event":
		_open_event_room()


func _build_solids(width: float, height: float) -> void:
	for data in _room.get("solids", []):
		var r: Rect2 = data
		_add_solid(r)
	# 整张大图外围不可见加厚边界墙（左右与顶部封严，底部仅深渊裂隙允许坠落触发回拉）。
	var wall_span_h := height + 520.0
	_add_solid(Rect2(-64.0, -260.0, 64.0, wall_span_h))
	_add_solid(Rect2(width, -260.0, 64.0, wall_span_h))
	_add_solid(Rect2(-64.0, -128.0, width + 128.0, 128.0))


func _add_solid(r: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = r.position + r.size * 0.5
	var shape := CollisionShape2D.new()
	var rect_shape := RectangleShape2D.new()
	rect_shape.size = r.size
	shape.shape = rect_shape
	body.add_child(shape)
	add_child(body)
	_solids.append(body)


func _build_platforms() -> void:
	## 单向薄平台：独立碰撞层 layer 2，开启 one_way_collision + 4px 容差。
	for data in _room.get("platforms", []):
		var r: Rect2 = data
		var body := StaticBody2D.new()
		body.collision_layer = 2
		body.collision_mask = 0
		body.position = r.position + r.size * 0.5
		var shape := CollisionShape2D.new()
		var rect_shape := RectangleShape2D.new()
		rect_shape.size = r.size
		shape.shape = rect_shape
		shape.one_way_collision = true
		shape.one_way_collision_margin = ONEWAY_COLLISION_MARGIN
		body.add_child(shape)
		add_child(body)
		_platforms.append(body)


func _build_ladders() -> void:
	## 梯子：纯 Area2D 攀爬触发区（独立碰撞层 layer 3，不做实体碰撞）。
	for data in _room.get("ladders", []):
		var ld: Dictionary = data
		var lx := float(ld.get("x", 0.0))
		var top_y := float(ld.get("top_y", 174.0))
		var bottom_y := float(ld.get("bottom_y", 238.0))
		var lw := float(ld.get("width", ChapterGen.LADDER_WIDTH))
		var lh := maxf(bottom_y - top_y, 8.0)
		var area := Area2D.new()
		area.add_to_group("ladders")
		area.collision_layer = 4
		area.collision_mask = 0
		area.monitoring = false
		area.monitorable = true
		area.position = Vector2(lx, top_y + lh * 0.5)
		area.set_meta("ladder_x", lx)
		area.set_meta("ladder_top", top_y)
		area.set_meta("ladder_bottom", bottom_y)
		var shape := CollisionShape2D.new()
		var rect_shape := RectangleShape2D.new()
		rect_shape.size = Vector2(lw, lh)
		shape.shape = rect_shape
		area.add_child(shape)
		add_child(area)
		_ladders.append(area)


func _spawn_enemy(def: Dictionary) -> DummyEnemy:
	var e := DummyEnemy.new()
	e.ranged = str(def.get("kind", "melee")) == "ranged"
	e.position = Vector2(float(def.get("x", 100.0)), float(def.get("y", 215.0)))
	e.patrol_min_x = float(def.get("min_x", -1000000000.0))
	e.patrol_max_x = float(def.get("max_x", 1000000000.0))
	e.fall_out_y = fall_limit_y()
	e.elite = bool(def.get("elite", false))
	e.is_boss = bool(def.get("boss", false))
	e.moveset = str(def.get("moveset", ""))
	if def.has("hp"):
		e.max_hp = int(def["hp"])
		e.hp = e.max_hp
	if def.has("damage"):
		e.damage = int(def["damage"])
	if def.has("speed"):
		e.speed = float(def["speed"])
	e.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(e)
	_enemies.append(e)
	return e


func _build_shrines() -> void:
	_shrines.clear()
	for data in _room.get("cursed_shrines", []):
		var sd: Dictionary = data
		_shrines.append({
			"item_id": str(sd.get("item_id", "")),
			"x": float(sd.get("x", 0.0)),
			"surface_y": float(sd.get("surface_y", ChapterGen.BASE_Y)),
			"taken": false,
		})
	if _shrine_visuals != null:
		_shrine_visuals.queue_redraw()


func _nearest_shrine_index() -> int:
	if _player == null:
		return -1
	var best := -1
	var best_d := SHRINE_ZONE
	for i in _shrines.size():
		var s: Dictionary = _shrines[i]
		if bool(s.get("taken", false)):
			continue
		var dx := absf(_player.position.x - float(s["x"]))
		var dy := absf((_player.position.y + PLAYER_HALF_HEIGHT) - float(s["surface_y"]))
		if dx <= best_d and dy <= 24.0:
			best_d = dx
			best = i
	return best


func _exit_world_pos() -> Vector2:
	return _room.get("exit_pos", Vector2(room_width() - 13.0, float(_room.get("exit_y", 238.0))))


func _altar_world_pos() -> Vector2:
	return _room.get("altar_pos", Vector2(roundf(room_width() * 0.5), 238.0))


func _is_near_exit() -> bool:
	if _player == null or not bool(_room.get("exit", true)):
		return false
	var ep := _exit_world_pos()
	var dx := absf(_player.position.x - ep.x)
	var dy := absf((_player.position.y + PLAYER_HALF_HEIGHT) - ep.y)
	return dx <= EXIT_ZONE and dy <= INTERACT_Y_TOLERANCE


func _is_near_altar() -> bool:
	if _player == null or _altar_used:
		return false
	if not bool(_room.get("altar", false)) and not _room.has("altar_pos"):
		return false
	if str(_room.get("kind", "")) == "event":
		return false
	var ap := _altar_world_pos()
	var dx := absf(_player.position.x - ap.x)
	var dy := absf((_player.position.y + PLAYER_HALF_HEIGHT) - ap.y)
	return dx <= ALTAR_ZONE and dy <= INTERACT_Y_TOLERANCE


func _clear_room() -> void:
	for e in _enemies:
		if is_instance_valid(e):
			e.queue_free()
	_enemies.clear()
	for s in _solids:
		if is_instance_valid(s):
			s.queue_free()
	_solids.clear()
	for p in _platforms:
		if is_instance_valid(p):
			p.queue_free()
	_platforms.clear()
	for l in _ladders:
		if is_instance_valid(l):
			l.queue_free()
	_ladders.clear()
	_shrines.clear()
	if _shrine_visuals != null:
		_shrine_visuals.queue_redraw()
	_clear_projectiles()


func _clear_projectiles() -> void:
	for child in get_children():
		if child is Projectile and not child.is_queued_for_deletion():
			child.queue_free()


# ───────────────────────────── 帧更新与动态坠落 ─────────────────────────────

func _process(delta: float) -> void:
	_update_bgm(delta)
	if (phase == Phase.COMBAT or phase == Phase.CLEARED) and not get_tree().paused:
		_run_time_sec += delta
	if _shrine_visuals != null and not _shrines.is_empty():
		_shrine_visuals.queue_redraw()
	if _ui == null or _player == null:
		return
	if get_tree().paused or (phase != Phase.COMBAT and phase != Phase.CLEARED):
		_ui.set_prompt("")
		return
	if _is_near_exit():
		if is_exit_unlocked():
			if room_index + 1 < _rooms.size():
				_ui.set_prompt("F · 进入下一间")
			else:
				_ui.set_prompt("F · 迈入终门（完成本章）")
		else:
			_ui.set_prompt("终门紧锁 · 需先诛灭内殿精英（余 %d）" % _elite_alive_count())
	elif _is_near_altar():
		_ui.set_prompt("F · 参拜无名供台")
	elif _nearest_shrine_index() >= 0:
		_ui.set_prompt("F · 端详晦龛")
	else:
		_ui.set_prompt("")


func _physics_process(_delta: float) -> void:
	if _player == null or get_tree().paused:
		return
	if phase == Phase.FINISHED or phase == Phase.EVENT or phase == Phase.REWARD or phase == Phase.CURSE:
		return
	if _player.is_on_floor() and _player.velocity.y >= -0.01:
		var grounded := _safe_ground_at(_player.position)
		if grounded.is_finite():
			_last_safe_pos = grounded
	if _player.position.y > fall_limit_y() and not _player.is_dead():
		_on_player_fell()


func _has_floor_support(pos: Vector2) -> bool:
	return _safe_ground_at(pos).is_finite()


func _safe_ground_at(pos: Vector2) -> Vector2:
	## 返回当前所站连续同高地面内的安全落点：向里收 32px，不把人放回刚蹭到的台沿。
	var feet_y := pos.y + PLAYER_HALF_HEIGHT
	var segments: Array[Vector2] = []
	for data in _room.get("solids", []):
		var r: Rect2 = data
		if absf(r.position.y - feet_y) <= FLOOR_SUPPORT_TOLERANCE:
			segments.append(Vector2(r.position.x, r.position.x + r.size.x))
	for data in _room.get("platforms", []):
		var p: Rect2 = data
		if absf(p.position.y - feet_y) <= FLOOR_SUPPORT_TOLERANCE:
			segments.append(Vector2(p.position.x, p.position.x + p.size.x))
	var run_left := INF
	var run_right := -INF
	var support_top := INF
	for segment in segments:
		if pos.x + PLAYER_HALF_WIDTH > segment.x and pos.x - PLAYER_HALF_WIDTH < segment.y:
			run_left = minf(run_left, segment.x)
			run_right = maxf(run_right, segment.y)
			support_top = feet_y
	if not is_finite(run_left) or not is_finite(run_right):
		return Vector2.INF
	var expanded := true
	while expanded:
		expanded = false
		for segment in segments:
			if segment.x <= run_right + 0.5 and segment.y >= run_left - 0.5:
				if segment.x < run_left:
					run_left = segment.x
					expanded = true
				if segment.y > run_right:
					run_right = segment.y
					expanded = true
	var safe_x := (run_left + run_right) * 0.5
	if run_right - run_left >= FALL_SAFE_EDGE_INSET * 2.0:
		safe_x = clampf(pos.x, run_left + FALL_SAFE_EDGE_INSET, run_right - FALL_SAFE_EDGE_INSET)
	return Vector2(safe_x, support_top - PLAYER_HALF_HEIGHT)


func _on_player_fell() -> void:
	_player._apply_damage(FALL_DAMAGE)
	Sfx.play("hurt", -6.0, 1.12)
	Juice.shake(2.6, 0.16)
	if _player.is_dead() or phase == Phase.FINISHED:
		return
	CombatText.spawn(self, _player.global_position + Vector2(0.0, -34.0), "坠落 -%d" % FALL_DAMAGE, Color(0.94, 0.56, 0.42))
	var respawn_pos := _last_safe_pos
	var checked := _safe_ground_at(respawn_pos)
	if checked.is_finite():
		respawn_pos = checked
	_player.reset_for_room(respawn_pos, FALL_RESPAWN_INVULN)
	_player.begin_respawn_protection(FALL_RESPAWN_INVULN)


# ───────────────────────────── 精英斩首 / 奖励 / 供台 / 晦龛 ─────────────────────────────

func _alive_count() -> int:
	var n := 0
	for e in _enemies:
		if is_instance_valid(e) and not e.is_dead():
			n += 1
	return n


func _elite_alive_count() -> int:
	var n := 0
	for e in _enemies:
		if is_instance_valid(e) and not e.is_dead() and e.elite:
			n += 1
	return n


func is_exit_unlocked() -> bool:
	if _total_elites_spawned > 0:
		return _elite_reward_claimed or _elite_alive_count() == 0
	return _alive_count() == 0


func _on_enemy_died(_pos: Vector2) -> void:
	if phase != Phase.COMBAT and phase != Phase.CLEARED:
		return
	# 无缝 2D 大图：只要击杀全部精英怪，立即解锁终门并弹出一次 3 选 1 奖励（无需清光全图普通怪）
	if _total_elites_spawned > 0 and not _elite_reward_claimed and _elite_alive_count() == 0:
		_elite_reward_claimed = true
		_clear_projectiles()
		_backdrop.set_exit_open(true)
		var bonus := int(_room.get("clear_media", GameState.ELITE_CLEAR_MEDIA))
		if bonus > 0:
			GameState.add_spirit_media(bonus)
		if _alive_count() == 0:
			phase = Phase.CLEARED
		_modal_prev_phase = Phase.CLEARED if _alive_count() == 0 else Phase.COMBAT
		if str(_room.get("reward", "item")) == "item":
			_reward_context = "elite"
			_reward_extra_remaining = 0
			_open_item_reward()
		else:
			EventBus.run_event.emit("内殿精英已诛灭 · 灵媒 +%d · 终门已启" % bonus)
		return
	if _alive_count() == 0 and phase == Phase.COMBAT:
		_on_room_cleared()


func _on_room_cleared() -> void:
	if phase != Phase.COMBAT:
		return
	phase = Phase.CLEARED
	_clear_projectiles()
	_backdrop.set_exit_open(true)
	if _total_elites_spawned == 0:
		var bonus := int(_room.get("clear_media", 0))
		if bonus > 0:
			GameState.add_spirit_media(bonus)
		if str(_room.get("reward", "")) == "item" and not _elite_reward_claimed:
			_elite_reward_claimed = true
			_modal_prev_phase = Phase.CLEARED
			_reward_context = "elite"
			_reward_extra_remaining = 0
			_open_item_reward()
			return
		EventBus.run_event.emit("全境肃清 · 前往终门按 F")
	else:
		EventBus.run_event.emit("修道院全境肃清 · 前往终门按 F")


func _resume_exploration_from_modal(banner_text: String = "") -> void:
	phase = Phase.CLEARED if (_alive_count() == 0 or is_exit_unlocked()) else _modal_prev_phase
	if _alive_count() > 0 and phase == Phase.CLEARED and _rooms.size() == 1:
		# 无缝大图尚有普通怪游荡时保持 COMBAT 相位，不影响已解锁的终门交互
		phase = Phase.COMBAT
	_ui.hide_modal()
	_hud.visible = true
	get_tree().paused = false
	GameState.set_fire_paused(false)
	if banner_text != "":
		EventBus.run_event.emit(banner_text)


func _open_item_reward() -> void:
	phase = Phase.REWARD
	_reward_options = _roll_reward_options(REWARD_CARD_COUNT)
	_reward_selected = 0
	_reward_extra_bought = false
	get_tree().paused = true
	GameState.set_fire_paused(true)
	_hud.visible = false
	_ui.set_prompt("")
	_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)


func _fallback_def(id: String) -> Dictionary:
	if id == FALLBACK_HEAL_ID:
		return {"id": FALLBACK_HEAL_ID, "name": "回血", "type": "补给", "desc": "回复 %d 点生命（不超过上限）。" % FALLBACK_HEAL}
	return {"id": FALLBACK_MEDIA_ID, "name": "灵媒", "type": "补给", "desc": "获得 %d 灵媒。" % FALLBACK_MEDIA}


func _shuffle_ids(ids: Array[String]) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


func _roll_reward_options(count: int, avoid_ids: Array = []) -> Array[Dictionary]:
	var fresh: Array[String] = []
	var backup: Array[String] = []
	for id in GameState.available_item_ids():
		if avoid_ids.has(id):
			backup.append(id)
		else:
			fresh.append(id)
	_shuffle_ids(fresh)
	_shuffle_ids(backup)
	for id in backup:
		fresh.append(id)
	var opts: Array[Dictionary] = []
	var real_count := mini(count, fresh.size())
	for i in real_count:
		opts.append(GameState.item_def(fresh[i]))
	while opts.size() < count:
		var filler := FALLBACK_HEAL_ID if opts.size() % 2 == 0 else FALLBACK_MEDIA_ID
		opts.append(_fallback_def(filler))
	return opts


func reward_reroll() -> void:
	if phase != Phase.REWARD:
		return
	if not GameState.spend_spirit_media(GameState.ITEM_REROLL_COST):
		Sfx.play("clash", -10.0, 0.8)
		_ui.toast("灵媒不足：开坛需要 %d 灵媒" % GameState.ITEM_REROLL_COST)
		return
	var avoid: Array[String] = []
	for o in _reward_options:
		avoid.append(str(o.get("id", "")))
	_reward_options = _roll_reward_options(REWARD_CARD_COUNT, avoid)
	_reward_selected = 0
	Sfx.play("offering", -8.0, 1.24)
	_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)
	_ui.toast("已开坛 · 重随三选一（灵媒 -%d）" % GameState.ITEM_REROLL_COST)


func reward_buy_extra_pick() -> void:
	if phase != Phase.REWARD:
		return
	if _reward_extra_bought:
		_ui.toast("本次请灵已生效，请先选完当前奖励")
		return
	if not GameState.spend_spirit_media(GameState.ITEM_EXTRA_COST):
		Sfx.play("clash", -10.0, 0.8)
		_ui.toast("灵媒不足：请灵需要 %d 灵媒" % GameState.ITEM_EXTRA_COST)
		return
	_reward_extra_bought = true
	_reward_extra_remaining += 1
	Sfx.play("charge_ready", -6.0, 0.95)
	_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)
	_ui.toast("请灵已启 · 本次还可再选 %d 项（灵媒 -%d）" % [_reward_extra_remaining, GameState.ITEM_EXTRA_COST])


func _take_reward_option(index: int) -> void:
	if phase != Phase.REWARD or index < 0 or index >= _reward_options.size():
		return
	var opt: Dictionary = _reward_options[index]
	var id := str(opt.get("id", ""))
	var chosen_name := str(opt.get("name", ""))
	if id == FALLBACK_HEAL_ID:
		_player.hp = mini(_player.max_hp, _player.hp + FALLBACK_HEAL)
		EventBus.player_health_changed.emit(_player.hp, _player.max_hp)
	elif id == FALLBACK_MEDIA_ID:
		GameState.add_spirit_media(FALLBACK_MEDIA)
	else:
		GameState.grant_item(id)
	Sfx.play("offering", -6.0, 1.08)
	_reward_options.remove_at(index)
	var keep_extra_open := _reward_extra_bought and _reward_extra_remaining > 0 and not _reward_options.is_empty()
	_reward_extra_remaining = maxi(_reward_extra_remaining - 1, 0)
	if keep_extra_open:
		_reward_selected = clampi(_reward_selected, 0, _reward_options.size() - 1)
		_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)
		var extra_note := "请灵余 %d 项" % _reward_extra_remaining if _reward_extra_remaining > 0 else "请灵已生效"
		_ui.toast("已选「%s」· %s，还可再选一项" % [chosen_name, extra_note])
		return
	_reward_options.clear()
	if _reward_context == "event" and str(_room.get("kind", "")) == "event":
		_finish_run("cleared")
	elif _reward_context == "event":
		var msg := "已领受无名供台供品 · 前往终门（F）" if is_exit_unlocked() else "已领受无名供台供品 · 寻觅内殿精英开启终门"
		_resume_exploration_from_modal(msg)
	else:
		_resume_exploration_from_modal("终门已启 · 寻路前往出口大门（F）")


# ───────────────────────────── 无名供台（事件） ─────────────────────────────

func _try_open_altar() -> bool:
	if (phase != Phase.COMBAT and phase != Phase.CLEARED) or get_tree().paused:
		return false
	if not _is_near_altar():
		return false
	_modal_prev_phase = phase
	_altar_used = true
	if _backdrop != null:
		_backdrop.set_altar_used(true)
	_open_event_room()
	return true


func _open_event_room() -> void:
	phase = Phase.EVENT
	_event_data = ChapterData.EVENT
	_event_choices.clear()
	for c in _event_data.get("choices", []):
		_event_choices.append(c)
	_event_selected = 0
	get_tree().paused = true
	GameState.set_fire_paused(true)
	_hud.visible = false
	_ui.set_prompt("")
	_ui.show_event(_event_data, _event_selected, GameState.spirit_media)


func _resolve_event_choice(index: int) -> void:
	if phase != Phase.EVENT or index < 0 or index >= _event_choices.size():
		return
	var choice: Dictionary = _event_choices[index]
	var cid := str(choice.get("id", ""))
	GameState.add_spirit_media(EVENT_MEDIA)
	Sfx.play("offering", -6.0, 1.0)
	if cid == "offering_item":
		_reward_context = "event"
		_reward_extra_remaining = 0
		_reward_extra_bought = false
		_open_item_reward()
		return
	if cid == "incense_media":
		GameState.add_spirit_media(EVENT_MEDIA_ALT)
	elif cid == "rest_heal":
		_player.hp = mini(_player.max_hp, _player.hp + EVENT_HEAL)
		EventBus.player_health_changed.emit(_player.hp, _player.max_hp)
	if str(_room.get("kind", "")) == "event":
		_finish_run("cleared")
	else:
		var msg := "供台烛火已尽 · 前往终门（F）" if is_exit_unlocked() else "供台烛火已尽 · 继续探索修道院"
		_resume_exploration_from_modal(msg)


# ───────────────────────────── 晦龛（诅咒遗物） ─────────────────────────────

func _try_open_shrine() -> bool:
	if (phase != Phase.COMBAT and phase != Phase.CLEARED) or get_tree().paused:
		return false
	var idx := _nearest_shrine_index()
	if idx < 0:
		return false
	var shrine: Dictionary = _shrines[idx]
	var item := GameState.cursed_item_def(str(shrine.get("item_id", "")))
	if item.is_empty():
		return false
	_curse_shrine_idx = idx
	_curse_prev_phase = phase
	_curse_selected = 0
	_curse_item = item
	phase = Phase.CURSE
	get_tree().paused = true
	GameState.set_fire_paused(true)
	_hud.visible = false
	_ui.set_prompt("")
	_ui.show_curse(_curse_item, _curse_selected)
	return true


func _resolve_curse_choice(index: int) -> void:
	if phase != Phase.CURSE:
		return
	if index == 0 and _curse_shrine_idx >= 0 and _curse_shrine_idx < _shrines.size():
		var item_id := str(_curse_item.get("id", ""))
		var item_name := str(_curse_item.get("name", ""))
		var trigger_quote := str(_curse_item.get("trigger_quote", ""))
		GameState.grant_item(item_id)
		_shrines[_curse_shrine_idx]["taken"] = true
		Sfx.play("offering", -6.0, 0.86)
		if trigger_quote != "":
			EventBus.run_event.emit("「%s」 %s" % [item_name, trigger_quote])
		else:
			EventBus.run_event.emit("已拾取诅咒遗物「%s」" % item_name)
	_close_curse_modal()


func _close_curse_modal() -> void:
	phase = _curse_prev_phase
	_curse_shrine_idx = -1
	_curse_item = {}
	_ui.hide_modal()
	_hud.visible = true
	get_tree().paused = false
	GameState.set_fire_paused(false)
	if _shrine_visuals != null:
		_shrine_visuals.queue_redraw()


# ───────────────────────────── UI 输入动作 ─────────────────────────────

func ui_move(direction: int) -> void:
	if phase == Phase.REWARD and not _reward_options.is_empty():
		_reward_selected = posmod(_reward_selected + direction, _reward_options.size())
		_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)
	elif phase == Phase.EVENT and not _event_choices.is_empty():
		_event_selected = posmod(_event_selected + direction, _event_choices.size())
		_ui.show_event(_event_data, _event_selected, GameState.spirit_media)
	elif phase == Phase.CURSE:
		_curse_selected = posmod(_curse_selected + direction, 2)
		_ui.show_curse(_curse_item, _curse_selected)


func ui_select(index: int) -> void:
	if phase == Phase.REWARD and index >= 0 and index < _reward_options.size():
		_reward_selected = index
		_ui.show_reward(_reward_options, _reward_selected, _reward_extra_remaining, GameState.spirit_media)
	elif phase == Phase.EVENT and index >= 0 and index < _event_choices.size():
		_event_selected = index
		_ui.show_event(_event_data, _event_selected, GameState.spirit_media)
	elif phase == Phase.CURSE and (index == 0 or index == 1):
		_curse_selected = index
		_ui.show_curse(_curse_item, _curse_selected)


func ui_confirm() -> void:
	if phase == Phase.REWARD:
		_take_reward_option(_reward_selected)
	elif phase == Phase.EVENT:
		_resolve_event_choice(_event_selected)
	elif phase == Phase.CURSE:
		_resolve_curse_choice(_curse_selected)


# ───────────────────────────── 离开 / 死亡 / 结算 ─────────────────────────────

func room_width() -> float:
	return float(_room.get("width", 480.0))


func room_height() -> float:
	return float(_room.get("height", 270.0))


func fall_limit_y() -> float:
	return room_height() + FALL_MARGIN_Y


func current_phase_name() -> String:
	match phase:
		Phase.COMBAT:
			return "combat"
		Phase.CLEARED:
			return "cleared"
		Phase.REWARD:
			return "reward"
		Phase.EVENT:
			return "event"
		Phase.CURSE:
			return "curse"
		Phase.FINISHED:
			return "finished"
	return "unknown"


func finished_kind() -> String:
	return _finished_kind


func is_settled() -> bool:
	return _settled


func is_altar_used() -> bool:
	return _altar_used


func get_enemies() -> Array[DummyEnemy]:
	return _enemies


func _try_exit() -> bool:
	if (phase != Phase.COMBAT and phase != Phase.CLEARED) or get_tree().paused:
		return false
	if not _is_near_exit():
		return false
	if str(_room.get("kind", "combat")) == "event":
		return false
	if not is_exit_unlocked():
		Sfx.play("clash", -11.0, 0.78)
		_ui.toast("终门紧锁：需先诛灭内殿精英（余 %d）" % _elite_alive_count())
		return true
	Sfx.play("door", -6.0, 1.05)
	if room_index + 1 < _rooms.size():
		_enter_room(room_index + 1)
	else:
		_finish_run("cleared")
	return true


func _settlement_stage_reached(kind: String) -> int:
	if _rooms.size() > 1:
		return room_index + 1
	if kind == "cleared":
		return 4
	var stage := 1
	if _altar_used:
		stage += 1
	if _elite_reward_claimed:
		stage += 1
	return mini(stage, 4)


func _finish_run(kind: String) -> void:
	if _settled:
		return
	_settled = true
	_finished_kind = kind
	phase = Phase.FINISHED
	_hud.visible = true
	get_tree().paused = true
	GameState.set_fire_paused(true)
	GameState.record_run_settlement(kind, _settlement_stage_reached(kind), _run_time_sec)
	_ui.set_prompt("")
	_ui.show_result(kind, GameState.last_run_offering, GameState.spirit_media, GameState.run_items)


func _on_player_died() -> void:
	if _settled:
		return
	_finish_run("died")


func _abandon_run() -> void:
	if phase == Phase.REWARD or phase == Phase.EVENT or phase == Phase.CURSE or phase == Phase.FINISHED:
		return
	_finish_run("left")
	if not debug_block_scene_change:
		_go_hub()


func _go_hub() -> void:
	_stop_bgm()
	get_tree().paused = false
	GameState.set_fire_paused(false)
	GameState.set_fire_enabled(false)
	_ui.hide_modal()
	_ui.set_prompt("")
	if debug_block_scene_change:
		return
	get_tree().change_scene_to_file(HUB_SCENE)


func _restart() -> void:
	if debug_block_scene_change:
		return
	get_tree().paused = false
	GameState.set_fire_paused(false)
	get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _ui != null:
		var mpos := (event as InputEventMouseMotion).position
		if phase == Phase.REWARD:
			var idx := _ui.hit_reward_card(mpos)
			if idx >= 0 and idx != _ui.selected:
				_ui.selected = idx
				Sfx.play("hit", -24.0, 1.5)
		elif phase == Phase.EVENT:
			var idx := _ui.hit_event_choice(mpos)
			if idx >= 0 and idx != _ui.selected:
				_ui.selected = idx
				Sfx.play("hit", -24.0, 1.5)
		elif phase == Phase.CURSE:
			var idx := _ui.hit_curse_button(mpos)
			if idx >= 0 and idx != _ui.selected:
				_ui.selected = idx
				Sfx.play("hit", -24.0, 1.5)
		return
	if event is InputEventMouseButton and _ui != null:
		var mb := event as InputEventMouseButton
		if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		var mpos := mb.position
		if phase == Phase.REWARD:
			var act := _ui.hit_reward_action(mpos)
			if act == "reroll":
				reward_reroll()
				get_viewport().set_input_as_handled()
				return
			elif act == "extra":
				reward_buy_extra_pick()
				get_viewport().set_input_as_handled()
				return
			var idx := _ui.hit_reward_card(mpos)
			if idx >= 0:
				ui_select(idx)
				get_viewport().set_input_as_handled()
				return
		elif phase == Phase.EVENT:
			var idx := _ui.hit_event_choice(mpos)
			if idx >= 0:
				ui_select(idx)
				get_viewport().set_input_as_handled()
				return
		elif phase == Phase.CURSE:
			var idx := _ui.hit_curse_button(mpos)
			if idx >= 0:
				ui_select(idx)
				get_viewport().set_input_as_handled()
				return
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	var code := key_event.physical_keycode
	if code == 0:
		code = key_event.keycode
	if code == KEY_NONE:
		code = key_event.keycode

	if phase == Phase.REWARD:
		match code:
			KEY_A, KEY_LEFT:
				ui_move(-1)
			KEY_D, KEY_RIGHT:
				ui_move(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_SPACE:
				ui_confirm()
			KEY_1, KEY_KP_1:
				ui_select(0)
			KEY_2, KEY_KP_2:
				ui_select(1)
			KEY_3, KEY_KP_3:
				ui_select(2)
			KEY_C:
				reward_reroll()
			KEY_X:
				reward_buy_extra_pick()
			_:
				return
		get_viewport().set_input_as_handled()
		return

	if phase == Phase.EVENT:
		match code:
			KEY_A, KEY_LEFT:
				ui_move(-1)
			KEY_D, KEY_RIGHT:
				ui_move(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_SPACE:
				ui_confirm()
			KEY_1, KEY_KP_1:
				ui_select(0)
			KEY_2, KEY_KP_2:
				ui_select(1)
			KEY_3, KEY_KP_3:
				ui_select(2)
			_:
				return
		get_viewport().set_input_as_handled()
		return

	if phase == Phase.CURSE:
		match code:
			KEY_A, KEY_LEFT:
				ui_move(-1)
			KEY_D, KEY_RIGHT:
				ui_move(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_F, KEY_SPACE:
				ui_confirm()
			KEY_1, KEY_KP_1:
				ui_select(0)
			KEY_2, KEY_KP_2:
				ui_select(1)
			KEY_ESCAPE:
				_close_curse_modal()
			_:
				return
		get_viewport().set_input_as_handled()
		return

	match code:
		KEY_R:
			_restart()
		KEY_ESCAPE:
			if phase == Phase.FINISHED:
				_go_hub()
			else:
				_abandon_run()
		KEY_F, KEY_ENTER, KEY_KP_ENTER:
			if not _try_exit():
				if not _try_open_altar():
					_try_open_shrine()
		_:
			return
	if get_viewport() != null:
		get_viewport().set_input_as_handled()


class ShrineVisuals extends Node2D:
	var chapter

	func _draw() -> void:
		if chapter == null:
			return
		var t := float(Time.get_ticks_msec()) * 0.004
		for s in chapter._shrines:
			var taken := bool(s.get("taken", false))
			var x := roundf(float(s.get("x", 0.0)))
			var y := roundf(float(s.get("surface_y", 238.0)))
			# 石座底座与细柱
			draw_rect(Rect2(x - 8.0, y - 4.0, 16.0, 4.0), Color(0.18, 0.14, 0.18))
			draw_rect(Rect2(x - 5.0, y - 16.0, 10.0, 12.0), Color(0.12, 0.09, 0.13))
			draw_rect(Rect2(x - 7.0, y - 18.0, 14.0, 2.0), Color(0.28, 0.21, 0.27))
			if not taken:
				var pulse := 0.55 + 0.45 * sin(t + x * 0.1)
				var bob := roundf(sin(t * 1.2 + x * 0.1) * 1.5)
				draw_rect(Rect2(x - 3.0, y - 28.0 + bob, 6.0, 6.0), Color(0.84, 0.44, 0.62, 0.30 * pulse))
				draw_rect(Rect2(x - 2.0, y - 27.0 + bob, 4.0, 4.0), Color(0.92, 0.54, 0.72, 0.92))
				draw_rect(Rect2(x - 1.0, y - 26.0 + bob, 2.0, 2.0), Color(1.0, 0.90, 0.94, 0.98))
			else:
				# 已取走：暗灰残迹
				draw_rect(Rect2(x - 2.0, y - 20.0, 4.0, 2.0), Color(0.22, 0.19, 0.22, 0.6))
