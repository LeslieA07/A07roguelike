extends RefCounted
class_name ChapterGen
## 《死亡细胞》式 6×4 宏观二维网格无缝大地图生成器（第一章：坠钟修道院）。
## 保持 generate_chapter(seed_value) -> Array[Dictionary] 接口兼容，返回 1 张 2880×960 无缝大图：
## - 6×4 宏观网格（单格 480×240 px），按确定性种子生成 14~18 个连通房间格（约 60%~75% 覆盖率）；
## - 拓扑包含：起点厅 → 蜿蜒主干道 → 至少 3 条独立支路/死胡同（覆盖上层钟楼、中层回廊、下层墓室）→ 终点圣所；
## - 左右连通留出 112px 高门洞，上下连通开辟 128px 宽立体竖井，配齐分段铁梯与多层可下穿单向薄板；
## - 未激活空白格全部用实心墙封死，整图外围闭环封顶；
## - 探索点位：独立支路静堂放置无名供台（altar_pos），死胡同/高低支路末端放置 1~2 座不重复晦龛，
##   独立内殿放置 2 名精英镇守者，全图分散 24~30 只普通怪（总怪约 26~32 只）。

const GRID_COLS := 6
const GRID_ROWS := 4
const CELL_W := 480.0
const CELL_H := 240.0
const MAP_W := float(GRID_COLS) * CELL_W
const MAP_H := float(GRID_ROWS) * CELL_H

const WALL_W := 24.0
const TOP_CEILING_H := 24.0
const LOCAL_FLOOR_Y := 208.0
const FLOOR_THICKNESS := 32.0
const DOOR_TOP_Y := 96.0
const SHAFT_LEFT := 176.0
const SHAFT_RIGHT := 304.0
const SHAFT_WIDTH := SHAFT_RIGHT - SHAFT_LEFT

# 保留旧常量符号以兼容外部脚本与测试引用
const BASE_Y := 238.0
const HIGH_Y := 206.0
const SOLID_BOTTOM_Y := 320.0
const PLATFORM_THICKNESS := 6.0
const LADDER_WIDTH := 18.0
const ENEMY_HALF_HEIGHT := 15.0
const ENEMY_HALF_WIDTH := 7.0
const ENTRY_WIDTH := 160.0
const EXIT_WIDTH := 160.0

## 物理可达性硬约束（同时供 gen_test 校验复用）
const MAX_SAFE_GAP_WIDTH := 72.0
const MAX_SINGLE_JUMP_RISE := 48.0
const MAX_DOUBLE_JUMP_RISE := 84.0
const MAX_LADDER_REACH_RISE := 96.0


static func generate_chapter(seed_value: int) -> Array[Dictionary]:
	var topo_rng := _stream_rng(seed_value, 1)
	var geo_rng := _stream_rng(seed_value, 2)
	var enemy_rng := _stream_rng(seed_value, 3)
	var shrine_rng := _stream_rng(seed_value, 4)

	var topo := _build_macro_topology(topo_rng)
	var world := _assemble_seamless_world(topo, geo_rng, enemy_rng, shrine_rng)
	return [world]


static func _stream_rng(seed_value: int, stream_salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	var mixed := int(seed_value) * 2654435761 + stream_salt * 2246822519 + 3266489917
	rng.seed = mixed
	return rng


static func _cell_key(c: Vector2i) -> int:
	return c.y * GRID_COLS + c.x


static func _edge_key(a: Vector2i, b: Vector2i) -> String:
	var ka := _cell_key(a)
	var kb := _cell_key(b)
	return "%d_%d" % [mini(ka, kb), maxi(ka, kb)]


static func _in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < GRID_COLS and c.y >= 0 and c.y < GRID_ROWS


static func _zone_for_row(gy: int) -> String:
	if gy <= 0:
		return "belfry"
	if gy >= GRID_ROWS - 1:
		return "crypt"
	return "cloister"


static func _shuffle_vec2i(rng: RandomNumberGenerator, arr: Array[Vector2i]) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# ───────────────────────── 6×4 宏观拓扑生成 ─────────────────────────

static func _build_macro_topology(rng: RandomNumberGenerator) -> Dictionary:
	var target_cells := rng.randi_range(14, 18)
	var active: Dictionary = {} # int -> Vector2i
	var edges: Dictionary = {}  # String -> [Vector2i, Vector2i]
	var spine_keys: Dictionary = {}

	var add_cell := func(c: Vector2i) -> void:
		active[_cell_key(c)] = c

	var connect_cells := func(a: Vector2i, b: Vector2i) -> void:
		active[_cell_key(a)] = a
		active[_cell_key(b)] = b
		edges[_edge_key(a, b)] = [a, b]

	# 1. 起点厅（左列中层）→ 蜿蜒主干道 → 右列终点圣所
	var start_gy := rng.randi_range(1, 2)
	var start_cell := Vector2i(0, start_gy)
	add_cell.call(start_cell)
	spine_keys[_cell_key(start_cell)] = true

	var cur := start_cell
	for next_x in range(1, GRID_COLS):
		# 在部分列做中层上下折跃，制造立体主线节奏
		if next_x >= 1 and next_x <= 4 and rng.randf() < 0.55:
			var alt_y := 2 if cur.y == 1 else 1
			var turn_cell := Vector2i(cur.x, alt_y)
			if not active.has(_cell_key(turn_cell)):
				connect_cells.call(cur, turn_cell)
				spine_keys[_cell_key(turn_cell)] = true
				cur = turn_cell
		var right_cell := Vector2i(next_x, cur.y)
		connect_cells.call(cur, right_cell)
		spine_keys[_cell_key(right_cell)] = true
		cur = right_cell
	var exit_cell := cur

	# 2. 分支一：上层钟楼支路（必达 gy == 0，并横向延伸 1~2 格形成高处死胡同）
	var top_roots: Array[Vector2i] = []
	for k in active.keys():
		var c: Vector2i = active[k]
		if c != start_cell and c != exit_cell and c.y == 1:
			top_roots.append(c)
	if top_roots.is_empty():
		var bridge_up := Vector2i(2, 1)
		connect_cells.call(Vector2i(2, 2), bridge_up)
		top_roots.append(bridge_up)
	_shuffle_vec2i(rng, top_roots)
	var belfry_root := top_roots[0]
	var belfry_cur := Vector2i(belfry_root.x, 0)
	connect_cells.call(belfry_root, belfry_cur)
	var belfry_dir := 1 if (belfry_cur.x <= 2 or (belfry_cur.x < 4 and rng.randf() < 0.5)) else -1
	var belfry_len := rng.randi_range(1, 2)
	for _step in belfry_len:
		var nxt := Vector2i(belfry_cur.x + belfry_dir, 0)
		if _in_grid(nxt) and not active.has(_cell_key(nxt)):
			connect_cells.call(belfry_cur, nxt)
			belfry_cur = nxt
		else:
			var rev := Vector2i(belfry_cur.x - belfry_dir, 0)
			if _in_grid(rev) and not active.has(_cell_key(rev)):
				connect_cells.call(belfry_cur, rev)
				belfry_cur = rev

	# 3. 分支二：下层地下墓室支路（必达 gy == 3，并横向延伸 2 格形成深层地窖支路）
	var bot_roots: Array[Vector2i] = []
	for k in active.keys():
		var c: Vector2i = active[k]
		if c != start_cell and c != exit_cell and c.y == 2 and c.x != belfry_root.x:
			bot_roots.append(c)
	if bot_roots.is_empty():
		for k in active.keys():
			var c: Vector2i = active[k]
			if c != start_cell and c != exit_cell and c.y == 2:
				bot_roots.append(c)
	if bot_roots.is_empty():
		var mid_x := 3 if belfry_root.x != 3 else 2
		var bridge_down := Vector2i(mid_x, 2)
		connect_cells.call(Vector2i(mid_x, 1), bridge_down)
		bot_roots.append(bridge_down)
	_shuffle_vec2i(rng, bot_roots)
	var crypt_root := bot_roots[0]
	var crypt_entry := Vector2i(crypt_root.x, 3)
	connect_cells.call(crypt_root, crypt_entry)
	var crypt_cur := crypt_entry
	var crypt_dir := 1 if (crypt_cur.x <= 2 or (crypt_cur.x < 4 and rng.randf() < 0.5)) else -1
	for _step in 2:
		var nxt := Vector2i(crypt_cur.x + crypt_dir, 3)
		if _in_grid(nxt) and not active.has(_cell_key(nxt)):
			connect_cells.call(crypt_cur, nxt)
			crypt_cur = nxt
		else:
			crypt_dir = -crypt_dir
			var alt := Vector2i(crypt_cur.x + crypt_dir, 3)
			if _in_grid(alt) and not active.has(_cell_key(alt)):
				connect_cells.call(crypt_cur, alt)
				crypt_cur = alt

	# 4. 分支三及树状补足：继续从非起终点向外生长独立侧翼支路，直至达到 14~18 格
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	var guard := 0
	while active.size() < target_cells and guard < 64:
		guard += 1
		var candidates: Array[Array] = []
		var sorted_keys := active.keys()
		sorted_keys.sort()
		for k in sorted_keys:
			var u: Vector2i = active[k]
			if u == start_cell or u == exit_cell:
				continue
			for d in dirs:
				var v := u + d
				if not _in_grid(v) or active.has(_cell_key(v)):
					continue
				candidates.append([u, v])
		if candidates.is_empty():
			break
		var pick: Array = candidates[rng.randi_range(0, candidates.size() - 1)]
		connect_cells.call(pick[0], pick[1])

	# 构建邻接门表
	var doors_map: Dictionary = {}
	for k in active.keys():
		doors_map[k] = {"left": false, "right": false, "up": false, "down": false}
	for ek in edges.keys():
		var pair: Array = edges[ek]
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		var ka := _cell_key(a)
		var kb := _cell_key(b)
		if b.x == a.x + 1:
			doors_map[ka]["right"] = true
			doors_map[kb]["left"] = true
		elif b.x == a.x - 1:
			doors_map[ka]["left"] = true
			doors_map[kb]["right"] = true
		elif b.y == a.y + 1:
			doors_map[ka]["down"] = true
			doors_map[kb]["up"] = true
		elif b.y == a.y - 1:
			doors_map[ka]["up"] = true
			doors_map[kb]["down"] = true

	# 统计每个激活格的连通度数，识别死胡同（degree == 1 且非 start/exit）
	var degrees: Dictionary = {}
	var dead_ends: Array[Vector2i] = []
	var branch_cells: Array[Vector2i] = []
	var sorted_active := active.keys()
	sorted_active.sort()
	for k in sorted_active:
		var c: Vector2i = active[k]
		var dm: Dictionary = doors_map[k]
		var deg := int(dm["left"]) + int(dm["right"]) + int(dm["up"]) + int(dm["down"])
		degrees[k] = deg
		if c != start_cell and c != exit_cell:
			if deg == 1:
				dead_ends.append(c)
			if not spine_keys.has(k):
				branch_cells.append(c)

	# 5. 分配关键探索厅室：
	# (A) 无名供台（altar）：优先放在一条独立支路的死胡同末端（保留底层横向墓室给深渊战斗）
	var altar_candidates: Array[Vector2i] = []
	for c in dead_ends:
		if not (c.y == 3 and not bool(doors_map[_cell_key(c)]["up"])):
			altar_candidates.append(c)
	if altar_candidates.is_empty():
		altar_candidates = dead_ends.duplicate()
	if altar_candidates.is_empty():
		altar_candidates = branch_cells.duplicate()
	_shuffle_vec2i(rng, altar_candidates)
	var altar_cell: Vector2i = altar_candidates[0]

	# (B) 精英镇守区（elite_wing）：优先选距离起点 >= 3 的独立支路厅或主干后段枢要大殿（不与 start/exit/altar 重合）
	var elite_candidates: Array[Vector2i] = []
	for k in sorted_active:
		var c: Vector2i = active[k]
		if c == start_cell or c == exit_cell or c == altar_cell:
			continue
		var dist := absi(c.x - start_cell.x) + absi(c.y - start_cell.y)
		if dist >= 3:
			elite_candidates.append(c)
	if elite_candidates.is_empty():
		for k in sorted_active:
			var c: Vector2i = active[k]
			if c != start_cell and c != exit_cell and c != altar_cell:
				elite_candidates.append(c)
	_shuffle_vec2i(rng, elite_candidates)
	var elite_cell: Vector2i = elite_candidates[0]

	# (C) 选定 1 个最底层（gy == 3）无竖井顶口的战斗格放置无底深渊裂隙（供跳跃与坠落回拉机制生效）
	var abyss_cell := Vector2i(-1, -1)
	for k in sorted_active:
		var c: Vector2i = active[k]
		if c.y != GRID_ROWS - 1:
			continue
		if c == start_cell or c == exit_cell or c == altar_cell or c == elite_cell:
			continue
		var dm: Dictionary = doors_map[k]
		if not bool(dm["up"]):
			abyss_cell = c
			break
	if abyss_cell == Vector2i(-1, -1):
		for k in sorted_active:
			var c: Vector2i = active[k]
			if c.y == GRID_ROWS - 1 and c != start_cell and c != exit_cell and c != altar_cell and c != elite_cell:
				abyss_cell = c
				break

	return {
		"active": active,
		"doors": doors_map,
		"degrees": degrees,
		"spine_keys": spine_keys,
		"start_cell": start_cell,
		"exit_cell": exit_cell,
		"altar_cell": altar_cell,
		"elite_cell": elite_cell,
		"abyss_cell": abyss_cell,
	}


# ───────────────────────── 几何、刷怪与晦龛装配 ─────────────────────────

static func _assemble_seamless_world(
	topo: Dictionary,
	geo_rng: RandomNumberGenerator,
	enemy_rng: RandomNumberGenerator,
	shrine_rng: RandomNumberGenerator
) -> Dictionary:
	var active: Dictionary = topo["active"]
	var doors_map: Dictionary = topo["doors"]
	var degrees: Dictionary = topo["degrees"]
	var spine_keys: Dictionary = topo["spine_keys"]
	var start_cell: Vector2i = topo["start_cell"]
	var exit_cell: Vector2i = topo["exit_cell"]
	var altar_cell: Vector2i = topo["altar_cell"]
	var elite_cell: Vector2i = topo["elite_cell"]
	var abyss_cell: Vector2i = topo["abyss_cell"]

	var solids: Array[Rect2] = []
	var platforms: Array[Rect2] = []
	var ladders: Array[Dictionary] = []
	var normal_slots: Array[Dictionary] = []
	var elite_wing_slots: Array[Dictionary] = []
	var dead_end_shrine_slots: Array[Dictionary] = []
	var branch_shrine_slots: Array[Dictionary] = []
	var fallback_shrine_slots: Array[Dictionary] = []
	var cells_meta: Array[Dictionary] = []

	var start_pos := Vector2(
		float(start_cell.x) * CELL_W + 84.0,
		float(start_cell.y) * CELL_H + LOCAL_FLOOR_Y - 17.0
	)
	var exit_pos := Vector2(
		float(exit_cell.x) * CELL_W + 396.0,
		float(exit_cell.y) * CELL_H + LOCAL_FLOOR_Y
	)
	var altar_pos := Vector2(
		float(altar_cell.x) * CELL_W + 240.0,
		float(altar_cell.y) * CELL_H + 192.0
	)

	for gy in GRID_ROWS:
		for gx in GRID_COLS:
			var c := Vector2i(gx, gy)
			var k := _cell_key(c)
			var ox := float(gx) * CELL_W
			var oy := float(gy) * CELL_H
			if not active.has(k):
				# 未激活空白格：整块 480×240 实心封墙
				solids.append(Rect2(ox, oy, CELL_W, CELL_H))
				continue

			var dm: Dictionary = doors_map[k]
			var deg: int = int(degrees[k])
			var is_spine := spine_keys.has(k)
			var role := "main" if is_spine else "branch"
			if c == start_cell:
				role = "start"
			elif c == exit_cell:
				role = "exit"
			elif c == altar_cell:
				role = "altar"
			elif c == elite_cell:
				role = "elite_wing"
			elif deg == 1:
				role = "dead_end"

			var is_abyss := (c == abyss_cell)
			if c == altar_cell and (bool(dm["up"]) or bool(dm["down"])):
				# 若静堂恰好带有竖井口，供台放在右侧平整石地，避免挡住竖井中轴
				altar_pos = Vector2(ox + 368.0, oy + LOCAL_FLOOR_Y)

			var cell_geo := _build_cell_geometry(c, ox, oy, dm, role, is_abyss, geo_rng)
			for r in cell_geo["solids"]:
				solids.append(r)
			for p in cell_geo["platforms"]:
				platforms.append(p)
			for l in cell_geo["ladders"]:
				ladders.append(l)

			for s in cell_geo["enemy_slots"]:
				var slot: Dictionary = s
				var sx := float(slot["x"])
				var sy := float(slot["surface_y"])
				if Vector2(sx, sy).distance_to(start_pos) < 220.0:
					continue
				if c == elite_cell:
					elite_wing_slots.append(slot)
				elif c != start_cell and c != altar_cell:
					normal_slots.append(slot)

			for cs in cell_geo["cursed_slots"]:
				var cslot: Dictionary = cs
				if c == start_cell or c == exit_cell or c == altar_cell:
					continue
				if deg == 1 and not is_spine:
					dead_end_shrine_slots.append(cslot)
				elif not is_spine or gy == 0 or gy == GRID_ROWS - 1:
					branch_shrine_slots.append(cslot)
				else:
					fallback_shrine_slots.append(cslot)

			cells_meta.append({
				"gx": gx,
				"gy": gy,
				"role": role,
				"zone": _zone_for_row(gy),
				"is_elite_wing": c == elite_cell,
				"degree": deg,
				"doors": dm.duplicate(),
				"rect": Rect2(ox, oy, CELL_W, CELL_H),
				"template": str(cell_geo["template"]),
			})

	var merged_solids := _merge_row_solids(solids)

	# 生成敌人：精英镇守厅 2 精英 + 2 护卫；全图其余厅室 22~28 只普通怪（总普通怪 24~30，总怪 26~32）
	var enemies: Array[Dictionary] = []
	var elite_target := mini(4, elite_wing_slots.size())
	var elite_enemies := _populate_enemies(enemy_rng, elite_wing_slots, elite_target, 2, 2, true)
	for e in elite_enemies:
		enemies.append(e)

	var normal_target := clampi(enemy_rng.randi_range(22, 28), 1, normal_slots.size())
	var roam_enemies := _populate_enemies(enemy_rng, normal_slots, normal_target, 1, 0, false)
	for e in roam_enemies:
		enemies.append(e)

	enemies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["x"]) - float(b["x"])) > 0.01:
			return float(a["x"]) < float(b["x"])
		return float(a["y"]) < float(b["y"])
	)

	# 生成 1~2 座不重复晦龛：优先放在主线之外的死胡同或高/低层支路末端
	var shrines := _pick_cursed_shrines(
		shrine_rng,
		dead_end_shrine_slots,
		branch_shrine_slots,
		fallback_shrine_slots
	)

	return {
		"id": "abbey_sprawl",
		"title": "第一章 · 坠钟修道院",
		"subtitle": "无缝立体回廊 · 诛灭内殿双精英开启终门，搜寻静堂供台与死胡同晦龛",
		"kind": "chapter_map",
		"palette": "hall",
		"width": MAP_W,
		"height": MAP_H,
		"start": start_pos,
		"exit": true,
		"exit_pos": exit_pos,
		"exit_y": exit_pos.y,
		"altar": true,
		"altar_pos": altar_pos,
		"clear_media": 10,
		"reward": "item",
		"cells": cells_meta,
		"elite_wing_cell": elite_cell,
		"solids": merged_solids,
		"platforms": platforms,
		"ladders": ladders,
		"enemies": enemies,
		"cursed_shrines": shrines,
	}


static func _build_cell_geometry(
	c: Vector2i,
	ox: float,
	oy: float,
	doors: Dictionary,
	role: String,
	is_abyss: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	var solids: Array[Rect2] = []
	var platforms: Array[Rect2] = []
	var ladders: Array[Dictionary] = []
	var enemy_slots: Array[Dictionary] = []
	var cursed_slots: Array[Dictionary] = []

	var has_left := bool(doors["left"])
	var has_right := bool(doors["right"])
	var has_up := bool(doors["up"])
	var has_down := bool(doors["down"])

	# 1. 顶层穹顶封盖（gy == 0）
	if c.y == 0:
		solids.append(Rect2(ox, oy, CELL_W, TOP_CEILING_H))

	# 2. 左右边界与 112px 高通道门洞（ly ∈ [96, 208]）
	if has_left:
		solids.append(Rect2(ox, oy, WALL_W, DOOR_TOP_Y))
		solids.append(Rect2(ox, oy + LOCAL_FLOOR_Y, WALL_W, FLOOR_THICKNESS))
	else:
		solids.append(Rect2(ox, oy, WALL_W, CELL_H))

	if has_right:
		solids.append(Rect2(ox + CELL_W - WALL_W, oy, WALL_W, DOOR_TOP_Y))
		solids.append(Rect2(ox + CELL_W - WALL_W, oy + LOCAL_FLOOR_Y, WALL_W, FLOOR_THICKNESS))
	else:
		solids.append(Rect2(ox + CELL_W - WALL_W, oy, WALL_W, CELL_H))

	# 3. 底板：竖井开口 / 底层深渊裂隙 / 完整石地
	if has_down:
		solids.append(Rect2(ox + WALL_W, oy + LOCAL_FLOOR_Y, SHAFT_LEFT - WALL_W, FLOOR_THICKNESS))
		solids.append(Rect2(ox + SHAFT_RIGHT, oy + LOCAL_FLOOR_Y, (CELL_W - WALL_W) - SHAFT_RIGHT, FLOOR_THICKNESS))
		platforms.append(Rect2(ox + SHAFT_LEFT, oy + LOCAL_FLOOR_Y, SHAFT_WIDTH, PLATFORM_THICKNESS))
	elif is_abyss and not has_up:
		# 宽 56px 的无底深渊裂隙 lx ∈ [212, 268]，左右实心台各宽 188px
		solids.append(Rect2(ox + WALL_W, oy + LOCAL_FLOOR_Y, 188.0, FLOOR_THICKNESS))
		solids.append(Rect2(ox + 268.0, oy + LOCAL_FLOOR_Y, 188.0, FLOOR_THICKNESS))
	elif is_abyss and has_up:
		# 带上竖井的底层格：深渊裂隙放在右侧无薄板区 lx ∈ [344, 396]（宽 52px）
		solids.append(Rect2(ox + WALL_W, oy + LOCAL_FLOOR_Y, 320.0, FLOOR_THICKNESS))
		solids.append(Rect2(ox + 396.0, oy + LOCAL_FLOOR_Y, 60.0, FLOOR_THICKNESS))
	else:
		solids.append(Rect2(ox + WALL_W, oy + LOCAL_FLOOR_Y, CELL_W - WALL_W * 2.0, FLOOR_THICKNESS))

	# 4. 室内立体结构模板
	var template_name := role
	if has_up:
		# 上方有竖井落入本格：配齐 3 段铁梯（每段高 80px <= 96px）与多层可下穿薄板
		template_name = "vertical_shaft"
		platforms.append(Rect2(ox + 168.0, oy + 48.0, 144.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 168.0, oy + 128.0, 144.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 64.0, oy + 168.0, 84.0, PLATFORM_THICKNESS))
		if not is_abyss:
			platforms.append(Rect2(ox + 332.0, oy + 88.0, 84.0, PLATFORM_THICKNESS))

		ladders.append({"x": ox + 240.0, "top_y": oy - 32.0, "bottom_y": oy + 48.0, "width": LADDER_WIDTH})
		ladders.append({"x": ox + 206.0, "top_y": oy + 48.0, "bottom_y": oy + 128.0, "width": LADDER_WIDTH})
		ladders.append({"x": ox + 274.0, "top_y": oy + 128.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})

		enemy_slots.append({"x": ox + 112.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 40.0, "max_x": ox + 164.0, "role": "melee", "weight": 1.1})
		if not is_abyss:
			enemy_slots.append({"x": ox + 368.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 314.0, "max_x": ox + 440.0, "role": "heavy", "weight": 1.1})
			enemy_slots.append({"x": ox + 374.0, "surface_y": oy + 88.0, "min_x": ox + 342.0, "max_x": ox + 406.0, "role": "ranged", "weight": 1.0})
			cursed_slots.append({"x": ox + 382.0, "surface_y": oy + 88.0})
		enemy_slots.append({"x": ox + 240.0, "surface_y": oy + 128.0, "min_x": ox + 180.0, "max_x": ox + 300.0, "role": "elite_anchor", "weight": 1.2})
		enemy_slots.append({"x": ox + 240.0, "surface_y": oy + 48.0, "min_x": ox + 180.0, "max_x": ox + 300.0, "role": "ranged", "weight": 1.0})
		cursed_slots.append({"x": ox + 106.0, "surface_y": oy + 168.0})
	elif has_down:
		# 竖井顶口厅：井口左右配二层悬廊与攀爬梯，方便俯瞰与高处探索
		template_name = "shaft_crown"
		platforms.append(Rect2(ox + 64.0, oy + 144.0, 112.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 304.0, oy + 144.0, 112.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 92.0, "top_y": oy + 144.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
		if role != "start" and role != "altar":
			enemy_slots.append({"x": ox + 116.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 40.0, "max_x": ox + 166.0, "role": "melee", "weight": 1.0})
			enemy_slots.append({"x": ox + 368.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 314.0, "max_x": ox + 440.0, "role": "heavy", "weight": 1.1})
			enemy_slots.append({"x": ox + 124.0, "surface_y": oy + 144.0, "min_x": ox + 76.0, "max_x": ox + 166.0, "role": "ranged", "weight": 1.0})
			enemy_slots.append({"x": ox + 360.0, "surface_y": oy + 144.0, "min_x": ox + 314.0, "max_x": ox + 406.0, "role": "elite_anchor", "weight": 1.2})
		cursed_slots.append({"x": ox + 372.0, "surface_y": oy + 144.0})
	elif role == "start":
		template_name = "start_narthex"
		platforms.append(Rect2(ox + 164.0, oy + 148.0, 176.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 196.0, "top_y": oy + 148.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
	elif role == "altar":
		template_name = "silent_chapel"
		# 中央微抬 16px 静堂祭坛台（实心石阶），上方两侧对称烛架薄台
		solids.append(Rect2(ox + 156.0, oy + 192.0, 168.0, 16.0))
		platforms.append(Rect2(ox + 64.0, oy + 140.0, 84.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 332.0, oy + 140.0, 84.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 88.0, "top_y": oy + 140.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
	elif role == "exit":
		template_name = "exit_sanctuary"
		platforms.append(Rect2(ox + 84.0, oy + 146.0, 184.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 116.0, "top_y": oy + 146.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
		enemy_slots.append({"x": ox + 196.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 48.0, "max_x": ox + 340.0, "role": "heavy", "weight": 1.3})
		enemy_slots.append({"x": ox + 184.0, "surface_y": oy + 146.0, "min_x": ox + 96.0, "max_x": ox + 256.0, "role": "ranged", "weight": 1.1})
	elif role == "elite_wing":
		template_name = "elite_inner_sanctum"
		# 精英内殿：宽敞底层冲杀场 + 左右双层翼台 + 顶层中央秘龛台
		platforms.append(Rect2(ox + 68.0, oy + 146.0, 132.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 280.0, oy + 146.0, 132.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 184.0, oy + 92.0, 112.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 96.0, "top_y": oy + 146.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
		ladders.append({"x": ox + 384.0, "top_y": oy + 146.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
		ladders.append({"x": ox + 196.0, "top_y": oy + 92.0, "bottom_y": oy + 146.0, "width": LADDER_WIDTH})
		enemy_slots.append({"x": ox + 240.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 56.0, "max_x": ox + 424.0, "role": "elite_anchor", "weight": 2.0})
		enemy_slots.append({"x": ox + 344.0, "surface_y": oy + 146.0, "min_x": ox + 292.0, "max_x": ox + 400.0, "role": "elite_anchor", "weight": 2.0})
		enemy_slots.append({"x": ox + 136.0, "surface_y": oy + 146.0, "min_x": ox + 80.0, "max_x": ox + 188.0, "role": "ranged", "weight": 1.1})
		enemy_slots.append({"x": ox + 140.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 48.0, "max_x": ox + 320.0, "role": "melee", "weight": 1.1})
		cursed_slots.append({"x": ox + 244.0, "surface_y": oy + 92.0})
	elif is_abyss:
		template_name = "abyss_crypt_bridge"
		# 无底深渊裂隙 lx ∈ [212, 268]，薄平台仅架设在左右实心地面正上方
		platforms.append(Rect2(ox + 64.0, oy + 148.0, 128.0, PLATFORM_THICKNESS))
		platforms.append(Rect2(ox + 288.0, oy + 148.0, 128.0, PLATFORM_THICKNESS))
		ladders.append({"x": ox + 92.0, "top_y": oy + 148.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
		enemy_slots.append({"x": ox + 132.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 44.0, "max_x": ox + 198.0, "role": "melee", "weight": 1.1})
		enemy_slots.append({"x": ox + 356.0, "surface_y": oy + LOCAL_FLOOR_Y, "min_x": ox + 282.0, "max_x": ox + 436.0, "role": "heavy", "weight": 1.2})
		enemy_slots.append({"x": ox + 352.0, "surface_y": oy + 148.0, "min_x": ox + 300.0, "max_x": ox + 404.0, "role": "ranged", "weight": 1.1})
		cursed_slots.append({"x": ox + 384.0, "surface_y": oy + 148.0})
	else:
		# 4 种可水平镜像翻转的标准立体战斗厅变体
		var variant := rng.randi_range(0, 3)
		var flip := rng.randf() < 0.5
		var fx := func(lx: float, w: float = 0.0) -> float:
			return (CELL_W - lx - w) if flip else lx
		var fslot := func(lx: float, mn: float, mx: float, sy: float, srole: String, w: float) -> Dictionary:
			if flip:
				return {"x": ox + (CELL_W - lx), "surface_y": oy + sy, "min_x": ox + (CELL_W - mx), "max_x": ox + (CELL_W - mn), "role": srole, "weight": w}
			return {"x": ox + lx, "surface_y": oy + sy, "min_x": ox + mn, "max_x": ox + mx, "role": srole, "weight": w}

		match variant:
			0:
				template_name = "cloister_tiers_flip" if flip else "cloister_tiers"
				platforms.append(Rect2(ox + fx.call(88.0, 212.0), oy + 150.0, 212.0, PLATFORM_THICKNESS))
				platforms.append(Rect2(ox + fx.call(196.0, 148.0), oy + 96.0, 148.0, PLATFORM_THICKNESS))
				ladders.append({"x": ox + fx.call(118.0), "top_y": oy + 150.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
				ladders.append({"x": ox + fx.call(228.0), "top_y": oy + 96.0, "bottom_y": oy + 150.0, "width": LADDER_WIDTH})
				enemy_slots.append(fslot.call(200.0, 44.0, 436.0, LOCAL_FLOOR_Y, "melee", 1.2))
				enemy_slots.append(fslot.call(368.0, 240.0, 436.0, LOCAL_FLOOR_Y, "heavy", 1.1))
				enemy_slots.append(fslot.call(176.0, 100.0, 288.0, 150.0, "melee", 1.0))
				enemy_slots.append(fslot.call(284.0, 210.0, 332.0, 96.0, "ranged", 1.1))
				cursed_slots.append({"x": ox + fx.call(316.0), "surface_y": oy + 96.0})
			1:
				template_name = "stepped_nave_flip" if flip else "stepped_nave"
				# 中央隆起 32px 实心石台（ly = 176，高差 32px <= 单跳 48px）+ 高层悬板
				solids.append(Rect2(ox + fx.call(152.0, 176.0), oy + 176.0, 176.0, 32.0))
				platforms.append(Rect2(ox + fx.call(168.0, 144.0), oy + 116.0, 144.0, PLATFORM_THICKNESS))
				ladders.append({"x": ox + fx.call(196.0), "top_y": oy + 116.0, "bottom_y": oy + 176.0, "width": LADDER_WIDTH})
				enemy_slots.append(fslot.call(92.0, 42.0, 140.0, LOCAL_FLOOR_Y, "melee", 1.0))
				enemy_slots.append(fslot.call(240.0, 164.0, 316.0, 176.0, "heavy", 1.3))
				enemy_slots.append(fslot.call(252.0, 180.0, 300.0, 116.0, "ranged", 1.1))
				enemy_slots.append(fslot.call(392.0, 340.0, 436.0, LOCAL_FLOOR_Y, "melee", 1.0))
				cursed_slots.append({"x": ox + fx.call(286.0), "surface_y": oy + 116.0})
			2:
				template_name = "sunken_trench_flip" if flip else "sunken_trench"
				# 左右两侧各抬升 24px 实心侧台，中央形成沉降槽 + 跨槽铁栈桥
				solids.append(Rect2(ox + fx.call(84.0, 84.0), oy + 184.0, 84.0, 24.0))
				solids.append(Rect2(ox + fx.call(312.0, 84.0), oy + 184.0, 84.0, 24.0))
				platforms.append(Rect2(ox + fx.call(140.0, 200.0), oy + 136.0, 200.0, PLATFORM_THICKNESS))
				ladders.append({"x": ox + fx.call(240.0), "top_y": oy + 136.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
				enemy_slots.append(fslot.call(240.0, 180.0, 300.0, LOCAL_FLOOR_Y, "heavy", 1.2))
				enemy_slots.append(fslot.call(126.0, 94.0, 158.0, 184.0, "ranged", 1.0))
				enemy_slots.append(fslot.call(256.0, 154.0, 326.0, 136.0, "melee", 1.1))
				cursed_slots.append({"x": ox + fx.call(164.0), "surface_y": oy + 136.0})
			_:
				template_name = "belfry_loft_flip" if flip else "belfry_loft"
				# 三级递进秘阁：非常适合支路死胡同藏匿晦龛
				platforms.append(Rect2(ox + fx.call(72.0, 184.0), oy + 152.0, 184.0, PLATFORM_THICKNESS))
				platforms.append(Rect2(ox + fx.call(184.0, 196.0), oy + 96.0, 196.0, PLATFORM_THICKNESS))
				ladders.append({"x": ox + fx.call(104.0), "top_y": oy + 152.0, "bottom_y": oy + LOCAL_FLOOR_Y, "width": LADDER_WIDTH})
				ladders.append({"x": ox + fx.call(216.0), "top_y": oy + 96.0, "bottom_y": oy + 152.0, "width": LADDER_WIDTH})
				enemy_slots.append(fslot.call(260.0, 44.0, 436.0, LOCAL_FLOOR_Y, "melee", 1.2))
				enemy_slots.append(fslot.call(164.0, 86.0, 242.0, 152.0, "heavy", 1.1))
				enemy_slots.append(fslot.call(300.0, 198.0, 366.0, 96.0, "ranged", 1.1))
				cursed_slots.append({"x": ox + fx.call(352.0), "surface_y": oy + 96.0})

	return {
		"template": template_name,
		"solids": solids,
		"platforms": platforms,
		"ladders": ladders,
		"enemy_slots": enemy_slots,
		"cursed_slots": cursed_slots,
	}


static func _merge_row_solids(raw: Array[Rect2]) -> Array[Rect2]:
	## 只合并同顶边 Y 且同高度 H、水平首尾紧贴的实心块（保留完整 2D 几何高度，不破坏下层天花板）。
	var rects: Array[Rect2] = raw.duplicate()
	rects.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		if absf(a.position.y - b.position.y) > 0.5:
			return a.position.y < b.position.y
		if absf(a.size.y - b.size.y) > 0.5:
			return a.size.y < b.size.y
		return a.position.x < b.position.x
	)
	var merged: Array[Rect2] = []
	for r in rects:
		if merged.is_empty():
			merged.append(r)
			continue
		var prev := merged[merged.size() - 1]
		if (
			absf(prev.position.y - r.position.y) <= 0.5
			and absf(prev.size.y - r.size.y) <= 0.5
			and absf(prev.end.x - r.position.x) <= 0.5
		):
			merged[merged.size() - 1] = Rect2(
				prev.position.x,
				prev.position.y,
				maxf(prev.end.x, r.end.x) - prev.position.x,
				prev.size.y
			)
		else:
			merged.append(r)
	return merged


static func _populate_enemies(
	rng: RandomNumberGenerator,
	slots: Array[Dictionary],
	target_count: int,
	tier_idx: int,
	elite_count: int,
	mark_elite_wing: bool
) -> Array[Dictionary]:
	var pool: Array[Dictionary] = slots.duplicate(true)
	var chosen: Array[Dictionary] = []
	var elites_to_place := mini(elite_count, mini(target_count, pool.size()))

	var elite_slots: Array[Dictionary] = []
	for _i in elites_to_place:
		var idx := _pick_slot_index(rng, pool, true)
		elite_slots.append(pool[idx])
		pool.remove_at(idx)

	var normal_slots: Array[Dictionary] = []
	while elite_slots.size() + normal_slots.size() < target_count and not pool.is_empty():
		var idx := _pick_slot_index(rng, pool, false)
		normal_slots.append(pool[idx])
		pool.remove_at(idx)

	elite_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)
	normal_slots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["x"]) < float(b["x"])
	)

	for i in elite_slots.size():
		var slot: Dictionary = elite_slots[i]
		var make_ranged := (i % 2 == 1) if elite_slots.size() >= 2 else (rng.randf() < 0.5)
		if make_ranged:
			chosen.append({
				"kind": "ranged",
				"x": float(slot["x"]),
				"y": float(slot["surface_y"]) - ENEMY_HALF_HEIGHT,
				"min_x": float(slot["min_x"]),
				"max_x": float(slot["max_x"]),
				"elite": true,
				"is_elite_wing": mark_elite_wing,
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
				"is_elite_wing": mark_elite_wing,
				"hp": 65,
				"damage": 14,
				"speed": 56.0,
			})

	for slot in normal_slots:
		var depth_tier := tier_idx + int(float(slot["x"]) / 960.0)
		var archetype := _roll_enemy_archetype(rng, str(slot.get("role", "any")), depth_tier)
		var def := {
			"kind": str(archetype["kind"]),
			"x": float(slot["x"]),
			"y": float(slot["surface_y"]) - ENEMY_HALF_HEIGHT,
			"min_x": float(slot["min_x"]),
			"max_x": float(slot["max_x"]),
			"is_elite_wing": mark_elite_wing,
		}
		var mv := str(archetype.get("moveset", ""))
		if mv != "":
			def["moveset"] = mv
		chosen.append(def)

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


static func _roll_enemy_archetype(rng: RandomNumberGenerator, role: String, tier_idx: int) -> Dictionary:
	var late_bonus := 0.30 * float(tier_idx)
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


static func _pick_cursed_shrines(
	rng: RandomNumberGenerator,
	dead_end_slots: Array[Dictionary],
	branch_slots: Array[Dictionary],
	fallback_slots: Array[Dictionary]
) -> Array[Dictionary]:
	## 从 GameState.CURSED_ITEMS 洗牌不重复抽取 1~2 件，优先放置在死胡同与高/低层支路末端。
	var item_pool: Array[String] = []
	for item in GameState.CURSED_ITEMS:
		item_pool.append(str(item.get("id", "")))
	if item_pool.is_empty():
		item_pool = ["curse_salt", "curse_tendon", "curse_cross", "curse_stone", "curse_skull", "curse_lens"]
	for i in range(item_pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := item_pool[i]
		item_pool[i] = item_pool[j]
		item_pool[j] = tmp

	var ordered_tiers: Array[Array] = [
		dead_end_slots.duplicate(true),
		branch_slots.duplicate(true),
		fallback_slots.duplicate(true),
	]
	for tier in ordered_tiers:
		for i in range(tier.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: Dictionary = tier[i]
			tier[i] = tier[j]
			tier[j] = tmp

	var candidates: Array[Dictionary] = []
	for tier in ordered_tiers:
		for s in tier:
			candidates.append(s)

	var desired := mini(rng.randi_range(1, 2), item_pool.size())
	var out: Array[Dictionary] = []
	for slot in candidates:
		if out.size() >= desired:
			break
		var sx := float(slot["x"])
		var sy := float(slot["surface_y"])
		var too_close := false
		for existing in out:
			if Vector2(sx, sy).distance_to(Vector2(float(existing["x"]), float(existing["surface_y"]))) < 240.0:
				too_close = true
				break
		if too_close:
			continue
		out.append({
			"item_id": item_pool[out.size()],
			"x": sx,
			"surface_y": sy,
		})
	return out


# ───────────────────────── 向后兼容辅助（保留 Chunk 镜像接口） ─────────────────────────

static func flip_chunk(chunk: Dictionary) -> Dictionary:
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
	}


static func chunk_library() -> Array[Dictionary]:
	return [
		{
			"id": "double_deck_hall",
			"width": 300.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"has_pit": false,
			"weight": 1.0,
			"solids": [Rect2(0.0, BASE_Y, 300.0, SOLID_BOTTOM_Y - BASE_Y)],
			"platforms": [Rect2(68.0, 186.0, 164.0, PLATFORM_THICKNESS), Rect2(132.0, 142.0, 108.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 96.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 150.0, "surface_y": BASE_Y, "min_x": 24.0, "max_x": 276.0, "role": "melee", "weight": 1.2}],
		},
		{
			"id": "pit_bridge_tower",
			"width": 320.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"has_pit": true,
			"weight": 1.15,
			"solids": [Rect2(0.0, BASE_Y, 130.0, SOLID_BOTTOM_Y - BASE_Y), Rect2(184.0, BASE_Y, 136.0, SOLID_BOTTOM_Y - BASE_Y)],
			"platforms": [Rect2(16.0, 182.0, 98.0, PLATFORM_THICKNESS), Rect2(200.0, 182.0, 104.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 42.0, "top_y": 182.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 248.0, "surface_y": BASE_Y, "min_x": 196.0, "max_x": 308.0, "role": "heavy", "weight": 1.2}],
		},
		{
			"id": "step_ascent_loft",
			"width": 300.0,
			"entry_y": BASE_Y,
			"exit_y": HIGH_Y,
			"has_pit": false,
			"weight": 1.0,
			"solids": [Rect2(0.0, BASE_Y, 148.0, SOLID_BOTTOM_Y - BASE_Y), Rect2(148.0, HIGH_Y, 152.0, SOLID_BOTTOM_Y - HIGH_Y)],
			"platforms": [Rect2(20.0, 174.0, 112.0, PLATFORM_THICKNESS), Rect2(170.0, 150.0, 110.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 48.0, "top_y": 174.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 224.0, "surface_y": HIGH_Y, "min_x": 160.0, "max_x": 288.0, "role": "elite_anchor", "weight": 1.3}],
		},
		{
			"id": "sunken_courtyard",
			"width": 320.0,
			"entry_y": HIGH_Y,
			"exit_y": HIGH_Y,
			"has_pit": false,
			"weight": 1.0,
			"solids": [Rect2(0.0, HIGH_Y, 76.0, SOLID_BOTTOM_Y - HIGH_Y), Rect2(76.0, BASE_Y, 168.0, SOLID_BOTTOM_Y - BASE_Y), Rect2(244.0, HIGH_Y, 76.0, SOLID_BOTTOM_Y - HIGH_Y)],
			"platforms": [Rect2(96.0, 186.0, 128.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 120.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 168.0, "surface_y": BASE_Y, "min_x": 88.0, "max_x": 232.0, "role": "heavy", "weight": 1.3}],
		},
		{
			"id": "belfry_shaft",
			"width": 280.0,
			"entry_y": BASE_Y,
			"exit_y": BASE_Y,
			"has_pit": false,
			"weight": 1.0,
			"solids": [Rect2(0.0, BASE_Y, 96.0, SOLID_BOTTOM_Y - BASE_Y), Rect2(96.0, HIGH_Y, 88.0, SOLID_BOTTOM_Y - HIGH_Y), Rect2(184.0, BASE_Y, 96.0, SOLID_BOTTOM_Y - BASE_Y)],
			"platforms": [Rect2(12.0, 178.0, 72.0, PLATFORM_THICKNESS), Rect2(96.0, 146.0, 88.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 140.0, "top_y": 146.0, "bottom_y": HIGH_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 140.0, "surface_y": HIGH_Y, "min_x": 106.0, "max_x": 174.0, "role": "heavy", "weight": 1.2}],
		},
		{
			"id": "catwalk_galleria",
			"width": 320.0,
			"entry_y": HIGH_Y,
			"exit_y": BASE_Y,
			"has_pit": false,
			"weight": 1.0,
			"solids": [Rect2(0.0, HIGH_Y, 116.0, SOLID_BOTTOM_Y - HIGH_Y), Rect2(116.0, BASE_Y, 204.0, SOLID_BOTTOM_Y - BASE_Y)],
			"platforms": [Rect2(20.0, 150.0, 82.0, PLATFORM_THICKNESS), Rect2(134.0, 186.0, 166.0, PLATFORM_THICKNESS)],
			"ladders": [{"x": 274.0, "top_y": 186.0, "bottom_y": BASE_Y, "width": LADDER_WIDTH}],
			"enemy_slots": [{"x": 204.0, "surface_y": BASE_Y, "min_x": 128.0, "max_x": 304.0, "role": "heavy", "weight": 1.2}],
		},
	]
