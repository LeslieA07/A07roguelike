extends Node2D
class_name Hub
## 祭坛大厅：进入游戏后的战前准备场景（主页 → 大厅 → 关卡 → 大厅）。
## 玩家是顺/逆两面小人（与关卡一致）。五个站点：老祭司（领恩典）、祭坛（查看）、影子（对话）、赎罪券小贩（永久升级）、朝圣之门（出发）。
## 逻辑：A/D 走动，靠近站点 F 交互；Q 翻面；Esc 回主页；面板内 ↑↓/W S 选择，Enter/点击确认，Esc 关闭。

enum Mode { WALK, PANEL, FADING_HOME, FADING_RUN }

const HOME_SCENE := "res://scenes/home.tscn"
const RUN_SCENE := "res://scenes/chapter.tscn"
const WALK_SPEED := 88.0
const MIN_X := 22.0
const MAX_X := 458.0
const START_X := 232.0
const FADE_TIME := 0.34
const APPEAR_TIME := 0.32
const NOTICE_TIME := 5.0
const TOAST_TIME := 2.2
const HINT_Y := 226.0
const PANEL_RECT := Rect2(62.0, 34.0, 356.0, 202.0)
const ROW_X := 72.0
const ROW_W := 336.0
const ROW_H := 26.0
const ROW_STEP := 28.0
const ROW0_BASELINE := 114.0

## 站点：id / 中心 x / 交互半宽 / 交互提示 / 头顶气泡基线 y（区间互不重叠，START_X 落在空隙里）。
const STATIONS: Array[Dictionary] = [
    {"id": "priest", "x": 58.0, "half": 30.0, "prompt": "听听老祭司", "bubble_y": 112.0},
    {"id": "altar", "x": 196.0, "half": 32.0, "prompt": "查看祭坛", "bubble_y": 136.0},
    {"id": "shadow", "x": 258.0, "half": 14.0, "prompt": "凝视影子", "bubble_y": 124.0},
    {"id": "vendor", "x": 362.0, "half": 32.0, "prompt": "赎罪券", "bubble_y": 104.0},
    {"id": "gate", "x": 434.0, "half": 24.0, "prompt": "开始朝圣", "bubble_y": 118.0},
]

var mode: Mode = Mode.WALK
var player_x := START_X
var face: int = Player.Face.DEVOUT
var near_id := ""
var panel_kind := ""
var panel_index := 0
var arrived_kind := ""

var backdrop: HubBackdrop
var avatar: HubAvatar
var overlay: HubOverlay

var _time := 0.0
var _fade_t := 0.0
var _appear := 1.0
var _notice_text := ""
var _notice_timer := 0.0
var _toast_text := ""
var _toast_timer := 0.0
var _last_mouse := Vector2(-1.0, -1.0)


func _ready() -> void:
    Juice.reset()
    face = Player.Face.DEVOUT
    backdrop = HubBackdrop.new()
    add_child(backdrop)
    avatar = HubAvatar.new()
    avatar.face = face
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
        GameState.last_run_offering = 0
    _update_near()


func result_text(kind: String, amount: int) -> String:
    match kind:
        "died":
            return "你死了 · 祭品 +%d 已入账" % amount
        "cleared":
            return "试炼清空 · 祭品 +%d 已入账" % amount
        "left":
            if amount > 0:
                return "你离开了 · 祭品 +%d 已入账" % amount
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
    if mode == Mode.FADING_HOME or mode == Mode.FADING_RUN:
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
        Sfx.play("warn", -18.0, 0.72)
    else:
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
        _toast("你空着手。老祭司没有抬头。")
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
        _toast("祭品不够，还差 %d。" % (cost - GameState.meta_offering))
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


func is_fading() -> bool:
    return mode == Mode.FADING_HOME or mode == Mode.FADING_RUN


func fade_target_scene() -> String:
    if mode == Mode.FADING_RUN:
        return RUN_SCENE
    if mode == Mode.FADING_HOME:
        return HOME_SCENE
    return ""


func _finish_fade() -> void:
    var target := fade_target_scene()
    if target != "":
        get_tree().change_scene_to_file(target)


# ---------------------------------------------------------------- 面板内容

func panel_title() -> String:
    match panel_kind:
        "priest":
            return "老祭司 · 领受恩典"
        "vendor":
            return "赎罪券小贩"
        "altar":
            return "祭坛"
        "shadow":
            return "祭坛后的影子"
    return ""


func panel_header_right() -> String:
    match panel_kind:
        "vendor":
            return "祭品 × %d" % GameState.meta_offering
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


func panel_blurb() -> Array[String]:
    match panel_kind:
        "priest":
            var line1 := "门后不讲情面。挑一样带在身上吧——只能带一样。"
            match arrived_kind:
                "died":
                    line1 = "死过一次的人，更该挑一份合身的恩典。"
                "cleared":
                    line1 = "这一层空了？别急着高兴，门后还有更远的路。"
                "left":
                    line1 = "回来就好。挑一份恩典，再进门。"
            if GameState.blessing_id != "":
                line1 = "你身上还留着「%s」的余温。要换一份吗？" % GameState.blessing_name()
            return [line1, "选中的恩典只在下一局生效；再找我可以更换或清空。"]
        "vendor":
            var vendor_line := "祭品换赎罪券，坛位 +1。买一次，受用一辈子。"
            if GameState.meta_offering < 30:
                vendor_line = "祭品不够？去门后走一趟，活着回来就有了。"
            return [vendor_line, "赎罪券永久生效；每买一张，中央祭坛的坛位就高一层。"]
    return []


func altar_lines() -> Array:
    var lines: Array = []
    lines.append(["局外祭品", "× %d" % GameState.meta_offering])
    lines.append(["坛位", "%d    （每买一张赎罪券，坛位 +1）" % GameState.altar_level])
    if GameState.blessing_id == "":
        lines.append(["本局恩典", "未领 — 去找左边的老祭司"])
    else:
        lines.append(["本局恩典", "%s — %s" % [GameState.blessing_name(), GameState.blessing_desc()]])
    lines.append(["赎罪券", GameState.owned_upgrades_text()])
    lines.append(["已出发", "%d 次" % GameState.runs_started])
    return lines


func shadow_lines() -> Array[String]:
    match arrived_kind:
        "died":
            return [
                "你死了。祭坛把你吐了回来，",
                "   又把你剩下的东西收下了。",
                "别怕，炉子从不挑食。",
            ]
        "cleared":
            return [
                "这一层空了。可那扇门后面的东西",
                "   不是假人。",
                "去吧。你身上已经有了别人的味道。",
            ]
        "left":
            return [
                "你没走到头，就回来了。",
                "没关系。能回来的人不多。",
            ]
    if GameState.altar_level <= 0:
        return [
            "你还没进过那扇门。",
            "别急。我在这儿已经等了很久，",
            "   比你记得的还要久。",
        ]
    if GameState.altar_level >= 3:
        return [
            "坛位越高，神像越像你。",
            "等它完全像你的那天——",
            "   你猜，站在这里的是谁？",
        ]
    return [
        "他们习惯把打碎的东西扫进同一个炉子。",
        "你也在扫。扫得挺高兴。",
    ]
