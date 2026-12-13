extends Node
## Input actions for Return Policy, defined in code so the whole binding table
## lives in one readable place. Tracks the active device and returns the right
## button label for prompts.

const DEADZONE := 0.2
const ACTION_DEADZONE := {
	"move_forward": 0.08, "move_back": 0.08, "move_left": 0.08, "move_right": 0.08,
	"look_left": 0.05, "look_right": 0.05, "look_up": 0.05, "look_down": 0.05,
	"attack": 0.4, "heavy": 0.4, "lock_on": 0.4,
}
const STICK_DEADZONE := 0.14
const LOOK_EXPONENT := 1.8
const LOOK_BOOST := 1.6
const LOOK_BOOST_DELAY := 0.22
const LOOK_PITCH_SCALE := 0.6

# action -> [keys..., mouse buttons as "mb:N", joypad buttons as "jb:N",
#            joypad axes as "ja:AXIS:SIGN"]
const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP, "ja:1:-1"],
	"move_back": [KEY_S, KEY_DOWN, "ja:1:1"],
	"move_left": [KEY_A, KEY_LEFT, "ja:0:-1"],
	"move_right": [KEY_D, KEY_RIGHT, "ja:0:1"],
	"look_left": ["ja:2:-1"],
	"look_right": ["ja:2:1"],
	"look_up": ["ja:3:-1"],
	"look_down": ["ja:3:1"],
	"jump": [KEY_SPACE, "jb:0"],
	"dash": [KEY_SHIFT, "jb:1"],
	"attack": ["mb:1", KEY_J, "jb:2"],
	"heavy": ["mb:2", KEY_K, "jb:3"],
	"guard": [KEY_Q, "jb:9"],
	"lock_on": [KEY_L, "mb:3", "jb:8"],
	"ascend": [KEY_E, "jb:7"],
	"interact": [KEY_F, "jb:2"],
	"miracle_1": [KEY_1, "jb:11"],
	"miracle_2": [KEY_2, "jb:12"],
	"miracle_3": [KEY_3, "jb:13"],
	"miracle_4": [KEY_4, "jb:14"],
	"heal": [KEY_R, "jb:10"],
	"journal": [KEY_TAB, "jb:4"],
	"menu": [KEY_ESCAPE, "jb:6"],
	# JOY_BUTTON_MISC1 (Xbox Share) and JOY_BUTTON_TOUCHPAD (PlayStation) are free.
	"map": [KEY_M, "jb:15", "jb:20"],
	"advance": [KEY_SPACE, KEY_ENTER, "mb:1", "jb:0"],
	"dev_boss": [KEY_F2],
	"dev_grant": [KEY_F3],
}

const LABELS := {
	"keyboard": {
		"move": "WASD", "look": "Mouse", "jump": "Space", "dash": "Shift",
		"attack": "LMB", "heavy": "RMB (hold)", "guard": "Q", "lock_on": "L / MMB", "ascend": "E",
		"interact": "F", "heal": "R", "journal": "Tab", "map": "M", "advance": "Space",
		"miracle_1": "1", "miracle_2": "2", "miracle_3": "3", "miracle_4": "4",
	},
	"xbox": {
		"move": "L-Stick", "look": "R-Stick", "jump": "A", "dash": "B",
		"attack": "X", "heavy": "Y (hold)", "guard": "LB", "lock_on": "R3", "ascend": "L3",
		"interact": "X", "heal": "RB", "journal": "View", "map": "Share", "advance": "A",
		"miracle_1": "D-Up", "miracle_2": "D-Down", "miracle_3": "D-Left", "miracle_4": "D-Right",
	},
	"playstation": {
		"move": "L-Stick", "look": "R-Stick", "jump": "✕", "dash": "○",
		"attack": "□", "heavy": "△ (hold)", "guard": "L1", "lock_on": "R3", "ascend": "L3",
		"interact": "□", "heal": "R1", "journal": "Create", "map": "Touchpad", "advance": "✕",
		"miracle_1": "D-Up", "miracle_2": "D-Down", "miracle_3": "D-Left", "miracle_4": "D-Right",
	},
}

var mode := "keyboard"
var family := "xbox"
var mouse_sensitivity := 0.0024
var stick_sensitivity := 2.6
var invert_y := false

var _look_time := 0.0
var _look_held := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	for action in BINDINGS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, float(ACTION_DEADZONE.get(action, DEADZONE)))
		for b in BINDINGS[action]:
			InputMap.action_add_event(action, _event(b))
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var j := InputEventJoypadButton.new()
		j.button_index = int(pair[1])
		if not InputMap.action_has_event(pair[0], j):
			InputMap.action_add_event(pair[0], j)


func _event(b: Variant) -> InputEvent:
	if b is int:
		var k := InputEventKey.new()
		k.keycode = int(b)
		k.physical_keycode = int(b)
		return k
	var parts: PackedStringArray = String(b).split(":")
	match parts[0]:
		"mb":
			var m := InputEventMouseButton.new()
			m.button_index = int(parts[1])
			return m
		"jb":
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(parts[1])
			return jb
		"ja":
			var ja := InputEventJoypadMotion.new()
			ja.axis = int(parts[1])
			ja.axis_value = float(parts[2])
			return ja
	return InputEventKey.new()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if mode != "gamepad":
			mode = "gamepad"
			if event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) < 0.5:
				return
			family = "playstation" if _is_playstation() else "xbox"
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion:
		mode = "keyboard"


func _is_playstation() -> bool:
	var name := ""
	if not Input.get_connected_joypads().is_empty():
		name = Input.get_joy_name(Input.get_connected_joypads()[0]).to_lower()
	return name.contains("playstation") or name.contains("dualsense") or name.contains("dualshock")


func pressed(action: String) -> bool:
	if Input.is_action_pressed(action):
		return true
	for b in BINDINGS.get(action, []):
		if b is int:
			if Input.is_physical_key_pressed(int(b)) or Input.is_key_pressed(int(b)):
				return true
		elif String(b).begins_with("mb:"):
			if Input.is_mouse_button_pressed(int(String(b).get_slice(":", 1))):
				return true
	return false


func move_vector() -> Vector2:
	var x := Input.get_axis("move_left", "move_right")
	var y := Input.get_axis("move_forward", "move_back")
	if pressed("move_right"):
		x = maxf(x, 1.0)
	if pressed("move_left"):
		x = minf(x, -1.0)
	if pressed("move_back"):
		y = maxf(y, 1.0)
	if pressed("move_forward"):
		y = minf(y, -1.0)
	var v := Vector2(x, y)
	if v.length() > 1.0:
		v = v.normalized()
	return v


func stick_look(delta: float) -> Vector2:
	if mode != "gamepad":
		return Vector2.ZERO
	var raw := Vector2(
		Input.get_axis("look_left", "look_right"),
		Input.get_axis("look_up", "look_down"))
	var mag := raw.length()
	if mag < STICK_DEADZONE:
		_look_time = 0.0
		_look_held = false
		return Vector2.ZERO
	var t := (mag - STICK_DEADZONE) / (1.0 - STICK_DEADZONE)
	t = pow(clampf(t, 0.0, 1.0), LOOK_EXPONENT)
	if mag > 0.82:
		_look_held = true
		_look_time += delta
	else:
		_look_time = 0.0
		_look_held = false
	var boost := LOOK_BOOST if _look_held and _look_time > LOOK_BOOST_DELAY else 1.0
	var out := raw.normalized() * t * stick_sensitivity * delta * boost
	out.y *= LOOK_PITCH_SCALE
	if invert_y:
		out.y = -out.y
	return out


func is_looking() -> bool:
	if mode != "gamepad":
		return false
	return Vector2(Input.get_axis("look_left", "look_right"),
		Input.get_axis("look_up", "look_down")).length() > 0.35


func label(action: String) -> String:
	var table: Dictionary = LABELS.get(mode if mode == "keyboard" else family, LABELS["keyboard"])
	return String(table.get(action, ""))
