class_name BattleSound
extends RefCounted
## What is heard as time crosses each shot and event, forwards or backwards, and how loud the music plays.

const SIZE := ["s", "m", "l"]

var world: BattleWorld
var director: Director
var _said := {} # one burst, one sound
var _hum := 0
var _fires := 0
var _busy := PackedFloat32Array()


func setup(w: BattleWorld, d: Director) -> void:
	world = w
	director = d
	Sfx.world_scale = 3.0
	_busy = w.battle.busy(maxi(2, ceili(w.seconds)))
	var sides: Array = w.info["setup"]["sides"]
	var h := 0.0
	var e := 0.0
	for s in sides:
		if s["faction"] == "ember": e = 1.0
		else: h = 1.0
	Music.colour(h, e)


func intensity(t: float) -> float:
	var f := clampf(t, 0.0, _busy.size() - 1.001)
	var i := int(f)
	return lerpf(_busy[i], _busy[mini(i + 1, _busy.size() - 1)], f - i)


## Time went from `a` to `b`; either may be the larger.
func cross(a: float, b: float) -> void:
	var lo := minf(a, b)
	var hi := maxf(a, b)
	if hi - lo > 1.2 or hi <= lo:
		return # a jump, not playing
	var back := b < a
	if not back:
		_charge(lo, hi)
	var h := world.battle.heard(lo, hi)
	for i in range(0, h.size(), 12):
		_shot(h, i, back)
	for e: Dictionary in world.info["events"]:
		if e["t"] >= lo and e["t"] < hi:
			_event(e)
	Music.intensity(0.15 + 0.85 * intensity(b))


func _once(key: String, t: float, gap: float) -> bool:
	if absf(t - _said.get(key, -99.0)) < gap:
		return false
	_said[key] = t
	return true


## Rail guns are heard winding up before they fire: the record knows when they will.
func _charge(lo: float, hi: float) -> void:
	for k in [["m", 0.55, 1], ["l", 0.9, 2]]:
		var h := world.battle.heard(lo + k[1], hi + k[1])
		for i in range(0, h.size(), 12):
			if h[i] == 0.0 and h[i + 1] == 1.0 and int(h[i + 2]) == k[2]:
				Sfx.play("rail_%s_charge" % k[0], Vector3(h[i + 6], h[i + 7], h[i + 8]))


func _shot(h: PackedFloat32Array, i: int, back: bool) -> void:
	var at := Vector3(h[i + 6], h[i + 7], h[i + 8])
	var kind := int(h[i + 1])
	var z: String = SIZE[clampi(int(h[i + 2]), 0, 2)]
	var from := int(h[i + 4])
	var t := h[i + 11]
	if h[i] == 0.0:
		match kind:
			0:
				if _once("g%d%s" % [from, z], t, 0.3): Sfx.play("gun_" + z, at)
			1: Sfx.play("rail_" + ("l" if z == "l" else "m"), at)
			2:
				if not back: Sfx.beam(z, at, h[i + 9])
			3:
				if _once("p%d" % from, t, 0.5): Sfx.play("flak" if z != "s" else "pd_burst", at, -3.0)
			4: Sfx.play("missile_" + z, at)
			5: Sfx.play("torpedo", at)
			6: Sfx.play("bomb_release", at)
			7:
				if _once("f%d" % from, t, 0.25): Sfx.play("fighter_gun", at)
			8:
				if _once("b%d" % int(at.x * 10.0), t, 0.4): Sfx.play("base_gun", at)
		return
	var to := int(h[i + 5])
	match int(h[i + 3]):
		0:
			if _once("miss", t, 0.4): Sfx.play("miss", at)
		1:
			if _once("s%d" % to, t, 0.12): Sfx.play("hit_shield", at)
		2:
			if _once("a%d" % to, t, 0.1): Sfx.play("hit_armour", at)
		3, 6:
			if kind == 6: Sfx.play("hit_bomb", at)
			elif kind in [4, 5]: Sfx.play("hit_missile", at)
			elif _once("h%d" % to, t, 0.1): Sfx.play("hit_hull", at)
			if kind in [1, 5, 6] and director: director.shake(0.35 * _close(at))
		4: Sfx.play("intercept", at)
		5: Sfx.play("hit_rock", at)


func _close(at: Vector3) -> float:
	return clampf(1.3 - director.cam.global_position.distance_to(at) / 150.0, 0.0, 1.0)


func _event(e: Dictionary) -> void:
	var i := int(e["ship"])
	var w: Dictionary = e["what"]
	var at: Variant = null
	var s: ShipBody = world.ships[i] if i < world.ships.size() else null
	if s:
		at = s.global_position
	elif world.base:
		at = world.base.global_position
	var arc := func(a: int) -> String: return ["ahead", "behind", "port side", "starboard side"][a]
	var face := func(m: int) -> String:
		return {"port": "port side", "starboard": "starboard side", "top": "on top", "bottom": "underneath"}[s._mounts[m]["face"]]
	match w["k"]:
		"shield_arc_down": Sfx.play("shield_down", at, 0.0, arc.call(int(w["arc"])))
		"shield_arc_up": Sfx.play("shield_up", at, -4.0, arc.call(int(w["arc"])))
		"breach":
			Sfx.play("breach", at)
			if director: director.shake(0.3 * _close(at))
		"room_lost": Sfx.play("room_lost", at, 0.0, _room(s, int(w["room"])))
		"room_repaired": Sfx.play("room_repaired", at)
		"mount_lost": Sfx.play("mount_lost", at, 0.0, face.call(int(w["mount"])))
		"plate_gone": Sfx.play("plate_gone", at, 0.0, face.call(int(w["mount"])))
		"ammo_exploded":
			Sfx.play("ammo_explosion_" + ("l" if w["shots"] > 250 else ("m" if w["shots"] > 80 else "s")), at)
			Music.duck(4.0, 1.2)
			if director: director.shake(0.8 * _close(at))
		"fire_started": Sfx.play("breach", at, -12.0)
		"fire_out": Sfx.play("fire_out", at)
		"weapon_silent": Sfx.play("weapon_silent", at, 0.0, face.call(int(w["mount"])))
		"weapon_back": Sfx.play("weapon_back", at)
		"power_short": Sfx.play("power_short", at)
		"power_back": Sfx.play("power_back", at)
		"computer_lost": Sfx.play("computer_lost", at)
		"backup_on": Sfx.play("backup_on", at)
		"drifting": Sfx.play("drifting", at)
		"ship_lost":
			Sfx.play("breakup_" + ("l" if s.reach > 17.0 else ("m" if s.reach > 13.0 else "s")), at)
			Music.duck(6.0, 2.0)
			if director: director.shake(_close(at))
			App.rumble(0.4, 0.8, 0.5)
		"withdrew": Sfx.play("withdraw", at)
		"fighters_out": Sfx.play("fighters_out", at)
		"fighter_lost": Sfx.play("fighter_lost", at)
		"base_gun_lost": Sfx.play("base_gun_lost", at)
		"base_walls_down": Sfx.play("base_walls_down", at)
		"hulk_exploded": Sfx.play("ammo_explosion_l", Vector3(world.info["obstacles"][int(w["hulk"])]["pos"]["x"], world.info["obstacles"][int(w["hulk"])]["pos"]["y"], world.info["obstacles"][int(w["hulk"])]["pos"]["z"]))
		"collided": Sfx.play("hit_rock", at)


static func _room(s: ShipBody, i: int) -> String:
	return Core.part(s.design["inside"][i]["part"]).get("name", "room").to_lower()


## The engines of the ship being watched, and a fire if it burns.
func hum(i: int, t: float) -> void:
	var s := world.ships[i]
	if not Sfx.is_on(_hum) or s.get_meta("hum", 0) != _hum:
		Sfx.stop(_hum, 0.4)
		_hum = Sfx.loop("engine_%s_loop" % ("l" if s.reach > 17.0 else ("m" if s.reach > 13.0 else "s")), s)
		s.set_meta("hum", _hum)
	Sfx.tune(_hum, linear_to_db(maxf(0.05, s.frame["thrust"])), 0.8 + 0.35 * s.frame["thrust"])
	var burns := false
	for f in s._fires:
		burns = burns or (f[0] <= t and t < f[1])
	if burns and not Sfx.is_on(_fires):
		_fires = Sfx.loop("fire_loop", s)
	elif not burns and Sfx.is_on(_fires):
		Sfx.stop(_fires, 0.5)


func quiet() -> void:
	Sfx.stop_world()
	Sfx.time_scale = 1.0
	Sfx.world_scale = 1.0
