class_name Gate
extends StaticBody2D
## 게이트(P Q R) / 반대 게이트(E F G). 한 칸 크기.

var world: Node
var channel := 0
var inverted := false
var open := false
var openness := 0.0
var shape: CollisionShape2D


func setup(p_world: Node, p_channel: int, p_inverted: bool) -> void:
	world = p_world
	channel = p_channel
	inverted = p_inverted
	collision_layer = 1
	collision_mask = 0
	shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(32, 32)
	shape.shape = rs
	add_child(shape)
	z_index = 0


func rect() -> Rect2:
	return Rect2(global_position - Vector2(16, 16), Vector2(32, 32))


func set_channel_active(active: bool) -> void:
	var want := active != inverted
	if want == open:
		return
	if not want and _occupied():
		return  # 안에 누가 있으면 닫지 않음
	open = want
	shape.set_deferred("disabled", open)
	world.sfx("gate", global_position)


func _occupied() -> bool:
	var r := rect().grow(-1.0)
	for p in world.players:
		if not (p as Player).entered and (p as Player).body_rect().intersects(r):
			return true
	for c in world.crates:
		if not (c as Crate).gone and (c as Crate).body_rect().intersects(r):
			return true
	return false


func _process(delta: float) -> void:
	openness = move_toward(openness, 1.0 if open else 0.0, delta * 6.0)
	queue_redraw()


func net_get() -> Array:
	return [open]


func net_set(a: Array) -> void:
	open = a[0]


func _draw() -> void:
	var col: Color = Plate.CHANNEL_COLORS[channel]
	var dark := Color("#1d1b2a")
	var r := Rect2(-16, -16, 32, 32)
	if openness >= 0.99:
		# 열린 상태: 점선 테두리
		for i in 4:
			draw_rect(Rect2(-16 + i * 8, -16, 4, 2), Color(col, 0.6))
			draw_rect(Rect2(-16 + i * 8, 14, 4, 2), Color(col, 0.6))
		return
	var a := 1.0 - openness * 0.85
	draw_rect(r, Color(dark, a))
	var inner := r.grow(-2)
	draw_rect(inner, Color(col.darkened(0.15), a))
	if inverted:
		for i in 4:
			draw_rect(Rect2(inner.position.x + i * 8, inner.position.y + i * 8 - 1, 8, 4), Color(dark, a * 0.6))
	else:
		for x in [inner.position.x + 6, inner.position.x + 18]:
			draw_rect(Rect2(x, inner.position.y, 4, inner.size.y), Color(col.lightened(0.35), a))
