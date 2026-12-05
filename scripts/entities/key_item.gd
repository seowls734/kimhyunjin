class_name KeyItem
extends Node2D

const RADIUS := 16.0

var world: Node
var carrier: Player = null
var used := false
var t := 0.0
var net_target := Vector2.ZERO


func setup(p_world: Node) -> void:
	world = p_world
	z_index = 5


func _physics_process(delta: float) -> void:
	t += delta
	if not world.authority:
		global_position = global_position.lerp(net_target, minf(1.0, 20.0 * delta))
		queue_redraw()
		return
	if used:
		return
	if carrier == null:
		for p in world.players:
			var pl := p as Player
			if pl.entered:
				continue
			var pr := pl.body_rect()
			var closest := Vector2(clampf(global_position.x, pr.position.x, pr.end.x), clampf(global_position.y, pr.position.y, pr.end.y))
			if closest.distance_to(global_position) <= RADIUS:
				carrier = pl
				world.sfx("key", global_position)
				break
	else:
		var target := carrier.global_position + Vector2(-carrier.facing * 18.0, -22.0)
		global_position = global_position.lerp(target, minf(1.0, 14.0 * delta))
	queue_redraw()


func consume() -> void:
	used = true
	visible = false


func net_get() -> Array:
	return [snappedf(global_position.x, 0.1), snappedf(global_position.y, 0.1), carrier != null, used]


func net_set(a: Array) -> void:
	net_target = Vector2(a[0], a[1])
	used = a[3]
	visible = not used
	carrier = null


func _draw() -> void:
	var bob := 0.0 if (carrier != null) else roundf(sin(t * 3.0) * 2.0) * 2.0
	var o := Vector2(0, bob)
	var dark := Color("#1d1b2a")
	var gold := Color("#ffd23f")
	# 고리
	draw_rect(Rect2(o + Vector2(-12, -8), Vector2(12, 14)), dark)
	draw_rect(Rect2(o + Vector2(-10, -6), Vector2(8, 10)), gold)
	draw_rect(Rect2(o + Vector2(-8, -4), Vector2(4, 6)), dark)
	# 몸통 + 이빨
	draw_rect(Rect2(o + Vector2(-2, -3), Vector2(16, 6)), dark)
	draw_rect(Rect2(o + Vector2(-2, -1), Vector2(14, 2)), gold)
	draw_rect(Rect2(o + Vector2(6, 1), Vector2(4, 6)), dark)
	draw_rect(Rect2(o + Vector2(7, 1), Vector2(2, 4)), gold)
	draw_rect(Rect2(o + Vector2(11, 1), Vector2(3, 5)), dark)
	draw_rect(Rect2(o + Vector2(-9, -5), Vector2(2, 2)), Color.WHITE)
