class_name EndingScene
extends Node3D
## The two last places of the campaign, built from the game's own models.
## The Open Yard: the yard at first light with its lamps on, ships of both liveries waiting to come in, a string of lamps to Tallow.
## New Owners: the Crucible with its windows dark, white cruisers in rows round it, and a searchlight on whoever is at the gate.

var open_yard := true
## Which picture is showing.
var now := -1
## [{from, to, look, look_to, fov, secs}]
var shots := []
var _cam: Camera3D
var _t := 0.0
var _all := 0.0
var _movers := [] # [Node3D, from, to, seconds, offset]
var _torch: OmniLight3D
var _beam: Node3D
var _crane: Node3D
var _bobs := []


static func make(id: String) -> EndingScene:
	var s := EndingScene.new()
	s.open_yard = id == "open_yard"
	return s


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.far = 1600
	add_child(_cam)
	_cam.make_current()
	if open_yard:
		_build_open()
	else:
		_build_locked()


## Which picture goes with a line. Both endings have eight lines, and the pictures follow what is said.
func shot_for(line: int, count: int) -> int:
	var k := line + maxi(0, 8 - count)
	return ([0, 0, 1, 1, 1, 2, 0, 3] if open_yard else [0, 1, 2, 2, 3, 0, 2, 3])[clampi(k, 0, 7)]


func shot(i: int) -> void:
	now = clampi(i, 0, shots.size() - 1)
	_t = 0.0
	glide(0.0)


func glide(dt: float) -> void:
	_t += dt
	_all += dt
	if now < 0:
		return
	var s: Dictionary = shots[now]
	var k := 0.35 if UI.still() else 1.0 - exp(-_t / s["secs"] * 1.6)
	_cam.fov = s["fov"]
	_cam.look_at_from_position(s["from"].lerp(s["to"], k), s["look"].lerp(s["look_to"], k))
	for m in _movers:
		var u := fposmod(_all / m[3] + m[4], 1.0)
		if UI.still():
			u = m[4]
		m[0].position = m[1].lerp(m[2], u)
	for i in _bobs.size():
		_bobs[i][0].position.y = _bobs[i][1] + (0.0 if UI.still() else sin(_all * 0.35 + i * 1.7) * 0.45)
	if _torch:
		var flick := 1.0 if Settings.get_v("access/reduced_flashing") else 0.55 + 0.9 * absf(sin(_all * 31.0) * sin(_all * 17.3))
		_torch.light_energy = 6.0 * flick if sin(_all * 1.7) > -0.4 else 0.0
	if _beam and not UI.still():
		_beam.rotation.y = _beam.get_meta("yaw") + sin(_all * 0.16) * 0.09


func _shot(from: Vector3, to: Vector3, look: Vector3, look_to: Vector3, fov := 34.0, secs := 14.0) -> void:
	shots.append({"from": from, "to": to, "look": look, "look_to": look_to, "fov": fov, "secs": secs})


func _ship(id: String, ember: bool, at: Vector3, yaw := 0.0, thrust := 0.0, low := true) -> Node3D:
	var d := {}
	for s in Core.stock_designs():
		if s["id"] == id:
			d = s["design"]
	var n := Models.ship(d, ember, low)
	Models.plumes(n, thrust, ember)
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	return n


func _omni(at: Vector3, c: Color, energy: float, reach: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.position = at
	o.light_color = c
	o.light_energy = energy
	o.omni_range = reach
	add_child(o)
	return o


## Lamps on a curve through three points, closer together the further they are, as a road of lights looks.
func _lamps(a: Vector3, b: Vector3, c: Vector3, n: int, colour: Color, energy: float, size: float) -> void:
	var places: Array[Transform3D] = []
	for i in n:
		var u := float(i) / (n - 1)
		var p := a.lerp(b, u).lerp(b.lerp(c, u), u)
		places.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * lerpf(1.0, 2.6, u)), p))
	var s := SphereMesh.new()
	s.radius = size
	s.height = size * 2.0
	s.radial_segments = 12
	s.rings = 6
	var m := Models.many(s, places)
	m.material_override = Models.glow_mat(colour, energy)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _rocks(seed_: int, n: int, low: Vector3, high: Vector3, small := 1.2, big := 4.5) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	for i in n:
		var k := Models.make("rocks/asteroid_%d_low.glb" % (i % 8 + 1))
		k.scale = Vector3.ONE * r.randf_range(small, big)
		k.rotation = Vector3(r.randf(), r.randf(), r.randf()) * TAU
		k.position = Vector3(r.randf_range(low.x, high.x), r.randf_range(low.y, high.y), r.randf_range(low.z, high.z))
		add_child(k)


# ---- the open yard ----

func _build_open() -> void:
	var space := Space.make({"sky": "clear", "dust_turn": 0.9, "dust_energy": 1.15, "dust_cover": 0.75, "dust_tint": Vector3(1.0, 0.95, 0.86), "ambient": 0.6, "key": 2.6, "rim": 1.3, "star_amount": 1.0,
		"planet_size": 0.17, "planet_dir": Vector3(0.42, 0.34, -1.0), "sun_dir": Vector3(-0.55, -0.42, -0.72), "rim_dir": Vector3(0.9, -0.05, 0.25), "shadow_far": 180.0, "glow": 0.95})
	space.sun.light_color = Color("ffe6bd") # first light, low and warm
	space.rim.light_color = Color("ff9d52")
	add_child(space)
	var yard := Models.make("bases/yard.glb")
	add_child(yard)
	_crane = yard.find_child("crane", true, false)
	for p in [[-18, 5, 10], [-4, 5, 13], [8, 4, 13], [22, 4, 13]]:
		_omni(Vector3(p[0], p[1], p[2]), Color("ffcf8a"), 3.2, 17.0)
	# The ship on the slip: the player's own latest drawing, if there is one.
	var dock: Node3D = yard.find_child("dock", true, false)
	var d := {}
	for e in Saves.design_list():
		if Core.check(e["design"]).get("buildable", false):
			d = e["design"]
			break
	if d.is_empty():
		d = Core.draft("destroyer_lark", "balanced", [], 3)
	var ship := Models.ship(d)
	Models.plumes(ship, 0.0)
	Models.tell(ship, "thrust", 0.1)
	dock.add_child(ship)
	_torch = _omni(dock.global_position + Vector3(6, 3.5, 4.5), Color("cfe8ff"), 0.0, 16.0)
	# Berthed side by side, both liveries.
	for s in [["lark_standard", false, Vector3(-27, 3.5, 37), 0.06], ["shrike_lance", true, Vector3(1, 1.5, 35), -0.05], ["mule_pack", false, Vector3(29, 2.0, 38), 0.04], ["wren_picket", true, Vector3(-14, -8.5, 45), 0.1], ["mule_pack", true, Vector3(14, -9.5, 46), 0.0]]:
		_bobs.append([_ship(s[0], s[1], s[2], s[3], 0.05), s[2].y])
	_omni(Vector3(-13, 9, 45), Color("ffd9a0"), 2.6, 30.0)
	_omni(Vector3(15, 9, 45), Color("ffd9a0"), 2.6, 30.0)
	# And the crowd: a line of ships coming in along the lamps.
	var a := Vector3(-300, 34, -230)
	var b := Vector3(-34, 27, -14)
	var who := [["mule_pack", false], ["wren_picket", true], ["lark_escort", true], ["wren_racks", false], ["drover_armed", true], ["mule_pack", true], ["wren_cutter", false], ["lark_gunline", false], ["mule_pack", false]]
	for i in who.size():
		var n := _ship(who[i][0], who[i][1], a, 0.0, 0.85)
		var off := Vector3(0, (i % 3) * 7.0 - 5.0, (i % 2) * 14.0)
		n.rotation.y = -atan2((b - a).z, (b - a).x)
		_movers.append([n, a + off, b + off, 150.0, float(i) / who.size() + 0.05])
	# Lights all the way to Tallow.
	var tallow := Vector3(-430, 40, -420)
	_lamps(Vector3(-46, 10, 6), Vector3(-150, 14, -120), tallow, 46, Color("ffd592"), 5.0, 0.55)
	var town := Models.make("bases/depot_low.glb")
	town.position = tallow
	town.scale = Vector3.ONE * 1.9
	town.rotation.y = 0.7
	add_child(town)
	_omni(tallow + Vector3(10, 30, 50), Color("ffcf8a"), 9.0, 120.0)
	_rocks(3, 26, Vector3(-330, -60, -420), Vector3(230, 80, -130), 3.0, 12.0)
	_shot(Vector3(26, 25, 122), Vector3(16, 19, 108), Vector3(-17, 5, 0), Vector3(-14, 6, 0), 40.0)
	_shot(Vector3(-52, 9, 74), Vector3(-34, 7.5, 70), Vector3(-3, 1, 32), Vector3(4, 1, 32), 34.0)
	_shot(Vector3(30, 38, 74), Vector3(14, 34, 58), Vector3(-130, 16, -120), Vector3(-160, 20, -150), 42.0, 18.0)
	var at := dock.global_position
	_shot(at + Vector3(30, 6, 48), at + Vector3(20, 3.5, 38), at + Vector3(1, 0, 0), at + Vector3(2, 0.5, 0), 34.0, 16.0)


# ---- new owners ----

func _build_locked() -> void:
	var space := Space.make({"sky": "clear", "dust_turn": 2.4, "dust_energy": 0.28, "dust_cover": 0.7, "ambient": 0.17, "key": 1.9, "rim": 0.8, "star_amount": 0.55,
		"planet_size": 0.0, "sun_dir": Vector3(0.86, -0.36, -0.30), "rim_dir": Vector3(-0.8, 0.12, 0.35), "shadow_far": 260.0, "glow": 0.8})
	space.sun.light_color = Color("a9c4ea") # thin and cold
	space.rim.light_color = Color("7d3b1c")
	add_child(space)
	var keep := Models.make("bases/foundry.glb")
	add_child(keep)
	Models.tell(keep, "power", 0.0) # nobody is on nights
	for t: Node3D in keep.find_children("turret_*", "Node3D", true, false):
		Models.tell(t, "power", 1.0)
	# One lit window's worth of light, high in the tower, and the gate lamps.
	_omni(Vector3(-5, 21, 9), Color("bcd8ff"), 2.2, 9.0)
	for x in [-18, 0, 18]:
		_omni(Vector3(x, 4.5, 21), Color("9fc6ff"), 0.6, 11.0)
	# White cruisers, all alike, in two ranks with their bows outward.
	for i in 3:
		_ship("bastion_racks", false, Vector3(-50 + i * 50, -15, 46), -PI / 2.0, 0.0)
	for i in 3:
		_ship("bastion_racks", false, Vector3(-62 + i * 62, 34, -14), -PI / 2.0, 0.0)
	# Whoever is at the gate: small, unlit, kept at a distance.
	for s in [["mule_pack", true, Vector3(-11, -3, 118), 1.35], ["wren_picket", true, Vector3(10, 2, 124), 1.75], ["mule_pack", false, Vector3(24, -8, 116), 1.62], ["drover_armed", true, Vector3(-30, 1, 128), 1.45], ["wren_picket", false, Vector3(1, -10, 131), 1.5]]:
		_bobs.append([_ship(s[0], s[1], s[2], s[3], 0.03), s[2].y])
	_beam = Node3D.new()
	_beam.position = Vector3(-5, 23.5, 8)
	add_child(_beam)
	_beam.look_at(Vector3(4, -4, 119))
	_beam.set_meta("yaw", _beam.rotation.y)
	var spot := SpotLight3D.new()
	spot.light_color = Color("dcebff")
	spot.light_energy = 8.0
	spot.spot_range = 190.0
	spot.spot_angle = 9.0
	spot.spot_attenuation = 0.4
	spot.shadow_enabled = true
	_beam.add_child(spot)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.5
	cone.bottom_radius = 17.0
	cone.height = 122.0
	cone.cap_top = false
	cone.cap_bottom = false
	var ray := Models.mesh(cone, null)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://screens/ending/ray.gdshader")
	ray.material_override = mat
	ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ray.rotation.x = PI / 2.0
	ray.position.z = -61.0
	_beam.add_child(ray)
	var lamp := SphereMesh.new()
	lamp.radius = 0.7
	lamp.height = 1.4
	_beam.add_child(Models.mesh(lamp, Models.glow_mat(Color("e6f0ff"), 9.0)))
	# Tallow, with the heat off.
	var tallow := Vector3(-300, 6, -240)
	_lamps(Vector3(-60, 0, -10), Vector3(-150, -4, -90), tallow, 30, Color("20242c"), 0.02, 0.22)
	var town := Models.make("bases/depot.glb")
	town.position = tallow
	town.rotation.y = 0.4
	Models.tell(town, "power", 0.0)
	add_child(town)
	_rocks(8, 22, Vector3(-420, -90, -420), Vector3(300, 60, -110), 3.0, 14.0)
	_rocks(9, 7, Vector3(-345, -22, -270), Vector3(-255, 28, -225), 0.6, 2.4)
	_shot(Vector3(60, -13, 112), Vector3(48, -11, 104), Vector3(-1, 5, 4), Vector3(-1, 7, 4), 40.0, 18.0)
	_shot(tallow + Vector3(46, 7, 52), tallow + Vector3(52, 9, 60), tallow + Vector3(1, 1, 0), tallow + Vector3(1, 1, 0), 34.0, 20.0)
	_shot(Vector3(-40, 26, 52), Vector3(-34, 26, 47), Vector3(0, 12, 2), Vector3(2, 13, 2), 34.0, 16.0)
	_shot(Vector3(-16, 1, 158), Vector3(-20, 3, 176), Vector3(2, 8, 40), Vector3(2, 9, 40), 34.0, 22.0)
