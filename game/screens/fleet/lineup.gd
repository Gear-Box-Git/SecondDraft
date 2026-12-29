class_name FleetLineup
extends Control
## One or two fleets drawn up in the picture, real ships in real light. Every ship is a button the size of the ship itself,
## so mouse, keys and gamepad all point straight at it. Side 0 stands on the left with its bows to the right.
## Fill `fleets`, set the switches, call `refresh()`.

signal pressed(side: int, index: int)
signal add(side: int)
## A ship is pointed at or has focus (-1: none).
signal looked(side: int, index: int)
signal laid_out

const FAR := 100.0
const FOV := 24.0

var fleets: Array = [] # one or two Fleet
var ember := [false, true]
var editable := [false, false]
## Ships can be pressed even when the fleet cannot be changed (to look at them).
var open_to_look := true
var most := [6, 6]
## Words on the empty place.
var add_words := ["Add a ship", "Add a ship"]
## Shows the ships' names and prices.
var tags := true
var base_tier := 0
var base_name := ""
var place := "clear"
## Reasons a ship cannot go: Callable(side, index) -> Array of sentences.
var refuse := Callable()
var cam: Camera3D
var space: Space
var _root: Node3D
var _props: Node3D
var _models := {} # "side:index" -> {node, hash, size}
var _cells: Array = [] # {button, side, index, rect}
var _place_shown := ""
var _t := 0.0
var _hot := ""
var _depth := {}
var _base: Node3D
var _base_shown := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	cam.far = 900.0
	add_child(cam)
	_root = Node3D.new()
	add_child(_root)
	resized.connect(_lay_out)
	get_viewport().size_changed.connect(_later)


func _exit_tree() -> void:
	if get_viewport().size_changed.is_connected(_later):
		get_viewport().size_changed.disconnect(_later)


func _later() -> void:
	await get_tree().process_frame
	if is_inside_tree():
		_lay_out()


## Makes the picture match `fleets`. Only ships that differ are built again.
func refresh() -> void:
	_set_place()
	var focus := _focused()
	for c in _cells:
		c["button"].queue_free()
		remove_child(c["button"])
	_cells.clear()
	var want := {}
	for s in fleets.size():
		var f: Fleet = fleets[s]
		for i in f.ships.size():
			var key := "%d:%d" % [s, i]
			want[key] = true
			var d: Dictionary = f.ships[i]["design"]
			var h := [d["hull"], d["outside"], ember[s]].hash()
			if not _models.has(key) or _models[key]["hash"] != h:
				if _models.has(key):
					_models[key]["node"].queue_free()
				var n := Models.ship(d, ember[s])
				Models.plumes(n, 0.6, ember[s])
				_root.add_child(n)
				var box := Models.mesh_box(n)
				_models[key] = {"node": n, "hash": h, "size": box.size, "mid": box.get_center(), "new": true}
			_cells.append(_cell(s, i))
		if editable[s] and f.ships.size() < most[s]:
			_cells.append(_cell(s, -1))
	for k in _models.keys():
		if not want.has(k):
			_models[k]["node"].queue_free()
			_models.erase(k)
	_set_base()
	_lay_out()
	if focus != []:
		focus_ship(focus[0], focus[1])


func _set_place() -> void:
	if place == _place_shown:
		return
	_place_shown = place
	if space:
		space.queue_free()
	var look: Dictionary = {"ambient": 0.34, "key": 2.2, "rim": 1.2, "sun_dir": Vector3(0.5, -0.62, -0.62), "rim_dir": Vector3(-0.95, 0.05, 0.12), "shadow_far": 160.0}
	look.merge(Places.of(place)["look"], true)
	space = Space.make(look)
	add_child(space)
	if _props:
		_props.queue_free()
	_props = Node3D.new()
	add_child(_props)
	var kinds: Array = {"rocks": ["rocks/asteroid_%d_low.glb", 8, 15], "ice": ["rocks/ice_%d.glb", 4, 13], "wreckfield": ["debris/hulk_%d.glb", 4, 5], "clear": ["rocks/asteroid_%d_low.glb", 8, 4]}.get(place, [])
	if kinds.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in int(kinds[2]):
		var n := Models.make(kinds[0] % (1 + i % int(kinds[1])))
		if n == null:
			continue
		var z := r.randf_range(130.0, 420.0)
		var y := r.randf_range(-0.5, 0.5)
		# Kept to the edges and the distance, so nothing crosses the ships.
		n.position = Vector3(r.randf_range(-0.95, 0.95) * z * 0.36, y * z * 0.4, -z)
		n.rotation = Vector3(r.randf() * TAU, r.randf() * TAU, r.randf() * TAU)
		var b := Models.mesh_box(n).size.length()
		n.scale = Vector3.ONE * r.randf_range(3.0, 11.0) * (z / 200.0) / maxf(b, 0.1) * (2.2 if place == "wreckfield" else 1.0)
		_props.add_child(n)


func _set_base() -> void:
	if base_tier == _base_shown:
		return
	_base_shown = base_tier
	if _base:
		_base.queue_free()
		_base = null
	if base_tier > 0:
		_base = Models.make("bases/%s.glb" % Places.BASES[base_tier]["model"])
		if _base:
			_root.add_child(_base)
			_base.set_meta("box", Thumbs.bounds(_base))
			_dress(_base)


## Ember paint on a base: only the plating and the ground change.
static func _dress(n: Node3D) -> void:
	for g: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in g.mesh.get_surface_count():
			var m := g.mesh.surface_get_material(i)
			var to: String = {"hull_halyard": "hull_ember", "rock": "rock_ember"}.get(m.resource_path.get_file().get_basename(), "") if m else ""
			if to != "":
				g.set_surface_override_material(i, load("res://assets/models/materials/%s.tres" % to))


func _cell(side: int, index: int) -> Dictionary:
	var b := UI.button("", func() -> void:
		if index < 0: add.emit(side)
		else: pressed.emit(side, index), "Ship")
	b.set_meta("side", side)
	b.set_meta("index", index)
	b.clip_contents = false
	add_child(b)
	var label: Control
	if index < 0:
		var v := UI.vbox(2)
		var plus := UI.icon("plus", 30, UI.EMBER if ember[side] else UI.HALYARD)
		plus.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(plus)
		v.add_child(UI.label(add_words[side], "Head"))
		label = v
		b.theme_type_variation = "ShipEmpty"
	else:
		var s: Dictionary = fleets[side].ships[index]
		var h := Core.hull(s["design"]["hull"])
		var bad: Array = refuse.call(side, index) if refuse.is_valid() else []
		var p := UI.slab(UI.EMBER if ember[side] else UI.HALYARD)
		p.theme_type_variation = "TagEmber" if ember[side] else "Tag"
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := UI.vbox(-3)
		var top := UI.hbox(6)
		if index == 0 and fleets[side].ships.size() > 1:
			top.add_child(UI.icon("star", 16, UI.YELLOW))
		if not bad.is_empty():
			top.add_child(UI.icon("stop", 18, UI.BAD))
		var name := UI.label(s["name"], "Head")
		top.add_child(name)
		v.add_child(top)
		v.add_child(UI.label("%s, %s" % [h["class"].capitalize(), UI.num(Fleet.price(s["design"]))] if bad.is_empty() else bad[0], "Small", UI.DIM if bad.is_empty() else UI.BAD))
		v.get_child(1).visible = not UI.big_text() # the ship's sheet says it too
		p.add_child(v)
		p.visible = tags
		label = p
		if editable[side]:
			UI.tip(b, "Press to change its drawing, its name or its place." + ("\n" + "\n".join(bad) if bad.size() > 1 else ""), s["name"])
		elif not open_to_look:
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(label)
	var key := "%d:%d" % [side, index]
	for sig: Signal in [b.mouse_entered, b.focus_entered]:
		sig.connect(func() -> void:
			_hot = key
			looked.emit(side, index))
	for sig: Signal in [b.mouse_exited, b.focus_exited]:
		sig.connect(func() -> void:
			if _hot == key: _hot = "")
	return {"button": b, "side": side, "index": index, "label": label}


## Where everything stands. Each side has its half; ships fill it in ranks, bows towards the other side.
func _lay_out() -> void:
	if not is_inside_tree() or size.x < 10 or fleets.is_empty():
		return
	var sides := fleets.size()
	var gap := 0.0 if sides == 1 else 26.0
	var longest := 1.0
	for k in _models:
		longest = maxf(longest, _models[k]["size"].x)
	var plan := []
	var units := []
	for s in sides:
		var mine := _cells.filter(func(c: Dictionary) -> bool: return c["side"] == s)
		var w := (size.x - gap) / sides
		var area := Rect2(Vector2(s * (w + gap), 0), Vector2(w, size.y))
		var n := mine.size() + (2 if s == sides - 1 and base_tier > 0 else 0)
		if s == sides - 1 and base_tier > 0 and mine.is_empty():
			n = 1
		var best := _grid(area.size, maxi(1, n), mine)
		plan.append([mine, area, best])
		units.append(best[2] if not mine.is_empty() else INF)
	# Both sides are drawn to nearly the same scale, so a big ship looks big across the gap.
	var least: float = minf(units.min(), size.y * 0.95) if units.min() < INF else 200.0
	var view := get_viewport_rect().size
	var wpp := 2.0 * FAR * tan(deg_to_rad(FOV / 2.0)) / view.y
	var squeeze := 1.0
	var shown := []
	for s in sides:
		var mine: Array = plan[s][0]
		var area: Rect2 = plan[s][1]
		var cols: int = plan[s][2][0]
		var rows: int = plan[s][2][1]
		var cell := area.size / Vector2(cols, rows)
		var here := area
		var unit: float = minf(units[s], least * 1.3)
		if s == sides - 1 and base_tier > 0:
			_stand_base(area, mine.is_empty(), wpp, view)
			if not mine.is_empty():
				# The guard stands in front of its base, towards the enemy.
				here = Rect2(area.position, area.size * Vector2(1.0, 0.56))
				cols = mini(mine.size(), 3 if mine.size() > 4 else 2)
				rows = ceili(mine.size() / float(cols))
				cell = here.size / Vector2(cols, rows)
				unit = minf(unit, minf(cell.x * 0.9, (cell.y - _tag_height()) * 2.3))
		for i in mine.size():
			var c: Dictionary = mine[i]
			var row := i % rows
			var col := i / rows
			# The front rank stands nearest the enemy; the last rank is centred when it is short.
			var in_col := mini(rows, mine.size() - col * rows)
			var x := (cols - 1 - col) if s == 0 and sides == 2 else col
			var y := row + (rows - in_col) / 2.0
			var at := here.position + Vector2(x * cell.x, y * cell.y)
			var b: Button = c["button"]
			var lean := cell.x * 0.05 * (1 if row % 2 == 0 else -1) if rows > 1 and cols < 3 else 0.0
			b.position = (at + Vector2(6 + absf(lean) + lean, 4)).round()
			b.size = (cell - Vector2(12 + absf(lean) * 2.0, 8)).round()
			_place_label(c)
			if c["index"] >= 0:
				var m: Dictionary = _models["%d:%d" % [s, c["index"]]]
				var tag_h := _tag_height()
				var mid: Vector2 = global_position + b.position + Vector2(b.size.x / 2.0, (b.size.y - tag_h) / 2.0)
				var span := unit * wpp * pow(m["size"].x / longest, 0.75)
				m["goal"] = Vector3((mid.x - view.x / 2.0) * wpp, -(mid.y - view.y / 2.0) * wpp, -FAR)
				# Tall ships (carriers) are held to the height of their place as well, and the small ones shrink along with them.
				m["scale"] = span / m["size"].x
				var tall: float = (b.size.y - tag_h) * wpp * 1.06 / (m["size"].y + m["size"].z * 0.3)
				squeeze = minf(squeeze, tall / m["scale"])
				shown.append([m, tall])
				m["left"] = s == 0
				# Until the panels have settled nothing glides.
				if m["new"] or _t < 0.15 or UI.still() or App.is_scripted():
					m["new"] = false
					m["at"] = m["goal"] + (Vector3.ZERO if _t < 0.15 or UI.still() or App.is_scripted() else Vector3(-40 if s == 0 else 40, 0, 0))
	for x in shown:
		x[0]["scale"] = minf(x[0]["scale"] * lerpf(1.0, squeeze, 0.75), x[1])
	_pose(0.0)
	laid_out.emit()


func _tag_height() -> float:
	return (36.0 if UI.big_text() else 62.0) * UI.text_scale() if tags else 8.0


## [columns, rows, ship length in pixels] that shows n ships largest.
func _grid(area: Vector2, n: int, _mine: Array) -> Array:
	var best := [1, n, 0.0]
	for cols in range(1, mini(n, 4) + 1):
		var rows := ceili(n / float(cols))
		var len := minf(area.x / cols * 0.88, (area.y / rows - _tag_height()) * 2.35)
		if len > best[2]:
			best = [cols, rows, len]
	return best


func _place_label(c: Dictionary) -> void:
	var b: Button = c["button"]
	var l: Control = c["label"]
	if c["index"] >= 0:
		var words := l.find_children("*", "Label", true, false)
		if not c.has("wide"):
			# Measured once, with its words whole; after that long names and reasons are cut to the cell.
			for x: Label in words:
				x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.reset_size()
			c["wide"] = l.size.x
			for x: Label in words:
				x.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size = Vector2(minf(c["wide"] + 1.0, b.size.x), l.size.y)
		l.position = Vector2((b.size.x - l.size.x) / 2.0, b.size.y - l.size.y)
	else:
		l.reset_size()
		l.position = (b.size - l.size) / 2.0


func _stand_base(area: Rect2, alone: bool, wpp: float, view: Vector2) -> void:
	if _base == null:
		return
	var r := area if alone else Rect2(area.position + Vector2(0, area.size.y * 0.42), area.size * Vector2(1.0, 0.62))
	var box: AABB = _base.get_meta("box")
	var span := minf(r.size.x * 0.92 / maxf(box.size.x, box.size.z), r.size.y * 1.25 / (box.size.y + box.size.z * 0.4)) * wpp
	var mid := global_position + r.get_center()
	var z := FAR * 1.35
	_base.basis = Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.UP, -0.5)
	_base.scale = Vector3.ONE * span * 1.35
	_base.position = Vector3((mid.x - view.x / 2.0) * wpp, -(mid.y - view.y / 2.0) * wpp, -FAR) * 1.35
	_base.position -= _base.basis * box.get_center()


## Bows inward, a little turned to the viewer, breathing slowly.
func _pose(dt: float) -> void:
	for k: String in _models:
		var m: Dictionary = _models[k]
		if not m.has("goal"):
			continue
		var s := int(k.get_slice(":", 0))
		var i := int(k.get_slice(":", 1))
		if not m.has("at"):
			m["at"] = m["goal"]
		var near := 1.0 if dt == 0.0 and UI.still() else 1.0 - exp(-5.0 * dt)
		m["at"] = m["at"].lerp(m["goal"], near)
		m["hot"] = lerpf(m.get("hot", 0.0), 1.0 if _hot == k else 0.0, 1.0 if UI.still() else 1.0 - exp(-9.0 * dt))
		var sway := Vector3.ZERO if UI.still() else Vector3(sin(_t * 0.31 + i * 1.7) * 0.02, sin(_t * 0.23 + i * 2.3 + s) * 0.05, sin(_t * 0.37 + i) * 0.02)
		var turn := 0.36 if s == 0 else PI - 0.36
		if fleets.size() == 1:
			turn = 0.42 if not ember[0] else PI - 0.42
		var n: Node3D = m["node"]
		n.basis = (Basis(Vector3.RIGHT, 0.2 + sway.x) * Basis(Vector3.UP, turn + sway.y) * Basis(Vector3.RIGHT, sway.z)).scaled(Vector3.ONE * m["scale"] * (1.0 + 0.05 * m["hot"]))
		n.position = m["at"] + Vector3(0, 0.0 if UI.still() else sin(_t * 0.5 + i * 1.3 + s) * 0.18, 0) - n.basis * m["mid"]


func _process(dt: float) -> void:
	_t += dt
	_pose(dt)


# ---- focus ----

func _focused() -> Array:
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	for c in _cells:
		if c["button"] == f:
			return [c["side"], c["index"]]
	return []


func focus_ship(side: int, index: int) -> void:
	var last: Button = null
	for c in _cells:
		if c["side"] == side:
			last = c["button"]
			if c["index"] == index:
				break
	if last and last.focus_mode != Control.FOCUS_NONE:
		_grab.call_deferred(last)


## The line-up may have been laid again before the deferred call comes round.
static func _grab(b: Variant) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()


## The ships of one side that stand highest, left to right.
func top_row(side: int) -> Array:
	var mine := _cells.filter(func(c: Dictionary) -> bool: return c["side"] == side and c["button"].focus_mode != Control.FOCUS_NONE).map(func(c: Dictionary) -> Button: return c["button"])
	if mine.is_empty():
		return []
	var high: float = mine.map(func(b: Button) -> float: return b.position.y).min()
	var row := mine.filter(func(b: Button) -> bool: return b.position.y < high + b.size.y * 0.5)
	row.sort_custom(func(a: Button, b: Button) -> bool: return a.position.x < b.position.x)
	return row


func first() -> Control:
	for c in _cells:
		if c["button"].focus_mode != Control.FOCUS_NONE:
			return c["button"]
	return null


## The middle of a ship on the screen, for call-outs.
func spot(side: int, index: int) -> Vector2:
	for c in _cells:
		if c["side"] == side and c["index"] == index:
			var r: Rect2 = c["button"].get_global_rect()
			return r.get_center() - Vector2(0, _tag_height() / 2.0)
	return get_global_rect().get_center()
