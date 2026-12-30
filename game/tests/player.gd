extends RefCounted
## Somebody who knows how to play. It reads the map screen's own `view` and acts through the screen's `command` and `give`,
## which is what the buttons and the right mouse button call. It has no other way to look or act.

const LINE := ["cruiser", "destroyer", "corvette"]
const WORTH := {"corvette": 500.0, "bomber": 700.0, "destroyer": 2000.0, "cruiser": 3700.0, "carrier": 4000.0, "hauler": 90.0}
const SIEGE := {"bomber": 1500.0, "destroyer": 900.0, "cruiser": 2200.0, "carrier": 1500.0, "corvette": 300.0}
const ROOM := {"scrap": 0.4, "fuel": 0.6, "ammo": 0.2}

var w: Node
var v := {}
## Which answer to give when the story asks: the first or the second.
var answer := 0
var log_on := false
var refused := {}
## Since when each squad has been in a dock, and when the last drone went out.
var _docked := {}
var _drone := -99.0
var _looked := {}
var _minute := -1
var _busy := {}
var _seen_ambush := -999.0


static func at(p: Dictionary) -> Vector3:
	return Vector3(p["x"], 0, p["z"])


static func spot(p: Vector3) -> Dictionary:
	return {"x": p.x, "y": 0.0, "z": p.z}


static func by_near(list: Array, p: Vector3) -> Array:
	var l := list.duplicate()
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at(a["pos"]).distance_to(p) < at(b["pos"]).distance_to(p))
	return l


static func danger(e: Dictionary) -> float:
	if e["ships"].is_empty():
		return e["count"] * 900.0
	var n := 0.0
	for s in e["ships"]:
		n += WORTH.get(s["class"], 900.0) * {"fresh": 1.0, "marked": 0.7}.get(s["state"], 0.35)
	return n


static func siege(q: Dictionary) -> float:
	var n := 0.0
	for s in q["ships"]:
		n += SIEGE.get(s["class"], 0.0) * (0.4 + 0.6 * s["condition"]["ammo"]) * (1.0 - s["wear"] * 0.7)
	return n


static func wear(q: Dictionary) -> float:
	return q["ships"].reduce(func(n: float, s: Dictionary) -> float: return n + s["wear"], 0.0) / q["ships"].size()


static func is_war(q: Dictionary) -> bool:
	return q["ships"].any(func(s: Dictionary) -> bool: return s["class"] != "hauler")


func say(what: String) -> void:
	if log_on:
		print("       %s %s" % [UI.clock(v["t"]), what])


func tell(q: Dictionary, task: Dictionary) -> bool:
	if _same(q["task"], task) or task["k"] == "dock" and q["docked"] == task["base"]:
		return true
	var ok: bool = w.command({"c": "task", "squad": q["id"], "task": task}, true)
	if ok:
		say("%s: %s" % [q["name"], task])
	else:
		refused[Core.error] = true
	return ok


static func _same(a: Dictionary, b: Dictionary) -> bool:
	if a["k"] != b["k"]:
		return false
	match a["k"]:
		"go": return at(a["path"][-1]).distance_to(at(b["path"][-1])) < 6.0
		"raid", "dock", "capture": return a["base"] == b["base"]
		"attack", "escort": return a["squad"] == b["squad"]
		"salvage": return a["wreck"] == b["wreck"]
		"haul": return a["from"] == b["from"] and a["to"] == b["to"]
	return true


func jobs(k: String) -> Array:
	return v["objectives"].filter(func(o: Dictionary) -> bool: return o["state"] == "open" and o["goal"]["k"] == k)


func base_of(id: int) -> Dictionary:
	return w.own_base(id)


func site(id: int) -> Dictionary:
	for s in v["sites"]:
		if s["id"] == id:
			return s
	return {}


func think(war: Node) -> void:
	w = war
	v = w.view
	if v["squads"].is_empty() and v["bases"].is_empty():
		return
	if log_on and int(v["t"] / 60.0) != _minute:
		_minute = int(v["t"] / 60.0)
		say("== " + ", ".join(v["bases"].map(func(b: Dictionary) -> String: return "%s f%d a%d s%d b%d q%d" % [b["name"], b["stock"]["fuel"], b["stock"]["ammo"], b["stock"]["scrap"], b["berth"].size(), b["queue"].size()]) + v["squads"].map(func(q: Dictionary) -> String: return "%s(%d) %s f%.1f a%.1f w%.1f %s" % [q["name"], q["ships"].size(), q["task"]["k"], q["fuel"], q["ammo"], wear(q), q["docked"]])))
	if _feed_guns():
		return
	_yards()
	v = w.view
	_muster()
	v = w.view
	_haulers()
	v = w.view
	_warships()
	_drones()


# ---- the drawing board ----

## The first lesson, done with the calls the drawing board makes: slide the store that is not fed until it is.
func _feed_guns() -> bool:
	if jobs("feed_guns").is_empty():
		return false
	for q in v["squads"]:
		if q["docked"] == null or q["locked"]:
			continue
		for s in q["ships"]:
			var d: Dictionary = w.belt._designs[s["design"]].duplicate(true)
			var fed: Array = Core.check(d)["fed"]
			for i in d["inside"].size():
				var p: Dictionary = d["inside"][i]
				if Core.part(p["part"])["kind"] != "ammo" or i in fed:
					continue
				var free := Core.places(d, p["part"], p["deck"], p["rot"], i)
				var spots := free.keys().filter(func(c: Vector2i) -> bool: return free[c] == "")
				spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - Vector2i(p["x"], p["z"])).length_squared() < (b - Vector2i(p["x"], p["z"])).length_squared())
				for c: Vector2i in spots:
					p["x"] = c.x
					p["z"] = c.y
					if i in Core.check(d)["fed"]:
						return w.command({"c": "refit", "base": q["docked"], "ship": s["id"], "design": d}, true)
	return true


## What this class is drawn as, best first: the yard's own drawings, and hulls filled in by the drawing board's auto-fill.
func _drawings(cls: String) -> Array:
	var known: Array = v["unlocked"]
	var out := []
	var auto := func(hull: String, style: String) -> void:
		var h := Core.hull(hull)
		if h["unlock"] == null or h["unlock"] in known:
			var d: Variant = Core.autofill(Core.new_design("%s %s" % [h["name"], style.capitalize()], hull), style, known)
			if d != null:
				out.append(d)
	var ready := func(id: String) -> void:
		for x in Core.stock_designs():
			if x["id"] == id and (x["unlock"] == null or x["unlock"] in known):
				out.append(x["design"])
	match cls:
		"hauler": ready.call("mule_pack")
		"bomber":
			auto.call("bomber_kestrel", "bomber")
			ready.call("anvil_plated")
			ready.call("anvil_drop")
		"cruiser":
			auto.call("cruiser_halberd", "bulwark")
			ready.call("bastion_town")
		"destroyer":
			for st in (["bulwark", "gunline", "balanced"] if int(v["t"] / 90.0) % 2 == 0 else ["gunline", "bulwark", "balanced"]):
				auto.call("destroyer_shrike", st)
				auto.call("destroyer_lark", st)
			ready.call("lark_gunline")
			ready.call("lark_standard")
		"corvette":
			ready.call("wren_racks")
			ready.call("wren_picket")
	return out


func _build(b: Dictionary, cls: String) -> bool:
	for d in _drawings(cls):
		var q := Core.war_quote(0, b["id"], d)
		if not q.is_empty() and q["problem"] == "" and w.command({"c": "build", "base": b["id"], "design": d, "name": ""}, true):
			say("%s builds %s" % [b["name"], d["name"]])
			return true
	return false


func _yards() -> void:
	var ships := []
	for q in v["squads"]:
		if not q["locked"]:
			ships.append_array(q["ships"].map(func(s: Dictionary) -> String: return s["class"]))
	for b in v["bases"]:
		ships.append_array(b["berth"].map(func(s: Dictionary) -> String: return s["class"]))
		ships.append_array(b["queue"].filter(func(x: Dictionary) -> bool: return x["refit"] == null).map(func(x: Dictionary) -> String: return x["class"]))
	var line := ships.filter(func(c: String) -> bool: return c in LINE).size()
	var siege_on: bool = not jobs("capture").is_empty() or v["conquest"]
	var want_mules := 1
	if v["bases"].size() > 1 or not jobs("salvage").is_empty() or not jobs("supply").is_empty() or v["wrecks"].size() > 3:
		want_mules = 2
	for b in v["bases"]:
		# Spare parts nobody will miss go into the furnace, as the stock sheet offers.
		for p in b["stock"]["parts"]:
			var n: int = b["stock"]["parts"][p]
			var keep := 0 if b["kind"] == "depot" else (3 if Core.part(p).get("scrap", 0) >= 40 else 6)
			if n > keep and not p.begins_with("computer_l"):
				w.command({"c": "melt", "base": b["id"], "part": p, "n": n - keep}, true)
		if b["kind"] == "depot" or b["queue"].size() > 0 or b["berth"].size() > 6 or v["t"] < 3:
			continue
		var wish: Variant = null
		for o in jobs("build"):
			wish = o["goal"]["class"]
		if ships.count("hauler") == 0:
			wish = "hauler"
		elif wish == null and ships.count("hauler") < want_mules and line >= 2:
			wish = "hauler"
		elif wish == null and siege_on and ships.count("bomber") < 3 and line >= 3:
			wish = "bomber"
		elif wish == null and line < 17:
			wish = "cruiser" if b["kind"] in ["yard", "foundry"] and line >= 5 and b["stock"]["scrap"] > 3300 else ("corvette" if b["kind"] == "lifeboat" or line == 0 and b["stock"]["scrap"] < 1100 else "destroyer")
		if wish != null and _build(b, wish):
			ships.append(wish)
			line += int(wish in LINE)


func _muster() -> void:
	for b in v["bases"]:
		var busy: Array = b["queue"].filter(func(x: Dictionary) -> bool: return x["refit"] != null).map(func(x: Dictionary) -> int: return x["refit"])
		var here: Array = v["squads"].filter(func(q: Dictionary) -> bool: return q["docked"] == b["id"] and not q["locked"] and not q["ships"].any(func(s: Dictionary) -> bool: return s["id"] in busy))
		var berth: Array = b["berth"].filter(func(s: Dictionary) -> bool: return s["id"] not in busy)
		for war_ships: bool in [true, false]:
			var ids: Array = berth.filter(func(s: Dictionary) -> bool: return (s["class"] != "hauler") == war_ships).map(func(s: Dictionary) -> int: return s["id"])
			if ids.is_empty():
				continue
			var most := 6 if war_ships else 2
			var into: Array = here.filter(func(q: Dictionary) -> bool: return is_war(q) == war_ships and q["ships"].size() < most)
			into.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["ships"].size() > y["ships"].size())
			var free: int = v["squads"].filter(func(q: Dictionary) -> bool: return not q["locked"] and is_war(q) == war_ships).size()
			if not into.is_empty():
				w.command({"c": "form_squad", "base": b["id"], "ships": ids.slice(0, most - into[0]["ships"].size()), "name": "", "into": into[0]["id"]}, true)
			elif free < 4 - int(not war_ships) and (not war_ships or v["squads"].filter(func(q: Dictionary) -> bool: return not q["locked"]).size() < 4): # five in all; one is kept for a hauler
				w.command({"c": "form_squad", "base": b["id"], "ships": ids.slice(0, most), "name": "", "into": null}, true)
			else:
				continue
			return
		# One whole squad is worth more than two halves.
		var war: Array = here.filter(is_war)
		if war.size() > 1:
			war.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["ships"].size() > y["ships"].size())
			if war[0]["ships"].size() + war[-1]["ships"].size() <= 6:
				w.command({"c": "form_squad", "base": b["id"], "ships": war[-1]["ships"].map(func(s: Dictionary) -> int: return s["id"]), "name": "", "into": war[0]["id"]}, true)
				return


# ---- haulers ----

func _safe(p: Vector3, reach := 70.0) -> bool:
	var foes := 0.0
	for e in v["enemies"]:
		if e["age"] < 50.0 and danger(e) > 100.0 and at(e["pos"]).distance_to(p) < reach:
			foes += danger(e)
	if foes == 0.0:
		return true
	var ours := 0.0
	for q in v["squads"]:
		if is_war(q) and at(q["pos"]).distance_to(p) < 45.0:
			ours += q["worth"]
	return ours > foes


func _haulers() -> void:
	var taken := []
	for q in v["squads"]:
		if q["task"]["k"] == "salvage":
			taken.append(q["task"]["wreck"])
	var brought := {}
	for q in v["squads"]:
		if q["locked"] or is_war(q):
			continue
		var p := at(q["pos"])
		var home := by_near(v["bases"], p)
		if not _safe(p, 48.0) and q["docked"] == null and not home.is_empty() and q["task"]["k"] != "capture":
			tell(q, {"k": "dock", "base": home[0]["id"]})
			continue
		if q["docked"] != null and (q["fuel"] < 0.6 and base_of(q["docked"])["stock"]["fuel"] > 20.0 or wear(q) > 0.4):
			continue
		var open: Array = by_near(v["sites"].filter(func(x: Dictionary) -> bool: return x["owner"] != 0 and x["kind"] != "lifeboat" and x["walls"] <= 0.05 and x["guards"] == 0 and _safe(at(x["pos"]), 55.0)), p)
		if not open.is_empty() and "c%d" % open[0]["id"] not in taken:
			taken.append("c%d" % open[0]["id"])
			tell(q, {"k": "capture", "base": open[0]["id"]})
			continue
		if q["task"]["k"] in ["salvage", "haul", "capture"] or q["task"]["k"] == "dock" and q["docked"] == null:
			continue
		if _supply(q, brought):
			continue
		var wrecks: Array = by_near(v["wrecks"].filter(func(x: Dictionary) -> bool: return x["id"] not in taken and x["worth"] > 20 and _safe(at(x["pos"])) and not home.is_empty()), p)
		for o in jobs("fetch"):
			wrecks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["id"] == o["goal"]["wreck"] and b["id"] != o["goal"]["wreck"])
		wrecks = wrecks.filter(func(x: Dictionary) -> bool: return at(x["pos"]).distance_to(p) < (400.0 if not jobs("salvage").is_empty() else 260.0))
		if not wrecks.is_empty():
			taken.append(wrecks[0]["id"])
			tell(q, {"k": "salvage", "wreck": wrecks[0]["id"]})
			continue
		# Scrap in a depot builds nothing.
		var idle: Array = v["bases"].filter(func(b: Dictionary) -> bool: return b["kind"] == "depot" and b["stock"]["scrap"] > 700)
		var poor: Array = by_near(v["bases"].filter(func(b: Dictionary) -> bool: return b["kind"] != "depot"), p)
		if not idle.is_empty() and not poor.is_empty():
			tell(q, {"k": "haul", "from": idle[0]["id"], "to": poor[0]["id"], "repeat": false})
		elif q["docked"] == null and not home.is_empty() and q["task"]["k"] == "idle":
			tell(q, {"k": "dock", "base": home[0]["id"]})


## Fills the hold by hand, as the stock sheet does, and takes it where the job wants it.
func _supply(q: Dictionary, brought: Dictionary) -> bool:
	for o in jobs("supply"):
		var g: Dictionary = o["goal"]
		var to: Dictionary = base_of(g["base"])
		if to.is_empty():
			continue
		var on_way := 0.0
		for x in v["squads"]:
			if x["task"]["k"] == "dock" and x["task"]["base"] == g["base"]:
				on_way += x["cargo"].get(g["item"], 0.0)
		if to["stock"][g["item"]] + on_way + brought.get(o["id"], 0.0) >= g["amount"]:
			continue
		var from: Array = v["bases"].filter(func(b: Dictionary) -> bool: return b["id"] != g["base"] and b["stock"][g["item"]] > 250 and not jobs("supply").any(func(x: Dictionary) -> bool: return x["goal"]["base"] == b["id"] and x["goal"]["item"] == g["item"]))
		if from.is_empty():
			continue
		var p := at(q["pos"])
		from.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at(a["pos"]).distance_to(p) + at(a["pos"]).distance_to(at(to["pos"])) - minf(a["stock"][g["item"]], 1500.0) * 0.1 < at(b["pos"]).distance_to(p) + at(b["pos"]).distance_to(at(to["pos"])) - minf(b["stock"][g["item"]], 1500.0) * 0.1)
		if q["docked"] != from[0]["id"]:
			tell(q, {"k": "dock", "base": from[0]["id"]})
			return true
		var load := {"scrap": 0.0, "fuel": 0.0, "ammo": 0.0, "parts": {}}
		load[g["item"]] = minf(from[0]["stock"][g["item"]] - 150.0, floorf(q["cargo_room"] / ROOM[g["item"]]))
		brought[o["id"]] = brought.get(o["id"], 0.0) + load[g["item"]]
		w.command({"c": "load", "squad": q["id"], "stock": load}, true)
		tell(q, {"k": "dock", "base": g["base"]})
		return true
	return false


# ---- warships ----

func _warships() -> void:
	var free := []
	for q in v["squads"]:
		if q["locked"] or not is_war(q):
			continue
		var p := at(q["pos"])
		var home := by_near(v["bases"], p)
		var tired: bool = wear(q) > 0.35 or q["ammo"] < 0.35
		if not home.is_empty():
			var far := p.distance_to(at(home[0]["pos"]))
			tired = tired or q["range"] < far * 1.15 + 25.0 or _busy.get(q["id"], "") == "home"
		if q["docked"] != null:
			_busy.erase(q["id"])
			if not _docked.has(q["id"]):
				_docked[q["id"]] = v["t"]
			var fit: bool = q["fuel"] > 0.9 and q["ammo"] > 0.85 and wear(q) < 0.08
			if fit or v["t"] - _docked[q["id"]] > 120.0:
				free.append(q)
			elif not _alarm(q):
				continue
			else:
				free.append(q)
			continue
		_docked.erase(q["id"])
		if tired and not home.is_empty() and jobs("reach").filter(func(o: Dictionary) -> bool: return o["main"] and o["goal"]["squad"] == q["id"]).is_empty():
			# The nearest base with something in its tanks.
			var full: Array = home.filter(func(b: Dictionary) -> bool: return b["stock"]["fuel"] > 120 and b["stock"]["ammo"] > 250)
			var to: Dictionary = (full if not full.is_empty() else home)[0]
			if tell(q, {"k": "dock", "base": to["id"]}) and _busy.get(q["id"], "") != "home":
				_busy[q["id"]] = "home"
				say("  %s turns for %s: range %d of %d, ammo %.2f, wear %.2f" % [q["name"], to["name"], q["range"], p.distance_to(at(to["pos"])), q["ammo"], wear(q)])
			continue
		_busy.erase(q["id"])
		free.append(q)
	free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["worth"] > b["worth"])
	_meet(free)
	# What will not wait comes first, if somebody can be spared for it.
	for o in v["objectives"]:
		if o["state"] == "open" and not o["main"] and o["goal"]["k"] in ["destroy", "fetch"] and free.size() > 1:
			_pursue(o, free)
	for o in v["objectives"]:
		if o["state"] == "open" and o["main"]:
			_pursue(o, free)
	for o in v["objectives"]:
		if o["state"] == "open" and not o["main"]:
			_pursue(o, free)
	if v["conquest"]:
		_conquer(free)
	_guard_haulers(free)
	for q in free:
		var prey: Array = by_near(v["enemies"].filter(func(e: Dictionary) -> bool: return e["now"] and danger(e) > 100 and not _berthed(e) and at(e["pos"]).distance_to(at(q["pos"])) < 130.0 and q["worth"] > danger(e) * (1.6 if v["conquest"] else 1.15)), at(q["pos"]))
		if not prey.is_empty():
			tell(q, {"k": "attack", "squad": prey[0]["id"]})
		elif not v["bases"].is_empty():
			if q["docked"] == null and q["task"]["k"] in ["idle", "attack", "raid", "escort", "ambush"]:
				tell(q, {"k": "dock", "base": _front()["id"]})
			elif q["docked"] != null and q["docked"] != _front()["id"] and q["ships"].size() < 6:
				tell(q, {"k": "dock", "base": _front()["id"]})
		elif q["task"]["k"] == "idle" and v["objectives"].any(func(o: Dictionary) -> bool: return o["state"] == "open" and o["goal"]["k"] == "destroy"):
			tell(q, {"k": "go", "path": [spot(Vector3(w.belt.size.x * 0.55, 0, w.belt.size.y * 0.5))]})


## Where the fleet waits: the base that hears from the enemy first.
func _front() -> Dictionary:
	var hold := jobs("hold").filter(func(o: Dictionary) -> bool: return not base_of(o["goal"]["base"]).is_empty())
	if hold.size() == 1:
		return base_of(hold[0]["goal"]["base"])
	var foes: Array = v["sites"].filter(func(s: Dictionary) -> bool: return s["owner"] == 1 and s["kind"] != "lifeboat")
	var bases: Array = v["bases"].filter(func(b: Dictionary) -> bool: return b["kind"] != "depot" or b["stock"]["fuel"] > 400)
	if bases.is_empty():
		bases = v["bases"]
	if foes.is_empty():
		return bases[0]
	return by_near(bases, at(by_near(foes, at(bases[0]["pos"]))[0]["pos"]))[0]


func _berthed(e: Dictionary) -> bool:
	return v["sites"].any(func(s: Dictionary) -> bool: return at(s["pos"]).distance_to(at(e["pos"])) < 7.0)


## Which supplies are holding this player up right now. Fuel and ammo: a squad waits in a dock that has none.
## Mending: hurt ships and no scrap. Building: an idle slip that cannot pay for a destroyer.
func short_of() -> Dictionary:
	var out := {"fuel": false, "ammo": false, "mending": false, "building": false}
	for b in v.get("bases", []):
		var here: Array = v["squads"].filter(func(q: Dictionary) -> bool: return q["docked"] == b["id"])
		var s: Dictionary = b["stock"]
		out["fuel"] = out["fuel"] or s["fuel"] < 9.0 and here.any(func(q: Dictionary) -> bool: return q["fuel"] < 0.9)
		out["ammo"] = out["ammo"] or s["ammo"] < 60.0 and here.any(func(q: Dictionary) -> bool: return q["ammo"] < 0.9)
		out["mending"] = out["mending"] or s["scrap"] < 10.0 and here.any(func(q: Dictionary) -> bool: return wear(q) > 0.05)
		out["building"] = out["building"] or b["kind"] in ["slip", "yard", "foundry"] and b["queue"].is_empty() and s["scrap"] < 1100.0
	return out


## Something is close enough to the base this squad is docked at that waiting to be mended is a luxury.
func _alarm(q: Dictionary) -> bool:
	var b := base_of(q["docked"])
	return not b.is_empty() and b["threat"] != null and b["threat"] < 25.0


## Whoever comes for a base or for something slow is met on the way, by enough, or from behind the walls.
func _meet(free: Array) -> void:
	var foes := []
	var ward: Array = v["bases"].map(func(b: Dictionary) -> Vector3: return at(b["pos"]))
	for q in v["squads"]:
		if q["locked"] and is_war(q) == (q["ships"][0]["class"] == "cruiser") or not is_war(q) and q["docked"] == null:
			ward.append(at(q["pos"]))
	for e in v["enemies"]:
		if e["age"] > 12.0 or danger(e) < 100.0 or _berthed(e):
			continue
		var d := 999.0
		for x in ward:
			d = minf(d, x.distance_to(at(e["pos"])))
		if d < 125.0:
			foes.append([d, e])
	foes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f in foes:
		var e: Dictionary = f[1]
		if "Landlord" in e["name"]:
			continue
		var near: Array = by_near(free, at(e["pos"]))
		var one: Array = near.filter(func(q: Dictionary) -> bool: return q["worth"] > danger(e) * (1.35 if v["conquest"] else 1.1) and at(q["pos"]).distance_to(at(e["pos"])) < (150.0 if v["conquest"] else 260.0))
		if not one.is_empty():
			tell(one[0], {"k": "attack", "squad": e["id"]})
			free.erase(one[0])
			continue
		# Not enough in one squad: wait behind the walls of the base they are making for, everybody together.
		if f[0] < 90.0 and not near.is_empty() and not v["bases"].is_empty():
			var b: Dictionary = by_near(v["bases"], at(e["pos"]))[0]
			if at(b["pos"]).distance_to(at(e["pos"])) > 90.0:
				# It is after a hauler, out in the open: get between them all the same.
				if near[0]["worth"] > danger(e) * 0.6:
					tell(near[0], {"k": "attack", "squad": e["id"]})
					free.erase(near[0])
				continue
			for q in near.slice(0, 2):
				if at(q["pos"]).distance_to(at(b["pos"])) < 200.0:
					tell(q, {"k": "dock", "base": b["id"]})
					free.erase(q)


func _go(q: Dictionary, p: Vector3, free: Array) -> void:
	if at(q["pos"]).distance_to(p) > 10.0:
		tell(q, {"k": "go", "path": [spot(p)]})
	free.erase(q)


func _pursue(o: Dictionary, free: Array) -> void:
	if free.is_empty() or o["at"] == null:
		return
	var p := at(o["at"])
	var g: Dictionary = o["goal"]
	match g["k"]:
		"reach":
			var who: Array = free.filter(func(q: Dictionary) -> bool: return q["id"] == g["squad"]) if g["squad"] != null else by_near(free, p)
			if who.is_empty():
				return
			# Long Division is slower: keep to its side until it is through.
			var slow: Array = v["squads"].filter(func(q: Dictionary) -> bool: return q["locked"] and not is_war(q))
			if not jobs("escort").is_empty() and not slow.is_empty() and at(slow[0]["pos"]).distance_to(p) > 26.0:
				return
			if o["main"] or free.size() > 1 or v["enemies"].filter(func(e: Dictionary) -> bool: return e["now"]).is_empty():
				_go(who[0], p, free)
		"destroy":
			for e in v["enemies"]:
				if e["id"] != g["squad"]:
					continue
				var in_dock: Array = v["sites"].filter(func(s: Dictionary) -> bool: return s["owner"] != 0 and at(s["pos"]).distance_to(at(e["pos"])) < 7.0)
				var fit: Array = by_near(free.filter(func(q: Dictionary) -> bool: return q["worth"] > danger(e) * (0.9 if e["age"] < 60.0 else 0.6)), p)
				if fit.is_empty() and v["bases"].is_empty():
					fit = by_near(free, p)
				if fit.is_empty() and v["t"] - _seen_ambush > 20.0:
					return
				if fit.is_empty():
					return
				if in_dock.is_empty():
					tell(fit[0], {"k": "attack", "squad": e["id"]})
				else:
					tell(fit[0], {"k": "raid", "base": in_dock[0]["id"]})
				free.erase(fit[0])
				return
		"fetch":
			# Stand over it until the hauler has been.
			var worth: Array = free.filter(func(q: Dictionary) -> bool: return q["worth"] > 1500.0)
			if not worth.is_empty():
				_go(by_near(worth, p)[0], p, free)
		"escort":
			var who := by_near(free, p)
			if not v["squads"].any(func(q: Dictionary) -> bool: return q["task"]["k"] == "escort" and q["task"]["squad"] == g["squad"] and q not in free):
				tell(who[0], {"k": "escort", "squad": g["squad"]})
				free.erase(who[0])
		"hold":
			var b := base_of(g["base"])
			if b.is_empty():
				_raid(g["base"], free)
				return
			if v["squads"].any(func(q: Dictionary) -> bool: return is_war(q) and not q["locked"] and q["docked"] == g["base"] and q not in free):
				return
			var who := by_near(free, p)
			tell(who[0], {"k": "dock", "base": g["base"]})
			free.erase(who[0])
		"ambush":
			var who := by_near(free, p)[0] as Dictionary
			if at(who["pos"]).distance_to(p) > 10.0:
				tell(who, {"k": "go", "path": [spot(p)]})
			else:
				tell(who, {"k": "ambush"})
			free.erase(who)
		"capture":
			if not base_of(g["base"]).is_empty():
				return
			if site(g["base"]).is_empty():
				_go(by_near(free, p)[0], p, free)
				return
			# Of several bases to take, the weakest first.
			var all := jobs("capture").filter(func(x: Dictionary) -> bool: return not site(x["goal"]["base"]).is_empty() and site(x["goal"]["base"])["owner"] != 0)
			all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _cost(site(a["goal"]["base"])) < _cost(site(b["goal"]["base"])))
			_raid((all[0] if not all.is_empty() else o)["goal"]["base"], free)


func _defence(s: Dictionary) -> float:
	var whole: float = {"foundry": 7500.0, "yard": 3500.0}.get(s["kind"], 2200.0)
	return (0.0 if s["walls"] <= 0.05 else whole * (0.25 + 0.75 * s["walls"]) * 0.4) + s["guards"] * 800.0


func _cost(s: Dictionary) -> float:
	var near := by_near(v["bases"], at(s["pos"]))
	return _defence(s) + (at(near[0]["pos"]).distance_to(at(s["pos"])) * 5.0 if not near.is_empty() else 0.0)


## The strongest squads go in one after the other, once there are enough of them. Walls stay down between passes.
func _raid(id: int, free: Array) -> void:
	var s := site(id)
	if s.is_empty() or free.is_empty():
		return
	var p := at(s["pos"])
	if s["walls"] <= 0.05 and s["guards"] == 0:
		# Open. Stand by for the hauler, outside the gate.
		var q: Dictionary = by_near(free, p)[0]
		var from := at(v["bases"][0]["pos"]) if not v["bases"].is_empty() else at(q["pos"])
		if at(q["pos"]).distance_to(p) > 16.0:
			_go(q, p + (from - p).normalized() * 11.0, free)
		else:
			free.erase(q)
		return
	var near := by_near(free, p)
	near = near.filter(func(q: Dictionary) -> bool: return at(q["pos"]).distance_to(p) < at(near[0]["pos"]).distance_to(p) + 110.0)
	var force := 0.0
	var worth := 0.0
	for q in near:
		force += siege(q)
		worth = maxf(worth, q["worth"])
	if v["conquest"]:
		# Whoever is about will come to help the place.
		var help := 0.0
		for e in v["enemies"]:
			if e["age"] < 90.0 and at(e["pos"]).distance_to(p) < 110.0 and not _berthed(e):
				help += danger(e)
		if worth < help * 1.2 or s["owner"] == 1 and worth < 2600.0:
			return
	var bold := clampf(1.25 - (v["t"] - _last_fight()) / 500.0, 0.55, 1.25)
	var under_way: bool = near.any(func(q: Dictionary) -> bool: return q["task"]["k"] == "raid")
	if force < _defence(s) * bold * (0.6 if under_way else 1.0) or worth < s["guards"] * 1500.0 * bold * (0.6 if under_way else 1.0):
		return
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["worth"] > b["worth"])
	for q in near:
		if siege(q) > 500.0:
			tell(q, {"k": "raid", "base": id})
			free.erase(q)


func _last_fight() -> float:
	var t := 0.0
	for n in v["notices"]:
		if n["kind"] == "battle":
			t = maxf(t, n["t"])
	return t


func _conquer(free: Array) -> void:
	var all: Array = v["sites"].filter(func(s: Dictionary) -> bool: return s["owner"] != 0 and s["kind"] != "lifeboat")
	if all.is_empty():
		var sig: Array = by_near(v["signals"].filter(func(s: Dictionary) -> bool: return s["base"]), at(_front()["pos"]) if not v["bases"].is_empty() else Vector3.ZERO)
		if not sig.is_empty() and not free.is_empty():
			_go(by_near(free, at(sig[0]["pos"]))[0], at(sig[0]["pos"]), free)
		return
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _cost(a) - (900.0 if a["owner"] == 1 else 0.0) < _cost(b) - (900.0 if b["owner"] == 1 else 0.0))
	# Two targets at most: one to take, one to soften.
	for s in all.slice(0, 2):
		_raid(s["id"], free)


func _guard_haulers(free: Array) -> void:
	for h in v["squads"]:
		if free.size() < 2 or is_war(h) or h["docked"] != null or h["task"]["k"] not in ["salvage", "capture", "dock", "haul"]:
			continue
		if h["locked"] or v["squads"].any(func(q: Dictionary) -> bool: return q["task"]["k"] == "escort" and q["task"]["squad"] == h["id"] and q not in free):
			continue
		var who: Dictionary = by_near(free, at(h["pos"]))[-1 if free.size() > 2 else 0]
		tell(who, {"k": "escort", "squad": h["id"]})
		free.erase(who)


func _drones() -> void:
	if v["t"] - _drone < 60.0 or v["drones"].size() > 1:
		return
	var spots: Array = v["signals"].filter(func(s: Dictionary) -> bool: return s["base"]) + v["sites"].filter(func(s: Dictionary) -> bool: return s["owner"] != 0 and s["age"] > 45.0)
	spots = spots.filter(func(s: Dictionary) -> bool: return v["t"] - _looked.get(s["id"], -999.0) > 200.0)
	if spots.is_empty():
		return
	for q in by_near(v["squads"].filter(func(x: Dictionary) -> bool: return x["drones"] > 0 and not x["locked"]), at(spots[0]["pos"])):
		if w.command({"c": "launch_drone", "from": q["id"], "to": spot(at(spots[0]["pos"]))}, true):
			_drone = v["t"]
			_looked[spots[0]["id"]] = v["t"]
		return
