extends Node2D
## 第一章（占位版）：前厅 → 回廊 → 内殿（精英/奖励） → 静堂（事件，顶替 Boss 的第二次三选一）。
## 横向滚动、每房各自带高台/沟壑；剧情、怪物名与地图均为占位内容。
## 负责：房间切换、碰撞体、刷怪、清场 → 奖励/事件 → 结算，并把输入路由给 ChapterUi。

const HUB_SCENE := "res://scenes/hub.tscn"
const EXIT_ZONE := 30.0
const FALL_Y := 320.0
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

const SHRINE_ZONE := 28.0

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
    EventBus.enemy_died.connect(_on_enemy_died)
    _enter_room(0)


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
    _hud_canvas.queue_redraw()

    _ui = ChapterUi.new()
    _ui.name = "ChapterUi"
    add_child(_ui)


# ───────────────────────────── 房间构建 ─────────────────────────────

func _enter_room(index: int) -> void:
    get_tree().paused = false
    GameState.set_fire_paused(false)
    _ui.hide_modal()
    _ui.set_prompt("")
    _hud.visible = true
    _clear_room()
    room_index = index
    _room = _rooms[index]
    var width := float(_room.get("width", 480.0))
    _build_solids(width)
    _build_platforms()
    _build_ladders()
    _build_shrines()
    _backdrop.setup(_room)
    _backdrop.set_exit_open(false)

    var start_pos: Vector2 = _room.get("start", Vector2(40.0, 221.0))
    _player.reset_for_room(start_pos)
    _player._invuln = maxf(_player._invuln, 0.8)
    _last_safe_pos = start_pos

    _camera.follow_target(_player, width)
    _camera.snap_to_follow()

    var defs: Array = _room.get("enemies", [])
    for def in defs:
        _spawn_enemy(def)
    _spawned_current = _enemies.size()

    phase = Phase.COMBAT
    EventBus.run_event.emit(str(_room.get("title", "")))
    if str(_room.get("kind", "combat")) == "event":
        _open_event_room()


var _spawned_current := 0


func _build_solids(width: float) -> void:
    for data in _room.get("solids", []):
        var r: Rect2 = data
        _add_solid(r)
    # 房间左右边界（不可见），防止走出滚动区域。
    _add_solid(Rect2(-40.0, -260.0, 40.0, 720.0))
    _add_solid(Rect2(width, -260.0, 40.0, 720.0))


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


func _spawn_enemy(def: Dictionary) -> void:
    var e := DummyEnemy.new()
    e.ranged = str(def.get("kind", "melee")) == "ranged"
    e.position = Vector2(float(def.get("x", 100.0)), float(def.get("y", 215.0)))
    e.patrol_min_x = float(def.get("min_x", -1000000000.0))
    e.patrol_max_x = float(def.get("max_x", 1000000000.0))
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


# ───────────────────────────── 帧更新 ─────────────────────────────

func _process(delta: float) -> void:
    if (phase == Phase.COMBAT or phase == Phase.CLEARED) and not get_tree().paused:
        _run_time_sec += delta
    if _shrine_visuals != null and not _shrines.is_empty():
        _shrine_visuals.queue_redraw()
    if _ui == null or _player == null:
        return
    if phase == Phase.CLEARED and not get_tree().paused and _player.position.x >= room_width() - EXIT_ZONE:
        _ui.set_prompt("F · 进入下一间")
    elif (phase == Phase.COMBAT or phase == Phase.CLEARED) and not get_tree().paused and _nearest_shrine_index() >= 0:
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
    if _player.position.y > FALL_Y and not _player.is_dead():
        _on_player_fell()


func _has_floor_support(pos: Vector2) -> bool:
    ## 只把真正踩在房间实体（地板 / 台阶）上的位置记为安全点，避免把空中坐标当成落点。
    return _safe_ground_at(pos).is_finite()


func _safe_ground_at(pos: Vector2) -> Vector2:
    ## 返回当前所站连续同高地面内的安全落点：向里收 32px，不把人放回刚蹭到的台沿。
    ## 多块同高且相连的地板先合并成一段；中间的真坑依然断开，不会跨坑取落点。
    var feet_y := pos.y + 17.0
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


# ───────────────────────────── 清场 / 奖励 ─────────────────────────────

func _alive_count() -> int:
    var n := 0
    for e in _enemies:
        if is_instance_valid(e) and not e.is_dead():
            n += 1
    return n


func _on_enemy_died(_pos: Vector2) -> void:
    if phase != Phase.COMBAT:
        return
    if _alive_count() > 0:
        return
    _on_room_cleared()


func _on_room_cleared() -> void:
    if phase != Phase.COMBAT:
        return
    phase = Phase.CLEARED
    _clear_projectiles()
    _backdrop.set_exit_open(true)
    var bonus := int(_room.get("clear_media", 0))
    if bonus > 0:
        GameState.add_spirit_media(bonus)
    if str(_room.get("reward", "")) == "item":
        _reward_context = "elite"
        _reward_extra_remaining = 0
        _open_item_reward()
    else:
        EventBus.run_event.emit("清场 · 灵媒 +%d · 右侧出口按 F" % bonus)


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
    if _reward_context == "event":
        _finish_run("cleared")
    else:
        phase = Phase.CLEARED
        _ui.hide_modal()
        _hud.visible = true
        get_tree().paused = false
        GameState.set_fire_paused(false)
        EventBus.run_event.emit("请灵已启 · 向右前往出口（F）")


# ───────────────────────────── 事件房 ─────────────────────────────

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
    elif cid == "incense_media":
        GameState.add_spirit_media(EVENT_MEDIA_ALT)
        _finish_run("cleared")
    elif cid == "rest_heal":
        _player.hp = mini(_player.max_hp, _player.hp + EVENT_HEAL)
        EventBus.player_health_changed.emit(_player.hp, _player.max_hp)
        _finish_run("cleared")
    else:
        _finish_run("cleared")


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


func get_enemies() -> Array[DummyEnemy]:
    return _enemies


func _try_exit() -> void:
    if phase != Phase.CLEARED or get_tree().paused:
        return
    if _player.position.x < room_width() - EXIT_ZONE:
        return
    if str(_room.get("kind", "combat")) == "event":
        return
    if room_index + 1 >= _rooms.size():
        return
    Sfx.play("door", -6.0, 1.05)
    _enter_room(room_index + 1)


func _finish_run(kind: String) -> void:
    if _settled:
        return
    _settled = true
    _finished_kind = kind
    phase = Phase.FINISHED
    _hud.visible = true
    get_tree().paused = true
    GameState.set_fire_paused(true)
    GameState.record_run_settlement(kind, room_index + 1, _run_time_sec)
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
            if phase == Phase.CLEARED and _player.position.x >= room_width() - EXIT_ZONE:
                _try_exit()
            else:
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
