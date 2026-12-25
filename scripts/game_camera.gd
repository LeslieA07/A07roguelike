extends Camera2D
class_name GameCamera
## 灰盒镜头：固定取景整个 480×270 房间，只负责轻震。
## 用低频阻尼摆动代替逐帧随机白噪声：约 5–6.5 Hz、真实时间衰减、整像素取整。
## 每次冲击只摆一到两下就收住，避免连续命中时镜头高频乱颤。

const BASE_POSITION := Vector2(240.0, 135.0)
const SHAKE_FREQ_X := 34.0
const SHAKE_FREQ_Y := 41.0

var _shake_end_ms := 0
var _shake_total_ms := 1
var _shake_strength := 0.0
var _shake_serial := 0
## 第一章：横向滚动跟随。灰盒房不调用 follow_target，保持固定 480×270 取景。
var _follow_enabled := false
var _follow_target: Node2D
var _follow_min_x := 240.0
var _follow_max_x := 240.0


func _ready() -> void:
	position = BASE_POSITION
	offset = Vector2.ZERO
	make_current()


func shake(strength: float, duration: float) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	var now := Time.get_ticks_msec()
	var total := maxi(1, int(duration * 1000.0))
	var end_ms := now + total
	# 更重或已结束的冲击接管本次摆动；较轻的余震不会打断正在展开的主震。
	if now >= _shake_end_ms or strength >= _shake_strength:
		_shake_strength = strength
		_shake_total_ms = total
		_shake_end_ms = end_ms
		_shake_serial += 1


func is_shaking() -> bool:
	return Time.get_ticks_msec() < _shake_end_ms


func follow_target(target: Node2D, room_width: float) -> void:
	_follow_enabled = target != null
	_follow_target = target
	_follow_min_x = 240.0
	_follow_max_x = maxf(room_width - 240.0, 240.0)
	snap_to_follow()


func snap_to_follow() -> void:
	if not _follow_enabled or _follow_target == null or not is_instance_valid(_follow_target):
		return
	position = Vector2(roundf(clampf(_follow_target.global_position.x, _follow_min_x, _follow_max_x)), BASE_POSITION.y)


func follow_enabled() -> bool:
	return _follow_enabled


func _shake_envelope(now: int) -> float:
	if now >= _shake_end_ms:
		return 0.0
	var remaining := clampf(float(_shake_end_ms - now) / float(maxi(1, _shake_total_ms)), 0.0, 1.0)
	return remaining * (0.60 + 0.40 * remaining)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _follow_enabled and _follow_target != null and is_instance_valid(_follow_target):
		position = Vector2(roundf(clampf(_follow_target.global_position.x, _follow_min_x, _follow_max_x)), BASE_POSITION.y)
	var remaining := _shake_end_ms - now
	if remaining <= 0:
		offset = Vector2.ZERO
		return
	var elapsed := float(maxi(_shake_total_ms - remaining, 0)) / 1000.0
	var env := _shake_envelope(now)
	var serial := float(_shake_serial)
	var side := 1.0 if _shake_serial % 2 == 0 else -1.0
	var wave_x := (cos(elapsed * SHAKE_FREQ_X) * 0.76 + sin(elapsed * 21.0 + serial * 0.7) * 0.24) * side
	var wave_y := cos(elapsed * SHAKE_FREQ_Y + serial * 0.55) * 0.66 + sin(elapsed * 25.0 + serial * 0.35) * 0.20
	var offset_f := Vector2(wave_x, wave_y * 0.78) * _shake_strength * env
	# 整像素取整：像素画面在亚像素位移下会抖动发虚
	offset = Vector2(roundf(offset_f.x), roundf(offset_f.y))
