class_name WarBase
extends Control
## One base, close to: its rock, its walls and tanks, the ship in the dock, and everything that can be done there.

var war: Node
var base_id := -1
var b := {}
var _world: Node3D
var _cam: Camera3D
var _model: Node3D
var _dock: Node3D
var _crane: Node3D
var _ship: Node3D
var _ship_key := ""
var _shell: ShaderMaterial
var _span := Vector2(-10, 10)
var _visitors: Array[Dictionary] = []
var _visit_key := ""
var _torch: OmniLight3D
var _notes: Array[Callout] = []
var _build_note: Callout
var _home: PanelContainer
var _stock: Button
var _queue: PanelContainer
var _queue_box: VBoxContainer
var _bar: HFlowContainer
var _clock: Label
var _pause: Button
var _save: Button
var _bars := {}
var _said := {}
var _t := 0.0
var _kick := 0.0

const KIND := {"depot": "Your depot", "slip": "Your slip", "yard": "Your yard", "foundry": "Your foundry", "lifeboat": "All there is, for now"}


func build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	b = war.own_base(base_id)
	_world = Node3D.new()
	add_child(_world)
	var env := WarOrders.zone_at(war.view, WarBelt.v3(b["pos"]))
	var sky: String = {"dust": "dust", "ice": "ice", "rocks": "front", "giant": "giant", "wreckfield": "wrecks"}.get(env, "front")
	var look := {"sky": sky if not war.we_ember else "dust", "dust_turn": -0.55, "ambient": 0.34, "key": 2.2, "rim": 1.3,
		"sun_dir": Vector3(0.42, -0.62, -0.62), "rim_dir": Vector3(-0.9, 0.05, -0.12), "shadow_far": 130.0, "glow": 0.7, "star_amount": 0.4, "dust_energy": 1.0, "dust_tint": Vector3(1.1, 0.9, 0.78)}
	if sky == "front":
		look["planet_size"] = 0.42
		look["planet_dir"] = Vector3(0.32, 0.37, -1.0)
	var space := Space.make(look)
	if sky == "front":
		space.sky_mat.set_shader_parameter("ring_alpha", 0.0)
		space.sky_mat.set_shader_parameter("sun_dir", Vector3(-0.55, 0.55, 0.6))
	_world.add_child(space)
	_cam = Camera3D.new()
	_cam.fov = 34
	_cam.far = 900
	_world.add_child(_cam)
	_cam.make_current()
	if b["kind"] == "lifeboat":
		_model = Models.hull("carrier_rookery")
		Models.livery(_model, war.we_ember)
		Models.plumes(_model, 0.2, war.we_ember)
	else:
		_model = Models.make("bases/%s.glb" % b["kind"])
		WarBelt.base_livery(_model, war.we_ember)
	_world.add_child(_model)
	_dock = _model.find_child("dock", true, false)
	_crane = _model.find_child("crane", true, false)
	if _dock == null:
		_dock = Node3D.new()
		_dock.position = Vector3(0, -9, 10)
		_model.add_child(_dock)
	_rocks()
	_torch = OmniLight3D.new()
	_torch.light_color = Color("bfe0ff")
	_torch.omni_range = 16.0
	_torch.light_energy = 0.0
	_world.add_child(_torch)

	# Bottom left: how the place itself is doing.
	_home = UI.slab(war.ours)
	var v := UI.vbox(3)
	v.add_child(UI.label(b["name"], "Title"))
	v.add_child(UI.label(KIND.get(b["kind"], "Your base"), "Body"))
	for k in ["Walls", "Fuel", "Ammo"]:
		var r := UI.bar_row(k, war.ours, 180)
		_bars[k] = r.get_meta("bar")
		v.add_child(r)
	_save = UI.button("Save scrap", _keep_scrap, "Chip" + war.hud._suffix, "Mends at a quarter of the pace without using scrap, so what you have goes into new ships.")
	_save.toggle_mode = true
	_save.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(_save)
	_home.add_child(v)
	add_child(_home)
	# Bottom right: the shelves.
	var sv := UI.vbox(0)
	sv.add_child(UI.label("Stock", "Title"))
	sv.add_child(UI.label("", "Body"))
	_stock = UI.card(sv, func() -> void: BaseSheets.stock(war, base_id), "Tab" + war.hud._suffix, "Parts, melting down and loading haulers.")
	_stock.set_meta("words", sv)
	add_child(_stock)
	# Along the bottom: what to do here.
	_bar = UI.flow(10)
	var kind: String = "Tab" + war.hud._suffix
	_bar.add_child(UI.button("To the map", war.close_base, kind))
	if b["kind"] != "depot":
		_bar.add_child(UI.button("Build a ship", func() -> void: BaseSheets.build(war, base_id), "Go" + war.hud._suffix, "From your drawings, out of what is on the shelves."))
	_bar.add_child(UI.button("Ships and squads", func() -> void: BaseSheets.ships(war, base_id), kind, "Form squads, move ships between them, refit, take apart."))
	_bar.add_child(UI.button("Send a scout drone", _drone, kind, "Ten scrap. It flies out and looks for a minute and a half."))
	add_child(_bar)
	_queue = UI.slab(war.ours)
	_queue_box = UI.vbox(4)
	_queue.add_child(_queue_box)
	add_child(_queue)
	_build_note = Callout.make("", "", war.ours)
	_build_note.spot = func() -> Vector2:
		var s := get_viewport_rect().size
		return Vector2(s.x - _build_note.panel.size.x - UI.MARGIN, s.y * 0.50)
	_build_note.aim = func() -> Variant: return _screen(_dock.global_position + Vector3(clampf(minf(_ship.get_meta("edge", INF), _span.y - 1.0) - 1.5, -6.0, 4.5) if _ship else 0.0, 0.5, 3.5))
	add_child(_build_note)
	move_child(_build_note, 1)
	sync()
	_place_cam()
	_teach()


func _teach() -> void:
	# The call-outs need a moment to find their places, so that the note can keep off them.
	for i in 6:
		await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion() or b.is_empty() or UI.top_sheet() != null:
		return
	if b["kind"] in ["slip", "yard", "foundry"] and b["queue"].is_empty():
		Hints.once("base_build", "Building", "Ships are built from drawings, yours or the yard's. Parts on the shelf cost nothing; scrap makes the rest. Time goes on while you are here.", _bar, _in_sight)


## What a note here should not lie on: the platform and its ships, and every panel.
func _in_sight() -> Array:
	var v := get_viewport_rect().size
	var out := [Rect2(v * Vector2(0.285, 0.27), v * Vector2(0.52, 0.47))]
	for x in _visitors:
		var c: Variant = _screen(x["node"].global_position)
		if c != null:
			out.append(Rect2(c - v * Vector2(0.10, 0.08), v * Vector2(0.20, 0.16)))
		# Words count many times over: a ship half hidden is still a ship, a line half hidden is nothing.
		for i in 8:
			out.append(x["note"].panel.get_global_rect())
	for c: Control in [_home, _stock, _bar, _queue, _build_note.panel]:
		if c.is_visible_in_tree():
			for i in 8:
				out.append(c.get_global_rect())
	return out


func _keep_scrap() -> void:
	var on: bool = not b["saving"]
	if war.command({"c": "save_scrap", "base": base_id, "on": on}):
		UI.sound("tab")
		UI.toast("Mending is slow now and uses no scrap." if on else "Mending uses scrap again.")
	sync()


func _drone() -> void:
	war.close_base()
	UI.toast("Pick a spot, open its orders and choose the drone. This one goes ahead of the base.")
	var p := WarBelt.v3(b["pos"]) + Vector3(95.0 * war.belt.ember_side, 0, 0)
	if war.command({"c": "launch_drone", "from": base_id, "to": war._place(p)}):
		UI.sound("drone_launch")


func _rocks() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = base_id * 77 + 5
	for i in 16:
		var n := Models.make("rocks/asteroid_%d_low.glb" % (i % 8 + 1))
		n.scale = Vector3.ONE * r.randf_range(1.2, 4.0)
		n.rotation = Vector3(r.randf(), r.randf(), r.randf()) * TAU
		n.position = Vector3(r.randf_range(-75, 80), r.randf_range(-14, 38), r.randf_range(-110, -38))
		_world.add_child(n)


func first_focus() -> Control:
	return App.first_focus_in(_bar)


func hints() -> Array:
	return [["ui_accept", "Choose"], ["map_pause", "Pause"], ["map_hold", "Hold: speed up"], ["map_base", "Next base"], ["go_back", "To the map"]]


func next_panel() -> void:
	var stops: Array[Control] = [_bar, _queue, _stock]
	var f := get_viewport().gui_get_focus_owner()
	var at := 0
	for i in 3:
		if f and (f == stops[i] or stops[i].is_ancestor_of(f)):
			at = i
	for k in 3:
		at = (at + 1) % 3
		var c := _stock if at == 2 else App.first_focus_in(stops[at])
		if c:
			c.grab_focus()
			return


func _unhandled_input(e: InputEvent) -> void:
	if UI.top_sheet() != null:
		return
	if e.is_action_pressed("map_pause"):
		get_viewport().set_input_as_handled()
		war.toggle_pause()
		sync()
	elif e.is_action_pressed("map_base"):
		get_viewport().set_input_as_handled()
		war._step_base()


## Work has begun on something: the crane runs, and sparks fly.
func started() -> void:
	_kick = 1.0
	sync()


func _screen(p: Vector3) -> Variant:
	return null if _cam.is_position_behind(p) else _cam.unproject_position(p)


# ---- filling it in ----

func sync() -> void:
	b = war.own_base(base_id)
	if b.is_empty():
		return
	var s: Dictionary = b["stock"]
	_bars["Walls"].value = b["walls"]
	_bars["Fuel"].value = s["fuel"] / 1000.0
	_bars["Ammo"].value = s["ammo"] / 3000.0
	for k in _bars:
		_bars[k].color = UI.BAD if _bars[k].value < 0.12 else war.ours
	var parts := 0
	for k in s["parts"]:
		parts += s["parts"][k]
	var words: VBoxContainer = _stock.get_meta("words")
	words.get_child(1).text = "Scrap %s, fuel %s, ammo %s\n%s on the shelves" % [UI.num(s["scrap"]), UI.num(s["fuel"]), UI.num(s["ammo"]), UI.count(parts, "part")]
	_save.set_pressed_no_signal(b["saving"])
	_save.text = "Saving scrap" if b["saving"] else "Save scrap"
	_sync_queue()
	_sync_dock()
	_sync_visitors()


func _sync_queue() -> void:
	var key := [war.paused, UI.text_scale()]
	for q in b["queue"]:
		key.append([q["name"], q["refit"]])
	if _said.get("queue") != key:
		_said["queue"] = key
		for c in _queue_box.get_children():
			_queue_box.remove_child(c)
			c.queue_free()
		_queue_box.add_child(UI.label("Paused" if war.paused else ("In the dock" if not b["queue"].is_empty() else "The dock is free"), "Head", war.ours))
		for i in b["queue"].size():
			var q: Dictionary = b["queue"][i]
			var row := UI.hbox(10)
			row.add_child(HullShape.make(q["hull"], war.ours, 58))
			var v := UI.vbox(0)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_child(UI.label(q["name"], "Body"))
			var l := UI.label("", "Small", UI.DIM)
			v.add_child(l)
			row.add_child(v)
			var bar := Bar.make(war.ours, 90)
			row.add_child(bar)
			row.set_meta("line", l)
			row.set_meta("bar", bar)
			row.add_child(UI.button("Cancel", func() -> void:
				if await UI.confirm("Stop work on %s?" % q["name"], "Everything that went into it goes back on the shelves.", "Stop the work", "Carry on"):
					war.command({"c": "cancel_build", "base": base_id, "index": i})
					sync(), "Chip" + war.hud._suffix))
			_queue_box.add_child(row)
	for i in b["queue"].size():
		var q: Dictionary = b["queue"][i]
		var row := _queue_box.get_child(i + 1)
		row.get_meta("bar").value = 1.0 - q["left"] / maxf(q["total"], 0.1)
		row.get_meta("line").text = ("Refit, " if q["refit"] != null else q["class"].capitalize() + ", ") + (UI.clock(q["left"]) if i == 0 else "waiting")


func _sync_dock() -> void:
	var key := ""
	var design := {}
	var done := 1.0
	if not b["queue"].is_empty():
		var q: Dictionary = b["queue"][0]
		key = "q" + q["name"] + q["design"]
		design = _drawing(q["design"])
		done = 1.0 - q["left"] / maxf(q["total"], 0.1)
		if q["refit"] != null:
			done = 1.0
		_build_note.words(("Refitting: %s" % q["name"]) if q["refit"] != null else "Building: %s" % q["class"], ("Held up: enemy ships overhead" if b["besieged"] else "%s in %s" % ["Ready" if q["refit"] != null else "Launches", UI.clock(q["left"])]))
	else:
		# With nothing on the slip, whatever is moored here gets the dock.
		var here: Array = b["berth"].duplicate()
		for q in war.view["squads"]:
			if q["docked"] == base_id:
				here.append_array(q["ships"])
		here.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["wear"] > y["wear"] or x["wear"] == y["wear"] and x["scrap"] > y["scrap"])
		if not here.is_empty():
			var s: Dictionary = here[0]
			key = "s%d%s" % [s["id"], s["design"]]
			design = _drawing(s["design"])
			var c: Dictionary = s["condition"]
			_build_note.words(s["name"], "Mending: hull %d%%" % roundi(c["hull"] * 100) if s["wear"] > 0.03 else ("Taking on fuel" if c["fuel"] < 0.98 else ("Loading shells" if c["ammo"] < 0.98 else "Ready to go")))
	_build_note.visible = not design.is_empty()
	if key != _ship_key:
		_ship_key = key
		if _ship:
			_ship.queue_free()
			_ship = null
			_kick = 1.0
		if not design.is_empty():
			_ship = Models.ship(design, war.we_ember)
			_dock.add_child(_ship)
			# The cradle was built for hulls as tall as the rules have them: let this one down until its keel rests.
			_ship.position.y = -Core.hull(design["hull"])["decks"].size() * (1.0 - Models.RISE)
			Models.plumes(_ship, 0.0, war.we_ember)
			Models.tell(_ship, "thrust", 0.12)
			var hull: Node3D = _ship.get_child(0)
			var box := Models.mesh_box(hull)
			_span = Vector2(box.position.x - 0.3, box.end.x + 0.3)
			var m: MeshInstance3D = hull.find_children("*", "MeshInstance3D", true, false)[0]
			_shell = load(Models.DIR + "materials/hull_%s.tres" % ("ember" if war.we_ember else "halyard")).duplicate()
			m.material_override = _shell
			if b["kind"] == "lifeboat":
				_ship.scale = Vector3.ONE * 0.8
	if _ship:
		_show_built(done)


func _drawing(key: String) -> Dictionary:
	if not war.belt._designs.has(key):
		war.belt._designs.merge(Core.war_view().get("designs", {}), true)
	return war.belt._designs.get(key, {})


## The hull grows from the stern to the bow; what hangs on it follows.
func _show_built(done: float) -> void:
	var at := lerpf(_span.x + 1.5, _span.y, done)
	if done >= 0.999:
		_shell.set_shader_parameter("cut_normal", Vector3.ZERO)
	else:
		_shell.set_shader_parameter("cut_normal", Vector3.RIGHT)
		_shell.set_shader_parameter("cut_offset", at)
	for i in range(1, _ship.get_child_count()):
		var p: Node3D = _ship.get_child(i)
		p.visible = p.position.x < at - 1.0 or done >= 0.999
	_ship.set_meta("edge", at if done < 0.999 else INF)


## Squads in the dock lie off the base, with their names on.
func _sync_visitors() -> void:
	var list := []
	for q in war.view["squads"]:
		var near: bool = q["docked"] == base_id
		var due: bool = q["docked"] == null and q["task"]["k"] in ["dock", "haul", "salvage"] and WarBelt.v3(q["pos"]).distance_to(WarBelt.v3(b["pos"])) < 60.0
		if (near or due) and list.size() < 3:
			list.append(q)
	var key := str(list.map(func(q: Dictionary) -> Array: return [q["id"], q["ships"][0]["design"], q["ships"][0]["id"]]))
	if key != _visit_key:
		_visit_key = key
		for x in _visitors:
			x["node"].queue_free()
			x["note"].queue_free()
		_visitors.clear()
		for i in list.size():
			var q: Dictionary = list[i]
			var n := Models.ship(_drawing(q["ships"][0]["design"]), war.we_ember)
			Models.plumes(n, 0.4, war.we_ember)
			_world.add_child(n)
			var note := Callout.make(q["name"], "", war.ours)
			add_child(note)
			move_child(note, 1)
			_visitors.append({"node": n, "note": note, "id": q["id"]})
			var x: Dictionary = _visitors[i]
			note.aim = func() -> Variant: return _screen(x["node"].global_position + Vector3(4, -1, 0))
			note.spot = func() -> Vector2:
				var s: Variant = _screen(x["node"].global_position)
				return (s if s != null else Vector2.ZERO) + Vector2(60, 66)
	for x in _visitors:
		var q: Dictionary = war.squad(x["id"])
		if q.is_empty():
			continue
		var line: String = WarTags._tanks(q)
		var c: Dictionary = q["cargo"]
		var parts := 0
		for k in c["parts"]:
			parts += c["parts"][k]
		if parts > 0:
			line = "%s aboard" % UI.count(parts, "part")
		elif q["ships"].size() > 1:
			line = "%s. %s" % [UI.count(q["ships"].size(), "ship"), line]
		x["note"].words(q["name"], line)


# ---- every frame ----

## How far back the camera stands for this size of base.
func _back() -> float:
	var v := get_viewport_rect().size
	var k := {"depot": 0.72, "slip": 0.92, "yard": 1.18, "foundry": 1.12, "lifeboat": 0.8}.get(b.get("kind", "slip"), 1.0) as float
	# Narrow windows step back so the whole platform stays in the picture.
	return k * maxf(1.0, 1.72 / (v.x / v.y))


func _place_cam() -> void:
	var k := _back()
	var sway := 0.0 if UI.still() else sin(_t * 0.09) * 0.05
	var at := Vector3(2.0 * k, 5.5 * k, 0)
	var from := at + Vector3(sin(0.10 + sway) * 78.0, 15.0, cos(0.10 + sway) * 78.0) * k
	_cam.look_at_from_position(from, at)


func glide(dt: float) -> void:
	_t += dt
	_place_cam()
	_kick = maxf(0.0, _kick - dt)
	var v := get_viewport_rect().size
	_home.reset_size()
	_home.position = Vector2(UI.MARGIN, v.y - 50 - _home.size.y)
	_stock.reset_size()
	_stock.position = Vector2(v.x - UI.MARGIN - _stock.size.x, v.y - 50 - _stock.size.y)
	# What can be done sits between the two, and climbs above them when the words are large.
	var need := 0.0
	for c: Control in _bar.get_children():
		need += c.get_combined_minimum_size().x + 10.0
	var room := _stock.position.x - _home.position.x - _home.size.x - 40.0
	if need <= room:
		_bar.size = Vector2(need, 0)
		_bar.position = Vector2(_home.position.x + _home.size.x + 20.0 + (room - need) / 2.0, v.y - 54 - _bar.get_combined_minimum_size().y)
	else:
		_bar.size = Vector2(minf(need, v.x - UI.MARGIN * 2.0), 0)
		_bar.position = Vector2(UI.MARGIN, minf(_home.position.y, _stock.position.y) - 12 - _bar.get_combined_minimum_size().y)
	_queue.visible = not b.get("queue", []).is_empty()
	_queue.reset_size()
	_queue.position = Vector2(v.x - UI.MARGIN - _queue.size.x, 26)
	for i in _visitors.size():
		var x: Dictionary = _visitors[i]
		var bob := 0.0 if UI.still() else sin(_t * 0.4 + i * 2.0) * 0.5
		x["node"].position = _cam.project_position(v * [Vector2(0.22, 0.12), Vector2(0.60, 0.11), Vector2(0.09, 0.34)][i], [96.0, 118.0, 124.0][i] * _back()) + Vector3(0, bob, 0)
		x["node"].rotation = Vector3(0.02, [-0.28, 0.35, 0.1][i], -0.05)
	var working: bool = not b.get("queue", []).is_empty() and not b["besieged"] and war.pace() > 0.0
	if _ship:
		var edge: float = _ship.get_meta("edge", INF)
		var at := _dock.global_position + Vector3(edge if edge < 900.0 else sin(_t * 0.31) * 6.0, 1.5 + sin(_t * 1.3) * 2.0, 3.6)
		_torch.position = at
		var flick := 1.0 if Settings.get_v("access/reduced_flashing") else 0.55 + 0.9 * absf(sin(_t * 31.0) * sin(_t * 17.3))
		_torch.light_energy = 5.0 * flick if working and sin(_t * 1.7) > -0.35 else 0.0
		if _crane and working:
			_crane.position.x = lerpf(_crane.position.x, clampf(_dock.position.x + (edge if edge < 900.0 else sin(_t * 0.31) * 6.0), _dock.position.x - 9.0, _dock.position.x + 9.0), 1.0 - exp(-dt * 0.8))
