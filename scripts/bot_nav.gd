class_name BotNav
extends RefCounted
## AI용 칸 단위 길찾기.
## "설 수 있는 칸"(아래가 단단하고 자신은 비어 있는 칸)을 노드로 보고,
## 걷기 / 점프로 오르기 / 구멍 건너뛰기 / 뛰어내리기 를 간선으로 BFS 한다.
## 상자 윗면과 "가만히 서 있는 사람 머리 위"도 설 수 있는 칸으로 친다.

const T := 32.0
const MAX_NODES := 6000

var world: Node
var jump_cells := 2      # 점프로 오를 수 있는 칸 수
var gap_cells := 3       # 건너뛸 수 있는 구멍 폭
var crate_cells := {}
var support := {}        # 사람 머리 위 칸 -> 그 사람
var me: Player


func _init(p_world: Node, p_me: Player) -> void:
	world = p_world
	me = p_me


func refresh() -> void:
	var g: float = world.gravity_scale
	jump_cells = 2 if g >= 0.8 else 4
	gap_cells = 3 if g >= 0.8 else 6
	crate_cells.clear()
	for c in world.crates:
		var cr := c as Crate
		if cr.gone:
			continue
		var r := cr.body_rect()
		# 상자가 칸에 걸쳐 있으면 겹치는 칸 모두 막힌 것으로
		for x in range(floori((r.position.x + 2) / T), floori((r.end.x - 2) / T) + 1):
			crate_cells[Vector2i(x, floori((r.position.y + r.size.y * 0.5) / T))] = cr
	support.clear()
	for p in world.players:
		var pl := p as Player
		if pl == me or pl.entered or pl.is_bot or not pl.is_on_floor():
			continue
		if absf(pl.get_real_velocity().x) > 20.0:
			continue
		var head := cell_of_feet(pl.global_position) + Vector2i(0, -1)
		if not solid(head):
			support[head] = pl


static func cell_of_feet(pos: Vector2) -> Vector2i:
	# 발끝보다 6px 위 기준: 바닥 위면 그 칸, 친구 머리(28px)나 상자 위면 한 칸 위로 잡힘
	return Vector2i(floori(pos.x / T), floori((pos.y + Player.SIZE.y * 0.5 - 6.0) / T))


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < world.map_w and c.y < world.map_h


func solid(c: Vector2i) -> bool:
	if not in_bounds(c):
		return true
	if world.solid_cell(c):
		var ch: String = world.cell_char(c)
		# 팀 벽: 내 팀이 통과할 수 있으면 막힌 게 아님
		if ch == "X" and me.team == 0:
			return false
		if ch == "Y" and me.team == 1:
			return false
		return true
	return crate_cells.has(c)


func danger(c: Vector2i) -> bool:
	return world.hazard_cell(c)


func standable(c: Vector2i) -> bool:
	if not in_bounds(c) or solid(c) or danger(c):
		return false
	if support.has(c):
		return true
	var below := c + Vector2i(0, 1)
	if danger(below):
		return false
	if solid(below):
		return true
	# 한쪽 발판(o)은 위에 설 수 있음 (solid_cell 에 포함됨)
	return false


func neighbors(n: Vector2i) -> Array:
	var out: Array = []
	for d in [-1, 1]:
		var w := n + Vector2i(d, 0)
		var walk_ok := standable(w)
		if walk_ok:
			out.append([w, 2])
		elif not solid(w) and not danger(w):
			# 뛰어내리기
			for k in range(1, 12):
				var c := w + Vector2i(0, k)
				if not in_bounds(c) or danger(c) or solid(c):
					break
				if standable(c):
					out.append([c, 2 + k])
					break
		# 점프: 실제 점프 궤적(높이·체공시간·속도)으로 닿는 칸 전부
		# (오르기, 구멍/가시 건너뛰기, 건너뛰면서 오르기·내려가기)
		for dx in range(1, gap_cells + 3):
			for dy in range(-jump_cells, 4):
				if dx == 1 and dy >= 0:
					continue  # 걷기/뛰어내리기로 충분
				if walk_ok and dy >= 0:
					continue  # 걸어갈 수 있으면 굳이 점프로 건너지 않음
				var t := n + Vector2i(d * dx, dy)
				if not standable(t):
					continue
				if _arc_ok(n, t, d, dx, dy):
					out.append([t, 4 + dx * 2 + maxi(0, -dy) * 2])
	return out


## n 에서 t 로 점프해서 갈 수 있는지 (물리 수치로 계산)
func _arc_ok(n: Vector2i, t: Vector2i, d: int, dx: int, dy: int) -> bool:
	var g: float = Player.GRAVITY * world.gravity_scale
	var v := Player.JUMP_V
	var rise := -dy * T  # 올라가야 하는 높이 (내려가면 음수)
	# 머리 위 공간 확인
	for k in range(1, maxi(1, -dy) + 1):
		if solid(n + Vector2i(0, -k)):
			return false
	# 그 높이에 내려앉는 시각 → 그동안 갈 수 있는 수평 거리
	var disc := v * v - 2.0 * g * (rise + 6.0)
	if disc < 0.0:
		return false
	var t_land := (v + sqrt(disc)) / g
	var reach := Player.SPEED * t_land * 0.95
	var need := (dx - 1) * T + 2.0
	if need > reach:
		return false
	# 사이 칸들이 궤적을 막지 않는지 (높은 쪽 높이 기준 두 줄)
	var top := mini(n.y, t.y)
	for i in range(1, dx):
		var x := n.x + d * i
		if solid(Vector2i(x, top)) or solid(Vector2i(x, top - 1)):
			return false
	return true


## 시작 칸에서 목표 칸들 중 하나까지의 경로 (칸 배열). 없으면 []
func find_path(start: Vector2i, goals: Dictionary) -> Array:
	if goals.has(start):
		return [start]
	# 비용이 작은 정수라서 버킷 큐 다익스트라 (걷기 2, 낙하 2+, 점프 6+, 사람 머리 +8)
	var dist := {start: 0}
	var prev := {start: start}
	var buckets: Array = [[start]]
	var cost := 0
	var visited := 0
	while cost < buckets.size() and visited < MAX_NODES:
		var bucket: Array = buckets[cost]
		while not bucket.is_empty():
			var n: Vector2i = bucket.pop_back()
			if dist[n] != cost:
				continue
			visited += 1
			if goals.has(n):
				var path: Array = [n]
				var cur: Vector2i = n
				while cur != start:
					cur = prev[cur]
					path.push_front(cur)
				return path
			for e in neighbors(n):
				var m: Vector2i = e[0]
				var nc: int = cost + int(e[1]) + (8 if support.has(m) else 0)
				if dist.has(m) and dist[m] <= nc:
					continue
				dist[m] = nc
				prev[m] = n
				while buckets.size() <= nc:
					buckets.append([])
				(buckets[nc] as Array).append(m)
		cost += 1
	return []


## 위치 근처에서 설 수 있는 칸들 (목표용)
func goals_near(pos: Vector2, radius: int = 2) -> Dictionary:
	var c := cell_of_feet(pos)
	var out := {}
	if standable(c):
		out[c] = true
		return out
	for r in range(1, radius + 1):
		for dy in range(-r, r + 2):
			for dx in range(-r, r + 1):
				var cc := c + Vector2i(dx, dy)
				if standable(cc):
					out[cc] = true
		if not out.is_empty():
			return out
	return out


## 열쇠를 잡을 수 있는 칸들: 열쇠 아래쪽 (혼자 점프로 닿는 높이)
func goals_for_key(key_pos: Vector2) -> Dictionary:
	var out := {}
	var kc := Vector2i(floori(key_pos.x / T), floori(key_pos.y / T))
	var reach := jump_cells + 1
	for dx in [0, -1, 1]:
		for k in range(0, reach + 1):
			var c := kc + Vector2i(dx, k)
			if standable(c):
				out[c] = true
				break
			if solid(c):
				break
	return out
