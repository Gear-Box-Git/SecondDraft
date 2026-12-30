class_name BattleWorld
extends Node3D
## A whole battle in 3D, drawn as it is at any moment `t` of the record. Nothing is simulated and nothing is remembered:
## `show_at(t)` gives the same picture whichever way time came. Used by the battle screen, the test range and comparisons.

## Ships are drawn this much larger than the rules have them, or a fight at range would be a fight between specks.
const SCALE := 1.5
## Bases more so, by tier: a raid is about a place, and the place should dwarf whoever comes for it.
const BASE_SCALE := [2.2, 1.65, 1.95]
## Ships pass over the rules' ball, so the drawn base stands lower and further back, or they would fly through its towers.
## In base units; `base_at` in ext/src/battle/fx.rs says the same.
const BASE_OFF := Vector3(12, -13, -2)
const NEAR_SHIPS := 4
const LIGHTS := 6
const SKIES := {"clear": "front", "dust": "front", "rocks": "rocks", "ice": "ice", "giant": "giant", "wreckfield": "wrecks"}

var battle: SdBattle
var info := {}
var ships: Array[ShipBody] = []
var space: Space
var seconds := 0.0
var now := 0.0
## Rows of `ships_at` for this moment.
var rows := PackedFloat32Array()
var fighters_out := [0, 0]
var base: Node3D
var base_guns: Array[Node3D] = []
## 0 low, 1 medium, 2 high: how much is drawn of the models, and of sparks, smoke, fragments and lights.
var detail := 2
var effects := 2
## Set for a ship that must be drawn in full whatever its size on screen.
var fussy := -1

var _turned := 0.0
var _lamps := 0.0
var _calm := false
var _sun_was := Basis.IDENTITY
var _rim_was := Basis.IDENTITY
var _mm := {}
var _lights: Array[OmniLight3D] = []
var _exhaust: MultiMesh
var _hulks := {} # obstacle index -> [node, gone at]
var _gun_lost := {}
var _walls_down := INF
var _cards: Node3D
static var _plume_mesh: Mesh


func setup(b: SdBattle, record: Dictionary) -> void:
	battle = b
	info = record
	seconds = record["seconds"]
	detail = Settings.rank("video/detail")
	effects = Settings.rank("video/effects")
	var sides: Array = info["setup"]["sides"]
	_make_place(info["setup"]["env"], sides[0]["faction"], sides[1]["faction"])
	for i in info["ships"].size():
		var at: Array = info["ships"][i]
		var s := ShipBody.new()
		add_child(s)
		s.setup(i, at[0], sides[at[0]]["ships"][at[1]], sides[at[0]]["faction"] == "ember", SCALE, info["events"])
		ships.append(s)
	var muzzles := _make_base()
	var halves := PackedVector3Array()
	for s in ships:
		halves.append(s.half)
	battle.set_look(SCALE, Models.RISE, halves, muzzles, base.scale.x if base else 1.0)
	_make_obstacles()
	_make_effects()
	for e: Dictionary in info["events"]:
		match e["what"]["k"]:
			"base_gun_lost": _gun_lost[int(e["what"]["gun"])] = e["t"]
			"base_walls_down": _walls_down = e["t"]
			"hulk_exploded":
				if _hulks.has(int(e["what"]["hulk"])):
					_hulks[int(e["what"]["hulk"])][1] = e["t"]


# ---- the place ----

func _make_place(env: String, a: String, b: String) -> void:
	var sky: String = SKIES.get(env, "front")
	if sky == "front" and a == b:
		sky = "clear"
	var look := {"sky": sky, "key": 2.6, "rim": 0.95, "ambient": 0.42, "glow": 0.75, "shadow_far": 260.0,
		"sun_dir": Vector3(0.40, -0.66, -0.64), "rim_dir": Vector3(-0.80, 0.10, 0.48)}
	match env:
		"dust": look.merge({"key": 2.2, "rim": 1.7, "ambient": 0.45, "dust_cover": 1.35, "dust_energy": 1.12}, true)
		"ice": look.merge({"key": 2.6, "rim": 0.5, "ambient": 0.55}, true)
		"wreckfield": look.merge({"dust_energy": 0.62, "rim": 1.2, "dust_tint": Vector3(1.15, 0.86, 0.68)}, true)
		"rocks": look.merge({"key": 2.4, "rim": 0.9}, true)
		"giant": look.merge({"key": 2.4, "rim": 1.0, "ambient": 0.5}, true)
	if sky == "front":
		# Cold black on the left, fire on the right, and the edge between them inside the picture.
		look["dust_turn"] = -0.06 if env == "dust" else -0.17
		look["dust_tint"] = Vector3(1.22, 0.84, 0.62)
		# Deep enough that tracers and white hulls are the brightest things in the picture.
		if env != "dust":
			look["dust_energy"] = 0.74
	if a == "ember" and b != "ember":
		look["rim_dir"] = look["rim_dir"] * Vector3(-1, 1, 1)
		look["dust_turn"] = PI
	space = Space.make(look)
	add_child(space)
	# The planet is a backdrop here: smaller, lower and darker, so that ships stand out in front of it.
	if sky == "giant":
		# Lower and darker than a postcard: ships have to stand out in front of it.
		space.sky_mat.set_shader_parameter("planet_dir", Vector3(-0.12, -1.0, -0.26))
		space.sky_mat.set_shader_parameter("band_a", Color(0.24, 0.19, 0.14))
		space.sky_mat.set_shader_parameter("band_b", Color(0.10, 0.07, 0.05))
		space.sky_mat.set_shader_parameter("band_c", Color(0.33, 0.29, 0.23))
	if env == "dust":
		space.sky_mat.set_shader_parameter("planet_size", 0.0)
	elif sky != "giant":
		for k in ["band_a", "band_b", "band_c"]:
			var was: Variant = space.sky_mat.get_shader_parameter(k)
			var c: Color = was if was is Color else {"band_a": Color(0.50, 0.40, 0.29), "band_b": Color(0.22, 0.155, 0.105), "band_c": Color(0.66, 0.58, 0.46)}[k]
			space.sky_mat.set_shader_parameter(k, Color(c.r * 0.62, c.g * 0.62, c.b * 0.60))
		if sky == "front":
			space.sky_mat.set_shader_parameter("planet_size", 0.5)
			space.sky_mat.set_shader_parameter("planet_dir", Vector3(-0.62, -0.62, -0.62))
			# Leaning towards the cameras, so that the ring is seen from above and passes clear of the ball. Narrow and faint:
			# ships and tracers cross it.
			space.sky_mat.set_shader_parameter("planet_axis", Vector3(0.30, 0.92, 0.42))
			space.sky_mat.set_shader_parameter("ring_inner", 1.25)
			space.sky_mat.set_shader_parameter("ring_outer", 1.85)
			space.sky_mat.set_shader_parameter("ring_alpha", 0.55)
	space.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if Settings.get_v("video/shadows") != "full" else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	space.env.ssao_radius = 1.6
	_sun_was = space.sun.basis
	_rim_was = space.rim.basis


## Turns the sky and its two lights together. The director does this at every cut, so that the cold lies behind one fleet and
## the fire behind the other whichever way the camera happens to face.
func turn_place(a: float, lamps: float) -> void:
	if not is_equal_approx(a, _turned):
		_turned = a
		space.env.sky_rotation = Vector3(0, a, 0)
	if not is_equal_approx(lamps, _lamps):
		_lamps = lamps
		space.sun.basis = Basis(Vector3.UP, lamps) * _sun_was
		space.rim.basis = Basis(Vector3.UP, lamps) * _rim_was


func _make_obstacles() -> void:
	var rocks := {}
	for i in info["obstacles"].size():
		var o: Dictionary = info["obstacles"][i]
		var kind: int = o["kind"]
		if kind == 100:
			continue
		var h := hash(i * 7919 + kind)
		var turn := Basis(Vector3(sin(h), 1.0, cos(h * 1.7)).normalized(), float(h % 628) / 100.0)
		var at := Vector3(o["pos"]["x"], o["pos"]["y"], o["pos"]["z"])
		if kind >= 32:
			var n := Models.make("debris/hulk_%d.glb" % (kind % 4 + 1))
			if h % 2:
				Models.livery(n, true)
			n.transform = Transform3D(turn.scaled(Vector3.ONE * o["radius"] / 5.6), at)
			Models.tell(n, "power", 0.0)
			Models.tell(n, "scorch", 0.55)
			Models.tell(n, "wear", 0.9)
			add_child(n)
			_hulks[i] = [n, INF]
			continue
		var id := ("rocks/ice_%d.glb" % (kind % 4 + 1)) if kind >= 16 else "rocks/asteroid_%d%s.glb" % [kind % 8 + 1, "" if detail > 0 else "_low"]
		if not rocks.has(id):
			rocks[id] = [] as Array[Transform3D]
		rocks[id].append(Transform3D(turn.scaled(Vector3.ONE * o["radius"] * (0.95 if kind < 16 else 0.8)), at))
	for id: String in rocks:
		add_child(Models.many(Models.mesh_of(id), rocks[id]))
	# Small stuff far out, for depth. Too small and too far to be cover.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(info.get("hash", ""))
	var far: Array[Transform3D] = []
	for i in 46:
		var a := rng.randf() * TAU
		var r := rng.randf_range(210.0, 420.0)
		var k := rng.randf_range(0.8, 5.0) * r / 260.0
		far.append(Transform3D(Basis(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf() * TAU).scaled(Vector3(1, rng.randf_range(0.7, 1.0), 1) * k),
			Vector3(cos(a) * r, rng.randf_range(-90, 90), sin(a) * r)))
	for k in 3:
		var part: Array[Transform3D] = []
		part.assign(far.slice(k * 15, k * 15 + 15))
		var m := Models.many(Models.mesh_of("rocks/asteroid_%d_low.glb" % (k * 2 + 1)), part)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)


## Returns where its guns fire from, in the order of the record.
func _make_base() -> PackedVector3Array:
	var muzzles := PackedVector3Array()
	if info["base_pos"] == null:
		return muzzles
	var tier: int = info["setup"]["base"]["tier"]
	var ember: bool = info["setup"]["sides"][1]["faction"] == "ember"
	base = Models.make("bases/%s.glb" % ["depot", "yard", "foundry"][clampi(tier, 1, 3) - 1])
	base.position = Vector3(info["base_pos"]["x"], info["base_pos"]["y"], info["base_pos"]["z"])
	base.scale = Vector3.ONE * BASE_SCALE[clampi(tier, 1, 3) - 1]
	base.position += BASE_OFF * base.scale.x
	# Its dock and gantry reach out towards whoever comes, and the skyline stands behind them.
	base.rotation.y = PI - 0.22
	var rock := base.find_child("rock", true, false) as Node3D
	if rock:
		rock.scale = Vector3(1.55, 0.72, 1.3) # a long shoulder of stone rather than a tooth
	add_child(base)
	var paint: Material = load(Models.DIR + "materials/hull_ember.tres")
	var ground: Material = load(Models.DIR + "materials/rock_ember.tres")
	if ember:
		for g: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
			for k in g.mesh.get_surface_count():
				var m := g.mesh.surface_get_material(k)
				g.set_surface_override_material(k, ground if m and m.resource_path.contains("rock") else paint)
	var found: Array[Node3D] = []
	var i := 1
	while base.find_child("turret_%d" % i, true, false):
		found.append(base.find_child("turret_%d" % i, true, false))
		i += 1
	for g in info["base_guns"].size():
		if found.is_empty():
			muzzles.append(Vector3(info["base_guns"][g]["x"], info["base_guns"][g]["y"], info["base_guns"][g]["z"]))
			continue
		var n := found[g % found.size()]
		base_guns.append(n)
		muzzles.append(base.transform * ShipBody._from(base, n) * Vector3(0, 1.0, 0))
	return muzzles


# ---- effects: one draw each, filled by the bridge ----

func _multi(name: String, mesh: Mesh, mat: Material, colours: bool, custom: bool) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = colours
	m.use_custom_data = custom
	m.mesh = mesh
	m.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	var n := MultiMeshInstance3D.new()
	n.name = name
	n.multimesh = m
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(n)
	_mm[name] = m


static func fx_material(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/battle/%s.gdshader" % file)
	return m


func _make_effects() -> void:
	var line := PlaneMesh.new() # UV 0..1 is all the shaders use
	line.size = Vector2.ONE
	line.orientation = PlaneMesh.FACE_Z
	_multi("streaks", line, fx_material("streak"), true, false)
	var puff := fx_material("puff")
	puff.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	puff.render_priority = -1
	_multi("puffs", line, puff, true, true)
	var patch := PlaneMesh.new()
	patch.size = Vector2.ONE
	patch.subdivide_width = 9
	patch.subdivide_depth = 9
	_multi("shells", patch, fx_material("shell"), true, true)
	var sides: Array = info["setup"]["sides"]
	for s in 2:
		var paint: Material = load(Models.DIR + "materials/hull_%s.tres" % sides[s]["faction"])
		_multi("bits%d" % s, Models.mesh_of("debris/plate_6.glb"), _scrap(sides[s]["faction"]), false, false)
		_multi("wing%d" % s, Models.mesh_of("craft/fighter.glb"), paint, false, false)
	for k in ["missile", "torpedo", "bomb"]:
		_multi(k, Models.mesh_of("craft/%s.glb" % k), null, false, false)
	_make_exhausts()
	for i in [2, 4, LIGHTS][effects]:
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		l.visible = false
		l.omni_attenuation = 1.3
		l.light_specular = 0.4
		add_child(l)
		_lights.append(l)
	calm(Settings.get_v("access/reduced_flashing"))
	Settings.changed.connect(func(k: String) -> void:
		if k == "access/reduced_flashing": calm(Settings.get_v(k)))


## Softer flashes for those who ask. How much softer is measured from pictures: tests/flashes.gd.
func calm(on: bool) -> void:
	_calm = on
	for n in ["puffs", "shells", "streaks"]:
		(get_node(n).material_override as ShaderMaterial).set_shader_parameter("flash", 0.0 if on else 1.0)


func _make_exhausts() -> void:
	if _plume_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var round := 16
		var steps := 9
		for i in steps:
			for k in round:
				var q := func(a: int, b: int) -> void:
					var t := float(a) / steps
					var w := TAU * b / round
					var r := lerpf(0.92, 0.10, pow(t, 0.75))
					st.set_uv(Vector2(float(b) / round, t))
					st.set_normal(Vector3(-0.12, cos(w), sin(w)).normalized())
					st.add_vertex(Vector3(-t * 8.0, cos(w) * r, sin(w) * r))
				q.call(i, k); q.call(i + 1, k); q.call(i, k + 1)
				q.call(i, k + 1); q.call(i + 1, k); q.call(i + 1, k + 1)
		_plume_mesh = st.commit()
	_multi("exhausts", _plume_mesh, fx_material("exhaust"), false, true)
	_exhaust = _mm["exhausts"]
	var n := 0
	for s in ships:
		n += s.nozzles.size()
	_exhaust.instance_count = n


func _fill(name: String, rows_: PackedFloat32Array, stride: int) -> void:
	var m: MultiMesh = _mm[name]
	var n := rows_.size() / stride
	if m.instance_count != n:
		m.instance_count = n
	if n > 0:
		m.buffer = rows_
	m.visible_instance_count = _used(rows_, stride, n)


## Torn plates are a few pixels across. The full hull paint gives a broken colour at that size now and then,
## which the glow spreads into a white ball, so they get a plain one.
static func _scrap(faction: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.16, 0.14, 0.13) if faction == "ember" else Color(0.55, 0.56, 0.57)
	m.metallic = 0.35
	m.roughness = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The rows come padded with blanks up to a round number. Blanks are not worth drawing.
static func _used(rows_: PackedFloat32Array, stride: int, n: int) -> int:
	var lo := maxi(0, n - 256)
	var hi := n
	while lo < hi:
		var mid := (lo + hi) >> 1
		var blank := true
		for k in 12:
			if rows_[mid * stride + k] != 0.0:
				blank = false
				break
		if blank:
			hi = mid
		else:
			lo = mid + 1
	return lo


## One row in `every`, evenly, so that each wreck keeps some of its fragments.
static func _thin(rows_: PackedFloat32Array, stride: int, every: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(rows_.size() / stride / every * stride)
	out.fill(0.0)
	for i in mini(ceili(float(_used(rows_, stride, rows_.size() / stride)) / every), out.size() / stride):
		for k in stride:
			out[i * stride + k] = rows_[i * every * stride + k]
	return out


# ---- each moment ----

func cam() -> Camera3D:
	return get_viewport().get_camera_3d()


func show_at(t: float) -> void:
	now = clampf(t, 0.0, seconds)
	t = now
	rows = battle.ships_at(t)
	var poses := battle.poses(t)
	var eye := cam()
	var here := eye.global_position if eye else Vector3.ZERO
	# The largest few on screen are drawn in full.
	var size := []
	for i in ships.size():
		var at := Vector3(poses[i * 12 + 3], poses[i * 12 + 7], poses[i * 12 + 11])
		var big := 0.0
		if eye:
			big = ships[i].reach / maxf(here.distance_to(at), 1.0) / tan(deg_to_rad(eye.fov * 0.5))
			if (at - here).dot(-eye.global_basis.z) < -ships[i].reach:
				big = 0.0
		size.append([big + (10.0 if i == fussy else 0.0), i])
	size.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var full := {}
	for k in mini([2, 3, NEAR_SHIPS][detail], size.size()):
		if size[k][0] > 0.17:
			full[size[k][1]] = true
	var z := 0
	for i in ships.size():
		var o := i * 12
		var p := Transform3D(Vector3(poses[o], poses[o + 4], poses[o + 8]), Vector3(poses[o + 1], poses[o + 5], poses[o + 9]),
			Vector3(poses[o + 2], poses[o + 6], poses[o + 10]), Vector3(poses[o + 3], poses[o + 7], poses[o + 11]))
		var s := ships[i]
		s.show_at(t, battle, rows, i * SdBattle.SHIP, p, full.has(i))
		for k in s.nozzles.size():
			var on: float = s.frame["thrust"] if s.nozzle_mount[k] < 0 or s.alive_mask & (1 << s.nozzle_mount[k]) else 0.0
			_exhaust.set_instance_transform(z, s.transform * s.nozzles[k] if on > 0.0 else Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -9000, 0)))
			_exhaust.set_instance_custom_data(z, Color(on, 1.0 if s.ember else 0.0, fmod(z * 0.37, 1.0), 0.0))
			z += 1
	_fill("streaks", battle.streaks(t, [1500, 3000, 5000][effects]), 16)
	_fill("puffs", battle.puffs(t, [350, 700, 1200][effects]), 20)
	_fill("shells", battle.shells(t), 20)
	for s in 2:
		var bits := battle.bits(t, s)
		_fill("bits%d" % s, bits if effects == 2 else _thin(bits, 12, [4, 2][effects]), 12)
		if not info["fighters"].is_empty():
			_fill("wing%d" % s, battle.craft(t, s), 12)
	_fill("missile", battle.craft(t, 2), 12)
	_fill("torpedo", battle.craft(t, 3), 12)
	_fill("bomb", battle.craft(t, 4), 12)
	var l := battle.lights(t, here, _lights.size())
	for i in _lights.size():
		var on := i * 8 < l.size()
		_lights[i].visible = on
		if on:
			_lights[i].position = Vector3(l[i * 8], l[i * 8 + 1], l[i * 8 + 2])
			_lights[i].light_color = Color(l[i * 8 + 3], l[i * 8 + 4], l[i * 8 + 5])
			_lights[i].light_energy = soft_light(l[i * 8 + 6], l[i * 8 + 7]) if _calm else l[i * 8 + 6]
			_lights[i].omni_range = l[i * 8 + 7]
	for k in _hulks:
		_hulks[k][0].visible = t < _hulks[k][1] + 0.12
	if base:
		_show_base(t)


## What "Less flashing" makes of a lamp. A fire (reach 13, see `lights` in ext/src/battle/fx.rs) glows steadily instead of flickering
## three and five times a second; a muzzle, a hit or a blast lights the plating at a small part of its strength.
static func soft_light(energy: float, reach: float) -> float:
	return 0.8 if is_equal_approx(reach, 13.0) else minf(energy * 0.12, 1.2)


func _show_base(t: float) -> void:
	var down := t >= _walls_down
	Models.tell(base, "power", 0.0 if down else 1.0)
	Models.tell(base, "scorch", clampf(1.0 - walls_at(t), 0.0, 1.0) * 0.7)
	var near: ShipBody = null
	for s in ships:
		if s.side == 0 and s.frame["state"] < 3 and (near == null or s.position.distance_to(base.position) < near.position.distance_to(base.position)):
			near = s
	for g in base_guns.size():
		var n := base_guns[g]
		var lost: bool = _gun_lost.has(g) and t >= _gun_lost[g]
		var gun: Node3D = n.get_child(0) if n.get_child_count() else null
		if gun:
			gun.visible = not lost
			var turret := gun.find_child("turret", true, false) as Node3D
			if near and turret and not lost:
				var d := gun.global_transform.affine_inverse() * near.global_position
				turret.rotation.y = atan2(-d.z, d.x)
				var elev := turret.get_node_or_null("elev") as Node3D
				if elev:
					elev.rotation.z = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.2, 1.1)


## 0..1: what is left of the base's walls.
var _wall_curve := PackedFloat32Array()
func walls_at(t: float) -> float:
	if info["base_pos"] == null:
		return 0.0
	if _wall_curve.is_empty():
		_wall_curve = battle.walls(256)
	var f := clampf(t / maxf(seconds, 0.1), 0.0, 1.0) * 254.99
	return lerpf(_wall_curve[int(f)], _wall_curve[int(f) + 1], f - floorf(f)) if t < _walls_down else 0.0


func guns_at(t: float) -> int:
	var n: int = info["base_guns"].size()
	for g in _gun_lost:
		if _gun_lost[g] <= t:
			n -= 1
	return n
