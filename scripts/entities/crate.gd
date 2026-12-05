class_name Crate
extends CharacterBody2D

const SIZE := Vector2(32, 32)
const PUSH_SPEED := 100.0
const TOUCH := 3.5

var world: Node
var weight := 1
var treasure := false
var push_count := 0
var gone := false
var net_target := Vector2.ZERO


func setup(p_world: Node, p_weight: int, p_treasure: bool) -> void:
	world = p_world
	weight = p_weight
	treasure = p_treasure
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 32 | 64
	floor_snap_length = 6.0
	safe_margin = 0.05
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	# 1칸 높이 통로에서 천장과 바닥에 동시에 끼지 않도록 충돌 높이를 살짝 줄임 (바닥은 그대로)
	rs.size = Vector2(SIZE.x - 0.5, SIZE.y - 2.0)
	cs.position = Vector2(0, 1.0)
	cs.shape = rs
	add_child(cs)
	z_index = 1


func required() -> int:
	return clampi(weight, 1, maxi(1, world.players.size()))


func body_rect() -> Rect2:
	return Rect2(global_position - SIZE * 0.5, SIZE)


func _physics_process(delta: float) -> void:
	if not world.authority:
		if global_position.distance_to(net_target) > 100.0:
			global_position = net_target
		else:
			global_position = global_position.lerp(net_target, minf(1.0, 22.0 * delta))
		queue_redraw()
		return
	if gone:
		return
	velocity.y = minf(velocity.y + Player.GRAVITY * world.gravity_scale * delta, Player.MAX_FALL)
	var r := _count_pushers(1)
	var l := _count_pushers(-1)
	push_count = maxi(r, l)
	var req := required()
	var tx := 0.0
	if r >= req and r > l:
		tx = PUSH_SPEED
	elif l >= req and l > r:
		tx = -PUSH_SPEED
	velocity.x = tx
	move_and_slide()
	if global_position.y > world.kill_y:
		gone = true
		visible = false
		collision_layer = 0
		collision_mask = 0
		if treasure:
			world.fail("보물이 떨어졌어요!")
	queue_redraw()


## dir 방향으로 미는 사람 수 (상자에 붙은 사람 + 그 뒤에 줄줄이 붙은 사람)
func _count_pushers(dir: int) -> int:
	var rect := body_rect()
	var front := rect.position.x if dir == 1 else rect.end.x
	var frontier := [[front, rect.position.y, rect.end.y]]
	var used := {}
	var count := 0
	while not frontier.is_empty():
		var f: Array = frontier.pop_back()
		for p in world.players:
			var pl := p as Player
			if used.has(pl) or pl.entered or pl.input_dir != dir:
				continue
			var pr := pl.body_rect()
			var p_front := pr.end.x if dir == 1 else pr.position.x
			if absf(p_front - f[0]) > TOUCH:
				continue
			if pr.end.y <= f[1] + 6.0 or pr.position.y >= f[2] - 6.0:
				continue
			used[pl] = true
			count += 1
			frontier.append([pr.position.x if dir == 1 else pr.end.x, pr.position.y, pr.end.y])
	return count


func net_get() -> Array:
	return [snappedf(global_position.x, 0.1), snappedf(global_position.y, 0.1), push_count, gone]


func net_set(a: Array) -> void:
	net_target = Vector2(a[0], a[1])
	push_count = a[2]
	gone = a[3]
	visible = not gone


func _draw() -> void:
	var r := Rect2(-SIZE * 0.5, SIZE)
	var dark := Color("#1d1b2a")
	draw_rect(r, dark)
	var inner := r.grow(-2)
	if treasure:
		draw_rect(inner, Color("#c98a1b"))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, 10)), Color("#e8a92a"))
		draw_rect(Rect2(inner.position.x, inner.position.y + 10, inner.size.x, 2), dark)
		draw_rect(Rect2(-4, -6, 8, 8), Color("#ffe066"))
		draw_rect(Rect2(-2, -4, 4, 4), Color("#ff5d8f"))
		draw_rect(Rect2(inner.position.x, inner.end.y - 4, inner.size.x, 4), Color("#8f5d0e"))
	else:
		var base := Color("#b9773f") if weight <= 1 else (Color("#9a5b2e") if weight == 2 else Color("#7a4426"))
		draw_rect(inner, base)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, 4)), base.lightened(0.25))
		draw_rect(Rect2(inner.position.x, inner.end.y - 4, inner.size.x, 4), base.darkened(0.3))
		# 대각선 판자 (픽셀 계단)
		for i in 7:
			draw_rect(Rect2(inner.position.x + 2 + i * 4, inner.end.y - 6 - i * 4, 4, 4), base.darkened(0.2))
	# 필요 인원 표시
	var req := required() if world else weight
	if req > 1 or treasure:
		var pip_w := 6.0
		var total := req * pip_w + (req - 1) * 2.0
		var x0 := -total * 0.5
		for i in req:
			var c := Color("#ffffff") if i < push_count else Color(0, 0, 0, 0.45)
			draw_rect(Rect2(x0 + i * (pip_w + 2.0), r.position.y - 9, pip_w, 6), dark)
			draw_rect(Rect2(x0 + i * (pip_w + 2.0) + 1, r.position.y - 8, pip_w - 2, 4), c)
