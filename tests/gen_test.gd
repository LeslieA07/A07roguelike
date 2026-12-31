extends Node
## 《死亡细胞》式 6×4 宏观二维网格无缝大地图生成器专项回归：300 随机种子批量验证。
## 覆盖：
## 1. 确定性与拓扑多样性（不再出现重复地图）；
## 2. 单张 2880×960 无缝大图结构（14~18 激活格、上层钟楼/中层回廊/下层墓室、>=3 条支路/死胡同、空白格实心封死）；
## 3. 300 种子双层 BFS 连通性校验（宏观网格门洞连通 + 物理可站立表面有向机动图 BFS：
##    起点必须能到达 exit_pos、altar_pos、所有 cursed_shrines 和精英区，且无单向软锁）；
## 4. 所有单向薄平台下穿安全、梯子顶底对齐与高度上限、敌人刷点与巡逻区间不越界不悬空、晦龛不重复抽取。
## 运行：godot --headless --path . res://tests/gen_test.tscn

const SEED_COUNT := 300
const ROOM_EPS := 0.5
const PLAYER_HEADROOM := 34.0
const ENEMY_HALF_HEIGHT := 15.0
const ENEMY_HALF_WIDTH := 7.0
const MAX_JUMP_HORIZ_REACH := 112.0

var _checks := 0
var _failures: Array[String] = []


func _ready() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		_failures.append(label)


func _serialize_chapter(rooms: Array[Dictionary]) -> String:
	var compact: Array = []
	for r in rooms:
		var solids_arr: Array = []
		for s in r.get("solids", []):
			var rect: Rect2 = s
			solids_arr.append([rect.position.x, rect.position.y, rect.size.x, rect.size.y])
		var plats_arr: Array = []
		for p in r.get("platforms", []):
			var rect: Rect2 = p
			plats_arr.append([rect.position.x, rect.position.y, rect.size.x, rect.size.y])
		var cells_arr: Array = []
		for c in r.get("cells", []):
			var cd: Dictionary = c
			cells_arr.append([cd.get("gx", 0), cd.get("gy", 0), cd.get("role", ""), cd.get("template", "")])
		var ep: Vector2 = r.get("exit_pos", Vector2.ZERO)
		var ap: Vector2 = r.get("altar_pos", Vector2.ZERO)
		compact.append({
			"id": r.get("id", ""),
			"width": r.get("width", 0.0),
			"height": r.get("height", 0.0),
			"exit_pos": [ep.x, ep.y],
			"altar_pos": [ap.x, ap.y],
			"cells": cells_arr,
			"solids": solids_arr,
			"platforms": plats_arr,
			"ladders": r.get("ladders", []),
			"enemies": r.get("enemies", []),
			"shrines": r.get("cursed_shrines", []),
		})
	return JSON.stringify(compact)


func _extract_walk_surfaces(solids: Array, platforms: Array) -> Array[Dictionary]:
	## 提取整张 2D 大图中所有真正暴露且拥有 >=34px 角色头顶净空的可站立水平表面段，
	## 并把同高度首尾紧贴的地面/齐平薄板合并为连续可行走区段用于表面级 BFS。
	var raw_Surfs: Array[Dictionary] = []
	for s_v in solids:
		var r: Rect2 = s_v
		var y := r.position.y
		if y <= 1.0:
			continue
		var intervals: Array[Vector2] = [Vector2(r.position.x, r.end.x)]
		for o_v in solids:
			var o: Rect2 = o_v
			if o == r:
				continue
			# 上方在 [y - 34, y) 区间内压住顶面的实心块会阻断站立空间
			if o.position.y < y - 0.5 and o.end.y > y - PLAYER_HEADROOM + 0.5:
				var next_iv: Array[Vector2] = []
				for iv in intervals:
					if o.end.x <= iv.x + 0.5 or o.position.x >= iv.y - 0.5:
						next_iv.append(iv)
					else:
						if o.position.x > iv.x + 0.5:
							next_iv.append(Vector2(iv.x, o.position.x))
						if o.end.x < iv.y - 0.5:
							next_iv.append(Vector2(o.end.x, iv.y))
				intervals = next_iv
				if intervals.is_empty():
					break
		for iv in intervals:
			if iv.y - iv.x >= 12.0:
				raw_Surfs.append({"x1": iv.x, "x2": iv.y, "y": y, "oneway": false})

	for p_v in platforms:
		var p: Rect2 = p_v
		raw_Surfs.append({"x1": p.position.x, "x2": p.end.x, "y": p.position.y, "oneway": true})

	# 合并同高且水平首尾紧贴的表面段（用于连续平走判定）
	raw_Surfs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["y"]) - float(b["y"])) > 0.5:
			return float(a["y"]) < float(b["y"])
		return float(a["x1"]) < float(b["x1"])
	)
	var merged: Array[Dictionary] = []
	for s in raw_Surfs:
		if merged.is_empty():
			merged.append(s)
			continue
		var prev := merged[merged.size() - 1]
		if (
			absf(float(prev["y"]) - float(s["y"])) <= 0.5
			and bool(prev["oneway"]) == bool(s["oneway"])
			and float(s["x1"]) <= float(prev["x2"]) + 0.5
		):
			prev["x2"] = maxf(float(prev["x2"]), float(s["x2"]))
		else:
			merged.append(s)
	return merged


func _surface_index_at(x: float, foot_y: float, surfaces: Array[Dictionary]) -> int:
	for i in surfaces.size():
		var s := surfaces[i]
		if absf(float(s["y"]) - foot_y) <= 1.0 and x >= float(s["x1"]) - 1.0 and x <= float(s["x2"]) + 1.0:
			return i
	return -1


func _find_raw_supporting_rect(x: float, foot_y: float, solids: Array, platforms: Array) -> Rect2:
	for s_v in solids:
		var r: Rect2 = s_v
		if absf(r.position.y - foot_y) <= ROOM_EPS and x >= r.position.x - ROOM_EPS and x <= r.end.x + ROOM_EPS:
			return r
	for p_v in platforms:
		var r: Rect2 = p_v
		if absf(r.position.y - foot_y) <= ROOM_EPS and x >= r.position.x - ROOM_EPS and x <= r.end.x + ROOM_EPS:
			return r
	return Rect2()


func _has_headroom_at(x: float, foot_y: float, solids: Array, needed_h: float = 30.0) -> bool:
	var probe := Rect2(x - 6.0, foot_y - needed_h + 0.5, 12.0, needed_h - 1.0)
	for s_v in solids:
		var r: Rect2 = s_v
		if r.intersects(probe):
			return false
	return true


func _has_safe_drop_landing(plat: Rect2, solids: Array, platforms: Array) -> bool:
	var samples := 5
	for i in samples:
		var t := (float(i) + 0.5) / float(samples)
		var sx := lerpf(plat.position.x + 6.0, plat.end.x - 6.0, t)
		var found := false
		for s_v in solids:
			var r: Rect2 = s_v
			if r.position.y > plat.position.y + 4.0 and sx >= r.position.x + 1.5 and sx <= r.end.x - 1.5:
				found = true
				break
		if not found:
			for p_v in platforms:
				var p: Rect2 = p_v
				if p.position.y > plat.position.y + 4.0 and sx >= p.position.x + 1.5 and sx <= p.end.x - 1.5:
					found = true
					break
		if not found:
			return false
	return true


func _blocked_by_vertical_wall(x_from: float, x_to: float, band_top: float, band_bot: float, solids: Array) -> bool:
	var left := minf(x_from, x_to) + 1.0
	var right := maxf(x_from, x_to) - 1.0
	if right <= left:
		return false
	var top := band_top + 2.0
	var bot := band_bot - 2.0
	if bot <= top:
		return false
	var sweep := Rect2(left, top, right - left, bot - top)
	for s_v in solids:
		var r: Rect2 = s_v
		if r.intersects(sweep):
			return true
	return false


func _blocked_by_solid_floor_between(x_sample: float, upper_y: float, lower_y: float, solids: Array) -> bool:
	for s_v in solids:
		var r: Rect2 = s_v
		if x_sample >= r.position.x + 1.0 and x_sample <= r.end.x - 1.0:
			if r.position.y >= upper_y - 0.5 and r.position.y < lower_y - 0.5:
				return true
			if r.position.y < upper_y + 0.5 and r.end.y > upper_y + 1.0 and r.end.y <= lower_y + 0.5:
				return true
	return false


func _build_surface_reachability_graph(surfaces: Array[Dictionary], solids: Array, ladders: Array) -> Array[Array]:
	var n := surfaces.size()
	var adj: Array[Array] = []
	for _i in n:
		adj.append([])

	# 1. 梯子双向边（顶底对齐表面直通）
	for l_v in ladders:
		var l: Dictionary = l_v
		var lx := float(l["x"])
		var top_idx := _surface_index_at(lx, float(l["top_y"]), surfaces)
		var bot_idx := _surface_index_at(lx, float(l["bottom_y"]), surfaces)
		if top_idx >= 0 and bot_idx >= 0 and top_idx != bot_idx:
			if not adj[bot_idx].has(top_idx):
				adj[bot_idx].append(top_idx)
			if not adj[top_idx].has(bot_idx):
				adj[top_idx].append(bot_idx)

	# 2. 跳跃（同层跨坑 / 向上跳台）与下落（台沿走落 / 薄板下穿）
	for i in n:
		var a := surfaces[i]
		var ax1 := float(a["x1"])
		var ax2 := float(a["x2"])
		var ay := float(a["y"])
		for j in n:
			if i == j:
				continue
			var b := surfaces[j]
			var bx1 := float(b["x1"])
			var bx2 := float(b["x2"])
			var by := float(b["y"])

			var overlap_l := maxf(ax1, bx1)
			var overlap_r := minf(ax2, bx2)
			var h_gap := maxf(bx1 - ax2, ax1 - bx2)

			if by <= ay + 0.5:
				# 向上跳或同高跨断口：a -> b
				var rise := ay - by
				if rise > ChapterGen.MAX_DOUBLE_JUMP_RISE + 0.5:
					continue
				if h_gap > ChapterGen.MAX_SAFE_GAP_WIDTH + 0.5:
					continue
				if h_gap >= -0.5:
					var from_x := ax2 - 4.0 if bx1 >= ax2 - 0.5 else ax1 + 4.0
					var to_x := bx1 + 4.0 if bx1 >= ax2 - 0.5 else bx2 - 4.0
					var high_y := minf(ay, by)
					# 台阶侧立面在 [high_y, ay] 是台阶自身，角色起跳越过的是台阶顶面之上的净空带 [high_y - PLAYER_HEADROOM, high_y]
					if not _blocked_by_vertical_wall(from_x, to_x, high_y - PLAYER_HEADROOM, high_y, solids):
						adj[i].append(j)
				elif overlap_r - overlap_l >= 10.0:
					# 水平重叠：必须要求目标 b 是单向薄板且中间没有实心天花板挡头，或者从 a 的侧边绕跳上 b
					var sample_x := (overlap_l + overlap_r) * 0.5
					if bool(b["oneway"]) and not _blocked_by_solid_floor_between(sample_x, by, ay, solids):
						adj[i].append(j)
					elif (ax1 < bx1 - 6.0 and not _blocked_by_vertical_wall(bx1 - 6.0, bx1 + 6.0, by - PLAYER_HEADROOM, ay, solids)):
						adj[i].append(j)
					elif (ax2 > bx2 + 6.0 and not _blocked_by_vertical_wall(bx2 - 6.0, bx2 + 6.0, by - PLAYER_HEADROOM, ay, solids)):
						adj[i].append(j)
			else:
				# 向下落：a (高) -> b (低)
				var drop := by - ay
				if drop > ChapterGen.CELL_H + 40.0:
					continue
				if h_gap > MAX_JUMP_HORIZ_REACH:
					continue
				if overlap_r - overlap_l >= 10.0:
					var mid_x := (overlap_l + overlap_r) * 0.5
					# 若 a 本身包含单向薄板可直接下穿，或者从 a 的左右边缘走落到更宽的 b
					if not _blocked_by_solid_floor_between(mid_x, ay + 1.0, by, solids):
						if bool(a["oneway"]):
							adj[i].append(j)
						elif ax1 > bx1 + 8.0 and not _blocked_by_solid_floor_between(ax1 - 4.0, ay, by, solids):
							adj[i].append(j)
						elif ax2 < bx2 - 8.0 and not _blocked_by_solid_floor_between(ax2 + 4.0, ay, by, solids):
							adj[i].append(j)
				elif h_gap <= MAX_JUMP_HORIZ_REACH:
					var edge_from := ax2 - 2.0 if bx1 >= ax2 else ax1 + 2.0
					var edge_to := bx1 + 6.0 if bx1 >= ax2 else bx2 - 6.0
					if (
						not _blocked_by_vertical_wall(edge_from, edge_to, ay - 28.0, ay + 16.0, solids)
						and not _blocked_by_solid_floor_between(edge_to, ay + 2.0, by, solids)
					):
						adj[i].append(j)
	return adj


func _bfs_surfaces(start_idx: int, adj: Array[Array]) -> Dictionary:
	var visited: Dictionary = {}
	if start_idx < 0 or start_idx >= adj.size():
		return visited
	var queue: Array[int] = [start_idx]
	visited[start_idx] = true
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for v in adj[u]:
			if not visited.has(v):
				visited[v] = true
				queue.append(v)
	return visited


func _validate_world(world: Dictionary, seed_val: int) -> Dictionary:
	var errs: Array[String] = []
	var w := float(world.get("width", 0.0))
	var h := float(world.get("height", 0.0))
	var cells: Array = world.get("cells", [])
	var solids: Array = world.get("solids", [])
	var platforms: Array = world.get("platforms", [])
	var ladders: Array = world.get("ladders", [])
	var enemies: Array = world.get("enemies", [])
	var shrines: Array = world.get("cursed_shrines", [])

	if not is_equal_approx(w, 2880.0) or not is_equal_approx(h, 960.0):
		errs.append("seed=%d: 地图尺寸应为 2880×960，实际 %.0f×%.0f" % [seed_val, w, h])
	if cells.size() < 14 or cells.size() > 18:
		errs.append("seed=%d: 激活房间格数应在 14~18，实际 %d" % [seed_val, cells.size()])

	# 1. 宏观网格拓扑、角色完整性、死胡同与空白封墙检查
	var cell_lookup: Dictionary = {}
	var has_belfry := false
	var has_crypt := false
	var roles_seen: Dictionary = {}
	var dead_end_count := 0
	var branch_count := 0
	var start_key := -1
	var exit_key := -1
	var altar_key := -1
	var elite_key := -1

	for c_v in cells:
		var c: Dictionary = c_v
		var gx := int(c.get("gx", -1))
		var gy := int(c.get("gy", -1))
		var key := gy * ChapterGen.GRID_COLS + gx
		cell_lookup[key] = c
		var role := str(c.get("role", ""))
		roles_seen[role] = int(roles_seen.get(role, 0)) + 1
		if gy == 0:
			has_belfry = true
		if gy == ChapterGen.GRID_ROWS - 1:
			has_crypt = true
		if role != "start" and role != "exit":
			if int(c.get("degree", 0)) == 1:
				dead_end_count += 1
			if role != "main":
				branch_count += 1
		if role == "start":
			start_key = key
		elif role == "exit":
			exit_key = key
		elif role == "altar":
			altar_key = key
		if bool(c.get("is_elite_wing", false)):
			elite_key = key

	if not has_belfry or not has_crypt:
		errs.append("seed=%d: 未同时涵盖上层钟楼区(gy=0)与下层墓室区(gy=3)" % seed_val)
	if start_key < 0 or exit_key < 0 or altar_key < 0 or elite_key < 0:
		errs.append("seed=%d: 关键厅室缺失 start=%d exit=%d altar=%d elite=%d" % [seed_val, start_key, exit_key, altar_key, elite_key])
	if dead_end_count < 2 or branch_count < 3:
		errs.append("seed=%d: 独立支路/死胡同不足 dead_ends=%d branch_cells=%d" % [seed_val, dead_end_count, branch_count])

	# 未激活空白格必须被实心墙封死
	for gy in ChapterGen.GRID_ROWS:
		for gx in ChapterGen.GRID_COLS:
			var key := gy * ChapterGen.GRID_COLS + gx
			if cell_lookup.has(key):
				continue
			var center := Vector2(float(gx) * 480.0 + 240.0, float(gy) * 240.0 + 120.0)
			var sealed := false
			for s_v in solids:
				var r: Rect2 = s_v
				if r.has_point(center) and r.size.y >= 239.0:
					sealed = true
					break
			if not sealed:
				errs.append("seed=%d: 未激活空白格 (%d, %d) 未被实心墙封死" % [seed_val, gx, gy])

	# 宏观网格门洞对称性与宏观 BFS
	var macro_visited: Dictionary = {}
	if start_key >= 0:
		var q: Array[int] = [start_key]
		macro_visited[start_key] = true
		var qh := 0
		while qh < q.size():
			var uk := q[qh]
			qh += 1
			var uc: Dictionary = cell_lookup[uk]
			var ugx := int(uc["gx"])
			var ugy := int(uc["gy"])
			var dm: Dictionary = uc["doors"]
			var checks := [
				["left", ugx - 1, ugy, "right"],
				["right", ugx + 1, ugy, "left"],
				["up", ugx, ugy - 1, "down"],
				["down", ugx, ugy + 1, "up"],
			]
			for item in checks:
				var dir_name: String = item[0]
				var ngx: int = item[1]
				var ngy: int = item[2]
				var opp_name: String = item[3]
				if not bool(dm.get(dir_name, false)):
					continue
				var nk := ngy * ChapterGen.GRID_COLS + ngx
				if not cell_lookup.has(nk):
					errs.append("seed=%d: (%d,%d) 的 %s 门通向未激活格" % [seed_val, ugx, ugy, dir_name])
					continue
				var ndm: Dictionary = cell_lookup[nk]["doors"]
				if not bool(ndm.get(opp_name, false)):
					errs.append("seed=%d: (%d,%d) 与 (%d,%d) 门洞不对称" % [seed_val, ugx, ugy, ngx, ngy])
				if not macro_visited.has(nk):
					macro_visited[nk] = true
					q.append(nk)
	if macro_visited.size() != cells.size():
		errs.append("seed=%d: 宏观网格未全连通 (%d/%d)" % [seed_val, macro_visited.size(), cells.size()])

	# 2. 薄平台下穿安全与梯子顶底对齐
	for p_v in platforms:
		var p: Rect2 = p_v
		if p.position.x < 0.0 or p.end.x > w or p.position.y < 0.0 or p.end.y > h or p.size.x < 32.0:
			errs.append("seed=%d: 薄平台范围异常 %s" % [seed_val, str(p)])
		if not _has_safe_drop_landing(p, solids, platforms):
			errs.append("seed=%d: 薄平台 %s 下穿缺少安全承接面" % [seed_val, str(p)])

	var ladder_span_violations := 0
	var min_ladder_span := 9999.0
	var max_ladder_span := 0.0
	for l_v in ladders:
		var l: Dictionary = l_v
		var lx := float(l.get("x", 0.0))
		var top_y := float(l.get("top_y", 0.0))
		var bot_y := float(l.get("bottom_y", 0.0))
		var span := bot_y - top_y
		min_ladder_span = minf(min_ladder_span, span)
		max_ladder_span = maxf(max_ladder_span, span)
		if span <= ChapterGen.MAX_DOUBLE_JUMP_RISE or span > ChapterGen.MAX_LADDER_REACH_RISE:
			ladder_span_violations += 1
			errs.append("seed=%d: 梯子高度违规 %.1f（须严格满足 %.1f < span <= %.1f）" % [
				seed_val, span, ChapterGen.MAX_DOUBLE_JUMP_RISE, ChapterGen.MAX_LADDER_REACH_RISE,
			])
		if _find_raw_supporting_rect(lx, top_y, [], platforms).size == Vector2.ZERO:
			errs.append("seed=%d: 梯子 (x=%.1f, top=%.1f) 顶端未与上方薄平台齐平" % [seed_val, lx, top_y])
		if _find_raw_supporting_rect(lx, bot_y, solids, platforms).size == Vector2.ZERO:
			errs.append("seed=%d: 梯子 (x=%.1f, bot=%.1f) 底端未落在合法表面" % [seed_val, lx, bot_y])

	# 3. 物理表面级 2D 有向机动图 BFS 可达性校验
	var surfaces := _extract_walk_surfaces(solids, platforms)
	var surf_adj := _build_surface_reachability_graph(surfaces, solids, ladders)

	var start_pos: Vector2 = world.get("start", Vector2.ZERO)
	var exit_pos: Vector2 = world.get("exit_pos", Vector2.ZERO)
	var altar_pos: Vector2 = world.get("altar_pos", Vector2.ZERO)

	var start_surf := _surface_index_at(start_pos.x, start_pos.y + 17.0, surfaces)
	var exit_surf := _surface_index_at(exit_pos.x, exit_pos.y, surfaces)
	var altar_surf := _surface_index_at(altar_pos.x, altar_pos.y, surfaces)

	if start_surf < 0 or not _has_headroom_at(start_pos.x, start_pos.y + 17.0, solids, PLAYER_HEADROOM):
		errs.append("seed=%d: 起点 %s 不在合法净空地面上" % [seed_val, str(start_pos)])
	if exit_surf < 0 or not _has_headroom_at(exit_pos.x, exit_pos.y, solids, PLAYER_HEADROOM):
		errs.append("seed=%d: 终点门 %s 不在合法净空地面上" % [seed_val, str(exit_pos)])
	if altar_surf < 0 or not _has_headroom_at(altar_pos.x, altar_pos.y, solids, PLAYER_HEADROOM):
		errs.append("seed=%d: 无名供台 %s 不在合法净空地面上" % [seed_val, str(altar_pos)])

	var reachable_from_start := _bfs_surfaces(start_surf, surf_adj)
	if exit_surf >= 0 and not reachable_from_start.has(exit_surf):
		errs.append("seed=%d: 物理表面 BFS 从起点无法到达 exit_pos" % seed_val)
	if altar_surf >= 0:
		if not reachable_from_start.has(altar_surf):
			errs.append("seed=%d: 物理表面 BFS 从起点无法到达 altar_pos" % seed_val)
		elif exit_surf >= 0 and not _bfs_surfaces(altar_surf, surf_adj).has(exit_surf):
			errs.append("seed=%d: 玩家到达 altar_pos 后存在软锁，无法返回前往 exit_pos" % seed_val)

	# 4. 晦龛校验（不重复、合法落点、可达且可返回、优先支路）
	if shrines.size() < 1 or shrines.size() > 2:
		errs.append("seed=%d: 晦龛数量应在 1~2，实际 %d" % [seed_val, shrines.size()])
	var shrine_ids: Dictionary = {}
	var valid_curse_ids: Dictionary = {}
	for item in GameState.CURSED_ITEMS:
		valid_curse_ids[str(item.get("id", ""))] = true
	var off_spine_shrines := 0
	for sh_v in shrines:
		var sh: Dictionary = sh_v
		var cid := str(sh.get("item_id", ""))
		var sx := float(sh.get("x", 0.0))
		var sy := float(sh.get("surface_y", 0.0))
		if not valid_curse_ids.has(cid) or shrine_ids.has(cid):
			errs.append("seed=%d: 晦龛遗物 ID 非法或重复 %s" % [seed_val, cid])
		shrine_ids[cid] = true
		var sh_surf := _surface_index_at(sx, sy, surfaces)
		if sh_surf < 0:
			errs.append("seed=%d: 晦龛 (%.1f, %.1f) 不在可站立表面上" % [seed_val, sx, sy])
		else:
			if not reachable_from_start.has(sh_surf):
				errs.append("seed=%d: 物理表面 BFS 从起点无法到达晦龛 (%.1f, %.1f)" % [seed_val, sx, sy])
			elif exit_surf >= 0 and not _bfs_surfaces(sh_surf, surf_adj).has(exit_surf):
				errs.append("seed=%d: 拾取晦龛 (%.1f, %.1f) 后无法前往 exit_pos" % [seed_val, sx, sy])
		var sgx := int(floor(sx / 480.0))
		var sgy := int(floor((sy - 4.0) / 240.0))
		var skey := sgy * ChapterGen.GRID_COLS + sgx
		if cell_lookup.has(skey) and str(cell_lookup[skey].get("role", "")) in ["dead_end", "branch", "elite_wing"]:
			off_spine_shrines += 1

	# 5. 敌人与精英区校验
	var elite_count := 0
	var normal_count := 0
	for e_v in enemies:
		var e: Dictionary = e_v
		var ex := float(e.get("x", 0.0))
		var ey := float(e.get("y", 0.0))
		var min_x := float(e.get("min_x", 0.0))
		var max_x := float(e.get("max_x", 0.0))
		var foot_y := ey + ENEMY_HALF_HEIGHT
		var is_el := bool(e.get("elite", false))
		if is_el:
			elite_count += 1
			if not bool(e.get("is_elite_wing", false)):
				errs.append("seed=%d: 精英怪未标记 is_elite_wing" % seed_val)
		else:
			normal_count += 1

		var raw_surf := _find_raw_supporting_rect(ex, foot_y, solids, platforms)
		var walk_idx := _surface_index_at(ex, foot_y, surfaces)
		if raw_surf.size == Vector2.ZERO or walk_idx < 0 or not _has_headroom_at(ex, foot_y, solids, 30.0):
			errs.append("seed=%d: 敌人 (%.1f, %.1f) 脚底不在合法净空表面上" % [seed_val, ex, ey])
			continue
		var ws := surfaces[walk_idx]
		if min_x < float(ws["x1"]) + ENEMY_HALF_WIDTH - ROOM_EPS or max_x > float(ws["x2"]) - ENEMY_HALF_WIDTH + ROOM_EPS:
			errs.append("seed=%d: 敌人巡逻区间 [%.1f, %.1f] 越出连续表面 [%.1f, %.1f]" % [
				seed_val, min_x, max_x, float(ws["x1"]), float(ws["x2"]),
			])
		if min_x > ex + ROOM_EPS or max_x < ex - ROOM_EPS or min_x >= max_x:
			errs.append("seed=%d: 敌人出生点 %.1f 不在巡逻区间 [%.1f, %.1f] 内" % [seed_val, ex, min_x, max_x])
		if Vector2(ex, foot_y).distance_to(start_pos) < 200.0:
			errs.append("seed=%d: 敌人刷点侵入起点安全区 (%.1f, %.1f)" % [seed_val, ex, foot_y])
		if is_el:
			if not reachable_from_start.has(walk_idx):
				errs.append("seed=%d: 物理表面 BFS 从起点无法到达精英怪位置 (%.1f, %.1f)" % [seed_val, ex, foot_y])
			elif exit_surf >= 0 and not _bfs_surfaces(walk_idx, surf_adj).has(exit_surf):
				errs.append("seed=%d: 精英怪位置 (%.1f, %.1f) 无法返回前往 exit_pos" % [seed_val, ex, foot_y])

	if elite_count != 2:
		errs.append("seed=%d: 精英怪数量应为 2，实际 %d" % [seed_val, elite_count])
	if normal_count < 22 or normal_count > 32:
		errs.append("seed=%d: 普通怪数量应在 22~32，实际 %d" % [seed_val, normal_count])

	return {
		"errors": errs,
		"cells": cells.size(),
		"shrines": shrines.size(),
		"off_spine_shrines": off_spine_shrines,
		"platforms": platforms.size(),
		"ladders": ladders.size(),
		"ladder_span_violations": ladder_span_violations,
		"min_ladder_span": min_ladder_span,
		"max_ladder_span": max_ladder_span,
		"enemies": enemies.size(),
	}


func _run() -> void:
	# 兼容接口回归
	var lib := ChapterGen.chunk_library()
	_check(lib.size() >= 6, "保留兼容 Chunk 片段库接口（%d 个）" % lib.size())
	var flip_ok := true
	for chunk in lib:
		var flipped := ChapterGen.flip_chunk(chunk)
		var double_flipped := ChapterGen.flip_chunk(flipped)
		if absf(float(flipped["entry_y"]) - float(chunk["exit_y"])) > 0.01:
			flip_ok = false
		if absf(float(double_flipped["entry_y"]) - float(chunk["entry_y"])) > 0.01:
			flip_ok = false
	_check(flip_ok, "flip_chunk 水平镜像对称性完好")

	# 300 种子无缝 2D 大地图扫描
	var det_failures := 0
	var count_failures := 0
	var all_errors: Array[String] = []
	var distinct_digests: Dictionary = {}
	var min_cells := 999
	var max_cells := 0
	var total_shrines := 0
	var total_off_spine_shrines := 0
	var total_platforms := 0
	var total_ladders := 0
	var total_ladder_violations := 0
	var global_min_ladder_span := 9999.0
	var global_max_ladder_span := 0.0

	for s in SEED_COUNT:
		var seed_val := 10000 + s * 7919
		var run_a := ChapterGen.generate_chapter(seed_val)
		var run_b := ChapterGen.generate_chapter(seed_val)
		var sig_a := _serialize_chapter(run_a)
		var sig_b := _serialize_chapter(run_b)
		if sig_a != sig_b:
			det_failures += 1
		distinct_digests[sig_a] = true

		if run_a.size() != 1:
			count_failures += 1
			continue

		var report := _validate_world(run_a[0], seed_val)
		min_cells = mini(min_cells, int(report["cells"]))
		max_cells = maxi(max_cells, int(report["cells"]))
		total_shrines += int(report["shrines"])
		total_off_spine_shrines += int(report["off_spine_shrines"])
		total_platforms += int(report["platforms"])
		total_ladders += int(report["ladders"])
		total_ladder_violations += int(report["ladder_span_violations"])
		global_min_ladder_span = minf(global_min_ladder_span, float(report["min_ladder_span"]))
		global_max_ladder_span = maxf(global_max_ladder_span, float(report["max_ladder_span"]))
		for err in report["errors"]:
			if all_errors.size() < 25:
				all_errors.append(str(err))

	print("      [数据] %d 种子 2D 大图统计：独立布局=%d/%d，房间格范围=[%d, %d]/24，薄平台总数=%d，梯子总数=%d，晦龛支路占比=%d/%d" % [
		SEED_COUNT, distinct_digests.size(), SEED_COUNT, min_cells, max_cells,
		total_platforms, total_ladders, total_off_spine_shrines, total_shrines,
	])

	_check(det_failures == 0, "%d 种子确定性：同种子两次生成 100%% 完全一致（失败 %d）" % [SEED_COUNT, det_failures])
	_check(count_failures == 0, "%d 种子返回单张无缝连通 2D 大图（rooms.size() == 1）" % SEED_COUNT)
	_check(all_errors.is_empty(), "%d 种子双层 BFS 连通性、竖井/薄板/梯子物理约束、精英区与巡逻区间全合法（错误 %d）" % [SEED_COUNT, all_errors.size()])
	for err in all_errors:
		print("      [错误样本] ", err)
	_check(distinct_digests.size() >= int(SEED_COUNT * 0.92), "%d 种子拓扑多样性充足（独立 2D 大图 %d >= %d）" % [
		SEED_COUNT, distinct_digests.size(), int(SEED_COUNT * 0.92),
	])
	_check(min_cells >= 14 and max_cells <= 18, "激活房间格严格控制在 14~18 格（实际 [%d, %d]）" % [min_cells, max_cells])
	_check(total_off_spine_shrines >= int(total_shrines * 0.95), "晦龛优先放置在主线之外的死胡同与高低层支路（%d/%d）" % [
		total_off_spine_shrines, total_shrines,
	])
	_check(
		total_ladder_violations == 0
		and total_ladders > 0
		and global_min_ladder_span > ChapterGen.MAX_DOUBLE_JUMP_RISE
		and global_max_ladder_span <= ChapterGen.MAX_LADDER_REACH_RISE,
		"熟铁梯 84px 分层防回退：全部 %d 把梯子严格满足 %.0fpx < span <= %.0fpx（实测 [%.1f, %.1f]）" % [
			total_ladders, ChapterGen.MAX_DOUBLE_JUMP_RISE, ChapterGen.MAX_LADDER_REACH_RISE,
			global_min_ladder_span, global_max_ladder_span,
		]
	)
	_check(total_platforms >= SEED_COUNT * 16 and total_ladders >= SEED_COUNT * 6, "整图保留丰富的二段跳单向薄平台与高差跨层熟铁梯")

	print("")
	if _failures.is_empty():
		print("GEN_TEST_OK  (%d checks, %d seeds)" % [_checks, SEED_COUNT])
		get_tree().quit(0)
	else:
		print("GEN_TEST_FAILED  (%d checks, %d failed)" % [_checks, _failures.size()])
		for failure in _failures:
			print("  - ", failure)
		get_tree().quit(1)
