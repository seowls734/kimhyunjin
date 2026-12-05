class_name Mover
extends AnimatableBody2D
## 이동 발판. '=' 가로, '|' 세로. 칸 윗부분 12px 두께, 가로로 이어진 칸 수만큼 넓음.

const SPEED := 60.0
const THICK := 12.0

var world: Node
var vertical := false
var width_tiles := 1
var dir := 1.0
var size := Vector2.ZERO
var net_target := Vector2.ZERO


## pos = 첫 칸의 좌상단 좌표
func setup(p_world: Node, top_left: Vector2, tiles: int, p_vertical: bool) -> void:
	world = p_world
	vertical = p_vertical
	width_tiles = tiles
	size = Vector2(tiles * 32, THICK)
	position = top_left + size * 0.5
	dir = -1.0 if vertical else 1.0  # 세로는 위로 먼저
	collision_layer = 1
	collision_mask = 0
	sync_to_physics = true
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	cs.shape = rs
	add_child(cs)
	z_index = 1


func rect_at(center: Vector2) -> Rect2:
	return Rect2(center - size * 0.5, size)


func _physics_process(delta: float) -> void:
	if not world.authority:
		position = position.lerp(net_target, minf(1.0, 22.0 * delta)) if position.distance_to(net_target) < 80 else net_target
		return
	var step := Vector2(0, dir * SPEED * delta) if vertical else Vector2(dir * SPEED * delta, 0)
	var next := position + step
	if world.mover_blocked(rect_at(next).grow(-0.5)):
		dir = -dir
		return
	position = next


func net_get() -> Array:
	return [snappedf(position.x, 0.1), snappedf(position.y, 0.1)]


func net_set(a: Array) -> void:
	net_target = Vector2(a[0], a[1])


func _draw() -> void:
	var dark := Color("#1d1b2a")
	var r := Rect2(-size * 0.5, size)
	draw_rect(r, dark)
	var inner := r.grow(-2)
	draw_rect(inner, Color("#6c8cff"))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x, 2)), Color("#b6c6ff"))
	var arrow_col := Color("#dfe6ff")
	var cx := 0.0
	for i in width_tiles:
		cx = r.position.x + 16 + i * 32
		if vertical:
			draw_rect(Rect2(cx - 1, -3, 2, 6), arrow_col)
			draw_rect(Rect2(cx - 3, -3, 6, 2), arrow_col)
		else:
			draw_rect(Rect2(cx - 4, -1, 8, 2), arrow_col)
			draw_rect(Rect2(cx + 2, -3, 2, 6), arrow_col)
