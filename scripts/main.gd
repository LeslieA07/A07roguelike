extends Node2D
## 灰盒测试场的装配与一局结算。

var _arena: GrayboxArena
var _finished := false
var _kills := 0
var _total_enemies := 0


func _ready() -> void:
    GameState.reset_run()
    _arena = GrayboxArena.new()
    add_child(_arena)
    add_child(GrayboxHud.new())
    _total_enemies = get_tree().get_nodes_in_group("enemies").size()
    _arena.player.died.connect(_on_player_died)
    EventBus.enemy_died.connect(_on_enemy_died)


func _on_player_died() -> void:
    _finish("你死了 — 香火已入账。按 R 重新开始")


func _on_enemy_died(_world_position: Vector2) -> void:
    _kills += 1
    if _kills >= _total_enemies and not _finished:
        _finish("考场清空 — 香火已入账。按 R 再来一局")


func _finish(text: String) -> void:
    if _finished:
        return
    _finished = true
    GameState.settle_run()
    EventBus.run_event.emit(text)


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("restart"):
        get_tree().call_deferred("reload_current_scene")
    elif event.is_action_pressed("interact") and not _finished:
        if is_instance_valid(_arena) and _arena.is_at_exit(_arena.player.global_position.x):
            _finish("你离开了。祭坛还在那里。按 R 重新开始")
