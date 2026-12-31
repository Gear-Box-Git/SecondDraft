extends Node
## Moves between screens, owns the fade, the hint strip, back, focus and the developer arguments.

signal screen_changed(name: String)

var screen: Screen
var screen_name := ""
## Tests may allow real saving while scripted.
var allow_saves := false
var _stack := [] # [name, args] of the screens behind this one
var _layer: CanvasLayer
var _strip: HFlowContainer
var _fade: ColorRect
var _busy := false
var _captions: Label
var _caption_left := 0.0
var _dev: Node


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().min_size = Vector2i(960, 540)
	Sfx.captioned.connect(_caption)
	_layer = CanvasLayer.new()
	_layer.layer = 90
	add_child(_layer)
	_strip = UI.flow(18)
	_strip.alignment = FlowContainer.ALIGNMENT_END
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.offset_left = 40; _strip.offset_right = -40
	_strip.offset_top = -36; _strip.offset_bottom = -8
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var strip_layer := CanvasLayer.new()
	strip_layer.layer = 5
	add_child(strip_layer)
	_strip.theme = UI.theme
	strip_layer.add_child(_strip)
	_fade = ColorRect.new()
	_fade.color = Color("03040a")
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)
	Saves.recovered.connect(func(m: String) -> void: UI.toast(m, "bad"))
	Settings.device_changed.connect(_on_device)
	Settings.changed.connect(func(k: String) -> void:
		if k == "binds": refresh_hints())
	_dev = load("res://app/dev.gd").new()
	add_child(_dev)
	_dev.start.call_deferred()


## True when the game is being driven by developer arguments, so timing and saving must be predictable.
func is_scripted() -> bool:
	return "--shot" in _user_args() or "--do" in _user_args() or "--script-file" in _user_args() or "--smoke" in _user_args()


func _user_args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


# ---- screens ----

static func screen_path(name: String) -> String:
	return "res://screens/%s/%s.gd" % [name, name]


func has_screen(name: String) -> bool:
	return ResourceLoader.exists(screen_path(name))


## Goes to a screen; the current one is remembered so back returns to it. `replace` forgets it instead.
func go(name: String, args := {}, replace := false) -> void:
	if _busy:
		return
	if not has_screen(name):
		push_error("No screen called %s" % name)
		return
	if screen and not await screen.can_leave():
		return
	if screen and not replace:
		_stack.append([screen_name, screen.args])
	await _swap(name, args)


## Back to the screen before this one. `extra` is added to the arguments it had, to tell it how things went.
func back(extra := {}) -> void:
	if _busy or screen == null:
		return
	if not await screen.can_leave():
		return
	if _stack.is_empty():
		if screen_name != "main_menu":
			await _swap("main_menu", {})
		return
	var to: Array = _stack.pop_back()
	to[1].merge(extra, true)
	await _swap(to[0], to[1])


## Straight to the main menu, forgetting the way here.
func home() -> void:
	if _busy:
		return # pressed twice: already on the way
	if screen and not await screen.can_leave():
		return
	_stack.clear()
	await _swap("main_menu", {})


func _swap(name: String, args: Dictionary) -> void:
	_busy = true
	UI.close_sheets()
	UI.close_notes()
	var quick := is_scripted() or UI.still()
	if not quick and screen:
		await _fade_to(1.0, 0.14)
	if screen:
		screen.close()
		UI.close_sheets() # whatever it opened while it faded
		screen.queue_free()
		screen = null
		await get_tree().process_frame
	screen_name = name
	UI.toasts_from()
	_caption_left = 0.0 # what was heard was heard there
	if _captions:
		_captions.visible = false
	if name == "main_menu":
		Settings.pad_only = Settings.ANY_PAD # nobody is locked out by an abandoned duel
	screen = load(screen_path(name)).new()
	screen.name = name.to_pascal_case()
	screen.args = args
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().root.add_child(screen)
	await screen.open()
	if screen.music() != "":
		Music.play(screen.music())
	Sfx.ambience(screen.place())
	refresh_hints()
	screen_changed.emit(name)
	_busy = false
	if Settings.pad:
		_focus_first()
	# One frame for the new picture to be ready before it is shown.
	await get_tree().process_frame
	if quick:
		_fade.modulate.a = 0.0
	else:
		_fade_to(0.0, 0.25)


func _fade_to(a: float, secs: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", a, secs)
	await t.finished


func quit() -> void:
	if screen and not await screen.can_leave():
		return
	while not Saves.flush() or not WarGame.campaign_settle():
		if await UI.confirm("Not everything is saved", Saves.error, "Leave anyway", "Try again", true):
			break
	Settings.flush()
	leave()


## Ends the program once the sounds have been let go; quitting with them still playing leaves them behind in memory.
func leave(code := 0) -> void:
	Music.hush()
	Sfx.hush()
	var until := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	get_tree().quit(code)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Closing the window never asks: screens save in `close`.
		if screen:
			screen.close()
		WarGame.campaign_settle()
		Saves.flush()
		Settings.flush()
		leave()


# ---- hints strip ----

func refresh_hints() -> void:
	for c in _strip.get_children():
		_strip.remove_child(c)
		c.queue_free()
	if screen == null:
		return
	for h in screen.hints():
		var g := Glyph.make(h[0])
		var row := UI.hbox(7)
		row.add_child(g)
		var l := UI.label(h[1], "Small")
		# The strip lies on the bare picture, and a white hull may be behind it.
		l.add_theme_constant_override("outline_size", 6)
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.85))
		row.add_child(l)
		g.refresh()
		row.visible = g.visible
		_strip.add_child(row)


# ---- focus and back ----

func _on_device(pad: bool) -> void:
	refresh_hints()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if pad and not is_scripted() else Input.MOUSE_MODE_VISIBLE
	if pad and get_viewport().gui_get_focus_owner() == null:
		_focus_first()


func _focus_first() -> void:
	var f: Control = first_focus_in(UI.top_sheet().body) if UI.top_sheet() else (screen.first_focus() if screen else null)
	if f:
		f.grab_focus()


## While a sheet is open nothing behind it can take focus.
func lock_focus(on: bool) -> void:
	if screen:
		screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if on else Control.FOCUS_BEHAVIOR_INHERITED


static func first_focus_in(n: Node) -> Control:
	for c in n.get_children():
		if c is Control:
			if not c.visible:
				continue
			if c.focus_mode == Control.FOCUS_ALL and not (c is BaseButton and c.disabled) and not c is ScrollContainer:
				return c
		var f := first_focus_in(c)
		if f:
			return f
	return null


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("go_back") or e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		go_back()
	elif Settings.pad and get_viewport().gui_get_focus_owner() == null and screen \
			and (e.is_action_pressed("ui_down") or e.is_action_pressed("ui_up") or e.is_action_pressed("ui_accept")):
		_focus_first()


## What back does, wherever it was pressed.
func go_back() -> void:
	if _busy:
		return
	var s := UI.top_sheet()
	if s:
		if not s.must_choose:
			s.close()
	elif screen and not screen.on_back():
		back()


## Kept models and pictures are let go before the engine counts what is left.
func _exit_tree() -> void:
	_stack.clear() # what waits here may hold functions of screens long gone
	Models.forget()
	DeckView.forget()
	Thumbs.forget()


func _process(dt: float) -> void:
	if _caption_left > 0.0:
		_caption_left -= dt
		if _caption_left <= 0.0:
			_captions.visible = false


## Plain words for what was just heard, low in the picture, for those who ask for them.
func _caption(words: String) -> void:
	if not Settings.get_v("play/captions"):
		return
	if _captions == null:
		_captions = UI.label("", "", UI.TEXT)
		_captions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_captions.add_theme_stylebox_override("normal", UI.theme.get_stylebox("panel", "SlabComputer"))
		UI.add_child(_captions)
	_captions.theme = UI.theme
	words = words.trim_prefix("[").trim_suffix("]")
	_captions.text = words.left(1).to_upper() + words.substr(1)
	_captions.reset_size()
	var v := get_viewport().get_visible_rect().size
	# In the free corner beside the hints; above them when the hints need the whole width.
	_captions.position = Vector2(40, v.y - _captions.size.y - 5)
	if _strip.get_child_count() > 0:
		var from: float = _strip.get_children().map(func(c: Control) -> float: return c.global_position.x if c.visible else v.x).min()
		if from < _captions.position.x + _captions.size.x + 12:
			_captions.position.y = _strip.global_position.y - _captions.size.y - 6
	_captions.visible = true
	_caption_left = 2.6


func sound(name: String, volume := 0.0) -> void:
	Sfx.play(name, null, volume)


func rumble(weak: float, strong: float, secs: float) -> void:
	if Settings.pad and Settings.get_v("control/vibration"):
		Input.start_joy_vibration(0, weak, strong, secs)
