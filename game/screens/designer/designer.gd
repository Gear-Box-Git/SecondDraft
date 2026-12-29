extends Screen
## The drawing board.
## args: `design` (Dictionary) or `id` (library) or `hull` (start empty); all optional.
##   `stock`: {scrap, parts: {part id: count}} shows what is short.
##   `done`: {"text": "Build it", "go": "war", "args": {..}} adds a button that goes there with `design` and `design_id` added to args.

var model := DesignModel.new()
var view: ShipView
var held: HeldPart
## Squares where the held part can go, per deck: deck -> {Vector2i: reason or ""}.
var _places := {}
var _target := {} # {deck, sq (anchor)} or {mount}
var _hover_part := -1
var _hover_mount := ""
var _cursor := {"deck": 0, "sq": Vector2i.ZERO}
var _cursor_mount := ""
var _by_cursor := false # last pointed with keys or a gamepad
var _mouse_down := Vector2.INF
var _drag := "" # "", "orbit", "carry"
var _press_part: Variant = null
var _start_design := {}
var _changed := false
var _suggestion := {}
var _eyed := ""
var _framed := Vector4.ZERO

var board: Control
var overlay: DesignOverlay
var picker: PartPicker
var numbers: NumbersPanel
var problems: ProblemsPanel
var note: Callout # says what the held part would do here
var hover_note: Callout
var labels: Array[Callout] = [] # the concept's call-outs on the lifted decks
var deck_tabs: HFlowContainer
var info: PanelContainer
var contents: PanelContainer
var next_card: Button
var bin: PanelContainer
var tools := {}
var _left: VBoxContainer
var _right: VBoxContainer
var _right_scroll: ScrollContainer
var _bottom: VBoxContainer


func open() -> void:
	var d: Variant = args.get("design")
	var id: String = args.get("id", "")
	if d == null and id != "" and not Saves.design_entry(id).is_empty():
		d = Saves.design_entry(id)["design"]
	if d == null:
		var hull: String = args.get("hull", "destroyer_lark")
		d = Core.new_design(Core.ship_name(Saves.design_list().map(func(e: Dictionary) -> String: return e["design"]["name"])), hull)
	model.open_design(d, id)
	_start_design = model.design.duplicate(true)
	model.changed.connect(_on_changed)

	view = ShipView.new()
	add_child(view)
	board = Control.new()
	board.name = "Board"
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.focus_mode = Control.FOCUS_ALL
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


# ---- panels ----

func _build_panels() -> void:
	_left = UI.vbox(12)
	add_child(_left)
	deck_tabs = null
	_make_tabs()
	info = UI.info("", "")
	info.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left.add_child(info)
	next_card = UI.card(_next_content(), _take_suggestion, "Chip", "")
	next_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left.add_child(next_card)

	contents = UI.slab()
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(contents)

	_right = UI.vbox(12)
	_right.alignment = BoxContainer.ALIGNMENT_BEGIN
	_right_scroll = UI.scroll(_right)
	_right_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_right_scroll)
	var bar := UI.flow(8)
	bar.alignment = FlowContainer.ALIGNMENT_END
	add_child(bar)
	for t in [["undo", "Undo", _undo, ""], ["redo", "Redo", _redo, ""],
			["fill", "Fill the rest", func() -> void: DesignSheets.autofill(self), "Let the yard finish the ship, in a style you choose. Nothing you placed is moved."],
			["orders", "Orders", func() -> void: DesignSheets.orders(self), "What the ship does at each range."],
			["power", "Shutdown list", func() -> void: DesignSheets.power(self), "What is switched off first when power runs short."],
			["computers", "Computers", func() -> void: DesignSheets.computers(self), "How smart is this ship? Choose the main computer and the backups."],
			["versions", "Versions", func() -> void: DesignSheets.versions(self), "Keep this version, compare it with an older one, or go back."],
			["more", "More", func() -> void: DesignSheets.more(self), "Name, copy, share, change hull, or clear the ship."]]:
		var b := UI.button(t[1], t[2], "Chip", t[3])
		tools[t[0]] = b
		bar.add_child(b)
	if App.has_screen("test_range"):
		var t := UI.button("Test fire", _test_fire, "ChipEmber", "Try this ship on the test range. It costs nothing.")
		tools["test"] = t
		bar.add_child(t)
	if args.has("done"):
		var t := UI.button(args["done"]["text"], _done, "GoComputer")
		tools["done"] = t
		bar.add_child(t)
	tools["bar"] = bar
	numbers = NumbersPanel.make()
	_right.add_child(numbers)
	problems = ProblemsPanel.new()
	problems.go_to.connect(_go_to_problem)
	_right.add_child(problems)

	_bottom = PartPicker.new()
	picker = _bottom
	picker.setup(model, args.get("stock"))
	picker.picked.connect(func(part: String) -> void:
		picker.set_meta("last", part)
		pick_up(part, false, null))
	picker.eyed.connect(func(part: String) -> void:
		_eyed = part
		if held == null: _preview())
	add_child(picker)
	bin = UI.info("Drop here to take it out", "", UI.EMBER)
	bin.visible = false
	bin.mouse_filter = Control.MOUSE_FILTER_STOP
	bin.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and held and not e.pressed or (e is InputEventMouseButton and e.pressed and held):
			remove_held())
	add_child(bin)


func _make_tabs() -> void:
	if deck_tabs:
		deck_tabs.queue_free()
		_left.remove_child(deck_tabs)
	var items := []
	var decks: Array = model.hull()["decks"]
	for k in range(decks.size() - 1, -1, -1):
		items.append([k, decks[k]["name"]])
	items.append(["all", "All decks"])
	items.append(["outside", "Outside"])
	deck_tabs = UI.tabs(items, view.mode, func(m: Variant) -> void: set_mode(m))
	_left.add_child(deck_tabs)
	_left.move_child(deck_tabs, 0)


func _layout() -> void:
	_place_panels()
	# Wrapping rows only know their height once they know their width.
	await get_tree().process_frame
	if is_inside_tree():
		_place_panels()


func _place_panels() -> void:
	if not is_inside_tree():
		return
	var v := get_viewport_rect().size
	var k: float = UI.text_scale()
	var right_w := 330.0 * lerpf(1.0, k, 0.85)
	var bar: HFlowContainer = tools["bar"]
	var tabs_w := v.x * 0.4
	bar.position = Vector2(v.x * 0.42, 34)
	bar.size = Vector2(v.x * 0.58 - UI.MARGIN, 0)
	var bar_h := bar.get_combined_minimum_size().y
	_left.position = Vector2(UI.MARGIN, 30)
	_left.size = Vector2(tabs_w, 0)
	_right_scroll.position = Vector2(v.x - UI.MARGIN - right_w, 34 + maxf(bar_h, 40 * k) + 14)
	_right_scroll.size = Vector2(right_w, v.y - _right_scroll.position.y - 46)
	picker.reset_size()
	var pick_w := v.x - UI.MARGIN * 2 - right_w - 24
	picker.fit(pick_w)
	picker.size = Vector2(pick_w, 0)
	var ph := picker.get_combined_minimum_size().y
	picker.position = Vector2(UI.MARGIN, v.y - ph - 46)
	bin.position = picker.position
	bin.size = Vector2(pick_w, ph)
	contents.reset_size()
	contents.position = Vector2(UI.MARGIN, picker.position.y - contents.size.y - 14)
	var lifted: bool = view.mode is String and view.mode == "all"
	# The list of decks gives way when large words leave no room for it.
	contents.modulate.a = 1.0 if contents.position.y > _left.position.y + _left.get_combined_minimum_size().y + 6 else 0.0
	var beside := maxf(info.size.x * 0.8, contents.size.x * contents.modulate.a * 0.6)
	view.margins = Vector4(UI.MARGIN + (clampf(beside, 150, v.x * 0.24) if lifted else 0.0), 104 if lifted else 140, right_w + UI.MARGIN + 10 + (120.0 if lifted else 0.0), ph + (50 if lifted else 60))
	if view.margins != _framed:
		_framed = view.margins
		view._frame()
	_right.set_meta("room", _right_scroll.size.y)
	_fit_problems()


func _fit_problems() -> void:
	var room: float = _right.get_meta("room", 700.0) - numbers.get_combined_minimum_size().y - 90
	problems.show_problems(model.check.get("problems", []), maxf(80.0, room))


func _on_setting(k: String) -> void:
	if k == "access/text_scale":
		await get_tree().process_frame
		_layout()


func _on_device(pad: bool) -> void:
	_by_cursor = pad
	App.refresh_hints()
	if pad and held == null and get_viewport().gui_get_focus_owner() == null:
		board.grab_focus()


# ---- refresh ----

func _on_changed(what: String) -> void:
	_changed = true
	if what == "undo" and held:
		cancel_held(true)
	view.rebuild()
	_refresh_all()
	_keep()


## Everything is saved as it happens; nothing asks "save changes?".
func _keep() -> void:
	if _changed:
		model.id = Saves.put_design(model.design, model.id)
		_changed = false


func _refresh_all() -> void:
	var h := model.hull()
	if picker.model.hull()["id"] != get_meta("hull", ""):
		set_meta("hull", h["id"])
		_make_tabs()
		picker.side = ""
		picker.show_side(view.is_outside())
	info.get_meta("title").text = "The %s, %s hull" % [model.design["name"], h["class"]]
	var s: Dictionary = model.check["stats"]
	var line := ""
	if view.is_outside():
		line = "Outside: %d of %d mounts filled" % [s["mounts_used"], s["mounts_total"]]
	elif view.mode is int:
		line = "%s deck: %s free" % [h["decks"][view.mode]["name"], UI.count(_free(view.mode), "square")]
	else:
		line = "%d decks, %s free, nobody aboard" % [h["decks"].size(), UI.count(s["squares_total"] - s["squares_used"], "square")]
	if args.get("stock") is Dictionary:
		var b := DesignModel.bill(model.design, args["stock"])
		var n := 0
		for k in b["short"]: n += b["short"][k]
		line += "\nHull %d scrap, %s" % [b["hull"], "all parts in stock" if n == 0 else "%s to make for %d scrap" % [UI.count(n, "part"), b["make"]]]
	info.get_meta("body").text = line
	info.get_meta("body").visible = true
	for t in [["undo", model.can_undo(), model.undo_label()], ["redo", model.can_redo(), model.redo_label()]]:
		tools[t[0]].disabled = not t[1]
		UI.tip(tools[t[0]], t[2])
	if tools.has("done"):
		tools["done"].disabled = not model.check["buildable"]
	if tools.has("test"):
		tools["test"].disabled = not model.check["buildable"]
	_preview()
	_fit_problems()
	_suggest()
	_contents()
	_deck_labels()
	App.refresh_hints()
	_layout.call_deferred()


func _free(deck: int) -> int:
	var d: Dictionary = model.hull()["decks"][deck]
	var n := -1 # the lift
	for w in d["widths"]:
		n += w
	for p in model.design["inside"]:
		if p["deck"] == deck:
			var e := DesignModel.extent(p)
			n -= e.x * e.y
	return n


func _contents() -> void:
	contents.visible = view.mode is String and view.mode == "all" and held == null
	if not contents.visible:
		return
	for c in contents.get_children():
		contents.remove_child(c)
		c.queue_free()
	var v := UI.vbox(0)
	var decks: Array = model.hull()["decks"]
	for k in range(decks.size() - 1, -1, -1):
		var seen := []
		var list: Array = model.design["inside"].filter(func(p: Dictionary) -> bool: return p["deck"] == k)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Core.part(a["part"])["mass"] > Core.part(b["part"])["mass"])
		for p in list:
			var w := DesignOverlay.kind_word(p["part"])
			if w == "Computer":
				w = "Main computer" if model.check.get("main") == model.design["inside"].find(p) else "Backup computer"
			if w not in seen:
				seen.append(w)
		var words := ", ".join(seen.slice(0, 4)).to_lower() + ("" if seen.size() <= 4 else " and more")
		v.add_child(UI.label(decks[k]["name"] + " deck", "Head"))
		v.add_child(UI.label(words.left(1).to_upper() + words.substr(1) if words != "" else "Empty", "Small"))
	contents.add_child(v)


## Call-outs with lines on the lifted decks, as in the concept: main computer, ammo, lift.
func _deck_labels() -> void:
	for l in labels:
		l.queue_free()
	labels.clear()
	if not (view.mode is String and view.mode == "all") or held:
		return
	var h := model.hull()
	var list := [] # [deck, title, body, tint, filled, aim]
	var main: Variant = model.check.get("main")
	if main != null:
		var p: Dictionary = model.design["inside"][main]
		var k := Core.part(p["part"])
		list.append([p["deck"] + 0.5, "Main computer", "%s, %d by %d" % [UI.size_word(k["size"]), k["w"], k["d"]], UI.COMPUTER, true, func() -> Vector2: return view.screen(view.part_point(main))])
	var fed: Array = model.check.get("fed", [])
	if not fed.is_empty():
		list.append([model.design["inside"][fed[0]]["deck"], "Ammo", "Next to the lift", UI.EMBER, false, func() -> Vector2: return view.screen(view.part_point(fed[0]))])
	list.append([-1, "Lift shaft", "Same square on every deck", UI.EMBER, false, func() -> Vector2: return view.screen(view.deck_point(0, Vector2(h["lift"]["x"], h["lift"]["z"]), 0.1))])
	# Highest deck first, so the lines do not cross.
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in list.size():
		var e: Array = list[i]
		var c := Callout.make(e[1], e[2], e[3], e[4])
		var place := [0.24, 0.5, 0.78] if list.size() == 3 else ([0.4, 0.78] if list.size() == 2 else [0.78])
		c.spot = func() -> Vector2:
			return Vector2(_right_scroll.position.x - c.panel.size.x - 16, minf(picker.position.y * place[i], picker.position.y - c.panel.size.y - 12))
		c.aim = e[5]
		# With very large words the ship needs the room more.
		c.visible = picker.position.y > 500.0 or UI.text_scale() < 1.3
		add_child(c)
		move_child(c, overlay.get_index() + 1)
		labels.append(c)


## Shows what the held part, or the card being looked at, would change.
func _preview() -> void:
	var next := {}
	if held:
		var d := _with_held()
		if not d.is_empty():
			next = Core.check(d)
	elif _eyed != "":
		var d := _with_part(_eyed)
		if not d.is_empty():
			next = Core.check(d)
	numbers.show_check(model.check, next)


## The design with this part added somewhere sensible, only for its numbers.
func _with_part(part: String) -> Dictionary:
	var d := model.design.duplicate(true)
	if Core.inside.has(part):
		var l: Dictionary = model.hull()["lift"]
		var k := Core.part(part)
		# Beside the lift, so ammo counts as fed.
		d["inside"].append(DesignModel.placed(part, 0, l["x"] - k["w"], l["z"], false))
		return d
	for want_empty in [true, false]:
		for m in model.hull()["mounts"]:
			if (DesignModel.on_mount(d, m["id"]) == "") == want_empty and Core.cannot_mount(d, m["id"], part) == "":
				DesignModel.fit(d, m["id"], part)
				return d
	return {}


func _with_held() -> Dictionary:
	if held.inside:
		if _target.is_empty() or not held.fits:
			if held.from != null:
				return {}
			return _with_part(held.part)
		var d := model.design.duplicate(true)
		var p := DesignModel.placed(held.part, _target["deck"], _target["sq"].x, _target["sq"].y, held.rot)
		if held.from != null:
			d["inside"][held.from] = p
		else:
			d["inside"].append(p)
		return d
	if _target.has("mount") and held.fits:
		var d := model.design.duplicate(true)
		DesignModel.fit(d, _target["mount"], held.part, held.from if held.from != null else "")
		return d
	return {} if held.from != null else _with_part(held.part)


# ---- suggestion ----

func _next_content() -> Control:
	var h := UI.hbox(10)
	h.add_child(UI.icon("hint", 22, UI.COMPUTER))
	var v := UI.vbox(-2)
	v.add_child(UI.label("", "Head"))
	v.add_child(UI.wrapped("", "Small", UI.DIM, 330))
	h.add_child(v)
	return h


func _suggest() -> void:
	var s: Variant = Core.suggest(model.design)
	_suggestion = s if s is Dictionary else {}
	next_card.visible = not _suggestion.is_empty() and held == null
	if _suggestion.is_empty():
		return
	var part: String = (_suggestion["inside"] if _suggestion["inside"] else _suggestion["outside"])["part"]
	var l := next_card.find_children("*", "Label", true, false)
	l[0].text = "Next: " + Core.part(part)["name"].to_lower()
	l[1].text = _suggestion["why"]
	l[1].visible = UI.text_scale() < 1.3
	next_card.tooltip_text = "" if l[1].visible else _suggestion["why"]


func _take_suggestion() -> void:
	var s := _suggestion
	if s["inside"]:
		var p: Dictionary = s["inside"]
		set_mode(int(p["deck"]))
		pick_up(p["part"], p["rot"], null)
		_aim({"deck": p["deck"], "sq": Vector2i(p["x"], p["z"])})
		_cursor = {"deck": p["deck"], "sq": Vector2i(p["x"], p["z"])}
	else:
		pick_up(s["outside"]["part"], false, null)
		view.fly_to_mount(s["outside"]["mount"])
		view._frame()
		_cursor_mount = s["outside"]["mount"]
		_aim({"mount": s["outside"]["mount"]})
	_by_cursor = true
	Hints.once("suggest", "Carried and ready", "The part is over the place that suits it. Put it down there, or carry it somewhere better.")


# ---- views ----

func set_mode(m: Variant, at_once := false) -> void:
	if held:
		var want_out := not held.inside
		if (m is String and m == "outside") != want_out:
			UI.toast("Put down the %s first." % Core.part(held.part)["name"].to_lower(), "bad")
			UI.select_tab(deck_tabs, view.mode)
			return
	view.show_mode(m, at_once)
	UI.select_tab(deck_tabs, m)
	picker.show_side(view.is_outside())
	_point_nowhere()
	if m is int:
		_cursor["deck"] = m
		if not DesignModel.has_square(model.hull(), m, _cursor["sq"].x, _cursor["sq"].y):
			_cursor["sq"] = Vector2i(model.hull()["lift"]["x"], model.hull()["lift"]["z"])
	if held:
		_load_places()
		_light()
	_refresh_all()


func _step_deck(d: int) -> void:
	var order: Array = range(view.decks.size())
	order.append("outside")
	if held:
		order.erase("outside")
		if not held.inside:
			return
	var i := order.find(view.mode)
	if i < 0:
		i = 0 if d < 0 else order.size() - 2
	set_mode(order[clampi(i + d, 0, order.size() - 1)])


func _go_to_problem(p: Dictionary) -> void:
	UI.close_notes()
	if held:
		cancel_held()
	if p["inside"] != null:
		view.fly_to_inside(p["inside"])
		var part: Dictionary = model.design["inside"][p["inside"]]
		var e := DesignModel.extent(part)
		set_mode_quiet(int(part["deck"]))
		_cursor = {"deck": part["deck"], "sq": Vector2i(part["x"], part["z"]) + (e - Vector2i.ONE) / 2}
		view.fly_to_inside(p["inside"])
		_hover_part = p["inside"]
	elif p["mount"] != null:
		set_mode_quiet("outside")
		view.fly_to_mount(p["mount"])
		_cursor_mount = p["mount"]
		_hover_mount = p["mount"]
	else:
		# Nowhere in the ship: open the shelf, list or sheet that solves it.
		var shelf: String = {"no_computer": "computer", "no_backup": "computer", "no_engine": "engine", "slow": "engine", "no_power": "generator", "power_short": "generator",
			"no_fuel": "fuel", "silent_guns": "ammo", "ammo_short": "ammo", "no_core": "shield_core"}.get(p["code"], "")
		var out: String = {"no_emitter": "emitter", "unarmed": "gun"}.get(p["code"], "")
		if p["code"] == "power_order":
			DesignSheets.power(self)
			return
		if shelf != "":
			if view.is_outside():
				set_mode(_roomiest())
			picker.choose(shelf)
		elif out != "":
			set_mode("outside")
			picker.choose(out)
		_layout.call_deferred()
		if Settings.pad or _by_cursor:
			picker.focus_cards()
	UI.toast(p["fix"])
	_show_hover()


func set_mode_quiet(m: Variant) -> void:
	if str(view.mode) != str(m) or picker.side == "":
		set_mode(m)


func _roomiest() -> int:
	var best := 0
	for k in view.decks.size():
		if _free(k) > _free(best):
			best = k
	return best


# ---- carrying ----

func pick_up(part: String, turned: bool, from: Variant) -> void:
	if held:
		cancel_held(true)
	UI.close_notes()
	var inside := Core.inside.has(part)
	var start := Vector3.ZERO
	if from is int:
		var p: Dictionary = model.design["inside"][from]
		start = view.part_point(from) - Vector3(0, 0.5, 0)
		view.decks[p["deck"]].parts[from].visible = false
	elif from is String:
		start = view.mounts[from]["node"].global_position
		view.mounts[from]["part"].visible = false
		view.mounts[from]["ring"].visible = true
	held = HeldPart.make(part, turned, from)
	if inside and view.is_outside():
		set_meta("carry", held)
		var h := held
		held = null
		set_mode(_roomiest())
		held = h
	elif not inside and not view.is_outside():
		var h := held
		held = null
		set_mode("outside")
		held = h
	add_child(held)
	if from != null:
		held.jump_to(start)
	overlay.skip = from if from is int else -1
	_load_places()
	_target = {}
	bin.visible = from != null
	picker.modulate.a = 0.0 if from != null else 1.0
	hover_note.visible = false
	next_card.visible = false
	UI.sound("part_pick")
	App.rumble(0.2, 0.0, 0.06)
	if from is int:
		var p: Dictionary = model.design["inside"][from]
		_aim({"deck": p["deck"], "sq": Vector2i(p["x"], p["z"])})
	elif from is String:
		_aim({"mount": from})
	elif Settings.pad or _by_cursor:
		if inside:
			_aim({"deck": _cursor["deck"] if view.mode is String else view.mode, "sq": _cursor["sq"] - (_size() - Vector2i.ONE) / 2})
		else:
			_aim({"mount": _best_mount()})
			view.face(view.mounts[_target["mount"]]["node"].basis.y)
	else:
		_point(get_viewport().get_mouse_position())
	if Settings.pad:
		board.grab_focus()
	_contents()
	_deck_labels()
	App.refresh_hints()


func _size() -> Vector2i:
	return DesignModel.extent({"part": held.part, "rot": held.rot})


func _load_places() -> void:
	_places.clear()
	if held == null or not held.inside:
		return
	for k in view.decks.size():
		if not view.mode is int or view.mode == k:
			_places[k] = Core.places(model.design, held.part, k, held.rot, held.from if held.from is int else -1)


func _best_mount() -> String:
	var at := view.screen(held.position) if held else Vector2.ZERO
	var best := ""
	var score := INF
	for id: String in view.mounts:
		var why := Core.cannot_mount(model.design, id, held.part)
		var s := view.screen(view.mounts[id]["node"].global_position).distance_to(at) * 0.001
		s += 100.0 if why != "" else 0.0
		s += 5.0 if view.mounts[id]["node"].global_basis.y.dot(view.to_cam()) < 0.1 else 0.0 # round the far side
		s += 10.0 if DesignModel.on_mount(model.design, id) != "" and id != held.from else 0.0
		s -= {"S": 0, "M": 1, "L": 2}[view.mounts[id]["info"]["size"]] * 0.5 if why == "" else 0.0
		if s < score:
			score = s
			best = id
	return best


## Points the held part at a place: {deck, sq} (its corner square), {mount}, or {} for nowhere (then `loose` is where it floats).
func _aim(t: Dictionary, loose := Vector3.ZERO) -> void:
	var before := _target
	_target = t
	if held.inside:
		if t.is_empty():
			held.goal = loose
			held.set_fit(false, "Carry it over a deck")
		else:
			var p := DesignModel.placed(held.part, t["deck"], t["sq"].x, t["sq"].y, held.rot)
			held.goal = view.decks[t["deck"]].global_position + DesignModel.part_pos(model.hull(), p) * Vector3(1, 0, 1) + Vector3(0, HeldPart.LIFT, 0)
			var why: String = _places.get(t["deck"], {}).get(t["sq"], "It would stick out through the hull.")
			held.set_fit(why == "", why)
	else:
		if t.is_empty():
			held.goal = loose
			held.face_like(("starboard" if view.to_cam().z >= 0 else "port") if Models.is_side_part(held.part) else "top")
			held.set_fit(false, _where_it_goes(held.part))
			held.model3d.wash(UI.NOFIT, 0.0)
		else:
			var n: Node3D = view.mounts[t["mount"]]["node"]
			held.goal = n.global_position + n.global_basis.y * (1.6 if loose == Vector3.ZERO else 0.0)
			if loose != Vector3.ZERO:
				held.goal = loose
			held.face_like(view.mounts[t["mount"]]["info"]["face"])
			var why := Core.cannot_mount(model.design, t["mount"], held.part)
			held.set_fit(why == "", why)
	if before != t:
		if held.fits and not t.is_empty() and before != {}:
			UI.sound("hover", -6.0)
		_light()
		_preview()
	_note()


static func _where_it_goes(part: String) -> String:
	var f: Array = Core.part(part)["faces"]
	var size: String = Core.part(part)["size"]
	var where := "any" if f.size() == 4 else ("a side" if "port" in f else "a top or bottom")
	return "Drop on %s mount%s" % [where, {"S": "", "M": ", medium or larger", "L": ", large"}[size]]


func _note() -> void:
	note.visible = true
	var k := Core.part(held.part)
	var tint := UI.COMPUTER if held.fits else UI.EMBER
	if note.accent != tint:
		note.accent = tint
		note.panel.theme_type_variation = "FillComputer" if held.fits else "FillEmber"
	var body := held.why
	if held.fits:
		body = "Fits here, " + UI.count(k["w"] * k["d"], "square") if held.inside else "Fits here"
		if not held.inside:
			var there := DesignModel.on_mount(model.design, _target["mount"])
			if there != "" and _target["mount"] != held.from:
				body = "Takes the place of the " + Core.part(there)["name"].to_lower()
		elif k["kind"] == "ammo":
			body += ", feeds the guns" if _would_feed() else ". Too far from the lift to feed guns"
	note.words(k["name"], body)
	note.spot = func() -> Vector2:
		var up := view.screen(held.position + Vector3(0, 0.9, 0))
		var s := note.panel.size
		if held.inside:
			return Vector2(up.x - s.x * 0.5, up.y - s.y - 44)
		var p := view.screen(held.position)
		var gap := view.screen(held.position + view.cam.global_basis.x * held.reach).distance_to(p) + 22.0
		var edge := _right_scroll.position.x - 14.0 - s.x
		return Vector2(p.x + gap, p.y - s.y * 0.4) if p.x + gap < edge else Vector2(minf(p.x - s.x * 0.5, edge), p.y + gap)
	if held.inside:
		note.aim = Callable()
	else:
		note.aim = func() -> Variant:
			var id: String = _target.get("mount", "")
			if id == "":
				id = _best_mount()
			return view.screen(view.mounts[id]["node"].global_position) if Core.cannot_mount(model.design, id, held.part) == "" else null
	note.queue_redraw()


func _would_feed() -> bool:
	var d := _with_held()
	var i: int = held.from if held.from is int else d["inside"].size() - 1
	return i in Core.check(d).get("fed", [])


## Lights every square the part could cover faintly, and the squares under it strongly, blue or red.
func _light() -> void:
	if held == null:
		for d in view.decks:
			d.light({})
		for id: String in view.mounts:
			view.set_ring(id, UI.BLUE, 2.2)
			view.mounts[id]["ring"].visible = DesignModel.on_mount(model.design, id) == ""
		return
	if not held.inside:
		for id: String in view.mounts:
			var ok := Core.cannot_mount(model.design, id, held.part) == ""
			var here: bool = _target.get("mount", "") == id
			view.set_ring(id, UI.FIT if ok else UI.NOFIT, (5.0 if here else 2.4) if ok else (2.0 if here else 0.35))
			view.mounts[id]["ring"].visible = ok or here or DesignModel.on_mount(model.design, id) == ""
		return
	var s := _size()
	for k in view.decks.size():
		var lit := {}
		for a: Vector2i in _places.get(k, {}):
			if _places[k][a] == "":
				for x in s.x:
					for z in s.y:
						lit[a + Vector2i(x, z)] = [UI.FIT, 0.16, false]
		if _target.get("deck", -1) == k:
			for x in s.x:
				for z in s.y:
					var q: Vector2i = _target["sq"] + Vector2i(x, z)
					if view.decks[k].has(q.x, q.y):
						lit[q] = [UI.FIT if held.fits else UI.NOFIT, 0.85, not held.fits]
		view.decks[k].light(lit)


func rotate_held() -> void:
	if held == null or not held.inside:
		return
	var k := Core.part(held.part)
	var before := _size()
	held.turn()
	if k["w"] != k["d"]:
		_load_places()
	UI.sound("hover")
	if not _target.is_empty():
		# Turn about the middle, not the corner.
		_aim({"deck": _target["deck"], "sq": _target["sq"] + (before - _size()) / 2})
	_light()
	_preview()


func put_down() -> void:
	if held == null:
		return
	if _target.is_empty() or not held.fits:
		UI.sound("error")
		App.rumble(0.0, 0.4, 0.12)
		_nudge(note.panel)
		if _target.is_empty():
			UI.toast(held.why, "bad")
		return
	var h := held
	var t := _target
	var again := h.from == null and Input.is_key_pressed(KEY_SHIFT)
	_drop_held()
	if h.inside:
		var p := DesignModel.placed(h.part, t["deck"], t["sq"].x, t["sq"].y, h.rot)
		var i: int
		if h.from is int:
			i = h.from
			if model.design["inside"][i] == p:
				view.refresh_parts()
			else:
				model.move(i, p)
		else:
			model.place(p)
			i = model.design["inside"].size() - 1
		_land(view.decks[p["deck"]].parts[i], maxf(0.3, h.position.y - view.decks[p["deck"]].global_position.y), h.part, view.part_point(i) - Vector3(0, 0.5, 0))
	else:
		if h.from != null and h.from == t["mount"]:
			view.refresh_parts()
		else:
			model.mount(t["mount"], h.part, h.from if h.from != null else "")
		_land(view.mounts[t["mount"]]["part"], 1.3, h.part, view.mounts[t["mount"]]["node"].global_position)
	h.queue_free()
	_light()
	if h.inside:
		_cursor = {"deck": t["deck"], "sq": t["sq"] + (DesignModel.extent({"part": h.part, "rot": h.rot}) - Vector2i.ONE) / 2}
	else:
		_cursor_mount = t["mount"]
	_first_steps(h)
	if again:
		pick_up(h.part, h.rot, null)
	elif Settings.pad:
		board.grab_focus()


static func _seat_sound(part: String) -> String:
	return "part_seat_" + {"S": "s", "M": "m"}.get(Core.part(part)["size"], "l") if Core.inside.has(part) else "mount_bolt"


func _land(node: PartModel, height: float, part: String, at: Vector3) -> void:
	node.visible = true
	var big: bool = Core.part(part)["size"] in ["L", "long"]
	node.clunk(height, func() -> void:
		UI.sound(_seat_sound(part))
		view.shake(1.0 if big else 0.45)
		App.rumble(0.3, 0.9 if big else 0.5, 0.14)
		var s := Sparks.new()
		view.add_child(s)
		s.burst(at, (node.global_basis * node.out()).normalized(), 1.5 if big else 0.8))


func _nudge(c: Control) -> void:
	if UI.still():
		return
	c.pivot_offset = c.size / 2.0
	var t := c.create_tween()
	for r in [0.03, -0.025, 0.012, 0.0]:
		t.tween_property(c, "rotation", r, 0.045)


## Lets go of the held part without touching the ship.
func _drop_held() -> void:
	remove_child(held)
	held = null
	_target = {}
	note.visible = false
	bin.visible = false
	picker.modulate.a = 1.0
	overlay.skip = -1
	overlay.cursor = {}
	view.gantry.load_at = null
	App.refresh_hints.call_deferred()


## Puts it back where it came from, or away.
func cancel_held(quiet := false) -> void:
	if held == null:
		return
	var h := held
	_drop_held()
	h.queue_free()
	view.refresh_parts()
	_light()
	if h.from is int and not quiet:
		var p: Dictionary = model.design["inside"][h.from]
		view.decks[p["deck"]].parts[h.from].clunk(0.5, func() -> void: UI.sound(_seat_sound(h.part), -6.0))
	_refresh_all()


func remove_held() -> void:
	if held == null:
		return
	var h := held
	_drop_held()
	h.queue_free()
	UI.sound("part_remove")
	if h.from is int:
		model.remove(h.from)
	elif h.from is String:
		model.unmount(h.from)
	else:
		_refresh_all()
	_light()
	if h.from != null:
		UI.toast("Took out the %s." % Core.part(h.part)["name"].to_lower(), "info", "Undo", _undo)


func _remove_hovered() -> void:
	if held:
		remove_held()
	elif _hover_part >= 0:
		var name: String = Core.part(model.design["inside"][_hover_part]["part"])["name"].to_lower()
		var i := _hover_part
		_point_nowhere()
		UI.sound("part_remove")
		model.remove(i)
		UI.toast("Took out the %s." % name, "info", "Undo", _undo)
	elif _hover_mount != "" and DesignModel.on_mount(model.design, _hover_mount) != "":
		var name: String = Core.part(DesignModel.on_mount(model.design, _hover_mount))["name"].to_lower()
		UI.sound("part_remove")
		model.unmount(_hover_mount)
		UI.toast("Took off the %s." % name, "info", "Undo", _undo)


func _undo() -> void:
	cancel_held(true)
	var s := model.undo()
	if s != "":
		UI.toast("Undone: %s." % (s.left(1).to_lower() + s.substr(1)))


func _redo() -> void:
	cancel_held(true)
	var s := model.redo()
	if s != "":
		UI.toast("Done again: %s." % (s.left(1).to_lower() + s.substr(1)))


# ---- pointing ----

func _point(at: Vector2) -> void:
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
		if y < 130:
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
	elif e.is_action_pressed("test_fire") and tools.has("test") and not tools["test"].disabled: _test_fire()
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
	_keep()
	App.go("test_range", {"design": model.design.duplicate(true), "design_id": model.id})


func _done() -> void:
	_keep()
	var a: Dictionary = args["done"].get("args", {}).duplicate()
	a["design"] = model.design.duplicate(true)
	a["design_id"] = model.id
	App.go(args["done"]["go"], a, true)


# ---- first-time teaching ----

func _teach() -> void:
	if held == null:
		Hints.once("designer", "Your drawing board", "Pick a part from the shelf below and carry it to the ship. The numbers on the right show what it would change before you put it down." if not Settings.pad
			else "Press X for parts, carry one to the ship and press A. The numbers on the right show what it would change before you put it down.", picker)


func _first_steps(h: HeldPart) -> void:
	var k: String = Core.part(h.part)["kind"]
	if k == "ammo" and h.inside:
		Hints.once("ammo", "Ammo and the lift", "Guns take their shots from the lift shaft. A store must touch the lift, or touch another store that does.")
	elif k == "computer":
		Hints.once("computer", "Nobody aboard", "The largest computer flies the ship. Add a small one far from it as a backup: one unlucky hit should not end the fight.")
	elif k == "shield_core":
		Hints.once("core", "Half a shield", "A core makes the strength. An emitter on each side carries it outside. You need both.")
