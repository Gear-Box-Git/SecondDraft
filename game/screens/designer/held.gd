class_name HeldPart
extends Node3D
## The part being carried. Inside parts float over lit squares with a line at each corner; outside parts hang on the crane cable.

const LIFT := 1.15
var part := ""
var inside := true
var rot := false
## Where it came from: index of an inside part, a mount id, or null for a new one.
var from: Variant = null
var fits := false
var why := ""
## Aim point it glides towards.
var goal := Vector3.ZERO
var model3d: PartModel
## Half its longest side, for placing words beside it.
var reach := 1.0
var _lines: Array[MeshInstance3D] = []
var _v := Vector3.ZERO
var _tilt := Vector2.ZERO
var _size := Vector2i.ONE
var _turn := 0.0
var _arrived := false
var _seat := Quaternion.IDENTITY


static func make(id: String, turned: bool, origin: Variant) -> HeldPart:
	var h := HeldPart.new()
	h.part = id
	h.inside = Core.inside.has(id)
	h.rot = turned
	h.from = origin
	h.model3d = PartModel.make(id)
	h.add_child(h.model3d)
	h._turn = -PI / 2.0 if turned else 0.0
	if h.inside:
		for i in 4:
			var b := BoxMesh.new()
			b.size = Vector3(0.035, 1, 0.035)
			var l := Models.mesh(b, Models.line_mat(UI.FIT))
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.add_child(l)
			h._lines.append(l)
	else:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.5, 2.2, 1.5)
		lamp.light_color = Color("dfeaff")
		lamp.light_energy = 2.0
		lamp.omni_range = 4.5
		h.add_child(lamp)
	h.model3d.body.ready.connect(func() -> void: h.reach = Thumbs.bounds(h.model3d).size[Thumbs.bounds(h.model3d).size.max_axis_index()] * 0.5, CONNECT_ONE_SHOT)
	h._resize()
	return h


func _resize() -> void:
	if inside:
		_size = DesignModel.extent({"part": part, "rot": rot})


func turn() -> void:
	rot = not rot
	_resize()


func jump_to(p: Vector3) -> void:
	goal = p
	position = p
	_v = Vector3.ZERO
	_arrived = true


## Points outside parts the way the mount under them faces.
func face_like(face: String) -> void:
	var b := Models.seat(part, face)
	# Port racks are mirrored; a mirror cannot be turned into, so it is flipped at once.
	model3d.body.scale.z = -1.0 if b.determinant() < 0 else 1.0
	_seat = Quaternion.IDENTITY if b.determinant() < 0 else b.get_rotation_quaternion()


func set_fit(ok: bool, reason: String) -> void:
	fits = ok
	why = reason
	var c := UI.FIT if ok else UI.NOFIT
	for l in _lines:
		(l.material_override as StandardMaterial3D).albedo_color = c
	model3d.wash(c, 0.0 if ok else 0.22)


func _process(dt: float) -> void:
	dt = minf(dt, 0.04)
	if not _arrived:
		jump_to(goal)
	var k := 420.0 if inside else 170.0
	var damp := 34.0 if inside else 17.0
	var a := (goal - position) * k - _v * damp
	if UI.still():
		position = goal
		_v = Vector3.ZERO
	else:
		_v += a * dt
		position += _v * dt
	# Swing back against the movement, like a weight on a cable.
	var want := Vector2(clampf(-_v.x * 0.022, -0.4, 0.4), clampf(-_v.z * 0.022, -0.4, 0.4)) * (0.35 if inside else 1.0)
	_tilt = _tilt.lerp(want, 1.0 - exp(-9.0 * dt))
	if inside:
		_turn = lerp_angle(_turn, -PI / 2.0 if rot else 0.0, 1.0 - exp(-20.0 * dt))
		model3d.basis = Basis(Vector3.BACK, -_tilt.x) * Basis(Vector3.RIGHT, _tilt.y) * Basis(Vector3.UP, _turn)
		var drop := goal.y - LIFT
		for i in 4:
			var c := Vector2(-1 if i % 2 == 0 else 1, -1 if i < 2 else 1) * Vector2(_size) * 0.49
			var h := maxf(0.05, position.y - drop)
			_lines[i].position = Vector3(c.x, -h / 2.0, c.y)
			_lines[i].scale.y = h
	else:
		var t := Basis(Vector3.BACK, -_tilt.x) * Basis(Vector3.RIGHT, _tilt.y)
		model3d.basis = Basis(model3d.basis.get_rotation_quaternion().slerp(t.get_rotation_quaternion() * _seat, 1.0 - exp(-14.0 * dt)))
