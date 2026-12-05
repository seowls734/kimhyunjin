class_name Inputs
extends RefCounted
## 입력 장치 정의 및 읽기.
## 장치: "kb1"(WASD), "kb2"(방향키), "pad0".."pad3"(게임패드), "any"(온라인 참가자: 전부 합침)

const DEVICES := ["kb1", "kb2", "pad0", "pad1", "pad2", "pad3"]
const DEVICE_NAMES := {
	"kb1": "키보드 WASD",
	"kb2": "키보드 방향키",
	"pad0": "게임패드 1",
	"pad1": "게임패드 2",
	"pad2": "게임패드 3",
	"pad3": "게임패드 4",
}
const ACTIONS := ["left", "right", "jump", "down", "cmd", "emote"]


static func setup() -> void:
	_keys("kb1_left", [KEY_A])
	_keys("kb1_right", [KEY_D])
	_keys("kb1_jump", [KEY_W, KEY_SPACE])
	_keys("kb1_down", [KEY_S])
	_keys("kb1_cmd", [KEY_E])
	_keys("kb1_emote", [KEY_T])
	_keys("kb2_left", [KEY_LEFT])
	_keys("kb2_right", [KEY_RIGHT])
	_keys("kb2_jump", [KEY_UP])
	_keys("kb2_down", [KEY_DOWN])
	_keys("kb2_cmd", [KEY_SLASH, KEY_KP_0])
	_keys("kb2_emote", [KEY_PERIOD, KEY_KP_ENTER])
	_keys("restart", [KEY_R])
	_keys("pause", [KEY_ESCAPE])
	for d in 4:
		var p := "pad%d_" % d
		_pad_button(p + "left", d, JOY_BUTTON_DPAD_LEFT)
		_pad_axis(p + "left", d, JOY_AXIS_LEFT_X, -1.0)
		_pad_button(p + "right", d, JOY_BUTTON_DPAD_RIGHT)
		_pad_axis(p + "right", d, JOY_AXIS_LEFT_X, 1.0)
		_pad_button(p + "jump", d, JOY_BUTTON_A)
		_pad_button(p + "down", d, JOY_BUTTON_DPAD_DOWN)
		_pad_button(p + "down", d, JOY_BUTTON_B)
		_pad_axis(p + "down", d, JOY_AXIS_LEFT_Y, 1.0)
		_pad_button(p + "cmd", d, JOY_BUTTON_Y)
		_pad_button(p + "cmd", d, JOY_BUTTON_X)
		_pad_button(p + "emote", d, JOY_BUTTON_LEFT_SHOULDER)
		_pad_button(p + "emote", d, JOY_BUTTON_RIGHT_SHOULDER)
		_pad_button("pause", d, JOY_BUTTON_START)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.45)


static func _keys(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


static func _pad_button(action: String, device: int, button: int) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = button
	InputMap.action_add_event(action, ev)


static func _pad_axis(action: String, device: int, axis: int, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


static func empty() -> Dictionary:
	return {"dir": 0, "jump_held": false, "jump": false, "down": false, "cmd": false, "emote": false}


## 물리 프레임에서 호출할 것 (just_pressed 판정이 물리 프레임 기준)
static func read(device: String) -> Dictionary:
	var devs: Array = DEVICES if device == "any" else [device]
	var out := empty()
	var d := 0
	for dev in devs:
		var p: String = dev + "_"
		d += int(Input.is_action_pressed(p + "right")) - int(Input.is_action_pressed(p + "left"))
		out.jump_held = out.jump_held or Input.is_action_pressed(p + "jump")
		out.jump = out.jump or Input.is_action_just_pressed(p + "jump")
		out.down = out.down or Input.is_action_just_pressed(p + "down")
		out.cmd = out.cmd or Input.is_action_just_pressed(p + "cmd")
		out.emote = out.emote or Input.is_action_just_pressed(p + "emote")
	out.dir = clampi(d, -1, 1)
	return out
