class_name World
extends Node2D
## 스테이지를 만들고 진행시키는 곳. 호스트(또는 로컬)가 시뮬레이션하고, 참가자는 스냅샷을 받아 그린다.

const TILE := 32
const SOLID_CHARS := "#ic<>XYo"
const MOVER_BLOCK := "#ic<>XY+"
const CONVEYOR_SPEED := 70.0
const SNAPSHOT_EVERY := 2

var main: Node
var authority := true
var state := "play"  # play | fail | clear
var fail_msg := ""
var chapter := 0
var stage := 0
var settings := {}
var gravity_scale := 1.0
var time_limit := 0.0
var time_left := 0.0
var stage_time := 0.0
var dark := false
var tether := 0.0
var teams_enabled := false

var level_root: Node2D
var players: Array = []
var crates: Array = []
var plates: Array = []
var gates: Array = []
var gate_cells := {}
var crumble_cells := {}
var key_item: KeyItem = null
var door: Door = null
var lava: RisingLava = null
var cells := {}
var map_w := 0
var map_h := 0
var level_size := Vector2.ZERO
var kill_y := 0.0
var net_entities: Array = []
var bots := {}
var leader_slot := 0
var font: Font
var camera: Camera2D
var hud: Hud
var post: Node
var tick := 0
var client_seq := {}
var host_seq := {}
var light_tex: GradientTexture2D
var transition_timer := 0.0
var transition_action := ""
## 자동 테스트용 입력 덮어쓰기: slot -> 입력 Dictionary
var test_inputs := {}
var fx: Fx = null
var shake := 0.0


func _init() -> void:
	process_physics_priority = -10


func _ready() -> void:
	font = main.font
	camera = Camera2D.new()
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()
	hud = Hud.new()
	hud.world = self
	add_child(hud)
	post = PostStep.new()
	post.world = self
	add_child(post)
	light_tex = GradientTexture2D.new()
	light_tex.width = 256
	light_tex.height = 256
	light_tex.fill = GradientTexture2D.FILL_RADIAL
	light_tex.fill_from = Vector2(0.5, 0.5)
	light_tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 0.85))
	light_tex.gradient = g
	Net.snapshot_received.connect(_on_snapshot)
	Net.event_received.connect(_on_event)


# ================================================================ 스테이지 만들기

func goto_stage(ch: int, st: int) -> void:
	if not authority:
		return
	Net.start_level(ch, st)
	load_stage(ch, st)


func load_stage(ch: int, st: int) -> void:
	authority = Net.is_authority()
	chapter = ch
	stage = st
	if level_root:
		remove_child(level_root)
		level_root.queue_free()
	level_root = Node2D.new()
	level_root.name = "Level"
	add_child(level_root)
	players.clear()
	crates.clear()
	plates.clear()
	gates.clear()
	gate_cells.clear()
	crumble_cells.clear()
	cells.clear()
	net_entities.clear()
	bots.clear()
	key_item = null
	door = null
	lava = null
	fx = null
	shake = 0.0
	state = "play"
	fail_msg = ""
	stage_time = 0.0
	transition_action = ""

	var data := Chapters.stage(ch, st)
	settings = Chapters.settings_for(ch, st)
	gravity_scale = float(settings.get("gravity", 1.0))
	time_limit = float(settings.get("time", 0))
	time_left = time_limit
	dark = bool(settings.get("dark", false))
	tether = float(settings.get("tether", 0))

	var map: Array = data.get("map", [])
	map_h = map.size()
	map_w = 0
	for line in map:
		map_w = maxi(map_w, (line as String).length())
	level_size = Vector2(map_w * TILE, map_h * TILE)
	kill_y = level_size.y + 64.0
	teams_enabled = false

	var spawns := {}
	var others: Array = []
	var bg := Background.new()
	bg.world = self
	bg.palette = Chapters.palette(ch)
	level_root.add_child(bg)

	# 1차: 칸 기록
	for y in map_h:
		var line: String = map[y]
		for x in map_w:
			var c := line[x] if x < line.length() else "."
			cells[Vector2i(x, y)] = c
			if c in "XY":
				teams_enabled = true

	# 지형 몸체
	_build_static_runs("#", 1, {})
	_build_static_runs("i", 1, {"ice": true})
	_build_static_runs("<", 1, {"conveyor": -1})
	_build_static_runs(">", 1, {"conveyor": 1})
	_build_static_runs("X", 32, {})
	_build_static_runs("Y", 64, {})
	_build_static_runs("o", 1, {"oneway": true})
	var art := TileArt.new()
	art.world = self
	art.palette = Chapters.palette(ch)
	level_root.add_child(art)

	# 이동 발판 (가로로 이어진 칸 묶기)
	for y in map_h:
		var x := 0
		while x < map_w:
			var c: String = cells[Vector2i(x, y)]
			if c == "=" or c == "|":
				var n := 0
				while x + n < map_w and cells[Vector2i(x + n, y)] == c:
					n += 1
				var m := Mover.new()
				m.setup(self, Vector2(x * TILE, y * TILE), n, c == "|")
				others.append(m)
				x += n
			else:
				x += 1

	# 오브젝트
	for y in map_h:
		for x in map_w:
			var c: String = cells[Vector2i(x, y)]
			var center := Vector2(x * TILE + TILE * 0.5, y * TILE + TILE * 0.5)
			var node: Node2D = null
			match c:
				"1", "2", "3", "4":
					spawns[int(c) - 1] = center
				"D":
					door = Door.new()
					door.setup(self)
					node = door
				"K":
					key_item = KeyItem.new()
					key_item.setup(self)
					node = key_item
				"b", "B", "C", "T":
					var cr := Crate.new()
					var w := {"b": 1, "B": 2, "C": 3, "T": 2}[c] as int
					cr.setup(self, w, c == "T")
					crates.append(cr)
					node = cr
				"^":
					node = _hazard("spike")
				"!":
					node = _hazard("blink")
				"~":
					node = _hazard("lava")
				"p", "q", "r", "x", "y", "z":
					var pl := Plate.new()
					pl.setup(self, "pqrxyz".find(c) % 3, c in "xyz")
					plates.append(pl)
					node = pl
				"P", "Q", "R", "E", "F", "G":
					var gt := Gate.new()
					gt.setup(self, "PQREFG".find(c) % 3, c in "EFG")
					gates.append(gt)
					gate_cells[Vector2i(x, y)] = gt
					node = gt
				"c":
					var cb := Crumble.new()
					cb.setup(self)
					crumble_cells[Vector2i(x, y)] = cb
					node = cb
				"s":
					var sp := Spring.new()
					sp.setup(self)
					node = sp
			if node:
				node.position = center
				others.append(node)

	if door:
		door.needs_key = key_item != null
		door.needs_treasure = false
		for cr in crates:
			if (cr as Crate).treasure:
				door.needs_treasure = true
		door.locked = door.needs_key or door.needs_treasure

	# 플레이어
	var base_spawn: Vector2 = spawns.get(0, Vector2(64, 64))
	var extra := 0
	for i in Net.MAX_SLOTS:
		var s: Dictionary = Net.slots[i]
		if s.kind == "none":
			continue
		var p := Player.new()
		p.setup(self, i)
		p.is_bot = s.kind == "ai"
		var sp: Vector2
		if spawns.has(i):
			sp = spawns[i]
		else:
			extra += 1
			sp = base_spawn + Vector2(-26 * extra, 0)
			if sp.x < TILE * 1.5:
				sp = base_spawn + Vector2(26 * extra, 0)
		p.position = sp + Vector2(0, TILE * 0.5 - Player.SIZE.y * 0.5 - 1)
		p.net_target = p.position
		players.append(p)
		if authority and p.is_bot:
			bots[i] = Bot.new(p, self)
	leader_slot = 0
	for p in players:
		if not (p as Player).is_bot:
			leader_slot = (p as Player).slot
			break

	for p in players:
		level_root.add_child(p)
		net_entities.append(p)
	for n in others:
		level_root.add_child(n)
		if n.has_method("net_get"):
			net_entities.append(n)
		if "net_target" in n:
			n.net_target = n.position

	fx = Fx.new()
	level_root.add_child(fx)

	if settings.get("rising", 0) > 0:
		lava = RisingLava.new()
		lava.setup(self, float(settings.rising), level_size)
		level_root.add_child(lava)
		net_entities.append(lava)

	if dark:
		var cm := CanvasModulate.new()
		cm.color = Color(0.06, 0.06, 0.11)
		level_root.add_child(cm)
		for p in players:
			_add_light(p, 1.25, (p as Player).color.lightened(0.6), 1.15)
		if key_item:
			_add_light(key_item, 0.35, Color("#ffe27a"), 0.9)
		if door:
			_add_light(door, 0.45, Color("#ffd9a0"), 0.9)

	_update_channels()
	_snap_camera()
	hud.on_stage_loaded()
	if authority and Net.mode == "host":
		_send_snapshot()


func _hazard(kind: String) -> Hazard:
	var h := Hazard.new()
	h.setup(self, kind)
	return h


func _add_light(n: Node2D, scale_f: float, col: Color, energy: float) -> void:
	var l := PointLight2D.new()
	l.texture = light_tex
	l.texture_scale = scale_f
	l.color = col
	l.energy = energy
	n.add_child(l)


## 같은 종류 칸을 가로로 묶어 충돌체 생성
func _build_static_runs(ch: String, layer: int, meta: Dictionary) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	for k in meta.keys():
		body.set_meta(k, meta[k])
	if meta.has("conveyor"):
		body.constant_linear_velocity = Vector2(CONVEYOR_SPEED * meta.conveyor, 0)
	var count := 0
	for y in map_h:
		var x := 0
		while x < map_w:
			if cells[Vector2i(x, y)] == ch:
				var n := 0
				while x + n < map_w and cells[Vector2i(x + n, y)] == ch:
					n += 1
				var cs := CollisionShape2D.new()
				var rs := RectangleShape2D.new()
				if meta.has("oneway"):
					rs.size = Vector2(n * TILE, 8)
					cs.position = Vector2(x * TILE + n * TILE * 0.5, y * TILE + 4)
					cs.one_way_collision = true
				else:
					rs.size = Vector2(n * TILE, TILE)
					cs.position = Vector2(x * TILE + n * TILE * 0.5, y * TILE + TILE * 0.5)
				cs.shape = rs
				body.add_child(cs)
				count += 1
				x += n
			else:
				x += 1
	if count > 0:
		level_root.add_child(body)
	else:
		body.free()


# ================================================================ 질의 (AI/이동발판용)

func cell_char(c: Vector2i) -> String:
	return cells.get(c, "#")


func solid_cell(c: Vector2i) -> bool:
	var ch := cell_char(c)
	if ch in SOLID_CHARS:
		return true
	if ch == "c":
		return (crumble_cells[c] as Crumble).is_solid()
	if gate_cells.has(c):
		return not (gate_cells[c] as Gate).open
	return false


func hazard_cell(c: Vector2i) -> bool:
	return cell_char(c) in "^~!"


func mover_blocked(r: Rect2) -> bool:
	var x0 := floori(r.position.x / TILE)
	var x1 := floori(r.end.x / TILE)
	var y0 := floori(r.position.y / TILE)
	var y1 := floori(r.end.y / TILE)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if x < 0 or y < 0 or x >= map_w or y >= map_h:
				return true
			if cell_char(Vector2i(x, y)) in MOVER_BLOCK:
				return true
	return false


func leader_for(_bot: Player) -> Player:
	var best: Player = null
	for p in players:
		var pl := p as Player
		if pl.is_bot or pl.entered:
			continue
		if pl.slot == leader_slot:
			return pl
		if best == null:
			best = pl
	return best


## 사람이 감정 표현을 하면 AI가 반응: "이리 와!" → 따라옴, "기다려!" → 그 자리에서 대기
func _on_emote(by: Player, id: int) -> void:
	sfx("emote", by.global_position)
	var e: String = Player.EMOTES[id]
	if bots.is_empty():
		return
	for b in bots.values():
		var bot := b as Bot
		if e == "이리 와!":
			leader_slot = by.slot
			bot.player.bot_stay = false
			bot.force_mode("follow")
			bot.player.show_emote(Player.EMOTES.find("좋아!"))
		elif e == "기다려!":
			bot.player.bot_stay = true
			bot.player.show_emote(Player.EMOTES.find("좋아!"))
		elif e == "고마워!" or e == "♥":
			bot.player.show_emote(Player.EMOTES.find("♥"))


func toast_all(text: String) -> void:
	hud.toast(text)
	Net.send_event("toast", [text])


func humans_all_entered() -> bool:
	for p in players:
		if not (p as Player).is_bot and not (p as Player).entered:
			return false
	return true


# ================================================================ 진행

func _physics_process(delta: float) -> void:
	if level_root == null:
		return
	if state == "play":
		stage_time += delta
	if not authority:
		_client_send_input()
		return
	for p in players:
		var pl := p as Player
		var s: Dictionary = Net.slots[pl.slot]
		match s.kind:
			"local":
				pl.inp = Inputs.read(s.device) if not hud.paused else Inputs.empty()
			"ai":
				pl.inp = (bots[pl.slot] as Bot).think(delta) if bots.has(pl.slot) else Inputs.empty()
			"remote":
				pl.inp = _remote_input(pl.slot)
			_:
				pl.inp = Inputs.empty()
		if test_inputs.has(pl.slot):
			pl.inp = test_inputs[pl.slot]
		if pl.inp.get("emote", false) and not pl.is_bot:
			_on_emote(pl, pl.do_emote())
		if pl.inp.cmd and not pl.is_bot and state == "play":
			_command_bots(pl)
	if state == "play" and time_limit > 0.0:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			fail("시간 초과!")
	_update_channels()
	if transition_action != "":
		transition_timer -= delta
		if transition_timer <= 0.0:
			_do_transition()


func _update_channels() -> void:
	for ch in 3:
		var total := 0
		var on := 0
		for p in plates:
			var pl := p as Plate
			if pl.channel == ch:
				total += 1
				if pl.on:
					on += 1
		var active := total > 0 and on == total
		for g in gates:
			if (g as Gate).channel == ch:
				(g as Gate).set_channel_active(active)


func _command_bots(by: Player) -> void:
	if bots.is_empty():
		return
	leader_slot = by.slot
	var any_follow := false
	for b in bots.values():
		if not (b as Bot).player.bot_stay:
			any_follow = true
	for b in bots.values():
		(b as Bot).player.bot_stay = any_follow
	hud.toast("AI: 그 자리에 멈춰!" if any_follow else "AI: %dP 따라갈게!" % (by.slot + 1))
	sfx("cmd", by.global_position)


func _remote_input(slot: int) -> Dictionary:
	var out := Inputs.empty()
	if not Net.remote_inputs.has(slot):
		return out
	var d: Array = Net.remote_inputs[slot]
	var em: int = d[6] if d.size() > 6 else 0
	var last: Array = host_seq.get(slot, [d[3], d[4], d[5], em])
	out.dir = clampi(int(d[1]), -1, 1)
	out.jump_held = bool(d[2])
	out.jump = d[3] != last[0]
	out.down = d[4] != last[1]
	out.cmd = d[5] != last[2]
	out.emote = em != last[3]
	host_seq[slot] = [d[3], d[4], d[5], em]
	return out


func _client_send_input() -> void:
	for i in Net.MAX_SLOTS:
		if not Net.is_mine(i):
			continue
		var inp := Inputs.read("any") if not hud.paused else Inputs.empty()
		if test_inputs.has(i):
			inp = test_inputs[i]
		var seq: Array = client_seq.get(i, [0, 0, 0, 0])
		if inp.jump:
			seq[0] += 1
		if inp.down:
			seq[1] += 1
		if inp.cmd:
			seq[2] += 1
		if inp.emote:
			seq[3] += 1
		client_seq[i] = seq
		Net.send_input([i, inp.dir, inp.jump_held, seq[0], seq[1], seq[2], seq[3]])


func fail(msg: String) -> void:
	if not authority or state != "play":
		return
	state = "fail"
	fail_msg = msg
	sfx("fail", Vector2.ZERO)
	hud.show_center(msg, Color("#ff5d5d"), "다시 도전!")
	_schedule("retry", 1.1)


func on_door_unlocked() -> void:
	sfx("unlock", door.global_position)
	hud.toast("문이 열렸다! 문 앞에서 ↓ / S 로 들어가요")


func check_win() -> void:
	if state != "play":
		return
	for p in players:
		if not (p as Player).entered:
			return
	state = "clear"
	Chapters.mark_cleared(chapter, stage)
	Net.send_event("cleared", [chapter, stage])
	sfx("clear", Vector2.ZERO)
	if stage + 1 >= Chapters.STAGES:
		hud.show_center("챕터 %d 클리어!" % (chapter + 1), Color("#ffd23f"), Chapters.chapter(chapter).get("title", ""))
		_schedule("next_chapter", 3.0)
	else:
		hud.show_center("CLEAR!", Color("#ffd23f"), "다음 스테이지로")
		_schedule("next_stage", 1.8)


func restart() -> void:
	if authority:
		goto_stage(chapter, stage)


func _schedule(action: String, t: float) -> void:
	transition_action = action
	transition_timer = t


func _do_transition() -> void:
	var a := transition_action
	transition_action = ""
	match a:
		"retry":
			goto_stage(chapter, stage)
		"next_stage":
			goto_stage(chapter, stage + 1)
		"next_chapter":
			if chapter + 1 < Chapters.COUNT:
				goto_stage(chapter + 1, 0)
			else:
				main.back_to_select("모든 챕터를 클리어했어요! 최고의 팀!")


func sfx(_name: String, _pos: Vector2) -> void:
	if stage_time < 0.05 and state == "play":
		return
	if not authority:
		return  # 참가자는 호스트가 보낸 효과음만 재생
	main.play_sfx(_name)
	_effect(_name, _pos)
	if authority and Net.mode == "host":
		Net.send_event("sfx", [_name, _pos.x, _pos.y])


func _effect(n: String, pos: Vector2) -> void:
	if fx == null:
		return
	match n:
		"jump", "land":
			fx.burst(pos + Vector2(0, 14), 6, [Color(1, 1, 1, 0.9), Color(0.85, 0.85, 0.9)], 70.0, -20.0, 0.35, 4.0)
		"key", "unlock":
			fx.burst(pos, 18, [Color("#ffd23f"), Color("#fff3a0"), Color.WHITE], 180.0, -60.0, 0.7, 5.0)
		"door":
			fx.burst(pos, 12, [Color.WHITE, Color("#ffe27a")], 120.0, -80.0, 0.6, 4.0)
		"spring":
			fx.burst(pos + Vector2(0, 10), 10, [Color("#ff4f6d"), Color.WHITE], 140.0, -160.0, 0.5, 4.0)
		"crumble":
			fx.burst(pos, 12, [Color("#c9a46a"), Color("#8a6a3e")], 90.0, 40.0, 0.8, 6.0)
		"plate", "lever", "gate":
			fx.burst(pos + Vector2(0, 10), 5, [Color.WHITE], 60.0, -30.0, 0.3, 3.0)
		"fail":
			shake = 12.0
			for p in players:
				if not (p as Player).entered:
					fx.burst((p as Player).global_position, 16, [Color("#ff5d5d"), Color.WHITE], 200.0, -80.0, 0.7, 5.0)
		"clear":
			var cam := camera.get_screen_center_position()
			var half := get_viewport_rect().size / camera.zoom * 0.5
			for i in 70:
				var c: Color = Player.COLORS[i % 4] if i % 5 != 0 else Color("#ffd23f")
				fx.add(Vector2(cam.x + randf_range(-half.x, half.x), cam.y - half.y - randf_range(0, 60)),
					Vector2(randf_range(-60, 60), randf_range(60, 220)), c, randf_range(1.5, 2.5), 6.0, 0.15)


# ================================================================ 네트워크 스냅샷

func _post_physics(_delta: float) -> void:
	if level_root == null:
		return
	if authority and tether > 0.0 and state == "play":
		_apply_tether()
	if authority and Net.mode == "host":
		tick += 1
		if tick % SNAPSHOT_EVERY == 0:
			_send_snapshot()


func _send_snapshot() -> void:
	var ents: Array = []
	for e in net_entities:
		ents.append(e.net_get())
	Net.send_snapshot([chapter, stage, state, snappedf(time_left, 0.1), snappedf(stage_time, 0.05), fail_msg, ents])


func _on_snapshot(data: Array) -> void:
	if authority or level_root == null or data.size() < 7:
		return
	if data[0] != chapter or data[1] != stage:
		return
	var new_state: String = data[2]
	if new_state != state:
		if new_state == "fail":
			hud.show_center(data[5], Color("#ff5d5d"), "다시 도전!")
		elif new_state == "clear":
			hud.show_center("CLEAR!", Color("#ffd23f"), "")
		state = new_state
	time_left = data[3]
	stage_time = data[4]
	var ents: Array = data[6]
	for i in mini(ents.size(), net_entities.size()):
		net_entities[i].net_set(ents[i])
	_update_gate_visuals_client()


func _update_gate_visuals_client() -> void:
	for g in gates:
		var gt := g as Gate
		gt.shape.set_deferred("disabled", gt.open)


func _on_event(ev_name: String, args: Array) -> void:
	match ev_name:
		"sfx":
			main.play_sfx(args[0])
			if args.size() >= 3:
				_effect(args[0], Vector2(args[1], args[2]))
		"cleared":
			Chapters.mark_cleared(args[0], args[1])
		"toast":
			hud.toast(args[0])


# ================================================================ 밧줄

func _apply_tether() -> void:
	var chain: Array = []
	for p in players:
		if not (p as Player).entered:
			chain.append(p)
	for i in range(chain.size() - 1):
		var a := chain[i] as Player
		var b := chain[i + 1] as Player
		var d := b.global_position - a.global_position
		var dist := d.length()
		if dist <= tether or dist < 0.001:
			continue
		var n := d / dist
		var excess := dist - tether
		var wa := 0.5
		if a.is_on_floor() and not b.is_on_floor():
			wa = 0.25
		elif b.is_on_floor() and not a.is_on_floor():
			wa = 0.75
		_rope_move(a, n * excess * wa)
		_rope_move(b, -n * excess * (1.0 - wa))
		var va := a.velocity.dot(n)
		if va < 0.0:
			a.velocity -= n * va
		var vb := b.velocity.dot(n)
		if vb > 0.0:
			b.velocity -= n * vb


func _rope_move(p: Player, m: Vector2) -> void:
	var col := p.move_and_collide(m)
	if col:
		p.move_and_collide(col.get_remainder().slide(col.get_normal()))


# ================================================================ 카메라 / 입력

func _process(delta: float) -> void:
	if level_root == null:
		return
	_update_camera(delta, false)
	if Input.is_action_just_pressed("restart") and authority and not hud.paused and state == "play":
		restart()


func _snap_camera() -> void:
	_update_camera(0.0, true)


func _update_camera(delta: float, snap: bool) -> void:
	var vp := get_viewport_rect().size
	var act: Array = []
	for p in players:
		if not (p as Player).entered:
			act.append((p as Player).global_position)
	if act.is_empty():
		if door:
			act.append(door.global_position)
		else:
			act.append(level_size * 0.5)
	var mn: Vector2 = act[0]
	var mx: Vector2 = act[0]
	for v in act:
		mn = mn.min(v)
		mx = mx.max(v)
	var spread := (mx - mn) + Vector2(520, 380)
	var z_fit_all := minf(vp.x / level_size.x, vp.y / level_size.y)
	var z_max := 1.45
	var z_need := minf(vp.x / spread.x, vp.y / spread.y)
	var z := clampf(z_need, minf(z_fit_all, z_max), z_max)
	var center := (mn + mx) * 0.5
	var half := vp / (2.0 * z)
	if level_size.x > half.x * 2.0:
		center.x = clampf(center.x, half.x, level_size.x - half.x)
	else:
		center.x = level_size.x * 0.5
	var bottom_pad := 70.0 / z
	if level_size.y + bottom_pad > half.y * 2.0:
		center.y = clampf(center.y - 30.0 / z, half.y, level_size.y + bottom_pad - half.y)
	else:
		center.y = (level_size.y + bottom_pad) * 0.5
	shake = maxf(0.0, shake - delta * 30.0)
	camera.offset = Vector2(randf_range(-shake, shake), randf_range(-shake, shake)).snappedf(2.0)
	if snap:
		camera.zoom = Vector2(z, z)
		camera.position = center
	else:
		var k := minf(1.0, 5.0 * delta)
		camera.zoom = camera.zoom.lerp(Vector2(z, z), k)
		camera.position = camera.position.lerp(center, k)


# ================================================================ 내부 클래스

class PostStep extends Node:
	var world: World

	func _init() -> void:
		process_physics_priority = 100

	func _physics_process(delta: float) -> void:
		world._post_physics(delta)


class Background extends Node2D:
	var world: World
	var palette: Array

	var t := 0.0

	func _ready() -> void:
		z_index = -10

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	## 카메라 기준 시차 배경: 하늘 그라데이션 → 구름/별 → 먼 언덕 → 가까운 언덕
	func _draw() -> void:
		var cam := world.camera.get_screen_center_position()
		var view := world.get_viewport_rect().size / world.camera.zoom
		var left := cam.x - view.x * 0.5 - 16
		var topy := cam.y - view.y * 0.5 - 16
		var w := view.x + 32
		var h := view.y + 32
		var top: Color = palette[0]
		var bottom: Color = palette[1]
		var bands := 12
		for i in bands:
			draw_rect(Rect2(left, topy + h * i / bands, w, h / bands + 1), top.lerp(bottom, float(i) / (bands - 1)))
		var night := top.get_luminance() < 0.3
		var px := 4.0
		var rng := RandomNumberGenerator.new()
		rng.seed = world.chapter * 31 + 5
		# 구름/별: 0.2 배 속도로 따라옴
		var span := w + 400.0
		for i in 18:
			var base_x := rng.randf_range(0, span)
			var cy := topy + rng.randf_range(10, h * 0.5)
			var drift := t * rng.randf_range(4, 12)
			var cx := left + fposmod(base_x - cam.x * 0.2 + drift, span) - 200.0
			if night:
				var tw := 0.5 + 0.5 * sin(t * 2.0 + i * 1.7)
				var s := 2.0 if i % 3 else 4.0
				draw_rect(Rect2(snappedf(cx, 2), snappedf(cy, 2), s, s), Color(1, 1, 0.85, 0.35 + 0.65 * tw))
			else:
				var cw := rng.randi_range(4, 9) * px * 2
				var c := Color(1, 1, 1, 0.7)
				cx = snappedf(cx, px)
				cy = snappedf(cy, px)
				draw_rect(Rect2(cx, cy, cw, px * 3), c)
				draw_rect(Rect2(cx + px * 3, cy - px * 2, cw - px * 7, px * 2), c)
				draw_rect(Rect2(cx - px * 2, cy + px * 3, cw + px * 4, px * 2), c)
		# 언덕 2겹
		var hill: Color = palette[3]
		var ground := world.level_size.y + 8.0
		for layer in 2:
			var f := 0.35 + layer * 0.25
			var col := hill.lerp(top, 0.55 - layer * 0.2)
			var amp := 70.0 + layer * 30.0
			var x := snappedf(left, 8.0)
			while x < left + w:
				var hx := x - cam.x * (1.0 - f)
				var hh := amp * (0.55 + 0.45 * sin(hx * (0.004 + layer * 0.003) + layer * 1.7)) + 30.0 * sin(hx * 0.013 + layer)
				var y := snappedf(ground - 120.0 - hh - layer * 10.0, 8.0)
				draw_rect(Rect2(x, y, 8, ground - y + 2000), col)
				x += 8.0


## 아주 가벼운 사각형 파티클
class Fx extends Node2D:
	var parts: Array = []

	func _ready() -> void:
		z_index = 8

	func add(p: Vector2, v: Vector2, c: Color, life: float, s: float, grav := 1.0) -> void:
		parts.append({"p": p, "v": v, "c": c, "life": life, "max": life, "s": s, "g": grav})

	func burst(p: Vector2, n: int, cols: Array, speed: float, up: float, life: float, s: float) -> void:
		for i in n:
			var a := randf() * TAU
			var v := Vector2(cos(a), sin(a) * 0.6) * randf_range(speed * 0.4, speed) + Vector2(0, up)
			add(p, v, cols[i % cols.size()], life * randf_range(0.7, 1.2), s)

	func _process(delta: float) -> void:
		var i := 0
		while i < parts.size():
			var q: Dictionary = parts[i]
			q.life -= delta
			if q.life <= 0.0:
				parts.remove_at(i)
				continue
			q.v.y += 500.0 * q.g * delta
			q.p += q.v * delta
			i += 1
		queue_redraw()

	func _draw() -> void:
		for q in parts:
			var k: float = q.life / q.max
			var s: float = maxf(1.0, roundf(q.s * (0.4 + 0.6 * k)))
			draw_rect(Rect2((q.p as Vector2).snappedf(2.0) - Vector2(s, s) * 0.5, Vector2(s, s)), Color(q.c, minf(1.0, k * 1.5)))


class TileArt extends Node2D:
	var world: World
	var palette: Array

	func _draw() -> void:
		var base: Color = palette[2]
		var topc: Color = palette[3]
		var dark := Color("#1d1b2a")
		for key in world.cells.keys():
			var c: String = world.cells[key]
			var p := Vector2(key.x * World.TILE, key.y * World.TILE)
			var r := Rect2(p, Vector2(World.TILE, World.TILE))
			match c:
				"#":
					var above := world.cell_char(key + Vector2i(0, -1))
					draw_rect(r, base)
					# 픽셀 디더
					if (key.x + key.y) % 2 == 0:
						draw_rect(Rect2(p + Vector2(8, 12), Vector2(4, 4)), base.darkened(0.12))
						draw_rect(Rect2(p + Vector2(20, 22), Vector2(4, 4)), base.darkened(0.12))
					else:
						draw_rect(Rect2(p + Vector2(18, 8), Vector2(4, 4)), base.lightened(0.08))
					draw_rect(Rect2(p + Vector2(0, 30), Vector2(32, 2)), base.darkened(0.2))
					if not above in "#ic<>":
						draw_rect(Rect2(p, Vector2(32, 6)), topc)
						draw_rect(Rect2(p + Vector2(0, 6), Vector2(32, 2)), topc.darkened(0.3))
						draw_rect(Rect2(p + Vector2(4, 6), Vector2(4, 4)), topc)
						draw_rect(Rect2(p + Vector2(20, 6), Vector2(4, 2)), topc)
				"i":
					draw_rect(r, Color("#9fdcff"))
					draw_rect(Rect2(p, Vector2(32, 4)), Color("#e9f8ff"))
					draw_rect(Rect2(p + Vector2(6, 8), Vector2(4, 12)), Color(1, 1, 1, 0.7))
					draw_rect(Rect2(p + Vector2(10, 8), Vector2(4, 4)), Color(1, 1, 1, 0.7))
					draw_rect(Rect2(p + Vector2(0, 30), Vector2(32, 2)), Color("#5aa7d6"))
				"<", ">":
					draw_rect(r, Color("#4a4e5a"))
					draw_rect(Rect2(p, Vector2(32, 8)), Color("#2c2f38"))
					var d := -1 if c == "<" else 1
					for i in 2:
						var ax := p.x + 8 + i * 14
						draw_rect(Rect2(ax, p.y + 2, 4, 4), Color("#ffd23f"))
						draw_rect(Rect2(ax + d * 4, p.y + 3, 2, 2), Color("#ffd23f"))
					draw_rect(Rect2(p + Vector2(4, 14), Vector2(24, 4)), Color("#6b7080"))
				"X", "Y":
					var col: Color = Player.TEAM_COLORS[0 if c == "X" else 1]
					draw_rect(r, Color(col, 0.35))
					for i in 4:
						draw_rect(Rect2(p + Vector2(i * 8, 0), Vector2(4, 32)), Color(col, 0.55))
					draw_rect(Rect2(p, Vector2(32, 2)), col)
					draw_rect(Rect2(p + Vector2(0, 30), Vector2(32, 2)), col)
				"o":
					draw_rect(Rect2(p, Vector2(32, 8)), dark)
					draw_rect(Rect2(p + Vector2(0, 1), Vector2(32, 5)), Color("#d9a066"))
					draw_rect(Rect2(p + Vector2(0, 1), Vector2(32, 1)), Color("#f2c98c"))
					draw_rect(Rect2(p + Vector2(4, 8), Vector2(2, 4)), dark)
					draw_rect(Rect2(p + Vector2(26, 8), Vector2(2, 4)), dark)
