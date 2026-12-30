class_name Models
extends RefCounted
## Finds the models made in art/. Everything shares the rules' axes: +x bow, +y up, +z starboard, 1 unit = 1 deck square.
## Inside parts stand on y = 0, centred on their squares, un-rotated. Outside parts sit on their mount with +y away from the hull.

const DIR := "res://assets/models/"
## The rules have decks two units apart. They are drawn this much of that, so that hulls are long and low. Everything placed in or
## on a hull goes through `drawn`; the hull models already are (`RISE` in art/hulls.py says the same), and what is
## hung on them (turrets, racks) keeps its shape.
const RISE := 0.72
static var _cache := {}


static func scene(path: String) -> PackedScene:
	if not _cache.has(path):
		_cache[path] = load(DIR + path) if ResourceLoader.exists(DIR + path) else null
	return _cache[path]


static func make(path: String) -> Node3D:
	var s := scene(path)
	return s.instantiate() if s else null


## A place in a ship, from the rules' units to where it is drawn on the hull.
static func drawn(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y * RISE, p.z)


static func hull(id: String, low := false) -> Node3D:
	return make("hulls/%s%s.glb" % [id, "_low" if low else ""])


static func part(id: String) -> Node3D:
	return make(("rooms/" if Core.inside.has(id) else "parts/") + id + ".glb")


## A single mesh out of a model with one part in it (deck pieces), for a MultiMesh.
static func mesh_of(path: String) -> Mesh:
	var n := make(path)
	var m: Mesh = null
	if n:
		var found := n.find_children("*", "MeshInstance3D", true, false)
		m = found[0].mesh
		n.free()
	return m


## Many copies of one mesh in one draw.
static func many(m: Mesh, places: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	return i


## Side parts (racks, boosters, emitters) are drawn with their back to the hull and +z outward; the rest have +y outward.
static func is_side_part(id: String) -> bool:
	return Core.outside.has(id) and Core.part(id)["faces"] == ["port", "starboard"]


## How a part sits on a mount of this face, in ship axes. Port racks are mirrored, not turned, so they still point at the bow.
static func seat(id: String, face: String) -> Basis:
	if is_side_part(id):
		return Basis(Vector3.RIGHT, Vector3.UP, Vector3.BACK if face != "port" else Vector3.FORWARD)
	match face:
		"bottom": return Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1))
		"starboard": return Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
		"port": return Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
	return Basis.IDENTITY


## Sets one of the art shaders' per-copy values (power, thrust, fade, mark, wreck, level..) on a whole model.
static func tell(n: Node, key: String, v: Variant) -> void:
	for g: Node in [n] + n.find_children("*", "GeometryInstance3D", true, false):
		if g is GeometryInstance3D:
			g.set_instance_shader_parameter(key, v)


## A whole ship from a design as it looks from outside. `ember` swaps the livery.
static func ship(d: Dictionary, ember := false, low := false) -> Node3D:
	var n := Node3D.new()
	var h := hull(d["hull"], low)
	n.add_child(h)
	for o in d["outside"]:
		for m in Core.hull(d["hull"])["mounts"]:
			if m["id"] == o["mount"]:
				var p := part(o["part"])
				p.transform = Transform3D(seat(o["part"], m["face"]), drawn(Vector3(m["pos"][0], m["pos"][1], m["pos"][2])))
				n.add_child(p)
	if ember:
		livery(n, true)
	return n


static var _plume: Mesh
static var _plume_mat: ShaderMaterial


## Lights a ship's engines and hangs an exhaust behind each nozzle and booster. Change it later with
## `Models.tell(ship, "thrust", 0..1)`, which moves the glow and the exhausts together.
static func plumes(n: Node3D, thrust := 0.7, ember := false) -> void:
	if _plume == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var round := 20
		var steps := 10
		for i in steps:
			for k in round:
				var q := func(a: int, b: int) -> void:
					var t := float(a) / steps
					var w := TAU * b / round
					var r := lerpf(0.86, 0.12, pow(t, 0.8))
					st.set_uv(Vector2(float(b) / round, t))
					st.set_normal(Vector3(-0.12, cos(w), sin(w)).normalized())
					st.add_vertex(Vector3(-t * 7.0, cos(w) * r, sin(w) * r))
				q.call(i, k); q.call(i + 1, k); q.call(i, k + 1)
				q.call(i, k + 1); q.call(i + 1, k); q.call(i + 1, k + 1)
		_plume = st.commit()
		_plume_mat = ShaderMaterial.new()
		_plume_mat.shader = load("res://world/plume.gdshader")
	for e: Node3D in n.find_children("engine_*", "Node3D", true, false):
		if e.has_node("plume"):
			continue
		var m := mesh(_plume, _plume_mat)
		m.name = "plume"
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.set_instance_shader_parameter("ember", 1.0 if ember else 0.0)
		m.set_instance_shader_parameter("seed", e.position.y * 3.1 + e.position.z)
		e.add_child(m)
	tell(n, "thrust", thrust)


static func livery(n: Node, ember: bool) -> void:
	var mat: Material = load(DIR + "materials/hull_%s.tres" % ("ember" if ember else "halyard"))
	for g: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		g.material_override = mat


## A thin lattice girder from a to b, as in the gantry. All in one mesh.
static func truss(a: Vector3, b: Vector3, wide := 1.0, bar := 0.055) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := (b - a).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized() * wide / 2.0
	var up := side.normalized().cross(along) * wide / 2.0
	var n := maxi(1, roundi(a.distance_to(b) / wide))
	var c := [side + up, side - up, -side - up, -side + up]
	for k in c:
		_beam(st, a + k, b + k, bar * 1.5)
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		for j in 4:
			var u: Vector3 = c[j]
			var v: Vector3 = c[(j + 1) % 4]
			if (i + j) % 2 == 0:
				_beam(st, p + u, q + v, bar)
			else:
				_beam(st, p + v, q + u, bar)
			_beam(st, p + u, p + v, bar)
	st.generate_normals()
	return st.commit()


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, t: float) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * t / 2.0
	var u := s.cross(d).normalized() * t / 2.0
	var r := [s + u, s - u, -s - u, -s + u]
	for i in 4:
		var p: Vector3 = r[i]
		var q: Vector3 = r[(i + 1) % 4]
		for v in [a + p, b + p, b + q, a + p, b + q, a + q]:
			st.add_vertex(v)


static func box(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	var h := size / 2.0
	for n in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var s := Vector3(n.y, n.z, n.x)
		var t: Vector3 = n.cross(s)
		var p := []
		for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			p.append(at + (n + s * k[0] + t * k[1]) * h)
		st.set_normal(n)
		for i in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(p[i])


static func glow_mat(c: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func flat_mat(c: Color, rough := 0.7, metal := 0.2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


## See-through unshaded lines and squares.
static func line_mat(c: Color, on_top := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.no_depth_test = on_top
	return m


static func mesh(m: Mesh, mat: Material) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.material_override = mat
	return i


## The box round a hull's own mesh.
static func mesh_box(n: Node3D) -> AABB:
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		return m.get_aabb()
	return AABB(-Vector3.ONE, Vector3.ONE * 2.0)


static func forget() -> void:
	_cache.clear()
	_plume = null
	_plume_mat = null
