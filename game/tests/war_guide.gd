extends "res://tests/war_play.gd"
## Help by difficulty, the shapes for the two sides, the Foreman's room, and two pages of the drawing board. SMOKE=war_guide tools/smoke.sh


func guide() -> void:
	await _next_steps()
	await _marks()
	await _room()
	await _board()
	await _lesson()
	await _notes()
	await _on_show()
	_slider()


## An Apprentice is always told what to do next, and following it gets on with the job; nobody else is told.
func _next_steps() -> void:
	for m: String in ["clocking_off", "slip_four", "finders", "kiln", "dust_rules", "dead_weight", "marked_drawings", "two_kettles", "foreman", "night_shift", "short_commons", "the_crucible"]:
		await App.go("war", {"rehearse": {"mission": m, "level": "apprentice"}})
		await dev.frames(3)
		var n := WarGuide.next(App.screen)
		ok(n.get("text", "") != "" and not n["text"].contains("%"), "an Apprentice is told what to do first in %s" % m)
		if m == "short_commons":
			ok("Keep bringing stock from Kiln" in n["text"], "and in Short Commons the line names the order that fills the yard")
	await App.go("war", {"rehearse": {"mission": "finders", "level": "journeyman"}})
	await dev.frames(3)
	ok(WarGuide.next(App.screen).is_empty(), "a Journeyman is not")
	for l in [["journeyman", true], ["master", false], ["foreman", false]]:
		WarGame.difficulty = l[0]
		Hints.forget()
		Settings.set_v("play/hints", true)
		ok(Hints.once("map_wreck", "Wreck", "Words.") == l[1], "small notes %s a %s" % ["are for" if l[1] else "are not for", l[0]])
		UI.close_notes()
		ok(Hints.once("map_move", "Move", "Words."), "how to move is said to a %s" % l[0])
		UI.close_notes()
	Settings.set_v("play/hints", false)


func _marks() -> void:
	var was: bool = Settings.get_v("access/marks")
	for on in [true, false]:
		Settings.set_v("access/marks", on)
		await App.go("war", {"rehearse": {"mission": "slip_four"}})
		await dev.frames(4)
		var seen := App.screen.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SideMark and n.is_visible_in_tree())
		ok(seen.is_empty() != on, "with side marks %s the map %s them" % ["on" if on else "off", "shows" if on else "has none of"])
	Settings.set_v("access/marks", was)


func _room() -> void:
	for option in 2:
		await App.go("war", {"rehearse": {"mission": "night_shift"}})
		await dev.frames(3)
		var w := App.screen
		w.dev_room()
		await dev.frames(4)
		ok(w.room != null and UI.top_sheet() == null, "the choice is made in the room itself")
		ok(w.on_back() and w.room != null, "backing out does not dodge the question")
		await push(Core.mission_map("night_shift")["choices"][0]["options"][option][0])
		ok(await until(func() -> bool: return w.room == null and not w.busy), "and after answer %d the map goes on" % (option + 1))


func _board() -> void:
	ok(NumbersPanel.words(NumbersPanel.values(Core.check(Core.new_design("Bare", "corvette_wren")))["shots"], "secs") == "–", "an unarmed ship has no time its shots last")
	for outside in [false, true]:
		PartSizes.open(outside)
		await dev.frames(3)
		var words: Array = UI.top_sheet().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		ok(("15 tubes" if outside else "400") in words, "the page of sizes shows what the largest give")
		UI.close_sheets()
		await dev.frames(2)


func _note_up() -> Control:
	for n: Control in UI._note_layer.get_children():
		if not n.is_queued_for_deletion():
			return n
	return null


func _note_says(words: String) -> bool:
	return _note_up() != null and _note_up().find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == words)


## The first lesson: the note, the panel and the ship all speak of the one store, and nothing is said twice.
func _lesson() -> void:
	Settings.set_v("play/hints", true)
	Hints.forget()
	await App.go("war", {"rehearse": {"mission": "clocking_off"}})
	await dev.frames(3)
	WarTeach.fix_guns(App.screen)
	ok(await on_screen("designer"), "the job opens the drawing board")
	await dev.frames(6)
	var d := App.screen
	var i: int = d._cut_off_store()
	var parts: int = d.model.design["inside"].size()
	ok(i >= 0 and _note_says("Slide the ammo to the lift"), "the note says to slide the store")
	ok(d.next_card.visible and dev.find_button("Next: slide the ammo store") != null, "and so does the panel")
	await push("Next: slide the ammo store")
	ok(d.held != null and d.held.from is int and d.held.from == i and d.held.fits and d._would_feed(), "pressing it carries that store to where it feeds the guns")
	d.put_down()
	await dev.frames(6)
	ok(d._cut_off_store() < 0 and d.model.design["inside"].size() == parts, "put down there, the guns are fed and nothing was added")
	ok(_note_up() == null, "and the lesson is not given again")
	ok(dev.find_button("Next: slide the ammo store") == null, "the panel has moved on")
	# Where there is nowhere to slide it, the panel offers what the yard would add.
	var jam := Core.new_design("Jam", "destroyer_lark")
	jam["inside"] = [DesignModel.placed("ammo_s", 0, 2, 2, false)]
	d.model.replace_all("jam", jam)
	ok(not d._slide(0).is_empty(), "a small store can slide too")
	for x: Vector2i in Core.places(jam, "fuel_s", 0, false):
		if Core.cannot_place(jam, DesignModel.placed("fuel_s", 0, x.x, x.y, false)) == "":
			jam["inside"].append(DesignModel.placed("fuel_s", 0, x.x, x.y, false))
	d.model.replace_all("jam", jam)
	ok(d._slide(0).is_empty(), "but not on a full deck")
	# Somebody who never had the lesson is told about the lift, and the note does not follow to the outside.
	Hints.forget()
	d.model.replace_all("bare", Core.new_design("Bare", "destroyer_lark"))
	d.set_mode(0, true)
	d.pick_up("ammo_s", false, null)
	d._aim({"deck": 0, "sq": Vector2i(2, 2)})
	d.put_down()
	await dev.frames(4)
	ok(_note_says("Ammo and the lift"), "a first ammo store elsewhere brings the note about the lift")
	d.set_mode(1, true)
	await dev.frames(1)
	ok(_note_up() != null, "which stays from deck to deck")
	d.set_mode("outside", true)
	await dev.frames(1)
	ok(_note_up() == null, "and goes on the Outside page")
	Settings.set_v("play/hints", false)


## Teaching notes on the map keep off the edge of the picture and off the panels.
func _notes() -> void:
	Settings.set_v("play/hints", true)
	for a: Dictionary in [{"size": "small"}, {"mission": "clocking_off"}, {"mission": "slip_four"}, {"mission": "finders"}]:
		Hints.forget()
		await App.go("war", {"rehearse": a})
		await dev.frames(4)
		var w := App.screen
		UI.close_notes()
		if a.get("mission") == "clocking_off":
			Hints.once("map_move", "Sending a squad", "Right-click where the squad should go. Right-click a ship, a wreck or a base to deal with it. Press {map_order} for every order there is.", w.hud._squads, WarTeach.in_sight.bind(w))
		else:
			WarTeach.look(w)
		await dev.frames(5)
		var n := _note_up()
		var where: String = a.get("mission", "a conquest")
		ok(n != null and _note_says("Sending a squad"), "a note on the map in %s" % where)
		if n == null:
			continue
		var r := Rect2(n.position, n.size)
		var view := get_viewport().get_visible_rect().size
		ok(r.position.x >= UI.MARGIN and r.end.x <= view.x - UI.MARGIN and r.position.y >= 8 and r.end.y <= view.y - 8, "it keeps off the edges in %s: %s" % [where, r])
		for c: Control in w.hud.solid():
			if is_instance_valid(c) and c.is_visible_in_tree() and c.size.x > 1.0:
				ok(not c.get_global_rect().grow(8).intersects(r), "and off the panel %s in %s: %s, %s" % [c.name, where, c.get_global_rect(), r])
		UI.close_notes()
	Settings.set_v("play/hints", false)


## Your designs: the ship on show, whichever way it turns, stays between the cards and the edge.
func _on_show() -> void:
	await App.go("designs")
	await dev.frames(4)
	var s := App.screen
	var still: bool = Settings.get_v("access/reduced_motion")
	Settings.set_v("access/reduced_motion", true) # turned by hand below
	for hull: String in Core.hulls:
		s._show(Core.draft(hull, {"carrier": "carrier", "bomber": "bomber", "hauler": "hauler"}.get(Core.hull(hull)["class"], "balanced"), [], 3))
		await dev.frames(2)
		var room: Vector2 = s.stage()
		var from := INF
		var to := -INF
		for turn in 16:
			s._t = turn * TAU / 16.0 / 0.12
			s._process(0.0)
			for g: MeshInstance3D in s._rig.get_child(-1).find_children("*", "MeshInstance3D", true, false):
				var box := g.get_aabb()
				for i in 8:
					var p := box.get_endpoint(i)
					if g.name == "plume":
						p.x *= 0.52 # at the thrust it is shown with
					var x: float = s._cam.unproject_position(g.global_transform * p).x
					from = minf(from, x)
					to = maxf(to, x)
		ok(from >= room.x - 1.0 and to <= room.y + 1.0, "the %s keeps to its side of the picture: %d to %d of %d to %d" % [hull, from, to, room.x, room.y])
		ok(to - from > (room.y - room.x) * 0.5, "and fills it: %d wide" % (to - from))
	Settings.set_v("access/reduced_motion", still)


## The knob of a slider reaches both ends of its track.
func _slider() -> void:
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		var im: Image = UI.theme.get_icon(n, "HSlider").get_image()
		ok(im.get_used_rect().size == im.get_size(), "%s has no empty edge that would hold it short of the end" % n)
