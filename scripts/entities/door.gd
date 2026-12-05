class_name Door
extends Node2D
## 목표 문. 노드 위치 = 문이 놓인 칸의 중심. 문은 위로 1.5칸 높이.

var world: Node
var locked := false
var needs_key := false
var needs_treasure := false
var entered_count := 0
var t := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	z_index = 0


func rect() -> Rect2:
	return Rect2(global_position + Vector2(-16, -32), Vector2(32, 48))


func _physics_process(delta: float) -> void:
	t += delta
	if world.authority:
		var r := rect()
		if locked:
			var ok := true
			if needs_key:
				var k: KeyItem = world.key_item
				ok = k != null and k.used
				if k != null and not k.used and k.carrier != null and k.carrier.body_rect().intersects(r):
					k.consume()
					ok = true
			if ok and needs_treasure:
				ok = false
				for c in world.crates:
					var cr := c as Crate
					if cr.treasure and not cr.gone and cr.body_rect().intersects(r.grow(2)):
						ok = true
			if ok:
				locked = false
				world.on_door_unlocked()
		elif world.state == "play":
			for p in world.players:
				var pl := p as Player
				if not pl.entered and pl.inp.down and pl.body_rect().intersects(r):
					pl.enter_door()
					world.check_win()
		entered_count = 0
		for p in world.players:
			if (p as Player).entered:
				entered_count += 1
	queue_redraw()


func net_get() -> Array:
	return [locked, entered_count]


func net_set(a: Array) -> void:
	locked = a[0]
	entered_count = a[1]


func _draw() -> void:
	var dark := Color("#1d1b2a")
	var r := Rect2(Vector2(-16, -32), Vector2(32, 48))
	draw_rect(r, dark)
	var inner := r.grow(-3)
	if locked:
		draw_rect(inner, Color("#c0603a"))
		draw_rect(Rect2(inner.position, Vector2(inner.size.x, 4)), Color("#e07f52"))
		for y in [inner.position.y + 10, inner.position.y + 24]:
			draw_rect(Rect2(inner.position.x, y, inner.size.x, 2), Color("#8e3f22"))
		# 자물쇠
		draw_rect(Rect2(-6, -12, 12, 4), dark)
		draw_rect(Rect2(-6, -12, 2, 8), dark)
		draw_rect(Rect2(4, -12, 2, 8), dark)
		draw_rect(Rect2(-8, -6, 16, 12), dark)
		draw_rect(Rect2(-6, -4, 12, 8), Color("#ffd23f"))
		draw_rect(Rect2(-1, -2, 2, 4), dark)
	else:
		draw_rect(inner, Color("#2a2540"))
		var glow := 0.5 + 0.5 * sin(t * 4.0)
		draw_rect(Rect2(inner.position.x, inner.end.y - 6, inner.size.x, 6), Color(1, 0.9, 0.5, 0.35 + 0.3 * glow))
		draw_rect(Rect2(inner.position.x + 2, inner.position.y + 2, 4, inner.size.y - 4), Color("#c0603a"))
		# 화살표 ↓
		var ay := -46.0 + roundf(sin(t * 5.0) * 2.0) * 2.0
		draw_rect(Rect2(-2, ay, 4, 8), Color.WHITE)
		draw_rect(Rect2(-6, ay + 6, 12, 2), Color.WHITE)
		draw_rect(Rect2(-4, ay + 8, 8, 2), Color.WHITE)
		draw_rect(Rect2(-2, ay + 10, 4, 2), Color.WHITE)
	var total: int = world.players.size() if world else 0
	if total > 0:
		var font: Font = world.font
		draw_string(font, Vector2(-30, -38 if locked else -52), "%d/%d" % [entered_count, total], HORIZONTAL_ALIGNMENT_CENTER, 60, 12, dark)
