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
