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
## The save this war was last written to or read from: where to go back to when something breaks.
static var kept := ""
## The campaign has moved on, but could not be written yet. Until it is, the finished mission's own save stays.
static var owed := false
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
	if Saves.newer("campaign"):
		Core.error = Saves.NEWER
		return false
	# The only sound copy of a campaign may be inside a save of the mission. It is put aside before that save goes.
	var found := campaign_found()
	if found != "" and not _put_aside(_standing()):
		return false
	if not Core.campaign_new(_luck(), level):
		return false
	difficulty = level
	owed = true
	return campaign_settle()


## False when it could not be written; Core.error says why.
static func campaign_keep() -> bool:
	var text := Core.campaign_save()
	if text == "":
		return false
	if not Saves.write("campaign", {"campaign": text}, {"level": difficulty, "title": _how_far(text)}):
		Core.error = Saves.error
		return false
	return true


## Writes a campaign that could not be written before, and only then lets the finished mission's save go.
static func campaign_settle() -> bool:
	if owed and campaign_keep():
		owed = false
		Saves.remove("war_campaign")
	return not owed


## Loads the campaign from disk if none is in hand. False when there is none, or when it cannot be opened: Core.error then says why.
static func campaign_ready() -> bool:
	if not Core.campaign_view().is_empty():
		return true
	Core.error = ""
	if not Saves.exists("campaign"):
		return false
	var d: Variant = Saves.read("campaign", func(x: Variant) -> bool: return x is Dictionary and x.get("campaign") is String and Core.campaign_load(x["campaign"]))
	if d == null:
		Core.error = Saves.error
	return d != null


# ---- two campaigns, and only one place: the other is put aside, never written over ----

const ASIDE := "campaign_aside_"


## A campaign that nobody has opened yet, tried out where it can do no harm. {} when it is not sound.
static func _campaign_in(text: Variant) -> Dictionary:
	if not text is String or text == "":
		return {}
	var said: Variant = JSON.parse_string(SdCore.new().campaign_load(text))
	if not said is Dictionary or not said.get("ok", false):
		return {}
	var c: Variant = JSON.parse_string(text)
	return c if c is Dictionary and c.get("done") is Array else {}


static func _is_mission(x: Variant) -> bool:
	if not x is Dictionary or str(x.get("kind")) != "campaign" or not x.get("war") is String or _campaign_in(x.get("campaign")).is_empty():
		return false
	var said: Variant = JSON.parse_string(SdCore.new().war_load(x["war"]))
	return said is Dictionary and said.get("ok", false)


static func _how_far(text: String) -> String:
	var c: Variant = JSON.parse_string(text)
	var n: int = c["done"].size() if c is Dictionary and c.get("done") is Array else 0
	return "Your campaign, %d of 12 missions done" % n


## The campaign on the disk and the mission half done in it: {campaign, mission}, {campaign} or {}.
static func _standing() -> Dictionary:
	if Saves.newer("campaign"):
		return {}
	var out := {}
	var d: Variant = Saves.peek("campaign", func(x: Variant) -> bool: return x is Dictionary and not _campaign_in(x.get("campaign")).is_empty())
	var m: Variant = Saves.peek("war_campaign", _is_mission)
	if d != null:
		out["campaign"] = d["campaign"]
	elif m != null:
		out["campaign"] = m["campaign"]
	if m != null:
		out["mission"] = m
	return out


## What would be lost if the campaign `text` took the place of the one on the disk: {campaign, mission} or {}.
## `with` is the save the mission would go on from, and is not lost itself.
static func _would_lose(text: String, with := "") -> Dictionary:
	var here := _standing()
	if with == "war_campaign":
		here.erase("mission")
	if not here.has("campaign"):
		return {}
	var a := _campaign_in(here["campaign"])
	var b := _campaign_in(text)
	if b.is_empty():
		return {}
	var same_start: bool = a.get("seed") == b.get("seed") and a.get("difficulty") == b.get("difficulty")
	if same_start and a["done"] == b["done"]:
		return {} # the same mission of the same campaign: an older save of it is what was asked for
	if not here.has("mission") and (a["done"].is_empty() or same_start and a["done"] == b["done"].slice(0, a["done"].size())):
		return {} # nothing has been done in it that the other has not done too
	return here


## How the campaign that opening this save would put aside is called; "" when it puts nothing aside.
static func moves_aside(name: String) -> String:
	var d: Variant = Saves.peek(name, _is_mission)
	var lose := _would_lose(d["campaign"], name) if d != null else {}
	return "" if lose.is_empty() else _how_far(lose["campaign"])


## Would opening this save go on from an earlier point of the mission that is half done now?
static func goes_back(name: String) -> bool:
	return name != "war_campaign" and Saves.exists("war_campaign") and Saves.peek(name, _is_mission) != null and moves_aside(name) == ""


## Writes `what` under a name made from its contents. A file already there counts only if it opens and holds the very same.
static func _keep_aside(prefix: String, what: Dictionary, about: Dictionary) -> bool:
	var text := JSON.stringify(what, "", true, true)
	var name := prefix + text.sha256_text().left(12)
	if Saves.peek(name) == Core.ints(JSON.parse_string(text)):
		return true
	return Saves.write(name, what, about)


## Keeps a campaign beside the one in use. The name comes from what is in it, so nothing is ever written over.
static func _put_aside(what: Dictionary) -> bool:
	if what.is_empty():
		return true
	var level: String = _campaign_in(what["campaign"]).get("difficulty", "journeyman")
	var title := _how_far(what["campaign"]) + (", and one half done" if what.has("mission") else "")
	if not _keep_aside(ASIDE, what, {"title": title, "level": level}):
		Core.error = "Your other campaign could not be put aside, so nothing was changed. " + Saves.error
		return false
	UI.toast.call_deferred("%s, was put aside. It is under Load on the campaign page." % _how_far(what["campaign"]))
	return true


## Brings back a campaign that was put aside, and puts aside the one in use.
static func campaign_swap(name: String) -> bool:
	if not name.begins_with(ASIDE) or not campaign_settle():
		return false
	var d: Variant = Saves.read(name, func(x: Variant) -> bool: return x is Dictionary and not _campaign_in(x.get("campaign")).is_empty())
	if d == null:
		Core.error = Saves.error
		return false
	var here := _standing()
	if here != d and not _put_aside(here):
		return false
	if not Core.campaign_load(d["campaign"]):
		return false
	live = false
	difficulty = Core.campaign_view()["difficulty"]
	if not campaign_keep():
		return false
	if _is_mission(d.get("mission")):
		var m: Dictionary = d["mission"]
		if not Saves.write("war_campaign", m, {"title": "%s, half done" % Core.campaign_view()["briefing"]["name"], "kind": "campaign", "level": difficulty, "auto": true}):
			Core.error = Saves.error
			return false # it stays where it was put aside, whole
	else:
		Saves.remove("war_campaign")
	Saves.remove(name)
	return true


## The campaign's own file is gone or past reading, but this save holds a sound copy. "" when there is none, or no need.
static func campaign_found() -> String:
	if Saves.newer("campaign") or Saves.peek("campaign", func(x: Variant) -> bool: return x is Dictionary and not _campaign_in(x.get("campaign")).is_empty()) != null:
		return ""
	var names := ["war_campaign"]
	for x in Saves.list("war_slot_"):
		names.append(x["name"])
	for n: String in names:
		if Saves.peek(n, _is_mission) != null:
			return n
	return ""


## Takes the campaign out of the save that `campaign_found` named. The save itself stays.
static func campaign_rescue() -> bool:
	var name := campaign_found()
	var d: Variant = Saves.peek(name, _is_mission) if name != "" else null
	if d == null or not Core.campaign_load(d["campaign"]):
		return false
	difficulty = Core.campaign_view()["difficulty"]
	return campaign_keep()


static func start_mission() -> bool:
	if not campaign_settle():
		return false
	if not Core.campaign_start():
		return false
	difficulty = Core.campaign_view()["difficulty"]
	_fresh("campaign")
	save_auto() # when this fails the player is told, and may play on
	return true


## Ends the mission and hands it to the campaign. {} when it cannot (see Core.error).
static func finish_mission() -> Dictionary:
	var d := Core.campaign_finish()
	if d.is_empty():
		return {}
	live = false
	_learn(d["unlocked"])
	owed = true
	campaign_settle()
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
	save_auto()
	return true


## For pictures and tests: any mission on its own, or a conquest, played on by itself for some minutes.
static func rehearse(a: Dictionary) -> bool:
	var ok: bool
	if a.has("mission"):
		var map := Core.mission_map(a["mission"])
		if a.has("crowd"):
			_crowd(map, int(a["crowd"]))
		ok = Core.war_new(map, int(a.get("seed", 5)), a.get("level", "journeyman"))
	else:
		ok = Core.war_new(Core.conquest_map({"size": a.get("size", "small"), "faction": a.get("faction", "halyard"), "seed": int(a.get("seed", 5))}), int(a.get("seed", 5)), "journeyman")
	if ok:
		_fresh("conquest")
		difficulty = a.get("level", "journeyman")
		for i in int(float(a.get("minutes", 0)) * 60.0):
			Core.war_step(1.0)
	return ok


## A mission as full as it can get late on: every job on the list, and `n` squads of ours in the field.
static func _crowd(map: Dictionary, n: int) -> void:
	for o: Dictionary in map["objectives"]:
		o["shown"] = true
		o.erase("if")
	for q: Dictionary in map["squads"]:
		if q["side"] == 0:
			q["present"] = n > 0
			q.erase("if")
			n -= 1


# ---- two conquests, and only one place: here too the other is put aside ----

const WAR_ASIDE := "conquest_aside_"


## The war in a conquest's save as a player knows it: {name, t}. {} when it is no conquest, or does not open.
static func _conquest_in(x: Variant) -> Dictionary:
	if not x is Dictionary or str(x.get("kind")) == "campaign" or not x.get("war") is String:
		return {}
	var sd := SdCore.new()
	var said: Variant = JSON.parse_string(sd.war_load(x["war"]))
	if not said is Dictionary or not said.get("ok", false):
		return {}
	said = JSON.parse_string(sd.war_view_light(0))
	return said["v"] if said is Dictionary and said.get("ok", false) else {}


static func _is_conquest(x: Variant) -> bool:
	return not _conquest_in(x).is_empty()


## The conquest that opening `name` would take the place of, whole; {} when nothing would be lost.
## That is the war in hand when its own last save is opened from inside it, and otherwise the one on the disk.
static func _other_war(name: String, in_war := false) -> Dictionary:
	var next: Variant = Saves.peek(name, _is_conquest)
	if next == null:
		return {}
	var here: Variant = null
	if name != "war_conquest":
		here = Saves.peek("war_conquest", _is_conquest)
	elif in_war and kind == "conquest":
		here = _in_hand()
	return here if here is Dictionary and not here.is_empty() and here["war"] != next["war"] else {}


## How the war that opening this save would put aside is called; "" when it puts none aside.
static func war_aside(name: String, in_war := false) -> String:
	var other := _other_war(name, in_war)
	return "" if other.is_empty() else _war_title(_conquest_in(other))


static func _put_war_aside(what: Dictionary) -> bool:
	if what.is_empty():
		return true
	var title := _war_title(_conquest_in(what))
	if not _keep_aside(WAR_ASIDE, what, {"title": title, "kind": "conquest", "level": str(what.get("difficulty", "journeyman"))}):
		Core.error = "Your other war could not be put aside, so nothing was changed. " + Saves.error
		return false
	UI.toast.call_deferred("%s, was put aside. It is under Load on the Conquest page." % title)
	return true


## Before another save is opened from inside a war: keeps the war in hand. False when it cannot be kept; Core.error says why.
## Its own last save is not written over when that is the one to be opened: a conquest is then put aside, and a mission goes back.
## A last save that does not open is refused here, while there is still a war in hand.
static func leave_hand(name: String) -> bool:
	if not live:
		return true
	if name != auto_name():
		return save_auto()
	return last_opens() and (kind == "campaign" or _put_war_aside(_other_war(name, true)))


## Whether the war in hand could go back to its own last save. False when no copy of it is sound; Core.error says what to do.
static func last_opens() -> bool:
	if Saves.peek(auto_name(), _is_mission if kind == "campaign" else _is_conquest) != null:
		return true
	Core.error = "That save is damaged and does not open. Go on here: the next save takes its place."
	return false


# ---- saves ----

static func auto_name() -> String:
	return "war_" + kind


## Where to go back to when the war in hand has broken: the save it was last kept in. "" when there is none.
static func last_save() -> String:
	for name in [kept, auto_name()]:
		if name != "" and Saves.exists(name):
			return name
	return ""


static func _war_title(v: Dictionary) -> String:
	return "%s, %s in" % [v.get("name", "A war"), UI.clock(v.get("t", 0))]


## The war in hand as a save holds it. {} when it cannot be had.
static func _in_hand() -> Dictionary:
	var text := Core.war_save()
	var campaign := Core.campaign_save() if text != "" and kind == "campaign" else ""
	if text == "" or (kind == "campaign" and campaign == ""):
		return {}
	return {"kind": kind, "difficulty": difficulty, "memo": memo, "war": text, "campaign": campaign}


static func save_auto() -> bool:
	return save_as(auto_name(), true)


static func save_as(name: String, auto := false) -> bool:
	if not live:
		return false
	var t := Time.get_ticks_msec()
	var data := _in_hand()
	if data.is_empty():
		return false
	var ok := Saves.write(name, data, {"title": _war_title(Core.war_view_light()), "kind": kind, "level": difficulty, "auto": auto})
	if ok:
		kept = name
	else:
		Core.error = Saves.error
	auto_save_took = Time.get_ticks_msec() - t
	return ok


## Opens a save. Older copies are tried when the newest cannot be used. False leaves no war in hand (see Core.error).
static func load_from(name: String) -> bool:
	live = false
	var moved := false
	var next: Variant = Saves.peek(name, _is_mission)
	if next != null:
		# A finished mission that is not written yet comes first, and whatever this would write over is put aside.
		if not campaign_settle() or not _put_aside(_would_lose(next["campaign"], name)):
			Core.war_close()
			return false
		var here := _campaign_in(_standing().get("campaign"))
		var then := _campaign_in(next["campaign"])
		moved = here.get("seed") != then["seed"] or here.get("done") != then["done"] or campaign_found() != ""
	elif not _put_war_aside(_other_war(name)):
		Core.war_close()
		return false
	var why := ["", 0]
	var d: Variant = Saves.read(name, func(x: Variant) -> bool:
		if not x is Dictionary or not x.get("war") is String or not x.get("campaign", "") is String:
			return false
		# The war first: a save that does not open must not leave its older campaign in hand, to be written over the real one.
		if Core.war_load(x["war"]) and (str(x.get("kind")) != "campaign" or Core.campaign_load(x["campaign"])):
			return true
		why[0] = Core.error
		return false)
	if d == null:
		Core.war_close()
		Core.error = Saves.error if why[0] == "" or Saves.newer(name) else why[0]
		return false
	_fresh("campaign" if str(d.get("kind")) == "campaign" else "conquest")
	difficulty = d["difficulty"] if LEVELS.any(func(l: Array) -> bool: return l[0] == str(d.get("difficulty"))) else "journeyman"
	_remember(d.get("memo"))
	kept = name
	if kind == "campaign":
		owed = false # the campaign in hand is now the one from this save
		# The disk follows at once, so that no two files tell different stories.
		if moved and campaign_keep() and name != "war_campaign":
			save_auto()
	var rules := Saves.rules_of(name)
	if kind == "conquest" and name != "war_conquest" and save_auto() and name.begins_with(WAR_ASIDE):
		Saves.remove(name) # it is in use again
	if rules > 0 and rules < Core.version["rules"]:
		UI.toast.call_deferred("This war began under older rules. It goes on as it was, and battles from here on use today's.")
	return true


## Takes the screen's memory from a save, leaving out what no screen could use.
static func _remember(m: Variant) -> void:
	if not m is Dictionary:
		return
	var number := func(x: Variant) -> bool: return x is int or (x is float and is_finite(x))
	for k in ["speed", "note", "line", "since", "dist", "chosen"]:
		if number.call(m.get(k)):
			memo[k] = m[k]
	if memo["speed"] not in [1, 2, 4]:
		memo["speed"] = 1
	if m.get("focus") is Array and m["focus"].size() == 2 and m["focus"].all(number):
		memo["focus"] = m["focus"]
	if m.get("plans") is Dictionary:
		for id: Variant in m["plans"]:
			var task: Variant = m["plans"][id]
			if str(id).is_valid_int() and task is Dictionary and task.get("k") is String:
				memo["plans"][str(id)] = task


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
