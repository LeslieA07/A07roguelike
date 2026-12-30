extends Node2D
class_name Home
## 主页（标题主菜单）：极简邪教朋克《祭品》。
## 键盘：↑/↓ 或 W/S 选择，Enter/空格确认，Q 切换顺/逆面氛围，F11/Alt+Enter 全屏。
## 鼠标：悬停选择、左键点击。
## 彩蛋：左下角有一扇没有标记、没有引导的门，点它 →「你离开了。祭坛还在那里。」

const START_SCENE := "res://scenes/hub.tscn"
const HOME_SCENE := "res://scenes/home.tscn"
const TITLE_LOGO_PATH := "res://assets/ui/title_logo.png"
const HOME_BGM_PATH := "res://assets/audio/home_bgm.mp3"
const BGM_TARGET_LINEAR := 0.72
const BGM_HELP_LINEAR := 0.42
const BGM_FADE_IN_RATE := 1.4
const MENU_LABELS: Array[String] = ["开始朝圣", "操作说明", "离开祭坛"]

const MENU_CENTER_X := 240.0
const MENU_FIRST_Y := 168.0
const MENU_STEP_Y := 20.0
const MENU_HIT_TOP := 13.0
const MENU_HIT_HEIGHT := 20.0
const MENU_HIT_HALF_WIDTH := 68.0

const FADE_START_TIME := 0.38
const FADE_QUIT_TIME := 0.42
const DOOR_FADE_TIME := 0.45
const DOOR_TEXT_MIN_TIME := 0.8
const DOOR_RETURN_FADE_TIME := 0.5
const CAME_BACK_TIME := 3.6

## 当前灰盒测试场里真正可按出来的操作（含顺面双段蓄力 / 逆面蓄力突刺）。
const HELP_LINES: Array[String] = [
	"移动 A/D ←→  跳跃 空格  冲刺 Shift  换面 Q  交互 F  重开 R",
	"普攻/重击  鼠标左键 或 J：点按普攻，长按蓄力",
	"顺面：先挥斧，随后蓄力；一/二段闪光，二段伤害最高",
	"　　　蓄力中仍可移动但会减速 · E 杖芒贯穿",
	"逆面：长按立刻蓄力（红光）并加速拖尾；松开向前突刺",
	"　　　下一刀强化；右键/K 弹刀 · E 旋刃",
	"偏执每 2.5 秒 +1 层（上限 5）；换面清空内爆；Esc 回大厅",
]
const HELP_NOTE_LINES: Array[String] = [
	"蓄力条在右上：顺面一/二段闪金光，逆面成形闪红光",
	"蓄力时角色与界面会抖；逆面拖尾加速，重击/强化斩震屏",
	"弹刀可弹近战/飞行物，按空硬直；完美格挡 0.18 秒 +4 祭品",
	"大厅：A/D 走动，F 交互，Q 翻面；找老祭司领恩典、小贩买赎罪券",
	"灰盒：B 定身 / 恢复全部假人（原地不动、不攻击）",
]

enum Phase { IDLE, HELP, FADING_START, FADING_QUIT, DOOR_FADE_OUT, DOOR_TEXT, DOOR_FADE_IN }

var phase: int = Phase.IDLE
var selected: int = 0
var phase_time: float = 0.0
var fade: float = 0.0
var came_back_timer: float = 0.0

var backdrop: HomeBackdrop
var _overlay: Overlay
var _last_mouse := Vector2(-1.0, -1.0)
var _logo_tex: Texture2D
var _font_bold: SystemFont
var _font_body: SystemFont
var _bgm_player: AudioStreamPlayer
var _bgm_linear: float = 0.0


func _ready() -> void:
	Juice.reset()
	_build_fonts()
	if ResourceLoader.exists(TITLE_LOGO_PATH):
		_logo_tex = load(TITLE_LOGO_PATH) as Texture2D
	backdrop = HomeBackdrop.new()
	add_child(backdrop)
	_overlay = Overlay.new()
	_overlay.home = self
	add_child(_overlay)
	_setup_bgm()
	if GameState.left_through_door:
		came_back_timer = CAME_BACK_TIME
	# 开局时鼠标停在哪里都不抢走默认选中项；鼠标一动才开始悬停选择。
	_last_mouse = get_viewport().get_mouse_position()


func _exit_tree() -> void:
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _setup_bgm() -> void:
	var stream: AudioStream = null
	if ResourceLoader.exists(HOME_BGM_PATH):
		stream = load(HOME_BGM_PATH) as AudioStream
	elif FileAccess.file_exists(HOME_BGM_PATH):
		stream = AudioStreamMP3.load_from_file(HOME_BGM_PATH)
	if stream == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "HomeBgm"
	_bgm_player.bus = &"Master"
	_bgm_player.stream = stream
	_bgm_linear = 0.06
	_apply_bgm_volume(_bgm_linear)
	add_child(_bgm_player)
	_bgm_player.play()


func _apply_bgm_volume(linear_val: float) -> void:
	if _bgm_player == null:
		return
	var clamped := clampf(linear_val, 0.0, 1.0)
	_bgm_player.volume_db = -80.0 if clamped <= 0.001 else linear_to_db(clamped)


func _update_bgm(delta: float) -> void:
	if _bgm_player == null:
		return
	var dt := maxf(delta, 0.0)
	match phase:
		Phase.IDLE:
			_bgm_linear = move_toward(_bgm_linear, BGM_TARGET_LINEAR, BGM_FADE_IN_RATE * dt)
		Phase.HELP:
			_bgm_linear = move_toward(_bgm_linear, BGM_HELP_LINEAR, 2.4 * dt)
		Phase.FADING_START, Phase.FADING_QUIT, Phase.DOOR_FADE_OUT, Phase.DOOR_FADE_IN:
			_bgm_linear = BGM_TARGET_LINEAR * (1.0 - clampf(fade, 0.0, 1.0))
		Phase.DOOR_TEXT:
			_bgm_linear = 0.0
	_apply_bgm_volume(_bgm_linear)


func is_bgm_playing() -> bool:
	return _bgm_player != null and _bgm_player.playing


func is_bgm_looping() -> bool:
	return _bgm_player != null and (_bgm_player.stream is AudioStreamMP3) and (_bgm_player.stream as AudioStreamMP3).loop


func bgm_linear_volume() -> float:
	return _bgm_linear


func _build_fonts() -> void:
	_font_bold = _make_font(true)
	_font_body = _make_font(false)


func _make_font(bold: bool) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft YaHei", "SimHei", "Noto Sans SC", "Noto Sans CJK SC", "PingFang SC", "sans-serif",
	])
	f.font_weight = 700 if bold else 400
	return f


func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	var is_fs := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _toggle_backdrop_face() -> void:
	backdrop.defiant_mode = not backdrop.defiant_mode
	Sfx.play("offering", -14.0, 0.85 if backdrop.defiant_mode else 1.18)


func _menu_display_label(index: int) -> String:
	if index == 0 and (GameState.runs_started > 0 or GameState.altar_level > 0):
		return "重返祭坛"
	return MENU_LABELS[index]


# ---------------------------------------------------------------- 每帧推进

func _process(delta: float) -> void:
	phase_time += delta
	came_back_timer = maxf(came_back_timer - delta, 0.0)
	backdrop.dim_target = 1.0 if phase == Phase.HELP else 0.0
	match phase:
		Phase.IDLE:
			_update_hover()
			fade = 0.0
		Phase.HELP:
			backdrop.door_hovered = false
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
			fade = 0.0
		Phase.FADING_START:
			backdrop.door_hovered = false
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
			fade = clampf(phase_time / FADE_START_TIME, 0.0, 1.0)
			if phase_time >= FADE_START_TIME:
				_enter_start_scene()
		Phase.FADING_QUIT:
			backdrop.door_hovered = false
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
			fade = clampf(phase_time / FADE_QUIT_TIME, 0.0, 1.0)
			if phase_time >= FADE_QUIT_TIME:
				get_tree().quit()
		Phase.DOOR_FADE_OUT:
			backdrop.door_hovered = false
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
			fade = clampf(phase_time / DOOR_FADE_TIME, 0.0, 1.0)
			if phase_time >= DOOR_FADE_TIME:
				phase = Phase.DOOR_TEXT
				phase_time = 0.0
				fade = 1.0
		Phase.DOOR_TEXT:
			backdrop.door_hovered = false
			fade = 1.0
		Phase.DOOR_FADE_IN:
			backdrop.door_hovered = false
			fade = 1.0 - clampf(phase_time / DOOR_RETURN_FADE_TIME, 0.0, 1.0)
			if phase_time >= DOOR_RETURN_FADE_TIME:
				phase = Phase.IDLE
				phase_time = 0.0
				fade = 0.0
				came_back_timer = CAME_BACK_TIME
	_update_bgm(delta)


func _update_hover() -> void:
	var mouse := get_viewport().get_mouse_position()
	backdrop.door_hovered = HomeBackdrop.DOOR_CLICK_RECT.has_point(mouse)
	var idx := item_at(mouse)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if (backdrop.door_hovered or idx >= 0) else Input.CURSOR_ARROW)
	if mouse.is_equal_approx(_last_mouse):
		return
	_last_mouse = mouse
	if idx >= 0 and idx != selected:
		_select(idx, true)


func _enter_start_scene() -> void:
	get_tree().change_scene_to_file(START_SCENE)


# ---------------------------------------------------------------- 选择与激活

func get_menu_item_rect(index: int) -> Rect2:
	var baseline := MENU_FIRST_Y + index * MENU_STEP_Y
	return Rect2(MENU_CENTER_X - MENU_HIT_HALF_WIDTH, baseline - MENU_HIT_TOP, MENU_HIT_HALF_WIDTH * 2.0, MENU_HIT_HEIGHT)


func item_at(pos: Vector2) -> int:
	for i in MENU_LABELS.size():
		if get_menu_item_rect(i).has_point(pos):
			return i
	return -1


func _select(index: int, with_sound: bool = true) -> void:
	index = wrapi(index, 0, MENU_LABELS.size())
	if index == selected:
		return
	selected = index
	if with_sound:
		Sfx.play("warn", -22.0, 1.25 + selected * 0.06)


func _move_selection(dir: int) -> void:
	_select(selected + dir)


func _confirm() -> void:
	match selected:
		0:
			_begin_start()
		1:
			_open_help()
		2:
			_begin_quit()


func _begin_start() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.FADING_START
	phase_time = 0.0
	Sfx.play("offering", -5.0, 1.05)


func _begin_quit() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.FADING_QUIT
	phase_time = 0.0
	Sfx.play("door", -6.0, 0.9)


func _open_help() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.HELP
	phase_time = 0.0
	Sfx.play("offering", -10.0, 1.15)


func _close_help() -> void:
	if phase != Phase.HELP:
		return
	phase = Phase.IDLE
	phase_time = 0.0
	Sfx.play("warn", -24.0, 0.9)


func _begin_door_leave() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.DOOR_FADE_OUT
	phase_time = 0.0
	backdrop.door_hovered = false
	Sfx.play("door", -4.0, 0.85)


func _continue_from_door_text() -> void:
	if phase != Phase.DOOR_TEXT or phase_time < DOOR_TEXT_MIN_TIME:
		return
	phase = Phase.DOOR_FADE_IN
	phase_time = 0.0
	GameState.record_door_leave()
	Sfx.play("offering", -12.0, 0.88)


func _handle_click(pos: Vector2) -> void:
	if HomeBackdrop.DOOR_CLICK_RECT.has_point(pos):
		_begin_door_leave()
		return
	var idx := item_at(pos)
	if idx >= 0:
		selected = idx
		_confirm()


func _is_key(key: InputEventKey, code: Key) -> bool:
	return key.keycode == code or key.physical_keycode == code


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k_global := event as InputEventKey
		if k_global.pressed and not k_global.echo:
			if _is_key(k_global, KEY_F11) or (k_global.alt_pressed and _is_key(k_global, KEY_ENTER)):
				_toggle_fullscreen()
				return
	match phase:
		Phase.IDLE:
			if event is InputEventKey:
				var key := event as InputEventKey
				if key.pressed and not key.echo:
					if key.is_action_pressed("ui_up") or _is_key(key, KEY_W):
						_move_selection(-1)
						_last_mouse = get_viewport().get_mouse_position()
					elif key.is_action_pressed("ui_down") or _is_key(key, KEY_S):
						_move_selection(1)
						_last_mouse = get_viewport().get_mouse_position()
					elif _is_key(key, KEY_Q):
						_toggle_backdrop_face()
					elif key.is_action_pressed("ui_accept") or _is_key(key, KEY_ENTER) or _is_key(key, KEY_KP_ENTER) or _is_key(key, KEY_SPACE):
						_confirm()
			elif event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					_handle_click(mb.position)
		Phase.HELP:
			if event is InputEventKey:
				var key2 := event as InputEventKey
				if key2.pressed and not key2.echo:
					if key2.is_action_pressed("ui_cancel") or _is_key(key2, KEY_ESCAPE) or key2.is_action_pressed("ui_accept") or _is_key(key2, KEY_ENTER) or _is_key(key2, KEY_KP_ENTER) or _is_key(key2, KEY_SPACE):
						_close_help()
			elif event is InputEventMouseButton:
				var mb2 := event as InputEventMouseButton
				if mb2.pressed and mb2.button_index == MOUSE_BUTTON_LEFT:
					_close_help()
		Phase.DOOR_TEXT:
			if event is InputEventKey:
				var key3 := event as InputEventKey
				if key3.pressed and not key3.echo:
					_continue_from_door_text()
			elif event is InputEventMouseButton:
				var mb3 := event as InputEventMouseButton
				if mb3.pressed and mb3.button_index == MOUSE_BUTTON_LEFT:
					_continue_from_door_text()


# ---------------------------------------------------------------- 叠加层（像素 Logo / 极简菜单 / 帮助 / 黑屏）

class Overlay extends Node2D:
	var home: Home

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if home.phase == Home.Phase.DOOR_TEXT:
			_draw_door_text()
			return
		_draw_title()
		if home.phase == Home.Phase.HELP:
			_draw_help()
		else:
			_draw_menu()
		_draw_footer()
		if home.came_back_timer > 0.0:
			_draw_came_back()
		if home.fade > 0.0:
			draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, clampf(home.fade, 0.0, 1.0)))

	func _text(font: Font, text: String, cx: float, baseline: float, size: int, color: Color, outline_size: int = 0, outline_color: Color = Color.BLACK) -> void:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := Vector2(roundf(cx - width * 0.5), baseline)
		if outline_size > 0:
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_size, outline_color)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

	func _draw_title() -> void:
		var b := home.backdrop.defiant_blend
		if home._logo_tex != null:
			var sz := home._logo_tex.get_size()
			var lx := roundf(Home.MENU_CENTER_X - sz.x * 0.5)
			var ly := 34.0
			var tint := Color.WHITE.lerp(Color(1.0, 0.86, 0.83), b)
			draw_texture(home._logo_tex, Vector2(lx, ly), tint)
		else:
			_text(home._font_bold, "祭 品", Home.MENU_CENTER_X, 78.0, 30, HomeBackdrop.COL_BONE, 1, Color(0.04, 0.03, 0.03))

		var sub := "O F F E R I N G"
		var sub_col := Color(0.76, 0.70, 0.58, 0.82).lerp(Color(0.84, 0.56, 0.54, 0.86), b)
		_text(home._font_body, sub, Home.MENU_CENTER_X, 102.0, 7, sub_col, 1, Color(0.04, 0.03, 0.03, 0.8))
		var sub_w := home._font_body.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 7).x
		var left_line := Color(0.83, 0.64, 0.27, 0.42 - 0.18 * b)
		var right_line := Color(0.79, 0.22, 0.21, 0.30 + 0.30 * b)
		draw_rect(Rect2(roundf(Home.MENU_CENTER_X - sub_w * 0.5 - 30.0), 99.0, 22.0, 1.0), left_line)
		draw_rect(Rect2(roundf(Home.MENU_CENTER_X + sub_w * 0.5 + 8.0), 99.0, 22.0, 1.0), right_line)

	func _draw_menu() -> void:
		var t := home.backdrop.time
		var b := home.backdrop.defiant_blend
		var accent := HomeBackdrop.COL_GOLD.lerp(HomeBackdrop.COL_CRIMSON, b)
		var core := Color("fff0c2").lerp(Color("ffc2b8"), b)
		for i in Home.MENU_LABELS.size():
			var baseline := Home.MENU_FIRST_Y + i * Home.MENU_STEP_Y
			var shown := _spaced(home._menu_display_label(i))
			var is_sel := i == home.selected
			if is_sel:
				var pulse := 0.72 + 0.28 * sin(t * 3.0)
				var w := home._font_bold.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
				var sel_col := Color("f6ecda").lerp(Color("ffdad4"), b)
				_text(home._font_bold, shown, Home.MENU_CENTER_X, baseline, 12, sel_col, 1, Color(0.05, 0.04, 0.04, 0.9))
				# 极小的像素菱形光标（无边框、无下划线）
				var cx := roundf(Home.MENU_CENTER_X - w * 0.5 - 12.0)
				var cy := baseline - 4.0
				draw_circle(Vector2(cx, cy), 4.5, Color(accent.r, accent.g, accent.b, 0.14 * pulse))
				draw_colored_polygon(PackedVector2Array([
					Vector2(cx, cy - 3.0),
					Vector2(cx + 3.0, cy),
					Vector2(cx, cy + 3.0),
					Vector2(cx - 3.0, cy),
				]), accent)
				draw_rect(Rect2(cx - 1.0, cy - 1.0, 2.0, 2.0), core)
			else:
				_text(home._font_body, shown, Home.MENU_CENTER_X, baseline, 12, Color(0.56, 0.52, 0.46, 0.85), 1, Color(0.04, 0.03, 0.03, 0.75))

	func _spaced(label: String) -> String:
		var out := ""
		for i in label.length():
			if i > 0:
				out += " "
			out += label[i]
		return out

	func _draw_footer() -> void:
		# 不加横条，直接压在深黑石地上保持呼吸感
		var has_progress := GameState.runs_started > 0 or GameState.meta_offering > 0 or GameState.altar_level > 0
		if has_progress:
			var meta_text := "祭品 × %d" % GameState.meta_offering
			if GameState.altar_level > 0:
				meta_text += " · 坛位 %d" % GameState.altar_level
			draw_string(home._font_body, Vector2(14, 258), meta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.76, 0.69, 0.56, 0.72))
		draw_string(home._font_body, Vector2(0, 258), "↑ ↓   Enter   Q", HORIZONTAL_ALIGNMENT_RIGHT, 466, 8, Color(0.56, 0.52, 0.46, 0.45))
		draw_string(home._font_body, Vector2(0, 13), "v0.2", HORIZONTAL_ALIGNMENT_RIGHT, 468, 8, Color(0.56, 0.52, 0.46, 0.28))

	func _draw_came_back() -> void:
		var a := 1.0
		var t := home.came_back_timer
		if t > Home.CAME_BACK_TIME - 0.5:
			a = clampf((Home.CAME_BACK_TIME - t) / 0.5, 0.0, 1.0)
		elif t < 0.9:
			a = clampf(t / 0.9, 0.0, 1.0)
		_text(home._font_body, "你回来了。", Home.MENU_CENTER_X, 24.0, 11, Color(0.92, 0.86, 0.74, a), 1, Color(0.04, 0.03, 0.03, 0.8 * a))

	func _help_line_color(line: String, is_note: bool) -> Color:
		if line.begins_with("顺面") or line.contains("顺面一/二段"):
			return Color("efd296") if not is_note else Color("d9be82")
		if line.begins_with("逆面"):
			return Color("f0a098") if not is_note else Color("d88c86")
		if line.begins_with("偏执"):
			return Color("d6b2c4")
		if line.begins_with("灰盒"):
			return Color(0.58, 0.54, 0.48, 0.85)
		if is_note:
			return Color(0.74, 0.68, 0.58, 0.95)
		return Color(0.90, 0.86, 0.78)

	func _draw_help() -> void:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.66))
		var panel := Rect2(84, 18, 312, 234)
		draw_rect(panel, Color(0.065, 0.055, 0.050, 0.98))
		draw_rect(panel, Color("5a4932"), false, 1.0)
		draw_rect(Rect2(panel.position.x + 3, panel.position.y + 3, panel.size.x - 6, panel.size.y - 6), Color(0.36, 0.30, 0.22, 0.35), false, 1.0)
		_text(home._font_bold, "操作说明", 240.0, 44.0, 14, HomeBackdrop.COL_GOLD)
		draw_rect(Rect2(120, 50, 240, 1), Color(0.42, 0.35, 0.25, 0.45))
		draw_string(home._font_body, Vector2(102, 62), "基础与双面战斗", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.68, 0.60, 0.46, 0.85))
		var y := 75.0
		for line in Home.HELP_LINES:
			if line.begins_with("顺面"):
				draw_rect(Rect2(97, y - 6, 2, 7), HomeBackdrop.COL_GOLD)
			elif line.begins_with("逆面"):
				draw_rect(Rect2(97, y - 6, 2, 7), HomeBackdrop.COL_CRIMSON)
			draw_string(home._font_body, Vector2(104, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, _help_line_color(line, false))
			y += 13.0
		draw_rect(Rect2(102, y - 3, 276, 1), Color(0.42, 0.35, 0.25, 0.35))
		y += 9.0
		draw_string(home._font_body, Vector2(102, y), "机制提示与大厅", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.68, 0.60, 0.46, 0.85))
		y += 12.0
		for line in Home.HELP_NOTE_LINES:
			draw_string(home._font_body, Vector2(104, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, _help_line_color(line, true))
			y += 11.0
		_text(home._font_body, "按 Esc / Enter / 点击关闭", 240.0, 244.0, 8, Color(0.62, 0.58, 0.50, 0.85))

	func _draw_door_text() -> void:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.02, 0.018, 0.015))
		var t := home.phase_time
		var a := clampf(t / 0.6, 0.0, 1.0)
		_text(home._font_bold, "你离开了。祭坛还在那里。", Home.MENU_CENTER_X, 136.0, 14, Color(0.91, 0.86, 0.76, a), 1, Color(0.0, 0.0, 0.0, 0.6))
		if t >= Home.DOOR_TEXT_MIN_TIME:
			var hint_a := clampf((t - Home.DOOR_TEXT_MIN_TIME) / 0.5, 0.0, 1.0) * (0.6 + 0.3 * sin(home.backdrop.time * 3.0))
			_text(home._font_body, "按任意键 / 点击，回到这里", Home.MENU_CENTER_X, 160.0, 8, Color(0.62, 0.58, 0.50, hint_a))
