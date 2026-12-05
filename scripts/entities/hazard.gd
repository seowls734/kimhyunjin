class_name Hazard
extends Node2D
## 가시(^), 깜빡이는 가시(!), 용암 칸(~). 노드 위치 = 칸 중심.

const BLINK := 1.5

var world: Node
var kind := "spike"  # spike | blink | lava
var armed := true
var t := 0.0


func setup(p_world: Node, p_kind: String) -> void:
	world = p_world
	kind = p_kind
	z_index = 1


func rect() -> Rect2:
	match kind:
		"lava":
			return Rect2(global_position + Vector2(-16, -10), Vector2(32, 26))
		_:
			return Rect2(global_position + Vector2(-13, 5), Vector2(26, 11))


func _physics_process(delta: float) -> void:
	t += delta
	if kind == "blink":
		armed = fmod(world.stage_time, BLINK * 2.0) < BLINK
	if world.authority and armed and world.state == "play":
		var r := rect()
		for p in world.players:
			if not (p as Player).entered and (p as Player).body_rect().intersects(r):
				world.fail("앗, 따가워!" if kind != "lava" else "앗 뜨거!")
				break
	queue_redraw()


func _draw() -> void:
	var dark := Color("#1d1b2a")
	match kind:
		"lava":
			var c1 := Color("#ff6a1f")
			var c2 := Color("#ffb52e")
			draw_rect(Rect2(-16, -10, 32, 26), c1)
			for i in 4:
				var wy := -12.0 + roundf(sin(t * 3.0 + i * 1.3 + global_position.x * 0.1)) * 2.0
				draw_rect(Rect2(-16 + i * 8, wy, 8, 4), c2)
			draw_rect(Rect2(-12, 2, 4, 4), c2)
			draw_rect(Rect2(6, 8, 4, 4), c2)
		_:
			var col := Color("#d8dbe8")
			var a := 1.0
			var rise := 0.0
			if kind == "blink":
				col = Color("#ff7a7a")
				if not armed:
					a = 0.35
					rise = 8.0
			for i in 3:
				var x := -15.0 + i * 10.0
				# 픽셀 삼각형: 계단식 사각형 3단
				draw_rect(Rect2(x, 12 + rise * 0.5, 10, 4), Color(dark, a))
				draw_rect(Rect2(x + 2, 8 + rise, 6, 4), Color(dark, a))
				draw_rect(Rect2(x + 4, 4 + rise, 2, 4), Color(dark, a))
				draw_rect(Rect2(x + 1, 13 + rise * 0.5, 8, 2), Color(col.darkened(0.2), a))
				draw_rect(Rect2(x + 3, 9 + rise, 4, 3), Color(col, a))
				draw_rect(Rect2(x + 4, 6 + rise, 2, 3), Color(col.lightened(0.3), a))
