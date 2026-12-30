extends DesignerCarry
## The drawing board.
## args: `design` (Dictionary) or `id` (library) or `hull` (start empty); all optional.
##   `stock`: {scrap, parts: {part id: count}} shows what is short.
##   `done`: {"text": "Build it", "go": "war", "args": {..}} adds a button that goes there with `design` and `design_id` added to args;
##           {"text": "Back to the fleet", "back": true} goes back instead.
##   `into`: a Dictionary that is given `design`, `id` and `touched` whenever the ship changes, for the screen that sent us here.
##   `rules`: what may be fitted, as in DraftRules.data(), plus `left`: scrap this one ship may cost.
##   `range`: true when the test range sent us, which is then where "Test fire" goes back to.
##   `library`: false keeps the ship out of the player's designs (a duel's are secret). `until`: engine milliseconds when time is up.


func open() -> void:
	var d: Variant = args.get("design")
	var id: String = args.get("id", "")
	if d == null and id != "" and not Saves.design_entry(id).is_empty():
		d = Saves.design_entry(id)["design"]
	if d == null:
		var hull: String = args.get("hull", "destroyer_lark")
		d = Core.new_design(Core.ship_name(Saves.design_list().map(func(e: Dictionary) -> String: return e["design"]["name"])), hull)
	if args.get("rules") is Dictionary:
		rules = DraftRules.make(args["rules"])
		model.rules = rules
	model.open_design(d, id)
	_start_design = model.design.duplicate(true)
	model.changed.connect(_on_changed)

	view = ShipView.new()
	add_child(view)
	board = Control.new()
	board.name = "Board"
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Not FOCUS_ALL: the board fills the picture, so every step from button to button would land on it.
	# `_next_zone`, back and a click still give it focus.
	board.focus_mode = Control.FOCUS_CLICK
	board.gui_input.connect(_board_input)
	board.mouse_exited.connect(func() -> void: if held == null: _point_nowhere())
	add_child(board)
	overlay = DesignOverlay.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	view.setup(model)
	overlay.view = view
	overlay.model = model
	hover_note = Callout.make("", "", UI.HALYARD)
	hover_note.visible = false
	add_child(hover_note)
	_build_panels()
	note = Callout.make("", "", UI.COMPUTER, true)
	note.visible = false
	note.dashed = true
	add_child(note)
	get_viewport().size_changed.connect(_layout)
	Settings.changed.connect(_on_setting)
	Settings.device_changed.connect(_on_device)
	view.mode = "outside"
	var start: Variant = args.get("view", "outside")
	set_mode(start, true)
	_refresh_all()
	board.grab_focus()
	await get_tree().process_frame
	_layout()
	_teach()


func close() -> void:
	_keep()


func music() -> String:
	return "yard"


func place() -> String:
	return "yard"


func first_focus() -> Control:
	return board


func hints() -> Array:
	if held:
		var h := [["click" if not Settings.pad else "pick", "Put down"], ["go_back", "Put back" if held.from != null else "Drop"]]
		if held.inside:
			h.append(["rotate", "Turn"])
		if held.from != null:
			h.append(["remove", "Take out"])
		return h
	if Settings.pad:
		if board.has_focus():
			return [["pick", "Pick up"], ["parts", "Parts"], ["deck_up", "Deck"], ["cam_left", "Look round"], ["zoom_in", "Zoom"], ["focus_panels", "Panels"], ["go_back", "Leave"]]
		return [["ui_accept", "Choose"], ["go_back", "To the ship"], ["focus_panels", "Next panel"]]
	return [["click", "Pick up"], ["turn", "Look round"], ["zoom_in", "Zoom"], ["parts", "Parts"], ["go_back", "Leave"]]


# ---- pointing ----

func _point(at: Vector2) -> void:
	if held and at.distance_to(_offered_at) < 30.0:
		return # a second click where "Next" was pressed puts the part down where it was offered
	_offered_at = Vector2.INF
	if held:
		if held.inside:
			var s := view.square_at(at)
			if s.is_empty():
				var o := view.cam.project_ray_origin(at)
				var n := view.cam.project_ray_normal(at)
				var y: float = view.decks[view.mode if view.mode is int else 0].global_position.y + 1.4
				var t := (y - o.y) / n.y if absf(n.y) > 0.01 else 10.0
				_aim({}, o + n * clampf(t, 5.0, 120.0))
				return
			var h := model.hull()
			var e := _size()
			var p: Vector3 = s["at"]
			var a := Vector2i(roundi(p.x + h["length"] / 2.0 - e.x / 2.0), roundi(p.z + h["width"] / 2.0 - e.y / 2.0))
			_aim({"deck": s["deck"], "sq": a})
		else:
			var id := view.mount_at(at, 1.7)
			# Hang it in front of the hull, under the pointer.
			var n := view.cam.project_ray_normal(at)
			var o := view.cam.project_ray_origin(at)
			var depth: float = (view.pivot - o).dot(-view.cam.global_basis.z) - view.front(n) - 2.2
			var loose: Vector3 = o + n * (depth / n.dot(-view.cam.global_basis.z))
			_aim({"mount": id} if id != "" else {}, loose)
		return
	var was := [_hover_part, _hover_mount]
	_hover_part = -1
	_hover_mount = ""
	if view.is_outside():
		_hover_mount = view.mount_at(at)
	else:
		_hover_part = view.part_at(at)
	if was != [_hover_part, _hover_mount]:
		_show_hover()


func _point_nowhere() -> void:
	_hover_part = -1
	_hover_mount = ""
	_show_hover()


func _show_hover() -> void:
	hover_note.visible = false
	overlay.skip = _hover_part
	if held:
		return
	var title := ""
	var body := ""
	var aim := Callable()
	if _hover_part >= 0 and _hover_part < model.design["inside"].size():
		var p: Dictionary = model.design["inside"][_hover_part]
		var k := Core.part(p["part"])
		title = k["name"]
		body = PartPicker.brief(k)
		if k["kind"] == "computer":
			body = "Main computer" if model.check.get("main") == _hover_part else "Backup computer"
		elif k["kind"] == "ammo":
			body = "%d shots, " % k["output"] + ("feeds the guns" if _hover_part in model.check.get("fed", []) else "cannot reach the lift")
		var i := _hover_part
		aim = func() -> Vector2: return view.screen(view.part_point(mini(i, model.design["inside"].size() - 1)))
	elif _hover_mount != "":
		var m: Dictionary = view.mounts[_hover_mount]["info"]
		var part := DesignModel.on_mount(model.design, _hover_mount)
		if part == "":
			title = UI.size_word(m["size"]) + " mount"
			body = "Empty. " + ({"S": "Fits small guns", "M": "Fits guns up to twin", "L": "Fits big guns"}[m["size"]] if m["face"] in ["top", "bottom"] else {"S": "Fits small racks and boosters", "M": "Fits racks, boosters, emitters", "L": "Fits the largest racks and boosters"}[m["size"]])
		else:
			title = Core.part(part)["name"]
			body = Core.part(part)["blurb"]
		var n: Node3D = view.mounts[_hover_mount]["node"]
		aim = func() -> Vector2: return view.screen(n.global_position)
	if title == "":
		return
	hover_note.words(title, body)
	hover_note.aim = aim
	hover_note.spot = func() -> Vector2:
		var a: Vector2 = aim.call()
		var s := hover_note.panel.size
		var y := a.y - s.y - 90
		if y < view.margins.y + 60.0:
			y = a.y + 90
		return Vector2(clampf(a.x - s.x - 30, UI.MARGIN, _right_scroll.position.x - s.x - 20), y)
	hover_note.visible = true


## Mouse on the picture.
func _board_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_by_cursor = false
		overlay.cursor = {}
		if _drag == "orbit":
			view.orbit(e.relative * 0.0065 * Settings.get_v("control/mouse_speed"))
			board.accept_event()
			return
		if _press_part != null and e.position.distance_to(_mouse_down) > 8.0:
			_carry_pressed()
			_drag = "carry"
		_point(e.position)
	elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if e.pressed:
			view.zoom(0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.11)
	elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_board_button(e)
	elif e.is_action_pressed("pick") or e.is_action_pressed("ui_accept"):
		_pick()
		board.accept_event()
	else:
		# Arrows and the stick move the cursor here; they must not walk the focus off the picture.
		for a in ["ui_left", "ui_right", "ui_up", "ui_down", "cur_left", "cur_right", "cur_up", "cur_down"]:
			if e.is_action(a):
				board.accept_event()


func _carry_pressed() -> void:
	var p: Variant = _press_part
	_press_part = null
	if p is int:
		pick_up(model.design["inside"][p]["part"], model.design["inside"][p]["rot"], p)
	else:
		pick_up(DesignModel.on_mount(model.design, p), false, p)


func _board_button(e: InputEventMouseButton) -> void:
	if e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			board.grab_focus()
			_mouse_down = e.position
			_point(e.position)
			if held:
				put_down()
			elif _hover_part >= 0:
				_press_part = _hover_part
			elif _hover_mount != "" and DesignModel.on_mount(model.design, _hover_mount) != "":
				_press_part = _hover_mount
			elif _hover_mount != "":
				# An empty mount: open the shelf that fits it.
				_offer_for(_hover_mount)
			else:
				_drag = "orbit"
		else:
			if _drag == "carry" and held:
				_point(e.position)
				if _target.is_empty():
					cancel_held()
				else:
					put_down() # when it does not fit it stays in hand, so nothing is lost
			elif _press_part != null:
				_carry_pressed()
			_press_part = null
			_drag = ""
	elif e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			_mouse_down = e.position
			_drag = "orbit"
		else:
			_drag = ""
			if e.position.distance_to(_mouse_down) < 6.0 and held:
				cancel_held()


func _offer_for(id: String) -> void:
	var face: String = view.mounts[id]["info"]["face"]
	if face in ["top", "bottom"] and picker.kind["out"] not in ["gun", "beam", "pd", "sensor", "armour"]:
		picker.choose("gun")
	elif face in ["port", "starboard"] and picker.kind["out"] in ["gun", "beam", "pd"]:
		picker.choose("missile")
	_cursor_mount = id
	if Settings.pad:
		picker.focus_cards()


## A part pressed on its card and let go over the ship is dropped there; let go on the card it stays in hand.
func _input(e: InputEvent) -> void:
	if held and UI.top_sheet() == null:
		if e is InputEventMouseMotion and not Settings.pad:
			_by_cursor = false
			overlay.cursor = {}
			_point(get_viewport().get_mouse_position() if App.is_scripted() else e.position)
		elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _drag == "" and held.from == null:
			var on_shelf := Rect2(picker.global_position, picker.size).has_point(e.position)
			if not on_shelf and not _over_panels(e.position) and _press_part == null and has_meta("pressed_card"):
				put_down()
			remove_meta("pressed_card") if has_meta("pressed_card") else null
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		if Rect2(picker.global_position, picker.size).has_point(e.position):
			set_meta("pressed_card", true)
		elif has_meta("pressed_card"):
			remove_meta("pressed_card")


func _over_panels(at: Vector2) -> bool:
	return Rect2(_right.global_position, _right.size).has_point(at) or Rect2(tools["bar"].global_position, tools["bar"].size).has_point(at)


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet():
		return
	var used := true
	if e.is_action_pressed("undo", true, true): _undo()
	elif e.is_action_pressed("redo", true, true): _redo()
	elif e.is_action_pressed("rotate"): rotate_held()
	elif e.is_action_pressed("remove"): _remove_hovered()
	elif e.is_action_pressed("deck_up"): _step_deck(1)
	elif e.is_action_pressed("deck_down"): _step_deck(-1)
	elif e.is_action_pressed("cam_reset"): view.reset_camera()
	elif e.is_action_pressed("test_fire") and tools.has("test") and not tools["test"].disabled or e.is_action_pressed("test_fire") and args.get("range", false): _test_fire()
	elif e.is_action_pressed("parts"): picker.focus_cards()
	elif e.is_action_pressed("menu"): DesignSheets.more(self)
	elif e.is_action_pressed("focus_panels"): _next_zone()
	else: used = false
	if used:
		get_viewport().set_input_as_handled()


## Gamepad and Tab: the picture, the shelf, the tools, the problems, round again.
func _next_zone() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f == null or f == board:
		picker.focus_cards()
	elif picker.is_ancestor_of(f):
		tools["fill"].grab_focus()
	elif tools["bar"].is_ancestor_of(f) and not model.check["problems"].is_empty():
		var p := App.first_focus_in(problems)
		if p:
			p.grab_focus()
	else:
		board.grab_focus()
	App.refresh_hints()


func on_back() -> bool:
	if held:
		cancel_held()
		return true
	var f := get_viewport().gui_get_focus_owner()
	if Settings.pad and f and f != board:
		board.grab_focus()
		App.refresh_hints()
		return true
	return false


# ---- cursor for keys and gamepad ----

var _repeat := 0.0
var _held_dir := Vector2i.ZERO


func _process(dt: float) -> void:
	if clock_card:
		_tick()
	if view == null or board == null or UI.top_sheet():
		return
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	if not typing:
		var speed: float = Settings.get_v("control/pad_speed")
		var o := Vector2(Input.get_axis("cam_right", "cam_left"), Input.get_axis("cam_down", "cam_up"))
		if o.length() > 0.1:
			view.orbit(Vector2(-o.x, o.y) * dt * 2.2 * speed)
		var z := Input.get_axis("zoom_in", "zoom_out")
		if absf(z) > 0.1:
			view.zoom(1.0 + z * dt * 1.6)
	if held and not held.inside:
		var top := held.position + held.model3d.basis * Vector3(0, 0.2, 0)
		view.gantry.load_at = top
	if not board.has_focus() or typing:
		overlay.cursor = {}
		return
	var d := Vector2i(int(Input.is_action_pressed("cur_right")) - int(Input.is_action_pressed("cur_left")), int(Input.is_action_pressed("cur_down")) - int(Input.is_action_pressed("cur_up")))
	if d != _held_dir:
		_held_dir = d
		_repeat = 0.0
	if d != Vector2i.ZERO:
		_repeat -= dt
		if _repeat <= 0.0:
			_repeat = 0.28 if _repeat > -0.05 and not has_meta("rep") else 0.09
			set_meta("rep", true)
			_move_cursor(d)
	elif has_meta("rep"):
		remove_meta("rep")
	if _by_cursor and not view.is_outside():
		overlay.cursor = {"deck": _cursor["deck"], "sq": _target["sq"] if held and _target.has("sq") else _cursor["sq"], "size": _size() if held else Vector2i.ONE}


## The duel's clock. When it runs out the ship goes back as it stands.
func _tick() -> void:
	var left: float = (args["until"] - Time.get_ticks_msec()) / 1000.0
	clock_card.get_meta("title").text = "%s left" % UI.clock(left)
	if left <= 0.0:
		clock_card = null
		UI.close_sheets()
		cancel_held(true)
		_keep()
		UI.toast("Time. Pencils down.", "bad")
		App.back.call_deferred()


func _move_cursor(d: Vector2i) -> void:
	_by_cursor = true
	if view.is_outside():
		_move_mount(Vector2(d))
		return
	# Up on the stick means away from the camera: find the ship direction that looks most like it on screen.
	var deck: int = view.mode if view.mode is int else _cursor["deck"]
	var at: Vector2i = _target["sq"] if held and _target.has("sq") else _cursor["sq"]
	var step := Vector2i.ZERO
	var c := view.screen(view.deck_point(deck, Vector2(at)))
	for want in [Vector2(d.x, 0), Vector2(0, d.y)]:
		if want == Vector2.ZERO:
			continue
		var best := Vector2i.ZERO
		var score := -INF
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: float = (view.screen(view.deck_point(deck, Vector2(at + s))) - c).normalized().dot(want)
			if q > score:
				score = q
				best = s
		step += best
	var h := model.hull()
	var to := at + step
	if held:
		if to.x < -1 or to.y < -1 or to.x + _size().x > h["length"] + 1 or to.y + _size().y > h["width"] + 1:
			return
		_cursor = {"deck": deck, "sq": to + (_size() - Vector2i.ONE) / 2}
		_aim({"deck": deck, "sq": to})
		return
	if not DesignModel.has_square(h, deck, to.x, to.y):
		return
	_cursor = {"deck": deck, "sq": to}
	UI.sound("hover", -8.0)
	_hover_part = model.part_at(deck, to)
	_show_hover()


func _move_mount(d: Vector2) -> void:
	var now: String = _target.get("mount", _cursor_mount) if held else _cursor_mount
	if now == "" or not view.mounts.has(now):
		now = view.mounts.keys()[0]
	else:
		var from := view.screen(view.mounts[now]["node"].global_position)
		var best := ""
		var score := INF
		for id: String in view.mounts:
			if id == now:
				continue
			var v := view.screen(view.mounts[id]["node"].global_position) - from
			var along := v.dot(d.normalized())
			if along < 12.0:
				continue
			var s := along + absf(v.dot(d.normalized().orthogonal())) * 2.2
			if s < score:
				score = s
				best = id
		if best == "":
			return
		now = best
	_cursor_mount = now
	view.face(view.mounts[now]["node"].basis.y)
	UI.sound("hover", -8.0)
	if held:
		_aim({"mount": now})
	else:
		_hover_mount = now
		_show_hover()


## Pick (Space or A) on the picture.
func _pick() -> void:
	_by_cursor = true
	if held:
		put_down()
		return
	if view.is_outside():
		if _cursor_mount == "":
			_move_mount(Vector2.RIGHT)
		elif DesignModel.on_mount(model.design, _cursor_mount) != "":
			pick_up(DesignModel.on_mount(model.design, _cursor_mount), false, _cursor_mount)
		else:
			_offer_for(_cursor_mount)
			picker.focus_cards()
		return
	var i := model.part_at(_cursor["deck"], _cursor["sq"])
	if i >= 0:
		var p: Dictionary = model.design["inside"][i]
		pick_up(p["part"], p["rot"], i)
	else:
		picker.focus_cards()


# ---- leaving for other places ----

func _test_fire() -> void:
	if args.get("range", false):
		_done() # the range is where we came from
		return
	_keep()
	App.go("test_range", {"design": model.design.duplicate(true), "design_id": model.id, "board": true})


func _done() -> void:
	_keep()
	if args["done"].get("back", false):
		App.back()
		return
	var a: Dictionary = args["done"].get("args", {}).duplicate()
	a["design"] = model.design.duplicate(true)
	a["design_id"] = model.id
	App.go(args["done"]["go"], a, true)


# ---- first-time teaching ----

func _teach() -> void:
	if _cut_off_store() >= 0 and held == null and not Hints.seen("feed_guns"):
		# The first lesson of the campaign: one drag, and nothing else to read.
		Hints.mark("designer")
		Hints.once("feed_guns", "Slide the ammo to the lift", "Shells reach the guns by the lift shaft. Drag the ammo store towards it until they touch%s." % (", then press " + args["done"]["text"] if args.has("done") else "") if not Settings.pad
			else "Shells reach the guns by the lift shaft. Move to the ammo store, press {pick} to pick it up, carry it until it touches the lift, and press {pick} again.", picker)
	elif held == null:
		Hints.once("designer", "Your drawing board", "Pick a part from the shelf below and carry it to the ship. The numbers on the right show what it would change before you put it down." if not Settings.pad
			else "Press {parts} for parts, carry one to the ship and press {pick}. The numbers on the right show what it would change before you put it down.", picker)


func _first_steps(h: HeldPart) -> void:
	var k: String = Core.part(h.part)["kind"]
	if k == "ammo" and h.inside:
		if not Hints.seen("feed_guns"): # the first lesson of the campaign has said it already
			Hints.once("ammo", "Ammo and the lift", "Guns take their shots from the lift shaft. A store must touch the lift, or touch another store that does.", picker)
	elif k == "computer":
		Hints.once("computer", "Nobody aboard", "The largest computer flies the ship. Add a small one far from it as a backup: one unlucky hit should not end the fight.", picker)
	elif k == "shield_core":
		Hints.once("core", "Half a shield", "A core makes the strength. An emitter on each side carries it outside. You need both.", picker)
