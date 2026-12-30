class_name DeckView
extends Node3D
## One deck: tiles, walls that drop where they would hide the inside, the lift, the parts on it, and its lit squares.
## Its origin is the deck's floor at the hull origin's x and z, so part positions are `DesignModel.part_pos` with y = 0.

const WALL := 1.12
const LOW := 0.12
const YELLOW := Color("e89a1c")
## The colour of the line round each kind of part, so that one can be told from its neighbour on a full deck.
const EDGE := {"generator": Color("0aa2ff"), "battery": Color("0aa2ff"), "engine": Color("ff6a10"), "fuel": Color("ff2f16"), "shield_core": Color("5a50ff"),
	"ammo": Color("ffb000"), "computer": Color("00e890"), "repair": Color("e8e2d0"), "bomb_bay": Color("ffb000"), "cargo": Color("b08a5a"), "hangar": Color("9ab4d8")}
## Parts are drawn a little small, to leave a lane between them.
const SNUG := 0.9
static var _edges := {} # "kind size" -> [mesh, material]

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
		var cm := Models.mesh(cap.commit(), Models.glow_mat(YELLOW, 0.3))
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
	n.body.scale = Vector3.ONE
	n.scale = Vector3.ONE * SNUG
	var e := DesignModel.extent({"part": p["part"], "rot": false})
	n.add_child(_edge(Core.part(p["part"]).get("kind", ""), Vector2(e)))
	parts[index] = n
	return n


## A dark plate with a lit line round it, the size of the squares a part takes.
static func _edge(kind: String, size: Vector2) -> Node3D:
	var key := "%s %s" % [kind, size]
	if not _edges.has(key):
		var half := size * 0.5 - Vector2.ONE * 0.05
		var line := SurfaceTool.new()
		line.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s: float in [-1.0, 1.0]:
			Models.box(line, Vector3(0, 0.05, half.y * s), Vector3(half.x * 2.0 + 0.075, 0.05, 0.075))
			Models.box(line, Vector3(half.x * s, 0.045, 0), Vector3(0.075, 0.05, half.y * 2.0))
		var plate := SurfaceTool.new()
		plate.begin(Mesh.PRIMITIVE_TRIANGLES)
		Models.box(plate, Vector3(0, 0.012, 0), Vector3(half.x * 2.0, 0.02, half.y * 2.0))
		var c: Color = EDGE.get(kind, Color("cfe4ff"))
		_edges[key] = [line.commit(), Models.glow_mat(c, 0.9), plate.commit(), Models.flat_mat(Color("0b0e14").lerp(c, 0.10), 0.8, 0.0)]
	var made: Array = _edges[key]
	var n := Node3D.new()
	n.scale = Vector3.ONE / SNUG
	for k in 2:
		var m := Models.mesh(made[k * 2], made[k * 2 + 1])
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(m)
	return n


static func forget() -> void:
	_edges.clear()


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
