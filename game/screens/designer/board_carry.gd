class_name DesignerCarry
extends DesignerPanels
## The drawing board's views, and a part in hand: picking up, aiming, putting down, taking out.

# ---- views ----

func set_mode(m: Variant, at_once := false) -> void:
	if held:
		var want_out := not held.inside
		if (m is String and m == "outside") != want_out:
			UI.toast("Put down the %s first." % Core.part(held.part)["name"].to_lower(), "bad")
			UI.select_tab(deck_tabs, view.mode)
			return
	if (m is String and m == "outside") != view.is_outside():
		UI.close_notes() # what was said about a deck means nothing out here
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
