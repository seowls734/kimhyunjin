class_name Menu
extends Control
## 메인 메뉴, 로컬/온라인 로비, 스테이지 선택, 조작법.

const LOCAL_OPTIONS := ["none", "kb1", "kb2", "pad0", "pad1", "pad2", "pad3", "ai"]
const DARK := Color("#1d1b2a")

var main: Node
var current := ""
var status_label: Label
var backdrop: Backdrop
var mansion: TextureRect
var mansion_tween: Tween
var content: Control
var selected_chapter := 0
var stage_panel: VBoxContainer
var chapter_cards: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop = Backdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	mansion = TextureRect.new()
	mansion.texture = preload("res://art/mansion.svg")
	mansion.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mansion.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mansion.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	mansion.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mansion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mansion.modulate.a = 0.0
	add_child(mansion)
	content = Control.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	selected_chapter = int(Chapters.get_pref("last_chapter", 0))
	Net.lobby_changed.connect(func():
		if current == "online_lobby":
			show_online_lobby())
	Net.connected_ok.connect(func():
		if current == "join":
			show_online_lobby())
	Net.connection_failed.connect(func():
		if current == "join" or current == "online_lobby":
			show_join("접속에 실패했어요. IP/포트와 방화벽을 확인해 주세요"))
	Net.rejected.connect(func(reason: String):
		Net.close()
		show_join(reason))


func hide_all() -> void:
	current = ""
	visible = false
	_clear()


func _clear() -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	chapter_cards.clear()


# ------------------------------------------------------------ 공용 위젯

func _begin(screen: String, palette_ch: int = 0) -> void:
	current = screen
	visible = true
	_clear()
	backdrop.set_palette(palette_ch)
	# 메인 화면에서만 저택 그림을 배경으로 띄움
	if mansion_tween:
		mansion_tween.kill()
	mansion_tween = create_tween()
	mansion_tween.tween_property(mansion, "modulate:a", 1.0 if screen == "main" else 0.0, 0.35)


func _label(text: String, size: int = 20, col: Color = Color.WHITE, outline: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if outline:
		l.add_theme_color_override("font_outline_color", DARK)
		l.add_theme_constant_override("outline_size", maxi(6, size / 4))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(parent: Control, text: String, cb: Callable, size := Vector2(0, 58), col := Color("#4c46a0")) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", 22)
	_style_button(b, col)
	b.pressed.connect(cb)
	b.pressed.connect(func(): main.play_sfx("cmd"))
	b.mouse_entered.connect(func(): b.grab_focus())
	parent.add_child(b)
	return b


func _style_button(b: Button, col: Color) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = col
	n.border_color = DARK
	n.set_border_width_all(4)
	n.border_width_bottom = 10
	n.set_content_margin_all(10)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = col.lightened(0.18)
	var f := h.duplicate() as StyleBoxFlat
	f.border_color = Color("#ffd23f")
	var p := n.duplicate() as StyleBoxFlat
	p.bg_color = Color("#ff8f3a")
	p.border_width_bottom = 4
	p.border_width_top = 10
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = col.darkened(0.45)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", f)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", DARK)
	b.add_theme_constant_override("outline_size", 6)


func _panel_style(col := Color(0.11, 0.1, 0.17, 0.88)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = DARK
	s.set_border_width_all(4)
	s.border_width_bottom = 10
	s.set_content_margin_all(24)
	return s


## 화면 가운데 패널
func _center_panel(title: String, width: float) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	if title != "":
		var t := _label(title, 40, Color("#ffd23f"), true)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(t)
	return box


func _focus_first(node: Node) -> void:
	for c in node.get_children():
		if c is Button:
			(c as Button).call_deferred("grab_focus")
			return
		if c.get_child_count() > 0:
			var found := false
			for cc in c.find_children("*", "Button", true, false):
				(cc as Button).call_deferred("grab_focus")
				found = true
				break
			if found:
				return


# ------------------------------------------------------------ 메인

func show_main(msg: String = "") -> void:
	_begin("main", 0)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	content.add_child(v)
	var logo := Logo.new()
	logo.custom_minimum_size = Vector2(0, 230)
	v.add_child(logo)
	if msg != "":
		var m := _label(msg, 22, Color("#ffb08a"), true)
		m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	var cc := CenterContainer.new()
	cc.add_child(col)
	v.add_child(cc)
	_button(col, "▶  로컬 플레이", show_local_lobby, Vector2(460, 66), Color("#e0563f"))
	_button(col, "온라인 방 만들기", show_host, Vector2(460, 58), Color("#2f86d6"))
	_button(col, "온라인 방 참가", func(): show_join(""), Vector2(460, 58), Color("#2f86d6"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var b1 := _button(row, "조작법", show_controls, Vector2(224, 52), Color("#4c46a0"))
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b2 := _button(row, "종료", func(): get_tree().quit(), Vector2(224, 52), Color("#4c46a0"))
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var foot := _label("F11 전체화면  ·  1~4명 협동  ·  15챕터 75스테이지", 16, Color(1, 1, 1, 0.8), true)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -40
	foot.offset_bottom = -12
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(foot)
	_focus_first(col)


# ------------------------------------------------------------ 로비 (플레이어 카드)

func show_local_lobby() -> void:
	if Net.mode != "local":
		Net.close()
	_begin("local_lobby", 1)
	_lobby_layout("누구랑 할까?", "플레이어마다 조작 장치를 골라요. 빈 자리는 AI 친구로 채울 수 있어요.", false)


func show_online_lobby() -> void:
	if Net.mode == "local":
		show_main()
		return
	_begin("online_lobby", 4)
	var info := ""
	if Net.mode == "host":
		var ips: Array = []
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
				ips.append(a)
		info = "친구에게 알려줄 주소:  %s   포트 %d\n빈 자리는 AI 친구로 채울 수 있어요." % [", ".join(ips), Chapters.get_pref("port", Net.DEFAULT_PORT)]
	else:
		info = "호스트가 스테이지를 고르길 기다리는 중... (WASD/방향키/게임패드 아무거나로 조작)"
	_lobby_layout("온라인 로비", info, true)


func _lobby_layout(title: String, info: String, online: bool) -> void:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 40
	v.offset_right = -40
	v.offset_top = 30
	v.offset_bottom = -30
	v.add_theme_constant_override("separation", 18)
	content.add_child(v)
	var t := _label(title, 46, Color("#ffd23f"), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var i := _label(info, 20, Color.WHITE, true)
	i.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(i)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 20)
	v.add_child(cards)
	for idx in Net.MAX_SLOTS:
		cards.add_child(_player_card(idx, online))
	status_label = _label("", 20, Color("#ffb08a"), true)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(status_label)
	var spacer2 := Control.new()
	spacer2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer2)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 16)
	v.add_child(btns)
	if online:
		_button(btns, "방 나가기", func():
			Net.close()
			show_main(), Vector2(220, 60), Color("#4c46a0"))
	else:
		_button(btns, "← 뒤로", func(): show_main(), Vector2(220, 60), Color("#4c46a0"))
	if Net.mode != "client":
		var go := _button(btns, "스테이지 선택  →", func():
			if _check_slots():
				show_chapters(""), Vector2(320, 60), Color("#e0563f"))
		go.call_deferred("grab_focus")


func _player_card(i: int, online: bool) -> Control:
	var s: Dictionary = Net.slots[i]
	var panel := PanelContainer.new()
	var active: bool = s.kind != "none"
	var st := _panel_style(Color(0.11, 0.1, 0.17, 0.9) if active else Color(0.11, 0.1, 0.17, 0.55))
	st.border_color = Player.COLORS[i].darkened(0.3) if active else DARK
	panel.add_theme_stylebox_override("panel", st)
	panel.custom_minimum_size = Vector2(250, 330)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var tag := _label("%dP" % (i + 1), 34, Player.COLORS[i], true)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tag)
	var pv := CharPreview.new()
	pv.slot = i
	pv.kind = s.kind
	pv.custom_minimum_size = Vector2(0, 150)
	box.add_child(pv)
	var editable: bool = Net.mode != "client" and s.kind != "remote"
	if editable:
		var ob := OptionButton.new()
		ob.custom_minimum_size = Vector2(0, 50)
		ob.add_theme_font_size_override("font_size", 18)
		for opt in LOCAL_OPTIONS:
			var text: String = "비어 있음" if opt == "none" else ("AI 친구" if opt == "ai" else Inputs.DEVICE_NAMES[opt])
			ob.add_item(text)
		var cur := "none"
		if s.kind == "ai":
			cur = "ai"
		elif s.kind == "local":
			cur = s.device
		ob.select(LOCAL_OPTIONS.find(cur))
		ob.item_selected.connect(func(sel: int):
			var opt: String = LOCAL_OPTIONS[sel]
			if opt == "none":
				Net.slots[i] = {"kind": "none", "device": "", "peer": 0}
			elif opt == "ai":
				Net.slots[i] = {"kind": "ai", "device": "", "peer": 0}
			else:
				Net.slots[i] = {"kind": "local", "device": opt, "peer": 1}
			if online:
				Net.broadcast_lobby()
			else:
				show_local_lobby())
		box.add_child(ob)
	else:
		var l := _label(Net.slot_label(i), 20, Color.WHITE)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	return panel


func _check_slots() -> bool:
	var humans := 0
	var total := 0
	var used := {}
	for s in Net.slots:
		if s.kind == "none":
			continue
		total += 1
		if s.kind != "ai":
			humans += 1
		if s.kind == "local":
			if used.has(s.device):
				status_label.text = "같은 조작 장치를 두 사람이 쓸 수 없어요"
				return false
			used[s.device] = true
	if humans < 1:
		status_label.text = "사람이 최소 1명은 있어야 해요"
		return false
	if total < 2:
		status_label.text = "함께 하는 게임이에요! 최소 2명이 필요해요 (AI 친구 추가 가능)"
		return false
	return true


# ------------------------------------------------------------ 온라인 접속 화면

func show_host() -> void:
	_begin("host", 4)
	var box := _center_panel("온라인 방 만들기", 620)
	box.add_child(_label("같은 와이파이라면 바로 접속돼요. 인터넷 너머라면 공유기 UDP 포트 포워딩이나 Tailscale 같은 가상 LAN이 필요해요.", 18, Color("#c6c6ff")))
	box.add_child(_label("포트", 20))
	var port := LineEdit.new()
	port.text = str(Chapters.get_pref("port", Net.DEFAULT_PORT))
	port.custom_minimum_size = Vector2(0, 48)
	port.add_theme_font_size_override("font_size", 22)
	box.add_child(port)
	status_label = _label("", 18, Color("#ffb08a"))
	box.add_child(status_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var back := _button(row, "← 뒤로", func(): show_main(), Vector2(0, 58))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ok := _button(row, "방 만들기", func():
		var p := int(port.text)
		if p <= 0 or p > 65535:
			status_label.text = "포트 번호가 올바르지 않아요"
			return
		var err: Error = Net.host(p)
		if err != OK:
			status_label.text = "방을 만들 수 없어요 (오류 %d). 다른 포트를 써 보세요" % err
			return
		Chapters.set_pref("port", p)
		show_online_lobby(), Vector2(0, 58), Color("#e0563f"))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.call_deferred("grab_focus")


func show_join(msg: String) -> void:
	_begin("join", 4)
	var box := _center_panel("온라인 방 참가", 620)
	box.add_child(_label("호스트 IP", 20))
	var ip := LineEdit.new()
	ip.text = Chapters.get_pref("ip", "127.0.0.1")
	ip.custom_minimum_size = Vector2(0, 48)
	ip.add_theme_font_size_override("font_size", 22)
	box.add_child(ip)
	box.add_child(_label("포트", 20))
	var port := LineEdit.new()
	port.text = str(Chapters.get_pref("port", Net.DEFAULT_PORT))
	port.custom_minimum_size = Vector2(0, 48)
	port.add_theme_font_size_override("font_size", 22)
	box.add_child(port)
	status_label = _label(msg, 18, Color("#ffb08a"))
	box.add_child(status_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var back := _button(row, "← 뒤로", func():
		Net.close()
		show_main(), Vector2(0, 58))
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ok := _button(row, "접속", func():
		var err: Error = Net.join(ip.text.strip_edges(), int(port.text))
		if err != OK:
			status_label.text = "접속을 시작할 수 없어요 (오류 %d)" % err
			return
		Chapters.set_pref("ip", ip.text.strip_edges())
		Chapters.set_pref("port", int(port.text))
		status_label.add_theme_color_override("font_color", Color("#c6c6ff"))
		status_label.text = "접속 중...", Vector2(0, 58), Color("#e0563f"))
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ok.call_deferred("grab_focus")


# ------------------------------------------------------------ 스테이지 선택

func show_chapters(msg: String) -> void:
	_begin("chapters", selected_chapter)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 28
	root.offset_right = -28
	root.offset_top = 20
	root.offset_bottom = -20
	root.add_theme_constant_override("separation", 14)
	content.add_child(root)

	# 상단 바
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	root.add_child(head)
	_button(head, "← 뒤로", func():
		if Net.mode == "host":
			show_online_lobby()
		else:
			show_local_lobby(), Vector2(160, 52))
	var t := _label("스테이지 선택", 40, Color("#ffd23f"), true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(t)
	var total := 0
	for ch in Chapters.COUNT:
		total += Chapters.cleared_count(ch)
	var prog := _label("★ %d / %d" % [total, Chapters.COUNT * Chapters.STAGES], 26, Color("#ffd23f"), true)
	prog.custom_minimum_size = Vector2(160, 0)
	prog.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(prog)
	if msg != "":
		var m := _label(msg, 24, Color("#9bffb0"), true)
		m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		root.add_child(m)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	root.add_child(body)

	# 왼쪽: 챕터 카드 5x3
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	body.add_child(grid)
	for ch in Chapters.COUNT:
		var card := _chapter_card(ch)
		grid.add_child(card)
		chapter_cards.append(card)

	# 오른쪽: 선택한 챕터의 스테이지 목록
	var side := PanelContainer.new()
	side.add_theme_stylebox_override("panel", _panel_style())
	side.custom_minimum_size = Vector2(420, 0)
	body.add_child(side)
	stage_panel = VBoxContainer.new()
	stage_panel.add_theme_constant_override("separation", 10)
	side.add_child(stage_panel)
	_select_chapter(selected_chapter, false)
	(chapter_cards[selected_chapter] as Button).call_deferred("grab_focus")


func _chapter_card(ch: int) -> Button:
	var data := Chapters.chapter(ch)
	var pal := Chapters.palette(ch)
	var b := Button.new()
	b.custom_minimum_size = Vector2(150, 140)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var n := StyleBoxFlat.new()
	n.bg_color = pal[2]
	n.border_color = DARK
	n.set_border_width_all(4)
	n.border_width_bottom = 10
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = pal[2].lightened(0.15)
	var f := h.duplicate() as StyleBoxFlat
	f.border_color = Color("#ffd23f")
	f.set_border_width_all(6)
	f.border_width_bottom = 12
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("focus", f)
	b.add_theme_stylebox_override("pressed", f)
	var art := ChapterArt.new()
	art.chapter = ch
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(art)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 10
	v.offset_top = 6
	v.offset_right = -8
	v.offset_bottom = -10
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	b.add_child(v)
	v.add_child(_label("%d" % (ch + 1), 34, Color.WHITE, true))
	var name_l := _label(data.get("title", "?"), 19, Color.WHITE, true)
	name_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_l.clip_text = true
	v.add_child(name_l)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sp)
	var cleared := Chapters.cleared_count(ch)
	var stars := ""
	for i in Chapters.STAGES:
		stars += "★" if i < cleared else "☆"
	var star_l := _label(stars, 18, Color("#ffd23f") if cleared > 0 else Color(1, 1, 1, 0.75), true)
	v.add_child(star_l)
	b.pressed.connect(func(): _select_chapter(ch, true))
	b.focus_entered.connect(func(): _select_chapter(ch, false))
	return b


func _select_chapter(ch: int, focus_stage: bool) -> void:
	if stage_panel == null:
		return
	selected_chapter = ch
	Chapters.set_pref("last_chapter", ch)
	backdrop.set_palette(ch)
	for c in stage_panel.get_children():
		stage_panel.remove_child(c)
		c.queue_free()
	var data := Chapters.chapter(ch)
	var pal := Chapters.palette(ch)
	var t := _label("챕터 %d" % (ch + 1), 20, pal[3].lightened(0.3), true)
	stage_panel.add_child(t)
	stage_panel.add_child(_label(data.get("title", "?"), 36, Color.WHITE, true))
	var d := _label(data.get("desc", ""), 18, Color(1, 1, 1, 0.8))
	d.custom_minimum_size = Vector2(360, 0)
	stage_panel.add_child(d)
	var tags := _chapter_tags(ch)
	if tags != "":
		stage_panel.add_child(_label(tags, 16, Color("#9bffb0")))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	stage_panel.add_child(sp)
	var stages: Array = data.get("stages", [])
	var first: Button = null
	for st in Chapters.STAGES:
		var cleared := Chapters.is_cleared(ch, st)
		var sname: String = (Chapters.stage(ch, st) as Dictionary).get("name", "") if st < stages.size() else "준비 중"
		var label := "%s  %d-%d   %s" % ["★" if cleared else "▶", ch + 1, st + 1, sname]
		var col: Color = pal[2] if st < stages.size() else Color("#555566")
		var b := _button(stage_panel, label, func(): main.start_game(ch, st), Vector2(380, 60), col)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = st >= stages.size()
		if cleared:
			b.add_theme_color_override("font_color", Color("#ffe27a"))
		if first == null and not b.disabled:
			first = b
	if focus_stage and first:
		first.grab_focus()
	for i in chapter_cards.size():
		var card := chapter_cards[i] as Button
		card.modulate = Color.WHITE if i == ch else Color(0.82, 0.82, 0.9)


func _chapter_tags(ch: int) -> String:
	var s := Chapters.chapter(ch).get("settings", {}) as Dictionary
	var tags: Array = []
	if s.get("gravity", 1.0) != 1.0:
		tags.append("저중력")
	if s.get("dark", false):
		tags.append("어둠")
	if s.get("tether", 0) > 0:
		tags.append("밧줄로 연결")
	return "· " + " · ".join(tags) if not tags.is_empty() else ""


# ------------------------------------------------------------ 조작법

func show_controls() -> void:
	_begin("controls", 2)
	var box := _center_panel("조작법", 900)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	var rows := [
		["", "이동", "점프", "문·레버", "AI 명령", "감정"],
		["1P 키보드", "A  D", "W / Space", "S", "E", "T"],
		["2P 키보드", "←  →", "↑", "↓", "/", "."],
		["게임패드", "스틱·십자키", "A", "B / ↓", "X / Y", "LB / RB"],
	]
	for r in rows.size():
		for c in rows[r].size():
			var col: Color = Color("#ffd23f") if r == 0 or c == 0 else Color.WHITE
			if r > 0 and c == 0:
				col = Player.COLORS[r - 1] if r <= 2 else Color("#9bffb0")
			grid.add_child(_label(rows[r][c], 22, col, true))
	box.add_child(_label("R 다시하기  ·  Esc 메뉴  ·  F11 전체화면", 20, Color("#c6c6ff")))
	var tips := """• 친구 머리 위에 올라탈 수 있어요. 아래 친구가 움직이면 같이 실려 가요.
• 상자 위 칸 수 = 같은 방향으로 함께 밀어야 하는 사람 수.
• 열쇠를 든 사람이 문에 닿으면 문이 열려요. 모두 문에 들어가면 클리어!
• AI 친구는 리더를 따라다니고, 리더 뒤에서 같이 밀고, 리더가 머리에 올라오면 가만히 있어 줘요.
  AI 명령 키로 '멈춤'(발판 누르기·디딤돌) ↔ '따라와'를 바꿔요."""
	box.add_child(_label(tips, 19))
	var b := _button(box, "← 뒤로", func(): show_main(), Vector2(0, 56))
	b.call_deferred("grab_focus")


# ================================================================ 장식용 컨트롤

## 전체 화면 배경: 하늘, 시차 언덕, 구름, 걸어가는 네 친구
class Backdrop extends Control:
	var t := 0.0
	var pal: Array = []
	var target: Array = []

	func _ready() -> void:
		set_palette(0)

	func set_palette(ch: int) -> void:
		target = Chapters.palette(ch)
		if pal.is_empty():
			pal = target.duplicate()

	func _process(delta: float) -> void:
		t += delta
		for i in pal.size():
			pal[i] = (pal[i] as Color).lerp(target[i], minf(1.0, delta * 4.0))
		queue_redraw()

	func _draw() -> void:
		var s := size
		var top: Color = pal[0]
		var bottom: Color = pal[1]
		var bands := 16
		for i in bands:
			draw_rect(Rect2(0, s.y * i / bands, s.x, s.y / bands + 1), top.lerp(bottom, float(i) / (bands - 1)))
		var night: bool = top.get_luminance() < 0.3
		var px := 8.0
		# 별 / 구름
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 14:
			var cy := rng.randf_range(30, s.y * 0.45)
			var speed := rng.randf_range(8, 22)
			var cx := fposmod(rng.randf_range(0, s.x) + t * speed, s.x + 300) - 150
			if night:
				var tw := 0.5 + 0.5 * sin(t * 2.0 + i)
				draw_rect(Rect2(snappedf(cx, 4), snappedf(cy, 4), 4, 4), Color(1, 1, 0.85, 0.4 + 0.6 * tw))
			else:
				var w := rng.randi_range(4, 9) * px * 2
				var c := Color(1, 1, 1, 0.75)
				cx = snappedf(cx, px)
				cy = snappedf(cy, px)
				draw_rect(Rect2(cx, cy, w, px * 2), c)
				draw_rect(Rect2(cx + px * 2, cy - px * 2, w - px * 5, px * 2), c)
				draw_rect(Rect2(cx - px * 2, cy + px * 2, w + px * 4, px), c)
		# 언덕 3겹 (뒤로 갈수록 연하고 느리게)
		var ground_y := s.y - 72.0
		var hill_col: Color = pal[3]
		for layer in 3:
			var f := 1.0 - layer * 0.3
			var col := hill_col.lerp(top, 0.25 + layer * 0.22).darkened(0.05 * (2 - layer))
			var amp := 60.0 + layer * 40.0
			var base_y := ground_y - 10.0 - layer * 50.0
			var scroll := t * 18.0 * f
			var x := 0.0
			while x < s.x:
				var hgt := amp * (0.5 + 0.5 * sin((x + scroll) * 0.006 * (1.0 + layer * 0.4) + layer * 2.0))
				var y := snappedf(base_y - hgt, px)
				draw_rect(Rect2(x, y, px * 2, ground_y - y + 2), col)
				x += px * 2
		# 땅
		var tile: Color = pal[2]
		draw_rect(Rect2(0, ground_y, s.x, s.y - ground_y), tile)
		draw_rect(Rect2(0, ground_y, s.x, 12), hill_col)
		draw_rect(Rect2(0, ground_y + 12, s.x, 4), hill_col.darkened(0.3))
		var off := fposmod(t * 60.0, 64.0)
		var gx := -off
		while gx < s.x:
			draw_rect(Rect2(gx + 12, ground_y + 30, 8, 8), tile.darkened(0.15))
			draw_rect(Rect2(gx + 44, ground_y + 48, 8, 8), tile.lightened(0.08))
			gx += 64.0
		# 함께 걷는 친구들: 가끔 2P가 1P 위로 올라탐
		var walk_x := fposmod(t * 90.0, s.x + 400.0) - 200.0
		for i in 4:
			var x := walk_x - i * 44.0
			var hop := absf(sin(t * 9.0 + i * 1.3)) * 10.0
			var y := ground_y - 34 - hop
			var tt := t + i
			CharArt.draw(self, Vector2(x + 18, y + 34 + 4), 1.35, i, 1, Vector2.ONE, fmod(tt, 3.0) < 0.12, "idle", int(tt * 8.0) % 2)


class Logo extends Control:
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var font: Font = get_theme_default_font()
		var text := "GO TOGETHER"
		var fs := 104
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - w) * 0.5
		for i in text.length():
			var ch := text[i]
			var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var y := 120.0 + roundf(sin(t * 3.0 + i * 0.55) * 2.0) * 4.0
			var col: Color = Player.COLORS[i % 4]
			for o in [Vector2(-5, 0), Vector2(5, 0), Vector2(0, -5), Vector2(0, 5)]:
				draw_string(font, Vector2(x, y) + o, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#1d1b2a"))
			draw_string(font, Vector2(x + 7, y + 9), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("#1d1b2a"))
			draw_string(font, Vector2(x, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			draw_string(font, Vector2(x, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.0))
			x += cw
		var sub := "함께 가자!"
		var sfs := 40
		var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x
		var sx := (size.x - sw) * 0.5
		for o in [Vector2(-4, 0), Vector2(4, 0), Vector2(0, -4), Vector2(0, 4)]:
			draw_string(font, Vector2(sx, 195) + o, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, Color("#1d1b2a"))
		draw_string(font, Vector2(sx, 195), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, Color("#ffd23f"))


## 로비 카드의 캐릭터 미리보기
class CharPreview extends Control:
	var slot := 0
	var kind := "none"
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		var dark := Color("#1d1b2a")
		var c := size * 0.5
		if kind == "none":
			var r := Rect2(c + Vector2(-33, -30), Vector2(66, 80))
			for i in 6:
				draw_rect(Rect2(r.position.x + i * 12, r.position.y, 6, 4), Color(1, 1, 1, 0.3))
				draw_rect(Rect2(r.position.x + i * 12, r.end.y - 4, 6, 4), Color(1, 1, 1, 0.3))
			var font := get_theme_default_font()
			draw_string(font, c + Vector2(-40, 18), "?", HORIZONTAL_ALIGNMENT_CENTER, 80, 48, Color(1, 1, 1, 0.3))
			return
		var hop := absf(sin(t * 4.0 + slot)) * 10.0
		var r := Rect2(c + Vector2(-33, -34 - hop), Vector2(66, 80))
		draw_rect(Rect2(c.x - 30, c.y + 52, 60, 6), Color(0, 0, 0, 0.3))
		var blink := fmod(t + slot, 3.0) < 0.12
		CharArt.draw(self, Vector2(c.x, c.y + 50 - hop), 2.8, slot, 1, Vector2.ONE, blink, "happy" if hop > 7.0 else "idle", -1, Color(0, 0, 0, 0), kind == "ai")
		if kind == "remote":
			for i in 3:
				var a := 1.0 if int(t * 3.0) % 3 >= i else 0.3
				draw_rect(Rect2(c.x + 26 + i * 8, r.position.y - 10 - i * 6, 6, 6 + i * 6), Color(1, 1, 1, a))


## 챕터 카드 아래쪽 미니 그림
class ChapterArt extends Control:
	var chapter := 0

	func _draw() -> void:
		var pal := Chapters.palette(chapter)
		var s := size
		var y := s.y - 34.0
		draw_rect(Rect2(0, 0, s.x, s.y), Color(pal[0], 0.35))
		draw_rect(Rect2(0, y, s.x, s.y - y), (pal[2] as Color).darkened(0.25))
		draw_rect(Rect2(0, y, s.x, 6), pal[3])
		var dark := Color("#1d1b2a")
		var x := s.x - 52.0
		# 챕터별 상징 소품
		match chapter:
			1, 5:
				draw_rect(Rect2(x, y - 26, 26, 26), dark)
				draw_rect(Rect2(x + 3, y - 23, 20, 20), Color("#c98a1b") if chapter == 5 else Color("#9a5b2e"))
			2, 9:
				draw_rect(Rect2(x, y - 10, 30, 10), dark)
				draw_rect(Rect2(x + 3, y - 8, 24, 6), Color("#ff4f8b"))
			3:
				draw_rect(Rect2(x, y - 30, 26, 26), dark)
				draw_rect(Rect2(x + 3, y - 27, 20, 20), Color("#fff3c4"))
				draw_rect(Rect2(x + 12, y - 24, 3, 9), dark)
				draw_rect(Rect2(x + 12, y - 16, 7, 3), dark)
			4:
				draw_rect(Rect2(x - 10, y - 30, 44, 10), dark)
				draw_rect(Rect2(x - 8, y - 28, 40, 6), Color("#6c8cff"))
			6:
				for i in 3:
					draw_rect(Rect2(x - 10 + i * 14, y - 12 + (i % 2) * 4, 12, 12), Color("#c9a46a"))
			7:
				draw_rect(Rect2(x, y - 12, 28, 12), dark)
				draw_rect(Rect2(x + 2, y - 10, 24, 6), Color("#ff4f6d"))
			8:
				draw_rect(Rect2(x - 10, y - 8, 40, 8), Color("#9fdcff"))
			10:
				draw_rect(Rect2(x - 4, y - 30, 14, 30), Color(Player.TEAM_COLORS[0], 0.7))
				draw_rect(Rect2(x + 16, y - 30, 14, 30), Color(Player.TEAM_COLORS[1], 0.7))
			11:
				draw_rect(Rect2(x + 4, 12, 22, 22), Color("#fff6c8"))
				draw_rect(Rect2(x + 14, 12, 12, 12), Color(pal[0]))
			12:
				draw_line(Vector2(x - 20, y - 14), Vector2(x + 24, y - 14), Color("#7a5c3e"), 3)
			13:
				draw_rect(Rect2(0, 0, s.x, s.y), Color(0, 0, 0, 0.35))
				draw_circle(Vector2(x + 12, y - 16), 16, Color(1, 0.9, 0.6, 0.35))
			14:
				draw_rect(Rect2(0, y + 10, s.x, s.y - y - 10), Color("#ff6a1f"))
				for i in int(s.x / 12):
					draw_rect(Rect2(i * 12, y + 6 + (i % 2) * 3, 12, 5), Color("#ffb52e"))
			_:
				draw_rect(Rect2(x, y - 20, 20, 8), dark)
				draw_rect(Rect2(x + 2, y - 18, 16, 4), Color("#ffd23f"))
		# 작은 친구 둘
		for i in 2:
			var px := 12.0 + i * 24.0
			var py := y - 22.0 - (20.0 if i == 1 and chapter == 0 else 0.0)
			draw_rect(Rect2(px - 2, py - 2, 20, 24), dark)
			draw_rect(Rect2(px, py, 16, 20), Player.COLORS[i])
			draw_rect(Rect2(px + 8, py + 6, 3, 5), Color.WHITE)
