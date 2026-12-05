class_name Player
extends CharacterBody2D

const SIZE := Vector2(22, 28)
const SPEED := 180.0
const ACCEL := 2600.0
const AIR_ACCEL := 2000.0
const ICE_ACCEL := 280.0
const JUMP_V := 440.0
const GRAVITY := 1200.0
const MAX_FALL := 820.0
const SPRING_V := 680.0
const COLORS := [Color("#ff5d4f"), Color("#3aa0ff"), Color("#5fd35a"), Color("#ffc93a")]
const TEAM_COLORS := [Color("#ff2e4c"), Color("#2e6bff")]
const OUTLINE := Color("#1d1b2a")
const EMOTES := ["♥", "좋아!", "이리 와!", "기다려!", "고마워!", "ㅋㅋㅋ", "?!"]
const EMOTE_TIME := 2.4

var world: Node
var slot := 0
var team := 0
var color := Color.WHITE
var is_bot := false
var bot_stay := false

var inp := Inputs.empty()
var input_dir := 0
var facing := 1
var own_vx := 0.0
var carry_vx := 0.0
var coyote := 0.0
var jump_buf := 0.0
var on_ice := false
var entered := false
var was_floor := true
var squash := Vector2.ONE
var floor_body: Object = null
var wall_body: Object = null
var net_target := Vector2.ZERO
var blink := 0.0
var launched := false
var emote_id := -1
var emote_t := 0.0
var last_pos := Vector2.ZERO
var walk_phase := 0.0
var moving := false


func setup(p_world: Node, p_slot: int) -> void:
	world = p_world
	slot = p_slot
	team = slot % 2
	color = COLORS[slot]
	collision_layer = 2
	# 1 지형, 2 플레이어, 3 상자, 6 빨강벽(파랑팀만 충돌), 7 파랑벽(빨강팀만 충돌)
	collision_mask = 1 | 2 | 4 | (32 if team == 1 else 64)
	floor_snap_length = 6.0
	safe_margin = 0.05
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = SIZE
	cs.shape = rs
	add_child(cs)
	z_index = 2


func body_rect() -> Rect2:
	return Rect2(global_position - SIZE * 0.5, SIZE)


func active() -> bool:
	return not entered


func _physics_process(delta: float) -> void:
	if not world.authority:
		_puppet(delta)
		return
	if entered:
		return
	var playing: bool = world.state == "play"
	var g: float = GRAVITY * world.gravity_scale
	input_dir = inp.dir if playing else 0
	if input_dir != 0:
		facing = input_dir

	var on_floor := is_on_floor()
	coyote = 0.1 if on_floor else coyote - delta
	jump_buf -= delta
	if playing and inp.jump:
		jump_buf = 0.13
	if jump_buf > 0.0 and coyote > 0.0:
		velocity.y = -JUMP_V
		jump_buf = 0.0
		coyote = 0.0
		squash = Vector2(0.7, 1.3)
		on_floor = false
		world.sfx("jump", global_position)

	velocity.y += g * delta
	if velocity.y >= 0.0:
		launched = false
	if velocity.y < 0.0 and not inp.jump_held and not launched:
		velocity.y += g * delta * 1.3
	velocity.y = min(velocity.y, MAX_FALL)

	var accel := ACCEL if on_floor else AIR_ACCEL
	if on_ice:
		accel = ICE_ACCEL
	own_vx = move_toward(own_vx, input_dir * SPEED, accel * delta)
	velocity.x = own_vx + carry_vx
	var fall_speed := velocity.y
	move_and_slide()

	carry_vx = 0.0
	on_ice = false
	floor_body = null
	wall_body = null
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var col := c.get_collider()
		if col == null:
			continue
		if n.y < -0.7:
			floor_body = col
			if col is Player:
				carry_vx = (col as Player).get_real_velocity().x
			elif col is Crate:
				carry_vx = (col as Crate).velocity.x
			if col.has_meta("ice"):
				on_ice = true
			if col.has_method("stood_on"):
				col.stood_on(self)
		elif absf(n.x) > 0.7:
			wall_body = col
			if signf(own_vx) == -signf(n.x) and (on_ice or input_dir != signf(own_vx)):
				own_vx = 0.0

	# 바닥 스냅으로 붙은 프레임에는 충돌 기록이 없으므로 직접 확인
	if floor_body == null and is_on_floor():
		var probe := move_and_collide(Vector2(0, 2), true)
		if probe and probe.get_normal().y < -0.7:
			floor_body = probe.get_collider()
			if floor_body is Player:
				carry_vx = (floor_body as Player).get_real_velocity().x
			elif floor_body is Crate:
				carry_vx = (floor_body as Crate).velocity.x
			if floor_body and floor_body.has_meta("ice"):
				on_ice = true
			if floor_body and floor_body.has_method("stood_on"):
				floor_body.stood_on(self)
	# 다른 플레이어/상자 위에 서 있으면 아주 살짝 띄워서, 아래쪽이 움직일 때 끼지 않게 함
	if floor_body is Player or floor_body is Crate:
		global_position.y -= 0.5

	if is_on_floor() and not was_floor:
		squash = Vector2(1.3, 0.75)
		if fall_speed > 250.0:
			world.sfx("land", global_position)
	was_floor = is_on_floor()
	squash = squash.lerp(Vector2.ONE, minf(1.0, 14.0 * delta))
	if global_position.y > world.kill_y:
		world.fail("떨어졌어요!")
	queue_redraw()


func launch(v: float) -> void:
	velocity.y = -v
	launched = true
	coyote = 0.0
	squash = Vector2(0.6, 1.4)


## T키: 연달아 누르면 다음 감정으로 넘어감. 고른 번호를 돌려줌
func do_emote() -> int:
	var id := 0
	if emote_t > 0.0 and emote_id >= 0:
		id = (emote_id + 1) % EMOTES.size()
	show_emote(id)
	return id


func show_emote(id: int) -> void:
	emote_id = id
	emote_t = EMOTE_TIME


func enter_door() -> void:
	entered = true
	visible = false
	collision_layer = 0
	collision_mask = 0
	world.sfx("door", global_position)


func _puppet(delta: float) -> void:
	if global_position.distance_to(net_target) > 120.0:
		global_position = net_target
	else:
		global_position = global_position.lerp(net_target, minf(1.0, 22.0 * delta))
	squash = squash.lerp(Vector2.ONE, minf(1.0, 14.0 * delta))
	queue_redraw()


func net_get() -> Array:
	return [snappedf(global_position.x, 0.1), snappedf(global_position.y, 0.1), facing, entered,
		snappedf(squash.x, 0.01), snappedf(squash.y, 0.01), bot_stay, emote_id, snappedf(emote_t, 0.05)]


func net_set(a: Array) -> void:
	net_target = Vector2(a[0], a[1])
	facing = a[2]
	if a[3] != entered:
		entered = a[3]
		visible = not entered
	squash = Vector2(a[4], a[5])
	bot_stay = a[6]
	if a.size() > 8:
		emote_id = a[7]
		emote_t = a[8]


func _process(delta: float) -> void:
	emote_t = maxf(0.0, emote_t - delta)
	if emote_t > 0.0:
		queue_redraw()
	var dx := global_position.x - last_pos.x
	moving = absf(dx) > 0.3 and absf(global_position.y - last_pos.y) < 1.0
	walk_phase += absf(dx) * 0.12
	last_pos = global_position
	blink -= delta
	if blink < -3.0:
		blink = 0.12


func _draw() -> void:
	var step := (int(walk_phase) % 2) if moving else -1
	var mood := "idle"
	if squash.y > 1.08:
		mood = "jump"
	elif world and (world.state == "clear" or entered):
		mood = "happy"
	var team_col: Color = TEAM_COLORS[team] if (world and world.teams_enabled) else Color(0, 0, 0, 0)
	CharArt.draw(self, Vector2(0, SIZE.y * 0.5), 1.0, slot, facing, squash, blink > 0.0, mood, step, team_col, is_bot)
	var tag := "%dP" % (slot + 1)
	if is_bot:
		tag = "AI" + (" ■" if bot_stay else "")
	var font: Font = world.font if world else ThemeDB.fallback_font
	draw_string(font, Vector2(-30, -SIZE.y * 0.5 - 14), tag, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, OUTLINE)
	draw_string(font, Vector2(-31, -SIZE.y * 0.5 - 15), tag, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, color.lightened(0.35))
	_draw_emote()


## 감정 말풍선 (머리 위)
func _draw_emote() -> void:
	if emote_t <= 0.0 or emote_id < 0 or emote_id >= EMOTES.size():
		return
	var font: Font = world.font if world else ThemeDB.fallback_font
	var text: String = EMOTES[emote_id]
	var age := EMOTE_TIME - emote_t
	var pop := minf(1.0, age / 0.12)
	var a := clampf(emote_t / 0.3, 0.0, 1.0)
	var fs := 14
	var tw := 18.0 if text == "♥" else font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := snappedf(tw + 14.0, 2.0)
	var h := 22.0
	var bob := roundf(sin(age * 6.0) * 1.0) * 2.0
	var c := Vector2(0, -SIZE.y * 0.5 - 44.0 + bob)
	draw_set_transform(c, 0.0, Vector2(pop, pop))
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	draw_rect(r.grow(2), Color(OUTLINE, a))
	draw_rect(r, Color(1, 1, 1, a))
	# 모서리 깎기 + 꼬리
	for corner in [r.position, Vector2(r.end.x - 2, r.position.y), Vector2(r.position.x, r.end.y - 2), r.end - Vector2(2, 2)]:
		draw_rect(Rect2(corner, Vector2(2, 2)), Color(OUTLINE, a))
	draw_rect(Rect2(-4, h * 0.5, 8, 2), Color(1, 1, 1, a))
	draw_rect(Rect2(-6, h * 0.5, 2, 2), Color(OUTLINE, a))
	draw_rect(Rect2(4, h * 0.5, 2, 2), Color(OUTLINE, a))
	draw_rect(Rect2(-2, h * 0.5 + 2, 4, 2), Color(OUTLINE, a))
	if text == "♥":
		var hc := Color("#ff4f6d", a)
		for row in [[-6, -5, 4], [2, -5, 4], [-7, -3, 14], [-6, -1, 12], [-4, 1, 8], [-2, 3, 4]]:
			draw_rect(Rect2(row[0], row[1], row[2], 2), hc)
		draw_rect(Rect2(-5, -4, 2, 2), Color(1, 1, 1, a))
	else:
		var tc := Color(OUTLINE, a)
		if text == "ㅋㅋㅋ":
			tc = Color("#ff8f3a", a)
		elif text == "?!":
			tc = Color("#3aa0ff", a)
		draw_string(font, Vector2(-tw * 0.5, 5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
	draw_set_transform(Vector2.ZERO)
