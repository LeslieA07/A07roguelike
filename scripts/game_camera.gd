extends Camera2D
class_name GameCamera
## 灰盒镜头：固定取景整个 480×270 房间，只负责轻震。
## 震动按真实时间衰减（命中停顿期间也不会卡住），并按整像素取整，避免像素画面发虚。

const BASE_POSITION := Vector2(240.0, 135.0)

var _shake_end_ms := 0
var _shake_total_ms := 1
var _shake_strength := 0.0


func _ready() -> void:
	position = BASE_POSITION
	offset = Vector2.ZERO
	make_current()


func shake(strength: float, duration: float) -> void:
	var now := Time.get_ticks_msec()
	var total := maxi(1, int(duration * 1000.0))
	var end_ms := now + total
	if now >= _shake_end_ms:
		_shake_strength = strength
		_shake_total_ms = total
		_shake_end_ms = end_ms
	else:
		# 已有震动时取更强的那次，并延长到更晚的结束时间
		_shake_strength = maxf(_shake_strength, strength)
		_shake_total_ms = maxi(_shake_total_ms, end_ms - now)
		_shake_end_ms = maxi(_shake_end_ms, end_ms)


func is_shaking() -> bool:
	return Time.get_ticks_msec() < _shake_end_ms


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var remaining := _shake_end_ms - now
	if remaining <= 0:
		offset = Vector2.ZERO
		return
	var ratio := clampf(float(remaining) / float(maxi(1, _shake_total_ms)), 0.0, 1.0)
	var offset_f := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength * ratio
	# 整像素取整：像素画面在亚像素位移下会抖动发虚
	offset = Vector2(roundf(offset_f.x), roundf(offset_f.y))
