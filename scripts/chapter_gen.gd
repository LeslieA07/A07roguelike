extends RefCounted
class_name ChapterGen
## 《死亡细胞》式 Chunk 随机房间拼接器（第一章占位版）。
## 保持既有线性流程骨架（普通房 → 普通房 → 精英房 → 事件房）与确定性种子：
## 每间战斗房 = 安全入口段 + 2~3 个手工预制战斗 Chunk（支持水平镜像翻转） + 出口收尾段。
## 所有地形几何在数据层保证：
## - 相邻断口与台阶高差均在合法跳跃 / 二段跳 / 梯子可达范围内；
## - 任意单向薄平台下方均有实心地面或下层安全落点（不会下穿进无底深坑）；
## - 任意梯子顶面与上方薄平台顶面齐平、底端落于合法表面；
## - 敌人全部从槽位按权重抽取，落脚点与巡逻区间严格落在所属表面内。

const BASE_Y := 238.0
const HIGH_Y := 206.0
const SOLID_BOTTOM_Y := 320.0
const PLATFORM_THICKNESS := 6.0
const LADDER_WIDTH := 18.0
const ENEMY_HALF_HEIGHT := 15.0
const ENTRY_WIDTH := 160.0
const EXIT_WIDTH := 160.0

## 合法性校验阈值（同时供 gen_test 复用）：
## 顺面单跳约 58.9px，二段跳总升约 100px；水平跨度单跳约 74px、二段跳约 132px。
const MAX_SAFE_GAP_WIDTH := 72.0
const MAX_SINGLE_JUMP_RISE := 48.0
const MAX_DOUBLE_JUMP_RISE := 84.0
const MAX_LADDER_REACH_RISE := 96.0


static func generate_chapter(seed_value: int) -> Array[Dictionary]:
	var rooms: Array[Dictionary] = []
	rooms.append(_generate_combat_room(
		0,
		"combat_a",
		"第一间 · 前厅",
		"第一章（占位）· 清场后到右侧门按 F 继续",
		"combat",
		"hall",
		5,
		"",
		seed_value,
		3,
		4,
		9,
		12,
		0
	))
	rooms.append(_generate_combat_room(
		1,
		"combat_b",
		"第二间 · 回廊",
		"第一章（占位）· 立体错层、薄平台与梯道",
		"combat",
		"gallery",
		5,
		"",
		seed_value,
		4,
		5,
		11,
		14,
		0
	))
	rooms.append(_generate_combat_room(
		2,
		"elite_hall",
		"第三间 · 内殿",
		"第一章（占位）· 精英房 · 清场后择一奖励",
		"elite",
		"sanctum",
		10,
		"item",
		seed_value,
		4,
		5,
		11,
		14,
		2
	))
	rooms.append(_generate_event_room())
	_assign_chapter_cursed_shrines(seed_value, rooms)
	return rooms


static func _room_rng(seed_value: int, room_idx: int, stream_salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	# 按房间与子系统派生独立种子，避免某一房间的抽取变动影响其他房间。
	var mixed := int(seed_value) * 2654435761 + (room_idx + 1) * 2246822519 + stream_salt * 3266489917
	rng.seed = mixed
	return rng


static func _generate_event_room() -> Dictionary:
	return {
		"id": "event_hall",
		"title": "事件房 · 静堂",
		"subtitle": "第一章（占位）· 事件房（暂代 Boss 后的第二次三选一）",
		"kind": "event",
		"palette": "event",
		"width": 1100.0,
		"start": Vector2(96.0, BASE_Y - 17.0),
		"exit": false,
		"exit_y": BASE_Y,
		"clear_media": 0,
		"reward": "",
		"altar": true,
		"solids": [Rect2(0.0, BASE_Y, 1100.0, SOLID_BOTTOM_Y - BASE_Y)],
		"platforms": [],
		"ladders": [],
		"enemies": [],
		"cursed_slots": [
			{"x": 890.0, "surface_y": BASE_Y},
		],
		"cursed_shrines": [],
		"chunk_ids": ["event_sanctum"],
	}


static func _generate_combat_room(
	room_idx: int,
	room_id: String,
	title: String,
	subtitle: String,
	kind: String,
	palette: String,
	clear_media: int,
	reward: String,
	seed_value: int,
	min_chunks: int,
	max_chunks: int,
	min_enemies: int,
	max_enemies: int,
	elite_count: int
) -> Dictionary:
	var layout_rng := _room_rng(seed_value, room_idx, 1)
	var enemy_rng := _room_rng(seed_value, room_idx, 2)
	var chunk_count := layout_rng.randi_range(min_chunks, max_chunks)

	var solids: Array = [Rect2(0.0, BASE_Y, ENTRY_WIDTH, SOLID_BOTTOM_Y - BASE_Y)]
	var platforms: Array = []
	var ladders: Array = []
	var all_slots: Array[Dictionary] = []
	var all_cursed_slots: Array[Dictionary] = []
	var chunk_ids: Array[String] = []

	var cursor_x := ENTRY_WIDTH
	var cursor_y := BASE_Y
	var last_base_id := ""
	var has_pit := false
	var variants := _all_chunk_variants()

	for step in chunk_count:
		var is_last := step == chunk_count - 1
		var candidates: Array[Dictionary] = []
		for v in variants:
			if absf(float(v["entry_y"]) - cursor_y) > 0.5:
				continue
			if str(v["base_id"]) == last_base_id:
				continue
			candidates.append(v)
		if candidates.is_empty():
			for v in variants:
				if absf(float(v["entry_y"]) - cursor_y) <= 0.5:
					candidates.append(v)

		# 保证每间战斗房都至少包含一段需要跨越的断口，维持跳跃节奏。
		if is_last and not has_pit:
			var pit_only: Array[Dictionary] = []
			for c in candidates:
				if bool(c.get("has_pit", false)):
					pit_only.append(c)
			if not pit_only.is_empty():
				candidates = pit_only

		var picked := _pick_weighted_chunk(layout_rng, candidates)
		var w := float(picked["width"])
		last_base_id = str(picked["base_id"])
		if bool(picked.get("has_pit", false)):
			has_pit = true
		chunk_ids.append(str(picked["id"]))

		for r_v in picked["solids"]:
			var r: Rect2 = r_v
			solids.append(Rect2(r.position.x + cursor_x, r.position.y, r.size.x, r.size.y))
		for p_v in picked["platforms"]:
			var p: Rect2 = p_v
			platforms.append(Rect2(p.position.x + cursor_x, p.position.y, p.size.x, p.size.y))
		for l_v in picked["ladders"]:
			var l: Dictionary = l_v
			ladders.append({
				"x": float(l["x"]) + cursor_x,
				"top_y": float(l["top_y"]),
				"bottom_y": float(l["bottom_y"]),
				"width": float(l.get("width", LADDER_WIDTH)),
			})
		for s_v in picked["enemy_slots"]:
			var s: Dictionary = s_v
			all_slots.append({
				"x": float(s["x"]) + cursor_x,
				"surface_y": float(s["surface_y"]),
				"min_x": float(s["min_x"]) + cursor_x,
				"max_x": float(s["max_x"]) + cursor_x,
				"role": str(s.get("role", "any")),
				"weight": float(s.get("weight", 1.0)),
			})
		for c_v in picked.get("cursed_slots", []):
			var c: Dictionary = c_v
			all_cursed_slots.append({
				"x": float(c["x"]) + cursor_x,
				"surface_y": float(c["surface_y"]),
			})

		cursor_x += w
		cursor_y = float(picked["exit_y"])

	# 出口收尾段：平稳承接最后一段出口高度，放 1 个守门槽位。
	var exit_solid := Rect2(cursor_x, cursor_y, EXIT_WIDTH, SOLID_BOTTOM_Y - cursor_y)
	solids.append(exit_solid)
	all_slots.append({
		"x": cursor_x + 76.0,
		"surface_y": cursor_y,
		"min_x": cursor_x + 16.0,
		"max_x": cursor_x + EXIT_WIDTH - 28.0,
		"role": "melee",
		"weight": 0.95,
	})
	var total_width := cursor_x + EXIT_WIDTH

	var merged_solids := _merge_adjacent_solids(solids)
	var target_enemies := clampi(enemy_rng.randi_range(min_enemies, max_enemies), 1, all_slots.size())
	var enemies := _populate_enemies(enemy_rng, all_slots, target_enemies, room_idx, elite_count)

	return {
		"id": room_id,
		"title": title,
		"subtitle": subtitle,
		"kind": kind,
		"palette": palette,
		"width": total_width,
		"start": Vector2(40.0, BASE_Y - 17.0),
		"exit": true,
		"exit_y": cursor_y,
		"clear_media": clear_media,
		"reward": reward,
		"solids": merged_solids,
		"platforms": platforms,
		"ladders": ladders,
		"enemies": enemies,
		"cursed_slots": all_cursed_slots,
		"cursed_shrines": [],
		"chunk_ids": chunk_ids,
	}


static func _merge_adjacent_solids(raw: Array) -> Array:
	var rects: Array[Rect2] = []
	for item in raw:
		rects.append(item as Rect2)
	rects.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	var merged: Array = []
	for r in rects:
		if merged.is_empty():
			merged.append(r)
			continue
		var prev: Rect2 = merged[merged.size() - 1]
		if absf(prev.end.x - r.position.x) <= 0.5 and absf(prev.position.y - r.position.y) <= 0.5:
			merged[merged.size() - 1] = Rect2(
				prev.position.x,
				prev.position.y,
				r.end.x - prev.position.x,
				maxf(prev.size.y, r.size.y)
			)
		else:
			merged.append(r)
	return merged


static func _pick_weighted_chunk(rng: RandomNumberGenerator, candidates: Array[Dictionary]) -> Dictionary:
	var total := 0.0
	for c in candidates:
		total += maxf(float(c.get("weight", 1.0)), 0.01)
	var roll := rng.randf() * total
	var acc := 0.0
	for c in candidates:
		acc += maxf(float(c.get("weight", 1.0)), 0.01)
		if roll <= acc:
			return c
	return candidates[candidates.size() - 1]


static func _populate_enemies(
	rng: RandomNumberGenerator,
	slots: Array[Dictionary],
	target_count: int,
	room_idx: int,
	elite_count: int
) -> Array:
	var pool: Array[Dictionary] = []
	for s in slots:
		pool.append(s)

	var chosen: Array[Dictionary] = []
	var elites_to_place := mini(elite_count, mini(target_count, pool.size()))

	# 1. 精英房优先在 elite_anchor 槽位放置精英（1 近战精英 + 1 远程精英）。
	var elite_slots: Array[Dictionary] = []
	for _i in elites_to_place:
		var idx := _pick_slot_index(rng, pool, true)
		elite_slots.append(pool[idx])
		pool.remove_at(idx)

	# 2. 其余槽位按权重无放回抽取。
	var normal_slots: Array[Dictionary] = []
	while chosen.size() + elite_slots.size() + normal_slots.size() < target_count and not pool.is_empty():
		var idx := _pick_slot_index(rng, pool, false)
		normal_slots.append(pool[idx])
		pool.remove_at(idx)

	# 按 x 从左到右稳定排序后再分配具体敌种，保证输出确定且节奏清晰。
	elite_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)
	normal_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)

	for i in elite_slots.size():
		var slot: Dictionary = elite_slots[i]
		var make_ranged := (i % 2 == 0) if elite_slots.size() >= 2 else (rng.randf() < 0.5)
		if make_ranged:
			chosen.append({
				"kind": "ranged",
				"x": float(slot["x"]),
				"y": float(slot["surface_y"]) - ENEMY_HALF_HEIGHT,
				"min_x": float(slot["min_x"]),
				"max_x": float(slot["max_x"]),
				"elite": true,
				"hp": 48,
				"damage": 12,
				"speed": 40.0,
			})
		else:
			chosen.append({
				"kind": "melee",
				"x": float(slot["x"]),
				"y": float(slot["surface_y"]) - ENEMY_HALF_HEIGHT,
				"min_x": float(slot["min_x"]),
				"max_x": float(slot["max_x"]),
				"elite": true,
				"hp": 65,
				"damage": 14,
				"speed": 56.0,
			})

	for slot in normal_slots:
		var archetype := _roll_enemy_archetype(rng, str(slot.get("role", "any")), room_idx)
		var def := {
			"kind": str(archetype["kind"]),
			"x": float(slot["x"]),
			"y": float(slot["surface_y"]) - ENEMY_HALF_HEIGHT,
			"min_x": float(slot["min_x"]),
			"max_x": float(slot["max_x"]),
		}
		var mv := str(archetype.get("moveset", ""))
		if mv != "":
			def["moveset"] = mv
		chosen.append(def)

	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["x"]) - float(b["x"])) > 0.01:
			return float(a["x"]) < float(b["x"])
		return float(a["y"]) < float(b["y"])
	)
	return chosen


static func _pick_slot_index(rng: RandomNumberGenerator, pool: Array[Dictionary], prefer_elite: bool) -> int:
	var total := 0.0
	var weights: Array[float] = []
	for s in pool:
		var w := maxf(float(s.get("weight", 1.0)), 0.1)
		if prefer_elite and str(s.get("role", "")) == "elite_anchor":
			w *= 4.0
		weights.append(w)
		total += w
	var roll := rng.randf() * total
	var acc := 0.0
	for i in weights.size():
		acc += weights[i]
		if roll <= acc:
			return i
	return weights.size() - 1


static func _roll_enemy_archetype(rng: RandomNumberGenerator, role: String, room_idx: int) -> Dictionary:
	# 按房间推进逐步提升 brute / adept（可破招金框怪）权重。
	var late_bonus := 0.35 * float(room_idx)
	var table: Array[Dictionary] = []
	match role:
		"ranged":
			table = [
				{"kind": "ranged", "moveset": "", "w": 1.3},
				{"kind": "ranged", "moveset": "adept", "w": 0.9 + late_bonus},
			]
		"heavy":
			table = [
				{"kind": "melee", "moveset": "brute", "w": 1.8 + late_bonus},
				{"kind": "melee", "moveset": "", "w": 0.8},
			]
		"melee":
			table = [
				{"kind": "melee", "moveset": "", "w": 1.5},
				{"kind": "melee", "moveset": "brute", "w": 0.9 + late_bonus},
			]
		_:
			table = [
				{"kind": "melee", "moveset": "", "w": 1.2},
				{"kind": "melee", "moveset": "brute", "w": 0.9 + late_bonus},
				{"kind": "ranged", "moveset": "", "w": 0.9},
				{"kind": "ranged", "moveset": "adept", "w": 0.7 + late_bonus},
			]
	var total := 0.0
	for item in table:
		total += float(item["w"])
	var roll := rng.randf() * total
	var acc := 0.0
	for item in table:
		acc += float(item["w"])
		if roll <= acc:
			return item
	return table[table.size() - 1]


static func _assign_chapter_cursed_shrines(seed_value: int, rooms: Array[Dictionary]) -> void:
	## 整章统一抽样：全 6 件诅咒遗物洗牌不重复，整章随机在 1~2 间房刷出晦龛。
	var rng := _room_rng(seed_value, 99, 3)
	var item_pool: Array[String] = [
		"curse_salt",
		"curse_tendon",
		"curse_cross",
		"curse_stone",
		"curse_skull",
		"curse_lens",
	]
	for i in range(item_pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := item_pool[i]
		item_pool[i] = item_pool[j]
		item_pool[j] = tmp

	var room_indices: Array[int] = []
	for i in rooms.size():
		var slots: Array = rooms[i].get("cursed_slots", [])
		if not slots.is_empty():
			room_indices.append(i)
	for i in range(room_indices.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := room_indices[i]
		room_indices[i] = room_indices[j]
		room_indices[j] = tmp

	var target_count := mini(rng.randi_range(1, 2), mini(room_indices.size(), item_pool.size()))
	for k in target_count:
		var r_idx := room_indices[k]
		var slots: Array = rooms[r_idx].get("cursed_slots", [])
		var slot: Dictionary = slots[rng.randi_range(0, slots.size() - 1)]
		rooms[r_idx]["cursed_shrines"] = [{
			"item_id": item_pool[k],
			"x": float(slot["x"]),
			"surface_y": float(slot["surface_y"]),
		}]
	for r in rooms:
		r.erase("cursed_slots")


static func flip_chunk(chunk: Dictionary) -> Dictionary:
	## 水平镜像翻转一个 Chunk：宽度不变，entry_y / exit_y 互换，所有几何与槽位左右对称。
	var w := float(chunk["width"])
	var flipped_solids: Array = []
	for r_v in chunk["solids"]:
		var r: Rect2 = r_v
		flipped_solids.append(Rect2(w - r.end.x, r.position.y, r.size.x, r.size.y))
	flipped_solids.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)

	var flipped_platforms: Array = []
	for p_v in chunk["platforms"]:
		var p: Rect2 = p_v
		flipped_platforms.append(Rect2(w - p.end.x, p.position.y, p.size.x, p.size.y))
	flipped_platforms.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)

	var flipped_ladders: Array = []
	for l_v in chunk["ladders"]:
		var l: Dictionary = l_v
		flipped_ladders.append({
			"x": w - float(l["x"]),
			"top_y": float(l["top_y"]),
			"bottom_y": float(l["bottom_y"]),
			"width": float(l.get("width", LADDER_WIDTH)),
		})
	flipped_ladders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)

	var flipped_slots: Array = []
	for s_v in chunk["enemy_slots"]:
		var s: Dictionary = s_v
		flipped_slots.append({
			"x": w - float(s["x"]),
			"surface_y": float(s["surface_y"]),
			"min_x": w - float(s["max_x"]),
			"max_x": w - float(s["min_x"]),
			"role": str(s.get("role", "any")),
			"weight": float(s.get("weight", 1.0)),
		})
	flipped_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)

	var flipped_cursed: Array = []
	for c_v in chunk.get("cursed_slots", []):
		var c: Dictionary = c_v
		flipped_cursed.append({
			"x": w - float(c["x"]),
			"surface_y": float(c["surface_y"]),
		})
	flipped_cursed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)

	return {
		"id": str(chunk["id"]) + "_flip",
		"base_id": str(chunk.get("base_id", chunk["id"])),
		"width": w,
		"entry_y": float(chunk["exit_y"]),
		"exit_y": float(chunk["entry_y"]),
		"has_pit": bool(chunk.get("has_pit", false)),
		"weight": float(chunk.get("weight", 1.0)),
		"solids": flipped_solids,
		"platforms": flipped_platforms,
		"ladders": flipped_ladders,
		"enemy_slots": flipped_slots,
		"cursed_slots": flipped_cursed,
	}


static func _all_chunk_variants() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in chunk_library():
		var base := raw.duplicate(true)
		base["base_id"] = str(base["id"])
		out.append(base)
		if bool(base.get("can_flip", true)):
			out.append(flip_chunk(base))
	return out


static func chunk_library() -> Array[Dictionary]:
	## 手工预制的 8 个战斗 Chunk 片段库（全部经过高差、下穿落点、梯顶齐平与巡逻区间校验）。
	return [
		{
			"id": "double_deck_hall",
			"width": 300.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, BASE_Y, 300.0, SOLID_BOTTOM_Y - BASE_Y),
			],
			"platforms": [
				Rect2(68.0, 186.0, 164.0, PLATFORM_THICKNESS),
				Rect2(132.0, 142.0, 108.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 96.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 150.0, "surface_y": BASE_Y, "min_x": 24.0, "max_x": 276.0, "role": "melee", "weight": 1.2},
				{"x": 176.0, "surface_y": 186.0, "min_x": 78.0, "max_x": 222.0, "role": "elite_anchor", "weight": 1.3},
				{"x": 188.0, "surface_y": 142.0, "min_x": 142.0, "max_x": 230.0, "role": "ranged", "weight": 1.0},
				{"x": 256.0, "surface_y": BASE_Y, "min_x": 180.0, "max_x": 288.0, "role": "heavy", "weight": 1.0},
			],
			"cursed_slots": [
				{"x": 216.0, "surface_y": 142.0},
			],
		},
		{
			"id": "pit_bridge_tower",
			"width": 320.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"can_flip": true,
			"has_pit": true,
			"weight": 1.15,
			"solids": [
				Rect2(0.0, BASE_Y, 130.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(184.0, BASE_Y, 136.0, SOLID_BOTTOM_Y - BASE_Y),
			],
			"platforms": [
				Rect2(16.0, 182.0, 98.0, PLATFORM_THICKNESS),
				Rect2(200.0, 182.0, 104.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 42.0, "top_y": 182.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 82.0, "surface_y": 182.0, "min_x": 26.0, "max_x": 104.0, "role": "ranged", "weight": 1.1},
				{"x": 86.0, "surface_y": BASE_Y, "min_x": 16.0, "max_x": 118.0, "role": "melee", "weight": 1.0},
				{"x": 248.0, "surface_y": BASE_Y, "min_x": 196.0, "max_x": 308.0, "role": "heavy", "weight": 1.2},
				{"x": 252.0, "surface_y": 182.0, "min_x": 210.0, "max_x": 294.0, "role": "elite_anchor", "weight": 1.2},
			],
			"cursed_slots": [
				{"x": 284.0, "surface_y": 182.0},
			],
		},
		{
			"id": "step_ascent_loft",
			"width": 300.0,
			"entry_y": BASE_Y,
			"exit_y": HIGH_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, BASE_Y, 148.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(148.0, HIGH_Y, 152.0, SOLID_BOTTOM_Y - HIGH_Y),
			],
			"platforms": [
				Rect2(20.0, 174.0, 112.0, PLATFORM_THICKNESS),
				Rect2(170.0, 150.0, 110.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 48.0, "top_y": 174.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 92.0, "surface_y": BASE_Y, "min_x": 18.0, "max_x": 136.0, "role": "melee", "weight": 1.0},
				{"x": 94.0, "surface_y": 174.0, "min_x": 30.0, "max_x": 122.0, "role": "ranged", "weight": 1.1},
				{"x": 224.0, "surface_y": HIGH_Y, "min_x": 160.0, "max_x": 288.0, "role": "elite_anchor", "weight": 1.3},
				{"x": 228.0, "surface_y": 150.0, "min_x": 180.0, "max_x": 270.0, "role": "ranged", "weight": 1.0},
			],
			"cursed_slots": [
				{"x": 258.0, "surface_y": 150.0},
			],
		},
		{
			"id": "sunken_courtyard",
			"width": 320.0,
			"entry_y": HIGH_Y,
			"exit_y": HIGH_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, HIGH_Y, 76.0, SOLID_BOTTOM_Y - HIGH_Y),
				Rect2(76.0, BASE_Y, 168.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(244.0, HIGH_Y, 76.0, SOLID_BOTTOM_Y - HIGH_Y),
			],
			"platforms": [
				Rect2(96.0, 186.0, 128.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 120.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 168.0, "surface_y": BASE_Y, "min_x": 88.0, "max_x": 232.0, "role": "heavy", "weight": 1.3},
				{"x": 176.0, "surface_y": 186.0, "min_x": 106.0, "max_x": 214.0, "role": "elite_anchor", "weight": 1.2},
				{"x": 282.0, "surface_y": HIGH_Y, "min_x": 254.0, "max_x": 308.0, "role": "ranged", "weight": 0.9},
			],
			"cursed_slots": [
				{"x": 200.0, "surface_y": 186.0},
			],
		},
		{
			"id": "belfry_shaft",
			"width": 280.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, BASE_Y, 96.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(96.0, HIGH_Y, 88.0, SOLID_BOTTOM_Y - HIGH_Y),
				Rect2(184.0, BASE_Y, 96.0, SOLID_BOTTOM_Y - BASE_Y),
			],
			"platforms": [
				Rect2(12.0, 178.0, 72.0, PLATFORM_THICKNESS),
				Rect2(96.0, 146.0, 88.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 140.0, "top_y": 146.0, "bottom_y": HIGH_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 48.0, "surface_y": 178.0, "min_x": 22.0, "max_x": 74.0, "role": "ranged", "weight": 1.0},
				{"x": 140.0, "surface_y": HIGH_Y, "min_x": 106.0, "max_x": 174.0, "role": "heavy", "weight": 1.2},
				{"x": 140.0, "surface_y": 146.0, "min_x": 106.0, "max_x": 174.0, "role": "elite_anchor", "weight": 1.2},
				{"x": 232.0, "surface_y": BASE_Y, "min_x": 196.0, "max_x": 268.0, "role": "melee", "weight": 1.1},
			],
			"cursed_slots": [
				{"x": 116.0, "surface_y": 146.0},
			],
		},
		{
			"id": "split_canyon",
			"width": 340.0,
			"entry_y": BASE_Y,
			"exit_y": HIGH_Y,
			"can_flip": true,
			"has_pit": true,
			"weight": 1.15,
			"solids": [
				Rect2(0.0, BASE_Y, 92.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(144.0, HIGH_Y, 96.0, SOLID_BOTTOM_Y - HIGH_Y),
				Rect2(292.0, HIGH_Y, 48.0, SOLID_BOTTOM_Y - HIGH_Y),
			],
			"platforms": [
				Rect2(150.0, 152.0, 84.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 172.0, "top_y": 152.0, "bottom_y": HIGH_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 48.0, "surface_y": BASE_Y, "min_x": 14.0, "max_x": 80.0, "role": "melee", "weight": 1.0},
				{"x": 196.0, "surface_y": HIGH_Y, "min_x": 156.0, "max_x": 228.0, "role": "heavy", "weight": 1.2},
				{"x": 198.0, "surface_y": 152.0, "min_x": 160.0, "max_x": 224.0, "role": "elite_anchor", "weight": 1.2},
			],
			"cursed_slots": [
				{"x": 218.0, "surface_y": 152.0},
			],
		},
		{
			"id": "catwalk_galleria",
			"width": 320.0,
			"entry_y": HIGH_Y,
			"exit_y": BASE_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, HIGH_Y, 116.0, SOLID_BOTTOM_Y - HIGH_Y),
				Rect2(116.0, BASE_Y, 204.0, SOLID_BOTTOM_Y - BASE_Y),
			],
			"platforms": [
				Rect2(20.0, 150.0, 82.0, PLATFORM_THICKNESS),
				Rect2(134.0, 186.0, 166.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 274.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 60.0, "surface_y": 150.0, "min_x": 30.0, "max_x": 92.0, "role": "ranged", "weight": 1.0},
				{"x": 64.0, "surface_y": HIGH_Y, "min_x": 16.0, "max_x": 104.0, "role": "melee", "weight": 1.0},
				{"x": 204.0, "surface_y": BASE_Y, "min_x": 128.0, "max_x": 304.0, "role": "heavy", "weight": 1.2},
				{"x": 212.0, "surface_y": 186.0, "min_x": 144.0, "max_x": 290.0, "role": "elite_anchor", "weight": 1.3},
			],
			"cursed_slots": [
				{"x": 86.0, "surface_y": 150.0},
			],
		},
		{
			"id": "altar_terrace",
			"width": 300.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"can_flip": true,
			"has_pit": false,
			"weight": 1.0,
			"solids": [
				Rect2(0.0, BASE_Y, 92.0, SOLID_BOTTOM_Y - BASE_Y),
				Rect2(92.0, HIGH_Y, 116.0, SOLID_BOTTOM_Y - HIGH_Y),
				Rect2(208.0, BASE_Y, 92.0, SOLID_BOTTOM_Y - BASE_Y),
			],
			"platforms": [
				Rect2(12.0, 178.0, 68.0, PLATFORM_THICKNESS),
				Rect2(106.0, 148.0, 88.0, PLATFORM_THICKNESS),
				Rect2(220.0, 178.0, 68.0, PLATFORM_THICKNESS),
			],
			"ladders": [
				{"x": 150.0, "top_y": 148.0, "bottom_y": HIGH_Y, "width": LADDER_WIDTH},
			],
			"enemy_slots": [
				{"x": 46.0, "surface_y": 178.0, "min_x": 22.0, "max_x": 70.0, "role": "ranged", "weight": 1.0},
				{"x": 150.0, "surface_y": HIGH_Y, "min_x": 102.0, "max_x": 198.0, "role": "elite_anchor", "weight": 1.3},
				{"x": 150.0, "surface_y": 148.0, "min_x": 116.0, "max_x": 184.0, "role": "ranged", "weight": 1.0},
				{"x": 254.0, "surface_y": BASE_Y, "min_x": 220.0, "max_x": 288.0, "role": "melee", "weight": 1.1},
			],
			"cursed_slots": [
				{"x": 176.0, "surface_y": 148.0},
			],
		},
	]
