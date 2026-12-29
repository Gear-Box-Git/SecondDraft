extends Screen
## Setting up a Conquest war, going back to one, and what is said when one is over.
## args: {"over": {won, why, tally, t, ember}} after a war.

var setup := {"size": "medium", "density": 0.5, "faction": "halyard", "seed": 1, "wealth": 1.0}
var level := "journeyman"
var _panel: Control
var _chart: Control
var _first: Control
var _ship: Node3D
var _t := 0.0
var _env: Label


func open() -> void:
	add_child(Space.make({"sky": "front", "dust_turn": -0.25, "dust_energy": 0.66, "dust_tint": Vector3(1.1, 0.88, 0.76), "key": 2.1, "rim": 2.0, "planet_size": 0.5, "sun_dir": Vector3(0.45, -0.6, -0.66), "rim_dir": Vector3(-0.95, 0.05, 0.1), "shadow_far": 90.0}))
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 2.5, 58)
	cam.h_offset = -11.0
	add_child(cam)
	randomize()
	setup["seed"] = randi() % 9000 + 1000
	setup.merge(Saves.profile["campaign"].get("conquest", {}), true)
	setup["seed"] = randi() % 9000 + 1000
	level = Saves.profile["campaign"].get("conquest_level", level)
	var o: Variant = args.get("over")
	if o != null:
		args.erase("over")
		setup["faction"] = "ember" if o["ember"] else "halyard"
		_show_ship()
		_over(o)
	else:
		_show_ship()
		_form()


func _process(dt: float) -> void:
	if _ship and not UI.still():
		_t += dt
		_ship.rotation = Vector3(0.06, 0.5 + sin(_t * 0.12) * 0.1, 0.03)


func music() -> String:
	return "" if is_instance_valid(_panel) and _panel.has_meta("over") else "yard"


func first_focus() -> Control:
	return _first


func hints() -> Array:
	return [["ui_accept", "Choose"], ["go_back", "Back"]]


func _ember() -> bool:
	return setup["faction"] == "ember"


func _show_ship() -> void:
	if _ship:
		_ship.queue_free()
	var d: Variant = Core.draft("cruiser_bastion" if _ember() else "destroyer_lark", "gunline", [], 4)
	if d == null:
		return
	_ship = Models.ship(d, _ember())
	Models.plumes(_ship, 0.6, _ember())
	_ship.position = Vector3(0, 9.6, 0) # above the chart, clear of it
	_ship.rotation = Vector3(0.06, 0.5, 0.03)
	add_child(_ship)


func _form() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
	var k := "Ember" if _ember() else ""
	var tint := UI.EMBER if _ember() else UI.HALYARD
	var v := UI.vbox(12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 64; v.offset_top = 34; v.offset_bottom = -52; v.offset_right = -64
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = v
	add_child(v)
	var head := UI.slab(tint)
	head.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var hv := UI.vbox(0)
	head.add_child(hv)
	v.add_child(head)
	hv.add_child(UI.label("Conquest", "Big"))
	hv.add_child(UI.wrapped("Take every base, or leave the other side without one for five minutes.", "Body", tint, 700))
	var cols := UI.hbox(26)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var form := UI.vbox(12)
	var p := UI.slab(tint)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.add_child(form)
	cols.add_child(p)
	var line := func(words: String, tip: String, c: Control) -> void:
		var h := UI.hbox(14)
		var l := UI.label(words)
		l.custom_minimum_size.x = 170 * UI.text_scale()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(c)
		UI.tip(c, tip)
		form.add_child(h)
	var side := UI.tabs([["halyard", "Halyard"], ["ember", "Ember"]], setup["faction"], func(id: String) -> void:
		setup["faction"] = id
		_show_ship()
		_form.call_deferred(), "Tab" + k)
	line.call("Your side", "Both have the same hulls, parts and starting stock.", WarSheets.in_row(side))
	line.call("Map", "A small belt holds three to five bases, a large one a dozen or so.", UI.stepper([["small", "Small, a quick war"], ["medium", "Medium"], ["large", "Large, a long one"]], setup["size"], _put.bind("size"), 330))
	line.call("Belt", "How much of it is rocks, dust, ice and old wrecks.", UI.stepper([[0.2, "Mostly open"], [0.5, "Mixed"], [0.85, "Thick with rocks and dust"]], setup["density"], _put.bind("density"), 330))
	line.call("Stock at the start", "The same for both sides.", UI.stepper([[0.5, "Lean"], [1.0, "Normal"], [2.0, "Rich"]], setup["wealth"], _put.bind("wealth"), 330))
	line.call("The other side", "How often and how far ahead it thinks. It never cheats.", UI.stepper(WarGame.LEVELS.map(func(l: Array) -> Array: return [l[0], l[1]]), level, func(id: String) -> void:
		level = id
		_env.text = WarGame.level_words(id, "Halyard" if _ember() else "Ember"), 330))
	_env = UI.wrapped(WarGame.level_words(level, "Halyard" if _ember() else "Ember"), "Small", UI.DIM, 480 * UI.text_scale())
	form.add_child(_env)
	var seed_row := UI.hbox(8)
	var num := UI.label(str(setup["seed"]), "Num")
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seed_row.add_child(num)
	seed_row.add_child(UI.button("Another", func() -> void:
		setup["seed"] = randi() % 9000 + 1000
		num.text = str(setup["seed"])
		_draw_chart(), "Chip" + k))
	seed_row.add_child(UI.button("Type one", func() -> void:
		var t := await UI.ask_text("Map number", str(setup["seed"]), "Use it", 9)
		if t.is_valid_int() and int(t) > 0:
			setup["seed"] = int(t)
			num.text = t
			_draw_chart()
		elif t != "":
			UI.toast("A map number has only digits.", "bad"), "Chip" + k))
	line.call("Map number", "The same number always gives the same belt.", seed_row)
	var row := UI.hbox(10)
	var go := UI.button("Start", _start, "Go" + k)
	row.add_child(go)
	if Saves.exists("war_conquest"):
		row.add_child(UI.button("Go on with the last one", func() -> void: App.go("war", {"load": "war_conquest"}), "Tab" + k))
	row.add_child(UI.button("Load", func() -> void: WarSheets.loads(null, "conquest"), "Tab" + k))
	form.add_child(row)
	_first = go
	var gap := UI.spacer()
	cols.add_child(gap)
	_chart = UI.vbox(4)
	_chart.size_flags_vertical = Control.SIZE_SHRINK_END
	cols.add_child(_chart)
	_draw_chart()
	go.grab_focus()


func _put(id: Variant, key: String) -> void:
	setup[key] = id
	_draw_chart()


## The belt as it will be, bases and all: Conquest hides nothing before it starts except who will do what.
func _draw_chart() -> void:
	for c in _chart.get_children():
		_chart.remove_child(c)
		c.queue_free()
	var m := Core.conquest_map(setup)
	if m.is_empty():
		_chart.add_child(UI.label(Core.error))
		return
	for b in m["bases"]:
		b["known"] = b["side"] == 0
	var c := MissionChart.make(m, 470)
	if _ember():
		c.set_meta("ember", true)
	_chart.add_child(c)
	_chart.add_child(UI.label("Your yard is at %s. %s to find." % [m["bases"][0]["name"], UI.count(m["bases"].size() - 1, "other base")], "Small", UI.TEXT))


func _start() -> void:
	if Saves.exists("war_conquest") and not await UI.confirm("Start a new war?", "The last one is not finished. Its own save goes; saves you made yourself are kept.", "Start a new one", "Go back", true):
		return
	Saves.profile["campaign"]["conquest"] = setup.duplicate()
	Saves.profile["campaign"]["conquest_level"] = level
	Saves.touch()
	if WarGame.start_conquest(setup, level):
		UI.sound("launch")
		App.go("war", {"resume": true}, true)
	else:
		UI.toast(Core.error, "bad")


func _over(o: Dictionary) -> void:
	var won: bool = o["won"]
	Music.play("victory" if won else "defeat", "yard")
	var k := "Ember" if o["ember"] else ""
	var p := UI.slab(UI.EMBER if o["ember"] else UI.HALYARD)
	p.set_meta("over", true)
	_panel = p
	p.position = Vector2(64, 90)
	p.custom_minimum_size.x = 640 * UI.text_scale()
	add_child(p)
	var v := UI.vbox(12)
	p.add_child(v)
	v.add_child(UI.label("The belt is yours" if won else "The belt is lost", "Big"))
	v.add_child(UI.wrapped(o["why"] if o["why"] != "" else ("Every slip, every yard, and nobody left to argue." if won else "They hold everything."), "Body"))
	var t: Dictionary = o["tally"]
	for r in [["Time on the map", UI.clock(o["t"])], ["Battles won", "%d of %d" % [t["won"], t["fought"]]], ["Ships beaten", str(t["kills"])], ["Ships lost", str(t["ships_lost"])], ["Bases taken", str(t["captured"])], ["Wrecks brought home", str(t["salvaged"])], ["Scrap spent", UI.num(t["scrap_spent"])]]:
		var h := UI.hbox()
		var l := UI.label(r[0], "Body", UI.DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		h.add_child(UI.label(r[1], "Num"))
		v.add_child(h)
	var row := UI.hbox(10)
	row.add_child(UI.button("Main menu", App.home, "Tab" + k))
	var go := UI.button("Another war", func() -> void:
		_form()
		Music.play("yard"), "Go" + k)
	row.add_child(go)
	v.add_child(row)
	_first = go
	go.grab_focus.call_deferred()
