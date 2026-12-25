extends Node
## 手感工具：命中停顿 + 镜头震动 + HUD 抖动广播。
## 命中停顿用 Engine.time_scale 实现，用真实时间（msec）计时，避免被自身拖慢。

signal ui_shake_requested(strength: float, duration: float)

const HITSTOP_SCALE := 0.05

var _hitstop_end_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func hitstop(duration: float) -> void:
	if duration <= 0.0:
		return
	var now := Time.get_ticks_msec()
	_hitstop_end_ms = maxi(_hitstop_end_ms, now + int(duration * 1000.0))
	Engine.time_scale = HITSTOP_SCALE


func shake(strength: float, duration: float) -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var camera := viewport.get_camera_2d()
	if camera != null and camera.has_method("shake"):
		camera.shake(strength, duration)


## HUD 自己决定哪些模块跟着晃、晃多少像素；这里只广播冲击强度。
func ui_shake(strength: float, duration: float) -> void:
	if strength <= 0.0 or duration <= 0.0:
		return
	ui_shake_requested.emit(strength, duration)


func reset() -> void:
	_hitstop_end_ms = 0
	Engine.time_scale = 1.0


func is_hitstop_active() -> bool:
	return _hitstop_end_ms > Time.get_ticks_msec()


func _process(_delta: float) -> void:
	if _hitstop_end_ms > 0 and Time.get_ticks_msec() >= _hitstop_end_ms:
		_hitstop_end_ms = 0
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0
