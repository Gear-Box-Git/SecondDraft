class_name Gantry
extends Node3D
## The dock round the ship: lattice posts and beams, work lamps, and the crane whose trolley follows the held part.

var top := 9.0
var half := Vector2(12, 7)
## How far the frame runs, stern and bow: past the real hull, so that no post stands in front of the prow.
var ends := Vector2(-12, 12)
var _trolley: Node3D
var _cable: MeshInstance3D
var _frame: Node3D
## Where the held part hangs, or null.
var load_at: Variant = null
var _trolley_x := 0.0
var _trolley_v := 0.0


func setup(h: Dictionary, hull := AABB()) -> void:
	if _frame:
		_frame.queue_free()
	_frame = Node3D.new()
	add_child(_frame)
	half = Vector2(h["length"] / 2.0 + 2.6, h["width"] / 2.0 + 2.8)
	ends = Vector2(minf(-half.x, hull.position.x - 1.3), maxf(half.x, hull.end.x + 1.3))
	top = h["decks"].size() + 5.2
	var low: float = -h["decks"].size() - 3.6
	var steel := Models.flat_mat(Color("6f655e"), 0.55, 0.65)
	var w := 0.95
	for x in [ends.x, ends.y]:
		for z in [-half.y, half.y]:
			if z > 0 and h["length"] < 0:
				continue
			_frame.add_child(Models.mesh(Models.truss(Vector3(x, low, z), Vector3(x, top, z), w), steel))
		_frame.add_child(Models.mesh(Models.truss(Vector3(x, top, -half.y), Vector3(x, top, half.y), w), steel))
		_frame.add_child(Models.mesh(Models.truss(Vector3(x, low, -half.y), Vector3(x, low, half.y), w), steel))
	for z in [-half.y]:
		_frame.add_child(Models.mesh(Models.truss(Vector3(ends.x, top, z), Vector3(ends.y, top, z), w), steel))
		_frame.add_child(Models.mesh(Models.truss(Vector3(ends.x, low, z), Vector3(ends.y, low, z), w), steel))
	# The crane runs along the middle.
	_frame.add_child(Models.mesh(Models.truss(Vector3(ends.x, top, 0), Vector3(ends.y, top, 0), w), steel))
	var lamps := SurfaceTool.new()
	lamps.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var x := lerpf(ends.x + 2.0, ends.y - 2.0, i / 4.0)
		Models.box(lamps, Vector3(x, top - 0.62, 0.3), Vector3(0.7, 0.08, 0.18))
	_frame.add_child(Models.mesh(lamps.commit(), Models.glow_mat(Color("fff0c8"), 3.0)))
	if _trolley == null:
		_trolley = Node3D.new()
		var b := SurfaceTool.new()
		b.begin(Mesh.PRIMITIVE_TRIANGLES)
		Models.box(b, Vector3(0, -0.55, 0), Vector3(1.5, 0.35, 1.3))
		Models.box(b, Vector3(0, -0.85, 0), Vector3(0.6, 0.35, 0.6))
		_trolley.add_child(Models.mesh(b.commit(), Models.flat_mat(Color("c98a2b"), 0.5, 0.4)))
		add_child(_trolley)
		var c := CylinderMesh.new()
		c.top_radius = 0.075
		c.bottom_radius = 0.075
		c.height = 1.0
		c.radial_segments = 8
		_cable = Models.mesh(c, Models.flat_mat(Color("8f8a84"), 0.4, 0.8))
		add_child(_cable)
	_trolley.position = Vector3(_trolley_x, top, 0)


func _process(dt: float) -> void:
	if _trolley == null or not visible:
		return
	_cable.visible = load_at != null
	if load_at == null:
		return
	var goal := clampf(load_at.x - 0.6, ends.x + 1.0, ends.y - 1.0)
	# The trolley is heavy: it lags, then settles.
	_trolley_v += ((goal - _trolley_x) * 60.0 - _trolley_v * 13.0) * minf(dt, 0.05)
	_trolley_x += _trolley_v * minf(dt, 0.05)
	if UI.still():
		_trolley_x = goal
	_trolley.position = Vector3(_trolley_x, top, clampf(load_at.z, -half.y, half.y))
	var a := _trolley.position + Vector3(0, -1.0, 0)
	var b: Vector3 = load_at
	var d := b - a
	if d.length() < 0.1:
		return
	_cable.position = (a + b) / 2.0
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD).normalized()
	_cable.basis = Basis(x, y, x.cross(y)).scaled_local(Vector3(1, d.length(), 1))
