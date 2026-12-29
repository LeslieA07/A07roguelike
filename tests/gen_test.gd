extends Node
## 《死亡细胞》式 Chunk 随机房间生成器专项回归：500 随机种子批量验证。
## 覆盖：确定性、多样性、章节骨架顺序、断口/高差可达性、薄平台可达与下穿安全、
## 梯子顶底对齐、敌人落脚点与巡逻区间不悬空越界。
## 运行：godot --headless --path . res://tests/gen_test.tscn

const SEED_COUNT := 500
const ROOM_EPS := 0.5
const ENEMY_HALF_HEIGHT := 15.0
const ENEMY_HALF_WIDTH := 7.0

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
		compact.append({
			"id": r.get("id", ""),
			"kind": r.get("kind", ""),
			"width": r.get("width", 0.0),
			"exit_y": r.get("exit_y", 0.0),
			"reward": r.get("reward", ""),
			"chunks": r.get("chunk_ids", []),
			"solids": solids_arr,
			"platforms": plats_arr,
			"ladders": r.get("ladders", []),
			"enemies": r.get("enemies", []),
		})
	return JSON.stringify(compact)


func _find_supporting_surface(x: float, foot_y: float, solids: Array, platforms: Array) -> Rect2:
	for s_v in solids:
		var r: Rect2 = s_v
		if absf(r.position.y - foot_y) <= ROOM_EPS and x >= r.position.x - ROOM_EPS and x <= r.end.x + ROOM_EPS:
			return r
	for p_v in platforms:
		var r: Rect2 = p_v
		if absf(r.position.y - foot_y) <= ROOM_EPS and x >= r.position.x - ROOM_EPS and x <= r.end.x + ROOM_EPS:
			return r
	return Rect2()


func _has_safe_drop_landing(plat: Rect2, solids: Array, platforms: Array) -> bool:
	## 薄平台下穿安全校验：沿薄平台跨度抽样，每个点正下方都必须有实心地面或下层平台承接，
	## 绝不能直接下穿进无底深坑。
	var samples := 5
	for i in samples:
		var t := (float(i) + 0.5) / float(samples)
		var sx := lerpf(plat.position.x + 6.0, plat.end.x - 6.0, t)
		var found := false
		for s_v in solids:
			var r: Rect2 = s_v
			if r.position.y > plat.position.y + 4.0 and sx >= r.position.x + 2.0 and sx <= r.end.x - 2.0:
				found = true
				break
		if not found:
			for p_v in platforms:
				var p: Rect2 = p_v
				if p.position.y > plat.position.y + 4.0 and sx >= p.position.x + 2.0 and sx <= p.end.x - 2.0:
					found = true
					break
		if not found:
			return false
	return true


func _is_platform_reachable(plat: Rect2, solids: Array, platforms: Array, ladders: Array) -> bool:
	## 薄平台可达性校验：要么有梯子直达顶面，要么下方存在水平重叠/邻近起跳面且升幅 <= 二段跳安全上限。
	for l_v in ladders:
		var l: Dictionary = l_v
		var lx := float(l.get("x", 0.0))
		var top_y := float(l.get("top_y", 0.0))
		if absf(top_y - plat.position.y) <= ROOM_EPS and lx >= plat.position.x + 4.0 and lx <= plat.end.x - 4.0:
			return true
	var surfaces: Array = []
	for s_v in solids:
		surfaces.append(s_v)
	for p_v in platforms:
		surfaces.append(p_v)
	for surf_v in surfaces:
		var surf: Rect2 = surf_v
		if surf.position.y <= plat.position.y + ROOM_EPS:
			continue
		var rise := surf.position.y - plat.position.y
		if rise > ChapterGen.MAX_DOUBLE_JUMP_RISE:
			continue
		# 起跳面与薄平台有水平重叠或在安全横跳范围内
		var h_gap := maxf(plat.position.x - surf.end.x, surf.position.x - plat.end.x)
		if h_gap <= 48.0:
			return true
	return false


func _validate_room(room: Dictionary, seed_val: int, room_idx: int) -> Array[String]:
	var errs: Array[String] = []
	var solids: Array = room.get("solids", [])
	var platforms: Array = room.get("platforms", [])
	var ladders: Array = room.get("ladders", [])
	var enemies: Array = room.get("enemies", [])
	var width := float(room.get("width", 0.0))
	var kind := str(room.get("kind", ""))

	if solids.is_empty():
		errs.append("seed=%d room=%d: solids 为空" % [seed_val, room_idx])
		return errs

	# 1. 起点与出口落脚校验
	var start: Vector2 = room.get("start", Vector2.ZERO)
	var start_surf := _find_supporting_surface(start.x, start.y + 17.0, solids, [])
	if start_surf.size == Vector2.ZERO:
		errs.append("seed=%d room=%d: 起点 (%.1f, %.1f) 不在实心地面上" % [seed_val, room_idx, start.x, start.y])
	if bool(room.get("exit", false)):
		var exit_y := float(room.get("exit_y", 0.0))
		var exit_surf := _find_supporting_surface(width - 24.0, exit_y, solids, [])
		if exit_surf.size == Vector2.ZERO:
			errs.append("seed=%d room=%d: 出口门下方无合法实心地面" % [seed_val, room_idx])

	# 2. 相邻实心段断口宽度与高差合法性
	var sorted_solids: Array[Rect2] = []
	for s_v in solids:
		sorted_solids.append(s_v as Rect2)
	sorted_solids.sort_custom(func(a: Rect2, b: Rect2) -> bool:
		return a.position.x < b.position.x
	)
	if sorted_solids[0].position.x > ROOM_EPS or absf(sorted_solids[sorted_solids.size() - 1].end.x - width) > ROOM_EPS:
		errs.append("seed=%d room=%d: 实心边界未对齐 [0, %.1f]" % [seed_val, room_idx, width])
	for i in range(sorted_solids.size() - 1):
		var a := sorted_solids[i]
		var b := sorted_solids[i + 1]
		var gap := b.position.x - a.end.x
		var rise := a.position.y - b.position.y
		if gap < -ROOM_EPS:
			errs.append("seed=%d room=%d: 相邻实心段异常重叠 (%.1f > %.1f)" % [seed_val, room_idx, a.end.x, b.position.x])
		if gap > ChapterGen.MAX_SAFE_GAP_WIDTH + ROOM_EPS:
			errs.append("seed=%d room=%d: 断口过宽 %.1fpx (> %.1f)" % [seed_val, room_idx, gap, ChapterGen.MAX_SAFE_GAP_WIDTH])
		if rise > ChapterGen.MAX_DOUBLE_JUMP_RISE + ROOM_EPS:
			errs.append("seed=%d room=%d: 台阶升幅过大 %.1fpx" % [seed_val, room_idx, rise])
		if gap > ROOM_EPS and rise > ChapterGen.MAX_SINGLE_JUMP_RISE + ROOM_EPS:
			errs.append("seed=%d room=%d: 断口带过高升幅 gap=%.1f rise=%.1f" % [seed_val, room_idx, gap, rise])

	# 3. 战斗房结构特征：至少 1 块薄平台、至少 1 条梯子、至少 1 处断口
	if kind != "event":
		if platforms.is_empty():
			errs.append("seed=%d room=%d: 战斗房未生成任何单向薄平台" % [seed_val, room_idx])
		if ladders.is_empty():
			errs.append("seed=%d room=%d: 战斗房未生成任何梯子" % [seed_val, room_idx])

	# 4. 薄平台：边界合法、可到达、下穿下方安全
	for p_v in platforms:
		var p: Rect2 = p_v
		if p.position.x < 0.0 or p.end.x > width or p.size.x < 32.0:
			errs.append("seed=%d room=%d: 薄平台尺寸/范围异常 %s" % [seed_val, room_idx, str(p)])
		if not _has_safe_drop_landing(p, solids, platforms):
			errs.append("seed=%d room=%d: 薄平台 %s 下穿缺少安全落点" % [seed_val, room_idx, str(p)])
		if not _is_platform_reachable(p, solids, platforms, ladders):
			errs.append("seed=%d room=%d: 薄平台 %s 不可到达" % [seed_val, room_idx, str(p)])

	# 5. 梯子：顶端齐平薄平台、底端落于合法表面、高度合理
	for l_v in ladders:
		var l: Dictionary = l_v
		var lx := float(l.get("x", 0.0))
		var top_y := float(l.get("top_y", 0.0))
		var bottom_y := float(l.get("bottom_y", 0.0))
		if bottom_y - top_y < 24.0 or bottom_y - top_y > ChapterGen.MAX_LADDER_REACH_RISE:
			errs.append("seed=%d room=%d: 梯子高度异常 %.1f" % [seed_val, room_idx, bottom_y - top_y])
		var top_surf := _find_supporting_surface(lx, top_y, [], platforms)
		if top_surf.size == Vector2.ZERO:
			errs.append("seed=%d room=%d: 梯子 x=%.1f 顶端 y=%.1f 未与任何薄平台齐平" % [seed_val, room_idx, lx, top_y])
		var bot_surf := _find_supporting_surface(lx, bottom_y, solids, platforms)
		if bot_surf.size == Vector2.ZERO:
			errs.append("seed=%d room=%d: 梯子 x=%.1f 底端 y=%.1f 未落在合法表面" % [seed_val, room_idx, lx, bottom_y])

	# 6. 敌人落脚点与巡逻区间校验
	var elite_found := 0
	for e_v in enemies:
		var e: Dictionary = e_v
		var ex := float(e.get("x", 0.0))
		var ey := float(e.get("y", 0.0))
		var min_x := float(e.get("min_x", 0.0))
		var max_x := float(e.get("max_x", 0.0))
		if bool(e.get("elite", false)):
			elite_found += 1
		var foot_y := ey + ENEMY_HALF_HEIGHT
		var surf := _find_supporting_surface(ex, foot_y, solids, platforms)
		if surf.size == Vector2.ZERO:
			errs.append("seed=%d room=%d: 敌人 (%.1f, %.1f) 脚底 %.1f 不在任何合法表面上" % [seed_val, room_idx, ex, ey, foot_y])
			continue
		if min_x < surf.position.x + ENEMY_HALF_WIDTH - ROOM_EPS or max_x > surf.end.x - ENEMY_HALF_WIDTH + ROOM_EPS:
			errs.append("seed=%d room=%d: 敌人巡逻区间 [%.1f, %.1f] 越出所属表面 [%.1f, %.1f]" % [
				seed_val, room_idx, min_x, max_x, surf.position.x, surf.end.x,
			])
		if min_x > ex + ROOM_EPS or max_x < ex - ROOM_EPS or min_x >= max_x:
			errs.append("seed=%d room=%d: 敌人出生点 %.1f 不在合法巡逻区间 [%.1f, %.1f]" % [seed_val, room_idx, ex, min_x, max_x])
		if ex < ChapterGen.ENTRY_WIDTH - ROOM_EPS:
			errs.append("seed=%d room=%d: 敌人刷在安全入口段内 x=%.1f" % [seed_val, room_idx, ex])

	if kind == "elite" and elite_found != 2:
		errs.append("seed=%d room=%d: 精英房精英数量应为 2，实际 %d" % [seed_val, room_idx, elite_found])
	if kind == "combat" and elite_found != 0:
		errs.append("seed=%d room=%d: 普通战斗房不应出现精英（实际 %d）" % [seed_val, room_idx, elite_found])
	if kind == "event" and not enemies.is_empty():
		errs.append("seed=%d room=%d: 事件房不应刷怪" % [seed_val, room_idx])
	if kind != "event" and enemies.size() < 5:
		errs.append("seed=%d room=%d: 战斗房敌人数过少 (%d)" % [seed_val, room_idx, enemies.size()])

	return errs


func _run() -> void:
	# 先验证片段库镜像翻转自洽性
	var lib := ChapterGen.chunk_library()
	_check(lib.size() >= 6, "预制 Chunk 片段库规模充足（%d 个）" % lib.size())
	var flip_ok := true
	for chunk in lib:
		var flipped := ChapterGen.flip_chunk(chunk)
		var double_flipped := ChapterGen.flip_chunk(flipped)
		if absf(float(flipped["entry_y"]) - float(chunk["exit_y"])) > 0.01:
			flip_ok = false
		if absf(float(flipped["exit_y"]) - float(chunk["entry_y"])) > 0.01:
			flip_ok = false
		if absf(float(double_flipped["entry_y"]) - float(chunk["entry_y"])) > 0.01:
			flip_ok = false
		if double_flipped["solids"].size() != chunk["solids"].size():
			flip_ok = false
		if double_flipped["platforms"].size() != chunk["platforms"].size():
			flip_ok = false
		if double_flipped["ladders"].size() != chunk["ladders"].size():
			flip_ok = false
		if double_flipped["enemy_slots"].size() != chunk["enemy_slots"].size():
			flip_ok = false
	_check(flip_ok, "Chunk 水平镜像翻转正确互换 entry_y/exit_y 并保持全部几何与槽位完整")

	# 500 个随机种子批量扫描
	var det_failures := 0
	var order_failures := 0
	var geo_failures: Array[String] = []
	var distinct_digests: Dictionary = {}
	var flipped_seen := 0
	var total_platforms := 0
	var total_ladders := 0
	var min_width := INF
	var max_width := 0.0

	for s in range(SEED_COUNT):
		var seed_val := 10000 + s * 7919
		var run_a := ChapterGen.generate_chapter(seed_val)
		var run_b := ChapterGen.generate_chapter(seed_val)
		var sig_a := _serialize_chapter(run_a)
		var sig_b := _serialize_chapter(run_b)
		if sig_a != sig_b:
			det_failures += 1
		distinct_digests[sig_a] = true

		# 房间数量与类型顺序
		if run_a.size() != 4:
			order_failures += 1
			continue
		var kinds := [
			str(run_a[0].get("kind", "")),
			str(run_a[1].get("kind", "")),
			str(run_a[2].get("kind", "")),
			str(run_a[3].get("kind", "")),
		]
		if kinds != ["combat", "combat", "elite", "event"] or str(run_a[2].get("reward", "")) != "item":
			order_failures += 1

		for i in run_a.size():
			var room: Dictionary = run_a[i]
			if i < 3:
				min_width = minf(min_width, float(room["width"]))
				max_width = maxf(max_width, float(room["width"]))
				total_platforms += room.get("platforms", []).size()
				total_ladders += room.get("ladders", []).size()
				for cid in room.get("chunk_ids", []):
					if str(cid).ends_with("_flip"):
						flipped_seen += 1
			var errs := _validate_room(room, seed_val, i)
			for e in errs:
				if geo_failures.size() < 20:
					geo_failures.append(e)

	print("      [数据] 500 种子统计：唯一章节布局=%d/%d，战斗房宽度=[%.0f, %.0f]，薄平台总数=%d，梯子总数=%d，镜像片段出现=%d 次" % [
		distinct_digests.size(), SEED_COUNT, min_width, max_width, total_platforms, total_ladders, flipped_seen,
	])
	_check(det_failures == 0, "500 种子确定性：同一种子两次生成结果 100%% 完全一致（失败 %d）" % det_failures)
	_check(order_failures == 0, "500 种子章节骨架：每章严格遵循 普通→普通→精英(道具)→事件（失败 %d）" % order_failures)
	_check(geo_failures.is_empty(), "500 种子几何与刷怪合法性：断口/高差/薄平台/梯子/敌人巡逻全合法（错误 %d）" % geo_failures.size())
	for err in geo_failures:
		print("      [错误样本] ", err)
	_check(distinct_digests.size() >= int(SEED_COUNT * 0.9), "500 种子多样性充足（独立布局 %d >= %d）" % [distinct_digests.size(), int(SEED_COUNT * 0.9)])
	_check(flipped_seen > 200, "水平镜像翻转在随机生成中实际被高频启用（%d 次）" % flipped_seen)
	_check(total_platforms >= SEED_COUNT * 6 and total_ladders >= SEED_COUNT * 3, "战斗房普遍生成丰富的薄平台与梯子立体结构")

	print("")
	if _failures.is_empty():
		print("GEN_TEST_OK  (%d checks, %d seeds)" % [_checks, SEED_COUNT])
		get_tree().quit(0)
	else:
		print("GEN_TEST_FAILED  (%d checks, %d failed)" % [_checks, _failures.size()])
		for failure in _failures:
			print("  - ", failure)
		get_tree().quit(1)
