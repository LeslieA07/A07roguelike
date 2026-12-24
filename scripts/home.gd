extends Node2D
class_name Home
## 主页（标题主菜单）：夜色祭坛上的《祭品》。
## 键盘：↑/↓ 或 W/S 选择，Enter/空格确认；鼠标：悬停选择、左键点击。
## 菜单三项：开始朝圣（进入祭坛大厅）/ 操作说明 / 离开祭坛。
## 彩蛋：左下角有一扇没有标记、没有引导的门，点它 →「你离开了。祭坛还在那里。」

const START_SCENE := "res://scenes/hub.tscn"
const HOME_SCENE := "res://scenes/home.tscn"
const MENU_LABELS: Array[String] = ["开始朝圣", "操作说明", "离开祭坛"]

const MENU_CENTER_X := 240.0
const MENU_FIRST_Y := 150.0
const MENU_STEP_Y := 20.0
const MENU_HIT_TOP := 13.0
const MENU_HIT_HEIGHT := 22.0
const MENU_HIT_HALF_WIDTH := 70.0

const FADE_START_TIME := 0.38
const FADE_QUIT_TIME := 0.42
const DOOR_FADE_TIME := 0.45
const DOOR_TEXT_MIN_TIME := 0.8
const DOOR_RETURN_FADE_TIME := 0.5
const CAME_BACK_TIME := 3.6

## 当前灰盒测试场里真正可按出来的操作（v0.2 力法杖 / 双刀重做后）。
const HELP_LINES: Array[String] = [
	"移动  A/D / ←→    跳跃  空格    冲刺  Shift    换面  Q",
	"普攻  鼠标左键 / J    长按左键 = 重击    交互  F    重开  R",
	"顺面：左键短程杖芒 · 长按斧击 · 右键/K 按住格挡 · E 杖芒贯穿",
	"逆面：左键双刀 · 长按重斩 · 右键/K 瞬发弹刀 · E 旋刃",
	"偏执每 2.5 秒 +1 层（上限 5），换面清空并内爆；局内 Esc 回大厅",
]
const HELP_NOTE_LINES: Array[String] = [
	"弹刀可弹近战与飞行物，按空硬直；拼刀双方各掉 4 血",
	"完美格挡 0.18 秒；弹刀 / 完美格挡成功 +4 祭品并硬直敌人",
	"大厅：A/D 走动，F 交互，Q 翻面；找老祭司领恩典、小贩买赎罪券",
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
var _font_title: SystemFont
var _font_bold: SystemFont
var _font_body: SystemFont


func _ready() -> void:
	Juice.reset()
	_build_fonts()
	backdrop = HomeBackdrop.new()
	add_child(backdrop)
	_overlay = Overlay.new()
	_overlay.home = self
	add_child(_overlay)
	if GameState.left_through_door:
		came_back_timer = CAME_BACK_TIME
	# 开局时鼠标停在哪里都不抢走默认选中项；鼠标一动才开始悬停选择。
	_last_mouse = get_viewport().get_mouse_position()


func _build_fonts() -> void:
	_font_title = SystemFont.new()
	_font_title.font_names = PackedStringArray([
		"STXingkai", "STKaiti", "KaiTi", "STSong", "SimSun", "Microsoft YaHei", "SimHei", "sans-serif",
	])
	_font_title.font_weight = 700
	_font_bold = _make_font(true)
	_font_body = _make_font(false)


func _make_font(bold: bool) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"Microsoft YaHei", "SimHei", "Noto Sans SC", "Noto Sans CJK SC", "PingFang SC", "sans-serif",
	])
	f.font_weight = 700 if bold else 400
	return f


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
			fade = 0.0
		Phase.FADING_START:
			backdrop.door_hovered = false
			fade = clampf(phase_time / FADE_START_TIME, 0.0, 1.0)
			if phase_time >= FADE_START_TIME:
				_enter_start_scene()
		Phase.FADING_QUIT:
			backdrop.door_hovered = false
			fade = clampf(phase_time / FADE_QUIT_TIME, 0.0, 1.0)
			if phase_time >= FADE_QUIT_TIME:
				get_tree().quit()
		Phase.DOOR_FADE_OUT:
			backdrop.door_hovered = false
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


func _update_hover() -> void:
	var mouse := get_viewport().get_mouse_position()
	backdrop.door_hovered = HomeBackdrop.DOOR_CLICK_RECT.has_point(mouse)
	if mouse.is_equal_approx(_last_mouse):
		return
	_last_mouse = mouse
	var idx := item_at(mouse)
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
	## 点那扇没有标记的门：直接离开，不确认、不解释。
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
	GameState.left_through_door = true
	GameState.save_meta()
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


# ---------------------------------------------------------------- 叠加层（标题 / 菜单 / 帮助 / 黑屏）

class Overlay extends Node2D:
	var home: Home

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var is_door_text := home.phase == Home.Phase.DOOR_TEXT
		if not is_door_text:
			_draw_title()
			if home.phase == Home.Phase.HELP:
				_draw_help()
			else:
				_draw_menu()
			_draw_bottom_bar()
			_draw_version()
			if home.came_back_timer > 0.0:
				_draw_came_back()
			if home.fade > 0.0:
				draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, clampf(home.fade, 0.0, 1.0)))
		else:
			_draw_door_text()

	func _ellipse(center: Vector2, rx: float, ry: float, color: Color, points: int = 24) -> void:
		var pts := PackedVector2Array()
		for i in points:
			var a := TAU * float(i) / float(points)
			pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
		draw_colored_polygon(pts, color)

	func _text(font: Font, text: String, cx: float, baseline: float, size: int, color: Color, outline_size: int = 0, outline_color: Color = Color.BLACK) -> void:
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := Vector2(roundf(cx - width * 0.5), baseline)
		if outline_size > 0:
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_size, outline_color)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

	func _draw_title() -> void:
		var t := home.backdrop.time
		var flick := 0.5 + 0.5 * sin(t * 2.2)
		# 标题后方的暗色衬底与「品」字背后的暖光
		_ellipse(Vector2(240, 76), 136.0, 50.0, Color(0.04, 0.03, 0.025, 0.34))
		_ellipse(Vector2(276, 72), 34.0, 32.0, Color(0.91, 0.60, 0.25, 0.06 + 0.04 * flick))
		var chars := [["祭", 204.0, Color("f4e9cf")], ["品", 276.0, Color("f0b654")]]
		for item in chars:
			var ch: String = item[0]
			var cx: float = item[1]
			var col: Color = item[2]
			# 先画深色投影与描边，再压上暖白 / 烛金的字面
			_text(home._font_title, ch, cx + 2.0, 101.0, 68, Color(0.03, 0.02, 0.02, 0.75), 6, Color(0.03, 0.02, 0.02, 0.5))
			_text(home._font_title, ch, cx, 98.0, 68, col, 3, Color(0.10, 0.06, 0.05))
		# 落款红印「双面」
		draw_rect(Rect2(318, 80, 18, 20), Color("a8241c"))
		draw_rect(Rect2(319.5, 81.5, 15, 17), Color(0.96, 0.90, 0.82, 0.45), false, 1.0)
		_text(home._font_body, "双", 327.0, 89.0, 8, Color("f6ead2"))
		_text(home._font_body, "面", 327.0, 98.0, 8, Color("f6ead2"))
		# 标语
		_text(home._font_body, "一具身体 · 两个面 · 同一份祭品", 240.0, 120.0, 10, Color(0.84, 0.80, 0.72, 0.96), 2, Color(0.05, 0.04, 0.035, 0.85))
		draw_rect(Rect2(96, 116, 26, 1), Color(0.91, 0.71, 0.29, 0.45))
		draw_rect(Rect2(358, 116, 26, 1), Color(0.91, 0.71, 0.29, 0.45))
		_text(home._font_body, "O F F E R I N G", 240.0, 131.0, 7, Color(0.80, 0.75, 0.66, 0.95), 1, Color(0.05, 0.04, 0.035, 0.8))

	func _draw_menu() -> void:
		var t := home.backdrop.time
		for i in Home.MENU_LABELS.size():
			var baseline := Home.MENU_FIRST_Y + i * Home.MENU_STEP_Y
			var label := Home.MENU_LABELS[i]
			var shown := _spaced(label)
			var is_sel := i == home.selected
			if is_sel:
				var pulse := 0.75 + 0.25 * sin(t * 3.2)
				var w := home._font_bold.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				_text(home._font_bold, shown, 240.0, baseline + 1.0, 13, Color(0.0, 0.0, 0.0, 0.65), 2, Color(0.0, 0.0, 0.0, 0.35))
				_text(home._font_bold, shown, 240.0, baseline, 13, Color(1.0, 0.92, 0.72), 2, Color(0.08, 0.05, 0.04, 0.9))
				# 选中项左侧的小烛火
				var fx := roundf(240.0 - w * 0.5 - 15.0)
				var fy := baseline - 6.0 + sin(t * 7.0) * 0.8
				draw_circle(Vector2(fx, fy), 5.0, Color(0.91, 0.71, 0.29, 0.16 * pulse))
				draw_colored_polygon(PackedVector2Array([
					Vector2(fx - 2.0, fy + 2.0), Vector2(fx + 2.0, fy + 2.0), Vector2(fx + sin(t * 5.0), fy - 4.0),
				]), Color(1.0, 0.68, 0.28))
				draw_rect(Rect2(fx - 1.0, fy + 0.5, 2.0, 2.0), Color("ffe9a8"))
				# 下划线
				draw_rect(Rect2(roundf(240.0 - w * 0.5 - 4.0), baseline + 4.0, roundf(w + 8.0), 1.0), Color(0.91, 0.71, 0.29, 0.45 * pulse))
			else:
				_text(home._font_bold, shown, 240.0, baseline + 1.0, 13, Color(0.0, 0.0, 0.0, 0.55))
				_text(home._font_bold, shown, 240.0, baseline, 13, Color(0.73, 0.68, 0.60, 0.92), 1, Color(0.06, 0.045, 0.04, 0.75))

	func _spaced(label: String) -> String:
		var out := ""
		for i in label.length():
			if i > 0:
				out += " "
			out += label[i]
		return out

	func _draw_bottom_bar() -> void:
		draw_rect(Rect2(0, 246, 480, 24), Color(0.0, 0.0, 0.0, 0.42))
		draw_rect(Rect2(0, 246, 480, 1), Color(0.42, 0.35, 0.28, 0.25))
		# 小香炉图标
		var ix := 12.0
		var iy := 258.0
		draw_rect(Rect2(ix + 1, iy - 8, 1.5, 7), Color("c9a24a"))
		draw_rect(Rect2(ix + 5, iy - 9, 1.5, 8), Color("e8b44a"))
		draw_rect(Rect2(ix, iy - 1, 8, 2), Color("8a6a34"))
		draw_rect(Rect2(ix + 1, iy + 1, 6, 3), Color("6b5a3c"))
		draw_rect(Rect2(ix + 3, iy + 4, 2, 1.5), Color("4a3a28"))
		var meta_text := "祭品 × %d" % GameState.meta_offering
		if GameState.altar_level > 0:
			meta_text += "   ·   坛位 %d" % GameState.altar_level
		draw_string(home._font_body, Vector2(26, 263), meta_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.92, 0.85, 0.70, 0.95))
		draw_string(home._font_body, Vector2(0, 263), "↑ ↓ 选择   Enter 确认   鼠标可点击", HORIZONTAL_ALIGNMENT_RIGHT, 470, 8, Color(0.72, 0.67, 0.59, 0.75))

	func _draw_version() -> void:
		draw_string(home._font_body, Vector2(0, 14), "原型 v0.2", HORIZONTAL_ALIGNMENT_RIGHT, 470, 8, Color(0.78, 0.74, 0.66, 0.42))

	func _draw_came_back() -> void:
		var a := 1.0
		var t := home.came_back_timer
		if t > Home.CAME_BACK_TIME - 0.5:
			a = clampf((Home.CAME_BACK_TIME - t) / 0.5, 0.0, 1.0)
		elif t < 0.9:
			a = clampf(t / 0.9, 0.0, 1.0)
		draw_rect(Rect2(196, 18, 88, 20), Color(0.0, 0.0, 0.0, 0.42 * a))
		_text(home._font_body, "你回来了。", 240.0, 33.0, 12, Color(0.96, 0.90, 0.78, a), 2, Color(0.05, 0.04, 0.04, 0.7 * a))

	func _draw_help() -> void:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.0, 0.0, 0.0, 0.55))
		var panel := Rect2(86, 34, 308, 204)
		draw_rect(panel, Color(0.085, 0.07, 0.062, 0.97))
		draw_rect(panel, Color("6b5a3c"), false, 1.0)
		draw_rect(Rect2(panel.position.x + 3, panel.position.y + 3, panel.size.x - 6, panel.size.y - 6), Color(0.42, 0.35, 0.25, 0.45), false, 1.0)
		_text(home._font_bold, "操作说明", 240.0, 58.0, 15, Color("e8b44a"))
		draw_rect(Rect2(120, 65, 240, 1), Color(0.42, 0.35, 0.25, 0.55))
		var y := 82.0
		for line in Home.HELP_LINES:
			draw_string(home._font_body, Vector2(104, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.88, 0.84, 0.76))
			y += 14.0
		draw_rect(Rect2(104, y - 3, 272, 1), Color(0.42, 0.35, 0.25, 0.4))
		y += 12.0
		for line in Home.HELP_NOTE_LINES:
			draw_string(home._font_body, Vector2(104, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.72, 0.64, 0.54, 0.95))
			y += 12.0
		_text(home._font_body, "按任意键或点击关闭", 240.0, 230.0, 8, Color(0.62, 0.58, 0.50, 0.85))

	func _draw_door_text() -> void:
		draw_rect(Rect2(0, 0, 480, 270), Color(0.02, 0.018, 0.015))
		var t := home.phase_time
		var a := clampf(t / 0.6, 0.0, 1.0)
		_text(home._font_title, "你离开了。祭坛还在那里。", 240.0, 136.0, 15, Color(0.91, 0.86, 0.76, a), 2, Color(0.0, 0.0, 0.0, 0.6))
		if t >= Home.DOOR_TEXT_MIN_TIME:
			var hint_a := clampf((t - Home.DOOR_TEXT_MIN_TIME) / 0.5, 0.0, 1.0) * (0.6 + 0.3 * sin(home.backdrop.time * 3.0))
			_text(home._font_body, "按任意键 / 点击，回到这里", 240.0, 160.0, 8, Color(0.62, 0.58, 0.50, hint_a))
