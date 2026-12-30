class_name ShipBody
extends Node3D
## One ship in a battle, drawn as it is at any moment: turrets laid, plates torn, rooms wrecked, or drifting in two halves.
## Close by it is the full model with every barrel moving; further off one merged mesh in one draw. `show_at` remembers nothing
## that matters, so time may run either way.

const HOLES := 12
const WHOLE := 1.0e6
## How far a hole may be from the plating it opens, in its own radius.
const HOLE_DEPTH := 0.7

var index := 0
var side := 0
var design := {}
var hull_id := ""
var ship_name := ""
var ember := false
var scale_k := 1.5
## Half extents of the drawn hull, before scaling.
var half := Vector3.ONE
## Half its length in the world, for cameras and labels.
var reach := 10.0
## Nozzles: ship-local transforms (scale = radius), for the shared exhausts.
var nozzles: Array[Transform3D] = []
var nozzle_mount: Array[int] = []
var near := false
## Now, for anyone who asks (labels, camera, sound).
var frame := {}
var alive_mask := 0
var gone := false

var _mat: ShaderMaterial
var _mat_b: ShaderMaterial
var _far: MeshInstance3D
var _far_b: MeshInstance3D
var _full: Node3D
var _full_hull: MeshInstance3D
var _mounts := [] # {id, part, node, turret, elev, barrels: [], rest: [], spin, x}
var _inside: Array[Node3D] = []
var _rooms: Array[Node3D] = []
var _room_at: Array[Vector3] = []
var _room_reach: Array[float] = []
var _events := [] # own events with t
var _breaches := [] # {t, at, dir, r, hole}: `at` as drawn, `hole` where the plating opens for it
var _losses := [] # [t, mount index]
var _fires := [] # [t0, t1, room]
var _lost_t := INF
var _merged := {} # mask -> Mesh
var _holes_for := -1
var _holes := [] # [Vector3 at, r, t, how far outside the decks]
var _rooms_for := -1
var _cut := 0.0
var _low := Transform3D(Basis.from_scale(Models.drawn(Vector3.ONE)), Vector3.ZERO)
static var _want_merge: Array = []
static var _skins := {} # hull id -> TriangleMesh of its plating
static var _merge_frame := -1


func setup(i: int, s: int, ship: Dictionary, is_ember: bool, k: float, events: Array) -> void:
	index = i
	side = s
	design = ship["design"]
	hull_id = design["hull"]
	ship_name = ship["name"]
	ember = is_ember
	scale_k = k
	_mat = (load(Models.DIR + "materials/hull_%s.tres" % ("ember" if ember else "halyard")) as ShaderMaterial).duplicate()
	var low := Models.hull(hull_id, true)
	var box := Models.mesh_box(low)
	half = Vector3(box.size.x * 0.5, maxf(box.end.y, -box.position.y) * 0.72, box.size.z * 0.5)
	reach = half.x * k
	for e: Node3D in low.find_children("engine_*", "Node3D", true, false):
		nozzles.append(_from(low, e))
		nozzle_mount.append(-1)
	for m in design["outside"].size():
		var o: Dictionary = design["outside"][m]
		var info := _mount_info(o["mount"])
		var at := Transform3D(Models.seat(o["part"], info["face"]), Models.drawn(Vector3(info["pos"][0], info["pos"][1], info["pos"][2])))
		_mounts.append({"id": o["mount"], "part": o["part"], "at": at, "node": null, "x": at.origin.x, "face": info["face"]})
		var p := Models.part(o["part"])
		if p == null:
			continue
		for e: Node3D in p.find_children("engine_*", "Node3D", true, false):
			var n := at * _from(p, e)
			# A mirrored part must not turn its flame inside out.
			nozzles.append(Transform3D(Basis.from_scale(Vector3.ONE * n.basis.x.length()), n.origin))
			nozzle_mount.append(m)
		p.free()
	low.free()
	alive_mask = (1 << _mounts.size()) - 1
	for e: Dictionary in events:
		if e["ship"] != i:
			continue
		_events.append(e)
		var w: Dictionary = e["what"]
		match w["k"]:
			"breach":
				var hit := Models.drawn(Vector3(w["at"]["x"], w["at"]["y"], w["at"]["z"]))
				var way := Vector3(w["dir"]["x"], w["dir"]["y"], w["dir"]["z"])
				_breaches.append({"t": e["t"], "at": hit, "dir": way, "r": w["size"], "hole": _on_plating(hit - way * 0.7, way, _hole_size(w["size"]))})
			"mount_lost", "plate_gone":
				_losses.append([e["t"], int(w["mount"])])
			"ship_lost":
				_lost_t = minf(_lost_t, e["t"])
			"fire_started":
				_fires.append([e["t"], INF, int(w["room"])])
			"fire_out":
				for f in _fires:
					if f[2] == int(w["room"]) and f[1] == INF:
						f[1] = e["t"]
	var h0 := hash(ship_name)
	_cut = half.x * (-0.12 + 0.3 * float(h0 % 100) / 100.0)
	_far = MeshInstance3D.new()
	_far.mesh = _merge(alive_mask)
	_far.material_override = _mat
	add_child(_far)
	# Ships that came to the battle already damaged.
	var c: Variant = ship.get("condition")
	if c is Dictionary:
		for m in mini(_mounts.size(), c["mounts"].size()):
			if c["mounts"][m] <= 0.0:
				_losses.append([-1.0, m])
	_losses.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


static func _from(top: Node3D, n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != top and p is Node3D:
		t = p.transform * t
		p = p.get_parent()
	return t


func _mount_info(id: String) -> Dictionary:
	for m in Core.hull(hull_id)["mounts"]:
		if m["id"] == id:
			return m
	return {"pos": [0, 0, 0], "face": "top"}


func mount_place(m: int) -> Vector3:
	return _mounts[m]["at"].origin


## Low hull and every part still there, in one mesh. Only one is made a frame; until then the nearest earlier one stands in.
func _merge(mask: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := Models.hull(hull_id, true)
	_append(st, low, low, Transform3D.IDENTITY)
	low.free()
	for m in _mounts.size():
		if mask & (1 << m):
			var p := Models.part(_mounts[m]["part"])
			if p:
				_append(st, p, p, _mounts[m]["at"])
				p.free()
	var mesh := st.commit()
	_merged[mask] = mesh
	return mesh


static func _append(st: SurfaceTool, top: Node3D, n: Node, at: Transform3D) -> void:
	if n is MeshInstance3D:
		st.append_from(n.mesh, 0, at * (_from(top, n) if n != top else Transform3D.IDENTITY))
	for c in n.get_children():
		_append(st, top, c, at)


func _far_mesh(mask: int) -> Mesh:
	if _merged.has(mask):
		return _merged[mask]
	if _merge_frame != Engine.get_process_frames():
		_merge_frame = Engine.get_process_frames()
		return _merge(mask)
	return _far.mesh


# ---- the full model ----

func _build_full() -> void:
	_full = Node3D.new()
	add_child(_full)
	var h := Models.hull(hull_id)
	_full.add_child(h)
	for g: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
		g.material_override = _mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the merged mesh does it
		_full_hull = g
	for m: Dictionary in _mounts:
		var p := Models.part(m["part"])
		if p == null:
			continue
		if ember:
			Models.livery(p, true)
		p.transform = m["at"]
		_full.add_child(p)
		for g: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m["node"] = p
		m["turret"] = p.find_child("turret", true, false)
		m["elev"] = p.find_child("elev", true, false)
		m["spin"] = p.find_child("spin", true, false)
		m["barrels"] = p.find_children("barrel_*", "Node3D", true, false)
		m["rest"] = m["barrels"].map(func(b: Node3D) -> Vector3: return b.position)


## The decks and rooms of the real design, seen only through holes. One holder for each half the ship may break into.
## Inside a holder places are the rules' own; the holder brings them to the height decks are drawn at (`_low`).
func _build_inside() -> void:
	var h := Core.hull(hull_id)
	for k in 2:
		var n := Node3D.new()
		n.transform = _low
		add_child(n)
		_inside.append(n)
	for deck in h["decks"].size():
		var tiles := [[] as Array[Transform3D], [] as Array[Transform3D]]
		for x in h["length"]:
			for z in h["width"]:
				if DesignModel.has_square(h, deck, x, z):
					var at := DesignModel.cell_pos(h, deck, x, z)
					tiles[0 if at.x > _cut else 1].append(Transform3D(Basis.IDENTITY, at))
		for k in 2:
			if not tiles[k].is_empty():
				var f := Models.many(Models.mesh_of("deck/floor_%s.glb" % ("b" if deck % 2 else "a")), tiles[k])
				f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				Models.tell(f, "lamplight", 1.3)
				_inside[k].add_child(f)
	for i in design["inside"].size():
		var p: Dictionary = design["inside"][i]
		var n := Models.part(p["part"])
		var at := DesignModel.part_pos(h, p)
		n.position = at
		n.rotation.y = -PI / 2.0 if p["rot"] else 0.0
		for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Models.tell(n, "lamplight", 1.3)
		_inside[0 if at.x > _cut else 1].add_child(n)
		_rooms.append(n)
		_room_at.append(Models.drawn(at + Vector3(0, 0.8, 0)))
		var e := DesignModel.extent(p)
		_room_reach.append(maxf(e.x, e.y) * 0.5)


# ---- each moment ----

## `f` is this ship's row of `ships_at`, `at` its drawn place.
func show_at(t: float, battle: SdBattle, f: PackedFloat32Array, o: int, at: Transform3D, want_near: bool) -> void:
	frame = {"yaw": f[o + 3], "thrust": f[o + 6], "hull": f[o + 7], "shield": [f[o + 8], f[o + 9], f[o + 10], f[o + 11]], "ammo": f[o + 12],
		"power": f[o + 13], "state": int(f[o + 14]), "target": int(f[o + 15]), "band": int(f[o + 16])}
	transform = Transform3D(at.basis.scaled(Vector3.ONE * scale_k), at.origin) if scale_k != 1.0 else at
	gone = frame["state"] == 4
	var mask := (1 << _mounts.size()) - 1
	for l in _losses:
		if l[0] <= t:
			mask &= ~(1 << l[1])
	alive_mask = mask
	var dead := t - _lost_t
	var split: float = dead - battle.split_after()
	near = want_near and split < 0.0
	_far.mesh = _far_mesh(mask)
	_tear(t)
	var power: float = frame["power"] if dead < 0.0 else maxf(0.0, 0.5 - dead)
	var burnt := clampf((0.75 - frame["hull"]) * 0.55, 0.0, 0.4) + clampf(dead / 3.0, 0.0, 1.0) * 0.4
	if near:
		if _full == null:
			_build_full()
		_full.visible = true
		Models.tell(_full, "power", power)
		Models.tell(_full, "thrust", frame["thrust"])
		_full_hull.set_instance_shader_parameter("scorch", burnt)
		var lay := battle.turrets(index, t)
		for m in _mounts.size():
			var q: Dictionary = _mounts[m]
			if q["node"] == null:
				continue
			q["node"].visible = mask & (1 << m) != 0
			if not q["node"].visible:
				continue
			if q["turret"]:
				q["turret"].rotation.y = lay[m * 3]
				if q["elev"]:
					q["elev"].rotation.z = lay[m * 3 + 1]
				for b in q["barrels"].size():
					q["barrels"][b].position = q["rest"][b] - Vector3(0.45 * lay[m * 3 + 2] * q["rest"].size() ** -0.3, 0, 0)
			if q["spin"]:
				q["spin"].rotation.y = t * 0.8 if power > 0.3 else 0.0
	elif _full:
		_full.visible = false
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if near else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for g: MeshInstance3D in [_far, _far_b]:
		if g:
			g.set_instance_shader_parameter("power", power)
			g.set_instance_shader_parameter("thrust", frame["thrust"])
			g.set_instance_shader_parameter("scorch", burnt)
	_part_ways(split, want_near)
	_show_inside(t, battle, power, want_near and (not _holes.is_empty() or split > 0.0), split)


static func _hole_size(size: float) -> float:
	return clampf(0.55 + size * 0.45, 0.6, 1.7)


## The hull's plating as triangles, for rays.
static func skin(id: String) -> TriangleMesh:
	if not _skins.has(id):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var low := Models.hull(id, true)
		_append(st, low, low, Transform3D.IDENTITY)
		low.free()
		_skins[id] = st.commit().generate_triangle_mesh()
	return _skins[id]


## The record says where a shot met the decks. The plating stands off from them, by more on some hulls than on others, so a hole
## there could be lost inside. This is the same place brought towards the plating, just far enough for a hole of size `r` to
## open in it. One that is near enough stays where it is. It goes straight out from the middle line when it can, because that is
## the way hull.gdshader cuts: the opening then stays on the same plates.
func _on_plating(at: Vector3, dir: Vector3, r: float) -> Vector3:
	var hull := skin(hull_id)
	var out := Vector3(0, at.y, at.z).normalized() if Vector2(at.y, at.z).length() > 0.05 else -dir
	var best := _outside(hull, at, out)
	if at.distance_to(best) > r * 1.5:
		# Nothing that way, or a long way off: the nearest plating, on the side the shot came from if there is any.
		for any_side in [false, true]:
			for k in 27:
				var u := Vector3(k % 3 - 1, k / 3 % 3 - 1, k / 9 - 1)
				if k == 13 or not any_side and u.normalized().dot(-dir) < 0.2:
					continue
				var hit := _outside(hull, at, u.normalized())
				if at.distance_squared_to(hit) < at.distance_squared_to(best):
					best = hit
			if at.distance_to(best) < r * 2.5:
				break
	var off := at.distance_to(best)
	return at if best == Vector3.INF or off <= r * HOLE_DEPTH else best.lerp(at, r * HOLE_DEPTH / off)


## The plating as it is met when looking from outside towards `at`, against `way`.
static func _outside(hull: TriangleMesh, at: Vector3, way: Vector3) -> Vector3:
	var hit := hull.intersect_ray(at + way * 40.0, -way)
	return Vector3.INF if hit.is_empty() else hit["position"]


## The holes in the plating: every breach so far, close ones joined, the newest and largest kept.
func _tear(t: float) -> void:
	var n := 0
	while n < _breaches.size() and _breaches[n]["t"] <= t:
		n += 1
	if n != _holes_for:
		_holes_for = n
		_holes.clear()
		for i in n:
			var b: Dictionary = _breaches[i]
			var r := _hole_size(b["r"])
			var at: Vector3 = b["hole"]
			var joined := false
			for h in _holes:
				if h[0].distance_to(at) < (h[1] + r) * 0.62:
					h[0] = h[0].lerp(at, 0.3)
					h[1] = minf(h[1] + r * 0.16, 2.3)
					h[2] = b["t"]
					h[3] = maxf(h[3], at.distance_to(b["at"]))
					joined = true
					break
			if not joined:
				_holes.append([at, r, b["t"], at.distance_to(b["at"])])
		if _holes.size() > HOLES - 2:
			_holes.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
			_holes.resize(HOLES - 2)
	var at4 := PackedVector4Array()
	var heat := PackedFloat32Array()
	for h in _holes:
		# Each opens in an eye-blink rather than all at once.
		var age: float = t - h[2]
		at4.append(Vector4(h[0].x, h[0].y, h[0].z, h[1] * (0.6 + 0.4 * clampf(age / 0.12, 0.0, 1.0))))
		heat.append(clampf(exp(-age / 5.0) * 1.05, 0.0, 1.0))
	if t > _lost_t:
		# Ragged bites along the line where it will part.
		var open := clampf((t - _lost_t) / 1.4, 0.0, 1.0)
		for k in 2:
			at4.append(Vector4(_cut + (k - 0.5) * 0.8, half.y * (0.55 if k else -0.35), half.z * (0.6 if k else -0.6), 1.9 * open))
			heat.append(exp(-maxf(t - _lost_t - 1.5, 0.0) / 6.0))
	var open_n := at4.size()
	at4.resize(HOLES)
	heat.resize(HOLES)
	for m: ShaderMaterial in [_mat, _mat_b]:
		if m == null:
			continue
		m.set_shader_parameter("hole_count", open_n)
		if open_n > 0:
			m.set_shader_parameter("holes", at4)
			m.set_shader_parameter("hole_heat", heat)


## A dead ship comes apart in two, each half showing its decks.
func _part_ways(split: float, _want_near: bool) -> void:
	if split < 0.0:
		if _far_b:
			_far_b.visible = false
			_far.transform = Transform3D.IDENTITY
			_mat.set_shader_parameter("cut_normal", Vector3.ZERO)
			for k in _inside.size():
				_inside[k].transform = _low
		return
	if _far_b == null:
		_mat_b = _mat.duplicate()
		_far_b = MeshInstance3D.new()
		_far_b.material_override = _mat_b
		add_child(_far_b)
	_far_b.mesh = _far.mesh
	_far_b.visible = true
	var hot := 1.4 * exp(-split / 5.0)
	var edge := Color(1.0 * hot, 0.42 * hot, 0.08 * hot)
	_mat.set_shader_parameter("cut_normal", Vector3.LEFT)
	_mat.set_shader_parameter("cut_offset", -_cut)
	_mat.set_shader_parameter("cut_edge", edge)
	_mat_b.set_shader_parameter("cut_normal", Vector3.RIGHT)
	_mat_b.set_shader_parameter("cut_offset", _cut)
	_mat_b.set_shader_parameter("cut_edge", edge)
	# Quick at first, then a long drift.
	var far := 1.1 * (1.0 - exp(-split * 1.4)) + 0.32 * split
	var turn := 0.10 * (1.0 - exp(-split)) + 0.028 * split
	var hand := 1.0 if hash(ship_name) % 2 else -1.0
	var pivot := Vector3(_cut, 0, 0)
	var a := Transform3D(Basis(Vector3(0.2, 0.3 * hand, 1.0).normalized(), turn), pivot + Vector3(far, 0.3 * far, 0.2 * hand * far)) * Transform3D(Basis.IDENTITY, -pivot)
	var b := Transform3D(Basis(Vector3(0.5 * hand, -0.4, -0.8).normalized(), turn * 0.8), pivot + Vector3(-far, -0.2 * far, -0.3 * hand * far)) * Transform3D(Basis.IDENTITY, -pivot)
	_far.transform = a
	_far_b.transform = b
	if not _inside.is_empty():
		_inside[0].transform = a * _low
		_inside[1].transform = b * _low


func _show_inside(t: float, battle: SdBattle, power: float, on: bool, split: float) -> void:
	if not on:
		for n in _inside:
			n.visible = false
		return
	if _inside.is_empty():
		_build_inside()
		_part_ways(split, true)
	for n in _inside:
		n.visible = true
	var state := battle.room_state(index, t)
	for i in _rooms.size():
		var seen := split > 0.0 and absf(_room_at[i].x - _cut) < 3.5
		if not seen:
			for h in _holes:
				if h[0].distance_to(_room_at[i]) < h[1] + _room_reach[i] + 1.9 + h[3]:
					seen = true
					break
		_rooms[i].visible = seen
		if not seen:
			continue
		var s: float = state[i]
		Models.tell(_rooms[i], "power", power if s > 0.05 else 0.0)
		Models.tell(_rooms[i], "wreck", 1.0 if s <= 0.0 else (1.0 - s) * 0.45)
		Models.tell(_rooms[i], "heat", 1.0 if burning(i, t) else (0.7 if s <= 0.0 else 0.0))


func burning(room: int, t: float) -> bool:
	for f in _fires:
		if f[2] == room and f[0] <= t and t < f[1]:
			return true
	return false


func is_lost(t: float) -> bool:
	return t >= _lost_t


## Where the newest hole is, in the world; the middle of the ship when it has none.
func wound(t: float) -> Vector3:
	var best := Vector3.ZERO
	var when := -1.0
	for b in _breaches:
		if b["t"] <= t and b["t"] >= when:
			when = b["t"]
			best = b["at"]
	return global_transform * best


## Outward side of the newest hole, in the world.
func wound_way(t: float) -> Vector3:
	var best := Vector3.ZERO
	for b in _breaches:
		if b["t"] <= t:
			best = -b["dir"]
	return (global_basis.orthonormalized() * best).normalized() if best != Vector3.ZERO else Vector3.ZERO


func room_world(i: int) -> Vector3:
	return global_transform * Models.drawn(DesignModel.part_pos(Core.hull(hull_id), design["inside"][i]) + Vector3(0, 0.8, 0))
