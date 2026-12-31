extends Node
## Plays a whole campaign, or a Conquest war to its end, through the screens, and writes down how it went.
## tools/play.sh runs it in stretches; each picks up the last one from the saves the game itself made.
##   PLAY=campaign WAY=0|1 LEVEL=journeyman SEED=3 COUNT=missions this time   (WAY: which answer is given to every question)
##   PLAY=conquest FACTION=halyard|ember LEVEL=.. SEED=.. SIZE=small
##   PLAY=mission MISSION=kiln LEVEL=master SEED=..

const Player := preload("res://tests/player.gd")
const LIMIT := 5400.0 # map seconds before a mission is called stuck
const TRIES := 4

var smoke: Node
var dev: Node
var me := Player.new()
var rows := []
var _low := {}


func env(k: String, none: String) -> String:
	return OS.get_environment(k) if OS.get_environment(k) != "" else none


func ok(good: bool, what: String) -> void:
	smoke.ok(good, what)


func until(what: Callable, secs := 60.0) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000.0:
		if what.call():
			return true
		await dev.frames(1)
	return false


func press(words: String) -> bool:
	if not await until(func() -> bool: return dev.find_button(words) != null and not dev.find_button(words).disabled, 10.0):
		ok(false, "\"%s\" on %s" % [words, App.screen_name])
		return false
	dev.find_button(words).pressed.emit()
	await dev.frames(2)
	return true


func on(name: String) -> bool:
	return await until(func() -> bool: return App.screen_name == name and not App._busy and App.screen != null and App.screen.is_inside_tree(), 20.0)


func run() -> void:
	App.allow_saves = true
	me.answer = int(env("WAY", "0"))
	me.log_on = env("LOUD", "") != ""
	match env("PLAY", "campaign"):
		"campaign": await campaign()
		"conquest": await conquest()
		"mission": await missions()
	App.allow_saves = false


# ---- one war ----

## Plays the war on the screen until it is over. Gives what is worth writing down.
func war() -> Dictionary:
	var row := {"t": 0.0, "battles": 0, "won": 0, "lost": 0, "kills": 0, "redrafts": 0, "fuel": INF, "ammo": INF, "scrap": INF, "status": "running", "fights": 0.0, "short": {}, "ms": Time.get_ticks_msec()}
	while App.screen_name == "war":
		var w := App.screen
		if w == null or w.view.is_empty() or App._busy:
			await dev.frames(1)
			continue
		if w.view["status"] != "running":
			await until(func() -> bool: return App.screen_name != "war", 20.0)
			break
		_note(row, w.view)
		if w.view["t"] > LIMIT:
			row["status"] = "stuck"
			break
		if w.view["battle"] != null:
			if not w.view["battle"]["ours"]:
				await until(func() -> bool: return not w.busy and w.view["battle"] == null)
				continue
			if not await _battle(row):
				row["status"] = "broken"
				break
			continue
		if w.view["choice"] != null:
			var o: Array = w.view["choice"]["options"]
			await press(o[me.answer][0])
			await until(func() -> bool: return not w.busy and w.view["choice"] == null, 5.0)
			continue
		me.think(w)
		for i in 8:
			if App.screen != w or w.view["battle"] != null or w.view["choice"] != null or w.view["status"] != "running":
				break
			Core.war_step(0.5)
			if i % 4 == 3:
				w.refresh()
		await dev.frames(1)
	row["ms"] = Time.get_ticks_msec() - row["ms"]
	return row


func _note(row: Dictionary, v: Dictionary) -> void:
	row["t"] = v["t"]
	for k in [["battles", "fought"], ["won", "won"], ["lost", "ships_lost"], ["kills", "kills"]]:
		row[k[0]] = v["tally"][k[1]]
	row["jobs"] = v["objectives"].filter(func(o: Dictionary) -> bool: return not o["main"]).map(func(o: Dictionary) -> String: return ("+" if o["state"] == "done" else "-") + o["id"])
	# How often, and for how long, each supply held things up.
	me.v = v
	var now := me.short_of()
	for k in now:
		var x: Array = row["short"].get(k, [0, 0.0, false, v["t"]])
		if now[k]:
			x[0] += int(not x[2])
			x[1] += v["t"] - x[3]
		x[2] = now[k]
		x[3] = v["t"]
		row["short"][k] = x
	if v["bases"].is_empty():
		return
	for k in ["fuel", "ammo", "scrap"]:
		var n := 0.0
		for b in v["bases"]:
			n += b["stock"][k]
		row[k] = minf(row[k], n)


func _battle(row: Dictionary) -> bool:
	if not await press("Just tell me how it ends"):
		return false
	if not await until(func() -> bool: return dev.find_button("Carry on") != null, 90.0):
		ok(false, "the report opens after a battle: %s" % Core.error)
		return false
	var r := WarGame.report
	var we: int = r["we"]
	var won: bool = r["outcome"]["verdict"] == "side%d" % we
	row["fights"] += r["outcome"]["ticks"] / 20.0
	var cost := 0.0
	for x in r["outcome"]["ships"]:
		if x["side"] == we and (x["state"] == "wreck" or x["condition"]["hull"] <= 0.0 or x["state"] == "drifting" and not won):
			cost += 1.0
	me.say("battle %s against %s: %s, lost %d" % [r["pending"]["setup"]["sides"][we]["name"], r["pending"]["setup"]["sides"][1 - we]["name"], "won" if won else r["outcome"]["verdict"], cost])
	# A token is for the battle that would lose the war, not for a scratch.
	# Once only for each battle, so the button is not always there. Whoever the mission hangs on is worth a token by itself.
	var again: BaseButton = dev.find_button("Redraft (%d left)" % r["tokens"])
	var us: Dictionary = r["pending"]["setup"]["sides"][we]
	var dear: bool = me.v.get("squads", []).any(func(q: Dictionary) -> bool: return q["locked"] and q["name"] == us["name"])
	if again != null and not won and cost >= (1.0 if dear else maxf(2.0, us["ships"].size() * 0.6)):
		row["redrafts"] += 1
		await press("Redraft (%d left)" % r["tokens"])
		await press("Spend a token")
	else:
		await press("Carry on")
	if await until(func() -> bool: return App.screen != null and (App.screen_name != "war" or not App.screen.busy or (App.screen.view["battle"] != null or App.screen.view["choice"] != null) and (UI.top_sheet() != null or App.screen.room != null)), 20.0):
		return true
	var w := App.screen
	print("     after the report: screen %s, busy %s, battle %s, choice %s, status %s, sheet %s, core %s" % [App.screen_name, w.busy, w.view["battle"], w.view["choice"], w.view["status"], UI.top_sheet(), Core.war_view(0)["battle"]])
	return false


# ---- the campaign ----

func campaign() -> void:
	var count := int(env("COUNT", "3"))
	var notes := Saves.dir + "/playthrough.json"
	var have := FileAccess.get_file_as_string(notes)
	rows = JSON.parse_string(have) if have != "" else []
	WarGame.live = false
	await App.go("campaign")
	await dev.frames(3)
	if not Saves.exists("campaign"):
		rows = []
		WarGame.next_seed = int(env("SEED", "3"))
		await press(WarGame.level_name(env("LEVEL", "journeyman")))
	elif Core.campaign_view()["next"] >= 12:
		_table()
		return
	else:
		App.screen._brief()
		await dev.frames(2)
	for i in count:
		var m: Dictionary = Core.campaign_view()["briefing"]
		await press("Begin")
		if not await on("war"):
			return
		var r := await war()
		r["id"] = m["id"]
		r["name"] = m["name"]
		if not await on("campaign"):
			ok(false, "%s ends: %s" % [m["name"], r])
			rows.append(r)
			break
		await dev.frames(3)
		var won: bool = dev.find_button("Try again") == null
		r["status"] = "won" if won else "lost"
		var d: Array = Core.campaign_view()["done"]
		if won:
			r["t"] = d[-1]["t"]
			r["jobs"] = d[-1]["optional"]
		rows.append(r)
		_line(r)
		_keep(notes)
		if not won:
			var losses := 0
			for x in range(rows.size() - 1, -1, -1):
				if rows[x]["id"] == m["id"] and rows[x]["status"] == "lost":
					losses += 1
			if losses >= TRIES:
				ok(false, "%s was lost %d times" % [m["name"], losses])
				break
			await press("Try again")
			continue
		if dev.find_button("How it ends") != null:
			var e: String = Core.campaign_view()["ending"]
			await press("How it ends")
			var n := 0
			while App.screen_name in ["campaign", "ending"] and n < 40:
				dev.find_button("Next line" if dev.find_button("Next line") != null else "Main menu").pressed.emit()
				await dev.frames(2)
				n += 1
			ok(await on("main_menu"), "the ending leads to the main menu")
			print("     ENDING %s, flags %s" % [e, Core.campaign_view()["flags"]])
			rows.append({"id": "ending", "name": e, "status": "won"})
			_keep(notes)
			break
		await press("Next mission")
	_table()


func _keep(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()


func _num(x: float) -> String:
	return "-" if x == INF or x > 1e9 else str(roundi(x))


func _line(r: Dictionary) -> void:
	print("     %-16s %-5s %s, %d battles, lost %d, beat %d, low fuel %s ammo %s scrap %s, redrafts %d, jobs %s, short %s, fights %d s (%d s)" % [r["name"], r["status"], UI.clock(r["t"]), r["battles"], r["lost"], r["kills"], _num(r["fuel"]), _num(r["ammo"]), _num(r["scrap"]), r["redrafts"], r.get("jobs", []), _short(r), r["fights"], r["ms"] / 1000])


func _short(r: Dictionary) -> String:
	return ", ".join(["fuel", "ammo", "mending", "building"].map(func(k: String) -> String:
		var x: Array = r["short"].get(k, [0, 0.0])
		return "%d (%d s)" % [x[0], x[1]]))


func _table() -> void:
	print("| Mission | Map time | Battles (won) | Ships lost / beaten | Short of fuel, ammo, scrap to mend, scrap to build: times (s) | Redrafts | Retries | Optional jobs done |")
	print("|---|---|---|---|---|---|---|---|")
	var tries := {}
	for r in rows:
		if r["id"] == "ending":
			print("Ending: ", r["name"])
			continue
		if r["status"] != "won":
			tries[r["id"]] = tries.get(r["id"], 0) + 1
			continue
		print("| %s | %s | %d (%d) | %d / %d | %s | %d | %d | %s |" % [r["name"], UI.clock(r["t"]), r["battles"], r["won"], r["lost"], r["kills"], _short(r), r["redrafts"], tries.get(r["id"], 0), ", ".join(r.get("jobs", []))])


# ---- single missions and Conquest ----

func missions() -> void:
	ok(Core.campaign_new(5, "journeyman"), "a campaign")
	for id in env("MISSION", "slip_four").split(","):
		await App.go("war", {"rehearse": {"mission": id, "seed": int(env("SEED", "3")), "level": env("LEVEL", "journeyman"), "unlocked": env("KNOWN", "").split(",", false)}})
		await dev.frames(2)
		var r := await war()
		r["name"] = id
		if r["status"] == "running":
			await dev.frames(3)
			r["status"] = "won" if App.screen_name == "conquest" and App.screen.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "The belt is yours") else "lost"
		_line(r)
		ok(r["status"] in ["won", "lost"], "%s comes to an end" % id)
		me = Player.new()
		me.answer = int(env("WAY", "0"))
		me.log_on = env("LOUD", "") != ""


func conquest() -> void:
	var side := env("FACTION", "halyard")
	WarGame.next_seed = int(env("SEED", "3"))
	ok(WarGame.start_conquest({"size": env("SIZE", "small"), "faction": side, "seed": int(env("SEED", "3"))}, env("LEVEL", "journeyman")), "a war: " + Core.error)
	await App.go("war", {"resume": true})
	await dev.frames(2)
	var r := await war()
	r["name"] = "%s, %s" % [side, env("SIZE", "small")]
	await until(func() -> bool: return App.screen_name == "conquest", 5.0)
	r["status"] = "won" if App.screen.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "The belt is yours") else ("lost" if r["status"] == "running" else r["status"])
	_line(r)
	ok(r["status"] in ["won", "lost"], "the war comes to an end")
