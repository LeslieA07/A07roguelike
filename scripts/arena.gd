extends Node2D
class_name GrayboxArena
## 灰盒测试场：一块平地 + 三个近战假人 + 一个投掷假人 + 一扇出口门。

const DOOR_X := 436.0

var player: Player
var _font: SystemFont
var _bots_passive := false


func _ready() -> void:
    _font = SystemFont.new()
    _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])
    _build_static()
    player = Player.new()
    player.position = Vector2(80, 210)
    add_child(player)
    for x in [250.0, 302.0, 354.0]:
        var enemy := DummyEnemy.new()
        enemy.position = Vector2(float(x), 210.0)
        add_child(enemy)
    # 远程投掷假人：发射可被逆面弹刀反射的飞行物
    var caster := DummyEnemy.new()
    caster.ranged = true
    caster.speed = 38.0
    caster.position = Vector2(414.0, 210.0)
    add_child(caster)
    if _bots_passive:
        set_bots_passive(true)
    queue_redraw()


func _build_static() -> void:
    var floor_body := StaticBody2D.new()
    floor_body.collision_layer = 1
    floor_body.collision_mask = 0
    var floor_shape := RectangleShape2D.new()
    floor_shape.size = Vector2(480, 32)
    var floor_col := CollisionShape2D.new()
    floor_col.shape = floor_shape
    floor_col.position = Vector2(240, 254)
    floor_body.add_child(floor_col)
    add_child(floor_body)

    for x in [-8.0, 488.0]:
        var wall := StaticBody2D.new()
        wall.collision_layer = 1
        wall.collision_mask = 0
        var wall_shape := RectangleShape2D.new()
        wall_shape.size = Vector2(16, 270)
        var wall_col := CollisionShape2D.new()
        wall_col.shape = wall_shape
        wall_col.position = Vector2(float(x), 135.0)
        wall.add_child(wall_col)
        add_child(wall)


func is_at_exit(px: float) -> bool:
    return px > DOOR_X


func are_bots_passive() -> bool:
    return _bots_passive


func set_bots_passive(passive: bool) -> void:
    ## 测试用总开关：定身全部假人并收掉已射出的敌方光弹；玩家方飞行物不受影响。
    _bots_passive = passive
    if not is_inside_tree():
        return
    for node in get_tree().get_nodes_in_group("enemies"):
        var enemy := node as DummyEnemy
        if enemy != null:
            enemy.set_ai_frozen(passive)
    if passive:
        for node in get_tree().get_nodes_in_group("projectiles"):
            var projectile := node as Projectile
            if projectile != null and projectile.team == Projectile.Team.ENEMY:
                projectile.set_physics_process(false)
                projectile.queue_free()


func _draw() -> void:
    # 背景
    draw_rect(Rect2(0, 0, 480, 270), Color("141210"))
    # 彩窗
    for i in 3:
        var wx := 60.0 + i * 90.0
        draw_rect(Rect2(wx, 44, 52, 116), Color("1d1a24"))
        draw_rect(Rect2(wx + 4, 52, 44, 48), Color("2e4a52"))
        draw_rect(Rect2(wx + 4, 104, 20, 52), Color("5a3a22"))
        draw_rect(Rect2(wx + 28, 104, 20, 52), Color("6b4a1e"))
        draw_arc(Vector2(wx + 26, 44), 26.0, PI, TAU, 16, Color("1d1a24"), 6.0)
    # 祭坛剪影
    draw_rect(Rect2(200, 160, 80, 16), Color("2a2320"))
    draw_rect(Rect2(212, 144, 56, 16), Color("332a25"))
    draw_rect(Rect2(226, 128, 28, 16), Color("3d322b"))
    for cx in [214.0, 240.0, 266.0]:
        draw_rect(Rect2(float(cx) - 1.0, 116, 2, 12), Color("c9bfa8"))
        draw_rect(Rect2(float(cx) - 1.0, 112, 2, 4), Color("e8b44a"))
    # 地板
    draw_rect(Rect2(0, 238, 480, 32), Color("231d19"))
    draw_rect(Rect2(0, 238, 480, 2), Color("4a3d33"))
    # 出口门
    draw_rect(Rect2(452, 176, 24, 62), Color("0b0a09"))
    draw_rect(Rect2(452, 176, 24, 62), Color("6b5a3c"), false, 2.0)
    draw_circle(Vector2(458, 208), 1.5, Color("c9a24a"))
    draw_string(_font, Vector2(440, 168), "出口", HORIZONTAL_ALIGNMENT_CENTER, 48, 9, Color("bfa878"))
