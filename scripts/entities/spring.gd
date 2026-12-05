class_name Spring
extends Node2D
## 점프대(s). 노드 위치 = 칸 중심. 바닥에 놓임.

var world: Node
var anim := 0.0


func setup(p_world: Node) -> void:
	world = p_world
	z_index = 1


func rect() -> Rect2:
	return Rect2(global_position + Vector2(-13, 6), Vector2(26, 10))


func _physics_process(delta: float) -> void:
	anim = maxf(0.0, anim - delta)
	if world.authority:
		var r := rect()
		for p in world.players:
			var pl := p as Player
			if not pl.entered and pl.velocity.y >= -10.0 and pl.body_rect().intersects(r):
				pl.launch(Player.SPRING_V)
				anim = 0.3
				world.sfx("spring", global_position)
	queue_redraw()


func net_get() -> Array:
	return [snappedf(anim, 0.01)]


func net_set(a: Array) -> void:
	anim = a[0]


func _draw() -> void:
	var dark := Color("#1d1b2a")
	var h := 4.0 if anim > 0.15 else 0.0
	draw_rect(Rect2(-14, 12, 28, 4), dark)
	draw_rect(Rect2(-12, 13, 24, 2), Color("#8a8fa8"))
	# 스프링 코일
	for i in 2:
		var y := 8.0 - i * 4.0 - h * i * 0.5
		draw_rect(Rect2(-8, y, 16, 2), dark)
	var top := 0.0 - h
	draw_rect(Rect2(-14, top, 28, 6), dark)
	draw_rect(Rect2(-12, top + 1, 24, 4), Color("#ff4f6d"))
	draw_rect(Rect2(-12, top + 1, 24, 1), Color("#ff9aaa"))
