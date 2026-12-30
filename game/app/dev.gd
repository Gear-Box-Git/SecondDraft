extends Node
## Developer arguments, after `--` on the command line. Used for screenshots and by the testers.
##   --shot <screen> <file.png>       open a screen, save a picture, quit
##   --args <json>                    arguments for that screen
##   --size 1280x800  --text 1.4      window size and text scale
##   --set <key>=<value>              any setting, e.g. --set access/palette=blue_yellow
##   --do "<steps>"                   steps run after the screen opens (and before the final picture), split by ;
##   --script-file <file>             the same steps, one per line
##   --bench                          play the fixed battle of "Measure speed" with the player's settings, print the figures, quit.
##                                    Also takes --size and --set (neither is kept). Add --stay to look at the result;
##                                    what the player then chooses is kept.
##   --smoke                          run res://tests/smoke.gd and quit with 0 or 1
## All of these but --screen, --args and --bench use a save folder of their own, never the player's: a new one that is taken away
## afterwards, or the one named in the environment variable SD_SAVES.
## Steps: wait <seconds> | frames <n> | click <x> <y> [right] | move <x> <y> | drag <x> <y> <x2> <y2> | wheel <x> <y> <n>
##   press <action> | hold <action> <seconds> | key <Ctrl+Z> | pad <a|dpad_up|ls:left..> | type <words> | shot <file>
##   tap <text on a button> (a real click with the mouse on the middle of it; `push` only calls it)
##   demo (fills the profile with ships, fleets, medals and battles) | push <text on a button> | call <method> [json args] | print <method> | go <screen> [json] | device pad|mouse | quit

var _args: PackedStringArray


func start() -> void:
	_args = OS.get_cmdline_user_args()
	if "--bench" in _args:
		var own := Settings.values.duplicate()
		if _after("--size", "") != "":
			Settings.set_v("video/mode", "window")
		_take_settings()
		Settings.lend(own)
		await App.go("speed", {"report": true, "stay": "--stay" in _args})
		return
	if not App.is_scripted():
		await App.go(_after("--screen", "main_menu"), _json(_after("--args", "{}")))
		return
	if Saves.dir == "":
		printerr("The game could not make a save folder of its own for this, so it stops here rather than touch the player's.")
		await App.leave(2)
		return
	_take_settings()
	if "--smoke" in _args:
		var t: Node = load("res://tests/smoke.gd").new()
		add_child(t)
		await App.leave(await t.run())
		return
	var i := _args.find("--shot")
	# Only the frames around a picture are drawn: software drawing takes a second or more each. Safe because the
	# script runs with --fixed-fps and nothing in the game waits for GPU particles; revisit if that changes.
	if i >= 0:
		_drawing(false)
	var name := _args[i + 1] if i >= 0 else _after("--screen", "main_menu")
	await App.go(name, _json(_after("--args", "{}")))
	await get_tree().process_frame
	await get_tree().process_frame
	var steps := _after("--do", "").split(";", false)
	var file := _after("--script-file", "")
	if file != "":
		steps.append_array(FileAccess.get_file_as_string(file).split("\n", false))
	await run_steps(steps)
	if i >= 0:
		await shot(_args[i + 2])
	await App.leave()


func _take_settings() -> void:
	var sz := _after("--size", "")
	if sz != "":
		var p := sz.split("x")
		get_window().size = Vector2i(int(p[0]), int(p[1]))
	if _after("--text", "") != "":
		Settings.set_v("access/text_scale", float(_after("--text", "1")))
	for i in _args.size() - 1:
		if _args[i] == "--set":
			var kv := _args[i + 1].split("=")
			var kind := typeof(Settings.get_v(kv[0]))
			Settings.set_v(kv[0], kv[1] in ["true", "1", "on"] if kind == TYPE_BOOL else type_convert(kv[1], kind))


func _after(flag: String, other: String) -> String:
	var i := _args.find(flag)
	return _args[i + 1] if i >= 0 and i + 1 < _args.size() else other


static func _json(s: String) -> Variant:
	var v: Variant = JSON.parse_string(s)
	return Core.ints(v) if v != null else {}


func run_steps(steps: PackedStringArray) -> void:
	for s in steps:
		s = s.strip_edges()
		if s != "" and not s.begins_with("#"):
			await step(s)


func step(s: String) -> void:
	var w := s.split(" ", false)
	var rest := s.substr(w[0].length()).strip_edges()
	match w[0]:
		"wait": await get_tree().create_timer(float(w[1])).timeout
		"frames": await frames(int(w[1]))
		"demo": await load("res://tests/demo.gd").fill()
		"move": await _mouse(Vector2(float(w[1]), float(w[2])))
		"click":
			var at := Vector2(float(w[1]), float(w[2]))
			var b := MOUSE_BUTTON_RIGHT if w.size() > 3 else MOUSE_BUTTON_LEFT
			await _mouse(at)
			_button(at, b, true)
			await frames(1)
			_button(at, b, false)
			await frames(2)
		"drag":
			var a := Vector2(float(w[1]), float(w[2]))
			var b := Vector2(float(w[3]), float(w[4]))
			var which := MOUSE_BUTTON_RIGHT if w.size() > 5 else MOUSE_BUTTON_LEFT
			await _mouse(a)
			_button(a, which, true)
			for i in 6:
				await _mouse(a.lerp(b, (i + 1) / 6.0), which)
			_button(b, which, false)
			await frames(2)
		"wheel":
			var at := Vector2(float(w[1]), float(w[2]))
			for i in absi(int(w[3])):
				_button(at, MOUSE_BUTTON_WHEEL_UP if int(w[3]) > 0 else MOUSE_BUTTON_WHEEL_DOWN, true)
				_button(at, MOUSE_BUTTON_WHEEL_UP if int(w[3]) > 0 else MOUSE_BUTTON_WHEEL_DOWN, false)
			await frames(2)
		"press": await _action(w[1], 0.0)
		"hold": await _action(w[1], float(w[2]))
		"key", "pad": await _event(Settings.event_from(w[1]), 0.0)
		"type":
			for ch in rest:
				var k := InputEventKey.new()
				k.unicode = ch.unicode_at(0)
				k.pressed = true
				Input.parse_input_event(k)
			await frames(2)
		"push":
			var b := find_button(rest)
			if b == null:
				_fail("no button says \"%s\"" % rest)
			elif b.disabled:
				_fail("\"%s\" is greyed out" % rest)
			elif b.toggle_mode:
				b.button_pressed = true if b.button_group else not b.button_pressed
				b.pressed.emit()
			else:
				b.pressed.emit()
			await frames(3)
		"tap":
			var b := find_button(rest)
			if b == null:
				_fail("no button says \"%s\"" % rest)
				return
			# A page just opened may still be settling.
			await frames(2)
			var at := b.get_global_rect().get_center()
			var under: Control = null
			for i in 10:
				at = b.get_global_rect().get_center()
				await _mouse(at)
				await frames(1)
				under = get_viewport().gui_get_hovered_control()
				if under and (under == b or b.is_ancestor_of(under)):
					break
			if under != b and (under == null or not b.is_ancestor_of(under)):
				_fail("\"%s\" lies under %s, or outside the picture" % [rest, under])
			elif b.disabled:
				_fail("\"%s\" is greyed out" % rest)
			await step("click %f %f" % [at.x, at.y])
			await frames(2)
		"call", "print":
			var a: Variant = _json(s.substr(s.find(w[1]) + w[1].length())) if w.size() > 2 else []
			var r: Variant = await App.screen.callv(w[1], a if a is Array else [a])
			if w[0] == "print":
				print(r)
			await frames(1)
		"go": await App.go(w[1], _json(s.substr(s.find(w[1]) + w[1].length())) if w.size() > 2 else {})
		"back":
			App.go_back()
			await frames(4)
		"device":
			Settings.pad = w[1] == "pad"
			Settings.device_changed.emit(Settings.pad)
			await frames(2)
		"shot": await shot(rest)
		"quit": await App.leave()
		_: _fail("unknown step " + s)


func _fail(why: String) -> void:
	printerr("DEV STEP FAILED: ", why)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The top-most visible button carrying these words (its own text, or a label inside it).
func find_button(words: String) -> BaseButton:
	var roots: Array[Node] = []
	if UI.top_sheet():
		roots.append(UI.top_sheet())
	else:
		roots.append(App.screen)
		roots.append(UI)
	for r in roots:
		for b: Node in r.find_children("*", "BaseButton", true, false):
			if not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				continue
			if b is Button and b.text == words:
				return b
			for l: Node in b.find_children("*", "Label", true, false):
				if l.text == words and l.is_visible_in_tree():
					return b
	return null


func _mouse(at: Vector2, held := 0) -> void:
	var m := InputEventMouseMotion.new()
	var real := get_viewport().get_screen_transform() * at
	m.position = real
	m.global_position = real
	m.relative = Vector2(9, 0)
	m.button_mask = (1 << (held - 1)) if held else 0
	Input.parse_input_event(m)
	Input.warp_mouse(real)
	await frames(1)


func _button(at: Vector2, b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = get_viewport().get_screen_transform() * at
	e.global_position = e.position
	e.button_index = b
	e.pressed = down
	e.button_mask = (1 << (b - 1)) if down else 0
	Input.parse_input_event(e)


func _action(name: String, secs: float) -> void:
	if not Settings.binds.has(name):
		var e := InputEventAction.new()
		e.action = name
		e.pressed = true
		Input.parse_input_event(e)
		await frames(1)
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
		await frames(1)
		return
	var b: Array = Settings.binds[name]["pad" if Settings.pad else "keys"]
	if b.is_empty():
		b = Settings.binds[name]["keys"]
	await _event(Settings.event_from(b[0]), secs)


func _event(e: InputEvent, secs: float) -> void:
	if e is InputEventMouseButton:
		e.position = get_viewport().get_mouse_position()
	if not e is InputEventJoypadMotion:
		e.pressed = true
	if "device" in e:
		e.device = 0
	Input.parse_input_event(e)
	if secs > 0.0:
		await get_tree().create_timer(secs).timeout
	else:
		await frames(1)
	e = e.duplicate()
	if e is InputEventJoypadMotion:
		e.axis_value = 0.0
	else:
		e.pressed = false
	Input.parse_input_event(e)
	await frames(2)


func shot(file: String) -> void:
	_drawing(true)
	await frames(3)
	while Thumbs.waiting():
		await frames(1)
	await frames(2)
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	im.save_png(file) if file.ends_with(".png") else im.save_jpg(file, 0.9)
	print("saved ", file, " ", im.get_size())
	_drawing("--shot" not in _args)


## The engine still draws the odd frame with its loop off, so the 3D picture is switched off too.
func _drawing(on: bool) -> void:
	RenderingServer.render_loop_enabled = on
	get_viewport().disable_3d = not on
