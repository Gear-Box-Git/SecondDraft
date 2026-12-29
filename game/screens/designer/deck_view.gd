class_name DeckView
extends Node3D
## One deck: tiles, walls that drop where they would hide the inside, the lift, the parts on it, and its lit squares.
## Its origin is the deck's floor at the hull origin's x and z, so part positions are `DesignModel.part_pos` with y = 0.

const WALL := 1.12
const LOW := 0.12
const YELLOW := Color("e6a93a")

var hull := {}
var deck := 0
## index into design.inside -> Node3D
var parts := {}
var _walls := [] # [{normal, body, cap, h}]
var _lit := {} # Vector2i -> MeshInstance3D
var _tile: QuadMesh
var _lit_mat: ShaderMaterial


func setup(h: Dictionary, k: int) -> void:
	hull = h
	deck = k
	_lit_mat = ShaderMaterial.new()
	_lit_mat.shader = load("res://world/lit.gdshader")
	_build_floor()
	_build_walls()
	_build_lift()


func square_pos(sq: Vector2) -> Vector3:
	var p := DesignModel.cell_pos(hull, 0, sq.x, sq.y)
	return Vector3(p.x, 0, p.z)


func has(x: int, z: int) -> bool:
	return DesignModel.has_square(hull, deck, x, z)


func _build_floor() -> void:
	var tiles := {"floor_a": [] as Array[Transform3D], "floor_b": [] as Array[Transform3D], "floor_grate": [] as Array[Transform3D]}
	for x in hull["length"]:
		for z in hull["width"]:
			if not has(x, z) or (x == hull["lift"]["x"] and z == hull["lift"]["z"]):
				continue
			var h := hash(Vector3i(x, z, deck)) % 100
			var kind: String = "floor_grate" if h < 7 else ("floor_b" if h < 30 else "floor_a")
			tiles[kind].append(Transform3D(Basis(Vector3.UP, (h % 4) * PI / 2.0), square_pos(Vector2(x, z))))
	for k: String in tiles:
		add_child(Models.many(Models.mesh_of("deck/%s.glb" % k), tiles[k]))
	_tile = QuadMesh.new()
	_tile.size = Vector2(0.985, 0.985)
	_tile.orientation = PlaneMesh.FACE_Y


func _build_walls() -> void:
	for n in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var plain: Array[Transform3D] = []
		var lamps: Array[Transform3D] = []
		var cap := SurfaceTool.new()
		cap.begin(Mesh.PRIMITIVE_TRIANGLES)
		var normal := Vector3(n.x, 0, n.y)
		var along := Vector3(absf(n.y), 0, absf(n.x))
		for x in hull["length"]:
			for z in hull["width"]:
				if not has(x, z) or has(x + n.x, z + n.y):
					continue
				var at := square_pos(Vector2(x, z)) + normal * 0.5
				var t := Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), at)
				(lamps if (plain.size() + lamps.size()) % 3 == 1 else plain).append(t)
				Models.box(cap, at + normal * 0.06, along * 1.12 + normal.abs() * 0.17 + Vector3(0, 0.06, 0))
		if plain.is_empty():
			continue
		var root := Node3D.new()
		root.add_child(Models.many(Models.mesh_of("deck/wall_low_a.glb"), plain))
		if not lamps.is_empty():
			root.add_child(Models.many(Models.mesh_of("deck/wall_low_b.glb"), lamps))
		var cm := Models.mesh(cap.commit(), Models.glow_mat(YELLOW, 0.5))
		add_child(root)
		add_child(cm)
		_walls.append({"normal": normal, "body": root, "cap": cm, "h": WALL})


func _build_lift() -> void:
	var l := Models.make("deck/lift_shaft.glb")
	l.position = square_pos(Vector2(hull["lift"]["x"], hull["lift"]["z"]))
	l.scale.y = 0.7
	add_child(l)


## Walls between the camera and the inside sink to a lip. `to_cam` points from the ship to the camera.
func turn_walls(to_cam: Vector3, dt: float) -> void:
	for w in _walls:
		var goal := LOW if to_cam.dot(w["normal"]) > 0.08 else WALL
		if absf(w["h"] - goal) > 0.002:
			w["h"] = goal if dt >= 1.0 or UI.still() else lerpf(w["h"], goal, 1.0 - exp(-14.0 * dt))
		w["body"].scale.y = w["h"] / 0.6
		w["cap"].position.y = w["h"]


# ---- parts ----

func set_part(index: int, p: Dictionary) -> Node3D:
	var n := PartModel.make(p["part"])
	add_child(n)
	n.position = DesignModel.part_pos(hull, p) * Vector3(1, 0, 1)
	n.rotation.y = -PI / 2.0 if p["rot"] else 0.0
	parts[index] = n
	return n


func clear_parts() -> void:
	for i in parts:
		parts[i].queue_free()
	parts.clear()


# ---- lit squares ----

func light(squares: Dictionary) -> void:
	# squares: Vector2i -> [Color, strength, crossed]
	for sq in _lit.keys():
		if not squares.has(sq):
			_lit[sq].queue_free()
			_lit.erase(sq)
	for sq: Vector2i in squares:
		var m: MeshInstance3D = _lit.get(sq)
		if m == null:
			m = Models.mesh(_tile, _lit_mat)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.position = square_pos(Vector2(sq)) + Vector3(0, 0.02, 0)
			add_child(m)
			_lit[sq] = m
		var s: Array = squares[sq]
		m.set_instance_shader_parameter("tint", s[0])
		m.set_instance_shader_parameter("strength", s[1])
		m.set_instance_shader_parameter("cross_bars", 1.0 if s[2] else 0.0)
