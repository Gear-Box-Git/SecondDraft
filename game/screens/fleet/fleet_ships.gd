class_name Fleet
extends RefCounted
## Up to six ships that go together. `ships` holds {name, design, id}; `id` is the library drawing it came from, or "".

signal changed

const MOST := 6
static var _checks := {}

var name := "Home squad"
var ships: Array = []
## A sentence about why it was drawn this way ("" when a person chose it).
var why := ""


static func make(d: Variant) -> Fleet:
	var f := Fleet.new()
	if d is Dictionary:
		f.name = d.get("name", f.name)
		f.why = d.get("why", "")
		for s in d.get("ships", []):
			f.ships.append({"name": s["name"], "design": s["design"].duplicate(true), "id": s.get("id", "")})
	return f


## Plain data: what is saved, and what a share code holds.
func data() -> Dictionary:
	return {"name": name, "why": why, "ships": ships.map(func(s: Dictionary) -> Dictionary: return {"name": s["name"], "design": s["design"], "id": s.get("id", "")})}


## Core.check, remembered, because the same ships are asked about many times.
static func check(design: Dictionary) -> Dictionary:
	var k := design.hash()
	if not _checks.has(k):
		if _checks.size() > 600:
			_checks.clear()
		_checks[k] = Core.check(design)
	return _checks[k]


static func price(design: Dictionary) -> int:
	return int(check(design).get("stats", {}).get("scrap", 0))


static func same_drawing(a: Dictionary, b: Dictionary) -> bool:
	return a["hull"] == b["hull"] and a["inside"] == b["inside"] and a["outside"] == b["outside"]


func cost() -> int:
	var n := 0
	for s in ships:
		n += price(s["design"])
	return n


func designs() -> Array:
	return ships.map(func(s: Dictionary) -> Dictionary: return s["design"])


## A name nobody else here has: "Lark", "Lark 2".
func free_name(want: String, but := -1) -> String:
	var taken := []
	for i in ships.size():
		if i != but:
			taken.append(ships[i]["name"])
	if want not in taken:
		return want
	var base := want
	var cut := want.rsplit(" ", true, 1)
	if cut.size() == 2 and cut[1].is_valid_int():
		base = cut[0]
	var n := 2
	while "%s %d" % [base, n] in taken:
		n += 1
	return "%s %d" % [base.left(36), n]


func add(design: Dictionary, id := "", ship_name := "") -> void:
	ships.append({"name": free_name(ship_name if ship_name != "" else design["name"]), "design": design.duplicate(true), "id": id})
	_touched()


func swap(i: int, design: Dictionary, id := "") -> void:
	ships[i] = {"name": free_name(design["name"], i), "design": design.duplicate(true), "id": id}
	_touched()


func remove(i: int) -> Dictionary:
	var s: Dictionary = ships[i]
	ships.remove_at(i)
	_touched()
	return s


func put_back(i: int, s: Dictionary) -> void:
	ships.insert(mini(i, ships.size()), s)
	_touched()


func lead(i: int) -> void:
	ships.push_front(ships.pop_at(i))
	_touched()


func rename(i: int, n: String) -> void:
	ships[i]["name"] = free_name(n, i)
	_touched()


func clear() -> void:
	ships.clear()
	_touched()


func become(other: Fleet) -> void:
	name = other.name
	ships = other.ships.duplicate(true)
	why = other.why
	changed.emit()


func _touched() -> void:
	why = ""
	changed.emit()


## This drawing came back from the drawing board. Every ship made from the old one follows it, unless `only`.
func redrawn(i: int, design: Dictionary, id: String, only := false) -> void:
	var old: Dictionary = ships[i]["design"]
	for k in ships.size():
		var s: Dictionary = ships[k]
		if k == i or (not only and same_drawing(s["design"], old)):
			# A name taken from the drawing ("Lark", "Lark 2") follows it; one the player gave stays.
			if (s["name"] == old["name"] or (s["name"].begins_with(old["name"] + " ") and s["name"].substr(old["name"].length() + 1).is_valid_int())) and design["name"] != old["name"]:
				s["name"] = free_name(design["name"], k)
			s["design"] = design.duplicate(true)
			s["id"] = id
	_touched()


func sharing(i: int) -> int:
	return ships.filter(func(s: Dictionary) -> bool: return same_drawing(s["design"], ships[i]["design"])).size()


# ---- to battle ----

## One side of a battle setup.
func side(ember: bool, first_id: int, words := "") -> Dictionary:
	var out := []
	for i in ships.size():
		out.append({"id": first_id + i, "name": ships[i]["name"], "design": ships[i]["design"]})
	return {"faction": "ember" if ember else "halyard", "name": words if words != "" else name, "ships": out}


## A whole battle. `how`: {env, ambush, base, seed, ember (side 0 flies Ember)}, all optional.
static func battle(a: Fleet, b: Fleet, how := {}) -> Dictionary:
	var e: bool = how.get("ember", false)
	return {"rules": Core.version["rules"], "seed": how.get("seed", 1), "env": how.get("env", "clear"), "sides": [a.side(e, 1), b.side(not e, 101)],
		"ambush": how.get("ambush"), "base": how.get("base"), "withdraw": []}


## The fleet that sailed on one side of a battle setup.
static func from_side(s: Dictionary) -> Fleet:
	var f := Fleet.new()
	f.name = s["name"]
	for x in s["ships"]:
		f.ships.append({"name": x["name"], "design": x["design"], "id": ""})
	return f


# ---- fleets kept in the profile: id -> {name, ships, why, time, star} ----

static func kept() -> Array:
	var out := []
	for id in Saves.profile.get("fleets", {}):
		var e: Dictionary = Saves.profile["fleets"][id]
		out.append({"id": id, "fleet": e, "time": e.get("time", 0), "star": e.get("star", false)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] > b["time"] if a["star"] == b["star"] else a["star"])
	return out


func keep(id := "") -> String:
	if not Saves.profile.has("fleets"):
		Saves.profile["fleets"] = {}
	var given := id != ""
	while id == "" or (not given and Saves.profile["fleets"].has(id)): # two kept in one second never share a name
		id = "f%x%03x" % [int(Time.get_unix_time_from_system()), randi() % 4096]
	var e := data().duplicate(true)
	e["time"] = int(Time.get_unix_time_from_system())
	e["star"] = Saves.profile["fleets"].get(id, {}).get("star", false)
	Saves.profile["fleets"][id] = e
	Saves.touch()
	return id


static func forget_checks() -> void:
	_checks.clear()
