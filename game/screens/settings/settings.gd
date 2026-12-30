extends Screen
## Every setting, in plain words. Changes apply and save at once.

const TABS := [["video", "Picture"], ["audio", "Sound"], ["control", "Controls"], ["access", "Comfort"], ["play", "Play"]]
## Tab -> rows. Row: [key, words, explanation, kind, options]. Kinds: pick, toggle, percent (lo, hi, step).
const ROWS := {
	"video": [
		["video/mode", "Window", "Borderless switches to other programs fastest.", "pick", [["borderless", "Borderless"], ["exclusive", "Full screen"], ["window", "In a window"]]],
		["video/screen", "Monitor", "Which screen the game opens on.", "monitor", []],
		["video/quality", "Quality", "Sets the five lines below in one go.", "quality", [["low", "Low"], ["medium", "Medium"], ["high", "High"]]],
		["video/shadows", "Shadows", "", "pick", [["off", "None"], ["simple", "Simple"], ["full", "Full"]]],
		["video/smoothing", "Smooth edges", "", "pick", [["off", "None"], ["light", "A little"], ["good", "Good"], ["best", "Best"]]],
		["video/glow", "Glow", "Round engines, beams and explosions.", "toggle", []],
		["video/detail", "Models", "How many ships and rocks are drawn in full.", "pick", [["low", "Few"], ["medium", "Some"], ["high", "Most"]]],
		["video/effects", "Sparks and fragments", "Changes with the next battle, as Models does.", "pick", [["low", "Few"], ["medium", "Some"], ["high", "All"]]],
		["video/render_scale", "Sharpness", "Draws fewer pixels and fills in the rest. Lower it if the picture stutters.", "percent", [0.5, 1.0, 0.05]],
		["video/vsync", "Smooth frames", "Stops the picture tearing.", "toggle", []],
		["video/fps_limit", "Frame limit", "Saves power and noise.", "pick", [[0, "None"], [30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"]]],
		["video/readout", "Show the speed", "Pictures a second, in the top right corner.", "toggle", []],
		["video/brightness", "Brightness", "", "percent", [0.6, 1.6, 0.05]],
	],
	"audio": [
		["audio/master", "Everything", "", "percent", [0.0, 1.0, 0.05]],
		["audio/music", "Music", "", "percent", [0.0, 1.0, 0.05]],
		["audio/effects", "Ships and guns", "", "percent", [0.0, 1.0, 0.05]],
		["audio/interface", "Buttons and notices", "", "percent", [0.0, 1.0, 0.05]],
		["audio/mono", "Same in both ears", "For one-sided hearing or a single speaker.", "toggle", []],
		["audio/quiet_in_background", "Quiet when you look away", "Mutes the game while another program is in front.", "toggle", []],
	],
	"access": [
		["access/text_scale", "Text size", "From 80% to 160%. Panels grow to fit.", "percent", [0.8, 1.6, 0.05]],
		["access/palette", "Good and bad colours", "Marks and words always say the same thing as the colour.", "pick", [["standard", "Green and orange"], ["blue_yellow", "Blue and yellow"], ["high_contrast", "High contrast"]]],
		["access/marks", "Side marks", "A square for Halyard and a wedge for Ember beside every name, so colour is never the only clue.", "toggle", []],
		["play/captions", "Captions", "Says in words what the sounds tell you.", "toggle", []],
		["access/reduced_flashing", "Less flashing", "Softer explosions and muzzle flashes.", "toggle", []],
		["access/reduced_motion", "Less movement", "Panels and cameras move straight to where they are going.", "toggle", []],
		["access/screen_shake", "Shaking", "How hard hits and heavy parts shake the picture.", "percent", [0.0, 1.0, 0.1]],
	],
	"play": [
		["play/hints", "Teaching notes", "Short notes the first time something comes up.", "toggle", []],
		["play/tooltips", "Explanations appear", "When you rest on something.", "pick", [["quick", "At once"], ["normal", "After a moment"], ["slow", "Slowly"]]],
		["play/autosave_minutes", "Save the war every", "It also saves after every battle, and when you leave the map.", "pick", [[1, "Minute"], [3, "3 minutes"], [5, "5 minutes"], [10, "10 minutes"]]],
		["play/edge_pan", "Move the map at the screen's edge", "", "toggle", []],
	],
	"control": [
		["control/mouse_speed", "Mouse turning speed", "", "percent", [0.3, 2.5, 0.1]],
		["control/pad_speed", "Stick turning speed", "", "percent", [0.3, 2.5, 0.1]],
		["control/invert_y", "Turn up and down the other way", "", "toggle", []],
		["control/pad_glyphs", "Gamepad buttons look like", "", "pick", [["auto", "Whatever is plugged in"], ["xbox", "Xbox"], ["playstation", "PlayStation"], ["switch", "Switch"]]],
		["control/vibration", "Vibration", "", "toggle", []],
	],
}
var _tab := "video"
var _tabs: Control
var _list: VBoxContainer
var _scroll: ScrollContainer
var _waiting: Dictionary = {}
var _panel: PanelContainer


func open() -> void:
	add_child(Space.make({"sky": "clear", "dust_energy": 1.2}))
	add_child(Camera3D.new())
	_tab = args.get("tab", "video")
	var v := UI.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 240; v.offset_right = -240; v.offset_top = 36; v.offset_bottom = -52
	add_child(v)
	v.add_child(UI.label("Settings", "Big"))
	_tabs = UI.tabs(TABS, _tab, _show)
	v.add_child(_tabs)
	_panel = UI.slab()
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_panel)
	_list = UI.vbox(6)
	var room := MarginContainer.new()
	room.add_theme_constant_override("margin_right", 14)
	room.add_theme_constant_override("margin_left", 5)
	room.add_child(_list)
	_scroll = UI.scroll(room)
	_panel.add_child(_scroll)
	var row := UI.hbox()
	row.add_child(UI.button("Back", App.back, "Go"))
	row.add_child(UI.button("Put this page back as it came", _reset))
	v.add_child(row)
	_show(_tab)


func hints() -> Array:
	return [["go_back", "Back"]] + ([["deck_down", "Previous page"], ["deck_up", "Next page"]] if Settings.pad else [])


func _show(tab: String) -> void:
	_tab = tab
	UI.select_tab(_tabs, tab)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for r in ROWS[tab]:
		_list.add_child(_row(r))
	if tab == "control":
		_binds()
	elif tab == "video":
		var both := UI.hbox()
		both.add_child(UI.button("Measure speed", func() -> void: App.go("speed"), "Chip"))
		both.add_child(UI.button("Choose for me", func() -> void:
			Settings.choose_quality()
			_show(_tab)
			UI.toast("Set to what should suit this computer.", "good"), "Chip"))
		_list.add_child(_line("Does it run well?", "Plays half a minute of battle and tells you.", both))
		var card := RenderingServer.get_video_adapter_name()
		if card != "":
			_list.add_child(UI.wrapped("Drawn by %s, with %s." % [card, RenderingServer.get_current_rendering_driver_name()]
				+ (" This is the simpler way of drawing, used when the better one will not start. A newer driver for the graphics card may bring it back." if Settings.simple_renderer() else ""), "Small", UI.DIM))
	elif tab == "play":
		_list.add_child(_line("Teach me again", "Shows every teaching note once more.", UI.button("Forget what I have seen", func() -> void:
			Hints.forget()
			UI.toast("Notes will show again.", "good"), "Chip")))
	_scroll.scroll_vertical = 0


## The quality and the lines under it changed one another: show them anew, in the same place.
func _again() -> void:
	var at := _scroll.scroll_vertical
	var f := get_viewport().gui_get_focus_owner()
	var row := -1
	for i in _list.get_child_count():
		if f and _list.get_child(i).is_ancestor_of(f):
			row = i
	_show(_tab)
	await get_tree().process_frame
	_scroll.scroll_vertical = at
	if row >= 0 and row < _list.get_child_count():
		var to := App.first_focus_in(_list.get_child(row))
		if to:
			to.grab_focus()


func _line(words: String, about: String, control: Control) -> Control:
	var h := UI.hbox(20)
	var v := UI.vbox(-3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_child(UI.label(words))
	if about != "":
		v.add_child(UI.wrapped(about, "Small", UI.DIM))
	h.add_child(v)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(control)
	h.custom_minimum_size.y = 50 * UI.text_scale()
	return h


func _row(r: Array) -> Control:
	var now: Variant = Settings.get_v(r[0])
	var c: Control
	var act := func(v: Variant) -> void:
		var was: String = Settings.get_v("video/quality")
		Settings.set_v(r[0], v)
		if Settings.get_v("video/quality") != was:
			_again.call_deferred()
	match r[3]:
		"pick": c = UI.stepper(r[4], now, act, 330)
		"monitor":
			var on := [[-1, "The main one"]]
			for i in DisplayServer.get_screen_count():
				var px := DisplayServer.screen_get_size(i)
				on.append([i, "%d: %d x %d" % [i + 1, px.x, px.y]])
			c = UI.stepper(on, now if now < DisplayServer.get_screen_count() else -1, act, 330)
		"quality":
			c = UI.stepper(r[4] + ([["own", "Your own mix"]] if now == "own" else []), now, func(v: Variant) -> void:
				Settings.set_v(r[0], v)
				_again.call_deferred(), 330)
		"toggle": c = UI.stepper([[false, "Off"], [true, "On"]], now, act, 330)
		"percent":
			if r[0] == "access/text_scale":
				# Changing it while dragging would move the slider from under the pointer.
				var opts := []
				for i in range(16, 33):
					opts.append([i * 0.05, "%d%%" % (i * 5)])
				c = UI.stepper(opts, snappedf(now, 0.05), func(v: float) -> void: Settings.set_v(r[0], v), 330)
				for o in opts:
					if absf(o[0] - now) < 0.02:
						c.set_current(o[0])
			else:
				c = UI.slider(now, r[4][0], r[4][1], r[4][2], act)
	return _line(r[1], r[2], c)


func _binds() -> void:
	var group := ""
	for a in Settings.ACTIONS:
		if a[2] != group:
			group = a[2]
			_list.add_child(UI.spacer(8))
			var head := UI.hbox()
			var t := UI.label(group, "Title")
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			head.add_child(t)
			for w in ["Key or mouse", "Gamepad"]:
				var l := UI.label(w, "Small", UI.DIM)
				l.custom_minimum_size.x = 210 * UI.text_scale()
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				l.size_flags_vertical = Control.SIZE_SHRINK_END
				head.add_child(l)
			_list.add_child(head)
		var h := UI.hbox()
		var name := UI.label(a[1])
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name)
		for pad in [false, true]:
			var b := UI.button("", Callable(), "Chip")
			b.custom_minimum_size.x = 210 * UI.text_scale()
			b.set_meta("bind", [a[0], pad])
			b.pressed.connect(_listen.bind(b))
			h.add_child(b)
		_list.add_child(h)
	_list.add_child(UI.spacer(8))
	_list.add_child(UI.button("Put every control back as it came", func() -> void:
		Settings.reset_binds()
		_words(), "Chip"))
	_words()


func _words() -> void:
	for b: Button in _list.find_children("*", "Button", true, false):
		if b.has_meta("bind"):
			var m: Array = b.get_meta("bind")
			var codes: Array = Settings.binds[m[0]]["pad" if m[1] else "keys"]
			b.text = ", ".join(codes.map(Glyph.words)) if not codes.is_empty() else "None"


func _listen(b: Button) -> void:
	var m: Array = b.get_meta("bind")
	b.text = "Press a button" if m[1] else "Press a key"
	await get_tree().process_frame
	await get_tree().process_frame
	_waiting = {"button": b, "action": m[0], "pad": m[1]}


func _input(e: InputEvent) -> void:
	if _waiting.is_empty():
		return
	if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE and _waiting["action"] != "go_back":
		_waiting = {}
		_words()
		get_viewport().set_input_as_handled()
		return
	var code := Settings.code_from(e)
	if code == "":
		if e is InputEventMouseButton or e is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	var from_pad := e is InputEventJoypadButton or e is InputEventJoypadMotion
	get_viewport().set_input_as_handled()
	if from_pad != _waiting["pad"]:
		return
	var w := _waiting
	_waiting = {}
	var lost := Settings.bind(w["action"], code, w["pad"])
	_words()
	w["button"].grab_focus()
	if not lost.is_empty():
		UI.toast("%s was used for \"%s\", which now needs another." % [Glyph.words(code), lost[0]], "bad")


func _reset() -> void:
	for r in ROWS[_tab]:
		if _tab != "video" or not (r[0] in Settings.QUALITY["high"] or r[0] in ["video/quality", "video/render_scale"]):
			Settings.set_v(r[0], Settings.DEFAULTS[r[0]])
	if _tab == "video":
		Settings.choose_quality()
	if _tab == "control":
		Settings.reset_binds()
	_show(_tab)
	UI.toast("Back as it came.", "good")


func _unhandled_input(e: InputEvent) -> void:
	for d in [["deck_up", 1], ["deck_down", -1]]:
		if e.is_action_pressed(d[0]) and UI.top_sheet() == null:
			var ids := TABS.map(func(t: Array) -> String: return t[0])
			_show(ids[posmod(ids.find(_tab) + d[1], ids.size())])
			var f := App.first_focus_in(_list)
			if f and Settings.pad:
				f.grab_focus()
			get_viewport().set_input_as_handled()
