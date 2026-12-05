class_name CharArt
extends RefCounted
## 캐릭터 그리기 (게임/메뉴 공용). 22x28 크기의 둥근 젤리 몸 + 큰 눈 + 볼터치 + 플레이어별 장식.
## base = 발바닥 가운데 위치, s = 배율

const OUTLINE := Color("#1d1b2a")


## mood: "idle" | "jump" | "happy"   step: -1 정지, 0/1 걷는 발
static func draw(ci: CanvasItem, base: Vector2, s: float, slot: int, facing: int, squash: Vector2,
		blink: bool, mood: String, step: int, team_col: Color = Color(0, 0, 0, 0), bot := false) -> void:
	var col: Color = Player.COLORS[slot % 4]
	ci.draw_set_transform(base, 0.0, squash * s)
	# 몸 (계단식 둥근 모양) — 외곽선 먼저
	_blob(ci, OUTLINE, 2.0)
	_blob(ci, col, 0.0)
	# 아래쪽 음영 + 위쪽 하이라이트
	ci.draw_rect(Rect2(-9, -6, 18, 4), col.darkened(0.22))
	ci.draw_rect(Rect2(-7, -2, 14, 2), col.darkened(0.22))
	ci.draw_rect(Rect2(-6, -26, 6, 2), col.lightened(0.45))
	ci.draw_rect(Rect2(-9, -23, 3, 5), col.lightened(0.3))
	# 배
	ci.draw_rect(Rect2(-5, -11, 10, 5), col.lightened(0.18))
	ci.draw_rect(Rect2(-3, -12, 6, 1), col.lightened(0.18))
	# 팀 머리띠
	if team_col.a > 0.0:
		ci.draw_rect(Rect2(-11, -22, 22, 3), team_col)
		ci.draw_rect(Rect2(-11, -22, 22, 1), team_col.lightened(0.4))
	# 장식
	_accessory(ci, slot, col, bot)
	# 눈
	var ex := float(facing) * 2.0
	for side in [-1, 1]:
		var x: float = ex + side * 5.0
		if blink:
			ci.draw_rect(Rect2(x - 3, -15, 6, 2), OUTLINE)
		elif mood == "happy":
			ci.draw_rect(Rect2(x - 3, -16, 2, 2), OUTLINE)
			ci.draw_rect(Rect2(x - 1, -18, 2, 2), OUTLINE)
			ci.draw_rect(Rect2(x + 1, -16, 2, 2), OUTLINE)
		else:
			ci.draw_rect(Rect2(x - 3, -19, 6, 8), Color.WHITE)
			ci.draw_rect(Rect2(x - 2, -20, 4, 1), Color.WHITE)
			var px := x - 1.0 + facing * 1.0
			ci.draw_rect(Rect2(px - 1, -16, 3, 4), OUTLINE)
			ci.draw_rect(Rect2(px, -16, 1, 1), Color.WHITE)
	# 볼터치
	ci.draw_rect(Rect2(ex - 10, -10, 4, 2), Color(1.0, 0.45, 0.55, 0.65))
	ci.draw_rect(Rect2(ex + 6, -10, 4, 2), Color(1.0, 0.45, 0.55, 0.65))
	# 입
	var mx := ex
	match mood:
		"jump":
			ci.draw_rect(Rect2(mx - 2, -10, 4, 3), OUTLINE)
			ci.draw_rect(Rect2(mx - 1, -9, 2, 1), Color("#ff7a8a"))
		"happy":
			ci.draw_rect(Rect2(mx - 3, -10, 6, 2), OUTLINE)
			ci.draw_rect(Rect2(mx - 2, -8, 4, 1), OUTLINE)
		_:
			ci.draw_rect(Rect2(mx - 2, -9, 1, 1), OUTLINE)
			ci.draw_rect(Rect2(mx - 1, -8, 2, 1), OUTLINE)
			ci.draw_rect(Rect2(mx + 1, -9, 1, 1), OUTLINE)
	# 발
	var lf := -2.0 if step == 0 else 0.0
	var rf := -2.0 if step == 1 else 0.0
	ci.draw_rect(Rect2(-9, -1 + lf, 7, 3), OUTLINE)
	ci.draw_rect(Rect2(2, -1 + rf, 7, 3), OUTLINE)
	ci.draw_rect(Rect2(-8, -1 + lf, 5, 1), col.darkened(0.45))
	ci.draw_rect(Rect2(3, -1 + rf, 5, 1), col.darkened(0.45))
	ci.draw_set_transform(Vector2.ZERO)


## 계단식으로 모서리를 깎은 몸통 (높이 28, 폭 22, 바닥 y=0)
static func _blob(ci: CanvasItem, c: Color, g: float) -> void:
	ci.draw_rect(Rect2(-7 - g, -28 - g, 14 + g * 2, 2), c)
	ci.draw_rect(Rect2(-9 - g, -26 - g, 18 + g * 2, 2), c)
	ci.draw_rect(Rect2(-10 - g, -24 - g, 20 + g * 2, 2), c)
	ci.draw_rect(Rect2(-11 - g, -22, 22 + g * 2, 18), c)
	ci.draw_rect(Rect2(-10 - g, -4, 20 + g * 2, 2 + g), c)
	ci.draw_rect(Rect2(-8 - g, -2, 16 + g * 2, 2 + g), c)


static func _accessory(ci: CanvasItem, slot: int, col: Color, bot: bool) -> void:
	if bot:
		# AI: 안테나 + 깜빡이는 전구
		ci.draw_rect(Rect2(-1, -34, 2, 6), OUTLINE)
		ci.draw_rect(Rect2(-3, -38, 6, 5), OUTLINE)
		var on := int(Time.get_ticks_msec() / 400) % 2 == 0
		ci.draw_rect(Rect2(-2, -37, 4, 3), Color("#9bffb0") if on else Color("#3fae66"))
		return
	match slot % 4:
		0:  # 새싹
			ci.draw_rect(Rect2(-1, -33, 2, 5), Color("#2f8f3a"))
			ci.draw_rect(Rect2(-6, -36, 5, 3), Color("#2f8f3a"))
			ci.draw_rect(Rect2(-5, -35, 4, 2), Color("#7ed36a"))
			ci.draw_rect(Rect2(1, -38, 5, 3), Color("#2f8f3a"))
			ci.draw_rect(Rect2(1, -37, 4, 2), Color("#7ed36a"))
		1:  # 모자 챙
			ci.draw_rect(Rect2(-8, -31, 16, 4), OUTLINE)
			ci.draw_rect(Rect2(-7, -30, 14, 3), Color("#1f5fb8"))
			ci.draw_rect(Rect2(2, -28, 10, 2), OUTLINE)
			ci.draw_rect(Rect2(-2, -33, 4, 2), Color("#ffd23f"))
		2:  # 귀
			for sx in [-1, 1]:
				ci.draw_rect(Rect2(sx * 7 - 3, -32, 6, 5), OUTLINE)
				ci.draw_rect(Rect2(sx * 7 - 2, -31, 4, 4), col)
				ci.draw_rect(Rect2(sx * 7 - 1, -30, 2, 2), Color("#ff9ab0"))
		3:  # 리본
			ci.draw_rect(Rect2(2, -32, 12, 6), OUTLINE)
			ci.draw_rect(Rect2(3, -31, 4, 4), Color("#ff5d8f"))
			ci.draw_rect(Rect2(9, -31, 4, 4), Color("#ff5d8f"))
			ci.draw_rect(Rect2(7, -30, 2, 2), Color("#ffd0e0"))
