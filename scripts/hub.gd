extends Node2D
class_name Hub
## 祭坛大厅：进入游戏后的战前准备场景（主页 → 大厅 → 关卡 → 大厅）。
## 玩家是顺/逆两面小人（与关卡一致）。
## 从左到右动线（480×270 单屏）：
##   未标侧门（最左端阴影，无提示无箭头）→ 焊坛老僧 + 祭坛底座（左侧焊在一起）
##   → 醒来点（蜡渍/线头）→ 废片（中偏左电缆阴影，战后报数与死亡递进）
##   → 灰市执事（右侧，赎罪券）→ 朝圣之门（最右端，出发）。
## 逻辑：A/D 走动，靠近站点 F 交互；Q 翻面；Esc 回主页；面板内 ↑↓/W S 选择，Enter/点击确认，Esc 关闭。

enum Mode { WALK, PANEL, FADING_HOME, FADING_RUN, DOOR_FADE_OUT, DOOR_TEXT }

const HOME_SCENE := "res://scenes/home.tscn"
const RUN_SCENE := "res://scenes/chapter.tscn"
const WALK_SPEED := 88.0
const MIN_X := 20.0
const MAX_X := 458.0
## 醒来点：紧挨焊坛老僧与祭坛底座右侧，脚下有蜡渍与线头，右侧紧邻废片，且落在热区空隙中。
const WAKE_X := 168.0
const START_X := WAKE_X
const FADE_TIME := 0.34
const APPEAR_TIME := 0.32
const DOOR_FADE_TIME := 0.45
const DOOR_TEXT_MIN_TIME := 0.8
const NOTICE_TIME := 5.0
const TOAST_TIME := 2.2
const SHADOW_PENDANT_CHANCE := 0.15
const HINT_Y := 226.0
const PANEL_RECT := Rect2(62.0, 34.0, 356.0, 202.0)
const ROW_X := 72.0
const ROW_W := 336.0
const ROW_H := 26.0
const ROW_STEP := 28.0
const ROW0_BASELINE := 114.0

## 站点：id / 中心 x / 交互半宽 / 交互提示 / 头顶气泡基线 y（区间互不重叠，WAKE_X 落在空隙里）。
## side_door 标记 hidden=true：无文字提示、无底部字幕、无箭头。
const STATIONS: Array[Dictionary] = [
    {"id": "side_door", "x": 24.0, "half": 16.0, "prompt": "", "bubble_y": 140.0, "hidden": true},
    {"id": "priest", "x": 76.0, "half": 24.0, "prompt": "找焊坛老僧", "bubble_y": 112.0},
    {"id": "altar", "x": 126.0, "half": 22.0, "prompt": "查看祭坛", "bubble_y": 136.0},
    {"id": "shadow", "x": 218.0, "half": 26.0, "prompt": "听废片报数", "bubble_y": 124.0},
    {"id": "vendor", "x": 358.0, "half": 32.0, "prompt": "灰市执事", "bubble_y": 104.0},
    {"id": "gate", "x": 434.0, "half": 24.0, "prompt": "开始朝圣", "bubble_y": 118.0},
]

var mode: Mode = Mode.WALK
var player_x := START_X
var face: int = Player.Face.DEVOUT
var near_id := ""
var panel_kind := ""
var panel_index := 0
var arrived_kind := ""
## 预留接口：后期二周目 / 第三章可在废片报数后追加顺逆占比。
var debug_show_face_ratio := false
var debug_block_scene_change := false

var backdrop: HubBackdrop
var avatar: HubAvatar
var overlay: HubOverlay

var _time := 0.0
var _fade_t := 0.0
var _door_text_t := 0.0
var _appear := 1.0
var _notice_text := ""
var _notice_timer := 0.0
var _toast_text := ""
var _toast_timer := 0.0
var _last_mouse := Vector2(-1.0, -1.0)
var _rng := RandomNumberGenerator.new()
var _shadow_pendant_active := false
var _priest_high_visits := 0
var _priest_high_alt := false


func _ready() -> void:
    Juice.reset()
    _rng.randomize()
    face = Player.Face.DEVOUT
    player_x = WAKE_X
    backdrop = HubBackdrop.new()
    add_child(backdrop)
    avatar = HubAvatar.new()
    avatar.face = face
    avatar.facing = 1
    avatar.position = Vector2(roundf(player_x), HubBackdrop.FLOOR_Y)
    add_child(avatar)
    overlay = HubOverlay.new()
    overlay.hub = self
    add_child(overlay)
    _appear = 1.0
    if GameState.last_run_kind != "":
        arrived_kind = GameState.last_run_kind
        var amount := GameState.last_run_offering
        _show_notice(result_text(arrived_kind, amount))
        GameState.last_run_kind = ""
    _update_near()


func result_text(kind: String, amount: int) -> String:
    match kind:
        "died":
            return "躯壳报废 · 双臂已回收 · 焚值 +%d 已记账" % amount
        "cleared":
            return "试炼清空 · 焚值 +%d 已记账" % amount
        "left":
            if amount > 0:
                return "你离开了 · 焚值 +%d 已记账" % amount
            return "你离开了 · 这一趟两手空空"
    return ""


func _show_notice(text: String) -> void:
    _notice_text = text
    _notice_timer = NOTICE_TIME


func _toast(text: String) -> void:
    _toast_text = text
    _toast_timer = TOAST_TIME


# ---------------------------------------------------------------- 每帧

func _process(delta: float) -> void:
    _time += delta
    if _appear > 0.0:
        _appear = maxf(_appear - delta / APPEAR_TIME, 0.0)
    if _notice_timer > 0.0:
        _notice_timer = maxf(_notice_timer - delta, 0.0)
    if _toast_timer > 0.0:
        _toast_timer = maxf(_toast_timer - delta, 0.0)
    match mode:
        Mode.WALK:
            _update_walk(delta)
            _update_near()
        Mode.PANEL:
            _update_panel_hover()
        Mode.FADING_HOME, Mode.FADING_RUN:
            _fade_t = minf(_fade_t + delta / FADE_TIME, 1.0)
            if _fade_t >= 1.0:
                _finish_fade()
        Mode.DOOR_FADE_OUT:
            _fade_t = minf(_fade_t + delta / DOOR_FADE_TIME, 1.0)
            if _fade_t >= 1.0:
                mode = Mode.DOOR_TEXT
                _door_text_t = 0.0
                GameState.record_door_leave()
        Mode.DOOR_TEXT:
            _door_text_t += delta


func _update_walk(delta: float) -> void:
    var axis := Input.get_axis("move_left", "move_right")
    if absf(axis) > 0.05:
        player_x = clampf(player_x + axis * WALK_SPEED * delta, MIN_X, MAX_X)
        avatar.facing = 1 if axis > 0.0 else -1
        avatar.moving = true
    else:
        avatar.moving = false
    avatar.position.x = roundf(player_x)


func _update_panel_hover() -> void:
    var mouse := get_viewport().get_mouse_position()
    if mouse == _last_mouse:
        return
    _last_mouse = mouse
    var rows := panel_rows()
    for i in rows.size():
        if panel_row_rect(i).has_point(mouse):
            panel_index = i
            return


# ---------------------------------------------------------------- 站点

func _update_near() -> void:
    if mode != Mode.WALK:
        near_id = ""
        if backdrop != null:
            backdrop.near_id = ""
            backdrop.shadow_attention = 0.0
        return
    var best := ""
    var best_d := INF
    for st in STATIONS:
        var d := absf(player_x - float(st["x"]))
        if d <= float(st["half"]) and d < best_d:
            best_d = d
            best = str(st["id"])
    near_id = best
    if backdrop != null:
        backdrop.near_id = near_id
        backdrop.shadow_attention = 1.0 if near_id == "shadow" else 0.0


func near_station() -> Dictionary:
    for st in STATIONS:
        if str(st["id"]) == near_id:
            return st
    return {}


# ---------------------------------------------------------------- 输入

func _unhandled_input(event: InputEvent) -> void:
    if mode == Mode.FADING_HOME or mode == Mode.FADING_RUN or mode == Mode.DOOR_FADE_OUT:
        return
    if mode == Mode.DOOR_TEXT:
        if event is InputEventKey:
            var key := event as InputEventKey
            if key.pressed and not key.echo:
                _continue_from_door_text()
                get_viewport().set_input_as_handled()
        elif event is InputEventMouseButton:
            var mb := event as InputEventMouseButton
            if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
                _continue_from_door_text()
                get_viewport().set_input_as_handled()
        return
    if event is InputEventMouseButton:
        if event.pressed and event.button_index == MOUSE_BUTTON_LEFT and mode == Mode.PANEL:
            _handle_click(event.position)
            get_viewport().set_input_as_handled()
        return
    if mode == Mode.WALK:
        if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
            _interact()
            get_viewport().set_input_as_handled()
        elif event.is_action_pressed("switch_face"):
            _flip_face()
            get_viewport().set_input_as_handled()
        elif event.is_action_pressed("ui_cancel"):
            _leave_to_home()
            get_viewport().set_input_as_handled()
    elif mode == Mode.PANEL:
        if event.is_action_pressed("ui_up") or _is_key(event, KEY_W):
            _move_panel(-1)
            get_viewport().set_input_as_handled()
        elif event.is_action_pressed("ui_down") or _is_key(event, KEY_S):
            _move_panel(1)
            get_viewport().set_input_as_handled()
        elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
            _confirm_panel()
            get_viewport().set_input_as_handled()
        elif event.is_action_pressed("ui_cancel"):
            _close_panel()
            get_viewport().set_input_as_handled()


func _is_key(event: InputEvent, key: Key) -> bool:
    if event is InputEventKey:
        return event.pressed and not event.echo and (event.keycode == key or event.physical_keycode == key)
    return false


func _handle_click(pos: Vector2) -> void:
    var rows := panel_rows()
    for i in rows.size():
        if panel_row_rect(i).has_point(pos):
            if panel_index != i:
                panel_index = i
                Sfx.play("warn", -24.0, 1.3)
            _confirm_panel()
            return
    _close_panel()


func _flip_face() -> void:
    avatar.flip_face()
    face = avatar.face
    Sfx.play("burst", -14.0, 1.12)


# ---------------------------------------------------------------- 站点交互

func _interact() -> void:
    if mode != Mode.WALK or near_id == "":
        return
    if near_id == "gate":
        _depart_to_run()
        return
    if near_id == "side_door":
        _begin_side_door_leave()
        return
    _open_panel(near_id)


func _open_panel(kind: String) -> void:
    mode = Mode.PANEL
    panel_kind = kind
    panel_index = 0
    near_id = ""
    _last_mouse = get_viewport().get_mouse_position()
    backdrop.near_id = ""
    backdrop.shadow_attention = 1.0 if kind == "shadow" else 0.0
    if kind == "shadow":
        _shadow_pendant_active = GameState.deaths_total >= 1 and _rng.randf() < SHADOW_PENDANT_CHANCE
        Sfx.play("warn", -18.0, 0.72)
    else:
        if kind == "priest" and GameState.deaths_total >= 10:
            _priest_high_alt = (_priest_high_visits % 2) == 1
            _priest_high_visits += 1
        else:
            _priest_high_alt = false
        Sfx.play("offering", -12.0, 1.12)


func _close_panel() -> void:
    mode = Mode.WALK
    panel_kind = ""
    panel_index = 0
    Sfx.play("warn", -22.0, 0.85)
    _update_near()


func _move_panel(step: int) -> void:
    var rows := panel_rows()
    if rows.is_empty():
        return
    panel_index = wrapi(panel_index + step, 0, rows.size())
    Sfx.play("warn", -22.0, 1.3)


func _confirm_panel() -> void:
    match panel_kind:
        "priest":
            _confirm_priest()
        "vendor":
            _confirm_vendor()
        _:
            _close_panel()


func _confirm_priest() -> void:
    var rows := panel_rows()
    if panel_index < 0 or panel_index >= rows.size():
        _close_panel()
        return
    var id := str(rows[panel_index]["id"])
    if id == "none":
        GameState.set_blessing("")
        _toast("你空着手。焊坛老僧没有抬头。")
        Sfx.play("warn", -20.0, 0.85)
    else:
        GameState.set_blessing(id)
        _toast("你领受了「%s」—— %s" % [GameState.blessing_name(), GameState.blessing_desc()])
        Sfx.play("offering", -7.0, 1.15)
    _close_panel()


func _confirm_vendor() -> void:
    var rows := panel_rows()
    if panel_index < 0 or panel_index >= rows.size():
        return
    var uid := str(rows[panel_index]["id"])
    var cost := GameState.upgrade_cost(uid)
    if cost < 0:
        _toast("「%s」已经到顶了。" % str(rows[panel_index]["name"]))
        Sfx.play("warn", -20.0, 0.9)
        return
    if GameState.meta_offering < cost:
        _toast("焚值不够，还差 %d。" % (cost - GameState.meta_offering))
        Sfx.play("warn", -20.0, 0.9)
        return
    if GameState.buy_upgrade(uid):
        backdrop.buy_flash = 0.6
        _toast("赎罪券生效：%s Lv%d · 坛位 +1" % [str(rows[panel_index]["name"]), GameState.upgrade_level(uid)])
        Sfx.play("offering", -4.0, 1.08)


func _depart_to_run() -> void:
    if mode != Mode.WALK:
        return
    mode = Mode.FADING_RUN
    _fade_t = 0.0
    near_id = ""
    backdrop.near_id = ""
    backdrop.shadow_attention = 0.0
    Sfx.play("offering", -8.0, 1.0)
    Sfx.play("door", -6.0, 1.0)


func _leave_to_home() -> void:
    if mode != Mode.WALK:
        return
    mode = Mode.FADING_HOME
    _fade_t = 0.0
    near_id = ""
    backdrop.near_id = ""
    backdrop.shadow_attention = 0.0
    Sfx.play("door", -8.0, 1.05)


func _begin_side_door_leave() -> void:
    if mode != Mode.WALK:
        return
    mode = Mode.DOOR_FADE_OUT
    _fade_t = 0.0
    _door_text_t = 0.0
    near_id = ""
    backdrop.near_id = ""
    backdrop.shadow_attention = 0.0
    Sfx.play("door", -4.0, 0.85)


func _continue_from_door_text() -> void:
    if mode != Mode.DOOR_TEXT or _door_text_t < DOOR_TEXT_MIN_TIME:
        return
    Sfx.play("offering", -12.0, 0.88)
    if debug_block_scene_change:
        return
    get_tree().change_scene_to_file(HOME_SCENE)


func is_fading() -> bool:
    return mode == Mode.FADING_HOME or mode == Mode.FADING_RUN or mode == Mode.DOOR_FADE_OUT


func fade_target_scene() -> String:
    if mode == Mode.FADING_RUN:
        return RUN_SCENE
    if mode == Mode.FADING_HOME or mode == Mode.DOOR_FADE_OUT or mode == Mode.DOOR_TEXT:
        return HOME_SCENE
    return ""


func _finish_fade() -> void:
    if debug_block_scene_change:
        return
    var target := fade_target_scene()
    if target != "":
        get_tree().change_scene_to_file(target)


# ---------------------------------------------------------------- 面板内容

func panel_title() -> String:
    match panel_kind:
        "priest":
            return "焊坛老僧 · 领受恩典"
        "vendor":
            return "灰市执事"
        "altar":
            return "祭坛"
        "shadow":
            return "废片"
    return ""


func panel_header_right() -> String:
    match panel_kind:
        "vendor":
            return "焚值 × %d" % GameState.meta_offering
        "priest":
            return "本局恩典：" + GameState.blessing_name()
    return ""


func panel_rows() -> Array:
    match panel_kind:
        "priest":
            var rows: Array = []
            for b in GameState.BLESSINGS:
                rows.append(b)
            rows.append({"id": "none", "name": "不领恩典", "desc": "清空本局恩典，空手上路"})
            return rows
        "vendor":
            return GameState.UPGRADES
    return []


func panel_row_baseline(i: int) -> float:
    return ROW0_BASELINE + float(i) * ROW_STEP


func panel_row_rect(i: int) -> Rect2:
    return Rect2(ROW_X, panel_row_baseline(i) - 12.0, ROW_W, ROW_H)


func panel_hint() -> String:
    if panel_rows().is_empty():
        return "Esc 或 F 关闭"
    return "↑↓ 选择 · Enter / 点击确认 · Esc 关闭"


func priest_opening_lines(deaths: int = -1, use_high_alt: bool = false) -> Array[String]:
    var d := GameState.deaths_total if deaths < 0 else deaths
    if d <= 0:
        if GameState.blessing_id != "":
            return ["你身上还留着「%s」的余温。要换一份吗？" % GameState.blessing_name(), "选中的恩典只在下一局生效。"]
        return ["挑一份恩典带在身上，只能带一样。", "选中的恩典只在下一局生效。"]
    if d == 1:
        return [
            "先别动。",
            "肩上的蜡还没凉。",
        ]
    if d <= 4:
        return [
            "旧的那副，拿去填沟了。",
            "手还是这一双。",
        ]
    if d <= 9:
        return [
            "线用掉一半了。",
            "你先坐着。",
        ]
    if use_high_alt:
        return [
            "角落那扇门没上锁。",
            "走的时候，把吊坠放桌上。",
        ]
    return [
        "我记得你第一次坐在这里。",
        "那时候你不怎么抖。",
    ]


func panel_blurb() -> Array[String]:
    match panel_kind:
        "priest":
            return priest_opening_lines(GameState.deaths_total, _priest_high_alt)
        "vendor":
            var vendor_line := "焚值换赎罪券，坛位 +1。固件跟着双臂走。"
            if GameState.meta_offering < 30:
                vendor_line = "焚值不够？去门后打一趟，记上账再来。"
            return [vendor_line, "赎罪券永久生效；每买一张，祭坛的坛位高一层。"]
    return []


func altar_lines() -> Array:
    var lines: Array = []
    lines.append(["局外焚值", "× %d" % GameState.meta_offering])
    lines.append(["坛位", "%d    （每买一张赎罪券，坛位 +1）" % GameState.altar_level])
    if GameState.blessing_id == "":
        lines.append(["本局恩典", "未领 — 找旁边的焊坛老僧"])
    else:
        lines.append(["本局恩典", "%s — %s" % [GameState.blessing_name(), GameState.blessing_desc()]])
    lines.append(["赎罪券", GameState.owned_upgrades_text()])
    lines.append(["已出发", "%d 次    （报废 %d 具）" % [GameState.runs_started, GameState.deaths_total]])
    return lines


static func format_run_time(sec: float) -> String:
    if sec < 60.0:
        return "不到一分钟"
    var total := int(sec)
    var mins := total / 60
    var secs := total % 60
    return "%d分%02d秒" % [mins, secs]


func should_show_face_ratio() -> bool:
    ## 预留接口：二周目或第三章开启顺逆占比显示。
    return debug_show_face_ratio or not GameState.endings_seen.is_empty()


func shadow_ratio_lines(devout: int = -1, defiant: int = -1) -> Array[String]:
    var d := GameState.last_run_devout if devout < 0 else devout
    var f := GameState.last_run_defiant if defiant < 0 else defiant
    var total := d + f
    var devout_pct := 0
    var defiant_pct := 0
    if total > 0:
        devout_pct = roundi(float(d) * 100.0 / float(total))
        defiant_pct = 100 - devout_pct
    return [
        "顺面 %d%%，逆面 %d%%。" % [devout_pct, defiant_pct],
        "都进同一个炉子了。",
    ]


func shadow_report_lines(include_ratio: bool = false) -> Array[String]:
    var res := GameState.last_run_result
    if res == "":
        return []
    if res == "door":
        return [
            "这次没有数。",
            "线是空的。",
        ]
    if GameState.last_run_offering == 0 and GameState.last_run_room <= 1:
        return [
            "第一间。",
            "不到一分钟。",
            "零。",
        ]
    var lines: Array[String] = [
        "第 %d 间。" % maxi(GameState.last_run_room, 1),
        "%s。" % format_run_time(GameState.last_run_time_sec),
        "%d。" % GameState.last_run_offering,
    ]
    if GameState.last_run_room > GameState.last_run_prev_room and GameState.last_run_prev_room > 0:
        lines.append("比上次多了一间。")
    if include_ratio or should_show_face_ratio():
        for rline in shadow_ratio_lines():
            lines.append(rline)
    return lines


func shadow_death_lines(deaths: int = -1, force_pendant: bool = false) -> Array[String]:
    var d := GameState.deaths_total if deaths < 0 else deaths
    if force_pendant:
        return [
            "刚才我听见吊坠响了一声。",
            "这里本来没有那种声音。",
        ]
    if d <= 0:
        return []
    if d == 1:
        return [
            "拖回来的时候，你的手还攥着。",
            "现在松开了。",
        ]
    if d <= 4:
        return [
            "这次停了很久。",
            "比上一次久。",
        ]
    if d <= 9:
        return [
            "线头露出来了。",
            "左边。",
        ]
    return [
        "上一具的眉毛有点歪。",
        "这一具没有。",
    ]


func shadow_lines() -> Array[String]:
    var report := shadow_report_lines()
    var prog := shadow_death_lines(GameState.deaths_total, _shadow_pendant_active)
    if report.is_empty() and prog.is_empty():
        return [
            "你还没进过那扇门。",
            "门在右边。",
        ]
    var out: Array[String] = []
    for line in report:
        out.append(line)
    if not report.is_empty() and not prog.is_empty():
        out.append("")
    for line in prog:
        out.append(line)
    return out
