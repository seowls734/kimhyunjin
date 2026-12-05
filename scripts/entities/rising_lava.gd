class_name RisingLava
extends Node2D
## 차오르는 용암. surface_y 아래는 전부 위험.

const DELAY := 3.0

var world: Node
var speed := 10.0
var surface_y := 0.0
var width := 0.0
var t := 0.0


func setup(p_world: Node, p_speed: float, level_size: Vector2) -> void:
	world = p_world
	speed = p_speed
	width = level_size.x
	surface_y = level_size.y + 8.0
	z_index = 6


func _physics_process(delta: float) -> void:
	t += delta
	if world.authority:
		if world.state == "play" and world.stage_time > DELAY:
			surface_y -= speed * delta
		for p in world.players:
			var pl := p as Player
			if not pl.entered and pl.body_rect().end.y > surface_y + 6.0:
				world.fail("용암에 빠졌어요!")
				break
	queue_redraw()


func net_get() -> Array:
	return [snappedf(surface_y, 0.1)]


func net_set(a: Array) -> void:
	surface_y = a[0]


func _draw() -> void:
	var c1 := Color("#ff5a1f", 0.92)
	var c2 := Color("#ffb52e")
	draw_rect(Rect2(0, surface_y, width, 4000), c1)
	var n := int(width / 8.0) + 1
	for i in n:
		var wy := surface_y - 4.0 + roundf(sin(t * 3.0 + i * 0.7)) * 3.0
		draw_rect(Rect2(i * 8, wy, 8, 6), c2)
