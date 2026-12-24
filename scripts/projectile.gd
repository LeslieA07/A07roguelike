extends Node2D
class_name Projectile
## 飞行物：顺面杖芒 / 贯穿杖芒（玩家）与敌人的投射物。
## 敌人的投射物命中玩家时，由 Player.receive_projectile 返回结果：
## "parried"（弹刀反射）/ "dodged"（无敌帧穿过）/ "perfect_block" / "blocked" / "hit"。

enum Team { PLAYER, ENEMY }
enum Kind { BOLT, BEAM, ORB, REFLECT }

const REFLECT_DAMAGE := 12.0

var team: int = Team.PLAYER
var kind: int = Kind.BOLT
var velocity := Vector2.ZERO
var damage := 10.0
var life := 1.0
var radius := 5.0
var pierce := false
var source_face := 0
var knockback := 60.0
var stagger := 0.0
var _hit: Dictionary = {}


func _ready() -> void:
    add_to_group("projectiles")
    z_index = 4
    queue_redraw()


func _physics_process(delta: float) -> void:
    global_position += velocity * delta
    life -= delta
    if life <= 0.0 or global_position.x < -24.0 or global_position.x > 504.0 or global_position.y < -24.0 or global_position.y > 294.0:
        queue_free()
        return
    if team == Team.PLAYER:
        _tick_player_side()
    else:
        _tick_enemy_side()


func _tick_player_side() -> void:
    for node in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(node):
            continue
        if _hit.has(node.get_instance_id()):
            continue
        var enemy := node as Node2D
        if enemy == null:
            continue
        if absf(enemy.global_position.y - global_position.y) > 24.0:
            continue
        if absf(enemy.global_position.x - global_position.x) > radius + 12.0:
            continue
        if node.has_method("is_dead") and node.is_dead():
            continue
        if not node.has_method("take_damage"):
            continue
        _hit[node.get_instance_id()] = true
        var dir := 1 if velocity.x >= 0.0 else -1
        node.take_damage(int(round(damage)), dir, knockback, source_face)
        if stagger > 0.0 and node.has_method("stagger") and not (node.has_method("is_dead") and node.is_dead()):
            node.stagger(stagger)
        Sfx.play("hit", -6.0, 0.95 if kind == Kind.BOLT else 0.84)
        if kind == Kind.BOLT:
            Juice.hitstop(0.025)
            Juice.shake(1.0, 0.08)
        else:
            Juice.hitstop(0.05)
            Juice.shake(2.0, 0.12)
        if not pierce:
            queue_free()
            return


func _tick_enemy_side() -> void:
    var player: Node = get_tree().get_first_node_in_group("player")
    if player == null:
        return
    if player.has_method("is_dead") and player.is_dead():
        return
    var ppos: Vector2 = player.global_position
    if absf(ppos.x - global_position.x) > radius + 9.0 or absf(ppos.y - global_position.y) > 20.0:
        return
    if not player.has_method("receive_projectile"):
        return
    var result := str(player.receive_projectile(self))
    match result:
        "parried":
            reflect(int(player.face))
        "dodged":
            pass
        _:
            queue_free()


func reflect(new_face: int) -> void:
    team = Team.PLAYER
    kind = Kind.REFLECT
    velocity = -velocity
    damage = maxf(damage, REFLECT_DAMAGE)
    source_face = new_face
    life = maxf(life, 0.9)
    pierce = false
    _hit.clear()
    queue_redraw()


func _draw() -> void:
    match kind:
        Kind.BOLT:
            draw_circle(Vector2.ZERO, 4.5, Color(1.0, 0.86, 0.45, 0.22))
            draw_rect(Rect2(-6.0, -1.5, 12.0, 3.0), Color(1.0, 0.90, 0.55))
            draw_rect(Rect2(-2.0, -1.5, 4.0, 3.0), Color(1.0, 1.0, 0.90))
        Kind.BEAM:
            draw_circle(Vector2.ZERO, 6.0, Color(1.0, 0.90, 0.55, 0.22))
            draw_rect(Rect2(-13.0, -2.0, 26.0, 4.0), Color(1.0, 0.85, 0.40, 0.88))
            draw_rect(Rect2(-11.0, -1.0, 22.0, 2.0), Color(1.0, 0.98, 0.86))
        Kind.ORB:
            draw_circle(Vector2.ZERO, 5.0, Color(0.62, 0.24, 0.48))
            draw_arc(Vector2.ZERO, 7.0, 0.0, TAU, 14, Color(0.90, 0.45, 0.65, 0.65), 1.0)
        Kind.REFLECT:
            draw_circle(Vector2.ZERO, 5.0, Color(0.95, 0.65, 0.30))
            draw_circle(Vector2.ZERO, 2.0, Color(1.0, 0.96, 0.82))
            draw_arc(Vector2.ZERO, 7.5, 0.0, TAU, 14, Color(1.0, 0.92, 0.70, 0.85), 1.5)
