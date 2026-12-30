extends Node
## Everything the player can change, kept in user://settings.cfg.
## Read with `Settings.get_v("audio/music")`, write with `Settings.set_v(...)`; `changed(key)` tells who cares.

signal changed(key: String)
signal device_changed(pad: bool)

const Buses := preload("res://audio/audio_buses.gd")
const PATH := "user://settings.cfg"

## key: default value. The settings screen describes each one in plain words.
const DEFAULTS := {
	"video/mode": "borderless", # window, borderless, exclusive
	"video/vsync": true,
	"video/fps_limit": 0, # 0 = no limit
	"video/quality": "high", # low, medium, high
	"video/render_scale": 1.0,
	"video/brightness": 1.0,
	"audio/master": 0.8,
	"audio/music": 0.6,
	"audio/effects": 0.9,
	"audio/interface": 0.7,
	"audio/mono": false,
	"audio/quiet_in_background": true,
	"play/captions": false,
	"play/hints": true,
	"play/autosave_minutes": 3,
	"play/edge_pan": true,
	"play/tooltips": "normal", # quick, normal, slow
	"access/text_scale": 1.0,
	"access/marks": true, # shapes and symbols as well as colours
	"access/palette": "standard", # standard, blue_yellow, high_contrast
	"access/reduced_flashing": false,
	"access/screen_shake": 1.0,
	"access/reduced_motion": false,
	"control/mouse_speed": 1.0,
	"control/pad_speed": 1.0,
	"control/invert_y": false,
	"control/pad_glyphs": "auto", # auto, xbox, playstation, switch
	"control/vibration": true,
}

## Actions the player can remap: name, plain words, group, default keys, default pad events.
## Keys: "R", "Ctrl+Z", "mouse:2" (button). Pad: "a", "lb", "ls:left" and so on (see PAD_BUTTONS, PAD_AXES).
const ACTIONS := [
	["go_back", "Go back or cancel", "Everywhere", ["Escape"], ["b"]],
	["menu", "Open the menu", "Everywhere", ["F10"], ["start"]],
	["focus_panels", "Move between the picture and the panels", "Everywhere", ["Tab"], ["select"]],
	["cam_left", "Turn the camera left", "Camera", ["A"], ["rs:left"]],
	["cam_right", "Turn the camera right", "Camera", ["D"], ["rs:right"]],
	["cam_up", "Tilt the camera up", "Camera", ["W"], ["rs:up"]],
	["cam_down", "Tilt the camera down", "Camera", ["S"], ["rs:down"]],
	["zoom_in", "Zoom in", "Camera", ["Equal", "mouse:4"], ["rt"]],
	["zoom_out", "Zoom out", "Camera", ["Minus", "mouse:5"], ["lt"]],
	["cam_reset", "Reset the camera", "Camera", ["Home"], ["r3"]],
	["cur_left", "Cursor left", "Drawing board", ["Left"], ["ls:left", "dpad_left"]],
	["cur_right", "Cursor right", "Drawing board", ["Right"], ["ls:right", "dpad_right"]],
	["cur_up", "Cursor up", "Drawing board", ["Up"], ["ls:up", "dpad_up"]],
	["cur_down", "Cursor down", "Drawing board", ["Down"], ["ls:down", "dpad_down"]],
	["pick", "Pick up or put down", "Drawing board", ["Space"], ["a"]],
	["parts", "Open the parts list", "Drawing board", ["E"], ["x"]],
	["rotate", "Turn the part", "Drawing board", ["R", "mouse:3"], ["y"]],
	["remove", "Remove the part", "Drawing board", ["Delete", "X"], ["l3"]],
	["undo", "Undo", "Drawing board", ["Ctrl+Z"], []],
	["redo", "Redo", "Drawing board", ["Ctrl+Y", "Ctrl+Shift+Z"], []],
	["deck_up", "Deck above", "Drawing board", ["PageUp"], ["rb"]],
	["deck_down", "Deck below", "Drawing board", ["PageDown"], ["lb"]],
	["test_fire", "Test fire", "Drawing board", ["T"], []],
	["pause", "Pause or play", "Battle and map", ["Space"], ["a"]],
	["faster", "Faster", "Battle and map", ["Period"], ["rb"]],
	["slower", "Slower or back", "Battle and map", ["Comma"], ["lb"]],
	["cutaway", "See inside", "Battle and map", ["C"], ["y"]],
	["next_moment", "Next key moment", "Battle and map", ["N"], ["dpad_right"]],
	["prev_moment", "Key moment before", "Battle and map", ["B"], ["dpad_left"]],
	["next_ship", "Next ship or squad", "Battle and map", ["Right"], ["dpad_up"]],
	["prev_ship", "Ship or squad before", "Battle and map", ["Left"], ["dpad_down"]],
	["order", "Give an order", "Battle and map", ["mouse:2"], ["x"]],
	["map_select", "Choose what is under the cursor", "The belt", ["Enter"], ["a"]],
	["map_order", "List of orders", "The belt", ["O"], ["x"]],
	["map_pause", "Pause or go on", "The belt", ["Space"], ["y"]],
	["map_hold", "Hold to speed up time", "The belt", ["F"], ["rb"]],
	["map_faster", "Faster", "The belt", ["Period"], ["lb"]],
	["map_slower", "Slower", "The belt", ["Comma"], []],
	["map_next", "Next squad", "The belt", ["Right"], ["dpad_right"]],
	["map_prev", "Squad before", "The belt", ["Left"], ["dpad_left"]],
	["map_base", "Next base", "The belt", ["B"], ["dpad_up"]],
	["map_news", "Go to the latest news", "The belt", ["N"], ["dpad_down"]],
]
const PAD_BUTTONS := {
	"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y, "lb": JOY_BUTTON_LEFT_SHOULDER, "rb": JOY_BUTTON_RIGHT_SHOULDER,
	"select": JOY_BUTTON_BACK, "start": JOY_BUTTON_START, "l3": JOY_BUTTON_LEFT_STICK, "r3": JOY_BUTTON_RIGHT_STICK,
	"dpad_up": JOY_BUTTON_DPAD_UP, "dpad_down": JOY_BUTTON_DPAD_DOWN, "dpad_left": JOY_BUTTON_DPAD_LEFT, "dpad_right": JOY_BUTTON_DPAD_RIGHT,
}
const PAD_AXES := {
	"ls:left": [JOY_AXIS_LEFT_X, -1.0], "ls:right": [JOY_AXIS_LEFT_X, 1.0], "ls:up": [JOY_AXIS_LEFT_Y, -1.0], "ls:down": [JOY_AXIS_LEFT_Y, 1.0],
	"rs:left": [JOY_AXIS_RIGHT_X, -1.0], "rs:right": [JOY_AXIS_RIGHT_X, 1.0], "rs:up": [JOY_AXIS_RIGHT_Y, -1.0], "rs:down": [JOY_AXIS_RIGHT_Y, 1.0],
	"lt": [JOY_AXIS_TRIGGER_LEFT, 1.0], "rt": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}

## True while the player's last input came from a gamepad.
var pad := false
## Whose gamepad counts: ANY_PAD, a gamepad's number, or NO_PAD. A duel uses it so nobody can press buttons in the other's turn.
var pad_only := ANY_PAD:
	set(v):
		if v != pad_only:
			pad_only = v
			apply_binds()
var values := {}
## action name -> {keys: [String], pad: [String]}
var binds := {}
const ANY_PAD := -1
const NO_PAD := 99
var _save_soon := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	values = DEFAULTS.duplicate()
	if DisplayServer.get_name() != "headless" and DisplayServer.screen_get_size().y <= 800:
		values["access/text_scale"] = 1.15 # small hand-held screens
	reset_binds(false)
	_load()
	for a in ACTIONS:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0], 0.35)
	apply_binds()
	_apply_all.call_deferred()


func get_v(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_v(key: String, v: Variant) -> void:
	if values.get(key) == v:
		return
	values[key] = v
	_apply(key)
	changed.emit(key)
	_queue_save()


func reset_group(group: String) -> void:
	for k: String in DEFAULTS:
		if k.begins_with(group + "/"):
			set_v(k, DEFAULTS[k])


# ---- controls ----

func reset_binds(save := true) -> void:
	for a in ACTIONS:
		binds[a[0]] = {"keys": a[3].duplicate(), "pad": a[4].duplicate()}
	if save:
		apply_binds()
		changed.emit("binds")
		_queue_save()


## Binds `code` as the first key (or pad button) of an action. Returns the plain names of actions in the same
## or an "Everywhere" group that already used it; those lose it, so nothing is ever doubly bound by accident.
func bind(action: String, code: String, for_pad: bool) -> Array[String]:
	var slot := "pad" if for_pad else "keys"
	var group: String = action_info(action)[2]
	var lost: Array[String] = []
	for a in ACTIONS:
		if a[0] != action and (a[2] == group or a[2] == "Everywhere" or group == "Everywhere") and code in binds[a[0]][slot]:
			binds[a[0]][slot].erase(code)
			lost.append(a[1])
	binds[action][slot].erase(code)
	if binds[action][slot].is_empty():
		binds[action][slot].append(code)
	else:
		binds[action][slot][0] = code
	apply_binds()
	changed.emit("binds")
	_queue_save()
	return lost


func action_info(action: String) -> Array:
	for a in ACTIONS:
		if a[0] == action:
			return a
	return [action, action, "", [], []]


func apply_binds() -> void:
	for a in ACTIONS:
		InputMap.action_erase_events(a[0])
		for c: String in binds[a[0]]["keys"] + binds[a[0]]["pad"]:
			var e := _mine(event_from(c))
			if e:
				InputMap.action_add_event(a[0], e)
	# Panels always answer to these, whatever the player remaps, so nobody can lock themselves out.
	for pair in [["ui_accept", ["Enter", "KpEnter", "Space", "a"]], ["ui_cancel", ["Escape", "b"]],
			["ui_left", ["Left", "dpad_left", "ls:left"]], ["ui_right", ["Right", "dpad_right", "ls:right"]],
			["ui_up", ["Up", "dpad_up", "ls:up"]], ["ui_down", ["Down", "dpad_down", "ls:down"]]]:
		InputMap.action_erase_events(pair[0])
		InputMap.action_set_deadzone(pair[0], 0.5)
		for c: String in pair[1]:
			InputMap.action_add_event(pair[0], _mine(event_from(c)))


func _mine(e: InputEvent) -> InputEvent:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		e.device = pad_only
	return e


static func event_from(code: String) -> InputEvent:
	if PAD_BUTTONS.has(code):
		var b := InputEventJoypadButton.new()
		b.button_index = PAD_BUTTONS[code]
		b.device = -1
		return b
	if PAD_AXES.has(code):
		var m := InputEventJoypadMotion.new()
		m.axis = PAD_AXES[code][0]
		m.axis_value = PAD_AXES[code][1]
		m.device = -1
		return m
	if code.begins_with("mouse:"):
		var mb := InputEventMouseButton.new()
		mb.button_index = int(code.substr(6)) as MouseButton
		mb.device = -1
		return mb
	var k := InputEventKey.new()
	for part in code.split("+", false):
		match part:
			"Ctrl": k.ctrl_pressed = true
			"Shift": k.shift_pressed = true
			"Alt": k.alt_pressed = true
			"KpEnter": k.physical_keycode = KEY_KP_ENTER
			_: k.physical_keycode = OS.find_keycode_from_string(part)
	k.device = -1
	return k if k.physical_keycode != KEY_NONE else null


## The code for something the player just pressed, or "" if it cannot be bound.
static func code_from(e: InputEvent) -> String:
	if e is InputEventKey and e.pressed and not e.echo:
		var key: Key = e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode
		if key in [KEY_CTRL, KEY_SHIFT, KEY_ALT, KEY_META]:
			return ""
		var s := ""
		if e.ctrl_pressed: s += "Ctrl+"
		if e.shift_pressed: s += "Shift+"
		if e.alt_pressed: s += "Alt+"
		return s + OS.get_keycode_string(key)
	if e is InputEventMouseButton and e.pressed and e.button_index != MOUSE_BUTTON_LEFT:
		return "mouse:%d" % e.button_index
	if e is InputEventJoypadButton and e.pressed:
		var found: Variant = PAD_BUTTONS.find_key(e.button_index)
		return found if found else ""
	if e is InputEventJoypadMotion and absf(e.axis_value) > 0.7:
		for c: String in PAD_AXES:
			if PAD_AXES[c][0] == e.axis and signf(PAD_AXES[c][1]) == signf(e.axis_value):
				return c
	return ""


func _input(e: InputEvent) -> void:
	if pad_only != ANY_PAD and (e is InputEventJoypadButton or e is InputEventJoypadMotion) and e.device != pad_only:
		return
	var now := pad
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		now = true
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 3.0):
		now = false
	if now != pad:
		pad = now
		device_changed.emit(pad)


# ---- applying and saving ----

func _apply_all() -> void:
	for k in values:
		_apply(k)


func _apply(key: String) -> void:
	var v: Variant = values[key]
	var root := get_tree().root
	var screen := DisplayServer.get_name() != "headless"
	match key:
		"video/mode":
			if screen and not App.is_scripted():
				match v:
					"window": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
					"borderless": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
					"exclusive": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"video/vsync":
			if screen:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"video/fps_limit": Engine.max_fps = int(v)
		"video/render_scale":
			root.scaling_3d_scale = clampf(v, 0.5, 1.0)
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if v < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
		"video/quality":
			var q: int = ["low", "medium", "high"].find(v)
			root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
			RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][q], true)
			root.positional_shadow_atlas_size = [1024, 2048, 4096][q]
		"audio/master", "audio/music", "audio/effects", "audio/interface":
			Buses.set_volume({"audio/master": "Master", "audio/music": "Music", "audio/effects": "Effects", "audio/interface": "Interface"}[key], v)
			if key == "audio/effects":
				Buses.set_volume("Ambience", v)
		"audio/mono": _mono(v)


## Folds left and right together on the way out.
func _mono(on: bool) -> void:
	Buses.ensure()
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) is AudioEffectStereoEnhance:
			AudioServer.set_bus_effect_enabled(0, i, on)
			return
	if on:
		var e := AudioEffectStereoEnhance.new()
		e.pan_pullout = 0.0
		AudioServer.add_bus_effect(0, e)


func _queue_save() -> void:
	if _save_soon:
		return
	_save_soon = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	flush()


func flush() -> void:
	_save_soon = false
	if App.is_scripted():
		return
	var f := ConfigFile.new()
	for k: String in values:
		if values[k] != DEFAULTS[k]:
			f.set_value(k.get_slice("/", 0), k.get_slice("/", 1), values[k])
	for a in ACTIONS:
		if binds[a[0]]["keys"] != a[3] or binds[a[0]]["pad"] != a[4]:
			f.set_value("binds", a[0], binds[a[0]])
	if f.save(PATH + ".tmp") == OK:
		DirAccess.rename_absolute(PATH + ".tmp", PATH)


func _load() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) != OK:
		return
	for k: String in DEFAULTS:
		var v: Variant = f.get_value(k.get_slice("/", 0), k.get_slice("/", 1), values[k])
		var want := typeof(DEFAULTS[k])
		if typeof(v) == want or (want == TYPE_FLOAT and typeof(v) == TYPE_INT):
			values[k] = v
	values["access/text_scale"] = clampf(values["access/text_scale"], 0.8, 1.6)
	for a in ACTIONS:
		var b: Variant = f.get_value("binds", a[0], null)
		if b is Dictionary and b.get("keys") is Array and b.get("pad") is Array:
			binds[a[0]] = {"keys": b["keys"].filter(func(c: Variant) -> bool: return c is String), "pad": b["pad"].filter(func(c: Variant) -> bool: return c is String)}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _save_soon:
		flush()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] and is_inside_tree():
		if what == NOTIFICATION_APPLICATION_FOCUS_IN:
			_apply("audio/master")
		elif get_v("audio/quiet_in_background"):
			AudioServer.set_bus_mute(0, true)
