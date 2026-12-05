class_name Bot
extends RefCounted
## AI 친구. 리더(사람)의 동작을 따라 하지 않고, 길찾기(BotNav)로 맵을 이해하고 스스로 돕는다.
##   follow  : 길을 찾아 리더 근처로 감 (점프·낙하·구멍 건너기·상자 위·사람 머리 위 경로 포함)
##   fetch   : 열쇠가 닿는 곳에 있으면 직접 가져옴 → deliver: 문까지 배달
##   stool   : 리더가 높은 벽/열쇠 앞에서 막히면 디딤돌이 되어 줌
##   plate   : 리더가 닫힌 게이트 앞에 있으면 그 게이트의 발판을 밟고 버팀
##   push    : 리더가 혼자 못 미는 상자를 밀 때 뒤에 붙어 같이 밈
##   cross   : 리더가 발판을 밟아 게이트를 열어 주면 건너감 → wait
##   door    : 문이 열리고 사람이 다 들어가면 들어감
##   stay    : 명령 키로 "멈춤"

const T := 32.0

var player: Player
var world: Node
var nav: BotNav
var mode := "follow"
var mode_time := 0.0
var think_t := 0.0
var jump_cool := 0.0
var hold := 0.0
var clock := 0.0
var last_leader: Player = null
var air_jump := false
var on_head_t := 0.0
var boost_cell := Vector2i.ZERO
var job_from_top := false
var lead_ground_pos := Vector2.ZERO
var following := false

# 경로
var path: Array = []
var path_goal_key := ""
var replan_t := 0.0
var no_path_t := 0.0
var stuck := 0.0
var last_pos := Vector2.ZERO
var air_target_x := 0.0
var last_msg_time := -99.0

# 작업
var job_plate: Plate = null
var job_gate: Gate = null
var job_crate: Crate = null
var push_dir := 0
var stool_x := 0.0
var cross_x := 0.0

# 리더 관찰
var lead_block := 0.0
var lead_block_dir := 0
var lead_was_floor := true
var lead_jumps: Array = []
var lead_still := 0.0


func _init(p_player: Player, p_world: Node) -> void:
	player = p_player
	world = p_world
	nav = BotNav.new(world, player)


func think(delta: float) -> Dictionary:
	var out := Inputs.empty()
	clock += delta
	jump_cool -= delta
	hold -= delta
	mode_time += delta
	replan_t -= delta
	if player.entered or world.state != "play":
		return out
	var leader: Player = world.leader_for(player)
	_observe(leader, delta)
	var grounded := player.is_on_floor()
	# 점프를 시작했으면 착지할 때까지 그 점프를 끝까지 함 (중간에 판단을 바꾸지 않음)
	if not grounded and air_jump:
		var dxa := air_target_x - player.global_position.x
		out.dir = 0 if absf(dxa) < 4.0 else int(signf(dxa))
		out.jump_held = hold > 0.0
		return out
	if grounded:
		air_jump = false
	# 친구 머리 위에 있으면 시간을 재서 "올려 준 것"인지 판단
	if grounded and player.floor_body is Player and not (player.floor_body as Player).is_bot:
		on_head_t += delta
	else:
		on_head_t = 0.0
	think_t -= delta
	if grounded and (think_t <= 0.0 or leader != last_leader):
		think_t = 0.15
		last_leader = leader
		_decide(leader)
	if leader == null and not mode in ["door", "deliver", "fetch", "boost", "top"]:
		return out

	var pos := player.global_position
	match mode:
		"stay", "wait":
			pass
		"boost":
			_nav_goals(out, {boost_cell: true}, boost_cell.x * T + T * 0.5, 6.0, "boost")
		"top":
			pass
		"door":
			if player.body_rect().intersects(world.door.rect()):
				out.down = true
			else:
				_nav_to(out, world.door.global_position + Vector2(0, 8), 4.0)
		"deliver":
			_nav_to(out, world.door.global_position + Vector2(0, 8), 4.0)
		"fetch":
			var k: KeyItem = world.key_item
			var goals := nav.goals_for_key(k.global_position)
			var at_goal := goals.has(BotNav.cell_of_feet(pos))
			if at_goal and absf(k.global_position.x - pos.x) < 40.0 and k.global_position.y < pos.y - 20.0:
				air_target_x = k.global_position.x
				_jump(out)
			else:
				_nav_goals(out, goals, k.global_position.x, 6.0, "key")
		"plate":
			var on_it := job_plate.rect().intersects(player.body_rect().grow(-4))
			if job_plate.is_lever and on_it:
				if not job_plate.on:
					out.down = true
			elif not on_it:
				_nav_to(out, job_plate.global_position, 3.0)
		"stool":
			if leader and (leader.floor_body == player or _leader_above_me(leader)):
				pass  # 디딤돌: 가만히
			else:
				_nav_to(out, Vector2(stool_x, leader.global_position.y), 5.0)
		"push":
			var behind := leader.global_position.x - push_dir * (Player.SIZE.x + 0.5)
			if absf(pos.x - behind) < 6.0 and absf(pos.y - leader.global_position.y) < 8.0:
				out.dir = push_dir
			else:
				_nav_to(out, Vector2(behind, leader.global_position.y), 3.0)
		"lead_push":
			_run_lead_push(out, leader)
		"cross":
			_nav_to(out, Vector2(cross_x, pos.y), 6.0)
		"climb":
			_nav_to(out, leader.global_position, 30.0)
		_:
			_follow(out, leader)
	out.jump_held = hold > 0.0
	return out


# ================================================================== 판단

func _say(msg: String) -> void:
	if clock - last_msg_time < 1.5:
		return
	last_msg_time = clock
	world.toast_all("AI %dP: %s" % [player.slot + 1, msg])


func _set_mode(m: String, msg: String = "") -> void:
	if m == mode:
		return
	mode = m
	mode_time = 0.0
	path.clear()
	path_goal_key = ""
	replan_t = 0.0
	no_path_t = 0.0
	if msg != "":
		_say(msg)


func _decide(leader: Player) -> void:
	nav.refresh()
	if player.bot_stay:
		_set_mode("stay")
		return
	var door: Door = world.door
	var k: KeyItem = world.key_item
	if door != null and not door.locked and (leader == null or leader.entered or world.humans_all_entered()):
		_set_mode("door", "나도 들어갈게!")
		return
	# 열쇠를 들고 있으면 문으로 배달
	if k != null and k.carrier == player and door != null and door.locked:
		if _has_path_to(door.global_position + Vector2(0, 8)):
			_set_mode("deliver", "열쇠 가지고 문으로 갈게!")
			return
	if leader == null:
		_set_mode("stay")
		return
	if leader.floor_body == player:
		if mode != "stool":
			stool_x = player.global_position.x
		_set_mode("stool")
		return

	# 친구가 머리 위로 올려 줬으면 → 거기서만 닿는 높은 곳으로 올라감
	if mode == "boost":
		var here := BotNav.cell_of_feet(player.global_position)
		if here.y <= boost_cell.y and not (player.floor_body is Player):
			_set_mode("top", "올라왔다! 여기서 할 일을 찾아볼게")
		elif mode_time < 3.0:
			return
	if on_head_t > 0.3 and mode != "boost" and mode != "fetch":
		var bc := _find_boost_cell()
		if bc.x >= 0:
			boost_cell = bc
			_set_mode("boost", "고마워, 올라갈게!")
			return
	if mode == "top":
		if _find_switch_job_anywhere():
			job_from_top = true
			_set_mode("plate", "레버 당겨 줄게!" if job_plate.is_lever else "발판 밟아 줄게!")
			return
		if _find_fetch_job(leader):
			_set_mode("fetch", "열쇠 가져올게!")
			return
		var near_top := leader.global_position.distance_to(player.global_position) < 3.0 * T
		if not near_top and mode_time < 30.0:
			return

	# 진행 중인 작업 유지
	match mode:
		"plate":
			if _plate_job_valid(leader):
				return
		"push":
			if leader.input_dir == push_dir and job_crate != null and not job_crate.gone \
					and absf(leader.global_position.x - job_crate.global_position.x) < 60.0:
				return
			if mode_time < 0.6 and leader.input_dir == 0:
				return
		"stool":
			if _stool_valid(leader):
				return
		"cross":
			if absf(player.global_position.x - cross_x) < 12.0:
				_set_mode("wait")
				return
			if job_gate != null and job_gate.open:
				return
		"wait":
			var near := leader.global_position.distance_to(player.global_position) < 3.0 * T
			if not near and mode_time < 25.0 and not _find_plate_job(leader):
				return
		"fetch":
			if k != null and k.carrier == null and not k.used and mode_time < 20.0 and no_path_t < 1.0:
				return
		"lead_push":
			if _lead_push_valid(leader):
				return
		"climb":
			if mode_time < 6.0 and no_path_t < 1.0 and leader.global_position.y < player.global_position.y - T:
				return

	if _find_plate_job(leader):
		_set_mode("plate", "레버 당겨 줄게!" if job_plate.is_lever else "발판은 내가 누르고 있을게!")
		return
	if _find_push_job(leader):
		_set_mode("push", "같이 밀자!")
		return
	if _find_fetch_job(leader):
		_set_mode("fetch", "열쇠는 내가 가져올게!")
		return
	if _find_lead_push(leader):
		_set_mode("lead_push", "이 상자 밀자! 같이 밀어 줘!" if job_crate.required() > 1 else "상자는 내가 밀게!")
		return
	if _find_cross_job(leader):
		_set_mode("cross", "고마워, 건너갈게!")
		return
	if _find_stool_job(leader):
		_set_mode("stool", "내 머리를 밟고 올라가!")
		return
	if _find_fetch_job(leader):
		_set_mode("fetch", "열쇠는 내가 가져올게!")
		return
	if _find_climb_job(leader):
		_set_mode("climb", "잠깐 가만히 있어 줘, 머리 좀 밟을게!")
		return
	_set_mode("follow")


# ================================================================== 리더 관찰

func _observe(leader: Player, delta: float) -> void:
	if leader == null:
		return
	var wb := leader.wall_body
	var blocked_by_terrain := wb != null and not (wb is Player) and not (wb is Crate)
	if leader.is_on_floor() and leader.input_dir != 0 and blocked_by_terrain:
		if lead_block_dir != leader.input_dir:
			lead_block = 0.0
		lead_block_dir = leader.input_dir
		lead_block += delta
	elif leader.input_dir == 0 or not blocked_by_terrain:
		lead_block = maxf(0.0, lead_block - delta * 0.5)
	var on_floor := leader.is_on_floor()
	if lead_was_floor and not on_floor and leader.velocity.y < -250.0:
		lead_jumps.append([clock, leader.global_position.x])
	lead_was_floor = on_floor
	while not lead_jumps.is_empty() and clock - lead_jumps[0][0] > 2.5:
		lead_jumps.pop_front()
	if on_floor:
		lead_ground_pos = leader.global_position
	if on_floor and absf(leader.get_real_velocity().x) < 10.0:
		lead_still += delta
	else:
		lead_still = 0.0


func _leader_above_me(leader: Player) -> bool:
	var d := leader.global_position - player.global_position
	return absf(d.x) < 20.0 and d.y < -20.0 and d.y > -90.0 and not leader.is_on_floor()


# ================================================================== 작업 찾기

func _find_plate_job(leader: Player) -> bool:
	var best_len := 1 << 30
	var found := false
	for g in world.gates:
		var gate := g as Gate
		if gate.open or gate.inverted:
			continue
		var lg := leader.global_position - gate.global_position
		var waiting := absf(lg.x) < 4.5 * T and absf(lg.y) < 2.5 * T
		if not waiting and leader.wall_body != gate:
			continue
		for p in world.plates:
			var pl := p as Plate
			if pl.channel != gate.channel or pl.on:
				continue
			var pth := nav.find_path(BotNav.cell_of_feet(player.global_position), nav.goals_near(pl.global_position, 1))
			if pth.is_empty():
				continue
			if pth.size() < best_len:
				best_len = pth.size()
				job_plate = pl
				job_gate = gate
				found = true
	return found


func _plate_job_valid(leader: Player) -> bool:
	if job_plate == null or job_gate == null:
		return false
	if job_from_top and not job_plate.is_lever:
		return mode_time < 8.0 or leader.global_position.distance_to(job_gate.global_position) < 8.0 * T
	if job_plate.is_lever:
		return not job_plate.on and mode_time < 15.0
	if job_plate.on and not job_plate.rect().intersects(player.body_rect()):
		return false  # 다른 누군가가 이미 밟는 중
	return absf(leader.global_position.x - job_gate.global_position.x) < 7.0 * T \
		and absf(leader.global_position.y - job_gate.global_position.y) < 4.0 * T


func _find_push_job(leader: Player) -> bool:
	if leader.input_dir == 0 or not (leader.wall_body is Crate):
		return false
	var c := leader.wall_body as Crate
	if c.push_count >= c.required():
		return false
	if absf(player.global_position.y - leader.global_position.y) > T:
		return false
	job_crate = c
	push_dir = leader.input_dir
	return true


func _find_cross_job(leader: Player) -> bool:
	for p in world.plates:
		var pl := p as Plate
		if pl.is_lever or not pl.on or not pl.rect().intersects(leader.body_rect()):
			continue
		for g in world.gates:
			var gate := g as Gate
			if gate.channel != pl.channel or not gate.open:
				continue
			if absf(gate.global_position.x - player.global_position.x) > 14.0 * T:
				continue
			var my_side := signf(player.global_position.x - gate.global_position.x)
			if my_side != signf(leader.global_position.x - gate.global_position.x):
				continue
			var tx := gate.global_position.x - my_side * 2.0 * T
			if not _has_path_to(Vector2(tx, gate.global_position.y)):
				continue
			job_gate = gate
			cross_x = tx
			return true
	return false


func _find_stool_job(leader: Player) -> bool:
	if not leader.is_on_floor():
		return false
	var lp := leader.global_position
	if absf(player.global_position.y - lp.y) > T:
		return false
	if lead_block > 0.35 and lead_block_dir != 0:
		if _wall_height(lp, lead_block_dir) >= 3:
			stool_x = lp.x - lead_block_dir * (Player.SIZE.x + 1.0)
			return true
	var k: KeyItem = world.key_item
	if k != null and k.carrier == null and not k.used:
		var d := k.global_position - lp
		if absf(d.x) < 1.5 * T and d.y < -100.0 and d.y > -175.0:
			if _jumps_near(lp.x) >= 1:
				stool_x = k.global_position.x
				return true
	if _jumps_near(lp.x) >= 2:
		var dir := leader.facing
		if _wall_height(lp, dir) >= 3 or _wall_height(lp + Vector2(dir * T, 0), dir) >= 3:
			stool_x = lp.x - dir * (Player.SIZE.x + 1.0)
			return true
	return false


func _stool_valid(leader: Player) -> bool:
	if leader.floor_body == player or _leader_above_me(leader):
		return true
	if leader.global_position.y < player.global_position.y - 1.5 * T and leader.is_on_floor():
		return false
	if mode_time > 8.0:
		return false
	return absf(leader.global_position.x - player.global_position.x) < 5.0 * T


## 열쇠가 리더보다 내게 가깝거나 리더가 열쇠 쪽으로 안 가고 있으면 직접 가져옴
func _find_fetch_job(leader: Player) -> bool:
	var k: KeyItem = world.key_item
	if k == null or k.carrier != null or k.used:
		return false
	var goals := nav.goals_for_key(k.global_position)
	if goals.is_empty():
		return false
	var mine := nav.find_path(BotNav.cell_of_feet(player.global_position), goals)
	if mine.is_empty():
		return false
	var lead_d := leader.global_position.distance_to(k.global_position)
	var my_d := player.global_position.distance_to(k.global_position)
	# 리더가 혼자 못 닿는 높이에서 가만히 기다리면 (머리를 밟으라는 뜻) 내가 올라감
	var lnav := BotNav.new(world, leader)
	lnav.refresh()
	var too_high := lnav.find_path(BotNav.cell_of_feet(leader.global_position), lnav.goals_for_key(k.global_position)).is_empty()
	return my_d < lead_d - T or (lead_still > 1.0 and (lead_d > 4.0 * T or too_high))


## 리더가 내가 못 가는 높은 곳에 있고, 다른 사람이 가만히 서 있으면 그 머리를 밟고 올라감
func _find_climb_job(leader: Player) -> bool:
	if nav.support.is_empty():
		return false
	if leader.global_position.y > player.global_position.y - T:
		return false
	var start := BotNav.cell_of_feet(player.global_position)
	var goals := nav.goals_near(leader.global_position, 2)
	var with_help := nav.find_path(start, goals)
	if with_help.is_empty():
		return false
	var uses_head := false
	for c in with_help:
		if nav.support.has(c):
			uses_head = true
	return uses_head


func _jumps_near(x: float) -> int:
	var n := 0
	for j in lead_jumps:
		if absf(j[1] - x) < 48.0:
			n += 1
	return n


func _wall_height(pos: Vector2, dir: int) -> int:
	var c := BotNav.cell_of_feet(pos)
	var col := floori((pos.x + dir * (Player.SIZE.x * 0.5 + 6.0)) / T)
	var h := 0
	while h < 6 and nav.solid(Vector2i(col, c.y - h)):
		h += 1
	return h


# ================================================================== 이동 (경로 따라가기)

func _follow(out: Dictionary, leader: Player) -> void:
	var lp := lead_ground_pos if lead_ground_pos != Vector2.ZERO else leader.global_position
	var d := lp - player.global_position
	# 가까우면 멈춤 (조금 움직일 때마다 따라가지 않도록 시작/멈춤 거리를 다르게)
	var close := absf(d.y) < T
	if close and absf(d.x) < 50.0:
		following = false
	elif not close or absf(d.x) > 110.0:
		following = true
	if not following:
		return
	var target := lp - Vector2(leader.facing * 44.0, 0)
	if not _nav_to(out, target, 30.0):
		# 길이 없으면 리더 바로 아래 근처에서 기다리며 알림
		if no_path_t > 1.5 and absf(d.x) > 60.0:
			_walk_simple(out, lp.x, 40.0)
		if no_path_t > 2.0 and clock - last_msg_time > 10.0:
			_say("거긴 혼자 못 가요! 도와줘~")


func _has_path_to(pos: Vector2) -> bool:
	return not nav.find_path(BotNav.cell_of_feet(player.global_position), nav.goals_near(pos, 2)).is_empty()


func _nav_to(out: Dictionary, pos: Vector2, stop: float) -> bool:
	return _nav_goals(out, {}, pos.x, stop, "", pos)


## goals 가 비어 있으면 pos 근처 칸을 목표로 함
func _nav_goals(out: Dictionary, goals: Dictionary, final_x: float, stop: float, key: String, pos: Vector2 = Vector2.INF) -> bool:
	var me := player.global_position
	var cur := BotNav.cell_of_feet(me)
	var on_floor := player.is_on_floor()
	# 공중: 이전 목표 칸을 향해 조향만
	if not on_floor:
		var dxa := air_target_x - me.x
		out.dir = 0 if absf(dxa) < 4.0 else int(signf(dxa))
		return true
	if replan_t <= 0.0 or path.is_empty() or path[0] != cur:
		replan_t = 0.25
		if goals.is_empty():
			goals = nav.goals_near(pos, 2)
		path = nav.find_path(cur, goals)
	if path.is_empty():
		no_path_t += 0.0167
		return false
	no_path_t = 0.0
	if path.size() == 1:
		var dxf := final_x - me.x
		if absf(dxf) > stop:
			out.dir = int(signf(dxf))
		return true
	var nxt: Vector2i = path[1]
	var tx := nxt.x * T + T * 0.5
	if nav.support.has(nxt):
		tx = (nav.support[nxt] as Player).global_position.x
	var dx := nxt.x - cur.x
	var dy := nxt.y - cur.y
	var dir := int(signf(tx - me.x))
	if dir == 0:
		dir = int(signf(dx))
	out.dir = dir
	air_target_x = tx
	var need_jump := dy < 0 or absi(dx) >= 2
	if need_jump:
		# 현재 칸의 진행 방향 가장자리 근처에서 점프
		var edge := (cur.x + (1 if dir > 0 else 0)) * T
		var front := me.x + dir * Player.SIZE.x * 0.5
		var near_edge := absf(edge - front) < (14.0 if absi(dx) <= 1 else 8.0)
		var blocked := player.wall_body != null and int(signf((player.wall_body as Node2D).global_position.x - me.x)) == dir
		if near_edge or blocked:
			_jump(out)
	else:
		# 걷다가 막혔는데(상자/사람) 경로상 평지면 잠깐 점프 시도
		if player.wall_body != null and absf(me.x - last_pos.x) < 0.2:
			stuck += 0.0167
			if stuck > 0.4:
				stuck = 0.0
				_jump(out)
		else:
			stuck = 0.0
	last_pos = me
	return true


func _walk_simple(out: Dictionary, tx: float, stop: float) -> void:
	var dx := tx - player.global_position.x
	if absf(dx) <= stop:
		return
	var dir := int(signf(dx))
	var c := BotNav.cell_of_feet(player.global_position)
	var front := Vector2i(floori((player.global_position.x + dir * 20.0) / T), c.y)
	if nav.danger(front) or nav.danger(front + Vector2i(0, 1)) or not (nav.solid(front + Vector2i(0, 1)) or nav.solid(front + Vector2i(0, 2))):
		return  # 위험하거나 낭떠러지면 안 감
	out.dir = dir


func _jump(out: Dictionary) -> void:
	if jump_cool > 0.0 or not player.is_on_floor():
		return
	out.jump = true
	hold = 0.45
	jump_cool = 0.35
	air_jump = true


## 친구 머리 위에서만 닿는 더 높은 칸 (가장 높은 곳 우선)
func _find_boost_cell() -> Vector2i:
	var cur := BotNav.cell_of_feet(player.global_position)
	var best := Vector2i(-1, -1)
	for e in nav.neighbors(cur):
		var c: Vector2i = e[0]
		if c.y >= cur.y or nav.support.has(c):
			continue
		if best.x < 0 or c.y < best.y or (c.y == best.y and absi(c.x - cur.x) < absi(best.x - cur.x)):
			best = c
	return best


## 위로 올라온 뒤: 닫힌 게이트를 여는 발판/레버 중 갈 수 있는 것
func _find_switch_job_anywhere() -> bool:
	var start := BotNav.cell_of_feet(player.global_position)
	var best_len := 1 << 30
	var found := false
	for g in world.gates:
		var gate := g as Gate
		if gate.open == not gate.inverted:
			continue
		for p in world.plates:
			var pl := p as Plate
			if pl.channel != gate.channel or pl.on:
				continue
			var pth := nav.find_path(start, nav.goals_near(pl.global_position, 1))
			if pth.is_empty() or pth.size() >= best_len:
				continue
			best_len = pth.size()
			job_plate = pl
			job_gate = gate
			found = true
	return found


# ================================================================== 먼저 상자 밀기

var lp_last_x := 0.0
var lp_still := 0.0
var lp_asked := false


## 리더 근처에 길을 막는 상자가 있으면 내가 먼저 밀기 시작
func _find_lead_push(leader: Player) -> bool:
	if leader.input_dir != 0:
		return false
	var lpos := leader.global_position
	var best: Crate = null
	var best_d := INF
	for c in world.crates:
		var cr := c as Crate
		if cr.gone or not cr.is_on_floor():
			continue
		var cp := cr.global_position
		if absf(cp.y - (lpos.y - 2.0)) > T or absf(cp.x - lpos.x) > 4.0 * T:
			continue
		var d := int(signf(cp.x - lpos.x))
		if d == 0:
			continue
		# 상자를 미는 쪽에 목적지(문/열쇠)가 있거나, 리더가 상자를 보고 가만히 서 있을 때
		var goal_side := false
		for tgt in [world.door, world.key_item]:
			if tgt != null and int(signf((tgt as Node2D).global_position.x - cp.x)) == d:
				goal_side = true
		var facing_it := leader.facing == d and lead_still > 0.8 and absf(cp.x - lpos.x) < 2.0 * T
		if not (goal_side or facing_it):
			continue
		# 상자 앞이 막혀 있으면 못 밈
		var front := Vector2i(floori((cp.x + d * 24.0) / T), floori(cp.y / T))
		if nav.solid(front):
			continue
		var dist := absf(cp.x - player.global_position.x)
		if dist < best_d:
			best_d = dist
			best = cr
			push_dir = d
	if best == null:
		return false
	job_crate = best
	lp_last_x = best.global_position.x
	lp_still = 0.0
	lp_asked = false
	return true


func _lead_push_valid(leader: Player) -> bool:
	if job_crate == null or job_crate.gone or mode_time > 20.0:
		return false
	if leader.input_dir == -push_dir:
		return false  # 리더가 반대로 가면 그만
	# 오래 안 움직이면 포기 (벽에 닿았거나 사람이 안 도와줌)
	return lp_still < 6.0


func _run_lead_push(out: Dictionary, leader: Player) -> void:
	var c := job_crate
	var cp := c.global_position
	var me := player.global_position
	var spot := cp.x - push_dir * (Crate.SIZE.x * 0.5 + Player.SIZE.x * 0.5 + 0.5)
	# 그 자리에 리더가 붙어 있으면 리더 뒤로
	if leader and absf(leader.global_position.x - spot) < 14.0 and absf(leader.global_position.y - me.y) < T:
		spot = leader.global_position.x - push_dir * (Player.SIZE.x + 0.5)
	if absf(me.x - spot) < 6.0 and absf(me.y - (cp.y - 2.0)) < T:
		out.dir = push_dir
		if absf(cp.x - lp_last_x) < 0.5:
			lp_still += 0.0167
			if lp_still > 1.2 and not lp_asked and c.push_count < c.required():
				lp_asked = true
				_say("같이 %s으로 밀어 줘!" % ("오른쪽" if push_dir > 0 else "왼쪽"))
		else:
			lp_still = 0.0
		lp_last_x = cp.x
	else:
		_nav_to(out, Vector2(spot, cp.y), 4.0)


func force_mode(m: String) -> void:
	_set_mode(m)
	think_t = 0.0
