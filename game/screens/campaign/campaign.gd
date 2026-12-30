extends Screen
## The campaign between missions: the front line with its twelve missions, briefings, what a mission changed, and how it ends.
## args: {"debrief": what WarGame.finish_mission() gave} after a mission.

# Where each mission lies along the front line, as shares of the picture.
const SPOTS := [[0.10, 0.70], [0.165, 0.52], [0.245, 0.64], [0.325, 0.47], [0.40, 0.61], [0.47, 0.43], [0.545, 0.57], [0.615, 0.39], [0.69, 0.53], [0.755, 0.35], [0.83, 0.49], [0.90, 0.30]]

var view := {}
var _front: Control
var _nodes: Array[Button] = []
var _panel: Control
var _first: Control
var _speech: Speech
var _t := 0.0
var _rocks: Node3D
var _ships: Node3D


func open() -> void:
	add_child(Space.make({"sky": "front", "dust_energy": 0.62, "dust_tint": Vector3(1.12, 0.86, 0.72), "ambient": 0.34, "key": 2.0, "rim": 2.2, "planet_size": 0.0, "dust_turn": -0.22,
		"sun_dir": Vector3(0.5, -0.6, -0.6), "rim_dir": Vector3(-0.9, 0.0, -0.1)}))
	var cam := Camera3D.new()
	cam.fov = 36
	cam.position = Vector3(0, 0, 60)
	add_child(cam)
	_rocks = Node3D.new()
	add_child(_rocks)
	var r := RandomNumberGenerator.new()
	r.seed = 12
	for i in 34:
		var n := Models.make("rocks/asteroid_%d_low.glb" % (i % 8 + 1))
		var x := r.randf_range(-36, 36)
		n.position = Vector3(x, -3.0 + x * 0.17 + r.randfn(0, 4.0), r.randf_range(-14, 6))
		n.scale = Vector3.ONE * r.randf_range(0.3, 1.5)
		n.rotation = Vector3(r.randf(), r.randf(), r.randf()) * TAU
		_rocks.add_child(n)
	# White ships on the dark side, black ones out of the dust: the line runs between them.
	_ships = Node3D.new()
	_ships.visible = false
	add_child(_ships)
	for f in [["destroyer_lark", 5, Vector3(-23, 5.2, -12), 0.62, 1.0], ["corvette_wren", 3, Vector3(-15.5, 8.4, -20), 0.5, 1.0], ["cruiser_halberd", 7, Vector3(24, -8.6, -12), PI + 0.55, 0.9], ["destroyer_shrike", 11, Vector3(14.5, -10.6, -20), PI + 0.7, 1.0]]:
		var design: Variant = Core.draft(f[0], "balanced", [], f[1])
		if design == null:
			continue
		var ember: bool = f[2].x > 0.0
		var ship := Models.ship(design, ember)
		Models.plumes(ship, 0.8, ember)
		ship.position = f[2]
		ship.rotation = Vector3(0.12, f[3], 0)
		ship.scale = Vector3.ONE * f[4] * 0.55
		_ships.add_child(ship)
	var d: Variant = args.get("debrief")
	if d != null:
		args.erase("debrief")
		view = Core.campaign_view()
		_debrief(d)
		return
	if not WarGame.campaign_ready():
		if Core.error != "":
			UI.toast.call_deferred("Your campaign could not be opened. " + Core.error, "bad")
		if WarGame.campaign_found() != "":
			_offer_back()
		else:
			_begin_new()
		return
	_show_front()


func _process(dt: float) -> void:
	if not UI.still():
		_t += dt
		for i in _rocks.get_child_count():
			_rocks.get_child(i).rotation.y += dt * 0.02 * (1 + i % 3)


func music() -> String:
	return "" if view.get("_quiet", false) else "yard"


func first_focus() -> Control:
	return _first if is_instance_valid(_first) else App.first_focus_in(self)


func hints() -> Array:
	return [["ui_accept", "Choose"], ["go_back", "Back"]]


func _wipe() -> void:
	for c in [_front, _panel]:
		if is_instance_valid(c):
			c.queue_free()
	_ships.visible = false
	_nodes.clear()
	_front = null
	_panel = null
	_speech = null


# ---- a lost campaign ----

## The campaign's own file is gone, but a save of a mission still holds all of it.
func _offer_back() -> void:
	_wipe()
	var v := UI.vbox(14)
	_panel = v
	v.position = Vector2(UI.MARGIN + 24, 60)
	add_child(v)
	v.add_child(UI.label("Your campaign can be saved", "Huge"))
	v.add_child(UI.wrapped("Its own file cannot be read, but a save of your mission holds a sound copy of everything up to there. Get it back, and go on.", "Title", UI.HALYARD, 760))
	v.add_child(UI.spacer(8))
	var go := UI.button("Get my campaign back", func() -> void:
		if WarGame.campaign_rescue():
			UI.toast("Your campaign is back.", "good")
			_show_front()
		else:
			UI.toast(Core.error, "bad"), "Go")
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(go)
	var fresh := UI.button("Start a new one", _begin_new)
	fresh.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(fresh)
	v.add_child(UI.wrapped("If you start a new one, the old one is put aside. It stays under Load on this page.", "Small", UI.DIM, 760))
	_first = go
	await get_tree().process_frame
	if is_instance_valid(go) and _panel == v:
		go.grab_focus()


# ---- a new campaign ----

func _begin_new() -> void:
	_wipe()
	var v := UI.vbox(12)
	_panel = v
	v.position = Vector2(UI.MARGIN + 24, 60)
	add_child(v)
	v.add_child(UI.label("Campaign", "Huge"))
	v.add_child(UI.wrapped("Half the ships, one hauler full of drawings, and twelve missions along the front line. How hard should Ember think?", "Title", UI.HALYARD, 760))
	v.add_child(UI.spacer(8))
	for l in WarGame.LEVELS:
		var b := UI.vbox(-2)
		b.add_child(UI.label(l[1], "Title"))
		b.add_child(UI.wrapped(l[2], "Small", UI.DIM, 520 * UI.text_scale()))
		var c := UI.card(b, func() -> void:
			if WarGame.campaign_new(l[0]):
				view = Core.campaign_view()
				_brief()
			else:
				UI.toast(Core.error, "bad"), "Tab")
		c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(c)
		if l[0] == "journeyman":
			_first = c
	# A question may still be closing over this, and would take the focus with it.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(_first) and _panel == v:
		_first.grab_focus()


# ---- the front line ----

func _show_front() -> void:
	_wipe()
	_ships.visible = true
	view = Core.campaign_view()
	_front = Control.new()
	_front.set_anchors_preset(Control.PRESET_FULL_RECT)
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.draw.connect(_draw_front)
	add_child(_front)
	# On a panel: the dust behind is too bright for words.
	var plate := UI.slab()
	plate.position = Vector2(UI.MARGIN + 24, 36)
	_front.add_child(plate)
	var head := UI.vbox(0)
	plate.add_child(head)
	head.add_child(UI.label("The front line", "Big"))
	var over: bool = view["next"] >= view["count"]
	var act: int = clampi(_act(mini(view["next"], 11)), 0, 2)
	var card: Dictionary = view["book"]["acts"][act]
	head.add_child(UI.label(card["name"] if not over else "All twelve done", "Title", UI.HALYARD))
	head.add_child(UI.label(card["text"] if not over else _ending_title(), "Body", UI.DIM))
	for i in view["count"]:
		var m: Dictionary = view["missions"][i]
		var done: bool = i < view["next"]
		var now: bool = i == view["next"]
		var box := UI.hbox(8)
		if done:
			box.add_child(UI.icon("ok", 16, UI.GOOD))
		elif not now:
			box.add_child(UI.icon("lock", 14, UI.DIM))
		box.add_child(UI.label("%d  %s" % [i + 1, m["name"]] if done or now else str(i + 1), "Head" if now else "Small", UI.PANEL if now else (UI.TEXT if done else UI.DIM)))
		var b := UI.card(box, _choose.bind(i), "Go" if now else "Chip")
		_front.add_child(b)
		_nodes.append(b)
		if now:
			_first = b
	if over:
		_first = _nodes[11]
	var row := UI.hbox(10)
	row.name = "row"
	_front.add_child(row)
	if WarGame.campaign_settle() and Saves.exists("war_campaign"):
		var go := UI.button("Back to the mission", func() -> void: App.go("war", {"load": "war_campaign"}), "Go")
		row.add_child(go)
		_first = go
	row.add_child(UI.button("Load", func() -> void: WarSheets.loads(null, "campaign")))
	row.add_child(UI.button("New campaign", func() -> void:
		if await UI.confirm("Start a new campaign?", "This one is deleted when you choose a level, and cannot be had back. Saves you made yourself are kept, and so are your designs and drawings.", "Start again", "Keep this one", true):
			_begin_new()))
	row.add_child(UI.button("Main menu", App.home))
	if view["veterans"].size() > 0:
		var v := UI.info("Veterans", ", ".join(view["veterans"].slice(0, 6).map(func(s: Dictionary) -> String: return s["name"])))
		v.name = "vets"
		_front.add_child(v)
	get_viewport().size_changed.connect(_place_front)
	await get_tree().process_frame
	_place_front()
	if is_instance_valid(_first):
		_first.grab_focus()


func _act(i: int) -> int:
	return 0 if i < 4 else (1 if i < 8 else 2)


func _ending_title() -> String:
	for e in view["book"]["endings"]:
		if e["id"] == view["ending"]:
			return e["title"]
	return ""


func _place_front() -> void:
	if not is_instance_valid(_front) or _front.is_queued_for_deletion():
		return
	var v := get_viewport_rect().size
	for i in _nodes.size():
		var p := Vector2(SPOTS[i][0], SPOTS[i][1]) * v
		var s := _nodes[i].get_combined_minimum_size()
		_nodes[i].size = s
		_nodes[i].position = (p + Vector2(-s.x / 2.0, 16)).clamp(Vector2(10, 10), v - s - Vector2(10, 60))
	var row: Control = _front.get_node("row")
	row.position = Vector2(UI.MARGIN + 24, v.y - 60 - row.get_combined_minimum_size().y)
	if _front.has_node("vets"):
		var w: Control = _front.get_node("vets")
		w.position = Vector2(v.x - w.get_combined_minimum_size().x - UI.MARGIN, v.y - 60 - w.get_combined_minimum_size().y)
	_front.queue_redraw()


func _draw_front() -> void:
	var v := get_viewport_rect().size
	var pts := PackedVector2Array()
	for s in SPOTS:
		pts.append(Vector2(s[0], s[1]) * v)
	var n: int = view["next"]
	for i in pts.size() - 1:
		var on := i < n
		if on:
			_front.draw_line(pts[i], pts[i + 1], UI.HALYARD, 3.0, true)
		else:
			_front.draw_dashed_line(pts[i], pts[i + 1], Color(UI.EMBER, 0.75), 2.5, 13.0, true, true)
	for i in pts.size():
		var c := UI.HALYARD if i <= n else UI.EMBER
		var r := 11.0 if i == n else 8.0
		var d := PackedVector2Array([pts[i] + Vector2(0, -r), pts[i] + Vector2(r, 0), pts[i] + Vector2(0, r), pts[i] + Vector2(-r, 0)])
		_front.draw_colored_polygon(d, c if i < n or i == n else Color("120a06"))
		d.append(d[0])
		_front.draw_polyline(d, c, 2.0, true)
		if i == n:
			_front.draw_arc(pts[i], 20, 0, TAU, 40, Color.WHITE, 2.5, true)


func _choose(i: int) -> void:
	if i == view["next"]:
		if Saves.exists("war_campaign") and not WarGame.owed and not await UI.confirm("Start this mission again?", "You left it half done. Go back to it from the button below, or start it afresh.", "Start afresh", "Leave it"):
			return
		_brief()
	elif i < view["next"]:
		var d: Dictionary = view["done"][i]
		var s := UI.sheet(view["missions"][i]["name"], "Done in %s of map time" % UI.clock(d["t"]), UI.HALYARD, 560)
		s.body.add_child(UI.label("Ships lost: %d. Ships beaten: %d." % [d["ships_lost"], d["kills"]]))
		var m := Core.mission_map(d["id"])
		for o in m.get("objectives", []):
			# Some jobs come in two versions, by what was chosen before.
			var only: String = o["if"] if o.get("if") != null else ""
			if only != "" and view["flags"].has(only.trim_prefix("!")) == only.begins_with("!"):
				continue
			if o["id"] in d["optional"]:
				var h := UI.hbox(8)
				h.add_child(UI.icon("star", 18, UI.YELLOW))
				h.add_child(UI.wrapped(o["text"]))
				s.body.add_child(h)
		s.body.add_child(UI.button("Close", s.close, "Go"))
		s.show_up()
	else:
		UI.toast("Not yet. The missions come one after the other.")


# ---- the briefing ----

func _brief() -> void:
	_wipe()
	view = Core.campaign_view()
	var m: Variant = view["briefing"]
	if m == null:
		_show_front()
		return
	var act: Dictionary = view["book"]["acts"][clampi(m["act"] - 1, 0, 2)]
	var p := UI.slab()
	_panel = p
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 70; p.offset_right = -70; p.offset_top = 44; p.offset_bottom = -56
	add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	v.add_child(UI.label(act["name"], "Body", UI.HALYARD))
	v.add_child(UI.label(m["name"], "Big"))
	var cols := UI.hbox(34)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	_speech = Speech.make(m["brief"], 78)
	_speech.size_flags_stretch_ratio = 1.35
	cols.add_child(_speech)
	var side := UI.vbox(10)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sc := UI.scroll(side)
	cols.add_child(sc)
	side.add_child(MissionChart.make(m, 500))
	side.add_child(UI.wrapped(m["blurb"], "Head"))
	side.add_child(UI.wrapped(m["teaches"], "Body", UI.DIM))
	for i in m["objectives"].size():
		var o: Dictionary = m["objectives"][i]
		if o["shown"]:
			var h := UI.hbox(8)
			h.add_child(UI.icon("dot", 16, UI.YELLOW if o["main"] else UI.DIM))
			h.add_child(UI.wrapped(o["text"], "Body"))
			side.add_child(h)
	side.add_child(UI.label("Roughly %d to %d minutes. %s." % [m["minutes"], m["minutes_to"], WarGame.level_name(view["difficulty"])], "Small", UI.DIM))
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(UI.button("Not now", _show_front))
	var more := UI.button("Next line", func() -> void: _speech.next())
	row.add_child(more)
	var go := UI.button("Begin", _start, "Go")
	row.add_child(go)
	v.add_child(row)
	var end := func() -> void: more.disabled = true
	_speech.done.connect(end)
	_first = go
	go.grab_focus()


func _start() -> void:
	if WarGame.start_mission():
		UI.sound("launch")
		App.go("war", {"resume": true}, true)
	else:
		UI.toast(Core.error, "bad")


# ---- afterwards ----

func _debrief(d: Dictionary) -> void:
	_wipe()
	var won: bool = d["won"]
	Music.play("victory" if won else "defeat", "yard")
	view["_quiet"] = true
	var spec := Core.mission_map(d["mission"])
	var p := UI.slab(UI.HALYARD if won else UI.EMBER)
	_panel = p
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 70; p.offset_right = -70; p.offset_top = 44; p.offset_bottom = -56
	add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	v.add_child(UI.label("Mission done" if won else "Mission lost", "Body", UI.GOOD if won else UI.BAD))
	v.add_child(UI.label(spec.get("name", ""), "Big"))
	if d["why"] != "":
		v.add_child(UI.wrapped(d["why"], "Head"))
	if WarGame.owed:
		v.add_child(UI.wrapped("This result is not on the disk yet. The game tries again when you go on. Until it works, the mission's last save is kept.", "Body", UI.BAD))
	var cols := UI.hbox(34)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	_speech = Speech.make(d["lines"], 78)
	_speech.size_flags_stretch_ratio = 1.2
	cols.add_child(_speech)
	var side := UI.vbox(10)
	cols.add_child(UI.scroll(side))
	for o in d["objectives"]:
		var h := UI.hbox(8)
		var done: bool = o["state"] == "done"
		h.add_child(UI.icon("ok" if done else "close", 18, UI.GOOD if done else UI.DIM))
		h.add_child(UI.wrapped(o["text"], "Body", UI.TEXT if done else UI.DIM))
		side.add_child(h)
	var t: Dictionary = d["tally"]
	side.add_child(UI.wrapped("Battles won: %d of %d. Ships beaten: %d. Ships lost: %d. Wrecks brought home: %d." % [t["won"], t["fought"], t["kills"], t["ships_lost"], t["salvaged"]], "Body", UI.DIM))
	if not d["veterans"].is_empty() and won:
		side.add_child(UI.wrapped("Coming with you: " + ", ".join(d["veterans"]), "Body"))
	if not d["unlocked"].is_empty():
		side.add_child(UI.label("New drawings", "Title", UI.COMPUTER))
		var f := UI.flow(10)
		side.add_child(f)
		for k in d["unlocked"]:
			for c in _unlock_cards(k):
				f.add_child(c)
	var row := UI.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_END
	var more := UI.button("Next line", func() -> void: _speech.next())
	more.disabled = d["lines"].size() < 2
	_speech.done.connect(func() -> void: more.disabled = true)
	row.add_child(UI.button("The front line", _show_front))
	row.add_child(more)
	var go: Button
	if d["ending"] != null:
		go = UI.button("How it ends", func() -> void: _ending(d["ending"]), "Go")
	elif won:
		go = UI.button("Next mission", _brief, "Go")
	else:
		go = UI.button("Try again", _brief, "GoEmber")
	row.add_child(go)
	v.add_child(row)
	_first = go
	go.grab_focus.call_deferred()
	if won and not d["unlocked"].is_empty():
		get_tree().create_timer(1.2).timeout.connect(func() -> void: UI.sound("medal"))


## A card for each hull or part this unlock brings: its picture and what it is good for.
static func _unlock_cards(key: String) -> Array:
	var out := []
	for x in Core.catalog["hulls"] + Core.catalog["inside"] + Core.catalog["outside"]:
		if x.get("unlock") != key:
			continue
		var p := UI.slab(UI.COMPUTER)
		var h := UI.hbox(12)
		h.add_child(HullShape.make(x["id"], UI.COMPUTER, 96) if x.has("decks") else Thumbs.rect(x["id"], 72))
		var v := UI.vbox(0)
		v.add_child(UI.label(x["name"] + (" " + x["class"] if x.has("decks") else ""), "Head"))
		v.add_child(UI.wrapped(x["blurb"], "Small", UI.DIM, 250 * UI.text_scale()))
		h.add_child(v)
		p.add_child(h)
		out.append(p)
	return out


func _ending(e: Dictionary) -> void:
	App.go("ending", {"ending": e}, true)


func on_back() -> bool:
	if is_instance_valid(_panel) and not _panel.is_queued_for_deletion() and WarGame.campaign_ready():
		_show_front()
		return true
	return false


# ---- for scripted pictures ----

func dev_debrief(won := true) -> void:
	WarGame.campaign_new("journeyman")
	view = Core.campaign_view()
	var spec := Core.mission_map("kiln")
	_debrief({"won": won, "mission": "kiln", "why": "" if won else "Slip Four is lost, and there is nowhere left to go.", "lines": spec["debrief"], "objectives": spec["objectives"].map(func(o: Dictionary) -> Dictionary: return {"text": o["text"], "state": "done" if o["main"] and won else "failed"}),
		"tally": {"won": 3, "fought": 4, "kills": 6, "ships_lost": 2, "salvaged": 3}, "veterans": ["Stubborn", "Second Watch"], "unlocked": spec["rewards"] if won else [], "ending": null})
