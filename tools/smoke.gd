extends Node
## 자동 테스트: godot --headless --path . res://tools/smoke.tscn
## 물리/기믹 동작을 검사하고, 모든 스테이지를 한 번씩 불러 본다.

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
	Net.slots[1] = {"kind": "local", "device": "kb2", "peer": 1}
	main._ensure_world()
	world = main.world
	await get_tree().process_frame
	await _test_crate()
	await _test_stack_and_jump()
	await _test_key_door_gate()
	await _test_spring_mover()
	await _test_tether()
	await _test_all_stages()
	print("\n==== 테스트 끝: 실패 %d개 ====" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  [OK] ", msg)
	else:
		fails += 1
		print("  [FAIL] ", msg)


func _load(idx: int, map: Array, settings: Dictionary = {}) -> void:
	Chapters._cache[idx] = {"title": "test", "settings": settings, "stages": [{"name": "t", "hint": "", "map": map}]}
	world.test_inputs = {}
	world.load_stage(idx, 0)
	await frames(10)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func inp(dir: int, jump := false, down := false) -> Dictionary:
	var d := Inputs.empty()
	d.dir = dir
	d.jump = jump
	d.jump_held = jump
	d.down = down
	return d


func P(i: int) -> Player:
	return world.players[i]


func _test_crate() -> void:
	print("[상자 밀기]")
	var map := [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.21B..............#",
		"####################",
	]
	await _load(90, map)
	var cr: Crate = world.crates[0]
	var x0 := cr.global_position.x
	world.test_inputs = {0: inp(1)}
	await frames(60)
	check(absf(cr.global_position.x - x0) < 1.0, "무게2 상자는 한 명으로 안 움직임 (이동 %.1f)" % (cr.global_position.x - x0))
	world.test_inputs = {0: inp(1), 1: inp(1)}
	await frames(90)
	check(cr.global_position.x - x0 > 60.0, "두 명이 같이 밀면 움직임 (이동 %.1f)" % (cr.global_position.x - x0))


func _test_stack_and_jump() -> void:
	print("[쌓기 / 점프]")
	var map := [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..2...............#",
		"#..1...............#",
		"####################",
	]
	await _load(91, map)
	P(1).global_position.x += 6
	await frames(30)
	check(P(1).floor_body == P(0), "2P가 1P 머리 위에 섬")
	var a0 := P(0).global_position.x
	var b0 := P(1).global_position.x
	world.test_inputs = {0: inp(1)}
	for _i in 4:
		await frames(1)
		var pp := P(0)
		print("    dbg v=", pp.velocity, " own=", pp.own_vx, " wall=", pp.wall_body, " floor=", pp.floor_body, " dir=", pp.input_dir, " pos=", pp.global_position, " p2=", P(1).global_position)
	await frames(96)
	var da := P(0).global_position.x - a0
	var db := P(1).global_position.x - b0
	check(da > 50.0 and absf(da - db) < 20.0, "아래 친구가 움직이면 위 친구도 실려감 (%.1f / %.1f)" % [da, db])
	# 혼자 점프 높이
	world.test_inputs = {}
	await frames(30)
	var map2 := [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.1.............2..#",
		"####################",
	]
	await _load(92, map2)
	var y0 := P(0).global_position.y
	var miny := y0
	world.test_inputs = {0: inp(0, true)}
	await frames(2)
	world.test_inputs = {0: {"dir": 0, "jump": false, "jump_held": true, "down": false, "cmd": false}}
	for i in 60:
		await frames(1)
		miny = minf(miny, P(0).global_position.y)
	var h := y0 - miny
	check(h > 74.0 and h < 88.0, "점프 높이 약 80px (%.1f)" % h)


func _test_key_door_gate() -> void:
	print("[열쇠 / 문 / 발판 / 게이트]")
	var map := [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#1.K....P...D...p2.#",
		"####################",
	]
	await _load(93, map)
	var gate: Gate = world.gates[0]
	check(not gate.open, "발판을 안 밟으면 게이트 닫힘")
	world.test_inputs = {0: inp(1)}
	await frames(50)
	check(world.key_item.carrier == P(0), "1P가 열쇠를 주움")
	check(P(0).global_position.x < 8 * 32, "닫힌 게이트에 막힘 (x=%.0f)" % P(0).global_position.x)
	world.test_inputs = {0: inp(1), 1: inp(-1)}
	await frames(12)
	world.test_inputs = {0: inp(1)}
	await frames(5)
	check(gate.open, "2P가 발판을 밟으면 게이트 열림")
	for i in 120:
		await frames(1)
		if P(0).global_position.x >= world.door.global_position.x:
			break
	world.test_inputs = {}
	await frames(2)
	check(not world.door.locked, "열쇠를 든 채 문에 닿으면 문 열림")
	world.test_inputs = {0: inp(0, false, true)}
	await frames(3)
	check(P(0).entered, "↓ 로 문에 들어감")
	world.test_inputs = {1: inp(-1)}
	for i in 150:
		await frames(1)
		if P(1).global_position.x <= world.door.global_position.x:
			break
	world.test_inputs = {1: inp(0, false, true)}
	await frames(3)
	check(world.state == "clear", "모두 들어가면 클리어 (상태: %s)" % world.state)
	world.transition_action = ""


func _test_spring_mover() -> void:
	print("[점프대 / 이동 발판]")
	var map := [
		"####################",
		"#..................#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#.....+===....+....#",
		"#..................#",
		"#..................#",
		"#..................#",
		"#1.s...........2...#",
		"####################",
	]
	await _load(94, map)
	var y0 := P(0).global_position.y
	var miny := y0
	world.test_inputs = {0: inp(1)}
	await frames(18)
	world.test_inputs = {}
	for i in 70:
		await frames(1)
		miny = minf(miny, P(0).global_position.y)
	var h := y0 - miny
	check(h > 170.0 and h < 215.0, "점프대 높이 약 190px (%.1f)" % h)
	var m: Mover = null
	for e in world.net_entities:
		if e is Mover:
			m = e
	var xs: Array = []
	for i in 6:
		xs.append(m.position.x)
		await frames(30)
	var went_right := false
	var came_back := false
	for i in range(1, xs.size()):
		if xs[i] > xs[i - 1] + 1:
			went_right = true
		if went_right and xs[i] < xs[i - 1] - 1:
			came_back = true
	check(went_right and came_back, "이동 발판이 + 에서 되돌아옴 %s" % str(xs))


func _test_tether() -> void:
	print("[밧줄]")
	var map := [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.21.........................#",
		"##############################",
	]
	await _load(95, map, {"tether": 120})
	var b0 := P(1).global_position.x
	world.test_inputs = {0: inp(1)}
	await frames(120)
	var d := P(0).global_position.distance_to(P(1).global_position)
	check(d < 126.0, "밧줄 최대 거리 유지 (%.1f)" % d)
	check(P(1).global_position.x - b0 > 100.0, "끌려옴 (%.1f)" % (P(1).global_position.x - b0))


func _test_all_stages() -> void:
	print("[모든 스테이지 불러오기 + AI 3명]")
	Net.slots[1] = {"kind": "ai", "device": "", "peer": 0}
	Net.slots[2] = {"kind": "ai", "device": "", "peer": 0}
	Net.slots[3] = {"kind": "ai", "device": "", "peer": 0}
	Chapters._cache.clear()
	var loaded := 0
	for ch in Chapters.COUNT:
		var stages: Array = Chapters.chapter(ch).get("stages", [])
		for st in stages.size():
			world.test_inputs = {}
			world.load_stage(ch, st)
			world.test_inputs = {0: inp(1)}
			await frames(40)
			world.transition_action = ""
			if world.players.size() != 4 or world.door == null:
				check(false, "%d-%d 플레이어/문 생성" % [ch + 1, st + 1])
			loaded += 1
	print("  불러온 스테이지: %d개" % loaded)
