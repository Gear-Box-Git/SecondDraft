class_name WarGuide
extends RefCounted
## For an Apprentice: one line that always says what to do next, worked out from what the player can see.
## Never gives anything away: it reads the same view as the screen.


static func wanted() -> bool:
	return WarGame.difficulty == "apprentice" and Settings.get_v("play/hints")


## {text, at (Vector3 or null), base (id to open, or -1), fix (true: take me to the drawing board)}. {} when there is nothing to say.
## `{action}` in the text is drawn as the key or button.
static func next(w: Node) -> Dictionary:
	var v: Dictionary = w.view
	if not wanted() or v.is_empty() or v["status"] != "running":
		return {}
	var free: Array = v["squads"].filter(func(q: Dictionary) -> bool: return not q["locked"])
	var guns: Array = free.filter(_fights)
	var mules: Array = free.filter(func(q: Dictionary) -> bool: return q["cargo_room"] > 0.0)
	for o in v["objectives"]:
		if o["state"] == "open" and o["goal"]["k"] == "feed_guns":
			return _say("Your guns are empty, because the ammo does not touch the lift. Press here, and slide it over.", null, -1, true)
	for b in v["bases"]:
		if b["besieged"] or b["threat"] != null:
			var near := _nearest(guns.filter(func(q: Dictionary) -> bool: return q["docked"] != b["id"] and q["task"].get("base", -1) != b["id"]), b["pos"])
			if near.is_empty() or guns.any(func(q: Dictionary) -> bool: return q["docked"] == b["id"]):
				continue
			return _say("Enemy ships are close to %s. %s" % [b["name"], send(w, near, b["name"], "to defend it")], b["pos"])
	for q in free:
		if q["docked"] == null and q["task"]["k"] != "dock" and not v["bases"].is_empty():
			var low := "fuel" if q["fuel"] < 0.2 else ("ammo" if q["ammo"] < 0.12 and _fights(q) else "")
			if low != "":
				var home := _nearest(v["bases"], q["pos"])
				return _say("%s is nearly out of %s. %s" % [q["name"], low, send(w, q, home["name"], "to fill up")], q["pos"])
	for o in v["objectives"]:
		if o["state"] == "open" and o["main"]:
			var s := _job(w, o, guns, mules)
			if not s.is_empty():
				return s if s["text"] != "" else {}
	for b in v["bases"]:
		if not b["berth"].is_empty():
			return _say("%s in the berth at %s. Open the base, then Ships and squads, and send them out." % ["A new ship is waiting" if b["berth"].size() == 1 else "New ships are waiting", b["name"]], b["pos"], b["id"])
	if v["conquest"]:
		var from: Variant = guns[0]["pos"] if not guns.is_empty() else (v["bases"][0]["pos"] if not v["bases"].is_empty() else null)
		if from == null:
			return {}
		var site := _nearest(v["sites"], from)
		if not site.is_empty():
			return _take(w, site, guns, mules)
		var sig := _nearest(v["signals"], from)
		if not sig.is_empty() and not guns.is_empty():
			return _say("Nobody has looked at the signal nearby. %s" % send(w, guns[0], "it", "to look"), sig["pos"])
	return {}


static func _say(text: String, at: Variant = null, base := -1, fix := false) -> Dictionary:
	return {"text": text, "at": WarBelt.v3(at) if at is Dictionary else at, "base": base, "fix": fix}


static func _fights(q: Dictionary) -> bool:
	return q["ships"].any(func(s: Dictionary) -> bool: return s["armed"] and s["class"] != "hauler")


static func _nearest(list: Array, to: Dictionary) -> Dictionary:
	var best := {}
	var near := INF
	for x in list:
		var d := WarBelt.v3(x["pos"]).distance_to(WarBelt.v3(to))
		if d < near:
			near = d
			best = x
	return best


static func _by_id(list: Array, id: int) -> Dictionary:
	for x in list:
		if x["id"] == id:
			return x
	return {}


## "Choose Lark squad, then right-click Kiln to raid it."
static func send(w: Node, q: Dictionary, to: String, why: String) -> String:
	var pick: String = "" if w.chosen == q["id"] else "Choose %s, then " % q["name"]
	var how: String = ("point at %s and press {map_order}" if Settings.pad else "right-click %s") % to
	if pick == "":
		how = how.substr(0, 1).to_upper() + how.substr(1)
	return "%s%s %s." % [pick, how, why]


static func _busy(list: Array, task: String, key: String, id: int) -> Dictionary:
	for q in list:
		if q["task"]["k"] == task and q["task"].get(key, -1) == id:
			return q
	return {}


static func _wait(q: Dictionary, doing: String) -> Dictionary:
	return _say("%s is on its way%s. Hold {map_hold} to speed up time." % [q["name"], " " + doing if doing != "" else ""], q["pos"])


static func _build(w: Node, what: String, why: String) -> Dictionary:
	for b in w.view["bases"]:
		if b["kind"] == "depot":
			continue
		if not b["queue"].is_empty():
			return _say("%s is ready at %s in %s. Hold {map_hold} to speed up time." % [b["queue"][0]["name"], b["name"], UI.clock(b["queue"][0]["left"])], b["pos"], b["id"])
		if not b["berth"].is_empty():
			return _say("A new ship is waiting at %s. Press here, then Ships and squads, and put it in a squad." % b["name"], b["pos"], b["id"])
		return _say("%s Press here, then Build a ship, and pick a %s." % [why, what], b["pos"], b["id"])
	return {}


static func _take(w: Node, site: Dictionary, guns: Array, mules: Array) -> Dictionary:
	var id: int = site["id"]
	if site["walls"] > 0.05:
		var on := _busy(guns, "raid", "base", id)
		if not on.is_empty():
			return _wait(on, "to raid %s" % site["name"])
		if guns.is_empty():
			return _build(w, "warship", "You have no warships left.")
		var ready := guns.filter(func(q: Dictionary) -> bool: return q["fuel"] > 0.35 and q["ammo"] > 0.35 and q["ships"].all(func(s: Dictionary) -> bool: return s["condition"]["hull"] > 0.45))
		if ready.is_empty():
			return _say("Your warships are hurt or empty. Let them mend and rearm at a base before you raid %s." % site["name"], guns[0]["pos"])
		return _say("The walls of %s must come down first. %s" % [site["name"], send(w, _nearest(ready, site["pos"]), site["name"], "to raid it")], site["pos"])
	var go := _busy(mules, "capture", "base", id)
	if not go.is_empty():
		return _wait(go, "to take %s" % site["name"])
	if mules.is_empty():
		return _build(w, "hauler", "Only a hauler can take a base.")
	return _say("The walls of %s are down. %s" % [site["name"], send(w, _nearest(mules, site["pos"]), site["name"], "to take it")], site["pos"])


static func _job(w: Node, o: Dictionary, guns: Array, mules: Array) -> Dictionary:
	var v: Dictionary = w.view
	var g: Dictionary = o["goal"]
	match g["k"]:
		"capture":
			var site := _by_id(v["sites"], g["base"])
			if not site.is_empty():
				return _take(w, site, guns, mules)
			if o["at"] != null and not guns.is_empty() and _by_id(v["bases"], g["base"]).is_empty():
				return _say(send(w, guns[0], "the yellow mark", "to find the base"), o["at"])
		"destroy":
			var e := _by_id(v["enemies"], g["squad"])
			if not guns.is_empty() and not e.is_empty():
				if not _busy(guns, "attack", "squad", g["squad"]).is_empty():
					return _wait(_busy(guns, "attack", "squad", g["squad"]), "to attack")
				return _say(send(w, _nearest(guns, e["pos"]), e["name"], "to attack"), e["pos"])
			if not guns.is_empty() and o["at"] != null and guns[0]["task"]["k"] == "idle":
				return _say(send(w, guns[0], "the yellow mark", "to meet them"), o["at"])
			if guns.is_empty():
				return _build(w, "warship", "You have no warships left.")
			# Out of sight: look for them on the way to the job after this one, and nothing else until they are found.
			for next_ in v["objectives"]:
				if next_["state"] == "open" and next_["at"] != null and next_["id"] != o["id"]:
					if guns[0]["task"]["k"] != "idle":
						return _wait(guns[0], "")
					return _say("They are out of sight. %s" % send(w, guns[0], "the next yellow mark", "to look for them"), next_["at"])
			return _say("")
		"reach":
			var who := guns
			if g.get("squad") != null:
				who = v["squads"].filter(func(q: Dictionary) -> bool: return q["id"] == g["squad"] and not q["locked"])
			if not who.is_empty():
				if who[0]["task"]["k"] in ["go", "escort"]:
					return _wait(who[0], "")
				return _say(send(w, who[0], "the yellow mark", "to go there"), o["at"])
		"escort":
			var it := _by_id(v["squads"], g["squad"])
			if it.is_empty():
				return {}
			if it["locked"] or guns.any(func(q: Dictionary) -> bool: return q["id"] == it["id"]):
				if guns.is_empty() or guns.all(func(q: Dictionary) -> bool: return q["id"] == it["id"]):
					return {}
				if not _busy(guns, "escort", "squad", it["id"]).is_empty():
					return _say("%s is well guarded. Hold {map_hold} to speed up time." % it["name"], it["pos"])
				return _say(send(w, _nearest(guns, it["pos"]), it["name"], "to guard it"), it["pos"])
			if it["task"]["k"] == "idle" and o["at"] != null:
				return _say(send(w, it, "the yellow mark", "to go there"), o["at"])
		"salvage", "fetch":
			for q in mules:
				if q["task"]["k"] == "salvage" or q["task"]["k"] == "dock" and q["cargo"]["parts"].size() > 0:
					return _wait(q, "with the wrecks")
			if mules.is_empty():
				return _build(w, "hauler", "Only a hauler can bring wrecks home.")
			var wreck := _by_id(v["wrecks"], g["wreck"]) if g["k"] == "fetch" else _nearest(v["wrecks"], mules[0]["pos"])
			if not wreck.is_empty():
				return _say(send(w, mules[0], "the wreck of %s" % wreck["name"], "to bring it home"), wreck["pos"])
		"hold":
			var b := _by_id(v["bases"], g["base"])
			if not b.is_empty():
				var there := guns.filter(func(q: Dictionary) -> bool: return q["docked"] == b["id"] or WarBelt.v3(q["pos"]).distance_to(WarBelt.v3(b["pos"])) < 60.0)
				if there.is_empty() and not guns.is_empty():
					return _say(send(w, _nearest(guns, b["pos"]), b["name"], "to guard it"), b["pos"])
				return _say("Keep your warships at %s. In dock they mend and rearm between fights." % b["name"], b["pos"])
		"build":
			return _build(w, g["class"], "You need a new %s." % g["class"])
		"supply":
			var to := _by_id(v["bases"], g["base"])
			if to.is_empty():
				return {}
			for q in mules:
				if q["task"]["k"] == "haul" and q["task"]["to"] == to["id"]:
					return _wait(q, "with stock for %s" % to["name"])
			if mules.is_empty():
				return _build(w, "hauler", "Only a hauler can carry stock.")
			var q: Dictionary = mules[0]
			return _say("%s needs %s. Choose %s, open the orders list on %s with {map_order}, and pick \"Keep bringing stock\"." % [to["name"], g["item"], q["name"], to["name"]], to["pos"])
		"ambush":
			if not guns.is_empty():
				if guns[0]["task"]["k"] == "ambush":
					return _say("%s is lying in wait. Hold {map_hold} to speed up time." % guns[0]["name"], guns[0]["pos"])
				if guns[0]["task"]["k"] == "go":
					return _wait(guns[0], "")
				return _say("Choose %s, open the orders list on the yellow mark with {map_order}, and pick \"Go there and lie in wait\"." % guns[0]["name"], o["at"])
	return {}


## What pressing the line does.
static func follow(w: Node, s: Dictionary) -> void:
	if s["fix"]:
		WarTeach.fix_guns(w)
	elif s["base"] >= 0:
		w.open_base(s["base"])
	elif s["at"] != null:
		w.go_to(s["at"])
