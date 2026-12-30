class_name FleetDraw
extends RefCounted
## The yard's own pencil: single ships and whole fleets, within whatever rules hold.

const CAN_SAIL := ["corvette", "bomber", "destroyer", "cruiser", "carrier"]
static var _usual := {} # hull id -> usual price

## Styles that lean on a kind of part; no use when that kind is ruled out.
const LEANS := {"gunline": "gun", "lancer": "beam", "missileer": "missile", "carrier": "hangar", "bomber": "bomb_bay", "bulwark": "shield_core"}


## Styles this hull can be drawn in under these rules: [[id, name, blurb], ..].
static func styles(hull: Dictionary, rules: DraftRules) -> Array:
	var out := []
	for s in Core.styles():
		if (s["for"] == null and hull["class"] not in ["carrier", "bomber", "hauler"]) or s["for"] == hull["class"]:
			if LEANS.get(s["id"], "") not in rules.without:
				out.append([s["id"], s["name"], s["blurb"]])
	return out


## One finished ship, or {} when these rules leave the yard nothing to draw. Tries a few before giving up.
static func one(hull: String, style: String, draw_seed: int, rules: DraftRules, tries := 4) -> Dictionary:
	for k in tries:
		var d: Variant = Core.draft(hull, style, rules.unlocks(), draw_seed + k * 7919)
		if d == null:
			return {}
		var fit := suit(d, rules)
		if not fit.is_empty():
			return fit
	return {}


## The drawing with everything the rules forbid taken off; {} when it no longer flies.
static func suit(design: Dictionary, rules: DraftRules) -> Dictionary:
	var d := design.duplicate(true)
	if rules.ship(d).is_empty():
		return d
	for i in range(d["inside"].size() - 1, -1, -1):
		if rules.part(Core.part(d["inside"][i]["part"])) != "":
			DesignModel.take_out(d, i)
	d["outside"] = d["outside"].filter(func(o: Dictionary) -> bool: return rules.part(Core.part(o["part"])) == "")
	if rules.computers > 0:
		var main: Variant = Core.check(d).get("main")
		if main != null:
			d["main"] = main
		for i in range(d["inside"].size() - 1, -1, -1):
			if Core.part(d["inside"][i]["part"])["kind"] == "computer" and i != d["main"] and DraftRules.kinds(d).count("computer") > rules.computers:
				DesignModel.take_out(d, i)
	# Beams where the guns were, so a ship without guns still has something to say.
	if "gun" in rules.without and "beam" not in rules.without:
		for m in Core.hull(d["hull"])["mounts"]:
			if DesignModel.on_mount(d, m["id"]) == "":
				for p in ["beam_" + m["size"].to_lower(), "beam_s"]:
					if Core.cannot_mount(d, m["id"], p) == "":
						d["outside"].append({"mount": m["id"], "part": p})
						break
	return d if rules.ship(d).is_empty() else {}


static func usual_price(hull: String) -> int:
	if not _usual.has(hull):
		var h := Core.hull(hull)
		var d: Variant = Core.draft(hull, {"carrier": "carrier", "bomber": "bomber", "hauler": "hauler"}.get(h["class"], "balanced"), [], 3)
		_usual[hull] = Fleet.price(d) if d else 1000
	return _usual[hull]


## Hull ids that together come to about `scrap`, never knowingly more.
static func _pick_hulls(scrap: int, most: int, rules: DraftRules, r: RandomNumberGenerator, bombs := false) -> Array:
	var can := rules.hulls().filter(func(h: Dictionary) -> bool: return h["class"] in CAN_SAIL and (bombs or h["class"] != "bomber" or r.randf() < 0.4)).map(func(h: Dictionary) -> String: return h["id"])
	if can.is_empty():
		return []
	can.sort_custom(func(a: String, b: String) -> bool: return usual_price(a) < usual_price(b))
	var best := [can[0]]
	var score := INF
	for t in 60:
		var pick := []
		var left := float(scrap)
		if bombs and t % 3 != 0:
			var b := can.filter(func(h: String) -> bool: return Core.hull(h)["class"] == "bomber" and usual_price(h) <= left)
			for k in mini(r.randi_range(1, 3), most):
				if not b.is_empty():
					pick.append(b[r.randi() % b.size()])
					left -= usual_price(pick.back())
		while pick.size() < most:
			var fits := can.filter(func(h: String) -> bool: return usual_price(h) <= left)
			if fits.is_empty():
				break
			var h: String = fits[r.randi() % fits.size()]
			pick.append(h)
			left -= usual_price(h)
		if pick.is_empty():
			continue
		# Close to the money, not all one hull, not always the most ships.
		var kinds := {}
		for h in pick: kinds[h] = true
		var s := absf(left) / maxf(scrap, 1.0) + (0.08 if kinds.size() == 1 and pick.size() > 2 else 0.0) + r.randf() * 0.12
		if s < score:
			score = s
			best = pick
	best.sort_custom(func(a: String, b: String) -> bool: return usual_price(a) > usual_price(b))
	return best


## A fleet for about this much scrap; within the rules' own limit when they have one. Empty when nothing can be drawn.
static func fleet(scrap: int, rules: DraftRules, draw_seed: int, ember := false, bombs := false) -> Fleet:
	var r := RandomNumberGenerator.new()
	r.seed = draw_seed
	if rules.scrap > 0:
		scrap = rules.scrap if scrap <= 0 else mini(scrap, rules.scrap)
	if scrap <= 0:
		scrap = [2600, 4200, 6400, 9000, 13000][r.randi() % 5]
	var f := Fleet.new()
	f.name = _fleet_name(ember, draw_seed)
	var aim := float(scrap)
	var best := []
	var best_cost := 0
	for attempt in 5:
		f.ships = []
		for h in _pick_hulls(int(aim), rules.ships, rules, r, bombs):
			var st := styles(Core.hull(h), rules)
			if st.is_empty():
				continue
			var d := one(h, st[r.randi() % st.size()][0], r.randi() % 100000, rules)
			if not d.is_empty():
				f.ships.append({"name": f.free_name(d["name"]), "design": d, "id": ""})
		if rules.one_design and f.ships.size() > 1:
			for s in f.ships:
				s["design"] = f.ships[0]["design"].duplicate(true)
		var c := f.cost()
		if c <= scrap and c > best_cost:
			best = f.ships
			best_cost = c
		if c <= scrap * (1.0 if rules.scrap > 0 else 1.15) and c > scrap * 0.75:
			best = f.ships
			break
		aim *= 0.93 if c > scrap else 1.08
	if not best.is_empty():
		f.ships = best
	_top_up(f, scrap, rules, r)
	while rules.scrap > 0 and f.cost() > rules.scrap and f.ships.size() > 1:
		f.ships.pop_back()
	return f


## Small budgets: usual prices are too rough a guide there, so real drawings are laid side by side and the best set that
## can be paid for is kept.
static func _top_up(f: Fleet, scrap: int, rules: DraftRules, r: RandomNumberGenerator) -> void:
	if f.cost() >= scrap * 0.75 or scrap > 4000 or rules.one_design:
		return
	var can := rules.hulls().filter(func(h: Dictionary) -> bool: return h["class"] in CAN_SAIL and usual_price(h["id"]) < scrap * 1.1)
	var pool := f.ships.map(func(s: Dictionary) -> Dictionary: return s["design"])
	for h: Dictionary in can:
		for st in styles(h, rules):
			var d := one(h["id"], st[0], r.randi() % 100000, rules, 1)
			if not d.is_empty() and Fleet.price(d) <= scrap:
				pool.append(d)
	var best := []
	var costs := pool.map(func(d: Dictionary) -> int: return Fleet.price(d))
	var spent := f.cost()
	for t in 200:
		var pick := []
		var left := scrap
		var order := range(pool.size())
		for k in mini(pool.size(), 24):
			var i: int = order[r.randi() % order.size()]
			var cost: int = costs[i]
			if cost <= left and pick.size() < rules.ships:
				pick.append(pool[i])
				left -= cost
		if scrap - left > spent:
			spent = scrap - left
			best = pick
	if best.is_empty():
		return
	f.ships = []
	for d: Dictionary in best:
		f.ships.append({"name": f.free_name(d["name"]), "design": d.duplicate(true), "id": ""})


static func _fleet_name(ember: bool, n: int) -> String:
	var a := ["Night shift", "Day shift", "Tea break", "Long haul", "Spare hands", "Second watch", "Loose change", "Late bell"]
	var b := ["Collections", "Head office", "Overtime", "The auditors", "Final notice", "Quarter day", "Red ink", "Standing order"]
	return (b if ember else a)[posmod(n, 8)]


## A fleet drawn against `seen`: a few ideas are drawn, each is tried in practice battles, and the best is kept.
## `said` is called with a line about how it is going. The result's `why` is true of the ships and of the practice.
static func beat(seen: Fleet, rules: DraftRules, how: Dictionary, draw_seed: int, ember := true, said := Callable()) -> Fleet:
	var r := RandomNumberGenerator.new()
	r.seed = draw_seed
	var money := seen.cost()
	if rules.scrap > 0:
		money = mini(money, rules.scrap)
	var best: Fleet = null
	var best_score := -INF
	var ideas := 4
	for k in ideas:
		if said.is_valid():
			said.call("Trying idea %d of %d" % [k + 1, ideas])
		await Engine.get_main_loop().process_frame
		var f := Fleet.new()
		f.name = _fleet_name(ember, draw_seed + k)
		var whys := []
		# The first idea answers hull for hull; the others spend the same money their own way.
		var hulls: Array = seen.designs().map(func(d: Dictionary) -> String: return d["hull"]).filter(func(h: String) -> bool: return rules.hull(Core.hull(h)) == "" and Core.hull(h)["class"] in CAN_SAIL) if k == 0 else _pick_hulls(int(money * 1.03), rules.ships, rules, r)
		if hulls.is_empty():
			hulls = _pick_hulls(money, rules.ships, rules, r)
		for h in hulls:
			var c: Variant = Core.counter(seen.designs(), h, rules.unlocks(), r.randi() % 100000)
			if c == null:
				continue
			var d := suit(c["design"], rules)
			if d.is_empty() or (rules.scrap > 0 and f.cost() + Fleet.price(d) > rules.scrap):
				continue
			f.ships.append({"name": f.free_name(d["name"]), "design": d, "id": ""})
			if d == c["design"] and c["why"] not in whys:
				whys.append(c["why"].replace("this one", "the " + d["name"]))
		if f.ships.is_empty():
			continue
		var won := 0
		var score := 0.0
		for n in 2:
			var b := await Core.run_battle(Fleet.battle(seen, f, {"env": how.get("env", "clear"), "ambush": how.get("ambush"), "base": how.get("base"), "seed": draw_seed + n * 31 + 1}))
			if b == null:
				continue
			var o: Dictionary = Core.info(b)["outcome"]
			var left := [0.0, 0.0]
			for s in o["ships"]:
				left[s["side"]] += maxf(0.0, s["condition"]["hull"]) if s["state"] != "wreck" else 0.0
			won += 1 if o["verdict"] == "side1" else 0
			score += {"side1": 1.0, "side0": -1.0, "draw": 0.0}[o["verdict"]] + left[1] / f.ships.size() * 0.5 - left[0] / maxf(1.0, seen.ships.size()) * 0.5
		if score > best_score:
			best_score = score
			best = f
			var practice: String = ["It has not beaten you in practice, so well drawn.", "It won one of its two practice fights.", "It won both its practice fights."][won]
			f.why = (whys[0] + " " if not whys.is_empty() else "") + practice
	return best
