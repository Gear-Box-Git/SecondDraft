extends RefCounted
## What the automatic camera really shows, in figures. Walks through a battle as it would be watched and asks at each half second:
## are both sides in the picture, are the hulls seen along their length or from behind, how large are they, does a raid show its bombs.


## Averages over a battle, 0..1 unless said. `both`: ships of both sides (or the base) in the picture. `length`: how much of the
## large hulls' length faces the lens. `astern`: share of the time that the largest ship shows its engines. `big`: width of the
## largest ship, as a share of the picture. `bombs`: share of the bombs that hit the base and are seen to.
static func measure(b: Screen, from := 0.0, to := 1e9) -> Dictionary:
	var d: Director = b.director
	var w: BattleWorld = b.world
	var size: Vector2 = d.cam.get_viewport().get_visible_rect().size
	var n := 0
	var sum := {"both": 0.0, "length": 0.0, "astern": 0.0, "big": 0.0}
	var t := from + 0.25
	while t < minf(to, w.seconds):
		d.place(t, 0.0)
		var poses := w.battle.poses(t)
		var rows := w.battle.ships_at(t)
		var eye := d.cam.global_position
		var sides := [false, false]
		var most := 0.0
		var seen := []
		for i in w.ships.size():
			if rows[i * SdBattle.SHIP + 14] == 4.0: # gone
				continue
			var at := Vector3(poses[i * 12 + 3], poses[i * 12 + 7], poses[i * 12 + 11])
			var ahead := Vector3(poses[i * 12], poses[i * 12 + 4], poses[i * 12 + 8])
			if not _within(d.cam, at, size):
				continue
			sides[w.ships[i].side] = true
			var look := (at - eye).normalized()
			var wide := _width(d.cam, at, ahead * w.ships[i].reach, size)
			most = maxf(most, wide)
			seen.append([wide, ahead.cross(look).length(), ahead.dot(look), w.ships[i].reach / eye.distance_to(at)])
		if w.base and _within(d.cam, w.base.position, size):
			sides[1] = true
		seen.sort_custom(func(x: Array, y: Array) -> bool: return x[3] > y[3])
		if sides[0] and sides[1]: sum["both"] += 1.0
		sum["big"] += most
		if not seen.is_empty():
			var a := 0.0
			var k := 0.0
			for x: Array in seen.slice(0, 4):
				a += x[1] * x[3]
				k += x[3]
			sum["length"] += a / k
			if seen[0][2] > 0.72: sum["astern"] += 1.0
		n += 1
		t += 0.5
	for k: String in sum:
		sum[k] = snappedf(sum[k] / maxi(1, n), 0.01)
	if w.base:
		var all := 0
		var shown := 0
		var h := w.battle.heard(from, minf(to, w.seconds))
		for i in range(0, h.size(), 12):
			if h[i] == 1.0 and h[i + 1] in [5.0, 6.0] and h[i + 5] == 254.0:
				all += 1
				d.place(h[i + 11], 0.0)
				if _within(d.cam, Vector3(h[i + 6], h[i + 7], h[i + 8]), size): shown += 1
		sum["bombs"] = snappedf(float(shown) / maxi(1, all), 0.01)
		sum["fell"] = all
	return sum


static func _within(cam: Camera3D, at: Vector3, size: Vector2) -> bool:
	return not cam.is_position_behind(at) and Rect2(Vector2.ZERO, size).grow(-0.02 * size.x).has_point(cam.unproject_position(at))


static func _width(cam: Camera3D, at: Vector3, half: Vector3, size: Vector2) -> float:
	if cam.is_position_behind(at + half) or cam.is_position_behind(at - half):
		return 1.0
	return minf(1.0, cam.unproject_position(at + half).distance_to(cam.unproject_position(at - half)) / size.x)


## Clouds, flashes and flames within reach of a place.
static func puffs_at(b: Screen, t: float, at: Vector3) -> int:
	var p: PackedFloat32Array = b.battle.puffs(t, 1200)
	var n := 0
	for i in range(0, p.size(), 20):
		if p[i] > 0.0 and Vector3(p[i + 3], p[i + 7], p[i + 11]).distance_to(at) < 14.0:
			n += 1
	return n


## Ships that spoil the view now: large and cut by the edge of the open part, or large with their engines towards us.
static func crowders(b: Screen) -> Array:
	var cam: Camera3D = b.director.cam
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var out := []
	for x: ShipBody in b.world.ships:
		if not x.visible or cam.is_position_behind(x.position):
			continue
		var k := _width(cam, x.position, x.basis.x.normalized() * x.reach, size)
		var q := cam.unproject_position(x.position) / size
		if k < 0.25 or q.x + k * 0.5 < 0.0 or q.x - k * 0.5 > 1.0 or q.y < -0.2 or q.y > 1.2:
			continue
		var ahead := x.basis.x.normalized().dot((x.position - cam.global_position).normalized())
		if q.x - k * 0.5 < -0.02 or q.x + k * 0.5 > 1.02 or q.y < 0.0 or q.y > 1.0 or ahead > 0.75:
			out.append("%s at %s, %.2f wide, ahead %.1f" % [x.ship_name, q, k, ahead])
	return out


## Ships that are partly in the picture and partly out of it, by the box round each hull.
static func cut(b: Screen) -> Array:
	var cam: Camera3D = b.director.cam
	var view := Rect2(Vector2.ZERO, cam.get_viewport().get_visible_rect().size)
	var out := []
	for x: ShipBody in b.world.ships:
		if not x.visible or cam.is_position_behind(x.position):
			continue
		var r := Rect2(cam.unproject_position(x.position), Vector2.ZERO)
		for i in 8:
			var corner := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			var p := x.position + x.basis.orthonormalized() * (corner * x.half * x.scale_k)
			if cam.is_position_behind(p):
				r = Rect2(-view.size, view.size * 3.0)
				break
			r = r.expand(cam.unproject_position(p))
		if view.intersects(r) and not view.encloses(r):
			out.append("%s: %s" % [x.ship_name, r])
	return out


## How wide ships are in the picture, as shares of its width: [how many are whole in it, the smallest, the average].
static func sizes(b: Screen) -> Array:
	var cam: Camera3D = b.director.cam
	var size: Vector2 = cam.get_viewport().get_visible_rect().size
	var least := 1.0
	var sum := 0.0
	var n := 0
	for x: ShipBody in b.world.ships:
		if x.visible and _within(cam, x.position, size):
			var k := _width(cam, x.position, x.basis.x.normalized() * x.reach, size)
			least = minf(least, k)
			sum += k
			n += 1
	return [n, snappedf(least, 0.001), snappedf(sum / maxi(1, n), 0.001)]


## How many corners of the base's near side are out of the picture. See Director.base_front.
static func base_out(b: Screen) -> int:
	if not b.world.base: return 0
	var cam: Camera3D = b.director.cam
	var view := Rect2(Vector2.ZERO, cam.get_viewport().get_visible_rect().size)
	var n := 0
	for q in Director.base_front(b.world.base):
		n += int(cam.is_position_behind(q) or not view.has_point(cam.unproject_position(q)))
	return n


## Ships whose middle lies under a panel: in the picture, but not to be seen.
static func covered(b: Screen) -> Array:
	var cam: Camera3D = b.director.cam
	var out := []
	for x: ShipBody in b.world.ships:
		if x.visible and not cam.is_position_behind(x.position):
			var at := cam.unproject_position(x.position)
			for r: Rect2 in b.hud.covered():
				if r.has_point(at):
					out.append(x.ship_name)
					break
	return out
