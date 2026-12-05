extends SceneTree
## 스테이지 데이터 검증기
## 실행: godot --headless --path . --script res://tools/validate_levels.gd [-- --chapter=N]

const VALID := "#.1234DKTbBC^!~pqrxyzPQREFG=|+csi<>XYo"
const FLOOR_OK := "#ic<>XYo=|bBCT"
const SETTINGS_KEYS := ["time", "gravity", "dark", "tether", "rising"]

var errors := 0
var warnings := 0


func _init() -> void:
	var only := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chapter="):
			only = int(a.split("=")[1])
	for ch in range(1, 16):
		if only != -1 and ch != only:
			continue
		_check_chapter(ch)
	print("\n결과: 오류 %d개, 경고 %d개" % [errors, warnings])
	quit(1 if errors > 0 else 0)


func _err(where: String, msg: String) -> void:
	errors += 1
	print("[오류] %s: %s" % [where, msg])


func _warn(where: String, msg: String) -> void:
	warnings += 1
	print("[경고] %s: %s" % [where, msg])


func _check_chapter(ch: int) -> void:
	var path := "res://levels/chapter_%02d.gd" % ch
	if not ResourceLoader.exists(path):
		_err(path, "파일 없음")
		return
	var scr: GDScript = load(path)
	if scr == null:
		_err(path, "불러오기 실패 (문법 오류?)")
		return
	var consts := scr.get_script_constant_map()
	if not consts.has("DATA"):
		_err(path, "DATA 상수 없음")
		return
	var data: Dictionary = consts["DATA"]
	if not data.has("title"):
		_err(path, "title 없음")
	if data.has("settings"):
		_check_settings(path, data["settings"])
	var stages: Array = data.get("stages", [])
	if stages.size() != 5:
		_err(path, "스테이지가 5개가 아님 (%d개)" % stages.size())
	for i in stages.size():
		_check_stage("챕터%d-%d" % [ch, i + 1], stages[i])
	print("챕터 %d '%s' 확인 완료" % [ch, data.get("title", "?")])


func _check_settings(where: String, s: Dictionary) -> void:
	for k in s.keys():
		if not k in SETTINGS_KEYS:
			_err(where, "알 수 없는 설정 '%s'" % k)


func _check_stage(where: String, st: Dictionary) -> void:
	if not st.has("name"):
		_err(where, "name 없음")
	if not st.has("hint"):
		_warn(where, "hint 없음")
	if st.has("settings"):
		_check_settings(where, st["settings"])
	var map: Array = st.get("map", [])
	if map.size() < 8:
		_err(where, "맵이 너무 작음 (%d줄)" % map.size())
		return
	var w: int = (map[0] as String).length()
	var counts := {}
	for y in map.size():
		var line: String = map[y]
		if line.length() != w:
			_err(where, "%d번째 줄 길이 %d (첫 줄은 %d)" % [y, line.length(), w])
		for x in line.length():
			var c := line[x]
			if not c in VALID:
				_err(where, "알 수 없는 문자 '%s' (%d,%d)" % [c, x, y])
			counts[c] = counts.get(c, 0) + 1
			var border := y == 0 or y == map.size() - 1 or x == 0 or x == line.length() - 1
			if border and c != "#":
				_err(where, "테두리가 막혀있지 않음 (%d,%d)='%s'" % [x, y, c])
			if c in "D1234":
				var below := "#"
				if y + 1 < map.size() and x < (map[y + 1] as String).length():
					below = (map[y + 1] as String)[x]
				if not below in FLOOR_OK:
					_warn(where, "'%s' (%d,%d) 아래에 바닥이 없음" % [c, x, y])
	if counts.get("D", 0) != 1:
		_err(where, "문(D)은 정확히 1개여야 함 (%d개)" % counts.get("D", 0))
	for c in ["1", "2"]:
		if counts.get(c, 0) != 1:
			_err(where, "시작 위치 '%s'는 정확히 1개 (%d개)" % [c, counts.get(c, 0)])
	for c in ["3", "4", "K", "T"]:
		if counts.get(c, 0) > 1:
			_err(where, "'%s'는 최대 1개" % c)
	var chan_inputs := ["px", "qy", "rz"]
	var chan_gates := ["PE", "QF", "RG"]
	for i in 3:
		var has_gate: bool = counts.get(chan_gates[i][0], 0) + counts.get(chan_gates[i][1], 0) > 0
		var has_input: bool = counts.get(chan_inputs[i][0], 0) + counts.get(chan_inputs[i][1], 0) > 0
		if has_gate and not has_input:
			_err(where, "채널 %d 게이트가 있는데 발판/레버가 없음" % i)
		if has_input and not has_gate:
			_warn(where, "채널 %d 발판/레버가 있는데 게이트가 없음" % i)
	var s: Dictionary = st.get("settings", {})
	if s.get("time", 0) < 0:
		_err(where, "time 음수")
