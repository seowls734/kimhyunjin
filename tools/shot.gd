extends Node
## 화면 캡처 도구: godot --path . res://tools/shot.tscn -- --out=<폴더> [--stages=1-1,5-3]

var main: Node
var out := "user://shots"
var stages: Array = ["1-1", "2-2", "5-3", "8-2", "9-4", "14-1"]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--stages="):
			stages = Array(a.substr(9).split(","))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await _wait(1.0)
	await _shot("01_main")
	main.menu.show_local_lobby()
	await _wait(0.6)
	await _shot("02_lobby")
	main.menu.show_chapters("")
	await _wait(0.8)
	await _shot("03_select")
	for s in stages:
		var parts: PackedStringArray = (s as String).split("-")
		var ch := int(parts[0]) - 1
		var st := int(parts[1]) - 1
		main.start_game(ch, st)
		await _wait(2.2)
		if main.world.players.size() > 1:
			main.world.players[0].show_emote(2)
			main.world.players[1].show_emote(0)
		await _wait(0.3)
		await _shot("stage_%s" % s)
	get_tree().quit()


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out)
	img.save_png(out.path_join(n + ".png"))
	print("saved ", n)
