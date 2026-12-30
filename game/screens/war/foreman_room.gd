class_name ForemanRoom
extends Control
## The choice at Timekeeping, made where it happens: three cores in a dark room, a door with a lamp over it, and a switch.
## `await answered` gives the option taken. What is chosen is seen: the room lights up from end to end, or goes dark core by core.

signal answered(option: int)

var _world: Node3D
var _cam: Camera3D
var _cores: Array[Node3D] = []
var _glows: Array[OmniLight3D] = []
var _bank: Array[Node3D] = []
var _lamp: OmniLight3D
var _fill: OmniLight3D
var _panel: Control
var _words: Label
var _first: Button
var _t := 0.0
var _done := -1
var _since := 0.0


static func make(c: Dictionary) -> ForemanRoom:
	var r := ForemanRoom.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	r._build_room()
	r._build_words(c)
	return r


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cam.make_current()
	Music.play("foreman")
	Music.intensity(0.15)
	_pose()
	_first.grab_focus()
	if not UI.still() and not App.is_scripted():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.8)


func _build_room() -> void:
	var hold := SubViewportContainer.new()
	hold.stretch = true
	hold.set_anchors_preset(Control.PRESET_FULL_RECT)
	hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hold)
	var port := SubViewport.new()
	port.own_world_3d = true
	port.msaa_3d = Viewport.MSAA_4X
	hold.add_child(port)
	_world = Node3D.new()
	port.add_child(_world)
	var space := Space.make({"sky": "clear", "dust_energy": 1.4, "dust_turn": -1.9, "ambient": 0.10, "key": 0.0, "rim": 0.0, "glow": 0.9, "planet_size": 0.0})
	space.sun.visible = false
	space.rim.visible = false
	_world.add_child(space)
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.fov = 44
	_world.add_child(_cam)
	# A long room: x from -7 to 7, the far wall at z = -4, the door at the right-hand end.
	var floor_a: Array[Transform3D] = []
	var floor_b: Array[Transform3D] = []
	for x in range(-7, 8):
		for z in range(-3, 6):
			(floor_b if (x * 7 + z * 3) % 5 == 0 else floor_a).append(Transform3D(Basis(), Vector3(x, 0, z)))
	_world.add_child(Models.many(Models.mesh_of("deck/floor_a.glb"), floor_a))
	_world.add_child(Models.many(Models.mesh_of("deck/floor_b.glb"), floor_b))
	var tall: Array[Transform3D] = []
	for x in range(-7, 8):
		tall.append(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, -3.5)))
	for z in range(-3, 6):
		tall.append(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(-7.5, 0, z)))
		if z != -1:
			tall.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(7.5, 0, z)))
	var upper: Array[Transform3D] = []
	for t in tall:
		upper.append(t.translated(Vector3(0, 1.84, 0)))
	upper.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(7.5, 1.84, -1)))
	_world.add_child(Models.many(Models.mesh_of("deck/wall_tall.glb"), tall + upper))
	var door := Models.make("deck/doorway.glb")
	door.position = Vector3(7.5, 0, -1)
	door.rotation.y = PI / 2.0
	door.scale = Vector3(1.0, 1.42, 1.0)
	_world.add_child(door)
	_lamp = _light(Vector3(6.6, 2.1, -1), Color("ffcf8a"), 2.6, 5.5)
	# The three cores, and the banks of cells that keep them awake.
	for i in 3:
		var core := Models.make("rooms/computer_l.glb")
		core.position = Vector3(-3.9 + i * 3.7, 0, -1.4 + absf(i - 1.0) * 0.25)
		core.scale = Vector3.ONE * 1.12
		core.rotation.y = (1 - i) * 0.35
		_world.add_child(core)
		_cores.append(core)
		_glows.append(_light(core.position + Vector3(0, 1.5, 1.5), Color("58f0c0"), 1.5, 4.6))
	for i in 12:
		var cell := Models.make("rooms/battery_s.glb")
		cell.position = Vector3(-6.4 + i * 1.12, 0, -3.0)
		_world.add_child(cell)
		_bank.append(cell)
	# The switch: a small console by itself in the light.
	var desk := Models.make("rooms/computer_s.glb")
	desk.position = Vector3(2.9, 0, 1.9)
	desk.rotation.y = 0.5
	_world.add_child(desk)
	_bank.append(desk)
	_fill = _light(Vector3(-1.0, 3.3, 3.2), Color("8fb4e8"), 0.55, 11.0)
	_power(0.5, 0.0)


func _light(at: Vector3, c: Color, energy: float, reach: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = c
	o.light_energy = energy
	o.omni_range = reach
	_world.add_child(o)
	return o


func _power(cores: float, cells: float) -> void:
	for c in _cores:
		Models.tell(c, "power", cores)
	for c in _bank:
		Models.tell(c, "power", cells)


func _build_words(c: Dictionary) -> void:
	var p := Emblem.person(c["who"])
	var v := UI.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_left = 110; v.offset_right = -110; v.offset_bottom = -52; v.offset_top = -52
	_panel = v
	add_child(v)
	var said := UI.slab(UI.EMBER)
	v.add_child(said)
	var h := UI.hbox(20)
	said.add_child(h)
	var e := Emblem.make(c["who"], 104)
	e.talking = true
	e.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(e)
	var w := UI.vbox(0)
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(w)
	var top := UI.hbox(10)
	top.add_child(UI.label(p["name"], "Head", UI.EMBER))
	top.add_child(UI.label(p["role"], "Small", UI.DIM))
	w.add_child(top)
	_words = UI.wrapped(c["text"], "Body")
	w.add_child(_words)
	var row := UI.hbox(14)
	v.add_child(row)
	for i in c["options"].size():
		var o: Array = c["options"][i]
		var b := UI.vbox(2)
		b.add_child(UI.wrapped(o[0], "Title"))
		b.add_child(UI.wrapped(o[1], "Small", UI.DIM))
		var card := UI.card(b, func() -> void: _take(i), "Tab" if i == 0 else "TabEmber")
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_FILL
		row.add_child(card)
		if i == 0:
			_first = card
	var l := UI.label("This stays decided.", "Small", UI.TEXT)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 0.85))
	v.add_child(l)


func _take(i: int) -> void:
	if _done >= 0:
		return
	_done = i
	UI.sound("power_back" if i == 0 else "power_short")
	Music.intensity(0.8 if i == 0 else 0.0)
	if App.is_scripted():
		answered.emit(i)
		return
	_panel.create_tween().tween_property(_panel, "modulate:a", 0.0, 0.35)


func _pose() -> void:
	var k := 0.4 if UI.still() else 1.0 - exp(-_t * 0.07)
	_cam.look_at_from_position(Vector3(-3.4, 2.15, 7.4).lerp(Vector3(-1.2, 1.75, 5.6), k), Vector3(1.0, 0.25, -1.2))


func _process(dt: float) -> void:
	_t += dt
	_pose()
	if _done < 0:
		# They breathe, not quite together.
		for i in 3:
			_glows[i].light_energy = 1.5 + (0.0 if UI.still() else 0.35 * sin(_t * 0.9 + i * 0.8))
		return
	_since += dt
	_show(_since)
	if _since > 3.6:
		answered.emit(_done)
		set_process(false)


## How the room looks `s` seconds after the answer.
func _show(s: float) -> void:
	if _done == 0:
		# Shared: light runs along the cells and every core comes fully awake.
		for i in _bank.size():
			Models.tell(_bank[i], "power", clampf(s * 5.0 - i * 0.55, 0.0, 1.0))
		for i in 3:
			var up := clampf(s * 1.4 - i * 0.5, 0.0, 1.0)
			Models.tell(_cores[i], "power", lerpf(0.5, 1.0, up))
			_glows[i].light_energy = lerpf(1.5, 4.0, up)
		_lamp.light_energy = lerpf(2.6, 5.0, clampf(s, 0.0, 1.0))
		_fill.light_energy = lerpf(0.55, 1.6, clampf(s * 0.6, 0.0, 1.0))
	else:
		# Cut: one, two, three. The lamp over the door is the last thing left on.
		for i in 3:
			var left := 1.0 if s < 0.5 + i * 0.8 else 0.0
			Models.tell(_cores[i], "power", 0.5 * left)
			_glows[i].light_energy = 1.5 * left
		_fill.light_energy = lerpf(0.55, 0.12, clampf(s / 3.0, 0.0, 1.0))


# ---- for scripted pictures ----

func dev_after(option: int, secs: float) -> void:
	_done = option
	_panel.visible = false
	_show(secs)
	set_process(false)
