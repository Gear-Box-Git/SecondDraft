class_name ShipView
extends Node3D
## The picture on the drawing board: the ship outside in its gantry, all decks lifted apart, or one deck alone.
## Shows a DesignModel; knows nothing about panels. `mode` is "outside", "all" or a deck number.

const FOV := 26.0
const RING := {"S": 0.5, "M": 0.82, "L": 1.25}

var model: DesignModel
var cam: Camera3D
var mode: Variant = "outside"
var decks: Array[DeckView] = []
var ship: Node3D
var shell: Node3D
var mounts := {} # id -> {node, ring, info, part: PartModel or null}
var gantry: Gantry
var space: Space
## Pixels (in the 1600x900 picture) the panels cover: left, top, right, bottom.
var margins := Vector4(40, 130, 380, 200)

var yaw := 0.6
var pitch := 0.6
var dist := 30.0
var pivot := Vector3.ZERO
var _want := {"yaw": 0.6, "pitch": 0.6, "dist": 30.0, "pivot": Vector3.ZERO}
var _shake := 0.0
var _shell_out := 0.0
var _hull_id := ""


func setup(m: DesignModel) -> void:
	model = m
	space = Space.make({"sky": "clear", "dust_energy": 1.7, "star_amount": 0.5, "ambient": 0.45, "key": 1.9, "rim": 1.5,
		"sun_dir": Vector3(0.35, -0.75, -0.6), "rim_dir": Vector3(-0.9, -0.1, 0.25)})
	add_child(space)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.5
	cam.far = 600.0
	add_child(cam)
	ship = Node3D.new()
	add_child(ship)
	gantry = Gantry.new()
	add_child(gantry)
	rebuild()


# ---- building ----

## New hull: everything is made again. Otherwise only parts that differ are.
func rebuild() -> void:
	var h := model.hull()
	if _hull_id != h["id"]:
		_hull_id = h["id"]
		for c in ship.get_children():
			c.queue_free()
		decks.clear()
		mounts.clear()
		for k in h["decks"].size():
			var d := DeckView.new()
			ship.add_child(d)
			d.setup(h, k)
			decks.append(d)
		shell = Models.hull(h["id"])
		Models.tell(shell, "thrust", 0.0) # moored: the engines are cold
		ship.add_child(shell)
		for m in h["mounts"]:
			_make_mount(m)
		gantry.setup(h, Models.mesh_box(shell))
		_place_decks(true)
		reset_camera(true)
	refresh_parts()


func refresh_parts() -> void:
	for d in decks:
		d.clear_parts()
	var list: Array = model.design["inside"]
	for i in list.size():
		if list[i]["deck"] < decks.size() and Core.inside.has(list[i]["part"]):
			decks[list[i]["deck"]].set_part(i, list[i])
	for id: String in mounts:
		var part := DesignModel.on_mount(model.design, id)
		var m: Dictionary = mounts[id]
		if m["part"] and m["part"].part_id != part:
			m["part"].queue_free()
			m["part"] = null
		if part != "" and m["part"] == null:
			m["part"] = PartModel.make(part)
			m["part"].basis = mount_basis(m["info"]["face"]).inverse() * Models.seat(part, m["info"]["face"])
			m["node"].add_child(m["part"])
		m["ring"].visible = part == ""


## The frame of a mount: x to the bow, y away from the hull.
static func mount_basis(face: String) -> Basis:
	return Models.seat("", face)


func _make_mount(m: Dictionary) -> void:
	var n := Node3D.new()
	n.transform = Transform3D(mount_basis(m["face"]), Models.drawn(Vector3(m["pos"][0], m["pos"][1], m["pos"][2])))
	shell.add_child(n)
	var r: float = RING[m["size"]]
	var ring := Node3D.new()
	var t := TorusMesh.new()
	t.inner_radius = r - 0.05
	t.outer_radius = r + 0.05
	t.rings = 48
	t.ring_segments = 8
	var glow := Models.mesh(t, Models.glow_mat(UI.BLUE, 2.2))
	glow.position.y = 0.08
	var disc := CylinderMesh.new()
	disc.top_radius = r - 0.05
	disc.bottom_radius = r
	disc.height = 0.1
	var plate := Models.mesh(disc, Models.flat_mat(Color("14181f"), 0.6, 0.5))
	ring.add_child(glow)
	ring.add_child(plate)
	var studs := SurfaceTool.new()
	studs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var a := TAU * i / 6.0
		Models.box(studs, Vector3(cos(a) * r * 0.72, 0.06, sin(a) * r * 0.72), Vector3.ONE * r * 0.13)
	ring.add_child(Models.mesh(studs.commit(), Models.flat_mat(Color("8d929b"))))
	n.add_child(ring)
	mounts[m["id"]] = {"node": n, "ring": ring, "glow": glow, "info": m, "part": null}


# ---- the three views ----

func is_outside() -> bool:
	return mode is String and mode == "outside"


func show_mode(m: Variant, at_once := false) -> void:
	var was_out := is_outside()
	mode = m
	_place_decks(at_once)
	if was_out != is_outside() or at_once:
		reset_camera(at_once)
	else:
		_frame(at_once)
	UI.sound("tab")


func deck_gap() -> float:
	var h := model.hull()
	return (h["width"] * 0.82 + h["length"] * 0.57) * 0.36 + 1.0


func deck_y(k: int) -> float:
	if mode is int:
		return 0.0 if k == mode else (k - mode) * 9.0
	var n := decks.size()
	if is_outside():
		return (k - n / 2.0) * Core.deck_height * Models.RISE
	return (k - (n - 1) / 2.0) * deck_gap()


func _place_decks(at_once: bool) -> void:
	var out := is_outside()
	at_once = at_once or UI.still()
	# Inside, clean white light: warm light from the side would turn every part the same copper.
	space.rim.light_energy = 1.5 if out else 0.22
	space.sun.light_energy = 1.9 if out else 2.1
	space.env.ambient_light_energy = 0.45 if out else 0.8
	gantry.visible = out
	for k in decks.size():
		var d := decks[k]
		var on: bool = not out and (not mode is int or mode == k)
		if d.has_meta("tween"):
			d.get_meta("tween").kill()
		if at_once:
			d.position.y = deck_y(k)
			d.visible = on
			continue
		if on and not d.visible:
			d.visible = true
			if mode is int:
				d.position.y = signf(d.position.y) * minf(absf(d.position.y), 5.0)
		var t := d.create_tween()
		d.set_meta("tween", t)
		t.tween_property(d, "position:y", deck_y(k), 0.38 if on else 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if not on:
			t.tween_callback(func() -> void: d.visible = false)
	if shell.has_meta("tween"):
		shell.get_meta("tween").kill()
	if at_once:
		shell.visible = out
		shell.position.y = 0.0
		_see_through(shell, 0.0)
		return
	shell.visible = true
	var s := shell.create_tween().set_parallel()
	shell.set_meta("tween", s)
	s.tween_property(shell, "position:y", 0.0 if out else 7.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if out else Tween.EASE_IN)
	s.tween_method(func(a: float) -> void:
		_shell_out = a
		_see_through(shell, a), _shell_out, 0.0 if out else 1.0, 0.26)
	s.chain().tween_callback(func() -> void: shell.visible = out)


func _see_through(n: Node, a: float) -> void:
	Models.tell(n, "fade", a)
	for m: Dictionary in mounts.values():
		m["ring"].scale = Vector3.ONE * maxf(0.01, 1.0 - a)


# ---- camera ----

func reset_camera(at_once := false) -> void:
	if is_outside():
		_want["yaw"] = 0.16
		_want["pitch"] = 0.2
	else:
		_want["yaw"] = 0.62
		_want["pitch"] = 0.6
	_frame(at_once)


## Sets distance and pivot so the ship fills the space the panels leave.
func _frame(at_once := false) -> void:
	var h := model.hull()
	var half := Vector3(h["length"] / 2.0 + 0.4, 0.8, h["width"] / 2.0 + 0.4)
	var c := Vector3(0, 0.3, 0)
	if is_outside():
		# The hull reaches well past its decks fore and aft.
		var b := Models.mesh_box(shell)
		half = Vector3(b.size.x / 2.0 + 0.4, h["decks"].size() * Models.RISE + 1.2, h["width"] / 2.0 + 0.9)
		c = Vector3(b.get_center().x, 0, 0)
	elif not mode is int:
		half.y = deck_gap() * (decks.size() - 1) / 2.0 + 0.8
	else:
		# One deck may be shorter than the ship: frame the deck itself.
		var d: Dictionary = h["decks"][mode]
		c.x = d["offset"] + d["widths"].size() / 2.0 - h["length"] / 2.0
		half.x = d["widths"].size() / 2.0 + 0.5
		half.z = d["widths"].max() / 2.0 + 0.5
	var view := get_viewport().get_visible_rect().size
	var tv := tan(deg_to_rad(FOV / 2.0))
	var th := tv * view.x / view.y
	var fx := th * maxf(0.3, 1.0 - (margins.x + margins.z) / view.x)
	var fy := tv * maxf(0.3, 1.0 - (margins.y + margins.w) / view.y)
	var b := _basis(_want["yaw"], _want["pitch"])
	var need := 0.0
	for i in 8:
		var p := Vector3(half.x if i & 1 else -half.x, half.y if i & 2 else -half.y, half.z if i & 4 else -half.z) * b
		need = maxf(need, maxf(absf(p.x) / fx, absf(p.y) / fy) + p.z)
	_want["dist"] = need * (1.02 if is_outside() else (0.71 if mode is int else 0.86))
	_want["pivot"] = c
	if at_once:
		yaw = _want["yaw"]; pitch = _want["pitch"]; dist = _want["dist"]; pivot = _want["pivot"]
		_apply_camera()


static func _basis(y: float, p: float) -> Basis:
	return Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, -p)


func orbit(d: Vector2) -> void:
	_want["yaw"] -= d.x
	_want["pitch"] = clampf(_want["pitch"] + d.y * (-1.0 if Settings.get_v("control/invert_y") else 1.0), -1.35 if is_outside() else 0.18, 1.45)


func zoom(f: float) -> void:
	_want["dist"] = clampf(_want["dist"] * f, 7.0, 90.0)


## Turns and moves the camera to look at a place in the ship.
func fly_to(local: Vector3, normal := Vector3.ZERO) -> void:
	_want["pivot"] = local
	_want["dist"] = clampf(_want["dist"] * 0.7, 11.0, 26.0)
	if normal != Vector3.ZERO:
		face(normal)


## Turns the camera so a face of the hull can be seen, by the shortest way.
func face(normal: Vector3) -> void:
	var goal: float = _want["yaw"]
	if normal.z > 0.5: goal = 0.2
	elif normal.z < -0.5: goal = PI - 0.2
	_want["yaw"] = _want["yaw"] + wrapf(goal - _want["yaw"], -PI, PI)
	if normal.y > 0.5: _want["pitch"] = maxf(_want["pitch"], 0.42)
	elif normal.y < -0.5: _want["pitch"] = minf(_want["pitch"], -0.42)
	else: _want["pitch"] = clampf(_want["pitch"], -0.25, 0.35)


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount * Settings.get_v("access/screen_shake") * (0.0 if UI.still() else 1.0))


## How far the hull reaches towards the camera from its middle, along the view direction `n`.
func front(n: Vector3) -> float:
	var b := Models.mesh_box(shell)
	return b.size.x * 0.4 * absf(n.x) + maxf(b.end.y, -b.position.y) * 0.5 * absf(n.y) + b.size.z * 0.5 * absf(n.z)


func to_cam() -> Vector3:
	return _basis(yaw, pitch).z


func _process(dt: float) -> void:
	var k := 1.0 - exp(-11.0 * dt)
	if UI.still():
		k = 1.0
	yaw = lerpf(yaw, _want["yaw"], k)
	pitch = lerpf(pitch, _want["pitch"], k)
	dist = lerpf(dist, _want["dist"], k)
	pivot = pivot.lerp(_want["pivot"], k)
	_shake = maxf(0.0, _shake - dt * 2.4)
	_apply_camera()
	var tc := to_cam()
	for d in decks:
		if d.visible:
			d.turn_walls(tc, dt)


func _apply_camera() -> void:
	var b := _basis(yaw, pitch)
	var view := get_viewport().get_visible_rect().size
	cam.basis = b
	cam.position = pivot + b.z * dist
	# Slide the picture so the ship sits in the middle of the space the panels leave.
	var tv := tan(deg_to_rad(FOV / 2.0))
	# With all decks shown, the call-outs on the right need some of the room.
	var words := 60.0 if mode is String and mode == "all" else 0.0
	cam.h_offset = (margins.z + words - margins.x) / view.y * tv * dist
	cam.v_offset = (margins.y - margins.w) / view.y * tv * dist
	if _shake > 0.0:
		cam.h_offset += randf_range(-1, 1) * _shake * 0.07
		cam.v_offset += randf_range(-1, 1) * _shake * 0.07


# ---- what is under the pointer ----

func screen(p: Vector3) -> Vector2:
	return cam.unproject_position(p)


## {deck, sq} for the square under a screen point on the decks being shown; {} when none.
func square_at(at: Vector2, only_deck := -1) -> Dictionary:
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var best := {}
	var near := INF
	for d in decks:
		if not d.visible or (mode is int and d.deck != mode) or (only_deck >= 0 and d.deck != only_deck) or absf(dir.y) < 0.001:
			continue
		var t := (d.global_position.y - from.y) / dir.y
		var p := from + dir * t
		var h := model.hull()
		var sq := Vector2i(floori(p.x + h["length"] / 2.0), floori(p.z + h["width"] / 2.0))
		var inside := Rect2i(-1, -1, h["length"] + 2, h["width"] + 2).has_point(sq) if mode is int else d.has(sq.x, sq.y)
		if t > 0 and t < near and inside:
			near = t
			best = {"deck": d.deck, "sq": sq, "at": p}
	return best


## Index of the inside part whose body is under a screen point, or -1.
func part_at(at: Vector2) -> int:
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var best := -1
	var near := INF
	for d in decks:
		if not d.visible or (mode is int and d.deck != mode):
			continue
		for i: int in d.parts:
			var p: Dictionary = model.design["inside"][i]
			var e := DesignModel.extent(p)
			var c: Vector3 = d.global_position + d.parts[i].position
			var box := AABB(c - Vector3(e.x / 2.0 - 0.06, 0, e.y / 2.0 - 0.06), Vector3(e.x - 0.12, 0.85, e.y - 0.12))
			var hit: Variant = box.intersects_ray(from, dir)
			if hit != null and from.distance_to(hit) < near:
				near = from.distance_to(hit)
				best = i
	return best


## The mount nearest a screen point, or "". `reach` widens the ring, for a held part.
func mount_at(at: Vector2, reach := 1.25) -> String:
	var best := ""
	var near := INF
	for id: String in mounts:
		var m: Dictionary = mounts[id]
		var n: Node3D = m["node"]
		if n.global_basis.y.dot(to_cam()) < 0.02:
			continue
		var r: float = RING[m["info"]["size"]]
		var c := screen(n.global_position)
		var px := (screen(n.global_position + cam.global_basis.x * r) - c).length() * reach
		var q := c.distance_to(at)
		if q < maxf(px, 26.0) and q < near:
			near = q
			best = id
	return best


func deck_point(deck: int, sq: Vector2, up := 0.0) -> Vector3:
	return decks[deck].global_position + decks[deck].square_pos(sq) + Vector3(0, up, 0)


func part_point(i: int) -> Vector3:
	var p: Dictionary = model.design["inside"][i]
	return decks[p["deck"]].global_position + DesignModel.part_pos(model.hull(), p) * Vector3(1, 0, 1) + Vector3(0, 0.55, 0)


## Puts the camera on a problem's place.
func fly_to_inside(i: int) -> void:
	var p: Dictionary = model.design["inside"][i]
	show_mode(int(p["deck"]))
	fly_to(DesignModel.part_pos(model.hull(), p) * Vector3(1, 0, 1))


func fly_to_mount(id: String) -> void:
	show_mode("outside")
	var n: Node3D = mounts[id]["node"]
	fly_to(n.position, n.basis.y)


func set_ring(id: String, color: Color, energy: float) -> void:
	var g: MeshInstance3D = mounts[id]["glow"]
	var m: StandardMaterial3D = g.material_override
	m.albedo_color = color
	m.emission = color
	m.emission_energy_multiplier = energy
