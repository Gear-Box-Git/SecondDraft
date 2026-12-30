class_name BattleCutaway
extends Control
## Inside any ship at any moment: its decks lifted apart, each room marked by its state, and the way the last shots went in.
## Moves with the battle's clock, so it can be played or dragged like everything else.

signal closed

const FINE := Color("cfe4ff")
const HURT := Color("ffd23e")
const PATHS := 6

var screen: Screen
var world: BattleWorld
var ship := 0
var view: ShipView
var line: BattleTimeline
var _port: SubViewport
var _hold: SubViewportContainer
var _ink: Control
var _title: Label
var _state: Label
var _out: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
var _at := -1
var _events := [] # [Button, t]
var _play: Button
var _clock: Label
var _bottom: PanelContainer
var _left: PanelContainer
var _paths := [] # [t, Node3D, material]
var _rooms := PackedFloat32Array()
var _shown := -1.0
var _hover := -1
var _drag := 0
var _wrecked_at := {} # room -> when
var _hits := [] # breach events of this ship


func setup(s: Screen, which: int) -> void:
	screen = s
	world = s.world
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_hold = SubViewportContainer.new()
	_hold.stretch = true
	_hold.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hold)
	_ink = Control.new()
	_ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_draw_notes)
	add_child(_ink)
	_make_left()
	_make_bottom()
	open_ship(which)
	if Settings.pad:
		_play.grab_focus.call_deferred()


func _make_left() -> void:
	_left = UI.slab(UI.HALYARD)
	_left.position = Vector2(UI.MARGIN, 36)
	_left.custom_minimum_size.x = 390 * (0.5 + 0.5 * UI.text_scale())
	add_child(_left)
	var v := UI.vbox(6)
	_left.add_child(v)
	var h := UI.hbox(8)
	v.add_child(h)
	_title = UI.label("", "Title")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(_title)
	h.add_child(BattleHud.picture_button("left", func() -> void: next_ship(-1), "Ship before"))
	h.add_child(BattleHud.picture_button("right", func() -> void: next_ship(1), "Next ship"))
	_state = UI.wrapped("", "Body", UI.TEXT, 340)
	v.add_child(_state)
	_out = UI.wrapped("", "Small", UI.DIM, 340)
	v.add_child(_out)
	var key := UI.flow(14)
	for k in [["Working", FINE, 0], ["Damaged", HURT, 1], ["Wrecked", UI.EMBER, 2], ["On fire", UI.EMBER, 3]]:
		var one := UI.hbox(6)
		one.add_child(Mark.make(k[1], k[2]))
		one.add_child(UI.label(k[0], "Small"))
		key.add_child(one)
	key.custom_minimum_size.x = 340
	v.add_child(key)
	v.add_child(UI.spacer(4))
	v.add_child(UI.label("What happened to it", "Head"))
	_list = UI.vbox(2)
	_scroll = UI.scroll(_list, 200)
	v.add_child(_scroll)
	resized.connect(_fit)


func _make_bottom() -> void:
	_bottom = UI.slab(UI.HALYARD)
	_bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bottom.offset_left = UI.MARGIN
	_bottom.offset_right = -UI.MARGIN
	_bottom.offset_bottom = -46
	_bottom.offset_top = -46
	_bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bottom.resized.connect(_fit)
	add_child(_bottom)
	var h := UI.hbox(8)
	_bottom.add_child(h)
	h.add_child(BattleHud.picture_button("left", func() -> void: _step(-1), "Key moment before"))
	_play = BattleHud.picture_button("play", func() -> void: screen.toggle_play(), "Play or pause")
	h.add_child(_play)
	h.add_child(BattleHud.picture_button("right", func() -> void: _step(1), "Next key moment"))
	_clock = UI.label("0:00", "Title")
	_clock.custom_minimum_size.x = 64 * UI.text_scale()
	h.add_child(_clock)
	line = BattleTimeline.make(world.battle, world.info, true)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.sought.connect(func(t: float) -> void:
		screen.hold()
		screen.seek(t))
	line.picked.connect(func(i: int) -> void:
		screen.hold()
		screen.seek(world.info["moments"][i]["t"]))
	h.add_child(line)
	h.add_child(UI.button("Back outside", shut, "Go"))


func _step(way: int) -> void:
	var m: Array = world.info["moments"]
	for k in m.size():
		var q: Dictionary = m[k if way > 0 else m.size() - 1 - k]
		if way > 0 and q["t"] > world.now + 0.05 or way < 0 and q["t"] < world.now - 0.05:
			screen.hold()
			screen.seek(q["t"])
			return


func _fit() -> void:
	_left.size.y = size.y - 36 - _bottom.size.y - 46 - 14
	if view:
		view.margins = Vector4(_left.position.x + _left.size.x, 20, 20, _bottom.size.y + 60)
		view._frame(false)
		view._want["dist"] *= 1.12 # names stand above the rooms
		view.dist = view._want["dist"]
		view.yaw = view._want["yaw"]
		view.pitch = view._want["pitch"]


func shut() -> void:
	screen.hold()
	closed.emit()


func next_ship(way: int) -> void:
	open_ship(posmod(ship + way, world.ships.size()))


func open_ship(i: int) -> void:
	ship = i
	screen.picked = i
	var s := world.ships[i]
	if _port:
		_port.queue_free()
	_paths.clear()
	_shown = -1.0
	_rooms = PackedFloat32Array()
	_hover = -1
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.msaa_3d = get_viewport().msaa_3d
	_port.screen_space_aa = get_viewport().screen_space_aa
	_hold.add_child(_port)
	var m := DesignModel.new()
	m.open_design(s.design)
	view = ShipView.new()
	_port.add_child(view)
	view.setup(m)
	view.show_mode("all", true)
	_title.text = s.ship_name
	_left.theme_type_variation = "SlabEmber" if s.ember else "Slab"
	_fill_list()
	_make_paths()
	_fit.call_deferred()
	refresh(world.now)


const TOLD := ["breach", "room_lost", "mount_lost", "ammo_exploded", "fire_started", "computer_lost", "backup_on", "drifting", "ship_lost", "power_short", "ammo_cut", "shield_arc_down", "collided", "withdrew"]

func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_events.clear()
	_hits.clear()
	_wrecked_at.clear()
	var said := {}
	for e: Dictionary in world.info["events"]:
		if int(e["ship"]) == ship and e["what"]["k"] == "room_lost":
			_wrecked_at[int(e["what"]["room"])] = e["t"]
		if int(e["ship"]) != ship or not e["what"]["k"] in TOLD:
			continue
		if e["what"]["k"] == "breach":
			_hits.append(e)
		var a: Variant = Core._read(world.battle.explain(int(e["id"])))
		if not a is Array or a.is_empty():
			continue
		var words := (a.back() as String).trim_prefix(world.ships[ship].ship_name + "'s ")
		words = words.substr(0, 1).to_upper() + words.substr(1)
		# The same words within two seconds say nothing new.
		if said.has(words) and e["t"] - said[words] < 2.0:
			continue
		said[words] = e["t"]
		var h := UI.hbox(10)
		var at := UI.label(UI.clock(e["t"]), "Num")
		at.custom_minimum_size.x = 44 * UI.text_scale()
		h.add_child(at)
		h.add_child(UI.wrapped(words, "Small"))
		var t: float = e["t"]
		var b := UI.card(h, func() -> void:
			screen.hold()
			screen.seek(t), "Row", "Go to this moment")
		_list.add_child(b)
		_events.append([b, t])
	if _events.is_empty():
		_list.add_child(UI.wrapped("Nothing got through to it.", "Body", UI.DIM))


# ---- the way shots went ----

func _make_paths() -> void:
	var h := Core.hull(world.ships[ship].hull_id)
	for e in _hits:
		var w: Dictionary = e["what"]
		if w["deck"] >= view.decks.size():
			continue
		var at := Vector3(w["at"]["x"], 0.55, w["at"]["z"])
		var dir := Vector3(w["dir"]["x"], 0, w["dir"]["z"])
		dir = dir.normalized() if dir.length() > 0.2 else Vector3(0, 0, 1)
		var deep := 1.0
		for c in w["cells"]:
			var q := DesignModel.cell_pos(h, 0, c[0], c[1])
			deep = maxf(deep, (Vector3(q.x, 0.55, q.z) - at).dot(dir))
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.disable_receive_shadows = true
		mat.albedo_color = Color(1.0, 0.45, 0.12)
		var root := Node3D.new()
		var from := at - dir * 5.0
		var to := at + dir * (deep + 0.3)
		var rod := BoxMesh.new()
		rod.size = Vector3(0.07, 0.07, from.distance_to(to))
		var r := Models.mesh(rod, mat)
		r.transform = Transform3D(Basis.looking_at(dir), (from + to) * 0.5)
		root.add_child(r)
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = 0.26
		tip.height = 0.6
		var p := Models.mesh(tip, mat)
		p.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), to)
		root.add_child(p)
		# Where it came through the plating.
		var ring := TorusMesh.new()
		ring.inner_radius = 0.34
		ring.outer_radius = 0.46
		var g := Models.mesh(ring, mat)
		g.transform = Transform3D(Basis(Quaternion(Vector3.UP, dir)), at)
		root.add_child(g)
		for n: MeshInstance3D in root.get_children():
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.decks[w["deck"]].add_child(root)
		_paths.append([e["t"], root, mat])


# ---- each moment ----

func refresh(t: float) -> void:
	line.now = t
	_clock.text = UI.clock(t)
	(_play.get_meta("icon") as Icon).icon = "pause" if screen.playing else "play"
	_ink.queue_redraw()
	if absf(t - _shown) < 0.04:
		return
	_shown = t
	var s := world.ships[ship]
	var lost := []
	for l in s._losses:
		if l[0] <= t:
			var name: String = Core.part(s._mounts[l[1]]["part"])["name"]
			lost.append(name.to_lower())
	_out.text = "Outside: all in place" if lost.is_empty() else "Lost outside: " + ", ".join(lost)
	var last := -1
	for k in _events.size():
		var past: bool = _events[k][1] <= t + 0.03
		_events[k][0].modulate.a = 1.0 if past else 0.5
		if past: last = k
	if last != _at and last >= 0:
		_bring_up.call_deferred(_events[last][0])
	_at = last
	var seen := 0
	for i in range(_paths.size() - 1, -1, -1):
		var on: bool = _paths[i][0] <= t + 0.03
		_paths[i][1].visible = on and seen < PATHS
		if on:
			_paths[i][2].albedo_color.a = lerpf(1.0, 0.22, float(seen) / PATHS)
			seen += 1
	_rooms = world.battle.room_state(ship, t).slice(0, s.design["inside"].size()) # the rest are outside parts
	var wrecked := 0
	var hurt := 0
	for v in _rooms:
		if v <= 0.0: wrecked += 1
		elif v < 0.98: hurt += 1
	var told := []
	if wrecked > 0: told.append("%s wrecked" % UI.count(wrecked, "room"))
	if hurt > 0: told.append("%s damaged" % (str(hurt) if wrecked > 0 else UI.count(hurt, "room")))
	_state.text = BattleWords.stop(BattleWords.condition(s, t)) + (" " + ", ".join(told) + "." if not told.is_empty() else "")
	var lit := []
	for d in view.decks:
		lit.append({})
	var power: float = 0.0 if s.is_lost(t) else s.frame["power"]
	var list: Array = s.design["inside"]
	for i in list.size():
		var p: Dictionary = list[i]
		var v := _rooms[i]
		var kind := state_of(i, t)
		var n: Node3D = view.decks[p["deck"]].parts.get(i)
		if n:
			Models.tell(n, "power", power if v > 0.05 else 0.0)
			Models.tell(n, "wreck", 1.0 if v <= 0.0 else (1.0 - v) * 0.4)
			Models.tell(n, "heat", 1.0 if kind == 3 else (0.35 if kind == 2 else 0.0))
			var c: Color = [FINE, HURT, UI.EMBER, UI.EMBER][kind]
			Models.tell(n, "mark", Vector4(c.r, c.g, c.b, [0.0, 0.10, 0.0, 0.0][kind]))
		var e := DesignModel.extent(p)
		var c2: Color = [FINE, HURT, UI.EMBER, UI.EMBER][kind]
		for x in int(e.x):
			for z in int(e.y):
				lit[p["deck"]][Vector2i(int(p["x"]) + x, int(p["z"]) + z)] = [c2, [0.10, 0.5, 0.9, 1.0][kind], kind >= 2]
	for k in view.decks.size():
		view.decks[k].light(lit[k])


func _bring_up(c: Variant) -> void:
	if is_instance_valid(c) and _scroll.is_ancestor_of(c):
		_scroll.ensure_control_visible(c)


## 0 working, 1 damaged, 2 wrecked, 3 on fire.
func state_of(i: int, t: float) -> int:
	if world.ships[ship].burning(i, t):
		return 3
	return 2 if _rooms[i] <= 0.0 else (1 if _rooms[i] < 0.98 else 0)


## Most names shown at once. The rest are counted in the panel and marked on their floors.
const NAMES := 8

## Names of the rooms that are hurt, in a column on each side of the ship with a line to each room, so that they cover neither
## the rooms nor one another: [{box, at, words, colour, room}]. The room under the pointer is named where it is.
func notes() -> Array:
	var out := []
	if _rooms.is_empty():
		return out
	var font := get_theme_font("font", "Label")
	var fs := int(16 * UI.text_scale())
	var high := fs + 10.0
	var open := Rect2(_left.position.x + _left.size.x + 14, 14, 0, 0)
	open.end = Vector2(size.x - 14, _bottom.position.y - 14)
	var order := range(_rooms.size()).filter(func(i: int) -> bool: return state_of(i, world.now) > 0 and i != _hover)
	order.sort_custom(func(a: int, b: int) -> bool: return _rank(a) > _rank(b))
	# How wide the ship stands.
	var lo := INF
	var hi := -INF
	for i in _rooms.size():
		var x := view.screen(view.part_point(i)).x
		lo = minf(lo, x)
		hi = maxf(hi, x)
	var room := (hi - lo) * 0.12 + 24.0
	var sides := [[], []]
	var most := int(NAMES / UI.text_scale())
	for i: int in order:
		var at := view.screen(view.part_point(i))
		if not open.has_point(at) or sides[0].size() + sides[1].size() >= most:
			continue
		var side := 0 if at.x < (lo + hi) * 0.5 else 1
		# Neither column longer than it has to be.
		if sides[side].size() >= sides[1 - side].size() + 4:
			side = 1 - side
		sides[side].append([i, at])
	for side in 2:
		var list: Array = sides[side]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[1].y < b[1].y)
		var step := high + 6.0
		var y := open.position.y
		for k in list.size():
			var i: int = list[k][0]
			var at: Vector2 = list[k][1]
			var words := _words_of(i)
			var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0
			var x := lo - room - w if side == 0 else hi + room
			# Level with its room if it can be, and leaving space for those still to come.
			y = clampf(at.y - high * 0.5, y, maxf(y, open.end.y - step * (list.size() - k)))
			var box := Rect2(clampf(x, open.position.x, maxf(open.position.x, open.end.x - w)), y, w, high)
			out.append({"box": box, "at": at, "words": words, "colour": _tint(state_of(i, world.now)), "room": i})
			y += step
	if _hover >= 0 and _hover < _rooms.size():
		var at := view.screen(view.part_point(_hover))
		var words := _words_of(_hover)
		var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 16.0
		out.append({"box": Rect2(at + Vector2(-w * 0.5, -high - 16.0), Vector2(w, high)), "at": at, "words": words, "colour": _tint(state_of(_hover, world.now)), "room": _hover})
	return out


func _words_of(i: int) -> String:
	var name: String = Core.part(world.ships[ship].design["inside"][i]["part"])["name"]
	return name + [": working", ": %d%%" % ceili(_rooms[i] * 100), ": wrecked", ": on fire"][state_of(i, world.now)]


static func _tint(kind: int) -> Color:
	return [FINE, HURT, UI.EMBER, UI.EMBER][kind]


func _draw_notes() -> void:
	if _rooms.is_empty():
		return
	var font := get_theme_font("font", "Label")
	var fs := int(16 * UI.text_scale())
	var taken: Array[Rect2] = []
	var all := notes()
	for n: Dictionary in all:
		var box: Rect2 = n["box"]
		var at: Vector2 = n["at"]
		var from := Vector2(box.end.x if box.end.x < at.x else box.position.x, box.get_center().y)
		if at.x >= box.position.x and at.x <= box.end.x:
			from = Vector2(at.x, box.end.y if at.y > box.end.y else box.position.y)
		_ink.draw_line(from, at, Color(UI.PANEL, 0.7), 4.0, true)
		_ink.draw_line(from, at, n["colour"], 1.5, true)
		_ink.draw_circle(at, 4.0, n["colour"], true, -1.0, true)
	for n: Dictionary in all:
		var box: Rect2 = n["box"]
		taken.append(box)
		_ink.draw_rect(box, Color(UI.PANEL, 0.86))
		_ink.draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), n["colour"])
		_ink.draw_string(font, box.position + Vector2(8, fs + 2), n["words"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
	if view.decks.size() > 1:
		var names: Array = {2: ["Lower deck", "Upper deck"], 3: ["Lower deck", "Middle deck", "Upper deck"]}.get(view.decks.size(), [])
		for k in names.size():
			var q := view.screen(view.decks[k].global_position + Vector3(-view.model.hull()["length"] * 0.5 - 0.6, 0.3, view.model.hull()["width"] * 0.5 + 0.8))
			# A room's news matters more than a deck's name.
			var spot := Rect2(q - Vector2(4, fs + 2), font.get_string_size(names[k], HORIZONTAL_ALIGNMENT_LEFT, -1, fs) + Vector2(8, 4))
			if _left.get_global_rect().intersects(spot) or taken.any(func(r: Rect2) -> bool: return r.grow(4).intersects(spot)):
				continue
			_ink.draw_string_outline(font, q, names[k], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(UI.PANEL, 0.8))
			_ink.draw_string(font, q, names[k], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.DIM)


## Which names come first: what burns, then what was wrecked last, for that is what the ship died of; then the worst hurt.
func _rank(i: int) -> float:
	var kind := state_of(i, world.now)
	return kind * 1000.0 + (_wrecked_at.get(i, 0.0) if kind == 2 else (1.0 - _rooms[i]) * 10.0) - i * 0.001


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed: view.zoom(0.9)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed: view.zoom(1.1)
		else: _drag = e.button_index if e.pressed else 0
	elif e is InputEventMouseMotion:
		if _drag:
			view.orbit(e.relative * 0.0055 * Settings.get_v("control/mouse_speed"))
		else:
			_hover = view.part_at(e.position)


func _process(dt: float) -> void:
	var d := Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_down", "cam_up"))
	if d.length() > 0.18 and not UI.top_sheet():
		view.orbit(Vector2(-d.x, d.y) * dt * 1.6)
	if Settings.pad:
		var z := Input.get_action_strength("zoom_out") - Input.get_action_strength("zoom_in")
		if absf(z) > 0.18:
			view.zoom(1.0 + z * dt * 1.4)


## A square of the key: shape as well as colour.
class Mark extends Control:
	var tint := Color.WHITE
	var kind := 0
	static func make(c: Color, k: int) -> Mark:
		var m := Mark.new()
		m.tint = c
		m.kind = k
		m.custom_minimum_size = Vector2(18, 18)
		m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return m
	func _draw() -> void:
		var r := Rect2(2, 2, 14, 14)
		draw_rect(r, Color(tint, [0.25, 0.6, 0.55, 1.0][kind]))
		draw_rect(r, tint, false, 1.5)
		if kind == 2:
			draw_line(Vector2(3, 3), Vector2(15, 15), UI.TEXT, 2.0, true)
			draw_line(Vector2(15, 3), Vector2(3, 15), UI.TEXT, 2.0, true)
