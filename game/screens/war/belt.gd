class_name WarBelt
extends Node3D
## The belt in the round: the plotting plane, rocks, dust and ice, and a small true model of everything a side can see.
## `setup(view)` once, `sync(view)` whenever a new view arrives, `glide(dt, pace)` every frame.

const FOV := 34.0
const PITCH := 0.76 # radians below the horizon
const NEAREST := 85.0
## Where squads in dock lie, from the middle of their base.
const MOORINGS := [Vector3(37, 0, 9), Vector3(6, 0, 34), Vector3(35, 0, -21), Vector3(-30, 0, 28), Vector3(4, 0, -36)]

var cam := Camera3D.new()
var space: Space
var size := Vector2(400, 300)
## Which way Ember lies: 1 right, -1 left.
var ember_side := 1.0
## Is the player Ember?
var we_ember := false
var focus := Vector3.ZERO
var dist := 230.0
var turn := 0.0
var _want_focus := Vector3.ZERO
var _want_dist := 230.0
## Ships are drawn larger when seen from afar, so they can always be told apart.
var toy := 1.0

## key -> {node, kind, id, at (shown), to, vel, data, ..}
var things := {}
var circles := PackedVector4Array()
var overlay: ColorRect
var _omat: ShaderMaterial
var _seen_tex: ImageTexture
var _seen_im: Image
var _drift: Array[Node3D] = []
var _t := 0.0
var _designs := {}
var _shake := 0.0


func setup(v: Dictionary) -> void:
	size = Vector2(v["size"][0], v["size"][1])
	we_ember = v["names"][0][1] == "ember"
	ember_side = -1.0 if we_ember else 1.0
	space = Space.make({"sky": "clear", "dust_energy": 0.0, "dust_cover": 0.0, "star_amount": 0.05, "ambient": 1.0, "key": 2.3, "rim": 0.55, "glow": 0.7,
		"sun_dir": Vector3(0.35 * ember_side, -0.8, -0.45), "rim_dir": Vector3(-0.85 * ember_side, -0.12, -0.25), "shadow_far": 700.0})
	space.sun.shadow_enabled = false
	add_child(space)
	cam.fov = FOV
	cam.far = 4000.0
	cam.near = 1.0
	add_child(cam)
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_omat = ShaderMaterial.new()
	_omat.shader = load("res://screens/war/overlay.gdshader")
	overlay.material = _omat
	_omat.set_shader_parameter("size", size)
	_seen_im = Image.create(v["fog"]["w"], v["fog"]["h"], false, Image.FORMAT_R8)
	_seen_tex = ImageTexture.create_from_image(_seen_im)
	_omat.set_shader_parameter("seen", _seen_tex)
	_plane("res://screens/war/ground.gdshader", -75.0, 3.2, v)
	_plane("res://screens/war/grid.gdshader", 0.0, 2.6, v)
	var r := RandomNumberGenerator.new()
	r.seed = hash(v["map"])
	for z in v["zones"]:
		_zone(z, r)
	_strays(r)
	_band(v, r)


func _plane(path: String, y: float, k: float, v: Dictionary) -> void:
	var q := PlaneMesh.new()
	q.size = size * k
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("size", size)
	if "ground" in path:
		m.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
		m.set_shader_parameter("ember_side", ember_side)
		var zs := PackedVector4Array()
		for z in v["zones"]:
			var kind: float = {"dust": 1.0, "ice": 2.0, "giant": 3.0}.get(z["env"], 0.0)
			if kind > 0.0 and zs.size() < 16:
				zs.append(Vector4(z["at"][0], z["at"][2], z["r"], kind))
		m.set_shader_parameter("count", zs.size())
		zs.resize(16)
		m.set_shader_parameter("zones", zs)
		m.render_priority = -10
	else:
		m.render_priority = -5
	var i := Models.mesh(q, m)
	i.position = Vector3(size.x / 2.0, y, size.y / 2.0)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)


# ---- the ground the war is fought over ----

func _zone(z: Dictionary, r: RandomNumberGenerator) -> void:
	var at := Vector3(z["at"][0], 0, z["at"][2])
	var rad: float = z["r"]
	var area := rad * rad
	match z["env"]:
		"rocks":
			_scatter("rocks/asteroid_%d_low.glb", 8, at, rad, int(area * 0.024), Vector2(1.5, 8.0), r)
		"ice":
			_scatter("rocks/ice_%d.glb", 4, at, rad, int(area * 0.030), Vector2(0.8, 4.2), r)
		"wreckfield":
			_scatter("debris/hulk_%d.glb", 4, at, rad, int(area * 0.0042), Vector2(0.5, 1.0), r, 0.55)
			_scatter("debris/plate_%d.glb", 8, at, rad, int(area * 0.028), Vector2(0.9, 2.6), r)
			_scatter("rocks/asteroid_%d_low.glb", 8, at, rad, int(area * 0.006), Vector2(0.8, 2.2), r)
		"dust":
			_scatter("rocks/asteroid_%d_low.glb", 8, at, rad, int(area * 0.005), Vector2(0.7, 2.4), r)
			_cards(at, rad, r)
		"giant":
			var s := SphereMesh.new()
			s.radius = rad * 1.5
			s.height = rad * 3.0
			s.radial_segments = 96
			s.rings = 64
			var m := ShaderMaterial.new()
			m.shader = load("res://screens/war/giant.gdshader")
			m.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
			var i := Models.mesh(s, m)
			i.position = at + Vector3(0, -rad * 1.5 - 30.0, 0)
			add_child(i)


func _cards(at: Vector3, rad: float, r: RandomNumberGenerator) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/dust_card.gdshader")
	m.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	m.set_shader_parameter("density", 0.34)
	m.set_shader_parameter("soft", 14.0)
	for i in clampi(int(rad / 9.0), 4, 12):
		var q := QuadMesh.new()
		q.size = Vector2.ONE * rad * r.randf_range(0.9, 1.35)
		var c := Models.mesh(q, m)
		var a := i * 2.399
		c.position = at + Vector3(cos(a), 0, sin(a)) * rad * 0.62 * sqrt((i + 0.5) / 12.0) * 1.2 + Vector3(0, r.randf_range(-16, 12), 0)
		c.set_instance_shader_parameter("seed", r.randf() * 9.0)
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c)


## Each kind of stone turns slowly round the middle of its field at its own pace: the whole field drifts.
func _scatter(path: String, kinds: int, at: Vector3, rad: float, n: int, sizes: Vector2, r: RandomNumberGenerator, thick := 1.0) -> void:
	for k in kinds:
		var spots: Array[Transform3D] = []
		for i in ceili(float(n) / kinds):
			var a := r.randf() * TAU
			# Clumped: most stones keep company.
			var d := sqrt(r.randf()) * rad * (0.75 + 0.3 * sin(a * 3.0 + k))
			var s := lerpf(sizes.x, sizes.y, pow(r.randf(), 2.6))
			var b := Basis.from_euler(Vector3(r.randf(), r.randf(), r.randf()) * TAU).scaled(Vector3(s, s * r.randf_range(0.8, 1.1), s))
			spots.append(Transform3D(b, Vector3(cos(a) * d, r.randfn(0.0, 7.0) * thick, sin(a) * d)))
		var mesh := Models.mesh_of(path % (k + 1))
		if mesh == null:
			continue
		var i := Models.many(mesh, spots)
		i.position = at
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(i)
		i.set_meta("drift", (0.0016 + 0.0011 * (k % 3)) * (1.0 if k % 2 else -1.0))
		_drift.append(i)


## Small stones far below the plane: depth, and nothing to steer round.
func _strays(r: RandomNumberGenerator) -> void:
	for k in 4:
		var spots: Array[Transform3D] = []
		for i in 26:
			var x := r.randf_range(-0.2, 1.2)
			var z := 0.5 + r.randfn(0.0, 0.22) + 0.12 * sin(x * 5.0)
			var s := r.randf_range(1.2, 4.5)
			spots.append(Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf(), r.randf()) * TAU).scaled(Vector3.ONE * s), Vector3(x * size.x, r.randf_range(-66, -38), z * size.y)))
		var i := Models.many(Models.mesh_of("rocks/asteroid_%d_low.glb" % (k + 3)), spots)
		i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		i.set_instance_shader_parameter("shade", 0.4)
		add_child(i)


## The belt itself: a broken river of stone just under the plotting plane, from one side of the chart to the other.
## It is scenery, so it stays below the ships and out from under the bases.
func _band(v: Dictionary, r: RandomNumberGenerator) -> void:
	var keep: Array = (v["bases"] + v["sites"]).map(func(b: Dictionary) -> Vector2: return Vector2(b["pos"]["x"], b["pos"]["z"]))
	var bend := r.randf() * TAU
	var lots := int(size.x * 0.42)
	for k in 8:
		var spots: Array[Transform3D] = []
		for i in lots / 8:
			# Stones keep company: most sit round one of a few middles.
			var knot := r.randi_range(0, 13)
			var x := (knot + 0.5) / 14.0 * 1.3 - 0.15 + r.randfn(0.0, 0.028)
			var z := 0.5 + 0.10 * sin(x * 4.2 + bend) + 0.05 * sin(knot * 2.4) + r.randfn(0.0, 0.055)
			var p := Vector2(x * size.x, z * size.y)
			if keep.any(func(b: Vector2) -> bool: return b.distance_to(p) < 36.0):
				continue
			var s := lerpf(1.3, 6.4, pow(r.randf(), 2.2))
			spots.append(Transform3D(Basis.from_euler(Vector3(r.randf(), r.randf(), r.randf()) * TAU).scaled(Vector3.ONE * s), Vector3(p.x, r.randf_range(-27, -13), p.y)))
		if spots.is_empty():
			continue
		var m := Models.many(Models.mesh_of("rocks/asteroid_%d_low.glb" % (k + 1)), spots)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.set_instance_shader_parameter("shade", 0.75)
		add_child(m)


# ---- what is on the map ----

static func v3(p: Dictionary) -> Vector3:
	return Vector3(p["x"], p["y"], p["z"])


func sync(v: Dictionary) -> void:
	_designs.merge(v.get("designs", {}), true)
	var here := {}
	var moored := {}
	for q in v["squads"]:
		var at := v3(q["pos"])
		if q["docked"] != null:
			# In dock they lie alongside, where they can be seen and picked.
			var n: int = moored.get(q["docked"], 0)
			moored[q["docked"]] = n + 1
			at += MOORINGS[mini(n, MOORINGS.size() - 1)] * lerpf(1.0, toy, 0.55)
		here[_put("squad", q["id"], at, q, _vel(q) if q["docked"] == null else Vector3.ZERO)] = true
	for e in v["enemies"]:
		here[_put("enemy", e["id"], v3(e["pos"]), e, _vel(e) if e["now"] else Vector3.ZERO)] = true
	for b in v["bases"]:
		here[_put("base", b["id"], v3(b["pos"]), b)] = true
	for s in v["sites"]:
		here[_put("site", s["id"], v3(s["pos"]), s)] = true
	for s in v["signals"]:
		here[_put("signal", s["id"], v3(s["pos"]), s)] = true
	for w in v["wrecks"]:
		here[_put("wreck", w["id"], v3(w["pos"]), w)] = true
	for d in v["drones"]:
		var to := v3(d["to"]) - v3(d["pos"])
		here[_put("drone", d["id"], v3(d["pos"]), d, to.normalized() * 12.0 if to.length() > 1.0 else Vector3.ZERO)] = true
	for m in v["mines"]:
		here[_put("mine", m["id"], v3(m["pos"]), m)] = true
	for k in things.keys():
		if not here.has(k):
			if things[k]["node"]:
				things[k]["node"].queue_free()
			things.erase(k)
	# Fog.
	circles.clear()
	for s in v["sight"]:
		if circles.size() < 64:
			circles.append(Vector4(s["pos"]["x"], s["pos"]["z"], s["r"], 0))
	var c := circles.duplicate()
	c.resize(64)
	_omat.set_shader_parameter("circles", c)
	_omat.set_shader_parameter("count", circles.size())
	var raw := Marshalls.base64_to_raw(v["fog"]["cells"])
	for i in raw.size():
		raw[i] = 255 if raw[i] > 0 else 0
	if raw.size() == v["fog"]["w"] * v["fog"]["h"]:
		_seen_im.set_data(v["fog"]["w"], v["fog"]["h"], false, Image.FORMAT_R8, raw)
		_seen_tex.update(_seen_im)


func _vel(q: Dictionary) -> Vector3:
	return Vector3(cos(q["heading"]), 0, sin(q["heading"])) * q["speed"]


func _put(kind: String, id: int, at: Vector3, data: Dictionary, vel := Vector3.ZERO) -> String:
	var key := "%s%d" % [kind, id]
	var look := _look_of(kind, data)
	var t: Dictionary = things.get(key, {})
	if t.is_empty() or t["look"] != look:
		var old: Variant = t.get("node")
		if old:
			old.queue_free()
		t = {"kind": kind, "id": id, "key": key, "at": t.get("at", at), "look": look, "node": _build(kind, data), "face": data.get("heading", 0.0)}
		if t["node"]:
			add_child(t["node"])
		things[key] = t
	t["to"] = at
	t["vel"] = vel
	t["data"] = data
	if t["at"].distance_to(at) > 40.0:
		t["at"] = at
	return key


## Changes when the model must be made again.
func _look_of(kind: String, d: Dictionary) -> String:
	match kind:
		"squad": return ",".join(d["ships"].map(func(s: Dictionary) -> String: return "%s%s" % [s["id"], s["design"]]))
		"enemy": return str(d["count"]) + ",".join(d["ships"].map(func(s: Dictionary) -> String: return s["hull"]))
		"site": return "%s%s" % [d["kind"], d["owner"]]
		"base": return d["kind"]
	return ""


func _build(kind: String, d: Dictionary) -> Node3D:
	var n := Node3D.new()
	match kind:
		"squad", "enemy":
			var ember := we_ember if kind == "squad" else not we_ember
			var list: Array = d["ships"].duplicate()
			if list.is_empty():
				# Seen from too far off to tell: dark shapes, and only as many as were counted.
				for i in d["count"]:
					list.append({"hull": "corvette_wren", "unknown": true})
			list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _length(a["hull"]) > _length(b["hull"]))
			var i := 0
			var fleet := Node3D.new()
			fleet.name = "fleet"
			n.add_child(fleet)
			for s in list:
				var m: Node3D
				if s.has("design") and _designs.has(s["design"]):
					m = Models.ship(_designs[s["design"]], ember, true)
				else:
					m = Node3D.new()
					var h := Models.hull(s["hull"], true)
					Models.livery(h, ember)
					m.add_child(h)
				# Small ships are not drawn quite as small as they are.
				m.scale = Vector3.ONE * 0.80 * pow(20.0 / _length(s["hull"]), 0.35)
				m.position = _spot(i)
				m.rotation.x = 0.0
				if s.has("unknown"):
					Models.tell(m, "power", 0.0)
				Models.plumes(m, 0.0, ember)
				fleet.add_child(m)
				i += 1
			if kind == "squad" and not we_ember:
				Models.tell(fleet, "wear", 0.12)
		"base", "site":
			var k: String = d["kind"]
			var ember := (we_ember if kind == "base" else (not we_ember if d["owner"] == 1 else false))
			if k == "lifeboat":
				var h := Models.hull("hauler_drover", true)
				Models.livery(h, ember)
				h.scale = Vector3.ONE * 1.1
				n.add_child(h)
			else:
				var b := Models.make("bases/%s_low.glb" % k)
				base_livery(b, ember)
				b.rotation.y = -0.42 if (kind == "base") != we_ember else PI + 0.35
				b.scale = Vector3.ONE * 1.0
				n.add_child(b)
				if kind == "site" and d["owner"] == 2:
					Models.tell(b, "power", 0.0)
		"signal":
			if not d["base"]:
				n.free()
				return null
			var b := Models.make("bases/depot_low.glb")
			base_livery(b, true)
			Models.tell(b, "power", 0.0)
			b.scale = Vector3.ONE * 1.0
			b.rotation.y = 2.4
			n.add_child(b)
		"wreck":
			var h := Models.make("debris/hulk_%d.glb" % (d["id"] % 4 + 1))
			h.scale = Vector3.ONE * 0.5
			h.rotation = Vector3(0.5, d["id"] * 1.7, 0.4)
			n.add_child(h)
		"drone":
			var m := Models.make("craft/scout_drone.glb")
			if (d["side"] == 0) == we_ember:
				Models.livery(m, true)
			m.scale = Vector3.ONE * 3.4
			n.add_child(m)
		"mine":
			var m := Models.make("craft/mine.glb")
			m.scale = Vector3.ONE * 1.7
			n.add_child(m)
	return n


static func _length(hull: String) -> float:
	return maxf(8.0, Core.hull(hull).get("length", 12) * 1.65)


## Places in a squad: the leader in front, the rest to either side and behind.
static func _spot(i: int) -> Vector3:
	return [Vector3.ZERO, Vector3(-10.5, -0.6, 10.0), Vector3(-13, 0.6, -9.5), Vector3(-24, 0.8, 3.5), Vector3(-25, -0.8, 16.5), Vector3(-28, 0.2, -14.5)][mini(i, 5)]


## Swaps paint on a base without touching its rock.
static func base_livery(b: Node3D, ember: bool) -> void:
	if not ember:
		return
	var paint: Material = load(Models.DIR + "materials/hull_ember.tres")
	var rock: Material = load(Models.DIR + "materials/rock_ember.tres")
	for m: MeshInstance3D in b.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var was: Material = m.mesh.surface_get_material(i)
			m.set_surface_override_material(i, rock if was and "rock" in was.resource_path else paint)


# ---- every frame ----

## `pace` is how fast map time runs now; 0 when paused.
func glide(dt: float, pace: float) -> void:
	if not UI.still():
		_t += dt
		for d in _drift:
			d.rotation.y = _t * float(d.get_meta("drift")) * TAU * 0.6
	var want := clampf(dist / 215.0, 0.75, 2.6)
	toy = want
	for k in things:
		var t: Dictionary = things[k]
		if pace > 0.0:
			t["to"] = t["to"] + t["vel"] * dt * pace
		var a: Vector3 = t["at"]
		t["at"] = a.lerp(t["to"], 1.0 - exp(-dt * (7.0 + 3.0 * pace))) if a.distance_to(t["to"]) < 60.0 else t["to"]
		var n: Node3D = t["node"]
		if n == null:
			continue
		n.position = t["at"]
		match t["kind"]:
			"squad", "enemy":
				var d: Dictionary = t["data"]
				var docked: bool = d.get("docked") != null
				var h: float = d["heading"]
				t["face"] = lerp_angle(t["face"], h, 1.0 - exp(-dt * 3.0 * maxf(pace, 0.6)))
				if docked:
					t["face"] = lerp_angle(t["face"], 0.25, 1.0 - exp(-dt * 3.0))
				n.rotation.y = -t["face"]
				n.scale = Vector3.ONE * toy * (0.82 if docked else 1.0)
				var go: float = clampf(d["speed"] / 4.0, 0.0, 1.0) * 0.75
				if absf(go - t.get("thrust", -1.0)) > 0.01:
					t["thrust"] = go
					Models.tell(n, "thrust", go)
				var ghost: bool = t["kind"] == "enemy" and not d["now"]
				if ghost != t.get("ghost", false):
					t["ghost"] = ghost
					Models.tell(n, "fade", 0.55 if ghost else 0.0)
				if not UI.still():
					n.get_node("fleet").position.y = sin(_t * 0.9 + t["id"]) * 0.35
			"base", "site", "signal":
				n.scale = Vector3.ONE * lerpf(1.0, toy, 0.55)
			"wreck":
				n.scale = Vector3.ONE * lerpf(1.0, toy, 0.7)
				if not UI.still():
					n.rotation.y = _t * 0.05 + t["id"]
			"drone", "mine":
				n.scale = Vector3.ONE * toy
				if not UI.still():
					n.rotation.y = _t * 0.6 + t["id"]
	# Camera.
	var e := 1.0 - exp(-dt * 7.0) if not UI.still() else 1.0
	focus = focus.lerp(_want_focus, e)
	dist = lerpf(dist, _want_dist, e)
	_place_cam(dt)


func _place_cam(dt := 0.0) -> void:
	# Leans over a little more when far off, so the chart reads as a chart.
	var pitch := PITCH + clampf((dist - 200.0) / 900.0, 0.0, 0.16)
	var b := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -pitch)
	cam.transform = Transform3D(b, focus + b.z * dist)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - dt)
	var v := cam.get_viewport().get_visible_rect().size
	var th := tan(deg_to_rad(FOV / 2.0))
	_omat.set_shader_parameter("cam", Projection(cam.transform))
	_omat.set_shader_parameter("tan_half", Vector2(th * v.x / v.y, th))


func farthest() -> float:
	return maxf(size.x * 0.88, size.y * 1.35)


func look_at_place(p: Vector3, d := -1.0, now := false) -> void:
	_want_focus = Vector3(clampf(p.x, 0, size.x), 0, clampf(p.z, 0, size.y))
	if d > 0.0:
		_want_dist = clampf(d, NEAREST, farthest())
	if now or UI.still():
		focus = _want_focus
		dist = _want_dist
		_place_cam()


func pan(by: Vector2) -> void:
	var m := Vector3(by.x, 0, by.y).rotated(Vector3.UP, turn) * _want_dist
	look_at_place(_want_focus + m)


func zoom(k: float, about: Variant = null) -> void:
	var before := _want_dist
	_want_dist = clampf(_want_dist * k, NEAREST, farthest())
	if about is Vector3:
		look_at_place((_want_focus as Vector3).lerp(about, 1.0 - _want_dist / before) if _want_dist < before else _want_focus)


## Where a map place appears, or null when it is behind the camera.
func screen(p: Vector3) -> Variant:
	return null if cam.is_position_behind(p) else cam.unproject_position(p)


## The point of the plane under a place on the screen.
func ground(at: Vector2, height := 0.0) -> Vector3:
	var o := cam.project_ray_origin(at)
	var d := cam.project_ray_normal(at)
	if d.y > -0.001:
		return focus
	var p := o + d * ((height - o.y) / d.y)
	return Vector3(clampf(p.x, 0, size.x), height, clampf(p.z, 0, size.y))


## Pixels per map unit near a place.
func per_unit(p: Vector3) -> float:
	var v := cam.get_viewport().get_visible_rect().size.y
	return v / (2.0 * tan(deg_to_rad(FOV / 2.0)) * maxf(1.0, cam.global_position.distance_to(p)))


## How big a thing looks, in pixels, from its middle.
func reach(t: Dictionary) -> float:
	var k := per_unit(t["at"])
	match t["kind"]:
		"squad", "enemy": return maxf(20.0, (7.0 + 3.0 * mini(t["data"].get("count", t["data"].get("ships", []).size()), 5)) * toy * k)
		"base", "site": return maxf(26.0, 22.0 * lerpf(1.0, toy, 0.55) * k)
		"signal": return 40.0 if not t["data"]["base"] else maxf(26.0, 16.0 * k * toy)
		"wreck": return maxf(16.0, 5.0 * toy * k)
	return 14.0


func in_sight(p: Vector3) -> bool:
	for c in circles:
		if Vector2(p.x - c.x, p.z - c.y).length() < c.z:
			return true
	return false
