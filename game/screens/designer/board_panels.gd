class_name DesignerPanels
extends DesignerBoard
## The drawing board's panels: where they go, what they say, and the next suggested part.

# ---- panels ----

func _build_panels() -> void:
	_left = UI.vbox(12)
	add_child(_left)
	deck_tabs = null
	_make_tabs()
	info = UI.info("", "")
	info.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left.add_child(info)
	if rules and not rules.is_free():
		rules_card = UI.slab(UI.YELLOW)
		rules_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		rules_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_left.add_child(rules_card)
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
	if args.has("until"):
		clock_card = UI.info("", "", UI.YELLOW)
		_left.add_child(clock_card)
		clock_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	for t in [["undo", "Undo", _undo, ""], ["redo", "Redo", _redo, ""],
			["fill", "Fill the rest", func() -> void: DesignSheets.autofill(self), "Let the yard finish the ship, in a style you choose. Nothing you placed is moved."],
			["orders", "Orders", func() -> void: DesignSheets.orders(self), "What the ship does at each range."],
			["power", "Shutdown list", func() -> void: DesignSheets.power(self), "What is switched off first when power runs short."],
			["computers", "Computers", func() -> void: DesignSheets.computers(self), "How smart is this ship? Choose the main computer and the backups."],
			["versions", "Versions", func() -> void: DesignSheets.versions(self), "Keep this version, compare it with an older one, or go back."],
			["more", "More", func() -> void: DesignSheets.more(self), "Name, copy, share, change hull, or clear the ship."]]:
		if t[0] == "versions" and not args.get("library", true):
			continue
		var b := UI.button(t[1], t[2], "Chip", t[3])
		tools[t[0]] = b
		bar.add_child(b)
	if App.has_screen("test_range") and args.get("library", true) and not args.get("range", false):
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
	picker.minimum_size_changed.connect(func() -> void: _place_panels.call_deferred())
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
	items.append(["all", "All" if UI.big_text() else "All decks"])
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
	var big := UI.big_text()
	var right_w := 330.0 * lerpf(1.0, k, 0.55 if big else 0.85)
	var bar: HFlowContainer = tools["bar"]
	# What is rarely needed waits under "More" when words are large.
	for t in ["power", "computers", "versions"]:
		if tools.has(t): tools[t].visible = not big
	for t in ["undo", "redo"]:
		tools[t].visible = not big or not tools[t].disabled
	var split := 0.5 if big else 0.41
	var tabs_w := v.x * split - UI.MARGIN
	bar.position = Vector2(v.x * (split + 0.01), 34)
	bar.size = Vector2(v.x * (0.99 - split) - UI.MARGIN, 0)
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
		_make_tabs()
		_refresh_all()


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


## Everything is saved as it happens; nothing asks "save changes?". Whoever sent the player here sees it too, in `into`.
func _keep() -> void:
	if not _changed:
		return
	_changed = false
	if args.get("library", true):
		model.id = Saves.put_design(model.design, model.id)
	# Coming back to this screen (from the settings, say) finds the ship as it was left.
	args["design"] = model.design.duplicate(true)
	args["id"] = model.id
	if args.has("into"):
		args["into"].merge({"design": model.design.duplicate(true), "id": model.id, "touched": true}, true)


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
		var refit: bool = args.get("done", {}).get("args", {}).get("ship", -1) >= 0
		var b := DesignModel.bill(model.design, args["stock"], _start_design if refit else {})
		var n := 0
		for k in b["short"]: n += b["short"][k]
		if refit and n == 0:
			line += "\nRefit: nothing to make"
		else: line += "\n%s, %s" % ["Refit" if b["hull"] == 0 else "Hull %d scrap" % b["hull"], "all parts in stock" if n == 0 else "%s to make for %d scrap" % [UI.count(n, "part"), b["make"]]]
	info.get_meta("body").text = line
	info.get_meta("body").visible = true
	for t in [["undo", model.can_undo(), model.undo_label()], ["redo", model.can_redo(), model.redo_label()]]:
		tools[t[0]].disabled = not t[1]
		UI.tip(tools[t[0]], t[2])
	if tools.has("done"):
		tools["done"].disabled = not model.check["buildable"] and not args["done"].get("back", false)
	if tools.has("test"):
		tools["test"].disabled = not model.check["buildable"]
	_rules_words()
	_preview()
	_fit_problems()
	_suggest()
	_contents()
	_deck_labels()
	App.refresh_hints()
	_layout.call_deferred()


## The limits, each with a mark that says whether this ship keeps to it.
func _rules_words() -> void:
	if rules_card == null:
		return
	for c in rules_card.get_children():
		rules_card.remove_child(c)
		c.queue_free()
	var v := UI.vbox(0)
	rules_card.add_child(v)
	v.add_child(UI.label("Rules here", "Head"))
	var lines := []
	if args.get("rules", {}).has("left"):
		var left: int = args["rules"]["left"]
		var cost: int = model.check["stats"]["scrap"]
		lines.append([cost <= left, "%s of %s scrap for this ship" % [UI.num(cost), UI.num(left)] if cost <= left else "%s scrap too dear" % UI.num(cost - left)])
	var kinds := DraftRules.kinds(model.design)
	for k in rules.without:
		lines.append([k not in kinds, "No " + DraftRules.kind_word(k)])
	for k in rules.needs:
		lines.append([k in kinds, "Must carry " + DraftRules.kind_word(k)])
	if rules.computers > 0:
		lines.append([kinds.count("computer") <= rules.computers, "At most " + UI.count(rules.computers, "computer")])
	if not rules.classes.is_empty():
		lines.append([rules.hull(model.hull()) == "", "Only " + " and ".join(rules.classes.map(func(c: String) -> String: return DraftRules.PLURAL[c]))])
	if rules.basics:
		lines.append([true, "Parts every yard has"])
	if rules.one_design:
		lines.append([true, "Every ship from this drawing"])
	for l in lines:
		var h := UI.hbox(8)
		h.add_child(UI.icon("ok" if l[0] else "stop", 16, UI.GOOD if l[0] else UI.BAD))
		h.add_child(UI.label(l[1], "Small"))
		v.add_child(h)
	rules_card.visible = not lines.is_empty()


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
	contents.visible = view.mode is String and view.mode == "all" and held == null and not UI.big_text()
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
		c.visible = not UI.big_text()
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


## An ammo store that feeds nothing, or -1.
func _cut_off_store() -> int:
	for i in model.design["inside"].size():
		if Core.part(model.design["inside"][i]["part"])["kind"] == "ammo" and i not in model.check.get("fed", []):
			return i
	return -1


## Where a cut-off ammo store could stand and feed the guns: the nearest place on its own deck. {} when there is none.
func _slide(i: int) -> Dictionary:
	var p: Dictionary = model.design["inside"][i]
	var free := Core.places(model.design, p["part"], p["deck"], p["rot"], i)
	var size := DesignModel.extent(p)
	var lift: Dictionary = model.hull()["lift"]
	var ends := [Rect2i(lift["x"], lift["z"], 1, 1)] # what a store has to touch
	for k: int in model.check.get("fed", []):
		var q: Dictionary = model.design["inside"][k]
		if q["deck"] == p["deck"]:
			ends.append(Rect2i(Vector2i(q["x"], q["z"]), DesignModel.extent(q)))
	var spots := free.keys().filter(func(a: Vector2i) -> bool: return free[a] == "" and ends.any(func(e: Rect2i) -> bool: return e.grow(1).intersects(Rect2i(a, size))))
	var from := Vector2i(p["x"], p["z"])
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	for a: Vector2i in spots:
		var d := model.design.duplicate(true)
		d["inside"][i] = DesignModel.placed(p["part"], p["deck"], a.x, a.y, p["rot"])
		if i in Core.check(d).get("fed", []): # corners do not count as touching
			return d["inside"][i]
	return {}


func _suggest() -> void:
	var s: Variant = Core.suggest(model.design)
	_suggestion = s if s is Dictionary else {}
	# A store that is there already is better moved than joined to the lift by another.
	if _suggestion.get("inside") and Core.part(_suggestion["inside"]["part"])["kind"] == "ammo" and _cut_off_store() >= 0:
		var to := _slide(_cut_off_store())
		if not to.is_empty():
			_suggestion = {"inside": to, "slide": _cut_off_store(), "why": "It does not reach the lift, so the guns get nothing. Press here to carry it there."}
	var part := ""
	if not _suggestion.is_empty():
		part = (_suggestion["inside"] if _suggestion["inside"] else _suggestion["outside"])["part"]
		if not _suggestion.has("slide") and model.barred(Core.part(part)) != "":
			_suggestion = {}
	next_card.visible = not _suggestion.is_empty() and held == null
	if _suggestion.is_empty():
		return
	var l := next_card.find_children("*", "Label", true, false)
	l[0].text = "Next: slide the ammo store" if _suggestion.has("slide") else "Next: " + Core.part(part)["name"].to_lower()
	l[1].text = _suggestion["why"]
	l[1].visible = UI.text_scale() < 1.3
	next_card.tooltip_text = "" if l[1].visible else _suggestion["why"]


## Where the pointer was when the suggested part was picked up.
var _offered_at := Vector2.INF

func _take_suggestion() -> void:
	_offered_at = Vector2.INF if Settings.pad else next_card.get_global_rect().get_center()
	if not Settings.pad and next_card.get_global_rect().has_point(get_viewport().get_mouse_position()):
		_offered_at = get_viewport().get_mouse_position()
	var s := _suggestion
	if s["inside"]:
		var p: Dictionary = s["inside"]
		set_mode(int(p["deck"]))
		pick_up(p["part"], p["rot"], s.get("slide"))
		_aim({"deck": p["deck"], "sq": Vector2i(p["x"], p["z"])})
		_cursor = {"deck": p["deck"], "sq": Vector2i(p["x"], p["z"])}
	else:
		pick_up(s["outside"]["part"], false, null)
		view.fly_to_mount(s["outside"]["mount"])
		view._frame()
		_cursor_mount = s["outside"]["mount"]
		_aim({"mount": s["outside"]["mount"]})
	_by_cursor = true
	if not s.has("slide"): # the lesson beside it says enough
		Hints.once("suggest", "Carried and ready", "The part is over the place that suits it. Put it down there, or carry it somewhere better.", picker)
