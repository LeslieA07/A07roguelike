extends Node2D
class_name CombatText
## 战斗飘字：从世界坐标升起并淡出（拼刀、弹刀、硬直等反馈）。

const LIFETIME := 0.8
const RISE := 20.0

var text := ""
var color := Color.WHITE
var _t := 0.0
var _font: SystemFont


static func spawn(parent: Node, world_pos: Vector2, text_value: String, text_color: Color = Color.WHITE) -> void:
    if parent == null or not is_instance_valid(parent):
        return
    var label := CombatText.new()
    label.text = text_value
    label.color = text_color
    parent.add_child(label)
    label.global_position = world_pos


func _ready() -> void:
    z_index = 20
    _font = SystemFont.new()
    _font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC", "sans-serif"])


func _process(delta: float) -> void:
    _t += delta
    if _t >= LIFETIME:
        queue_free()
        return
    queue_redraw()


func _draw() -> void:
    if _font == null:
        return
    var k := clampf(_t / LIFETIME, 0.0, 1.0)
    var y := -RISE * k
    var alpha := 1.0 - k * k
    var pos := Vector2(-60.0, y)
    draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 3, Color(0.05, 0.04, 0.03, 0.85 * alpha))
    draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color(color.r, color.g, color.b, color.a * alpha))
