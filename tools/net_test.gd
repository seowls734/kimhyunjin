extends Node
## 온라인 테스트: 호스트와 참가자를 각각 실행
##   godot --headless --path . res://tools/net_test.tscn -- --role=host
##   godot --headless --path . res://tools/net_test.tscn -- --role=client

const PORT := 7799
var main: Node
var role := "host"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.split("=")[1]
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	if role == "host":
		await _host()
	else:
		await _client()
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _host() -> void:
	print("[host] err=", Net.host(PORT))
	Net.slots[2] = {"kind": "ai", "device": "", "peer": 0}
	for i in 100:
		await _wait(0.1)
		if Net.slots[1].kind == "remote":
			break
	print("[host] slots=", Net.slots)
	Chapters._cache[90] = {"title": "net", "settings": {}, "stages": [{"name": "n", "hint": "", "map": [
		"##############################",
		"#............................#",
		"#............................#",
		"#............................#",
		"#.12..........K.........D....#",
		"##############################",
	]}]}
	main.start_game(90, 0)
	await _wait(3.0)
	var w: World = main.world
	for p in w.players:
		print("[host] P%d pos=%s bot=%s" % [p.slot + 1, p.global_position, p.is_bot])
	print("[host] key carrier=", w.key_item.carrier.slot + 1 if w.key_item.carrier else 0, " door locked=", w.door.locked)
	await _wait(1.0)


func _client() -> void:
	await _wait(0.5)
	print("[client] err=", Net.join("127.0.0.1", PORT))
	for i in 100:
		await _wait(0.1)
		if main.world != null:
			break
	var w: World = main.world
	print("[client] world loaded=", w != null, " my slot mine? ", Net.is_mine(1))
	if w == null:
		return
	w.test_inputs = {1: {"dir": 1, "jump": false, "jump_held": false, "down": false, "cmd": false}}
	await _wait(2.5)
	for p in w.players:
		print("[client] P%d pos=%s" % [p.slot + 1, p.global_position])
	print("[client] key used=", w.key_item.used, " door locked=", w.door.locked)
