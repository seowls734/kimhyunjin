extends Node
## 루트: 메뉴 ↔ 게임 전환, 공용 폰트/테마, 효과음.

var font: Font
var theme: Theme
var world: World = null
var menu: Menu
var ui_layer: CanvasLayer
var sfx_streams := {}
var sfx_players: Array = []
var sfx_index := 0


func _ready() -> void:
	Inputs.setup()
	RenderingServer.set_default_clear_color(Color("#1d1b2a"))
	_build_theme()
	_build_sfx()
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)
	menu = Menu.new()
	menu.main = self
	menu.theme = theme
	ui_layer.add_child(menu)
	menu.show_main()
	Net.level_requested.connect(_on_level_requested)
	Net.server_disconnected.connect(func(): back_to_menu("호스트와 연결이 끊어졌어요"))
	Net.event_received.connect(_on_net_event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _build_theme() -> void:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Malgun Gothic", "맑은 고딕", "Apple SD Gothic Neo", "Noto Sans CJK KR", "Noto Sans KR", "NanumGothic", "sans-serif"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.font_weight = 700
	font = f
	theme = Theme.new()
	theme.default_font = f
	theme.default_font_size = 20
	var dark := Color("#1d1b2a")
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color("#3d3a5c")
	btn.border_color = dark
	btn.set_border_width_all(3)
	btn.set_content_margin_all(8)
	var btn_h := btn.duplicate() as StyleBoxFlat
	btn_h.bg_color = Color("#5b56a0")
	var btn_p := btn.duplicate() as StyleBoxFlat
	btn_p.bg_color = Color("#ff8f3a")
	var btn_f := btn.duplicate() as StyleBoxFlat
	btn_f.bg_color = Color("#5b56a0")
	btn_f.border_color = Color("#ffd23f")
	var btn_d := btn.duplicate() as StyleBoxFlat
	btn_d.bg_color = Color("#2a2840")
	for t in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", t, btn)
		theme.set_stylebox("hover", t, btn_h)
		theme.set_stylebox("pressed", t, btn_p)
		theme.set_stylebox("focus", t, btn_f)
		theme.set_stylebox("disabled", t, btn_d)
		theme.set_color("font_color", t, Color.WHITE)
		theme.set_color("font_hover_color", t, Color.WHITE)
		theme.set_color("font_disabled_color", t, Color(1, 1, 1, 0.4))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#262338")
	panel.border_color = dark
	panel.set_border_width_all(4)
	panel.set_content_margin_all(24)
	panel.shadow_color = Color(0, 0, 0, 0.4)
	panel.shadow_offset = Vector2(6, 6)
	theme.set_stylebox("panel", "PanelContainer", panel)
	var le := StyleBoxFlat.new()
	le.bg_color = Color("#14121f")
	le.border_color = Color("#5b56a0")
	le.set_border_width_all(2)
	le.set_content_margin_all(8)
	theme.set_stylebox("normal", "LineEdit", le)
	theme.set_stylebox("focus", "LineEdit", le)
	theme.set_color("font_color", "Label", Color.WHITE)


# ------------------------------------------------------------ 화면 전환

func start_game(ch: int, st: int) -> void:
	if not Net.is_authority():
		return
	Net.game_running = true
	Net.broadcast_lobby()
	_ensure_world()
	world.goto_stage(ch, st)


func _on_level_requested(ch: int, st: int) -> void:
	if Net.mode != "client":
		return
	_ensure_world()
	world.load_stage(ch, st)


func _ensure_world() -> void:
	menu.hide_all()
	if world == null:
		world = World.new()
		world.main = self
		add_child(world)


func _free_world() -> void:
	get_tree().paused = false
	if world:
		remove_child(world)
		world.queue_free()
		world = null


func back_to_select(msg: String) -> void:
	_free_world()
	menu.show_chapters(msg)


func back_to_lobby() -> void:
	_free_world()
	if Net.mode == "host":
		Net.game_running = false
		Net.broadcast_lobby()
		Net.send_event("lobby")
	menu.show_online_lobby()


func back_to_menu(msg: String) -> void:
	_free_world()
	Net.close()
	menu.show_main(msg)


func _on_net_event(ev_name: String, _args: Array) -> void:
	if ev_name == "lobby" and Net.mode == "client":
		_free_world()
		menu.show_online_lobby()


# ------------------------------------------------------------ 효과음 (칩튠 합성)

func _build_sfx() -> void:
	sfx_streams = {
		"jump": _tone([[520, 0.05], [780, 0.06]], 0.25),
		"key": _tone([[880, 0.07], [1320, 0.12]], 0.3),
		"door": _tone([[660, 0.06], [990, 0.06], [1320, 0.1]], 0.25),
		"unlock": _tone([[523, 0.08], [659, 0.08], [784, 0.08], [1046, 0.16]], 0.3),
		"fail": _tone([[440, 0.1], [330, 0.1], [220, 0.22]], 0.3),
		"clear": _tone([[523, 0.1], [659, 0.1], [784, 0.1], [1046, 0.1], [784, 0.08], [1046, 0.3]], 0.3),
		"plate": _tone([[300, 0.04], [200, 0.04]], 0.25),
		"gate": _tone([[180, 0.08], [240, 0.08]], 0.2),
		"lever": _tone([[700, 0.03], [400, 0.05]], 0.25),
		"spring": _tone([[300, 0.04], [500, 0.04], [800, 0.05], [1200, 0.07]], 0.25),
		"crumble": _noise(0.25, 0.25),
		"cmd": _tone([[990, 0.05], [660, 0.05]], 0.2),
		"emote": _tone([[784, 0.05], [988, 0.05], [1175, 0.08]], 0.2),
	}
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		sfx_players.append(p)


func play_sfx(sfx_name: String) -> void:
	if not sfx_streams.has(sfx_name):
		return
	var p: AudioStreamPlayer = sfx_players[sfx_index]
	sfx_index = (sfx_index + 1) % sfx_players.size()
	p.stream = sfx_streams[sfx_name]
	p.play()


func _tone(notes: Array, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	for n in notes:
		var freq: float = n[0]
		var dur: float = n[1]
		var count := int(rate * dur)
		for i in count:
			var t := float(i) / rate
			var env := 1.0 - float(i) / count * 0.7
			var v := (1.0 if fmod(t * freq, 1.0) < 0.5 else -1.0) * vol * env
			var s := int(clampf(v, -1.0, 1.0) * 32767.0)
			data.append(s & 0xFF)
			data.append((s >> 8) & 0xFF)
	return _wav(data, rate)


func _noise(dur: float, vol: float) -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	var count := int(rate * dur)
	var rng := RandomNumberGenerator.new()
	var hold := 0.0
	for i in count:
		if i % 6 == 0:
			hold = rng.randf_range(-1.0, 1.0)
		var v := hold * vol * (1.0 - float(i) / count)
		var s := int(v * 32767.0)
		data.append(s & 0xFF)
		data.append((s >> 8) & 0xFF)
	return _wav(data, rate)


func _wav(data: PackedByteArray, rate: int) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
