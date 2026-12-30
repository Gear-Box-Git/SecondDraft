extends RefCounted
## Hulls are drawn lower than the rules have them (`Models.RISE`). Checks that everything which has to meet on a hull still
## does: mounts, rooms, holes, and where shots land. Part of tools/smoke.sh; SMOKE=hulls runs it alone.

const NEAR := 0.02


func run(s: Node) -> void:
	for id: String in Core.hulls:
		_model(s, id)
	await App.go("designer", {"hull": "cruiser_bastion"})
	var v: ShipView = App.screen.view
	for id: String in v.mounts:
		s.ok(v.mounts[id]["node"].position.distance_to(_place(v.shell, "mount_" + id)) < NEAR, "the drawing board's ring %s is on its socket" % id)
	await _battle(s)
	await _holes(s)


static func _place(top: Node3D, name: String) -> Vector3:
	var n := top.find_child(name, true, false) as Node3D
	return ShipBody._from(top, n).origin if n else Vector3.INF


## The model's sockets are where parts are hung, and it stays inside the box the rules steer ships round.
func _model(s: Node, id: String) -> void:
	var h := Core.hull(id)
	var lo := Vector3(h["body"]["low"][0], h["body"]["low"][1], h["body"]["low"][2]) - Vector3.ONE * 0.2
	var hi := Vector3(h["body"]["high"][0], h["body"]["high"][1], h["body"]["high"][2]) + Vector3.ONE * 0.2
	for low in [false, true]:
		var n := Models.hull(id, low)
		var off := 0.0
		for m in h["mounts"]:
			off = maxf(off, _place(n, "mount_" + m["id"]).distance_to(Models.drawn(Vector3(m["pos"][0], m["pos"][1], m["pos"][2]))))
		s.ok(off < NEAR, "%s%s has its sockets where parts go (%.2f off)" % [id, " far off" if low else "", off])
		s.ok(AABB(lo, hi - lo).encloses(Models.mesh_box(n)), "%s%s stays in the room it flies in: %s" % [id, " far off" if low else "", Models.mesh_box(n)])
		n.free()


func _battle(s: Node) -> void:
	var sides := []
	for q in 2:
		sides.append({"faction": ["halyard", "ember"][q], "name": "", "ships": [
			{"id": q * 10 + 1, "name": "A%d" % q, "design": Core.draft("cruiser_bastion", "gunline", [], 3)}, {"id": q * 10 + 2, "name": "B%d" % q, "design": Core.draft("destroyer_lark", "gunline", [], 3)}]})
	var b := await Core.run_battle({"rules": Core.version["rules"], "seed": 3, "env": "clear", "sides": sides})
	s.ok(b != null, "a battle to look at: " + Core.error)
	if b == null: return
	await App.go("battle", {"setup": Core.info(b)["setup"], "battle": b, "purpose": "skirmish"})
	var w: BattleWorld = App.screen.world
	# Shots land at the height of the deck that the record says they struck, on the near side of the plating.
	var h := b.heard(0.0, w.seconds + 1.0)
	var high := 0.0
	var side := 0.0
	var seen := 0
	for e: Dictionary in w.info["events"]:
		if e["what"]["k"] != "breach":
			continue
		var at := Models.drawn(Vector3(e["what"]["at"]["x"], e["what"]["at"]["y"], e["what"]["at"]["z"]))
		var best := INF
		var off := Vector3.ZERO
		for i in range(0, h.size(), 12):
			if h[i] == 1.0 and h[i + 3] == 3.0 and int(h[i + 5]) == e["ship"] and absf(h[i + 11] - e["t"]) < 0.06:
				var o := b.poses(h[i + 11])
				var k: int = e["ship"] * 12
				var pose := Transform3D(Vector3(o[k], o[k + 4], o[k + 8]), Vector3(o[k + 1], o[k + 5], o[k + 9]), Vector3(o[k + 2], o[k + 6], o[k + 10]), Vector3(o[k + 3], o[k + 7], o[k + 11]))
				var p := pose.affine_inverse() * Vector3(h[i + 6], h[i + 7], h[i + 8]) / BattleWorld.SCALE - at
				if p.length() < best:
					best = p.length()
					off = p
		if best < INF:
			seen += 1
			high += absf(off.y)
			side += Vector2(off.x, off.z).length()
	high /= maxi(1, seen)
	side /= maxi(1, seen)
	s.ok(seen > 10, "holes to look at: %d" % seen)
	s.ok(high < 0.5 * Core.deck_height * Models.RISE, "shots land on the deck they struck: %.2f off in height, %.2f along, of %d" % [high, side, seen])
	if OS.get_environment("LOUD") != "":
		print("%d holes, %.2f off in height, %.2f along" % [seen, high, side])
	# Rooms, seen through holes, are where flames and call-outs look for them, and between their own decks.
	for x in w.ships:
		if x._inside.is_empty():
			x._build_inside()
		for i in x._rooms.size():
			var room := x._rooms[i]
			var foot := x.to_local(room.global_position)
			var deck: int = x.design["inside"][i]["deck"]
			var n: int = Core.hull(x.hull_id)["decks"].size()
			s.ok(absf(foot.y - (deck - n / 2.0) * Core.deck_height * Models.RISE) < NEAR, "%s: room %d stands on deck %d" % [x.ship_name, i, deck])
			s.ok(room.to_global(Vector3(0, 0.8, 0)).distance_to(x.room_world(i)) < NEAR * 3.0, "%s: room %d is where the notes point" % [x.ship_name, i])
		var hull := Models.hull(x.hull_id)
		for m in x._mounts.size():
			s.ok(x.mount_place(m).distance_to(_place(hull, "mount_" + x._mounts[m]["id"])) < NEAR, "%s: part %d is on its socket" % [x.ship_name, m])
		hull.free()


## Holes open in the plating that is seen, on every hull, and near the place where the record says the hit was.
## HOLES=<file> also writes them down, with the hulls, for measuring by other means.
func _holes(s: Node) -> void:
	var out := {}
	for id: String in Core.hulls:
		var n := 0
		var lost := 0
		var far := 0.0
		var deep := 0.0
		var rows := []
		var shut := [0, 0]
		for k in 4:
			var sides := []
			for q in 2:
				var foe := "cruiser_halberd" if Core.hull(id)["class"] in ["cruiser", "carrier"] else "destroyer_lark"
				var ships := []
				for j in 2:
					var d: Variant = Core.draft(id, ["gunline", "balanced", "lancer", "brawler"][k], [], k * 7 + j) if q == k % 2 else Core.draft(foe, ["gunline", "missileer"][j], [], k + j)
					ships.append({"id": q * 10 + j, "name": "S%d%d" % [q, j], "design": d})
				sides.append({"faction": ["halyard", "ember"][q], "name": "", "ships": ships})
			var b := await Core.run_battle({"rules": Core.version["rules"], "seed": 11 + k, "env": "clear", "sides": sides})
			s.ok(b != null, "a battle for the holes of %s: %s" % [id, Core.error])
			if b == null: continue
			var info := Core.info(b)
			for i in info["ships"].size():
				var at: Array = info["ships"][i]
				var ship: Dictionary = info["setup"]["sides"][at[0]]["ships"][at[1]]
				if ship["design"]["hull"] != id:
					continue
				var body := ShipBody.new()
				App.add_child(body)
				body.setup(i, at[0], ship, at[0] == 1, 1.0, info["events"])
				for h: Dictionary in body._breaches:
					var r := ShipBody._hole_size(h["r"])
					var was: Vector3 = h["at"] - h["dir"] * 0.7
					var off := _depth(ShipBody.skin(id), h["hole"])
					n += 1
					lost += int(off > r)
					deep = maxf(deep, off / r)
					far += was.distance_to(h["hole"]) / r
					for v in 2:
						shut[v] += int(_opened(ShipBody.skin(id), [was, h["hole"]][v], h["dir"], r) < 0.1)
					rows.append([was.x, was.y, was.z, h["hole"].x, h["hole"].y, h["hole"].z, r, h["at"].x, h["at"].y, h["at"].z])
				body.free()
		s.ok(n > 5 and lost == 0, "%s: %d of %d holes too deep to see, the worst %.2f of its size down" % [id, lost, n, deep])
		s.ok(shut[1] <= shut[0], "%s: %d holes hardly open the plating as the shot saw it, %d where the record has them" % [id, shut[1], shut[0]])
		if OS.get_environment("LOUD") != "":
			print("%s: %d holes, %d too deep, worst %.2f, moved %.2f of their size, %d hardly open (%d unmoved)" % [id, n, lost, deep, far / maxi(1, n), shut[1], shut[0]])
		if OS.has_environment("HOLES"):
			var mesh := func(low: bool) -> Array:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var top := Models.hull(id, low)
				ShipBody._append(st, top, top, Transform3D.IDENTITY)
				top.free()
				return Array(st.commit().generate_triangle_mesh().get_faces()).map(func(v: Vector3) -> Array: return [v.x, v.y, v.z])
			out[id] = {"holes": rows, "low": mesh.call(true), "full": mesh.call(false)}
	if OS.has_environment("HOLES"):
		FileAccess.open(OS.get_environment("HOLES"), FileAccess.WRITE).store_string(JSON.stringify(out))


## About how far a place is from the plating: rays both ways in many directions.
static func _depth(hull: TriangleMesh, at: Vector3) -> float:
	var best := INF
	for k in 200:
		var y := 1.0 - (k + 0.5) / 100.0
		var u := Vector3(cos(k * 2.39996) * sqrt(1.0 - y * y), y, sin(k * 2.39996) * sqrt(1.0 - y * y))
		var hit := hull.intersect_ray(at, u)
		if not hit.is_empty():
			best = minf(best, at.distance_to(hit["position"]))
	return best


## How much of the plating behind a disc the size of the hole is cut away, looking along the shot. The rule is hull.gdshader's,
## without its ragged edge.
static func _opened(hull: TriangleMesh, at: Vector3, dir: Vector3, r: float) -> float:
	var ax := (Vector3(0, at.y, at.z) + Vector3(1e-3, 1e-3, 0)).normalized()
	var way := dir.normalized()
	var a := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := way.cross(a)
	var met := 0
	var cut := 0
	for k in 40:
		var p := at + (a * cos(k * 2.39996) + b * sin(k * 2.39996)) * r * sqrt((k + 0.5) / 40.0)
		var hit := hull.intersect_ray(p - way * 40.0, way)
		if hit.is_empty():
			continue
		met += 1
		var o: Vector3 = hit["position"] - at
		var along := o.dot(ax)
		cut += int(maxf((o - ax * along).length() / r, absf(along) / (r * 1.6 + 0.8)) < 0.85)
	return float(cut) / maxi(1, met)
