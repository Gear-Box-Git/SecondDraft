class_name DraftRules
extends RefCounted
## What may be drawn and sent: a challenge's limits, a duel's budget and part list, or nothing at all.
## `DraftRules.make({..})` reads the same keys as a challenge's `limits`; `data()` gives them back, so rules can travel in screen arguments.

const KINDS := {"gun": "guns", "beam": "beams", "missile": "missiles or torpedoes", "pd": "point defence", "shield_core": "shields", "armour": "armour",
	"repair": "repair bays", "ammo": "ammo stores", "hangar": "fighters", "bomb_bay": "bombs", "booster": "boosters", "sensor": "sensors", "computer": "computers"}
const PLURAL := {"corvette": "corvettes", "bomber": "bombers", "destroyer": "destroyers", "cruiser": "cruisers", "carrier": "carriers", "hauler": "haulers"}

## Most ships.
var ships := 6
## Most scrap for the whole fleet; 0 = as much as you like.
var scrap := 0
## Classes allowed; empty means any.
var classes := []
## Kinds of part that may not be fitted.
var without := []
## Kinds of part every ship needs.
var needs := []
## Most computers in one ship; 0 = any.
var computers := 0
var one_design := false
## Only what every yard starts with.
var basics := false
## Parts and hulls the player has not found yet may be used too.
var open := true


static func make(d: Variant) -> DraftRules:
	var r := DraftRules.new()
	if d is Dictionary:
		r.ships = _int(d.get("ships"), 6)
		r.scrap = _int(d.get("scrap"), 0)
		r.computers = _int(d.get("computers"), 0)
		r.classes = d.get("classes", []).duplicate()
		r.without = d.get("without", []).duplicate()
		r.needs = d.get("with", []).duplicate()
		r.one_design = d.get("one_design", false)
		r.basics = d.get("basics", false)
		r.open = d.get("open", true)
	return r


static func _int(v: Variant, other: int) -> int:
	return other if v == null else int(v)


func data() -> Dictionary:
	return {"ships": ships, "scrap": scrap, "computers": computers, "classes": classes, "without": without, "with": needs,
		"one_design": one_design, "basics": basics, "open": open}


## True when nothing about a single ship is ruled out.
func is_free() -> bool:
	return scrap == 0 and classes.is_empty() and without.is_empty() and needs.is_empty() and computers == 0 and not one_design and not basics


## The rules in words, one line each.
func words() -> Array:
	return apart().map(func(x: Array) -> String: return x[0])


## Each rule by itself: [[words, DraftRules with only that rule], ..], so a screen can tick them off one by one.
func apart() -> Array:
	var o := [["One ship" if ships == 1 else "Up to %d ships" % ships, make({"ships": ships})]]
	if scrap > 0:
		o.append(["No more than %s scrap in all" % UI.num(scrap), make({"scrap": scrap})])
	if not classes.is_empty():
		o.append(["Only " + _list(classes.map(func(c: String) -> String: return PLURAL[c]), " and "), make({"classes": classes})])
	if not without.is_empty():
		o.append(["No " + ", no ".join(without.map(kind_word)), make({"without": without})])
	for k in needs:
		o.append(["Every ship carries " + kind_word(k), make({"with": [k]})])
	if computers > 0:
		o.append(["No more than %s in each ship" % UI.count(computers, "computer"), make({"computers": computers})])
	if one_design:
		o.append(["Every ship from the same drawing", make({"one_design": true})])
	if basics:
		o.append(["Only parts every yard has", make({"basics": true})])
	return o


## Does the fleet keep these rules, leaving aside whether every ship is finished?
func kept_by(f: Fleet) -> bool:
	return fleet(f).all(func(w: String) -> bool: return w.ends_with("ot finished yet."))


static func kind_word(k: String) -> String:
	return KINDS.get(k, "that part")


static func _list(a: Array, last: String) -> String:
	return a[0] if a.size() == 1 else ", ".join(a.slice(0, -1)) + last + a.back()


# ---- questions; every answer is "" for yes, or the plain reason ----

func part(p: Dictionary) -> String:
	if p["kind"] in without:
		return "No %s this time." % kind_word(p["kind"])
	if basics and p.get("unlock") != null:
		return "Not on the shared part list."
	return _known(p, "Not in your yard yet. Salvage and missions bring new parts.")


func hull(h: Dictionary) -> String:
	if not classes.is_empty() and h["class"] not in classes:
		return "Only %s may go this time." % _list(classes.map(func(c: String) -> String: return PLURAL[c]), " and ")
	if basics and h.get("unlock") != null:
		return "Not on the shared part list."
	return _known(h, "Not in your yard yet. Missions bring new hulls.")


func _known(p: Dictionary, no: String) -> String:
	return "" if open or Saves.unlocked(p) else no


## May one more part of this kind go into this design?
func one_more(design: Dictionary, p: Dictionary) -> String:
	var why := part(p)
	if why == "" and computers > 0 and p["kind"] == "computer" and _count(design, "computer") >= computers:
		return "No more than %s in each ship this time." % UI.count(computers, "computer")
	return why


static func _count(design: Dictionary, kind: String) -> int:
	return kinds(design).count(kind)


static func kinds(design: Dictionary) -> Array:
	return (design["inside"] + design["outside"]).map(func(x: Dictionary) -> String: return Core.part(x["part"]).get("kind", ""))


## What keeps one ship from going, shortest first. Whether it can fly at all is asked here too.
func ship(design: Dictionary) -> Array:
	var o := []
	var h := hull(Core.hull(design["hull"]))
	if h != "":
		o.append(h)
	var has := kinds(design)
	for k in without:
		if k in has:
			o.append("Carries %s. Take them off for this one." % kind_word(k))
	for k in needs:
		if k not in has:
			o.append("Needs %s for this one." % kind_word(k))
	if computers > 0 and has.count("computer") > computers:
		o.append("Has more than %s." % UI.count(computers, "computer"))
	for x in design["inside"] + design["outside"]:
		var p := Core.part(x["part"])
		if p.get("kind", "") not in without and part(p) != "":
			o.append("The %s is not on the list." % p["name"].to_lower() if basics else "The %s is not in your yard yet." % p["name"].to_lower())
			break
	if not Fleet.check(design).get("buildable", false):
		o.append("Not finished yet.")
	return o


## What keeps the whole fleet from going, one sentence each.
func fleet(f: Fleet) -> Array:
	var o := []
	if f.ships.is_empty():
		return ["Choose at least one ship."]
	if f.ships.size() > ships:
		o.append("That is %s; %d may go." % [UI.count(f.ships.size(), "ship"), ships])
	if scrap > 0 and f.cost() > scrap:
		o.append("%s scrap over the limit of %s." % [UI.num(f.cost() - scrap), UI.num(scrap)])
	for s in f.ships:
		for w in ship(s["design"]):
			o.append("%s: %s" % [s["name"], w.left(1).to_lower() + w.substr(1)])
	if one_design and f.ships.any(func(s: Dictionary) -> bool: return not Fleet.same_drawing(s["design"], f.ships[0]["design"])):
		o.append("Every ship has to come from the same drawing.")
	return o


## Unlock names the yard may use when it draws under these rules.
func unlocks() -> Array:
	if basics:
		return []
	if not open:
		return Saves.profile["unlocks"]
	var o := []
	for k in ["hulls", "inside", "outside"]:
		for p in Core.catalog[k]:
			if p.get("unlock") != null and p["unlock"] not in o:
				o.append(p["unlock"])
	return o


func hulls() -> Array:
	return Core.catalog["hulls"].filter(func(h: Dictionary) -> bool: return hull(h) == "")
