class_name Chapters
extends RefCounted
## 챕터 데이터 불러오기 + 진행도 저장.

const COUNT := 15
const STAGES := 5
const SAVE_PATH := "user://save.cfg"

## 챕터별 색: [하늘 위, 하늘 아래, 블록, 블록 윗면]
const PALETTES := [
	["#a8dcff", "#e4f5ff", "#5b6b8c", "#7ed36a"],
	["#ffd89c", "#fff1d6", "#8a5a3c", "#e8b860"],
	["#ffc2e2", "#fff0f8", "#6a4c93", "#ff8fc7"],
	["#d9ccff", "#f3efff", "#4a4e69", "#ffb703"],
	["#bfe9ff", "#f2fbff", "#5e7ce2", "#ffffff"],
	["#f4d39a", "#fff3dc", "#6b4f2a", "#ffcf56"],
	["#e3cfb8", "#f7efe4", "#7d6b5d", "#b5a48b"],
	["#c8f7c2", "#f0fff0", "#3f8f5a", "#a2ff86"],
	["#cdeeff", "#f4fbff", "#5a7fa8", "#e2f7ff"],
	["#d8d8d8", "#f2f2f2", "#555b6e", "#f4a259"],
	["#ffd9d9", "#e3e3ff", "#4b4b6b", "#c6c6ff"],
	["#14173a", "#2b2f5e", "#7a7f9a", "#c9cde6"],
	["#efe2c8", "#fbf6ea", "#7a5c3e", "#9bc66a"],
	["#151530", "#262650", "#3a3f5c", "#5c6590"],
	["#ffb894", "#ffe6d6", "#4a2c2a", "#ff7a3d"],
]

static var _cache := {}
## 테스트 중에는 진행도를 저장하지 않음
static var no_save := false


static func chapter(ch: int) -> Dictionary:
	if _cache.has(ch):
		return _cache[ch]
	var path := "res://levels/chapter_%02d.gd" % (ch + 1)
	var data := {}
	if ResourceLoader.exists(path):
		var scr: GDScript = load(path)
		if scr != null:
			var consts := scr.get_script_constant_map()
			if consts.has("DATA"):
				data = consts["DATA"]
	if data.is_empty():
		data = {"title": "준비 중", "desc": "", "settings": {}, "stages": []}
	_cache[ch] = data
	return data


static func stage(ch: int, st: int) -> Dictionary:
	var stages: Array = chapter(ch).get("stages", [])
	if st < stages.size():
		return stages[st]
	return {
		"name": "준비 중인 스테이지",
		"hint": "이 스테이지는 아직 만들어지지 않았어요",
		"map": [
			"####################",
			"#..................#",
			"#..................#",
			"#..................#",
			"#..................#",
			"#..................#",
			"#..................#",
			"#..12...........D..#",
			"####################",
		],
	}


static func settings_for(ch: int, st: int) -> Dictionary:
	var s: Dictionary = (chapter(ch).get("settings", {}) as Dictionary).duplicate()
	s.merge(stage(ch, st).get("settings", {}), true)
	return s


static func palette(ch: int) -> Array:
	var p: Array = PALETTES[ch % PALETTES.size()]
	return [Color(p[0]), Color(p[1]), Color(p[2]), Color(p[3])]


# ------------------------------------------------------------ 진행도

static func _cfg() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	return cfg


static func is_cleared(ch: int, st: int) -> bool:
	return _cfg().get_value("clear", "%d_%d" % [ch, st], false)


static func mark_cleared(ch: int, st: int) -> void:
	if no_save or ch >= COUNT:
		return
	var cfg := _cfg()
	cfg.set_value("clear", "%d_%d" % [ch, st], true)
	cfg.save(SAVE_PATH)


static func cleared_count(ch: int) -> int:
	var cfg := _cfg()
	var n := 0
	for st in STAGES:
		if cfg.get_value("clear", "%d_%d" % [ch, st], false):
			n += 1
	return n


static func get_pref(key: String, default: Variant) -> Variant:
	return _cfg().get_value("pref", key, default)


static func set_pref(key: String, value: Variant) -> void:
	var cfg := _cfg()
	cfg.set_value("pref", key, value)
	cfg.save(SAVE_PATH)
