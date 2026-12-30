class_name ProfileCheck
extends RefCounted
## Goes over a profile read from disk, so that no screen meets a thing it does not expect. What cannot be used is not
## thrown away: it goes to `set_aside` in the same file, where a later version may understand it.

const PARTS := {"designs": {}, "unlocks": [], "medals": {}, "seen": {}, "stats": {}, "campaign": {}, "fleets": {}, "answers": {}}
const MEDAL := {"medal": "none", "tries": 0, "losses": 0, "secs": 0.0, "hull": 0.0, "lost": 0, "scrap": 0}
const SKIRMISH := {"env": "", "ambush": 0, "raid": 0, "seed": 0, "fixed": false, "ember": false, "budget": 0, "mine": {}, "theirs": {}}
const DUEL := {"names": [], "purse": 0, "ships": 0, "list": "", "env": "", "best": 0, "minutes": 0}
const CONQUEST := {"size": "", "density": 0.0, "faction": "", "wealth": 0.0, "seed": 0}


## Puts `p` in order where it stands. Returns how many drawings and fleets had to be put aside.
static func tidy(p: Dictionary) -> int:
	var aside := []
	for k: String in PARTS:
		if not p.has(k):
			p[k] = PARTS[k].duplicate()
		elif typeof(p[k]) != typeof(PARTS[k]):
			aside.append({"from": k, "id": "", "what": p[k]})
			p[k] = PARTS[k].duplicate()
	for id: Variant in p["designs"].keys():
		var e := _entry(p["designs"][id])
		if e.is_empty():
			aside.append({"from": "designs", "id": str(id), "what": p["designs"][id]})
			p["designs"].erase(id)
		else:
			p["designs"][id] = e
	for shelf: String in ["fleets", "answers"]:
		for id: Variant in p[shelf].keys():
			var f := fleet(p[shelf][id])
			if f.is_empty():
				aside.append({"from": shelf, "id": str(id), "what": p[shelf][id]})
				p[shelf].erase(id)
			else:
				p[shelf][id] = f
	p["unlocks"] = p["unlocks"].filter(func(u: Variant) -> bool: return u is String)
	for id: Variant in p["medals"].keys():
		var m: Variant = p["medals"][id]
		if m is Dictionary and str(m.get("medal")) in ["none", "bronze", "silver", "gold"]:
			_shape(m, MEDAL)
			m.merge({"tries": 0, "losses": 0})
			if m.has("fleet") and fleet(m["fleet"]).is_empty():
				m.erase("fleet")
		else:
			p["medals"].erase(id)
	if p.has("skirmish"):
		if p["skirmish"] is Dictionary:
			var s: Dictionary = p["skirmish"]
			_shape(s, SKIRMISH)
			if not Places.ALL.any(func(x: Dictionary) -> bool: return x["id"] == str(s.get("env"))):
				s.erase("env")
			var two := [fleet(s.get("mine")), fleet(s.get("theirs"))]
			for i in 2:
				if two[0].is_empty() or two[1].is_empty(): # the screen draws both afresh, or neither
					s.erase(["mine", "theirs"][i])
				else:
					s[["mine", "theirs"][i]] = two[i]
		else:
			p.erase("skirmish")
	if p.has("duel"):
		if p["duel"] is Dictionary:
			var d: Dictionary = p["duel"]
			_shape(d, DUEL)
			var n: Array = d.get("names", [])
			if n.size() != 2 or not n[0] is String or not n[1] is String:
				d.erase("names")
			if not Places.ALL.any(func(x: Dictionary) -> bool: return x["id"] == str(d.get("env"))):
				d.erase("env")
		else:
			p.erase("duel")
	var c: Dictionary = p["campaign"]
	_shape(c, {"conquest": {}, "conquest_level": "", "endings": {}})
	var q: Dictionary = c.get("conquest", {})
	_shape(q, CONQUEST)
	if str(q.get("size")) not in ["small", "medium", "large"]:
		q.erase("size")
	if str(q.get("faction")) not in ["halyard", "ember"]:
		q.erase("faction")
	if not WarGame.LEVELS.any(func(l: Array) -> bool: return l[0] == str(c.get("conquest_level"))):
		c.erase("conquest_level")
	if not aside.is_empty():
		if not p.get("set_aside") is Array:
			p["set_aside"] = []
		p["set_aside"].append_array(aside)
	return aside.size()


## {design, versions, time, star} in shape, or {} when the drawing itself cannot be used.
static func _entry(e: Variant) -> Dictionary:
	if not e is Dictionary:
		return {}
	var d := Core.design_today(e.get("design"))
	if d.is_empty():
		return {}
	var out := {"design": d, "time": _number(e.get("time")), "versions": []}
	if e.has("star"):
		out["star"] = yes(e["star"])
	var v: Variant = e.get("versions")
	for x: Variant in v if v is Array else []:
		if x is Dictionary:
			var old := Core.design_today(x.get("design"))
			if not old.is_empty():
				var one := {"name": str(x.get("name", "")), "time": _number(x.get("time")), "design": old}
				if yes(x.get("auto")):
					one["auto"] = true
				out["versions"].append(one)
	return out


## A fleet in shape, or {}. Ships that cannot be used are left at home.
static func fleet(f: Variant) -> Dictionary:
	if not f is Dictionary or not f.get("ships") is Array:
		return {}
	var out := {"name": str(f.get("name", "Fleet")), "why": str(f.get("why", "")), "ships": []}
	for k in ["time", "star"]:
		if f.has(k):
			out[k] = _number(f[k]) if k == "time" else yes(f[k])
	for s: Variant in f["ships"].slice(0, Fleet.MOST):
		var d := Core.design_today(s.get("design")) if s is Dictionary else {}
		if not d.is_empty():
			out["ships"].append({"name": str(s.get("name", d["name"])), "design": d, "id": str(s.get("id", ""))})
	return out if not out["ships"].is_empty() or f["ships"].is_empty() else {}


static func yes(v: Variant) -> bool:
	return v is bool and v


static func _number(v: Variant) -> int:
	return int(v) if v is int or (v is float and is_finite(v)) else 0


## Drops what is not of the same kind as in `like`.
static func _shape(d: Dictionary, like: Dictionary) -> void:
	for k: String in like:
		if not d.has(k):
			continue
		var a := typeof(d[k])
		var b := typeof(like[k])
		if a != b and not (a in [TYPE_INT, TYPE_FLOAT] and b in [TYPE_INT, TYPE_FLOAT]):
			d.erase(k)
