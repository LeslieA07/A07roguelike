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
    {"id": "staff", "name": "更长的杖", "desc": "顺面杖芒与贯穿射程 +15% / 级", "max_level": 3, "costs": [40, 65, 90]},
    {"id": "blade", "name": "快半拍的双刃", "desc": "逆面双刀攻速 +10% / 级", "max_level": 3, "costs": [40, 65, 90]},
    {"id": "breath", "name": "第二口气", "desc": "冲刺次数 +1 / 级", "max_level": 2, "costs": [50, 90]},
]
const BLESSINGS := [
    {"id": "ember", "name": "余烬", "desc": "本局最大生命 +20"},
    {"id": "blaze", "name": "灼刃", "desc": "本局造成的伤害 +10%"},
    {"id": "haste", "name": "疾行", "desc": "本局移动速度 +10%"},
]

# —— 本局（每次重开清零）——
var offering_total: int = 0
var offering_devout: int = 0
var offering_defiant: int = 0

# —— 局外（持久化）——
var meta_offering: int = 0
var altar_level: int = 0
var runs_started: int = 0
var endings_seen: Array = []
## 是否曾从主页角落那扇没有标记的门离开过（第四面墙彩蛋）。
var left_through_door: bool = false

# —— 大厅（战前准备）——
## 赎罪券等级：升级 id → 已购等级（写入存档）。
var upgrades: Dictionary = {}
## 本局领受的恩典 id；空串 = 未领（不写入存档）。
var blessing_id: String = ""
## 上一局结算摘要，仅用于回大厅时的提示，reset_run 时清空。
var last_run_kind: String = ""
var last_run_offering: int = 0


func _ready() -> void:
    load_meta()


func reset_run() -> void:
    offering_total = 0
    offering_devout = 0
    offering_defiant = 0
    last_run_kind = ""
    last_run_offering = 0
    runs_started += 1
    EventBus.offering_changed.emit(offering_total, offering_devout, offering_defiant)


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
    # 每满 100 触发一次「献祭」；一次加很多时逐次补发，不漏触发
    var altars_after := floori(offering_total / 100.0)
    for i in range(altars_before + 1, altars_after + 1):
        EventBus.altar_offering.emit(i * 100)


func settle_run() -> void:
    ## 一局结束：金色和红色全部倒进同一个炉子。
    if offering_total > 0:
        meta_offering += offering_total
    save_meta()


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
