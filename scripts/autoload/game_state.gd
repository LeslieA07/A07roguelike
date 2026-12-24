extends Node
## 局内与局外的数据账本。
## 原型说明：香火在底层只有一个总数；devout / defiant 仅用于 UI 染色。

const FACE_DEVOUT := 0
const FACE_DEFIANT := 1
const SAVE_PATH := "user://save.json"

# —— 本局（每次重开清零）——
var incense_total: int = 0
var incense_devout: int = 0
var incense_defiant: int = 0

# —— 局外（持久化）——
var meta_incense: int = 0
var altar_level: int = 0
var runs_started: int = 0
var endings_seen: Array = []
## 是否曾从主页角落那扇没有标记的门离开过（第四面墙彩蛋）。
var left_through_door: bool = false


func _ready() -> void:
    load_meta()


func reset_run() -> void:
    incense_total = 0
    incense_devout = 0
    incense_defiant = 0
    runs_started += 1
    EventBus.incense_changed.emit(incense_total, incense_devout, incense_defiant)


func add_incense(face: int, amount: int) -> void:
    if amount <= 0:
        return
    var offerings_before := floori(incense_total / 100.0)
    incense_total += amount
    if face == FACE_DEVOUT:
        incense_devout += amount
    else:
        incense_defiant += amount
    EventBus.incense_changed.emit(incense_total, incense_devout, incense_defiant)
    # 每满 100 触发一次「上香」；一次加很多时逐次补发，不漏触发
    var offerings_after := floori(incense_total / 100.0)
    for i in range(offerings_before + 1, offerings_after + 1):
        EventBus.incense_offering.emit(i * 100)


func settle_run() -> void:
    ## 一局结束：金色和红色全部倒进同一个炉子。
    if incense_total > 0:
        meta_incense += incense_total
    save_meta()


func save_meta() -> void:
    var data := {
        "meta_incense": meta_incense,
        "altar_level": altar_level,
        "runs_started": runs_started,
        "endings_seen": endings_seen,
        "left_through_door": left_through_door,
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
    meta_incense = int(dict.get("meta_incense", 0))
    altar_level = int(dict.get("altar_level", 0))
    runs_started = int(dict.get("runs_started", 0))
    var seen: Variant = dict.get("endings_seen", [])
    if typeof(seen) == TYPE_ARRAY:
        endings_seen = seen
    left_through_door = bool(dict.get("left_through_door", false))
