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
	"video/screen": -1, # which monitor; -1 = the main one
	"video/quality": "high", # low, medium, high, own. Choosing one of the first three sets the five below
	"video/shadows": "full", # off, simple, full
	"video/smoothing": "best", # off, light, good, best
	"video/glow": true,
	"video/detail": "high", # models: low, medium, high
	"video/effects": "high", # sparks, smoke, fragments, lights: low, medium, high
	"video/render_scale": 1.0,
	"video/readout": false,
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

## What each quality means. Anything else the player picks makes the quality "own".
const QUALITY := {
	"low": {"video/shadows": "off", "video/smoothing": "light", "video/glow": false, "video/detail": "low", "video/effects": "low"},
	"medium": {"video/shadows": "simple", "video/smoothing": "good", "video/glow": true, "video/detail": "medium", "video/effects": "medium"},
	"high": {"video/shadows": "full", "video/smoothing": "best", "video/glow": true, "video/detail": "high", "video/effects": "high"},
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
## The settings file is there but cannot be read. It is moved to one side before a new one is written.
var _unreadable := false
## While `--bench` runs with `--set` and `--size`: what the player really has, with whatever they have chosen since.
var _own := {}
var _chosen := false
var _readout: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	values = DEFAULTS.duplicate()
	if DisplayServer.get_name() != "headless" and DisplayServer.screen_get_size().y <= 800:
		values["access/text_scale"] = 1.15 # small hand-held screens
	reset_binds(false)
	if not _load() and not App.is_scripted():
		_first_quality()
	if _unreadable and not App.is_scripted() and not "--bench" in OS.get_cmdline_user_args():
		_put_aside()
	for a in ACTIONS:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0], 0.35)
	apply_binds()
	_apply_all.call_deferred()


func get_v(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_v(key: String, v: Variant) -> void:
	if not _own.is_empty() and _own.get(key) != v:
		_own[key] = v
		if key == "video/quality" and QUALITY.has(v):
			_own.merge(QUALITY[v], true)
		elif QUALITY["high"].has(key):
			_own["video/quality"] = _quality_of(_own)
		_queue_save()
	if values.get(key) == v:
		return
	values[key] = v
	if key == "video/quality" and QUALITY.has(v):
		for k: String in QUALITY[v]:
			if values[k] != QUALITY[v][k]:
				values[k] = QUALITY[v][k]
				_apply(k)
				changed.emit(k)
	elif QUALITY["high"].has(key):
		var q := _quality_of()
		if values["video/quality"] != q:
			values["video/quality"] = q
			changed.emit("video/quality")
	_apply(key)
	changed.emit(key)
	_queue_save()


func reset_group(group: String) -> void:
	for k: String in DEFAULTS:
		if k.begins_with(group + "/") and not QUALITY["high"].has(k):
			set_v(k, DEFAULTS[k])
	if group == "video":
		choose_quality()


# ---- the picture ----

## 0 low, 1 medium, 2 high, for "video/detail" and "video/effects".
func rank(key: String) -> int:
	return maxi(0, ["low", "medium", "high"].find(get_v(key)))


func _quality_of(of := values) -> String:
	for q: String in QUALITY:
		if QUALITY[q].keys().all(func(k: String) -> bool: return of[k] == QUALITY[q][k]):
			return q
	return "own"


## True when the game had to fall back to OpenGL.
static func simple_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func renderer_name() -> String:
	var n := RenderingServer.get_current_rendering_driver_name()
	return {"vulkan": "Vulkan", "d3d12": "Direct3D 12", "opengl3": "OpenGL", "opengl3_angle": "OpenGL over Direct3D 11", "opengl3_es": "OpenGL"}.get(n, n)


## [quality, sharpness] that should run well here, from the kind of graphics card and the size of the screen.
## Only a guess: "Measure speed" finds out.
static func guess_quality(kind: int, simple: bool, screen: Vector2i) -> Array:
	var big := screen.x * screen.y > 2600 * 1500
	match kind:
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return ["medium" if simple else "high", 0.75 if big else 1.0]
		RenderingDevice.DEVICE_TYPE_CPU:
			return ["low", 0.5]
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return ["low" if simple else "medium", 0.5 if big else (0.75 if screen.y > 1100 else 1.0)]
	return ["low" if simple else "medium", 0.75 if big else 1.0]


static func _guess_here() -> Array:
	if DisplayServer.get_name() == "headless":
		return [DEFAULTS["video/quality"], 1.0]
	return guess_quality(RenderingServer.get_video_adapter_type(), simple_renderer(), DisplayServer.screen_get_size())


## Picks a quality for this machine. Settings calls it "Choose for me".
func choose_quality() -> void:
	var g := _guess_here()
	set_v("video/quality", g[0])
	set_v("video/render_scale", g[1])


## The first start, before anything is drawn.
func _first_quality() -> void:
	var g := _guess_here()
	values["video/quality"] = g[0]
	values["video/render_scale"] = g[1]
	values.merge(QUALITY[g[0]], true)
	_queue_save()


## Puts the window on the chosen monitor, in the chosen way.
func _place_window() -> void:
	if DisplayServer.get_name() == "headless" or App.is_scripted():
		return
	var on: int = values["video/screen"]
	if on < 0 or on >= DisplayServer.get_screen_count():
		on = DisplayServer.get_primary_screen()
	var windowed: bool = values["video/mode"] == "window"
	if DisplayServer.window_get_current_screen() != on or windowed:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var room := DisplayServer.screen_get_usable_rect(on)
		var size := Vector2i(1600, 900)
		if size.x > room.size.x * 0.92 or size.y > room.size.y * 0.92:
			var k := minf(room.size.x * 0.92 / 1600.0, room.size.y * 0.92 / 900.0)
			size = Vector2i(roundi(1600 * k), roundi(900 * k))
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(room.position + (room.size - size) / 2)
	if not windowed:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if values["video/mode"] == "exclusive" else DisplayServer.WINDOW_MODE_FULLSCREEN)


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
		if k != "video/screen": # the window is placed once, by "video/mode"
			_apply(k)


func _apply(key: String) -> void:
	var v: Variant = values[key]
	var root := get_tree().root
	var screen := DisplayServer.get_name() != "headless"
	match key:
		"video/mode", "video/screen": _place_window()
		"video/vsync":
			if screen:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"video/fps_limit": Engine.max_fps = int(v)
		"video/render_scale":
			root.scaling_3d_scale = clampf(v, 0.5, 1.0)
			# FSR 2 would leave ghosts behind tracers and fragments, which tell it nothing of how they move.
			root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if v < 0.99 and not simple_renderer() else Viewport.SCALING_3D_MODE_BILINEAR
		"video/smoothing":
			root.msaa_3d = {"good": Viewport.MSAA_2X, "best": Viewport.MSAA_4X}.get(v, Viewport.MSAA_DISABLED)
			root.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if v == "light" and not simple_renderer() else Viewport.SCREEN_SPACE_AA_DISABLED
		"video/shadows":
			var px := 4096 if v == "full" else 2048
			RenderingServer.directional_shadow_atlas_set_size(px, true)
			root.positional_shadow_atlas_size = px
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if v == "full" else RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		"video/detail":
			root.mesh_lod_threshold = [4.0, 2.0, 1.0][rank(key)]
		"video/readout":
			if v and _readout == null:
				_readout = load("res://app/readout.gd").new()
				add_child(_readout)
			elif not v and _readout:
				_readout.queue_free()
				_readout = null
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


## The values in use from here on are only borrowed; `was` is what the player had. What they choose from now on is kept.
func lend(was: Dictionary) -> void:
	_own = was
	_chosen = false


## The values that belong in the file.
func to_keep() -> Dictionary:
	return values if _own.is_empty() else _own


func _queue_save() -> void:
	_chosen = true
	if _save_soon:
		return
	_save_soon = true
	await get_tree().create_timer(0.4, true, false, true).timeout
	flush()


func flush() -> void:
	_save_soon = false
	if App.is_scripted() or ("--bench" in OS.get_cmdline_user_args() and not (_chosen and not _own.is_empty())):
		return
	write()


func write() -> void:
	if _unreadable:
		_put_aside()
	var keep := to_keep()
	var f := ConfigFile.new()
	for k: String in keep:
		# The quality is always written, so that a choice is never taken for a first start.
		if keep[k] != DEFAULTS[k] or k == "video/quality":
			f.set_value(k.get_slice("/", 0), k.get_slice("/", 1), keep[k])
	for a in ACTIONS:
		if binds[a[0]]["keys"] != a[3] or binds[a[0]]["pad"] != a[4]:
			f.set_value("binds", a[0], binds[a[0]])
	if f.save(PATH + ".tmp") == OK:
		DirAccess.rename_absolute(PATH + ".tmp", PATH)


## Keeps a settings file that cannot be read, under a name of its own, and tells the player.
func _put_aside() -> void:
	_unreadable = false
	var to := PATH.get_basename() + "_damaged.cfg"
	var n := 2
	while FileAccess.file_exists(to):
		to = "%s_damaged_%d.cfg" % [PATH.get_basename(), n]
		n += 1
	var kept := DirAccess.rename_absolute(PATH, to) == OK
	(func() -> void: Saves.recovered.emit("Your settings could not be read, so the usual ones are in use. Look through Settings and set them again." + (" The old file is kept as %s." % to.get_file() if kept else ""))).call_deferred()


## False when no quality has been chosen yet, by the player or for them.
func _load() -> bool:
	var f := ConfigFile.new()
	_unreadable = false
	if not FileAccess.file_exists(PATH):
		return false
	# The game never writes an empty file, so one without any settings is as lost as one that is torn.
	if f.load(PATH) != OK or f.get_sections().is_empty():
		_unreadable = true
		return false
	for k: String in DEFAULTS:
		var v: Variant = f.get_value(k.get_slice("/", 0), k.get_slice("/", 1), values[k])
		var want := typeof(DEFAULTS[k])
		if v is float and not is_finite(v):
			continue # no clamp stops "nan"
		if typeof(v) == want or (want == TYPE_FLOAT and typeof(v) == TYPE_INT):
			values[k] = v
	values["access/text_scale"] = clampf(values["access/text_scale"], 0.8, 1.6)
	var q: Variant = f.get_value("video", "quality", "")
	if q is String and QUALITY.has(q):
		values.merge(QUALITY[q], true)
	else:
		values["video/quality"] = _quality_of()
	for a in ACTIONS:
		var b: Variant = f.get_value("binds", a[0], {})
		if b is Dictionary and b.get("keys") is Array and b.get("pad") is Array:
			binds[a[0]] = {"keys": b["keys"].filter(func(c: Variant) -> bool: return c is String), "pad": b["pad"].filter(func(c: Variant) -> bool: return c is String)}
	return f.has_section_key("video", "quality")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _save_soon:
		flush()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] and is_inside_tree():
		if what == NOTIFICATION_APPLICATION_FOCUS_IN:
			_apply("audio/master")
		elif get_v("audio/quiet_in_background"):
			AudioServer.set_bus_mute(0, true)
