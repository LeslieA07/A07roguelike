extends Node
## 局内与局外的数据账本。
## 原型说明：祭品在底层只有一个总数；devout / defiant 仅用于 UI 染色。

const FACE_DEVOUT := 0
const FACE_DEFIANT := 1
const SAVE_PATH := "user://save.json"

# —— 大厅：赎罪券（局外永久升级）与老祭司的恩典（本局临时）——
# costs[i] = 从第 i 级买到 i+1 级的价格；每买一张赎罪券，坛位 +1。
const UPGRADES := [
    {"id": "ash", "name": "多一截香灰", "desc": "最大生命 +20 / 级", "max_level": 5, "costs": [30, 50, 70, 90, 110]},
    {"id": "staff", "name": "更长的杖", "desc": "顺面杖芒贯穿射程 +15% / 级", "max_level": 3, "costs": [40, 65, 90]},
    {"id": "blade", "name": "快半拍的双刃", "desc": "逆面双刀攻速 +10% / 级", "max_level": 3, "costs": [40, 65, 90]},
    {"id": "breath", "name": "第二口气", "desc": "冲刺次数 +1 / 级", "max_level": 2, "costs": [50, 90]},
]
const BLESSINGS := [
    {"id": "ember", "name": "余烬", "desc": "本局最大生命 +20"},
    {"id": "blaze", "name": "灼刃", "desc": "本局造成的伤害 +10%"},
    {"id": "haste", "name": "疾行", "desc": "本局移动速度 +10%"},
]

# —— 局内成长（GDD 第 19 节 v0.4）：只在第一章里发放，局末清零、不写盘 ——
const ITEMS := [
    {"id": "xiangwu", "name": "香雾", "type": "恩典", "desc": "完美格挡或弹刀成功后，下一次普攻附带一次范围伤害（半径 56，伤害 12）。"},
    {"id": "fenguang", "name": "分光", "type": "恩典", "desc": "E 杖芒贯穿一次命中 2 个以上敌人时，立刻刷新 E 的冷却（3 秒内最多一次）。"},
    {"id": "xueyong", "name": "血涌", "type": "妄念", "desc": "逆面击杀敌人后，3 秒内的下一次逆面普攻变为范围斩击（半径 40，伤害 10）。"},
    {"id": "qiangpai", "name": "抢拍", "type": "妄念", "desc": "拼刀不再掉血，并立刻刷新 E 的冷却（3 秒内最多一次）。"},
    {"id": "tongtan", "name": "同坛", "type": "一体", "desc": "换面内爆半径 +40%，但内爆不再获得祭品。"},
    {"id": "daichang", "name": "代偿", "type": "一体", "desc": "受伤时若偏执不少于 3 层，消耗 2 层抵消这次伤害（4 秒内最多一次）。"},
]
# —— 诅咒遗物（晦龛 / 禁忌供台拾取）：只在本局生效，与普通奖励池隔离 ——
const CURSED_ITEMS := [
    {
        "id": "curse_salt",
        "name": "尸盐立方",
        "type": "诅咒",
        "desc": "收益：击杀敌人有概率析出盐块溅射。
代价：静止超过 1.5 秒开始析出盐霜掉血。",
        "quote": "你发现了我的秩序。
还有我的悲伤，
还有我的恐惧，
还有我的尸体。",
        "trigger_quote": "别停下来。你脚下的白灰是从你身上掉的。",
    },
    {
        "id": "curse_tendon",
        "name": "活体肌腱环",
        "type": "诅咒",
        "desc": "收益：臂刃挥击攻速提升并附带吸血。
代价：受击后肌肉痉挛，2 秒内无法格挡/翻滚。",
        "quote": "你一抬手，
我就知道你下一步想砍哪儿。
毕竟我们现在共用同一副腕骨。",
        "trigger_quote": "别硬撑。这只手比你更早累了。",
    },
    {
        "id": "curse_cross",
        "name": "双刃十字钉",
        "type": "诅咒",
        "desc": "收益：对人形与教徒敌人伤害大幅提升。
代价：每次回血时扣除等量生命上限。",
        "quote": "可以用来信仰偶像，
也可以用来钉死圣人。
你手里拿的是同一根钉子。",
        "trigger_quote": "你想活下去吗？先交出一点位置。",
    },
    {
        "id": "curse_stone",
        "name": "苦役石",
        "type": "诅咒",
        "desc": "收益：每多携带一件道具，攻击力叠加。
代价：翻滚距离缩短，落地硬直略增。",
        "quote": "我必须一直无意义地拼命，
并认为自己是幸福的。
既然你捡起了它，现在轮到你了。",
        "trigger_quote": "背着吧。扔掉的话，你什么都不剩。",
    },
    {
        "id": "curse_skull",
        "name": "焦油颅骨",
        "type": "诅咒",
        "desc": "收益：致死时保留 1 点血并击退周围（每幕 1 次）。
代价：触发后视野收窄，击杀 10 敌后解除。",
        "quote": "我认识你。
上次你躺下来的时候，
我们见过一面。",
        "trigger_quote": "黑一点也好。省得你再认出自己。",
    },
    {
        "id": "curse_lens",
        "name": "闭目镜片",
        "type": "诅咒",
        "desc": "收益：暴击率大幅提升，背击附带处决判定。
代价：直视注视符文或眼球机关超过 0.5 秒掉血。",
        "quote": "不要直视别人。
你的眼睛太亮了，
我只想让你隔着镜片，只看着我。",
        "trigger_quote": "你在找谁？我不是一直都在你眼眶里吗。",
    },
]
const FILLER_HEAL := {"id": "filler_heal", "name": "回血", "type": "补给", "desc": "回复 20 点生命（不超过上限）。"}
const FILLER_MEDIA := {"id": "filler_media", "name": "灵媒", "type": "补给", "desc": "获得 8 灵媒。"}
const ITEM_REROLL_COST := 10
const ITEM_EXTRA_COST := 25
const REWARD_HEAL := 20
const REWARD_MEDIA := 8
const ELITE_CLEAR_MEDIA := 10
const NORMAL_CLEAR_MEDIA := 5
const EVENT_MEDIA := 10

# 火力全开：槽满 100 自动触发 8 秒；期间不获得，结束后清零并封锁 3 秒。
const FIRE_MAX := 100.0
const FIRE_KILL_GAIN := 8.0
const FIRE_KILL_CHAIN_WINDOW := 3.0
const FIRE_KILL_CHAIN_STEP := 2.0
const FIRE_KILL_CHAIN_MAX := 6.0
const FIRE_SKILL_GAIN := 6.0
const FIRE_PARRY_GAIN := 6.0
const FIRE_DECAY_DELAY := 2.5
const FIRE_DECAY_FAST_DELAY := 5.0
const FIRE_DECAY_SLOW := 6.0
const FIRE_DECAY_FAST := 12.0
const FIRE_DURATION := 8.0
const FIRE_LOCKOUT := 3.0
const FIRE_DAMAGE_MULT := 1.20
const FIRE_COOLDOWN_MULT := 0.5

# —— 本局（每次重开清零）——
var offering_total: int = 0
var offering_devout: int = 0
var offering_defiant: int = 0
var spirit_media: int = 0
var run_items: Array[String] = []
var fire_enabled: bool = false
var fire_paused: bool = false
var fire_gauge: float = 0.0
var fire_active: bool = false
var fire_time_left: float = 0.0
var fire_lockout: float = 0.0
var _fire_since_gain: float = 0.0
var _fire_chain_t: float = -1.0
var _fire_chain_count: int = 0

# —— 局外（持久化）——
var meta_offering: int = 0
var altar_level: int = 0
var runs_started: int = 0
var endings_seen: Array = []
## 是否曾从未标侧门离开过（第四面墙彩蛋）。
var left_through_door: bool = false
## 累计死亡次数（用于焊坛老僧 / 废片递进台词）。
var deaths_total: int = 0
## 上一局统计（用于废片战后报数；持久化写入存档）。
var last_run_room: int = 0
var last_run_prev_room: int = 0
var last_run_time_sec: float = 0.0
var last_run_offering: int = 0
var last_run_result: String = ""
## 预留：上一局顺/逆焚值拆分（供后期二周目 / 第三章报数追加占比）。
var last_run_devout: int = 0
var last_run_defiant: int = 0

# —— 大厅（战前准备）——
## 赎罪券等级：升级 id → 已购等级（写入存档）。
var upgrades: Dictionary = {}
## 本局领受的恩典 id；空串 = 未领（不写入存档）。
var blessing_id: String = ""
## 上一局一次性回大厅顶部提示标记，回大厅展示后清空（不写入存档）。
var last_run_kind: String = ""


func _ready() -> void:
    load_meta()


func reset_run() -> void:
    offering_total = 0
    offering_devout = 0
    offering_defiant = 0
    spirit_media = 0
    run_items.clear()
    fire_enabled = false
    fire_paused = false
    fire_gauge = 0.0
    fire_active = false
    fire_time_left = 0.0
    fire_lockout = 0.0
    _fire_since_gain = 0.0
    _fire_chain_t = -1.0
    _fire_chain_count = 0
    last_run_kind = ""
    runs_started += 1
    EventBus.offering_changed.emit(offering_total, offering_devout, offering_defiant)
    EventBus.spirit_media_changed.emit(spirit_media)
    EventBus.run_items_changed.emit(run_items.duplicate())
    _emit_fire()


func add_offering(face: int, amount: int) -> void:
    if amount <= 0:
        return
    var altars_before := floori(offering_total / 100.0)
    offering_total += amount
    if face == FACE_DEVOUT:
        offering_devout += amount
    else:
        offering_defiant += amount
    EventBus.offering_changed.emit(offering_total, offering_devout, offering_defiant)
    # 旧版「满 100 全场一滞」的计数信号仍保留给旧监听者；v0.4 的 HUD/章节不再用它做硬控。
    var altars_after := floori(offering_total / 100.0)
    for i in range(altars_before + 1, altars_after + 1):
        EventBus.altar_offering.emit(i * 100)


func settle_run() -> void:
    ## 一局结束：金色和红色全部倒进同一个炉子。
    if offering_total > 0:
        meta_offering += offering_total
    save_meta()


func record_run_settlement(result: String, room_reached: int, elapsed_sec: float) -> void:
    ## 结算本局并持久化上一局统计（死亡次数、房间、用时、焚值、结果）。
    last_run_prev_room = last_run_room
    last_run_room = maxi(room_reached, 1)
    last_run_time_sec = maxf(elapsed_sec, 0.0)
    last_run_offering = offering_total
    last_run_devout = offering_devout
    last_run_defiant = offering_defiant
    last_run_result = result
    last_run_kind = result
    if result == "died":
        deaths_total += 1
    settle_run()


func record_door_leave() -> void:
    ## 从未标侧门离开：标记彩蛋并把上一局结果写为 "door" 后存档。
    left_through_door = true
    last_run_prev_room = last_run_room
    last_run_room = 0
    last_run_time_sec = 0.0
    last_run_offering = 0
    last_run_devout = 0
    last_run_defiant = 0
    last_run_result = "door"
    last_run_kind = ""
    save_meta()


# ---------------------------------------------------------------- 局内成长：灵媒、火力全开、道具

func add_spirit_media(amount: int) -> void:
    if amount <= 0:
        return
    spirit_media += amount
    EventBus.spirit_media_changed.emit(spirit_media)


func spend_spirit_media(cost: int) -> bool:
    if cost < 0 or spirit_media < cost:
        return false
    spirit_media -= cost
    EventBus.spirit_media_changed.emit(spirit_media)
    return true


func item_def(id: String) -> Dictionary:
    for item in ITEMS:
        if item["id"] == id:
            return item
    for item in CURSED_ITEMS:
        if item["id"] == id:
            return item
    return {}


func cursed_item_def(id: String) -> Dictionary:
    for item in CURSED_ITEMS:
        if item["id"] == id:
            return item
    return {}


func has_item(id: String) -> bool:
    return id in run_items


func available_item_ids() -> Array[String]:
    var ids: Array[String] = []
    for item in ITEMS:
        var id: String = item["id"]
        if not has_item(id):
            ids.append(id)
    return ids


func available_cursed_item_ids() -> Array[String]:
    var ids: Array[String] = []
    for item in CURSED_ITEMS:
        var id: String = item["id"]
        if not has_item(id):
            ids.append(id)
    return ids


func grant_item(id: String) -> bool:
    if item_def(id).is_empty() or has_item(id):
        return false
    run_items.append(id)
    EventBus.run_items_changed.emit(run_items.duplicate())
    return true


func set_fire_enabled(enabled: bool) -> void:
    fire_enabled = enabled
    if not enabled:
        fire_gauge = 0.0
        fire_active = false
        fire_time_left = 0.0
        fire_lockout = 0.0
        _fire_since_gain = 0.0
        _fire_chain_t = -1.0
        _fire_chain_count = 0
    _emit_fire()


func set_fire_paused(paused: bool) -> void:
    fire_paused = paused


func is_fire_active() -> bool:
    return fire_enabled and fire_active


func fire_damage_mult() -> float:
    return FIRE_DAMAGE_MULT if is_fire_active() else 1.0


func fire_cooldown_mult() -> float:
    return FIRE_COOLDOWN_MULT if is_fire_active() else 1.0


func fire_progress() -> float:
    if is_fire_active():
        return 1.0
    return clampf(fire_gauge / FIRE_MAX, 0.0, 1.0)


func _emit_fire() -> void:
    EventBus.fire_changed.emit(fire_gauge, fire_active, fire_time_left, fire_lockout)


func _process(delta: float) -> void:
    if not fire_enabled or fire_paused:
        return
    if fire_gauge > 0.0 or fire_active or fire_lockout > 0.0:
        tick_fire(delta)


func tick_fire(delta: float) -> void:
    ## 可被测试直接驱动的纯计时推进；暂停由 set_fire_paused / 场景树暂停负责。
    if not fire_enabled:
        return
    var dt: float = maxf(delta, 0.0)
    if fire_active:
        fire_time_left = maxf(fire_time_left - dt, 0.0)
        if fire_time_left <= 0.0:
            _end_fire()
        return
    if fire_lockout > 0.0:
        fire_lockout = maxf(fire_lockout - dt, 0.0)
        if fire_lockout <= 0.0:
            fire_lockout = 0.0
            _emit_fire()
        return
    if _fire_chain_t >= 0.0:
        _fire_chain_t += dt
        if _fire_chain_t > FIRE_KILL_CHAIN_WINDOW:
            _fire_chain_t = -1.0
            _fire_chain_count = 0
    if fire_gauge > 0.0:
        _fire_since_gain += dt
        if _fire_since_gain >= FIRE_DECAY_FAST_DELAY:
            fire_gauge = maxf(fire_gauge - FIRE_DECAY_FAST * dt, 0.0)
        elif _fire_since_gain >= FIRE_DECAY_DELAY:
            fire_gauge = maxf(fire_gauge - FIRE_DECAY_SLOW * dt, 0.0)
        if fire_gauge <= 0.0:
            fire_gauge = 0.0
            _fire_since_gain = 0.0
            _emit_fire()


func add_fire(amount: float) -> bool:
    if not fire_enabled or fire_paused or amount <= 0.0 or fire_active or fire_lockout > 0.0:
        return false
    if fire_gauge >= FIRE_MAX:
        return false
    fire_gauge = minf(fire_gauge + amount, FIRE_MAX)
    _fire_since_gain = 0.0
    if fire_gauge >= FIRE_MAX - 0.0001:
        _trigger_fire()
    else:
        _emit_fire()
    return true


func on_enemy_killed(_face: int) -> void:
    ## 击杀 +8；3 秒内连杀每次再 +2，单次最多 +6（+10 / +12 / +14）。
    if not fire_enabled or fire_active or fire_lockout > 0.0:
        return
    if _fire_chain_t >= 0.0 and _fire_chain_t <= FIRE_KILL_CHAIN_WINDOW:
        _fire_chain_count += 1
    else:
        _fire_chain_count = 0
    _fire_chain_t = 0.0
    var extra: float = minf(float(_fire_chain_count) * FIRE_KILL_CHAIN_STEP, FIRE_KILL_CHAIN_MAX)
    add_fire(FIRE_KILL_GAIN + extra)


func on_skill_effect() -> void:
    add_fire(FIRE_SKILL_GAIN)


func on_parry_success() -> void:
    add_fire(FIRE_PARRY_GAIN)


func _trigger_fire() -> void:
    fire_gauge = FIRE_MAX
    fire_active = true
    fire_time_left = FIRE_DURATION
    _fire_since_gain = 0.0
    _fire_chain_t = -1.0
    _fire_chain_count = 0
    _emit_fire()
    EventBus.fire_triggered.emit()
    Sfx.play("charge_max", -3.0, 0.88)
    Sfx.play("burst", -7.0, 0.8)
    Juice.shake(3.0, 0.22)
    Juice.ui_shake(3.0, 0.24)


func _end_fire() -> void:
    fire_active = false
    fire_time_left = 0.0
    fire_gauge = 0.0
    fire_lockout = FIRE_LOCKOUT
    _fire_since_gain = 0.0
    _fire_chain_t = -1.0
    _fire_chain_count = 0
    _emit_fire()


# ---------------------------------------------------------------- 大厅：赎罪券与恩典

func upgrade_def(id: String) -> Dictionary:
    for item in UPGRADES:
        if item["id"] == id:
            return item
    return {}


func upgrade_level(id: String) -> int:
    return int(upgrades.get(id, 0))


func upgrade_max_level(id: String) -> int:
    var def := upgrade_def(id)
    return int(def.get("max_level", 0))


func upgrade_cost(id: String) -> int:
    ## 下一级的价格；已满级或未知 id 返回 -1。
    var def := upgrade_def(id)
    if def.is_empty():
        return -1
    var lv := upgrade_level(id)
    if lv >= int(def["max_level"]):
        return -1
    return int(def["costs"][lv])


func buy_upgrade(id: String) -> bool:
    ## 花局外祭品买一级赎罪券：坛位 +1 并立刻存档。祭品不够 / 已满级返回 false。
    var cost := upgrade_cost(id)
    if cost < 0 or meta_offering < cost:
        return false
    meta_offering -= cost
    upgrades[id] = upgrade_level(id) + 1
    altar_level += 1
    save_meta()
    return true


func set_blessing(id: String) -> void:
    ## 老祭司的恩典：每局只能领一份；空串表示不领。
    if id == "":
        blessing_id = ""
        return
    for item in BLESSINGS:
        if item["id"] == id:
            blessing_id = id
            return


func blessing_def(id: String) -> Dictionary:
    for item in BLESSINGS:
        if item["id"] == id:
            return item
    return {}


func blessing_name(id: String = "") -> String:
    if id == "":
        id = blessing_id
    var def := blessing_def(id)
    return str(def.get("name", "未领"))


func blessing_desc(id: String = "") -> String:
    if id == "":
        id = blessing_id
    var def := blessing_def(id)
    return str(def.get("desc", "还没有领受恩典"))


func owned_upgrades_text() -> String:
    var parts: Array[String] = []
    for item in UPGRADES:
        var lv := upgrade_level(item["id"])
        if lv > 0:
            parts.append("%s Lv%d" % [item["name"], lv])
    if parts.is_empty():
        return "还没买过"
    return " · ".join(parts)


# ---------------------------------------------------------------- 局外加成（Player 开局读取；恩典仅本局生效）

func max_hp_bonus() -> int:
    return upgrade_level("ash") * 20 + (20 if blessing_id == "ember" else 0)


func staff_range_mult() -> float:
    return 1.0 + 0.15 * upgrade_level("staff")


func blade_speed_mult() -> float:
    return 1.0 + 0.10 * upgrade_level("blade")


func extra_dash_charges() -> int:
    return upgrade_level("breath")


func damage_mult() -> float:
    return 1.10 if blessing_id == "blaze" else 1.0


func move_speed_mult() -> float:
    return 1.10 if blessing_id == "haste" else 1.0


func save_meta() -> void:
    var data := {
        "meta_offering": meta_offering,
        "altar_level": altar_level,
        "runs_started": runs_started,
        "endings_seen": endings_seen,
        "left_through_door": left_through_door,
        "upgrades": upgrades,
        "deaths_total": deaths_total,
        "last_run_room": last_run_room,
        "last_run_prev_room": last_run_prev_room,
        "last_run_time_sec": last_run_time_sec,
        "last_run_offering": last_run_offering,
        "last_run_result": last_run_result,
        "last_run_devout": last_run_devout,
        "last_run_defiant": last_run_defiant,
    }
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file == null:
        push_warning("无法写入存档: %s" % SAVE_PATH)
        return
    file.store_string(JSON.stringify(data, "\t"))
    file.close()


func load_meta() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        return
    var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
    if file == null:
        return
    var parsed: Variant = JSON.parse_string(file.get_as_text())
    if typeof(parsed) != TYPE_DICTIONARY:
        return
    var dict: Dictionary = parsed
    # 旧存档（改名前的香火）字段为 meta_incense，自动兼容读入。
    meta_offering = int(dict.get("meta_offering", dict.get("meta_incense", 0)))
    altar_level = int(dict.get("altar_level", 0))
    runs_started = int(dict.get("runs_started", 0))
    var seen: Variant = dict.get("endings_seen", [])
    if typeof(seen) == TYPE_ARRAY:
        endings_seen = seen
    left_through_door = bool(dict.get("left_through_door", false))
    # 死亡与战后报数统计：旧存档缺省用默认值。
    deaths_total = maxi(int(dict.get("deaths_total", 0)), 0)
    last_run_room = maxi(int(dict.get("last_run_room", 0)), 0)
    last_run_prev_room = maxi(int(dict.get("last_run_prev_room", 0)), 0)
    last_run_time_sec = maxf(float(dict.get("last_run_time_sec", 0.0)), 0.0)
    last_run_offering = maxi(int(dict.get("last_run_offering", 0)), 0)
    last_run_devout = maxi(int(dict.get("last_run_devout", 0)), 0)
    last_run_defiant = maxi(int(dict.get("last_run_defiant", 0)), 0)
    var saved_result := str(dict.get("last_run_result", ""))
    if saved_result in ["", "died", "cleared", "left", "door"]:
        last_run_result = saved_result
    else:
        last_run_result = ""
    # 大厅赎罪券：旧存档没有 upgrades 字段，缺省视为都没买；未知 id 与超界等级丢弃。
    upgrades = {}
    var saved_upgrades: Variant = dict.get("upgrades", {})
    if typeof(saved_upgrades) == TYPE_DICTIONARY:
        for item in UPGRADES:
            var id: String = item["id"]
            var lv := int((saved_upgrades as Dictionary).get(id, 0))
            lv = clampi(lv, 0, int(item["max_level"]))
            if lv > 0:
                upgrades[id] = lv
