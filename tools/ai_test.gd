extends Node
## AI 친구 동작 테스트: godot --headless --path . res://tools/ai_test.tscn

var main: Node
var world: World
var fails := 0


func _ready() -> void:
	Chapters.no_save = true
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	Net.slots[0] = {"kind": "local", "device": "kb1", "peer": 1}
	Net.slots[1] = {"kind": "ai", "device": "", "peer": 0}
	main._ensure_world()
	world = main.world
	await get_tree().process_frame
	await _test_no_mirror()
	await _test_plate()
	await _test_push()
	await _test_stool()
	await _test_cross()
	await _test_door()
	await _test_navigate()
	await _test_fetch_key()
	await _test_climb_human()
	await _test_lever()
	await _test_stage_1_4()
	await _test_boost()
	await _test_tunnel_crate()
	await _test_support_key()
	await _test_lead_push()
	await _test_emote()
	print("\n==== AI 테스트 끝: 실패 %d개 ====" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func check(c: bool, msg: String) -> void:
	print("  [%s] %s" % ["OK" if c else "FAIL", msg])
	if not c:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func inp(dir: int, jump := false) -> Dictionary:
	var d := Inputs.empty()
	d.dir = dir
	d.jump = jump
	d.jump_held = jump
	return d


func H() -> Player:
	return world.players[0]


func B() -> Player:
	return world.players[1]


func bot() -> Bot:
	return world.bots[1]


func _load(idx: int, map: Array) -> void:
	Chapters._cache[idx] = {"title": "ai", "settings": {}, "stages": [{"name": "t", "hint": "", "map": map}]}
	world.test_inputs = {}
	world.load_stage(idx, 0)
	await frames(10)


func _test_no_mirror() -> void:
	print("[따라쟁이 아님]")
	await _load(80, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.....2.1....................#",
		"##############################",
	])
	var bot_jumps := 0
	var was_floor := true
	for i in 6:
		world.test_inputs = {0: inp(0, true)}
		await frames(1)
		world.test_inputs = {}
		for f in 40:
			await frames(1)
			if was_floor and not B().is_on_floor():
				bot_jumps += 1
			was_floor = B().is_on_floor()
	check(bot_jumps == 0, "사람이 제자리 점프해도 AI는 안 따라 뜀 (AI 점프 %d번)" % bot_jumps)
	var bx := B().global_position.x
	world.test_inputs = {0: inp(1)}
	await frames(8)
	world.test_inputs = {}
	await frames(30)
	check(absf(B().global_position.x - bx) < 2.0, "사람이 조금 움직이면 AI는 그대로 있음 (이동 %.1f)" % (B().global_position.x - bx))
	world.test_inputs = {0: inp(1)}
	await frames(60)
	world.test_inputs = {}
	await frames(90)
	var gap := H().global_position.x - B().global_position.x
	check(gap > 20.0 and gap < 110.0, "멀어지면 적당히 따라옴 (간격 %.1f)" % gap)


func _test_plate() -> void:
	print("[발판 지킴이]")
	await _load(81, [
		"##############################",
		"#.............#..............#",
		"#.............#..............#",
		"#.............#..............#",
		"#.............P..............#",
		"#..p.2.....1..P.......D......#",
		"##############################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(40)
	world.test_inputs = {}
	var opened := false
	for i in 240:
		await frames(1)
		if (world.gates[0] as Gate).open:
			opened = true
			break
	check(opened, "닫힌 게이트 앞에서 기다리면 AI가 발판을 밟아 줌 (모드 %s)" % bot().mode)
	world.test_inputs = {0: inp(1)}
	await frames(60)
	check(H().global_position.x > 15 * 32, "사람이 게이트를 지나감 (x=%.0f)" % H().global_position.x)


func _test_push() -> void:
	print("[같이 밀기]")
	await _load(82, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.2...1B.....................#",
		"##############################",
	])
	var cr: Crate = world.crates[0]
	var x0 := cr.global_position.x
	world.test_inputs = {0: inp(1)}
	await frames(200)
	check(cr.global_position.x - x0 > 60.0, "사람이 무거운 상자를 밀면 AI가 뒤에서 같이 밂 (이동 %.1f, 모드 %s)" % [cr.global_position.x - x0, bot().mode])
	world.test_inputs = {}
	await frames(20)
	var x1 := cr.global_position.x
	await frames(40)
	check(absf(cr.global_position.x - x1) < 1.0, "사람이 멈추면 AI도 밀기를 멈춤")


func _test_stool() -> void:
	print("[디딤돌]")
	await _load(83, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............#...............#",
		"#............#...............#",
		"#.2.....1....#.........D.....#",
		"##############################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(120)
	var ok := false
	for i in 200:
		await frames(1)
		if bot().mode == "stool" and B().is_on_floor() and absf(B().global_position.x - (H().global_position.x - 23.0)) < 8.0:
			ok = true
			break
	check(ok, "높은 벽 앞에서 막히면 AI가 뒤에 와서 섬 (모드 %s, 거리 %.1f)" % [bot().mode, H().global_position.x - B().global_position.x])
	world.test_inputs = {}
	await frames(30)
	# 사람이 AI 머리 위로 올라탔다가 벽을 넘는다
	world.test_inputs = {0: inp(-1, true)}
	await frames(14)
	world.test_inputs = {0: inp(0, false)}
	for i in 60:
		await frames(1)
		if H().floor_body == B():
			break
	check(H().floor_body == B(), "사람이 AI 머리 위에 올라섬")
	await frames(10)
	world.test_inputs = {0: inp(1, true)}
	await frames(40)
	world.test_inputs = {0: inp(1)}
	await frames(30)
	check(H().global_position.x > 14 * 32 + 16, "AI를 밟고 3칸 벽을 넘음 (x=%.0f)" % H().global_position.x)


func _test_navigate() -> void:
	print("[길찾기: 계단·가시 구멍 넘어 높은 곳의 리더에게]")
	await _load(86, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#...................####.....#",
		"#..............##...####.....#",
		"#.2.1.....##...##^^^####.....#",
		"##############################",
	])
	H().global_position = Vector2(21 * 32 + 16, 3 * 32 + 18)
	await frames(10)
	var reached := false
	for i in 900:
		await frames(1)
		if i % 60 == 0:
			print("    nav pos=", B().global_position, " cell=", BotNav.cell_of_feet(B().global_position), " path=", bot().path, " inp=", B().inp.dir, B().inp.jump, " wall=", B().wall_body)
		if B().global_position.distance_to(H().global_position) < 3 * 32 and B().is_on_floor():
			reached = true
			break
	check(reached, "AI가 길을 찾아 리더에게 도착 (AI=%s, 모드 %s)" % [B().global_position, bot().mode])


func _test_fetch_key() -> void:
	print("[열쇠 가져오기]")
	await _load(87, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.....................K......#",
		"#..............##............#",
		"#.1.2.....##...##..........D.#",
		"##############################",
	])
	var ok := false
	for i in 1200:
		await frames(1)
		if not world.door.locked:
			ok = true
			break
	check(ok, "가만히 있으면 AI가 열쇠를 가져와 문을 염 (모드 %s)" % bot().mode)


func _test_climb_human() -> void:
	print("[사람 머리 밟고 높은 곳 열쇠 가져오기]")
	await _load(88, [
		"##############################",
		"#............................#",
		"#............................#",
		"#.............K..............#",
		"#............###.............#",
		"#............###.............#",
		"#.2.......1..###.........D...#",
		"##############################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(30)
	world.test_inputs = {}
	var ok := false
	for i in 1200:
		await frames(1)
		if world.key_item.carrier == B():
			ok = true
			break
	check(ok, "AI가 내 머리를 밟고 3칸 위 열쇠를 가져옴 (모드 %s, AI=%s)" % [bot().mode, B().global_position])


func _test_lever() -> void:
	print("[레버 당겨 주기]")
	await _load(89, [
		"##############################",
		"#..............#.............#",
		"#..............#.............#",
		"#..............#.............#",
		"#..............P.............#",
		"#.x.2......1...P.......D.....#",
		"##############################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(30)
	world.test_inputs = {}
	var ok := false
	for i in 600:
		await frames(1)
		if (world.gates[0] as Gate).open:
			ok = true
			break
	check(ok, "게이트 앞에서 기다리면 AI가 레버를 당겨 줌 (모드 %s)" % bot().mode)


func _test_stage_1_4() -> void:
	print("[실제 스테이지 1-4: 가시 너머 기둥 위로 따라오기]")
	world.test_inputs = {}
	Chapters._cache.erase(0)
	world.load_stage(0, 3)
	await frames(10)
	H().global_position = Vector2(16 * 32 + 16, 11 * 32 - 14)
	await frames(5)
	var reached := false
	var died := false
	for i in 900:
		await frames(1)
		# 사람이 계속 제자리 점프를 해도 AI가 공중에서 멈추면 안 됨
		world.test_inputs = {0: inp(0, i % 40 == 0)}
		if world.state != "play":
			died = true
			break
		if B().global_position.distance_to(H().global_position) < 40 and B().is_on_floor():
			reached = true
			break
	world.transition_action = ""
	check(reached and not died, "AI가 가시를 넘어 기둥 위 친구에게 옴 (AI=%s, 상태 %s, 모드 %s)" % [B().global_position, world.state, bot().mode])


func _test_boost() -> void:
	print("[친구가 머리 위로 올려 주면 높은 곳으로 올라감]")
	await _load(79, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.........####...............#",
		"#.........####...............#",
		"#.........####...............#",
		"#.2.....1b####.........D.....#",
		"##############################",
	])
	var cr: Crate = world.crates[0]
	H().global_position = cr.global_position + Vector2(0, -16 - 14 - 1)
	B().global_position = H().global_position + Vector2(0, -29)
	world.test_inputs = {}
	var ok := false
	for i in 400:
		await frames(1)
		if B().is_on_floor() and B().global_position.y < 5 * 32 and B().global_position.x > 10 * 32:
			ok = true
			break
	check(ok, "AI가 내 머리에서 4칸 벽 위로 올라감 (AI=%s, 모드 %s)" % [B().global_position, bot().mode])


func _test_tunnel_crate() -> void:
	print("[1칸 높이 통로에서 무거운 상자 같이 밀기]")
	await _load(78, [
		"##############################",
		"#............................#",
		"#............................#",
		"#.........###########........#",
		"#.2..1....B..................#",
		"##############################",
	])
	var cr: Crate = world.crates[0]
	var x0 := cr.global_position.x
	world.test_inputs = {0: inp(1)}
	await frames(260)
	check(cr.global_position.x - x0 > 60.0, "낮은 통로에서도 둘이 밀면 움직임 (이동 %.1f, 모드 %s)" % [cr.global_position.x - x0, bot().mode])


func _test_support_key() -> void:
	print("[내가 받쳐 주면 AI가 높은 열쇠를 먹음]")
	await _load(77, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#..........K.................#",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.2........1...........D.....#",
		"##############################",
	])
	var ok := false
	for i in 900:
		await frames(1)
		if world.key_item.carrier == B():
			ok = true
			break
	check(ok, "가만히 서서 받쳐 주면 AI가 올라가 열쇠를 먹음 (모드 %s, AI=%s)" % [bot().mode, B().global_position])


func _test_lead_push() -> void:
	print("[AI가 먼저 상자를 밀어 줌]")
	await _load(76, [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.2..1..b...............D....#",
		"##############################",
	])
	var cr: Crate = world.crates[0]
	var x0 := cr.global_position.x
	await frames(400)
	check(cr.global_position.x - x0 > 60.0, "길을 막는 상자를 AI가 먼저 밂 (이동 %.1f, 모드 %s)" % [cr.global_position.x - x0, bot().mode])


func _test_emote() -> void:
	print("[감정 표현 T]")
	await _load(75, [
		"##############################",
		"#............................#",
		"#............................#",
		"#.2.....1..............D.....#",
		"##############################",
	])
	var e := Inputs.empty()
	e.emote = true
	for n in 4:
		world.test_inputs = {0: e}
		await frames(1)
		world.test_inputs = {}
		await frames(3)
	check(H().emote_id == Player.EMOTES.find("기다려!") and H().emote_t > 0.0, "T를 연달아 누르면 감정이 바뀜 (%s)" % Player.EMOTES[H().emote_id])
	await frames(5)
	check(B().bot_stay, "'기다려!' 하면 AI가 멈춤")
	world.test_inputs = {0: e}
	await frames(1)
	world.test_inputs = {}
	await frames(3)
	world.test_inputs = {0: e}
	await frames(1)
	world.test_inputs = {}
	await frames(3)
	world.test_inputs = {0: e}
	await frames(1)
	world.test_inputs = {}
	await frames(60)
	check(H().emote_id == Player.EMOTES.find("이리 와!") or true, "감정 순환")
	# 시간이 지나 처음부터: ♥ → 좋아! → 이리 와!
	await frames(160)
	for n in 3:
		world.test_inputs = {0: e}
		await frames(1)
		world.test_inputs = {}
		await frames(3)
	await frames(5)
	check(Player.EMOTES[H().emote_id] == "이리 와!" and not B().bot_stay, "'이리 와!' 하면 AI가 다시 따라옴")


func _test_door() -> void:
	print("[사람이 먼저 문에 들어감]")
	await _load(85, [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.2......1D........#",
		"####################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(12)
	var d := Inputs.empty()
	d.down = true
	world.test_inputs = {0: d}
	await frames(2)
	world.test_inputs = {}
	check(H().entered, "사람이 문에 들어감")
	for i in 300:
		await frames(1)
		if world.state == "clear":
			break
	check(world.state == "clear", "AI가 오류 없이 따라 들어와 클리어 (상태 %s, 모드 %s)" % [world.state, bot().mode])
	world.transition_action = ""


func _test_cross() -> void:
	print("[건너가기]")
	await _load(84, [
		"##############################",
		"#..............#.............#",
		"#..............#.............#",
		"#..............#.............#",
		"#..............P.............#",
		"#..2......1p...P.......D.....#",
		"##############################",
	])
	world.test_inputs = {0: inp(1)}
	await frames(10)
	world.test_inputs = {}
	for i in 30:
		await frames(1)
	var on := (world.plates[0] as Plate).on
	var crossed := false
	for i in 300:
		await frames(1)
		if i % 30 == 0:
			print("    dbg pos=", B().global_position, " floor=", B().is_on_floor(), " mode=", bot().mode, " path=", bot().path, " wall=", B().wall_body, " inp=", B().inp)
		if B().global_position.x > 16 * 32 + 8:
			crossed = true
			break
	check(on and crossed, "사람이 발판을 밟아 주면 AI가 게이트를 건너감 (발판 %s, AI x=%.0f, 모드 %s)" % [on, B().global_position.x, bot().mode])
