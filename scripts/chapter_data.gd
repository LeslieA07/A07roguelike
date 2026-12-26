extends RefCounted
class_name ChapterData
## 第一章（占位）的数据表。剧情、怪物名与地图都是临时的，唯一稳定的是玩法骨架：
## 横向滚动房间 → 地形高差（部分台阶必须跳）→ 清场 → 普通房走向下一间 / 精英房三选一 → 事件房收尾。
## 坐标是房间世界坐标（像素）；四面体平台是实心柱体，顶端 y 即“地面高度”。
##
## 地形高度约定：基础地面 238，台阶 206 / 174。主角站立时脚底 = 中心 y + 17，
## 原地起跳可净升约 56px，横跳约 80px；所以 32px 的台阶与 54~58px 的坑都是“跳得过、但必须跳”。

const ROOMS := [
    {
        "id": "combat_a",
        "title": "第一间 · 前厅",
        "subtitle": "第一章（占位）· 清场后到右侧门按 F 继续",
        "kind": "combat",
        "palette": "hall",
        "width": 1120.0,
        "start": Vector2(40.0, 221.0),
        "exit": true,
        "exit_y": 238.0,
        "clear_media": 5,
        "reward": "",
        "solids": [
            Rect2(0.0, 238.0, 300.0, 82.0),
            Rect2(300.0, 206.0, 120.0, 114.0),
            Rect2(420.0, 174.0, 110.0, 146.0),
            Rect2(530.0, 238.0, 310.0, 82.0),
            Rect2(896.0, 238.0, 224.0, 82.0),
            Rect2(1000.0, 206.0, 120.0, 114.0),
        ],
        "enemies": [
            {"kind": "melee", "x": 252.0, "y": 223.0, "min_x": 70.0, "max_x": 297.0},
            {"kind": "melee", "x": 372.0, "y": 191.0, "min_x": 306.0, "max_x": 415.0, "moveset": "brute"},
            {"kind": "ranged", "x": 482.0, "y": 159.0, "min_x": 428.0, "max_x": 524.0, "moveset": "adept"},
            {"kind": "melee", "x": 592.0, "y": 223.0, "min_x": 536.0, "max_x": 700.0},
            {"kind": "melee", "x": 742.0, "y": 223.0, "min_x": 660.0, "max_x": 833.0, "moveset": "brute"},
            {"kind": "melee", "x": 950.0, "y": 223.0, "min_x": 902.0, "max_x": 995.0},
            {"kind": "ranged", "x": 1064.0, "y": 191.0, "min_x": 1006.0, "max_x": 1112.0},
        ],
    },
    {
        "id": "combat_b",
        "title": "第二间 · 回廊",
        "subtitle": "第一章（占位）· 错层高台与连续断口",
        "kind": "combat",
        "palette": "gallery",
        "width": 1200.0,
        "start": Vector2(36.0, 221.0),
        "exit": true,
        "exit_y": 238.0,
        "clear_media": 5,
        "reward": "",
        "solids": [
            Rect2(0.0, 238.0, 180.0, 82.0),
            Rect2(236.0, 238.0, 150.0, 82.0),
            Rect2(386.0, 206.0, 96.0, 114.0),
            Rect2(538.0, 206.0, 96.0, 114.0),
            Rect2(634.0, 174.0, 90.0, 146.0),
            Rect2(724.0, 238.0, 176.0, 82.0),
            Rect2(958.0, 238.0, 242.0, 82.0),
            Rect2(1040.0, 206.0, 90.0, 114.0),
        ],
        "enemies": [
            {"kind": "melee", "x": 310.0, "y": 223.0, "min_x": 242.0, "max_x": 380.0, "moveset": "brute"},
            {"kind": "ranged", "x": 434.0, "y": 191.0, "min_x": 392.0, "max_x": 476.0},
            {"kind": "melee", "x": 586.0, "y": 191.0, "min_x": 544.0, "max_x": 628.0, "moveset": "brute"},
            {"kind": "ranged", "x": 680.0, "y": 159.0, "min_x": 640.0, "max_x": 718.0, "moveset": "adept"},
            {"kind": "melee", "x": 792.0, "y": 223.0, "min_x": 730.0, "max_x": 840.0},
            {"kind": "ranged", "x": 866.0, "y": 223.0, "min_x": 790.0, "max_x": 894.0},
            {"kind": "melee", "x": 1000.0, "y": 223.0, "min_x": 962.0, "max_x": 1034.0, "moveset": "brute"},
            {"kind": "ranged", "x": 1085.0, "y": 191.0, "min_x": 1046.0, "max_x": 1124.0, "moveset": "adept"},
            {"kind": "melee", "x": 1162.0, "y": 223.0, "min_x": 1136.0, "max_x": 1196.0},
        ],
    },
    {
        "id": "elite_hall",
        "title": "第三间 · 内殿",
        "subtitle": "第一章（占位）· 精英房 · 清场后择一奖励",
        "kind": "elite",
        "palette": "sanctum",
        "width": 1152.0,
        "start": Vector2(40.0, 221.0),
        "exit": true,
        "exit_y": 206.0,
        "clear_media": 10,
        "reward": "item",
        "solids": [
            Rect2(0.0, 238.0, 230.0, 82.0),
            Rect2(230.0, 206.0, 110.0, 114.0),
            Rect2(340.0, 174.0, 120.0, 146.0),
            Rect2(516.0, 174.0, 90.0, 146.0),
            Rect2(606.0, 238.0, 240.0, 82.0),
            Rect2(900.0, 238.0, 252.0, 82.0),
            Rect2(1000.0, 206.0, 152.0, 114.0),
        ],
        "enemies": [
            {"kind": "melee", "x": 160.0, "y": 223.0, "min_x": 70.0, "max_x": 224.0},
            {"kind": "ranged", "x": 288.0, "y": 191.0, "min_x": 236.0, "max_x": 334.0},
            {"kind": "melee", "x": 398.0, "y": 159.0, "min_x": 346.0, "max_x": 454.0, "moveset": "brute"},
            {"kind": "ranged", "x": 558.0, "y": 159.0, "min_x": 522.0, "max_x": 600.0, "elite": true, "hp": 48, "damage": 12, "speed": 40.0},
            {"kind": "melee", "x": 660.0, "y": 223.0, "min_x": 612.0, "max_x": 735.0},
            {"kind": "melee", "x": 790.0, "y": 223.0, "min_x": 735.0, "max_x": 840.0, "elite": true, "hp": 65, "damage": 14, "speed": 56.0},
            {"kind": "melee", "x": 950.0, "y": 223.0, "min_x": 906.0, "max_x": 994.0, "moveset": "brute"},
            {"kind": "ranged", "x": 1062.0, "y": 191.0, "min_x": 1006.0, "max_x": 1146.0},
            {"kind": "melee", "x": 1112.0, "y": 191.0, "min_x": 1006.0, "max_x": 1146.0},
        ],
    },
    {
        "id": "event_hall",
        "title": "事件房 · 静堂",
        "subtitle": "第一章（占位）· 事件房（暂代 Boss 后的第二次三选一）",
        "kind": "event",
        "palette": "event",
        "width": 800.0,
        "start": Vector2(96.0, 221.0),
        "exit": false,
        "exit_y": 238.0,
        "clear_media": 0,
        "reward": "",
        "altar": true,
        "solids": [
            Rect2(0.0, 238.0, 800.0, 82.0),
        ],
        "enemies": [],
    },
]

const EVENT := {
    "title": "事件房 · 无名供台",
    "subtitle": "第一章 · 烛火同倾，供台无名",
    "body": "静堂中央只剩一张无名的供台。\n台面上摆着两样东西：一枚仍带余温的香囊，和一张写着「灵媒」二字的旧纸。\n四下没有风，烛火却都朝同一个方向倾斜。",
    "choices": [
        {"id": "offering_item", "name": "请下供品", "desc": "灵媒 +10，并获得一次道具三选一。"},
        {"id": "incense_media", "name": "折作香火", "desc": "灵媒 +10，并额外获得 15 灵媒。"},
        {"id": "rest_heal", "name": "就地休整", "desc": "灵媒 +10，并回复 30 点生命（不超过上限）。"},
    ],
}

const EVENT_HEAL := 30
const EVENT_EXTRA_MEDIA := 15
