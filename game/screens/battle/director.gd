class_name Director
extends RefCounted
## Decides where the camera stands. The whole plan is made from the record beforehand, so every moment has its own view whichever
## way time runs, and the camera never hunts. The player can take over at any time and hand back.

const FOV := 34.0
## Whoever is in the first view is met there: it lasts at least this long, whatever happens meanwhile.
const FIRST := 2.4
## The controls along the lower edge, in pixels.
const BAR := 110.0

var world: BattleWorld
var cam: Camera3D
## "director", "follow" (round a ship) or "free" (round a point).
var mode := "director"
var ship := 0
## Of the shots between the moments: the last one, and how many since both lines were shown.
var _last_fill := {}
var _since_wide := 0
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
	var bombs := [] # [when it struck the base, who let it go]
	var h := world.battle.heard(0.0, end + 1.0)
	for i in range(0, h.size(), 12):
		if h[i] != 1.0:
			continue
		var a := int(h[i + 4])
		var b := int(h[i + 5])
		if a >= n or (b >= n and b != 254):
			continue
		if b == 254 and int(h[i + 1]) in [5, 6]:
			bombs.append([h[i + 11], a])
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
	if not bombs.is_empty():
		keep = _with_bombs(keep, bombs)
	# Nothing cuts into the first view before it has been taken in.
	keep = keep.filter(func(c: Dictionary) -> bool: return c["t0"] >= FIRST or c["t1"] > FIRST + 1.2)
	for c: Dictionary in keep:
		c["t0"] = maxf(c["t0"], minf(FIRST, end))
	# Pairs and wide views fill the time between.
	var t := 0.0
	var k := 0
	var used := {}
	for c in keep + [{"t0": end, "t1": end}]:
		# Too short a gap for a view of its own: the last one stays a little longer.
		if not plan.is_empty() and c["t0"] - t < 2.0 and c["t0"] > t:
			plan.back()["t1"] = c["t0"]
			t = c["t0"]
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
		plan.append({"opening": true, "t0": 0.0, "t1": end, "kind": "wide", "a": 0, "b": 0})
	for i in plan.size():
		if not plan[i].has("bad"):
			_find_clear(plan[i])
	plan.append(_last_look(end))
	_known.clear()


## The view that stays behind the result: whoever went down last and whoever stood against them, both whole and between the
## panels, and no stranger's engines across the picture. It holds only the very last instant, so watching never cuts to it.
func _last_look(end: float) -> Dictionary:
	var now := _scene(end)
	var lost := -1
	var when := -1.0
	for i in world.ships.size():
		if now["state"][i] == 5 and world.ships[i]._lost_t > when and world.ships[i]._lost_t < end + 1.0:
			when = world.ships[i]._lost_t
			lost = i
	if lost < 0:
		lost = _leader(world.battle.ships_at(end), 0)
	var foes := []
	for i in world.ships.size():
		if lost >= 0 and world.ships[i].side != world.ships[lost].side and now["state"][i] != 4:
			foes.append(i)
	foes.sort_custom(func(a: int, b: int) -> bool: return now["at"][a].distance_to(now["at"][lost]) + (150.0 if now["state"][a] > 2 else 0.0) < now["at"][b].distance_to(now["at"][lost]) + (150.0 if now["state"][b] > 2 else 0.0))
	var offers := [{"kind": "wide", "a": 0, "b": 0}]
	for i: int in foes.slice(0, 3):
		offers.append({"kind": "pair", "a": lost, "b": i})
		offers.append({"kind": "pair", "a": i, "b": lost})
	if world.base:
		offers.append({"kind": "base", "a": 254, "b": -1})
	var was := margins
	var size := cam.get_viewport().get_visible_rect().size
	margins = Vector4(size.x * 0.115, 0, size.x * 0.25, size.y * 0.12)
	var pick := {}
	for o: Dictionary in offers:
		o.merge({"t0": end, "t1": end, "end": true})
		_find_clear(o)
		if pick.is_empty() or o["bad"] < pick["bad"]:
			pick = o
	margins = was
	pick["about"] = lost # the words under the result, and See inside, are about the one that was lost
	return pick


## A raid is about its bombs: whenever some strike, the camera is on the base. Only the loss of a ship may cut in, and it waits
## until the last blast has been seen.
func _with_bombs(moments: Array, bombs: Array) -> Array:
	bombs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var runs := []
	for b: Array in bombs:
		if not runs.is_empty() and b[0] - runs.back()["last"] < 4.5 and b[0] - runs.back()["t0"] < 9.0:
			runs.back()["last"] = b[0]
			runs.back()["by"].append(b[1])
		else:
			runs.append({"t0": maxf(0.0, b[0] - 2.4), "last": b[0], "by": [b[1]]})
	var out := []
	for m: Dictionary in moments:
		if m["kind"] != "close" or world.info["events"][m["moment"]["event"]]["what"]["k"] != "ship_lost":
			if runs.any(func(q: Dictionary) -> bool: return q["t0"] < m["t1"] - 0.5 and q["last"] + 1.8 > m["t0"] + 0.5):
				continue
		else:
			for q: Dictionary in runs:
				if q["last"] < m["moment"]["t"] and q["last"] + 0.9 > m["t0"]:
					m["t0"] = minf(q["last"] + 0.9, m["moment"]["t"] - 0.1)
		out.append(m)
	for q: Dictionary in runs:
		var from: float = q["t0"]
		var to := minf(q["last"] + 2.2, world.seconds)
		for m: Dictionary in out:
			if m["t0"] >= from and m["t0"] < to:
				to = m["t0"]
			elif m["t0"] < from and m["t1"] > from:
				if m["kind"] == "pair" or m["t1"] - from < 1.6:
					from = m["t1"]
				else:
					m["t1"] = from
		if to - from < 1.5:
			continue
		var by: Array = q["by"]
		by.sort_custom(func(a: int, b: int) -> bool: return by.count(a) > by.count(b))
		var falls := []
		for b: Array in bombs:
			if b[0] >= from and b[0] <= to:
				falls.append(b[0])
		out.append({"t0": from, "t1": to, "kind": "pair", "a": by[0], "b": 254, "falls": falls})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t0"] < b["t0"])
	return out


func _fill(t0: float, t1: float, k: int, busy: Dictionary, used: Dictionary, n: int) -> void:
	# Whoever is in the first view is met there: it holds everybody, so nobody is cut by its edge.
	if t0 == 0.0:
		_last_fill = {"opening": true, "t0": t0, "t1": t1, "kind": "wide", "a": 0, "b": 0, "u": k}
		_find_clear(_last_fill)
		plan.append(_last_fill)
		return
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
	if pair.y >= n:
		used[pair] = used.get(pair, 0) + 1
		plan.append({"t0": t0, "t1": t1, "kind": "base" if k % 3 == 2 else "pair", "a": 254 if k % 3 == 2 else pair.x, "b": 254, "u": k})
		return
	if best <= 0.0:
		# Nobody has hit anybody yet: one leader and the other.
		pair = Vector2i(_leader(rows, 0), _leader(rows, 1))
		if pair.x >= 0 and world.base:
			plan.append({"t0": t0, "t1": t1, "kind": "pair", "a": pair.x, "b": 254, "u": k})
			return
	var offers := []
	if pair.x >= 0 and pair.y >= 0:
		for two: Array in [[pair.x, pair.y], [pair.y, pair.x]]:
			offers.append({"t0": t0, "t1": t1, "kind": "pair", "a": two[0], "b": two[1], "u": k})
	if n > 3 or offers.is_empty():
		offers.append({"t0": t0, "t1": t1, "kind": "wide", "a": 0, "b": 0, "u": k})
	# The best looking of them, but not the same thing twice running, and both lines now and then.
	var last: Dictionary = _last_fill
	var least := 1e9
	var pick: Dictionary = offers[0]
	for o: Dictionary in offers:
		_find_clear(o)
		var bad: float = o["bad"]
		if o["kind"] == "wide":
			bad += 0.5 if last.get("kind") == "wide" else -0.12 * mini(3, _since_wide)
		elif last.get("kind") == "pair" and last["a"] == o["a"]:
			bad += 0.2
		if bad < least:
			least = bad
			pick = o
	_since_wide = 0 if pick["kind"] == "wide" else _since_wide + 1
	_last_fill = pick
	if pick["kind"] == "pair" and best > 0.0:
		used[pair] = used.get(pair, 0) + 1
	plan.append(pick)


func _leader(rows: PackedFloat32Array, side: int) -> int:
	var best := -1
	for i in world.ships.size():
		if world.ships[i].side == side and rows[i * SdBattle.SHIP + 14] < 4.0:
			if best < 0 or world.ships[i].reach > world.ships[best].reach + 0.5:
				best = i
	return best


## Tries many places to stand and keeps the best: both ships seen along their length rather than from behind, large, apart from
## one another and inside the picture; nothing between them and the camera; and no whirling round.
func _find_clear(p: Dictionary) -> void:
	var tilts: Array = [0.34, 0.6, 0.9, 1.1, 0.2] if world.base else [0.26, 0.14, 0.42, 0.62, -0.12]
	var tries := []
	match p["kind"]:
		"pair" when p["b"] == 254:
			for swing: float in [0.0, 0.3, -0.3, 0.6, -0.6]:
				for t: float in tilts:
					tries.append({"swing": swing, "tilt": t})
		"pair":
			for turn: float in [1.60, 1.80, 2.0, 2.2, 1.40]:
				for far: float in [5.4, 4.4, 7.0]:
					for t: float in tilts:
						tries.append({"turn": turn, "far": far, "tilt": t})
		"close":
			for swing: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
				for t: float in tilts:
					tries.append({"swing": swing, "tilt": t})
			# Or with whoever did it in the picture as well.
			if p["b"] >= 0 and p["b"] < world.ships.size() and p["b"] != p["a"]:
				for turn: float in [1.57, 1.30, 1.05, 1.85, 2.1]:
					for far: float in [3.5, 4.3]:
						for t: float in tilts:
							tries.append({"over": true, "turn": turn, "far": far, "tilt": t})
		"wide" when p.get("opening", false):
			for swing: float in [0.0, 0.35, -0.35, 0.7, -0.7, 0.9, -0.9, 1.1, -1.1]:
				for t: float in tilts:
					if t > 0.0:
						tries.append({"swing": swing, "tilt": t})
		"wide":
			for few: int in [9, 3, 2]:
				for swing: float in [0.0, 0.35, -0.35, 0.7, -0.7]:
					for t: float in tilts:
						if t > 0.0:
							tries.append({"few": few, "swing": swing, "tilt": t})
		_:
			for t: float in tilts:
				tries.append({"tilt": t})
	var times := []
	for k in (1 if p.has("end") else 5):
		times.append(lerpf(p["t0"], p["t1"], 0.04 + 0.23 * k))
	if p.get("opening", false):
		times[0] = p["t0"]
	var best := 1e9
	var keep := {}
	for one: Dictionary in tries:
		p.merge(one, true)
		# The first choice is the best looking; a poorer angle has to earn its place.
		var bad := 0.04 * tilts.find(one["tilt"]) + absf(one.get("swing", 0.0)) * 0.10 + (0.35 if one["tilt"] < 0.0 else 0.0)
		var was := Vector3.ZERO
		for at: float in times:
			var v := view(p, at)
			if p.has("end"):
				v[0] = _stand_off(v)
				bad += _strangers(p, v, at)
			var way: Vector3 = (v[1] - v[0]).normalized()
			bad += _judge(p, v, at) * 0.2
			if was != Vector3.ZERO:
				bad += maxf(0.0, way.angle_to(was) / maxf(times[1] - times[0], 0.1) - 0.10) * 1.2
			was = way
			if bad >= best:
				break
			bad += _blocked(v[0], v[3], at, p) * 0.6
		if bad < best:
			best = bad
			keep = one
		for k: String in one:
			p.erase(k)
	p.merge(keep, true)
	p["bad"] = best


## Where everyone is at `t`, for judging views. Kept while the plan is made.
var _known := {}
func _scene(t: float) -> Dictionary:
	if not _known.has(t):
		var q := world.battle.poses(t)
		var rows := world.battle.ships_at(t)
		var at := []
		var ahead := []
		var state := []
		for i in world.ships.size():
			at.append(Vector3(q[i * 12 + 3], q[i * 12 + 7], q[i * 12 + 11]))
			ahead.append(Vector3(q[i * 12], q[i * 12 + 4], q[i * 12 + 8]))
			state.append(int(rows[i * SdBattle.SHIP + 14]))
		_known[t] = {"at": at, "ahead": ahead, "state": state}
	return _known[t]


## How poor the picture is at one moment: 0 is as good as it gets. Worked out for a wide screen, whatever the window.
func _judge(p: Dictionary, v: Array, t: float) -> float:
	if p["kind"] == "base":
		return 0.0
	var now := _scene(t)
	var f: Vector3 = (v[1] - v[0]).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var up := right.cross(f)
	var th := tan(deg_to_rad(FOV * 0.5))
	# With panels at the sides only the open middle counts.
	var broad := 1.78 * (1.0 - (margins.x + margins.z) / maxf(cam.get_viewport().get_visible_rect().size.x, 1.0)) if p.has("end") else 1.78
	var who := {}
	match p["kind"]:
		"pair": who = {p["a"]: 1.0, p["b"]: 0.7} if p["b"] != 254 else {p["a"]: 0.8}
		"close": who = {p["a"]: 1.0}
		_:
			for i: int in _crew(p, t):
				who[i] = 1.0
	var bad := 0.0
	var all := 0.0
	var spots := {}
	for i: int in who:
		var to: Vector3 = now["at"][i] - v[0]
		var deep := to.dot(f)
		if deep < 1.0:
			bad += 4.0
			continue
		var x := to.dot(right) / (deep * th * broad)
		var y := to.dot(up) / (deep * th)
		var k := world.ships[i].reach / (deep * th * broad) # length as a share of the picture's width
		spots[i] = Vector3(x, y, k)
		var out := maxf(0.0, absf(x) + k * 0.7 - 0.95) + maxf(0.0, absf(y - 0.06) + k * 0.8 - 0.92)
		var to1 := to.normalized()
		var ahead: Vector3 = now["ahead"][i]
		bad += who[i] * (out * 3.0 + (1.0 - ahead.cross(to1).length()) * 1.1 + maxf(0.0, ahead.dot(to1) - 0.55) * 1.8)
		all += who[i]
	bad /= maxf(all, 1.0)
	match p["kind"]:
		"pair" when p["b"] == 254:
			# The bomber hangs over the base, clear of the panels, and what it drops can be seen to land.
			if spots.has(p["a"]):
				var s: Vector3 = spots[p["a"]]
				bad += maxf(0.0, s.y + s.z * 0.5 - 0.75) * 2.0 + maxf(0.0, -0.45 - s.y + s.z * 0.5) * 2.0 + maxf(0.0, 0.2 - s.z) * 2.0
		"pair":
			if spots.size() == 2:
				var a: Vector3 = spots[p["a"]]
				var b: Vector3 = spots[p["b"]]
				bad += maxf(0.0, 0.30 - a.z) * 3.0 + maxf(0.0, a.z - 0.50) * 3.0 + maxf(0.0, 0.19 - b.z) * 3.5
				bad += maxf(0.0, (a.z + b.z) * 0.8 - Vector2(a.x - b.x, (a.y - b.y) * 0.56).length()) * 2.0
		"close":
			# The other in sight is worth something, the hurt side in sight a good deal.
			if p.has("over"):
				bad -= 0.12
				var hurt := _hurt_way(p)
				bad += maxf(0.0, 0.25 - hurt.dot((v[0] - v[3]).normalized())) * 1.3
		"wide":
			var sum := [0.0, 0.0]
			var n := [0, 0]
			var size := 0.0
			var largest := 0.0
			var least := 1.0
			for i: int in spots:
				largest = maxf(largest, spots[i].z)
				least = minf(least, spots[i].z)
				for j: int in spots:
					if i < j: # nobody hides behind anybody
						var apart := Vector2(spots[i].x - spots[j].x, (spots[i].y - spots[j].y) * 0.75).length()
						bad += maxf(0.0, (spots[i].z + spots[j].z) * 0.62 - apart) * (8.0 if p.get("opening", false) else 3.0) / spots.size()
				sum[world.ships[i].side] += spots[i].x
				n[world.ships[i].side] += 1
				size += spots[i].z / spots.size()
			bad += maxf(0.0, 0.17 - size) * 6.0 - 0.05 * spots.size()
			if p.get("opening", false):
				# A ship close by, with the others beyond it, makes the finest start; but none of them a speck.
				bad += maxf(0.0, 0.35 - largest) * 3.0 + maxf(0.0, 0.04 - least) * 12.0
				for i: int in spots: # nor under the clock, or a fleet's own panel in the corner
					var q: Vector3 = spots[i]
					if (absf(q.x) > 0.56 and q.y < -0.42) or (absf(q.x) < 0.22 and q.y > 0.66):
						bad += 0.5
			if n[0] > 0 and n[1] > 0:
				bad += maxf(0.0, 0.6 - (sum[1] / n[1] - sum[0] / n[0])) * 0.8
	return bad


## Ships the picture is not about, large in it: worst when cut by its edge or seen from behind.
func _strangers(p: Dictionary, v: Array, t: float) -> float:
	var now := _scene(t)
	var f: Vector3 = (v[1] - v[0]).normalized()
	var right := f.cross(Vector3.UP).normalized()
	var th := tan(deg_to_rad(FOV * 0.5))
	var bad := 0.0
	for i in world.ships.size():
		if now["state"][i] == 4 or (p["kind"] == "pair" and i in [p["a"], p["b"]]):
			continue
		var to: Vector3 = now["at"][i] - v[0]
		var deep := to.dot(f)
		if deep < 1.0:
			continue
		var k := world.ships[i].reach / (deep * th * 1.78)
		var x := absf(to.dot(right)) / (deep * th * 1.78)
		var y := absf(to.dot(right.cross(f))) / (deep * th)
		if k < 0.10 or x - k > 1.0 or y - k * 1.2 > 1.0:
			continue
		bad += k * (1.0 + 3.0 * maxf(0.0, now["ahead"][i].dot(to.normalized()))) + (k * 4.0 if x + k * 0.7 > 1.0 or y + k * 0.7 > 1.0 else 0.0)
	return bad


## The corners of the boxes round everybody still there, in the world. Eight for each ship.
func _corners(t: float) -> PackedVector3Array:
	var now := _scene(t)
	if not now.has("corners"):
		var q := world.battle.poses(t)
		var out := PackedVector3Array()
		for i in world.ships.size():
			if now["state"][i] == 4:
				continue
			var o := i * 12
			var basis := Basis(Vector3(q[o], q[o + 4], q[o + 8]), Vector3(q[o + 1], q[o + 5], q[o + 9]), Vector3(q[o + 2], q[o + 6], q[o + 10]))
			for k in 8:
				out.append(now["at"][i] + basis * (Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1) * world.ships[i].half * world.SCALE))
		now["corners"] = out
	return now["corners"]


## Which way the harm of a moment came from, in the world.
func _hurt_way(p: Dictionary) -> Vector3:
	if not p.has("hurt"):
		var i: int = p["a"]
		var tm: float = p["moment"]["t"]
		var q := world.battle.poses(tm)
		var o := i * 12
		var basis := Basis(Vector3(q[o], q[o + 4], q[o + 8]), Vector3(q[o + 1], q[o + 5], q[o + 9]), Vector3(q[o + 2], q[o + 6], q[o + 10]))
		var way := Vector3.ZERO
		var near := 2.5
		for b in world.ships[i]._breaches:
			if b["t"] <= tm + 0.05 and tm - b["t"] < near:
				near = tm - b["t"]
				way = basis * -b["dir"]
		p["hurt"] = way if way != Vector3.ZERO else (_calm_pos(p["b"], tm) - _calm_pos(i, tm)).normalized()
	return p["hurt"]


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
		if o["kind"] == 100 and (p["b"] == 254 or p["a"] == 254):
			continue # the base itself is what one came to see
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
	# The two sit a set angle apart in the picture. `turn` is the corner at the near ship: a right angle shows ships that face one
	# another along their whole length; the wider it is, the further one looks over the near ship's shoulder.
	# Panels at the sides leave a narrower window: closer together then.
	var open := 1.0 - (margins.x + margins.z) / maxf(cam.get_viewport().get_visible_rect().size.x, 1.0)
	var wide := deg_to_rad(33.0) * clampf(open * 1.15, 0.5, 1.0)
	var turn: float = p.get("turn", 1.7) + lerpf(0.05, -0.05, u)
	var far: float = ra * p.get("far", 5.4)
	# Far apart, the camera would have to stand too far off to see much: then it goes round behind only as much as it must.
	turn = maxf(turn, PI - wide - asin(minf(1.0, far * sin(wide) / d)))
	var away := clampf(d * sin(maxf(PI - turn - wide, 0.0)) / sin(wide), ra * 3.0, far) * lerpf(1.03, 0.97, u)
	var at := a + (ab * cos(turn) + w * sin(turn)) * away
	var to_a := (a - at).normalized()
	var to_b := (b - at).normalized()
	var look := at + (to_a * 0.55 + to_b * 0.45).normalized() * 100.0
	return [at, look, FOV, a]


## One ship filling the picture, seen from the side it was hurt on.
func _close(p: Dictionary, t: float, u: float) -> Array:
	if p.has("over"):
		return _pair(p, t, u)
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
	w = w.rotated(Vector3.UP, p.get("swing", 0.0))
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
		var tall := minf(r * 0.35 / (deep * th), 0.3)
		var over := Vector2(out.x - clampf(out.x, -0.66, 0.66), out.y - clampf(out.y, -0.50 + tall, 0.72 - tall))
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


## Who a wide view is of: everyone still in it, or the `few` of each side nearest the fighting. Chosen once, so that nobody
## drops in or out during a shot.
func _crew(p: Dictionary, _t: float) -> Array:
	var few: int = p.get("few", 9)
	if not p.has("crew"):
		p["crew"] = {}
	if p["crew"].has(few):
		return p["crew"][few]
	var at: float = (p["t0"] + p["t1"]) * 0.5
	var now := _scene(at)
	var on: Array = range(world.ships.size()).filter(func(i: int) -> bool: return now["state"][i] < 4)
	if few < 9:
		# Where the two sides are closest to one another.
		var mid := Vector3.ZERO
		var best := 1e9
		for i: int in on:
			for k: int in on:
				if world.ships[i].side < world.ships[k].side and now["at"][i].distance_to(now["at"][k]) < best:
					best = now["at"][i].distance_to(now["at"][k])
					mid = (now["at"][i] + now["at"][k]) * 0.5
		var some := []
		for side in 2:
			var own: Array = on.filter(func(i: int) -> bool: return world.ships[i].side == side)
			own.sort_custom(func(i: int, k: int) -> bool: return now["at"][i].distance_to(mid) < now["at"][k].distance_to(mid))
			some.append_array(own.slice(0, few))
		on = some
	p["crew"][few] = on
	return on


## The side of a base that faces the fight, as the corners of a box in the world: the nearer third of everything built on its rock.
static func base_front(base: Node3D) -> PackedVector3Array:
	var box := AABB()
	for m: MeshInstance3D in base.find_children("*", "MeshInstance3D", true, false):
		if m.name != "rock":
			var own: AABB = base.transform * ShipBody._from(base, m) * m.get_aabb()
			box = own if box.size == Vector3.ZERO else box.merge(own)
	box.size.x /= 3.0
	var out := PackedVector3Array()
	for k in 8:
		out.append(box.get_endpoint(k))
	return out


## The first view when it is of everybody: every ship from end to end, and the near side of the base, as large as the window
## allows. The camera keeps its direction but for a slow drift, and comes in as they close.
func _whole(p: Dictionary, t: float, u: float) -> Array:
	var size := cam.get_viewport().get_visible_rect().size
	var way := _whole_way(p, u)
	if not p.has("bad"): # still being chosen
		var one := _fit(p, t, u)
		return [one[0], one[0] - way * 100.0, FOV, one[0] - way * one[1]]
	# Worked out twice a second, and smooth in between.
	var n := maxi(2, ceili((p["t1"] - p["t0"]) * 2.0))
	var key := [size, margins, p["t1"], UI.still()]
	if p.get("fit_for") != key:
		p["fit_for"] = key
		p["fit"] = range(n + 1).map(func(k: int) -> Array: return _fit(p, lerpf(p["t0"], p["t1"], k / float(n)), 0.5 if UI.still() else k / float(n)))
	var x := clampf((t - p["t0"]) / maxf(p["t1"] - p["t0"], 0.1), 0.0, 1.0) * n
	var i := mini(int(x), n - 1)
	var fit: Array = p["fit"]
	var from: Vector3 = fit[i][0].cubic_interpolate(fit[i + 1][0], fit[maxi(i - 1, 0)][0], fit[mini(i + 2, n)][0], x - i)
	return [from, from - way * 100.0, FOV, from - way * lerpf(fit[i][1], fit[i + 1][1], x - i)]


## From what is looked at towards the camera.
func _whole_way(p: Dictionary, u: float) -> Vector3:
	if not p.has("across"):
		var now := _scene((p["t0"] + p["t1"]) * 0.5)
		var sides := [Vector3.ZERO, Vector3.ZERO]
		var count := [0.0, 0.0]
		for i in world.ships.size():
			if now["state"][i] < 4:
				sides[world.ships[i].side] += now["at"][i]
				count[world.ships[i].side] += 1.0
		if world.base:
			sides[1] += world.base.position
			count[1] += 1.0
		var ab := Vector3.RIGHT
		if count[0] > 0.0 and count[1] > 0.0:
			ab = sides[1] / count[1] - sides[0] / count[0]
		ab.y = 0.0
		p["across"] = (ab / 60.0 + Vector3.RIGHT * 0.4).normalized().cross(Vector3.UP).normalized()
	var tilt := maxf(p.get("tilt", 0.3), 0.14)
	return (p["across"] * cos(tilt) + Vector3.UP * sin(tilt)).rotated(Vector3.UP, lerpf(-0.05, 0.05, u) + p.get("swing", 0.0))


## [the nearest place for the camera that has everybody in the picture at `t`, how far off the middle of them is].
func _fit(p: Dictionary, t: float, u: float) -> Array:
	var w := _whole_way(p, u)
	var right := (-w).cross(Vector3.UP).normalized()
	var up := right.cross(-w).normalized()
	var size := cam.get_viewport().get_visible_rect().size
	var th := tan(deg_to_rad(FOV * 0.5))
	# The open part of the window, as slopes from the lens: clear of the panels, and a little air.
	var tx := th * size.x / maxf(size.y, 1.0)
	var lo := Vector2(tx * (-0.95 + 2.0 * margins.x / size.x), th * (-0.96 + 2.0 * maxf(margins.w, BAR) / size.y))
	var hi := Vector2(tx * (0.95 - 2.0 * margins.z / size.x), th * (0.90 - 2.0 * margins.y / size.y))
	var all := _corners(t)
	if world.base:
		if not p.has("front"):
			p["front"] = base_front(world.base)
		all = all + p["front"]
	if all.is_empty():
		return [w * 160.0, 160.0]
	# Each point says how far left, right, up and down of it the camera may be, and that grows with the distance `d` along w:
	# x - hi * (d - z) <= camera <= x - lo * (d - z). The nearest `d` is where the two limits meet.
	var least := -Vector2.INF
	var most := Vector2.INF
	var near := -INF
	var far := INF
	for q in all:
		var z := q.dot(w)
		var at := Vector2(q.dot(right), q.dot(up))
		least = least.max(at + hi * z)
		most = most.min(at + lo * z)
		near = maxf(near, z)
		far = minf(far, z)
	var d := maxf(maxf((least.x - most.x) / (hi.x - lo.x), (least.y - most.y) / (hi.y - lo.y)), near + 30.0)
	var c := (least - hi * d + most - lo * d) * 0.5
	return [right * c.x + up * c.y + w * d, d - (near + far) * 0.5]


## Two lines facing one another: everyone still in it, or the thick of it.
func _wide(p: Dictionary, t: float, u: float) -> Array:
	if p.get("opening", false):
		return _whole(p, t, u)
	var c := Vector3.ZERO
	var n := 0.0
	var sides := [Vector3.ZERO, Vector3.ZERO]
	var count := [0.0, 0.0]
	var who := []
	var room := []
	for i: int in _crew(p, t):
		var q := _calm_pos(i, t)
		who.append(q)
		room.append(_reach(i))
		c += q
		n += 1.0
		sides[world.ships[i].side] += q
		count[world.ships[i].side] += 1.0
	if world.base:
		who.append(world.base.position)
		room.append(12.0)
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
	w = w.rotated(Vector3.UP, lerpf(-0.10, 0.10, u) + p.get("swing", 0.0))
	var right := (-w).cross(Vector3.UP).normalized()
	var up := right.cross(-w).normalized()
	var th := tan(deg_to_rad(FOV * 0.5))
	# Centred on the space they take up, not on where most of them are: nobody ends up under a panel.
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for i in who.size():
		var at2 := Vector2((who[i] - c).dot(right), (who[i] - c).dot(up))
		var own: Vector2 = Vector2(1.0, 0.45) * room[i]
		lo = lo.min(at2 - own)
		hi = hi.max(at2 + own)
	c += right * (lo.x + hi.x) * 0.5 + up * (lo.y + hi.y) * 0.5
	var need := 60.0
	for i in who.size():
		var r: Vector3 = who[i] - c
		need = maxf(need, maxf((absf(r.dot(right)) + room[i]) / (th * 1.66), (absf(r.dot(up)) + room[i] * 0.45) / (th * 0.80)) + r.dot(w))
	return [c + w * minf(need, 330.0), c, FOV, c]


## Panels at the sides leave less room, and so does a window squarer than the views are made for: further back from what must be seen.
func _stand_off(v: Array) -> Vector3:
	var size := cam.get_viewport().get_visible_rect().size
	var open := (1.0 - (margins.x + margins.z) / maxf(size.x, 1.0)) * minf(1.0, size.x / maxf(size.y, 1.0) / 1.77)
	return v[3] + (v[0] - v[3]) * clampf(1.0 / maxf(open, 0.45), 1.0, 2.1)


func shot_at(t: float) -> int:
	if t >= world.seconds:
		return plan.size() - 1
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
	var fitted := false
	if mode == "director":
		var i := shot_at(t)
		if plan[i].has("end") and _last_cut >= 0 and _last_cut != i and dt > 0.0:
			_start_blend() # the result opens: glide there
		_last_cut = i
		var v := view(plan[i], t)
		at = Transform3D(Basis.IDENTITY, v[0]).looking_at(v[1], Vector3.UP)
		# Panels at the sides leave less room: stand further off, so that both ships still fit between them.
		# The first view of everybody has seen to that itself.
		fitted = plan[i]["kind"] == "wide" and plan[i].get("opening", false)
		if not fitted:
			at.origin = _stand_off(v)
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
	if view_size.y > 0.0 and not fitted:
		var tv := tan(deg_to_rad(cam.fov * 0.5))
		cam.h_offset += (margins.z - margins.x) / view_size.y * tv * reach
		cam.v_offset += (margins.y - margins.w) / view_size.y * tv * reach
