extends Node2D
## 灰盒测试场的装配与一局结算。

const HUB_SCENE := "res://scenes/hub.tscn"

var _arena: GrayboxArena
var _camera: GameCamera
var _finished := false
var _kills := 0
var _total_enemies := 0
var _run_time_sec := 0.0


func _ready() -> void:
    Juice.reset()
    _run_time_sec = 0.0
    GameState.reset_run()
    _camera = GameCamera.new()
    add_child(_camera)
    _arena = GrayboxArena.new()
    add_child(_arena)
    add_child(GrayboxHud.new())
    _total_enemies = get_tree().get_nodes_in_group("enemies").size()
    _arena.player.died.connect(_on_player_died)
    EventBus.enemy_died.connect(_on_enemy_died)
    EventBus.altar_offering.connect(_on_altar_offering)


func _process(delta: float) -> void:
    if not _finished:
        _run_time_sec += delta


func _on_player_died() -> void:
    _finish("躯壳报废 · 双臂已回收 · 焚值 +%d 已记账 · R 重开 · Esc 回大厅" % GameState.offering_total, "died")


func _on_enemy_died(_world_position: Vector2) -> void:
    _kills += 1
    Juice.shake(1.5, 0.1)
    if _kills >= _total_enemies and not _finished:
        _finish("考场清空 — 祭品已入账。R 再来一局 · Esc 回大厅", "cleared")


func _on_altar_offering(_total: int) -> void:
    ## 每满 100 祭品：全场眩晕一瞬，烛火（镜头）一震。
    if _finished:
        return
    for node in get_tree().get_nodes_in_group("enemies"):
        if node.has_method("stagger"):
            node.stagger(1.2)
    Juice.hitstop(0.06)
    Juice.shake(3.0, 0.22)
    Sfx.play("offering", -4.0)


func exit_scene() -> String:
    ## Esc 与局末离场回到的地方：大厅。
    return HUB_SCENE


func are_bots_passive() -> bool:
    return is_instance_valid(_arena) and _arena.are_bots_passive()


func _set_bots_passive(passive: bool) -> void:
    if not is_instance_valid(_arena) or _arena.are_bots_passive() == passive:
        return
    _arena.set_bots_passive(passive)
    EventBus.bots_passive_changed.emit(passive)


func _finish(text: String, kind: String = "") -> void:
    if _finished:
        return
    _finished = true
    GameState.record_run_settlement(kind, 1, _run_time_sec)
    EventBus.run_event.emit(text)


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("toggle_bots"):
        # B：灰盒假人定身 / 恢复，方便安静地测试玩家动作。
        _set_bots_passive(not are_bots_passive())
    elif event.is_action_pressed("restart"):
        get_tree().call_deferred("reload_current_scene")
    elif event.is_action_pressed("ui_cancel"):
        # Esc：回大厅（不结算，本局祭品不入账，和重开一致）。
        Sfx.play("door", -8.0, 1.05)
        get_tree().call_deferred("change_scene_to_file", HUB_SCENE)
    elif event.is_action_pressed("interact") and not _finished:
        if is_instance_valid(_arena) and _arena.is_at_exit(_arena.player.global_position.x):
            Sfx.play("door", -6.0)
            _finish("你离开了。祭坛还在那里。R 重开 · Esc 回大厅", "left")
