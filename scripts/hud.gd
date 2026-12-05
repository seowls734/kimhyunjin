class_name Hud
extends CanvasLayer
## 게임 중 화면 UI: 스테이지 이름, 타이머, 힌트, 메시지, 일시정지 메뉴.

var world: World
var paused := false

var root: Control
var stage_label: Label
var timer_label: Label
var help_label: Label
var hint_panel: PanelContainer
var hint_label: Label
var center_box: VBoxContainer
var center_title: Label
var center_sub: Label
var toast_label: Label
var toast_t := 0.0
var center_t := 0.0
var intro_t := 0.0
var pause_panel: CenterContainer
var pause_dim: ColorRect
var pause_box: VBoxContainer
var fade: ColorRect


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = world.main.theme
	add_child(root)

	# 상단 바: [스테이지 이름] [타이머] [도움말]
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 18
	top.offset_right = -18
	top.offset_top = 10
	top.offset_bottom = 90
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	stage_label = _label(24, Color.WHITE)
	stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_label.size_flags_stretch_ratio = 1.0
	top.add_child(stage_label)
	timer_label = _label(44, Color.WHITE)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.custom_minimum_size = Vector2(160, 0)
	top.add_child(timer_label)
	help_label = _label(16, Color(1, 1, 1, 0.9))
	help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(help_label)

	# 하단 힌트
	var bottom := CenterContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -80
	bottom.offset_bottom = -14
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	hint_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.1, 0.17, 0.8)
	sb.border_color = Color("#1d1b2a")
	sb.set_border_width_all(3)
	sb.border_width_bottom = 6
	sb.set_content_margin_all(10)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	hint_panel.add_theme_stylebox_override("panel", sb)
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_label = _label(20, Color.WHITE)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_panel.add_child(hint_label)
	bottom.add_child(hint_panel)

	toast_label = _label(26, Color("#ffe27a"))
	toast_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	toast_label.offset_top = 96
	toast_label.offset_bottom = 140
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)

	center_box = VBoxContainer.new()
	center_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_title = _label(72, Color.WHITE)
	center_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_sub = _label(26, Color.WHITE)
	center_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_box.add_child(center_title)
	center_box.add_child(center_sub)
	root.add_child(center_box)

	pause_dim = ColorRect.new()
	pause_dim.color = Color(0.05, 0.04, 0.1, 0.6)
	pause_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(pause_dim)
	pause_panel = CenterContainer.new()
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pp := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color("#262338")
	ps.border_color = Color("#1d1b2a")
	ps.set_border_width_all(4)
	ps.border_width_bottom = 10
	ps.set_content_margin_all(28)
	pp.add_theme_stylebox_override("panel", ps)
	pause_panel.add_child(pp)
	pause_box = VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 12)
	pp.add_child(pause_box)
	root.add_child(pause_panel)
	pause_panel.visible = false
	pause_dim.visible = false

	fade = ColorRect.new()
	fade.color = Color("#1d1b2a")
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color("#1d1b2a"))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func on_stage_loaded() -> void:
	var data := Chapters.stage(world.chapter, world.stage)
	var ch_title: String = Chapters.chapter(world.chapter).get("title", "")
	stage_label.text = "%d-%d  %s\n%s" % [world.chapter + 1, world.stage + 1, data.get("name", ""), ch_title]
	hint_label.text = data.get("hint", "")
	hint_panel.visible = hint_label.text != ""
	var help := "이동·점프  |  ↓/S: 문·레버  |  T: 감정 표현"
	if not world.bots.is_empty() or _has_bots():
		help += "  |  E 또는 / : AI 멈춤/따라와"
	if world.authority:
		help += "\nR 다시하기  |  Esc 메뉴"
	else:
		help += "\nEsc 메뉴"
	help_label.text = help
	timer_label.visible = world.time_limit > 0.0
	center_title.text = "%d-%d" % [world.chapter + 1, world.stage + 1]
	center_title.add_theme_color_override("font_color", Color.WHITE)
	center_sub.text = data.get("name", "")
	center_box.modulate.a = 1.0
	center_t = 1.4
	fade.color.a = 1.0
	intro_t = 1.4
	toast_t = 0.0
	toast_label.text = ""


func _has_bots() -> bool:
	for p in world.players:
		if (p as Player).is_bot:
			return true
	return false


func show_center(title: String, col: Color, sub: String) -> void:
	center_title.text = title
	center_title.add_theme_color_override("font_color", col)
	center_sub.text = sub
	center_box.modulate.a = 1.0
	center_t = 99.0
	intro_t = 0.0


func toast(text: String) -> void:
	toast_label.text = text
	toast_t = 2.5
	toast_label.modulate.a = 1.0


func _process(delta: float) -> void:
	if world == null:
		return
	if Input.is_action_just_pressed("pause"):
		toggle_pause()
	if world.time_limit > 0.0:
		var t := maxf(0.0, world.time_left)
		timer_label.text = "%d" % ceili(t)
		timer_label.add_theme_color_override("font_color", Color("#ff5d5d") if t <= 10.0 else Color.WHITE)
	if center_t < 50.0:
		center_t -= delta
		center_box.modulate.a = clampf(center_t / 0.4, 0.0, 1.0)
	if toast_t > 0.0:
		toast_t -= delta
		toast_label.modulate.a = clampf(toast_t / 0.4, 0.0, 1.0)
	if fade.color.a > 0.0:
		fade.color.a = maxf(0.0, fade.color.a - delta * 3.0)


# ------------------------------------------------------------ 일시정지 메뉴

func toggle_pause() -> void:
	if paused:
		_close_pause()
	else:
		_open_pause()


func _open_pause() -> void:
	paused = true
	for c in pause_box.get_children():
		pause_box.remove_child(c)
		c.queue_free()
	var title := _label(32, Color.WHITE)
	title.text = "일시정지" if Net.mode == "local" else "메뉴"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_box.add_child(title)
	_btn("계속하기", _close_pause)
	if world.authority:
		_btn("다시하기", func(): _close_pause(); world.restart())
		_btn("스테이지 선택", func(): _close_pause(); world.main.back_to_select(""))
	if Net.mode == "host":
		_btn("로비로 돌아가기", func(): _close_pause(); world.main.back_to_lobby())
	_btn("메인 메뉴로" if Net.mode == "local" else "방 나가기", func(): _close_pause(); world.main.back_to_menu(""))
	pause_panel.visible = true
	pause_dim.visible = true
	if Net.mode == "local":
		get_tree().paused = true
	(pause_box.get_child(1) as Button).call_deferred("grab_focus")


func _btn(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 48)
	b.pressed.connect(cb)
	pause_box.add_child(b)


func _close_pause() -> void:
	paused = false
	pause_panel.visible = false
	pause_dim.visible = false
	get_tree().paused = false
