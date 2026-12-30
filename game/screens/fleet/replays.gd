class_name Replays
extends RefCounted
## Battles kept to be watched again. Only the setup is stored: the same setup is the same battle.
## Every fight outside the war is noted by itself; the oldest go when there are more than RECENT, except those the player keeps.

const RECENT := 12


## Remembers a fight that was just watched. Returns its id.
static func note(setup: Dictionary, title: String, info := {}) -> String:
	var key: int = JSON.stringify(setup).hash()
	for r in list():
		if r["about"].get("key", 0) == key:
			return r["id"]
	var id := _write("", setup, {"title": title, "keep": false, "star": false, "key": key, "end": ending(info), "line": line(setup)})
	var loose := list().filter(func(r: Dictionary) -> bool: return not r["about"].get("keep", false))
	for r in loose.slice(RECENT):
		Saves.remove(r["id"])
	return id


## Keeps a battle until the player deletes it. Returns its id, "" when it could not be saved.
static func keep(setup: Dictionary, title: String, info := {}) -> String:
	var key: int = JSON.stringify(setup).hash()
	for r in list():
		if r["about"].get("key", 0) == key:
			change(r["id"], {"keep": true, "title": title})
			return r["id"]
	return _write("", setup, {"title": title, "keep": true, "star": false, "key": key, "end": ending(info), "line": line(setup)})


static func _write(id: String, setup: Dictionary, about: Dictionary) -> String:
	if id == "":
		id = "replay_%x%03x" % [int(Time.get_unix_time_from_system()), randi() % 4096]
	return id if Saves.write(id, setup, about) else ""


## [{id, time, about: {title, keep, star, end, line}}], starred first, then newest.
static func list() -> Array:
	var out := Saves.list("replay_").map(func(e: Dictionary) -> Dictionary: return {"id": e["name"], "time": e["time"], "about": e["about"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: bool = a["about"].get("star", false)
		return a["time"] > b["time"] if x == b["about"].get("star", false) else x)
	return out


## The battle's setup, or {} when it cannot be read.
static func setup(id: String) -> Dictionary:
	var v: Variant = Saves.read(id)
	return Core.setup_today(v) if v is Dictionary else {}


static func change(id: String, with: Dictionary) -> void:
	var s := setup(id)
	if s.is_empty():
		return
	for r in list():
		if r["id"] == id:
			var a: Dictionary = r["about"]
			a.merge(with, true)
			Saves.write(id, s, a)


static func remove(id: String) -> void:
	Saves.remove(id)


static func ending(info: Dictionary) -> String:
	if not info.has("outcome"):
		return ""
	var v: String = info["outcome"]["verdict"]
	var t := UI.clock(info.get("seconds", 0.0))
	if v == "draw":
		return "Nobody won, %s" % t
	return "%s won in %s" % [info["setup"]["sides"][0 if v == "side0" else 1]["name"], t]


## "3 ships against 2, in burning dust"
static func line(setup: Dictionary) -> String:
	var n: int = setup["sides"][0]["ships"].size()
	var m: int = setup["sides"][1]["ships"].size()
	var s := "%s against %s" % [UI.count(n, "ship"), str(m) if m > 0 else "a base"]
	if m > 0 and setup.get("base") != null:
		s += " and a base"
	return s + ", " + Places.of(setup.get("env", "clear"))["in"]
