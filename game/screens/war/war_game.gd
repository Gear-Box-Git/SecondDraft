class_name WarGame
extends RefCounted
## The war in hand, whichever screen is showing: starting, saving, loading, and what the map screen must remember
## while the player is at the drawing board or watching a battle.

## A war is loaded in the engine and may go on.
static var live := false
## "campaign" or "conquest"
static var kind := ""
static var difficulty := "journeyman"
## Screen memory, kept with the save: where the camera was, what was read, orders to follow orders.
static var memo := {}
## The report of the battle just fought, for the map screen to show. {} when there is none.
static var report := {}
static var auto_save_took := 0
## For tests: the luck of the next war or campaign, once. 0 leaves it to chance.
static var next_seed := 0

const LEVELS := [
	["apprentice", "Apprentice", "Ember plans a step at a time, and starts with less. A line on the map always says what to do next."],
	["journeyman", "Journeyman", "A fair fight. Ember plans ahead and learns from what it sees. Short notes explain new things once."],
	["master", "Master", "Ember thinks often, draws ships to beat yours, and starts richer. Very few notes."],
	["foreman", "Foreman", "Ember wastes nothing. It never cheats: same rules, same sight, same dice. Very few notes."],
]


## What a level means, said of whoever is on the other side.
static func level_words(id: String, enemy := "Ember") -> String:
	for l in LEVELS:
		if l[0] == id:
			return l[2].replace("Ember", enemy)
	return ""


static func level_name(id: String) -> String:
	for l in LEVELS:
		if l[0] == id:
			return l[1]
	return id.capitalize()


static func _luck() -> int:
	randomize()
	var n := next_seed if next_seed != 0 else randi()
	next_seed = 0
	return n


static func _fresh(k: String) -> void:
	live = true
	kind = k
	report = {}
	memo = {"speed": 1, "note": 0, "line": 0, "plans": {}, "since": 0.0}


# ---- the campaign ----

static func campaign_new(level: String) -> bool:
	if not Core.campaign_new(_luck(), level):
		return false
	difficulty = level
	Saves.remove("war_campaign")
	return campaign_keep()


static func campaign_keep() -> bool:
	var text := Core.campaign_save()
	return text != "" and Saves.write("campaign", {"campaign": text}, {"level": difficulty})


## Loads the campaign from disk if none is in hand. False when there is none.
static func campaign_ready() -> bool:
	if not Core.campaign_view().is_empty():
		return true
	var d: Variant = Saves.read("campaign")
	return d is Dictionary and Core.campaign_load(d.get("campaign", ""))


static func start_mission() -> bool:
	if not Core.campaign_start():
		return false
	difficulty = Core.campaign_view()["difficulty"]
	_fresh("campaign")
	return save_auto()


## Ends the mission and hands it to the campaign. {} when it cannot (see Core.error).
static func finish_mission() -> Dictionary:
	var d := Core.campaign_finish()
	if d.is_empty():
		return {}
	live = false
	_learn(d["unlocked"])
	campaign_keep()
	Saves.remove("war_campaign")
	return d


# ---- conquest ----

static func start_conquest(setup: Dictionary, level: String) -> bool:
	var spec := Core.conquest_map(setup)
	if spec.is_empty():
		return false
	# What the player has earned elsewhere is known to both yards, so neither starts ahead.
	for s in spec["sides"]:
		s["unlocked"] = Saves.profile["unlocks"].duplicate()
	if not Core.war_new(spec, _luck(), level):
		return false
	difficulty = level
	_fresh("conquest")
	return save_auto()


## For pictures and tests: any mission on its own, or a conquest, played on by itself for some minutes.
static func rehearse(a: Dictionary) -> bool:
	var ok: bool
	if a.has("mission"):
		ok = Core.war_new(Core.mission_map(a["mission"]), int(a.get("seed", 5)), a.get("level", "journeyman"))
	else:
		ok = Core.war_new(Core.conquest_map({"size": a.get("size", "small"), "faction": a.get("faction", "halyard"), "seed": int(a.get("seed", 5))}), int(a.get("seed", 5)), "journeyman")
	if ok:
		_fresh("conquest")
		difficulty = a.get("level", "journeyman")
		for i in int(float(a.get("minutes", 0)) * 60.0):
			Core.war_step(1.0)
	return ok


# ---- saves ----

static func auto_name() -> String:
	return "war_" + kind


static func save_auto() -> bool:
	return save_as(auto_name(), true)


static func save_as(name: String, auto := false) -> bool:
	if not live:
		return false
	var t := Time.get_ticks_msec()
	var text := Core.war_save()
	if text == "":
		return false
	var v := Core.war_view_light()
	var data := {"kind": kind, "difficulty": difficulty, "memo": memo, "war": text, "campaign": Core.campaign_save() if kind == "campaign" else ""}
	var ok := Saves.write(name, data, {"title": "%s, %s in" % [v.get("name", "A war"), UI.clock(v.get("t", 0))], "kind": kind, "level": difficulty, "auto": auto})
	auto_save_took = Time.get_ticks_msec() - t
	return ok


static func load_from(name: String) -> bool:
	var d: Variant = Saves.read(name)
	if not d is Dictionary or not d.has("war"):
		Core.error = "This save cannot be read."
		return false
	if not Core.war_load(d["war"]):
		return false
	if d.get("campaign", "") != "":
		if not Core.campaign_load(d["campaign"]):
			return false
	_fresh(d.get("kind", "conquest"))
	difficulty = d.get("difficulty", "journeyman")
	memo.merge(d.get("memo", {}), true)
	return true


## New drawings belong to the player for good: the library, skirmish and later wars know them too.
static func _learn(keys: Array) -> void:
	for k in keys:
		if k not in Saves.profile["unlocks"]:
			Saves.profile["unlocks"].append(k)
			Saves.touch()


# ---- battles ----

## Settles the waiting battle for good and saves, and only then lets anyone see it.
## Gives the finished SdBattle, or null (see Core.error).
static func fight() -> SdBattle:
	var p: Variant = Core.war_pending()
	if p == null:
		return null
	var before := Core.war_view()
	var b: SdBattle = await Core.run_battle(p["setup"])
	if b == null:
		return null
	if not Core.war_resolve(p["id"], b):
		return null
	_write_report(p, b, before)
	save_auto()
	return b


## Settles a battle the player has no part in.
static func settle() -> bool:
	var p: Variant = Core.war_pending()
	if p == null:
		return true
	var b: SdBattle = await Core.run_battle(p["setup"])
	return b != null and Core.war_resolve(p["id"], b)


## The player pulled out while watching: the same battle comes back with a withdrawal in it, once.
static func fought_again(b: SdBattle) -> void:
	if b == null or report.is_empty() or report["withdrew"] or not live:
		return
	var i := Core.info(b)
	if i.get("setup", {}).get("withdraw", []).is_empty():
		return
	if Core.war_resolve(report["pending"]["id"], b):
		var p: Dictionary = report["pending"]
		_write_report(p, b, report["before"])
		report["withdrew"] = true
		save_auto()


static func _write_report(p: Dictionary, b: SdBattle, before: Dictionary) -> void:
	var after := Core.war_view()
	var i := Core.info(b)
	var we := 0 if p["sides"][0] == 0 else 1
	var news := []
	var last := 0
	for n in before["notices"]:
		last = maxi(last, n["id"])
	for n in after["notices"]:
		if n["id"] > last:
			news.append(n)
	var had: Array = before["wrecks"].map(func(w: Dictionary) -> int: return w["id"])
	report = {"pending": p, "we": we, "outcome": i["outcome"], "advice": i["advice"], "moments": i["moments"].slice(0, 6), "ships": i["ships"], "news": news, "before": before,
		"wrecks": after["wrecks"].filter(func(w: Dictionary) -> bool: return w["id"] not in had),
		"redraft": after["redraft"], "tokens": after["tokens"], "withdrew": false, "env": p["setup"]["env"]}


## Called by the battle screen when the player leaves it.
static func back_to_map(r: Dictionary) -> void:
	fought_again(r.get("battle"))
	App.go("war", {"resume": true}, true)
