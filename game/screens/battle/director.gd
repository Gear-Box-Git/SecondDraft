class_name Director
extends RefCounted
## Decides where the camera stands. The whole plan is made from the record beforehand, so every moment has its own view whichever
## way time runs, and the camera never hunts. The player can take over at any time and hand back.

const FOV := 34.0

var world: BattleWorld
var cam: Camera3D
## "director", "follow" (round a ship) or "free" (round a point).
var mode := "director"
var ship := 0
var plan := [] # {t0, t1, kind: "pair"|"wide"|"close"|"base", a, b, tilt, dist, moment}

var yaw := 0.6
var pitch := 0.35
var dist := 80.0
var pivot := Vector3.ZERO
var _want := {"yaw": 0.6, "pitch": 0.35, "dist": 80.0, "pivot": Vector3.ZERO}
var _blend := 0.0
var _from := Transform3D()
var _from_fov := FOV
var _sky := 0.0
var _from_sky := 0.0
## The lights keep to the camera's shoulder while the director has it.
var _lamps := 0.0
var _from_lamps := 0.0
var _snap := false
var _shake := 0.0
var _last_cut := -1
## Pixels the panels cover, left top right bottom, so that a followed ship sits in the open middle.
var margins := Vector4(0, 0, 0, 0)


func setup(w: BattleWorld) -> void:
	world = w
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.6
	cam.far = 3000.0
	w.add_child(cam)
	cam.current = true
	_make_plan()


# ---- the plan ----

func _make_plan() -> void:
	var end := world.seconds
	var n := world.ships.size()
	# How busy each pair of ships is in each second, from the shots that landed.
	var secs := ceili(end) + 1
	var busy := {}
	var h := world.battle.heard(0.0, end + 1.0)
	for i in range(0, h.size(), 12):
		if h[i] != 1.0:
			continue
		var a := int(h[i + 4])
		var b := int(h[i + 5])
		if a >= n or (b >= n and b != 254):
			continue
		var worth: float = [1.0, 6.0, 5.0, 0.1, 4.0, 9.0, 9.0, 0.3, 1.0][int(h[i + 1])] * (0.35 if h[i + 3] == 0.0 else 1.0)
		var key := Vector2i(mini(a, b), maxi(a, b))
		if not busy.has(key):
			var v := PackedFloat32Array()
			v.resize(secs)
			busy[key] = v
		var s := clampi(int(h[i + 11]), 0, secs - 1)
		busy[key][s] += worth
	# Moments that deserve to be seen from close by.
	var close := []
	for m: Dictionary in world.info["moments"]:
		var e: Dictionary = world.info["events"][m["event"]]
		if m["ship"] >= n:
			if m["weight"] >= 0.5 and world.base:
				close.append({"t0": maxf(0.0, m["t"] - 1.5), "t1": minf(end, m["t"] + 4.5), "kind": "base", "a": 254, "b": -1, "moment": m})
			continue
		var kind: String = e["what"]["k"]
		if m["weight"] < 0.38 or kind in ["withdrew", "fighters_out", "time_up"]:
			continue
		var long := 5.5 if kind == "ship_lost" else 3.6
		close.append({"t0": maxf(0.0, m["t"] - (1.0 if kind == "ship_lost" else 1.3)), "t1": minf(end, m["t"] + long), "kind": "close", "a": int(m["ship"]), "b": int(e["by"]), "moment": m})
	# Never two on top of one another.
	var keep := []
	for c in close:
		if keep.is_empty() or c["t0"] > keep.back()["t1"] - 0.6:
			if not keep.is_empty() and c["t0"] < keep.back()["t1"] + 1.6:
				keep.back()["t1"] = c["t0"]
			keep.append(c)
		elif c["moment"]["weight"] > keep.back()["moment"]["weight"] + 0.12:
			c["t0"] = maxf(c["t0"], keep.back()["t0"] + 1.4)
			keep.back()["t1"] = c["t0"]
			keep.append(c)
	# Pairs and wide views fill the time between.
	var t := 0.0
	var k := 0
	var used := {}
	for c in keep + [{"t0": end + 0.01, "t1": end}]:
		while t < c["t0"] - 0.05:
			var room: float = c["t0"] - t
			var long := 8.5 if room > 13.0 else (room if room < 10.0 else room * 0.5)
			_fill(t, minf(t + long, c["t0"]), k, busy, used, n)
			t += long
			k += 1
		if c.has("kind"):
			plan.append(c)
			t = maxf(t, c["t1"])
	if plan.is_empty():
		plan.append({"t0": 0.0, "t1": end, "kind": "wide", "a": 0, "b": 0})
	for i in plan.size():
		_find_clear(plan[i], i)


func _fill(t0: float, t1: float, k: int, busy: Dictionary, used: Dictionary, n: int) -> void:
	var rows := world.battle.ships_at((t0 + t1) * 0.5)
	var best := -1.0
	var pair := Vector2i(-1, -1)
	for key: Vector2i in busy:
		if key.y >= n and not world.base:
			continue
		var sum := 0.0
		for s in range(int(t0), mini(int(t1) + 1, busy[key].size())):
			sum += busy[key][s]
		# In a raid the base is what it is all about.
		if key.y >= n:
			if rows[key.x * SdBattle.SHIP + 14] < 4.0:
				sum = (sum + 4.0) * 3.0 * pow(0.75, used.get(key, 0))
				if sum > best:
					best = sum
					pair = key
			continue
		var d := _row_pos(rows, key.x).distance_to(_row_pos(rows, key.y))
		sum *= clampf(150.0 / (d + 40.0), 0.3, 1.6) * pow(0.62, used.get(key, 0))
		if rows[key.x * SdBattle.SHIP + 14] >= 4.0 or rows[key.y * SdBattle.SHIP + 14] >= 4.0:
			sum = 0.0
		if sum > best:
			best = sum
			pair = key
	var wide := n > 3 and k % 4 == 2
	if best <= 0.0 or wide:
		if t0 < 1.0 or best <= 0.0:
			# Before the first shots: over the shoulder of one leader towards the other.
			var a := _leader(rows, 0)
			var b := _leader(rows, 1)
			if a >= 0 and b >= 0:
				plan.append({"t0": t0, "t1": t1, "kind": "pair", "a": a if k % 2 == 0 else b, "b": b if k % 2 == 0 else a, "u": k})
				return
			if a >= 0 and world.base:
				plan.append({"t0": t0, "t1": t1, "kind": "pair", "a": a, "b": 254, "u": k})
				return
		plan.append({"t0": t0, "t1": t1, "kind": "wide", "a": 0, "b": 0, "u": k})
		return
	used[pair] = used.get(pair, 0) + 1
	if pair.y >= n:
		plan.append({"t0": t0, "t1": t1, "kind": "base" if k % 3 == 2 else "pair", "a": 254 if k % 3 == 2 else pair.x, "b": 254, "u": k})
		return
	var swap := (k % 3) == 1
	plan.append({"t0": t0, "t1": t1, "kind": "pair", "a": pair.y if swap else pair.x, "b": pair.x if swap else pair.y, "u": k})


func _leader(rows: PackedFloat32Array, side: int) -> int:
	var best := -1
	for i in world.ships.size():
		if world.ships[i].side == side and rows[i * SdBattle.SHIP + 14] < 4.0:
			if best < 0 or world.ships[i].reach > world.ships[best].reach + 0.5:
				best = i
	return best


## Tries a few heights, and the other quarters if it must, until no rock, base or bystander stands between the camera and
## what it should show, or crowds the lens.
func _find_clear(p: Dictionary, i: int) -> void:
	var h := hash(i * 101 + int(world.seconds * 10.0))
	# From a little above: the near ship then lies low in the picture and the far one high, clear of the panels.
	var tilts: Array = [0.30, 0.16, 0.5, -0.16, 0.8, -0.5] if h % 3 else [0.2, 0.36, -0.14, 0.6, 0.95, -0.5]
	if world.base:
		tilts = [0.34, 0.6, 0.9, 1.1, 0.2]
	var swings: Array = {"close": [0.0, 0.55, -0.55, 1.1, -1.1], "pair": [0.0, 1.0]}.get(p["kind"], [0.0])
	var best := 1e9
	for swing: float in swings:
		for t: float in tilts:
			p["tilt"] = t
			p["swing"] = swing
			# The first choice is the best looking; a poorer angle has to earn its place.
			var bad := absf(swing) * 0.12 + 0.05 * tilts.find(t) + (0.45 if t < 0.0 and p["kind"] == "pair" else 0.0)
			for k in 5:
				var at: float = lerpf(p["t0"], p["t1"], 0.04 + 0.23 * k)
				var v := view(p, at)
				bad += _blocked(v[0], v[3], at, p) * 0.6
				if bad >= best:
					break
			if bad < best - 0.01:
				best = bad
				p["best"] = [t, swing]
		if best <= 0.12:
			break
	p["tilt"] = p["best"][0]
	p["swing"] = p["best"][1]


func _blocked(from: Vector3, to: Vector3, t: float, p: Dictionary) -> float:
	var bad := 0.0
	var line := to - from
	var long := line.length()
	var dir := line / maxf(long, 0.01)
	var rows := world.battle.ships_at(t)
	var subject: int = p["a"] if p["kind"] in ["pair", "close"] else -1
	var other: int = p["b"] if p["kind"] == "pair" else -1
	var far := _row_pos(rows, other) if other >= 0 and other < world.ships.size() else to
	var hit := func(c: Vector3, r: float) -> float:
		var along := clampf((c - from).dot(dir), 0.0, maxf(long - 6.0, 0.0))
		var off := (from + dir * along).distance_to(c)
		var sum := maxf(0.0, r - off) / r
		# The second ship should be seen too, though half hidden will do.
		if other >= 0:
			var l2 := far - from
			var n2 := l2.normalized()
			var a2 := clampf((c - from).dot(n2), 0.0, maxf(l2.length() - 8.0, 0.0))
			sum += 0.6 * maxf(0.0, r * 0.8 - (from + n2 * a2).distance_to(c)) / r
		# Whatever is nearer than the subject and fills the picture spoils it wherever it stands.
		var d := from.distance_to(c)
		if d < r * 1.25:
			return sum + 6.0
		if d < long * 1.35 and (c - from).dot(dir) > 0.0:
			var wide := asin(minf(r / d, 1.0))
			var aside := (c - from).normalized().angle_to(dir)
			if aside - wide < 0.42:
				sum += maxf(0.0, wide - 0.15) * 3.0
		return sum
	for o: Dictionary in world.info["obstacles"]:
		var c := Vector3(o["pos"]["x"], o["pos"]["y"], o["pos"]["z"])
		bad += hit.call(c, o["radius"] * (1.25 if o["kind"] != 100 else 0.9) + 3.0) * 1.6
	for i in world.ships.size():
		if i != subject and i != other and rows[i * SdBattle.SHIP + 14] != 4.0:
			bad += hit.call(_row_pos(rows, i), world.ships[i].reach * 0.8)
	if other >= 0 and other < world.ships.size() and from.distance_to(far) < world.ships[other].reach * 1.6:
		bad += 3.0
	return bad


static func _row_pos(rows: PackedFloat32Array, i: int) -> Vector3:
	var o := i * SdBattle.SHIP
	return Vector3(rows[o], rows[o + 1], rows[o + 2])


# ---- one view ----

## A ship's place with its small jerks taken out.
func _calm_pos(i: int, t: float) -> Vector3:
	if i == 254 or i < 0:
		return world.base.position + Vector3(0, 6, 0) * world.base.scale.x if world.base else Vector3.ZERO
	var sum := Vector3.ZERO
	for k in 5:
		sum += _row_pos(world.battle.ships_at(clampf(t + (k - 2) * 0.55, 0.0, world.seconds)), i)
	return sum / 5.0


func _reach(i: int) -> float:
	return world.ships[i].reach if i >= 0 and i < world.ships.size() else 30.0


## [camera place, where it looks, field of view, the thing that must be seen]
func view(p: Dictionary, t: float) -> Array:
	var u := clampf((t - p["t0"]) / maxf(p["t1"] - p["t0"], 0.1), 0.0, 1.0)
	if UI.still():
		u = 0.5
	match p["kind"]:
		"pair": return _pair(p, t, u)
		"close": return _close(p, t, u)
		"base": return _round_base(p, t, u)
	return _wide(p, t, u)


## Two ships: `a` large and near, `b` beyond it, side 0 always to the left. As in the concept.
func _pair(p: Dictionary, t: float, u: float) -> Array:
	var a := _calm_pos(p["a"], t)
	var b := _calm_pos(p["b"], t)
	if p["b"] == 254 and a.distance_to(b) < 230.0:
		return _raid(p, t, u)
	var ab := b - a
	var d := maxf(ab.length(), 1.0)
	ab /= d
	var flat := Vector3(ab.x, 0, ab.z).normalized() if absf(ab.y) < 0.95 else Vector3.RIGHT
	var a_left: bool = p["a"] != 254 and world.ships[p["a"]].side == 0
	var side := flat.cross(Vector3.UP) * (1.0 if a_left else -1.0)
	var tilt: float = p.get("tilt", 0.3)
	var w := (side * cos(tilt) + Vector3.UP * sin(tilt)).normalized()
	w = (w - ab * w.dot(ab)).normalized()
	var ra := _reach(p["a"])
	var away: float = ra * lerpf(4.7, 4.1, u) * (1.0 + 0.45 * p.get("swing", 0.0))
	# The two sit a fixed angle apart in the picture; the triangle follows from that.
	# Panels at the sides leave a narrower window: closer together then.
	var open := 1.0 - (margins.x + margins.z) / maxf(cam.get_viewport().get_visible_rect().size.x, 1.0)
	var wide := deg_to_rad(27.0) * clampf(open * 1.15, 0.5, 1.0)
	var s := away * sin(wide) / d
	var at: Vector3
	if s < 0.95:
		var alpha := PI - wide - asin(s)
		at = a + (ab * cos(alpha) + w * sin(alpha)) * away
	else:
		at = a.lerp(b, 0.5) + w * (d * 0.5 / tan(wide * 0.5) + ra * 1.2)
	var to_a := (a - at).normalized()
	var to_b := (b - at).normalized()
	var look := at + (to_a * 0.55 + to_b * 0.45).normalized() * 100.0
	return [at, look, FOV, a]


## One ship filling the picture, seen from the side it was hurt on.
func _close(p: Dictionary, t: float, u: float) -> Array:
	var i: int = p["a"]
	var a := _calm_pos(i, t)
	var s := world.ships[i]
	var m: Dictionary = p["moment"]
	var tm: float = m["t"]
	var poses := world.battle.poses(tm)
	var o := i * 12
	var basis := Basis(Vector3(poses[o], poses[o + 4], poses[o + 8]), Vector3(poses[o + 1], poses[o + 5], poses[o + 9]), Vector3(poses[o + 2], poses[o + 6], poses[o + 10]))
	var way := Vector3.ZERO
	var spot := Vector3.ZERO
	# The hole nearest in time to the moment.
	var near := 2.5
	for b in s._breaches:
		if b["t"] <= tm + 0.05 and tm - b["t"] < near:
			near = tm - b["t"]
			way = -b["dir"]
			spot = b["at"]
	if way == Vector3.ZERO:
		var foe: int = p["b"]
		if foe >= 0 and foe < world.ships.size() and foe != i:
			way = basis.inverse() * (_calm_pos(foe, tm) - a).normalized()
		else:
			way = Vector3(0.2, 0.2, 1.0 if s.side == 0 else -1.0)
	# Three-quarter view on that side.
	var flank := 1.0 if way.z >= 0.0 else -1.0
	var dir := Vector3(0.38 + 0.15 * way.x, clampf(way.y * 0.4 + p.get("tilt", 0.3) * 0.9, -0.5, 0.9), flank).normalized()
	var world_dir := (basis * dir).rotated(Vector3.UP, p.get("swing", 0.0))
	var big: bool = world.info["events"][m["event"]]["what"]["k"] == "ship_lost"
	var away := s.reach * (lerpf(4.6, 5.4, u) if big else lerpf(3.3, 2.75, u))
	var look := a + basis * (spot * world.SCALE * (0.0 if big else 0.45))
	return [a + world_dir * away, look, FOV, a]


## A base under attack, broadside on and a little from above: its skyline fills one part of the picture and whoever bombs it
## hangs over the rest. The camera stands on the ship's side of the base, so that the ship is the nearer of the two.
func _raid(p: Dictionary, t: float, u: float) -> Array:
	var k: float = world.base.scale.x
	var c := world.base.position + Vector3(0, 5.0 * k, 0)
	var from := _calm_pos(p["a"], t) - c
	var mid := _calm_pos(p["a"], (p["t0"] + p["t1"]) * 0.5) - c
	var w := Vector3(-0.30, 0.0, 1.0 if mid.z > -25.0 else -1.0).rotated(Vector3.UP, lerpf(-0.07, 0.07, u)).normalized()
	w = (w + Vector3.UP * (0.10 + 0.4 * p.get("tilt", 0.3))).normalized()
	var right := (-w).cross(Vector3.UP).normalized()
	var up := right.cross(-w).normalized()
	# As much of the base as matters, and all of the ship. The base may run out of the picture at its far end.
	var r := _reach(p["a"])
	var x := from.dot(right)
	var y := from.dot(up)
	var lo := Vector2(minf(x - r, -27.0 * k), minf(y - r * 0.6, -14.0 * k))
	var hi := Vector2(maxf(x + r, 27.0 * k), maxf(y + r * 0.7, 22.0 * k))
	if x < 0.0: hi.x = 20.0 * k
	else: lo.x = -20.0 * k
	var th := tan(deg_to_rad(FOV * 0.5))
	var away := maxf((hi.x - lo.x) * 0.5 / (th * 1.62), (hi.y - lo.y) * 0.5 / (th * 0.86))
	# What is nearer looks larger and further out: room for that as well.
	away = maxf(away + clampf(from.dot(w), 0.0, 60.0) * 0.5, from.dot(w) + r * 3.2)
	var look := c + right * (lo.x + hi.x) * 0.5 + up * ((lo.y + hi.y) * 0.5 - 1.5 * k)
	# A ship near the lens stands further out than it lies: turn towards it and step back until it is well inside.
	for i in 6:
		var q := c + from - (look + w * away)
		var deep := maxf(-q.dot(w), 1.0)
		var out := Vector2(q.dot(right) / (deep * th * 1.78), q.dot(up) / (deep * th))
		var over := Vector2(out.x - clampf(out.x, -0.66, 0.66), out.y - clampf(out.y, -0.50, 0.62))
		if over.length() < 0.01:
			break
		look += (right * over.x * 1.78 + up * over.y) * deep * th * 0.55
		away *= 1.05
	return [look + w * away, look, FOV, c]


func _round_base(p: Dictionary, t: float, u: float) -> Array:
	var k: float = world.base.scale.x
	var at := world.base.position + Vector3(0, 5, 0) * k
	var w := lerpf(-0.42, -0.12, u)
	return [at + Vector3(sin(w) * 88.0, 22.0 + 20.0 * p.get("tilt", 0.3), cos(w) * 88.0) * k, at, FOV, at]


## Everyone still in it.
func _wide(p: Dictionary, t: float, u: float) -> Array:
	var rows := world.battle.ships_at(t)
	var c := Vector3.ZERO
	var n := 0.0
	var sides := [Vector3.ZERO, Vector3.ZERO]
	var count := [0.0, 0.0]
	var who := []
	for i in world.ships.size():
		if rows[i * SdBattle.SHIP + 14] >= 4.0:
			continue
		var q := _calm_pos(i, t)
		who.append(q)
		c += q
		n += 1.0
		sides[world.ships[i].side] += q
		count[world.ships[i].side] += 1.0
	if world.base:
		who.append(world.base.position)
		c += world.base.position
		n += 1.0
		sides[1] += world.base.position
		count[1] += 1.0
	if n == 0.0:
		return [Vector3(0, 60, 160), Vector3.ZERO, FOV, Vector3.ZERO]
	c /= n
	var ab := Vector3.RIGHT
	if count[0] > 0.0 and count[1] > 0.0:
		ab = sides[1] / count[1] - sides[0] / count[0]
	ab.y = 0.0
	# The line turns slowly even when the fleets mix.
	ab = (ab / 60.0 + Vector3.RIGHT * 0.4).normalized()
	var side := ab.cross(Vector3.UP)
	var tilt := maxf(p.get("tilt", 0.3), 0.22)
	var w := side * cos(tilt) + Vector3.UP * sin(tilt)
	w = w.rotated(Vector3.UP, lerpf(-0.12, 0.12, u))
	var right := (-w).cross(Vector3.UP).normalized()
	var up := right.cross(-w).normalized()
	var th := tan(deg_to_rad(FOV * 0.5))
	# Centred on the space they take up, not on where most of them are: nobody ends up under a panel.
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q: Vector3 in who:
		var at2 := Vector2((q - c).dot(right), (q - c).dot(up))
		lo = lo.min(at2)
		hi = hi.max(at2)
	c += right * (lo.x + hi.x) * 0.5 + up * (lo.y + hi.y) * 0.5
	var need := 60.0
	for q: Vector3 in who:
		var r := q - c
		need = maxf(need, maxf(absf(r.dot(right)) / (th * 1.5), absf(r.dot(up)) / (th * 0.72)) + r.dot(w) + 12.0)
	return [c + w * minf(need, 330.0), c, FOV, c]


func shot_at(t: float) -> int:
	for i in plan.size():
		if t < plan[i]["t1"]:
			return i
	return plan.size() - 1


# ---- by hand ----

func take(m := "free") -> void:
	if mode == "director" or m != mode:
		if mode == "director":
			# Carry on from where the camera already is.
			var foc := _focus_now(m)
			var off := cam.global_position - foc
			dist = clampf(off.length(), 14.0, 420.0)
			yaw = atan2(off.x, off.z)
			pitch = asin(clampf(off.y / maxf(off.length(), 0.1), -0.98, 0.98))
			pivot = foc
			_want = {"yaw": yaw, "pitch": pitch, "dist": dist, "pivot": pivot}
			_start_blend()
		mode = m
		if m == "free":
			_want["pivot"] = pivot


func _focus_now(m: String) -> Vector3:
	if m == "follow":
		return world.ships[ship].position
	var d := cam.global_position.distance_to(world.ships[ship].position)
	return cam.global_position - cam.global_basis.z * clampf(d, 30.0, 160.0)


func give_back() -> void:
	if mode != "director":
		_start_blend()
		mode = "director"


func follow(i: int) -> void:
	ship = i
	if mode == "follow":
		_start_blend()
		_want["dist"] = clampf(_want["dist"], world.ships[i].reach * 2.6, world.ships[i].reach * 9.0)
		return
	take("follow")
	_want["dist"] = world.ships[i].reach * 4.2
	_want["pitch"] = clampf(_want["pitch"], 0.12, 0.7)


func orbit(d: Vector2) -> void:
	if mode == "director":
		take("free")
	_want["yaw"] -= d.x
	_want["pitch"] = clampf(_want["pitch"] + d.y * (-1.0 if Settings.get_v("control/invert_y") else 1.0), -1.45, 1.45)


func zoom(f: float) -> void:
	if mode == "director":
		take("free")
	_want["dist"] = clampf(_want["dist"] * f, 12.0, 500.0)


func pan(d: Vector2) -> void:
	if mode != "free":
		take("free") if mode == "director" else _go_free()
	_want["pivot"] = (_want["pivot"] + (cam.global_basis.x * -d.x + cam.global_basis.y * d.y) * dist).limit_length(420.0)


func _go_free() -> void:
	mode = "free"
	_want["pivot"] = pivot


## How the sky lies during a shot: fire to the right of the picture.
func _sky_of(i: int) -> float:
	if not plan[i].has("sky"):
		var v := view(plan[i], (plan[i]["t0"] + plan[i]["t1"]) * 0.5)
		var right: Vector3 = (v[1] - v[0]).cross(Vector3.UP)
		plan[i]["sky"] = atan2(-right.z, right.x)
	return plan[i]["sky"]


## Be there now: after a jump in time there is nothing to glide from.
func settle() -> void:
	_snap = true
	_blend = 0.0
	yaw = _want["yaw"]
	pitch = _want["pitch"]
	dist = _want["dist"]
	if mode == "free":
		pivot = _want["pivot"]


func _start_blend() -> void:
	_from_sky = _sky
	_from_lamps = _lamps
	_from = cam.global_transform
	_from_fov = cam.fov
	_blend = 0.0 if UI.still() else 1.0


func shake(amount: float) -> void:
	_shake = minf(1.0, maxf(_shake, amount * Settings.get_v("access/screen_shake") * (0.0 if UI.still() else 1.0)))


## Puts the camera where it belongs at `t`. `dt` is real time.
func place(t: float, dt: float) -> void:
	var at: Transform3D
	var reach := dist
	if mode == "director":
		var i := shot_at(t)
		_last_cut = i
		var v := view(plan[i], t)
		at = Transform3D(Basis.IDENTITY, v[0]).looking_at(v[1], Vector3.UP)
		# Panels at the sides leave less room: stand further off, so that both ships still fit between them.
		var wide := cam.get_viewport().get_visible_rect().size.x
		var back := clampf(1.0 / maxf(1.0 - (margins.x + margins.z) / maxf(wide, 1.0), 0.45), 1.0, 2.1)
		at.origin = v[3] + (v[0] - v[3]) * back
		reach = at.origin.distance_to(v[3])
		var right := at.basis.x
		_lamps = lerp_angle(atan2(-right.z, right.x), _from_lamps, smoothstep(0.0, 1.0, _blend))
		# The sky follows a turning camera at arm's length, so that neither the cold nor the fire ever fills a whole shot.
		var want := _sky_of(i)
		var here := atan2(-right.z, right.x)
		want = here + clampf(angle_difference(here, want), -0.10, 0.10)
		_sky = lerp_angle(want, _from_sky, smoothstep(0.0, 1.0, _blend))
	else:
		var k := 1.0 if UI.still() else 1.0 - exp(-9.0 * dt)
		yaw = lerpf(yaw, _want["yaw"], k)
		pitch = lerpf(pitch, _want["pitch"], k)
		dist = lerpf(dist, _want["dist"], k)
		if mode == "follow":
			pivot = _calm_pos(ship, t).lerp(world.ships[ship].position, 0.5)
			_want["pivot"] = pivot
		else:
			pivot = pivot.lerp(_want["pivot"], k)
		var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch)
		at = Transform3D(b, pivot + b.z * dist)
		# The key light comes round after the camera, unhurried, so that no ship is left with only the fire's light on it.
		_lamps = lerp_angle(_lamps, atan2(-b.x.z, b.x.x), 1.0 if _snap else 1.0 - exp(-1.8 * dt))
		_snap = false
	if _blend > 0.0:
		_blend = maxf(0.0, _blend - dt / 0.55)
		at = at.interpolate_with(_from, smoothstep(0.0, 1.0, _blend))
	world.turn_place(_sky, _lamps)
	cam.global_transform = at
	cam.fov = FOV
	_shake = maxf(0.0, _shake - dt * 2.2)
	cam.h_offset = randf_range(-1, 1) * _shake * _shake * 0.9
	cam.v_offset = randf_range(-1, 1) * _shake * _shake * 0.9
	var view_size := cam.get_viewport().get_visible_rect().size
	if view_size.y > 0.0:
		var tv := tan(deg_to_rad(cam.fov * 0.5))
		cam.h_offset += (margins.z - margins.x) / view_size.y * tv * reach
		cam.v_offset += (margins.y - margins.w) / view_size.y * tv * reach
