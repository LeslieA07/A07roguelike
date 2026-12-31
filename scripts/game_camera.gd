extends Camera2D
class_name GameCamera
## 灰盒与章节共用镜头（含防眩晕 2D 滚动优化）：
## - 灰盒测试场不调用 follow_target，固定取景 480×270，只负责低频阻尼轻震。
## - 第一章无缝 2D 大图防眩晕策略：
##   1. 平台吸附式 Y 轴锁定（Platform-Snapping Y）：平地单跳/跨坑腾空期间锁定纵向基准，
##      仅在角色落稳新高度平台、攀爬梯子、或跌出/跃出安全视野框时柔和升降，消除“蹦床颠簸”；
##   2. 宽擂台水平死区（±26px）与柔和阻尼：原地缠斗左右拉扯时镜头静止如擂台，持续跑图才平顺跟进；
##   3. 60Hz 物理同频步进 + 0.62px 整像素迟滞取整（Hysteresis）：消除高刷屏拍频重影与半像素边界跳闪；
##   4. 高速滚动期间自动收敛细碎轻震屏，保留重击/破招/受击主震感。

const BASE_POSITION := Vector2(240.0, 135.0)
const SHAKE_FREQ_X := 34.0
const SHAKE_FREQ_Y := 41.0

const FOLLOW_RATE_X := 9.5
const FOLLOW_RATE_Y := 7.5
const DEADZONE_X := 26.0
const DEADZONE_Y := 6.0
## 空中防颠簸窗口：平地单跳（净高约 56px < 62px）全程不拽动镜头 Y；下坠超 36px 立即跟进防盲落。
const AIR_CEILING_MARGIN := 62.0
const AIR_FLOOR_MARGIN := 36.0
const PIXEL_HYSTERESIS := 0.62

const PEEK_DELAY := 0.22
const PEEK_OFFSET_Y := 42.0
const PEEK_RATE := 9.0

var _shake_end_ms := 0
var _shake_total_ms := 1
var _shake_strength := 0.0
var _shake_serial := 0
var _shake_dir := Vector2.ZERO

var _follow_enabled := false
var _follow_target: Node2D
var _follow_min_x := 240.0
var _follow_max_x := 240.0
var _follow_min_y := 135.0
var _follow_max_y := 135.0
var _deadzone_x := 240.0
var _ground_anchor_y := 135.0
var _deadzone_y := 135.0
var _focus_pos := BASE_POSITION
var _snapped_px := BASE_POSITION
var _scroll_speed := 0.0
var _last_physics_frame := -1
var _peek_hold_t := 0.0
var _peek_offset_y := 0.0


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	position = BASE_POSITION
	offset = Vector2.ZERO
	make_current()


func shake(strength: float, duration: float, dir: Vector2 = Vector2.ZERO) -> void:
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
		_shake_dir = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.ZERO


func is_shaking() -> bool:
	return Time.get_ticks_msec() < _shake_end_ms


func last_shake_dir() -> Vector2:
	return _shake_dir


func shake_strength() -> float:
	return _shake_strength if is_shaking() else 0.0


func reset_shake() -> void:
	_shake_end_ms = 0
	_shake_strength = 0.0
	_shake_dir = Vector2.ZERO
	offset = Vector2.ZERO


func follow_target(target: Node2D, room_width: float, room_height: float = 270.0) -> void:
	_follow_enabled = target != null
	_follow_target = target
	_follow_min_x = 240.0
	_follow_max_x = maxf(room_width - 240.0, 240.0)
	_follow_min_y = 135.0
	_follow_max_y = maxf(room_height - 135.0, 135.0)
	snap_to_follow()


func snap_to_follow() -> void:
	if not _follow_enabled or _follow_target == null or not is_instance_valid(_follow_target):
		return
	_peek_hold_t = 0.0
	_peek_offset_y = 0.0
	_scroll_speed = 0.0
	var tp := _follow_target.global_position
	_deadzone_x = tp.x
	_ground_anchor_y = tp.y
	_deadzone_y = tp.y
	_focus_pos = Vector2(
		clampf(_deadzone_x, _follow_min_x, _follow_max_x),
		clampf(_deadzone_y, _follow_min_y, _follow_max_y)
	)
	_snapped_px = Vector2(roundf(_focus_pos.x), roundf(_focus_pos.y))
	position = _snapped_px


func follow_enabled() -> bool:
	return _follow_enabled


func peek_offset_y() -> float:
	return _peek_offset_y


func ground_anchor_y() -> float:
	return _ground_anchor_y


func _should_peek_down() -> bool:
	if get_tree() != null and get_tree().paused:
		return false
	if not Input.is_action_pressed("move_down") or Input.is_action_pressed("move_up"):
		return false
	if _follow_target is CharacterBody2D:
		var body := _follow_target as CharacterBody2D
		if not body.is_on_floor():
			return false
		if absf(body.velocity.x) > 8.0:
			return false
	if _follow_target.has_method("is_climbing") and bool(_follow_target.call("is_climbing")):
		return false
	return true


func _snap_axis_hysteresis(val: float, prev_px: float, settled: bool) -> float:
	if settled:
		return roundf(val)
	if absf(val - prev_px) >= PIXEL_HYSTERESIS:
		return roundf(val)
	return prev_px


func _update_vertical_anchor(target_y: float) -> void:
	if not (_follow_target is CharacterBody2D):
		_ground_anchor_y = target_y
		return
	var body := _follow_target as CharacterBody2D
	var climbing := _follow_target.has_method("is_climbing") and bool(_follow_target.call("is_climbing"))
	if body.is_on_floor() or climbing:
		_ground_anchor_y = target_y
	else:
		# 腾空期间锁定平台基准 Y：只有二段跳高出上限或竖井深坠越过底限时才柔和推拉锚点
		if target_y < _ground_anchor_y - AIR_CEILING_MARGIN:
			_ground_anchor_y = target_y + AIR_CEILING_MARGIN
		elif target_y > _ground_anchor_y + AIR_FLOOR_MARGIN:
			_ground_anchor_y = target_y - AIR_FLOOR_MARGIN


func _update_follow(delta: float) -> void:
	var dt := maxf(delta, 0.0)
	var target_pos := _follow_target.global_position

	# 水平宽擂台死区：小范围格斗拉扯不拽镜头
	var dx := target_pos.x - _deadzone_x
	if absf(dx) > DEADZONE_X:
		_deadzone_x = target_pos.x - signf(dx) * DEADZONE_X

	# 纵向平台吸附锚点 + 轻缓冲死区
	_update_vertical_anchor(target_pos.y)
	var dy := _ground_anchor_y - _deadzone_y
	if absf(dy) > DEADZONE_Y:
		_deadzone_y = _ground_anchor_y - signf(dy) * DEADZONE_Y

	# 地面静止按住下键微探
	var want_peek := 0.0
	if _should_peek_down():
		_peek_hold_t += dt
		if _peek_hold_t >= PEEK_DELAY:
			want_peek = PEEK_OFFSET_Y
	else:
		_peek_hold_t = 0.0
	var peek_alpha := 1.0 - exp(-PEEK_RATE * dt)
	_peek_offset_y = lerpf(_peek_offset_y, want_peek, peek_alpha)
	if absf(_peek_offset_y - want_peek) < 0.25:
		_peek_offset_y = want_peek

	var goal := Vector2(
		clampf(_deadzone_x, _follow_min_x, _follow_max_x),
		clampf(_deadzone_y + _peek_offset_y, _follow_min_y, _follow_max_y)
	)
	var prev_focus := _focus_pos
	var ax := 1.0 - exp(-FOLLOW_RATE_X * dt)
	var ay := 1.0 - exp(-FOLLOW_RATE_Y * dt)
	_focus_pos.x = lerpf(_focus_pos.x, goal.x, ax)
	_focus_pos.y = lerpf(_focus_pos.y, goal.y, ay)

	var settled_x := absf(_focus_pos.x - goal.x) < 0.25
	var settled_y := absf(_focus_pos.y - goal.y) < 0.25
	if settled_x:
		_focus_pos.x = goal.x
	if settled_y:
		_focus_pos.y = goal.y

	if dt > 0.0001:
		_scroll_speed = (_focus_pos - prev_focus).length() / dt
	else:
		_scroll_speed = 0.0

	_snapped_px = Vector2(
		_snap_axis_hysteresis(_focus_pos.x, _snapped_px.x, settled_x),
		_snap_axis_hysteresis(_focus_pos.y, _snapped_px.y, settled_y)
	)
	position = _snapped_px


func _physics_process(delta: float) -> void:
	_last_physics_frame = Engine.get_physics_frames()
	if _follow_enabled and _follow_target != null and is_instance_valid(_follow_target):
		_update_follow(delta)


func _shake_envelope(now: int) -> float:
	if now >= _shake_end_ms:
		return 0.0
	var remaining := clampf(float(_shake_end_ms - now) / float(maxi(1, _shake_total_ms)), 0.0, 1.0)
	return remaining * (0.60 + 0.40 * remaining)


func _process(delta: float) -> void:
	# 实机运行时由 _physics_process 与角色 60Hz 同频更新，杜绝高刷屏拍频微抖；
	# 若无头测试在未推进物理帧时直接调用 _process(dt)，则在此兼容代步进。
	if _follow_enabled and _follow_target != null and is_instance_valid(_follow_target):
		if Engine.get_physics_frames() != _last_physics_frame or delta > 0.0:
			if _last_physics_frame < 0:
				_update_follow(delta)
	var now := Time.get_ticks_msec()
	var remaining := _shake_end_ms - now
	if remaining <= 0:
		offset = Vector2.ZERO
		return
	var elapsed := float(maxi(_shake_total_ms - remaining, 0)) / 1000.0
	var env := _shake_envelope(now)
	# 镜头正在高速滚动时自动衰减细碎轻震屏（保留重受击与满蓄破招大震），减轻动晕叠加
	var motion_atten := 1.0
	if _follow_enabled and _scroll_speed > 28.0 and _shake_strength <= 2.5:
		motion_atten = 0.58
	var serial := float(_shake_serial)
	var side := 1.0 if _shake_serial % 2 == 0 else -1.0
	var offset_f := Vector2.ZERO
	if _shake_dir.length_squared() > 0.0001:
		# 方向性冲击震屏：首拍沿受击/挥砍/下砸方向瞬间推出，随后沿主轴阻尼回弹并带微幅正交余振
		var rem_ratio := clampf(float(remaining) / float(maxi(1, _shake_total_ms)), 0.0, 1.0)
		var kick := pow(rem_ratio, 2.2) * 0.52
		var along := kick + cos(elapsed * 38.0) * 0.56 * env
		var cross := sin(elapsed * 29.0 + serial * 0.6) * 0.24 * side * env
		var perp := Vector2(-_shake_dir.y, _shake_dir.x)
		offset_f = (_shake_dir * along + perp * cross) * _shake_strength * motion_atten
	else:
		var wave_x := (cos(elapsed * SHAKE_FREQ_X) * 0.76 + sin(elapsed * 21.0 + serial * 0.7) * 0.24) * side
		var wave_y := cos(elapsed * SHAKE_FREQ_Y + serial * 0.55) * 0.66 + sin(elapsed * 25.0 + serial * 0.35) * 0.20
		offset_f = Vector2(wave_x, wave_y * 0.78) * _shake_strength * env * motion_atten
	offset = Vector2(roundf(offset_f.x), roundf(offset_f.y))


func step_follow(delta: float) -> void:
	## 供自动化测试确定性推进镜头跟随步进。
	if _follow_enabled and _follow_target != null and is_instance_valid(_follow_target):
		_update_follow(delta)
