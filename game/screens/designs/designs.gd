extends Screen
## Every ship the player has drawn, and the yard's own. Open, copy, delete, start new, or open a code.
## args: `pick`: {"text": "Build", "go": "war", "args": {..}} turns "Open" into choosing a design for another screen.

var _list: HFlowContainer
var _tab := "mine"
var _tabs: Control
var _rig: Node3D
var _cam: Camera3D
var _cards: Control
## How far the ship on show reaches from its middle, plume and all.
var _reach := 1.0
var _shown := {}
var _t := 0.0


func open() -> void:
	add_child(Space.make({"sky": "clear", "dust_energy": 1.0, "rim": 1.8, "key": 2.0, "shadow_far": 90.0}))
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 7, 46)
	cam.rotation = Vector3(-0.15, 0, 0)
	add_child(cam)
	_rig = Node3D.new()
	add_child(_rig)
	_cam = cam
	var v := UI.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 60; v.offset_right = -60; v.offset_top = 36; v.offset_bottom = -52
	add_child(v)
	var head := UI.flow()
	var t := UI.label("Your designs" if not args.has("pick") else "Choose a design", "Big")
	head.add_child(t)
	v.add_child(head)
	var row := UI.flow()
	row.add_child(UI.button("New ship", _new, "Go"))
	row.add_child(UI.button("Open a code", _code))
	if not args.has("pick"):
		row.add_child(UI.button("Share", func() -> void: App.go("workshop"), "Tab", "Codes and files, for ships, fleets and battles."))
	v.add_child(row)
	if Saves.design_list().is_empty():
		_tab = "yard" # somebody new sees ships, not an empty shelf
	if not Core.stock_designs().is_empty():
		_tabs = UI.tabs([["mine", "Yours"], ["yard", "The yard's"]], _tab, func(id: String) -> void:
			_tab = id
			_fill())
		v.add_child(_tabs)
	_list = UI.flow(14)
	var sc := UI.scroll(_list)
	# The right of the picture belongs to the ship being looked at.
	sc.size_flags_horizontal = Control.SIZE_FILL
	sc.size_flags_stretch_ratio = 0.5 if UI.big_text() else 0.62
	var split := UI.hbox(0)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(sc)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.size_flags_stretch_ratio = 0.5 if UI.big_text() else 0.38
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(gap)
	v.add_child(split)
	_cards = sc
	Saves.designs_changed.connect(_fill)
	_fill()


func close() -> void:
	Saves.designs_changed.disconnect(_fill)


## Puts a ship on show beside the list.
func _show(d: Dictionary) -> void:
	if d == _shown:
		return
	_shown = d
	for c in _rig.get_children():
		c.queue_free()
	var n := Models.ship(d)
	Models.plumes(n, 0.35)
	_rig.add_child(n)
	var points := PackedVector3Array()
	var turn := _rig.global_transform.affine_inverse()
	for g: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var box := g.get_aabb()
		if g.name == "plume": # drawn shorter than it is, by how hard the engine works
			box = AABB(Vector3(box.position.x * 0.6, box.position.y, box.position.z), Vector3(box.size.x * 0.6, box.size.y, box.size.z))
		for i in 8:
			points.append(turn * g.global_transform * box.get_endpoint(i))
	# It turns about the middle of what is seen, so that bow and plume reach equally far.
	var all := AABB(points[0] if not points.is_empty() else Vector3.ZERO, Vector3.ZERO)
	for p in points:
		all = all.expand(p)
	var middle := Vector3(all.get_center().x, 0, all.get_center().z)
	n.position -= middle
	_reach = 1.0
	for p in points:
		_reach = maxf(_reach, (p - middle).length())


## The part of the picture that belongs to the ship, from left to right.
func stage() -> Vector2:
	return Vector2(_cards.get_global_rect().end.x + 16.0, get_viewport_rect().size.x - 16.0)


## Stands the ship in the middle of its part of the picture, small enough to turn there without going behind the cards.
func _fit() -> void:
	var view := get_viewport_rect().size
	var far := _cam.position.length()
	var half := tan(deg_to_rad(_cam.fov / 2.0)) * view.x / view.y
	var to := (stage() / view.x * 2.0 - Vector2.ONE) * half # both edges, as slopes from the camera
	var mid := (to.x + to.y) / 2.0
	_cam.h_offset = -mid * far
	var room := minf(atan(to.y) - atan(mid), atan(mid) - atan(to.x))
	_rig.scale = Vector3.ONE * clampf(sin(maxf(room, 0.02)) * far * sqrt(1.0 + mid * mid) / _reach, 0.05, 1.0)


func _process(dt: float) -> void:
	if not UI.still():
		_t += dt
	_rig.rotation = Vector3(0.12, 0.6 + _t * 0.12, 0.0)
	_fit()


func music() -> String:
	return "yard"


func _fill() -> void:
	_fill_cards()
	var all: Array = Core.stock_designs().map(func(x: Dictionary) -> Dictionary: return x["design"]) if _tab == "yard" else Saves.design_list().map(func(x: Dictionary) -> Dictionary: return x["design"])
	if all.is_empty():
		_shown = {}
		for c in _rig.get_children():
			c.queue_free()
	else:
		_show(all[0])


func _fill_cards() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _tab == "yard":
		for s in Core.stock_designs():
			if s["unlock"] == null or s["unlock"] in Saves.profile["unlocks"]:
				_list.add_child(_card(s["design"], "", s["about"]))
		return
	var mine := Saves.design_list()
	if mine.is_empty():
		_list.add_child(UI.info("Nothing drawn yet", "Start a new ship. The yard can finish it for you if you get stuck."))
	for e in mine:
		_list.add_child(_card(e["design"], e["id"], "Last changed " + DesignSheets.when(e["time"])))


func _card(d: Dictionary, id: String, about: String) -> Control:
	var p := UI.slab()
	p.custom_minimum_size.x = 440 * UI.text_scale()
	var v := UI.vbox(6)
	p.add_child(v)
	p.mouse_entered.connect(_show.bind(d))
	var c := Core.check(d)
	var s: Dictionary = c["stats"]
	var h := Core.hull(d["hull"])
	var top := UI.hbox(8)
	top.add_child(UI.label(d["name"], "Title"))
	if id != "" and Saves.design_entry(id).get("star", false):
		top.add_child(UI.icon("star", 20, UI.YELLOW))
	v.add_child(top)
	v.add_child(UI.label("%s, %s hull" % [h["class"].capitalize(), h["name"]], "Small"))
	v.add_child(UI.wrapped(about, "Small", UI.DIM))
	var r := UI.hbox(16)
	for b in [["Aim", s["aim"] / 100.0], ["Guns", (s["firepower"][0] + s["firepower"][1] + s["firepower"][2]) / 3.0 / 160.0], ["Shield", s["shield"] / 300.0]]:
		var q := UI.vbox(2)
		q.add_child(UI.label(b[0], "Small", UI.DIM))
		var bar := Bar.make(UI.COMPUTER if b[0] == "Aim" else UI.HALYARD, 110)
		bar.value = b[1]
		q.add_child(bar)
		r.add_child(q)
	v.add_child(r)
	var state := UI.hbox(6)
	state.add_child(UI.icon("ok" if c["buildable"] else "warn", 18, UI.GOOD if c["buildable"] else UI.BAD))
	state.add_child(UI.label("Ready. Costs %s scrap" % UI.num(s["scrap"]) if c["buildable"] else "Not finished", "Small"))
	v.add_child(state)
	var row := UI.flow(8)
	if args.has("pick"):
		var b := UI.button(args["pick"]["text"], func() -> void:
			var a: Dictionary = args["pick"].get("args", {}).duplicate()
			a["design"] = d
			a["design_id"] = id
			App.go(args["pick"]["go"], a, true), "GoComputer")
		b.disabled = not c["buildable"]
		row.add_child(b)
	if id != "":
		row.add_child(UI.button("Open", func() -> void: App.go("designer", {"id": id}), "Chip"))
	row.add_child(UI.button("Copy" if id != "" else "Work on a copy", func() -> void:
		var n: Dictionary = d.duplicate(true)
		n["name"] = DesignSheets.copy_name(d["name"])
		var made := Saves.put_design(n)
		if id == "":
			App.go("designer", {"id": made})
		else:
			UI.toast("Copied as the %s." % n["name"], "good"), "Chip"))
	if id != "":
		var star: bool = Saves.design_entry(id).get("star", false)
		row.add_child(UI.button("Unstar" if star else "Star", func() -> void:
			Saves.star_design(id, not star), "Chip", "Starred ships stand first, here and wherever a ship is chosen."))
		row.add_child(UI.button("Delete", func() -> void:
			if await UI.confirm("Delete the %s?" % d["name"], "Its kept versions go with it.", "Delete it", "Keep it", true):
				var gone := Saves.delete_design(id)
				UI.toast("The %s is gone." % d["name"], "info", "Bring it back", func() -> void:
					Saves.profile["designs"][id] = gone
					Saves.touch()
					Saves.designs_changed.emit()), "Chip"))
	v.add_child(row)
	for b in row.get_children():
		b.focus_entered.connect(_show.bind(d))
	return p


func _new() -> void:
	var s := UI.sheet("Pick a hull", "You can change it later.", UI.HALYARD, 1140)
	s.body.add_child(HullPicker.make("", func(id: String) -> void:
		s.close()
		App.go("designer", {"hull": id})))
	s.show_up()


func _code() -> void:
	var s := UI.sheet("Open a code", "Paste a code that starts with SD1.", UI.HALYARD, 820)
	DesignSheets.open_code(s, func(d: Dictionary) -> void:
		s.close()
		App.go("designer", {"id": Saves.put_design(d)}))
	s.show_up()
