class_name Crumble
extends StaticBody2D
## 무너지는 블록(c). 밟고 0.5초 뒤 사라지고 3초 뒤 복구.

const SHAKE_TIME := 0.5
const GONE_TIME := 3.0

var world: Node
var state := 0  # 0 멀쩡 / 1 흔들림 / 2 사라짐
var timer := 0.0
var shape: CollisionShape2D


func setup(p_world: Node) -> void:
	world = p_world
	collision_layer = 1
	collision_mask = 0
	shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(32, 32)
	shape.shape = rs
	add_child(shape)


func stood_on(_p: Node) -> void:
	if state == 0:
		state = 1
		timer = SHAKE_TIME


func rect() -> Rect2:
	return Rect2(global_position - Vector2(16, 16), Vector2(32, 32))


func is_solid() -> bool:
	return state != 2


func _physics_process(delta: float) -> void:
	if not world.authority:
		queue_redraw()
		return
	if state == 0:
		# 상자가 올라가도 무너짐
		for c in world.crates:
			var cr := c as Crate
			if not cr.gone and cr.is_on_floor():
				var b := cr.body_rect()
				if absf(b.end.y - rect().position.y) < 2.0 and b.end.x > rect().position.x + 2 and b.position.x < rect().end.x - 2:
					stood_on(cr)
	elif state == 1:
		timer -= delta
		if timer <= 0.0:
			state = 2
			timer = GONE_TIME
			shape.set_deferred("disabled", true)
			world.sfx("crumble", global_position)
	elif state == 2:
		timer -= delta
		if timer <= 0.0 and not _occupied():
			state = 0
			shape.set_deferred("disabled", false)
	queue_redraw()


func _occupied() -> bool:
	var r := rect().grow(-1.0)
	for p in world.players:
		if not (p as Player).entered and (p as Player).body_rect().intersects(r):
			return true
	for c in world.crates:
		if not (c as Crate).gone and (c as Crate).body_rect().intersects(r):
			return true
	return false


func net_get() -> Array:
	return [state]


func net_set(a: Array) -> void:
	state = a[0]


func _draw() -> void:
	var dark := Color("#1d1b2a")
	if state == 2:
		draw_rect(Rect2(-16, -16, 32, 2), Color(dark, 0.25))
		draw_rect(Rect2(-16, 14, 32, 2), Color(dark, 0.25))
		return
	var o := Vector2.ZERO
	if state == 1:
		o.x = (2.0 if int(Time.get_ticks_msec() / 40) % 2 == 0 else -2.0)
	var base := Color("#c9a46a")
	draw_rect(Rect2(o + Vector2(-16, -16), Vector2(32, 32)), dark)
	draw_rect(Rect2(o + Vector2(-14, -14), Vector2(28, 28)), base)
	draw_rect(Rect2(o + Vector2(-14, -14), Vector2(28, 4)), base.lightened(0.25))
	# 금
	var crack := base.darkened(0.45)
	draw_rect(Rect2(o + Vector2(-6, -10), Vector2(2, 8)), crack)
	draw_rect(Rect2(o + Vector2(-4, -2), Vector2(6, 2)), crack)
	draw_rect(Rect2(o + Vector2(2, 0), Vector2(2, 8)), crack)
	draw_rect(Rect2(o + Vector2(6, -12), Vector2(2, 6)), crack)
