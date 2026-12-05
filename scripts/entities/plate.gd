class_name Plate
extends Node2D
## 발판(p q r) 또는 레버(x y z). 노드 위치 = 칸 중심.

const CHANNEL_COLORS := [Color("#ff4f8b"), Color("#9b5cff"), Color("#20c4b0")]

var world: Node
var channel := 0
var is_lever := false
var on := false


func setup(p_world: Node, p_channel: int, p_lever: bool) -> void:
	world = p_world
	channel = p_channel
	is_lever = p_lever
	z_index = 0


func rect() -> Rect2:
	if is_lever:
		return Rect2(global_position + Vector2(-16, -16), Vector2(32, 32))
	return Rect2(global_position + Vector2(-14, 6), Vector2(28, 10))


func _physics_process(_delta: float) -> void:
	if not world.authority:
		queue_redraw()
		return
	var r := rect()
	if is_lever:
		if world.state == "play":
			for p in world.players:
				var pl := p as Player
				if not pl.entered and pl.inp.down and pl.body_rect().intersects(r):
					on = not on
					world.sfx("lever", global_position)
					break
	else:
		var was := on
		on = false
		for p in world.players:
			if not (p as Player).entered and (p as Player).body_rect().intersects(r):
				on = true
				break
		if not on:
			for c in world.crates:
				if not (c as Crate).gone and (c as Crate).body_rect().intersects(r):
					on = true
					break
		if on and not was:
			world.sfx("plate", global_position)
	queue_redraw()


func net_get() -> Array:
	return [on]


func net_set(a: Array) -> void:
	on = a[0]


func _draw() -> void:
	var dark := Color("#1d1b2a")
	var col: Color = CHANNEL_COLORS[channel]
	if is_lever:
		draw_rect(Rect2(-10, 10, 20, 6), dark)
		draw_rect(Rect2(-8, 12, 16, 4), Color("#8a8fa8"))
		var tip := Vector2(8, -6) if on else Vector2(-8, -6)
		# 손잡이: 픽셀 계단으로 기울임
		for i in 5:
			var f := i / 4.0
			var p := Vector2(0, 10).lerp(tip, f)
			draw_rect(Rect2(p.x - 2, p.y - 2, 4, 4), dark)
		draw_rect(Rect2(tip.x - 4, tip.y - 4, 8, 8), dark)
		draw_rect(Rect2(tip.x - 3, tip.y - 3, 6, 6), col if on else col.darkened(0.45))
	else:
		draw_rect(Rect2(-16, 12, 32, 4), dark)
		var h := 2.0 if on else 6.0
		draw_rect(Rect2(-12, 12 - h, 24, h), dark)
		draw_rect(Rect2(-11, 13 - h, 22, h - 1), col if on else col.darkened(0.25))
		draw_rect(Rect2(-11, 13 - h, 22, 1), col.lightened(0.4))
