extends Node
## Saves under attack: torn, missing, newer and hand-changed files, a folder that cannot be written, a war that breaks.
## SMOKE=saves tools/smoke.sh. More rounds of damage: HARM=200.

var smoke: Node
var dev: Node
var said: Array[String] = []
var _rng := RandomNumberGenerator.new()


func ok(good: bool, what: String) -> void:
	smoke.ok(good, what)


## A sentence for a player, not a parser's complaint.
func plain(s: String, what: String) -> void:
	var low := s.to_lower()
	ok(s.length() > 10 and s.ends_with(".") and not ["json", "line ", "column", "`", "{", "null", "error", "expected"].any(func(w: String) -> bool: return w in low), "%s is told in plain words: %s" % [what, s])


func hear(m: String) -> void:
	said.append(m)


func run() -> void:
	App.allow_saves = true
	Saves.recovered.connect(hear)
	_rng.seed = 5
	await copies()
	newer()
	await nowhere()
	await profile()
	await wars()
	await replays()
	await settings()
	Saves.recovered.disconnect(hear)
	UI.clear_toasts()
	App.allow_saves = false


func rounds(n: int) -> int:
	var h := OS.get_environment("HARM")
	return int(h) if h != "" else n


func bytes(name: String, copy := 0) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(Saves.path_of(name, copy))


func put(path: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(b)
	f.close()


## Puts text under a header that vouches for it, as somebody might who knows the format.
func forge(name: String, body: String, head := {}) -> void:
	var h := {"format": Saves.FORMAT, "sha": body.sha256_text(), "time": 5, "text": false, "about": {}, "rules": Core.version["rules"]}
	h.merge(head, true)
	put(Saves.path_of(name), (JSON.stringify(h) + "\n" + body).to_utf8_buffer())


## Cuts it short or changes some bytes.
func tear(b: PackedByteArray) -> PackedByteArray:
	if b.is_empty():
		return b
	b = b.duplicate()
	if _rng.randf() < 0.5:
		b.resize(_rng.randi() % b.size())
	for i in _rng.randi_range(0, 4):
		if b.size() > 0:
			b[_rng.randi() % b.size()] = _rng.randi() % 256
	return b


func harm(v: Variant, depth := 0) -> Variant:
	if (v is Dictionary or v is Array) and not v.is_empty() and (depth < 1 or _rng.randf() < 0.85):
		var k: Variant = v.keys()[_rng.randi() % v.size()] if v is Dictionary else _rng.randi() % v.size()
		if _rng.randf() < 0.1:
			if v is Dictionary: v.erase(k)
			else: v.remove_at(k)
		else:
			v[k] = harm(v[k], depth + 1)
		return v
	return [null, -1, 4e9, 1e300, "", "words", [], {}, true, [[]], {"a": 1}, 0.5][_rng.randi() % 12]


# ---- files ----

func copies() -> void:
	var name := "smoke_test"
	Saves.remove(name)
	for i in 5:
		ok(Saves.write(name, {"n": i, "deep": [1, 2.5, "three"]}, {"title": "Number %d" % i}), "writes")
	ok(Saves.read(name) == {"n": 4, "deep": [1, 2.5, "three"]}, "reads back the same")
	ok(range(1, 4).all(func(i: int) -> bool: return FileAccess.file_exists(Saves.path_of(name, i))), "three older copies are kept")
	ok(not DirAccess.get_files_at(Saves.dir).has(name + ".sd.tmp"), "nothing is left lying about")
	ok(said.is_empty(), "and nothing is said about it")
	# Torn: the copy before it.
	var whole := bytes(name)
	put(Saves.path_of(name), whole.slice(0, whole.size() - 4))
	var r: Variant = Saves.read(name)
	ok(r is Dictionary and r["n"] == 3, "a damaged file falls back to the copy before")
	await dev.frames(1)
	ok(said.size() == 1 and "damaged" in said[0], "and the player is told")
	plain("" if said.is_empty() else said[0], "an older copy")
	ok(Saves.read(name)["n"] == 3 and FileAccess.file_exists(Saves.path_of(name) + ".damaged"), "the copy has taken its place, the damaged one is kept aside")
	# Gone: still listed, still opened, and said.
	said.clear()
	DirAccess.remove_absolute(Saves.path_of(name))
	var l := Saves.list("smoke_")
	ok(l.size() == 1 and l[0]["older"] and Saves.exists(name), "a save with only copies left is still offered")
	ok(Saves.read(name) is Dictionary, "and opens")
	await dev.frames(1)
	ok(said.size() == 1 and "missing" in said[0], "and the player is told")
	# Stopped between writing and swapping: the new one is whole, so it counts.
	said.clear()
	Saves.write(name, {"n": 9})
	DirAccess.rename_absolute(Saves.path_of(name), Saves.path_of(name) + ".tmp")
	ok(Saves.list("smoke_").size() == 1 and Saves.read(name) == {"n": 9}, "a swap that was cut off is finished")
	put(Saves.path_of(name) + ".tmp", bytes(name).slice(0, 40))
	ok(Saves.read(name) == {"n": 9}, "a half written new file is not taken for a save")
	await dev.frames(1)
	ok(said.is_empty(), "neither needs a word")
	# A damaged file never becomes a copy.
	var before := bytes(name, 1)
	put(Saves.path_of(name), "rubbish".to_utf8_buffer())
	Saves.write(name, {"n": 10})
	ok(bytes(name, 1) == before, "a damaged file never pushes out a good copy")
	# Nothing is never written.
	ok(not Saves.write(name, "") and not Saves.write(name, {}) and not Saves.write(name, "  \n") and Saves.read(name) == {"n": 10}, "an empty save is never written")
	plain(Saves.error if Saves.error != "" else said[0], "an empty save")
	ok(Saves.write(name, "text \"as is\" 18446744073709551615") and Saves.read(name) == "text \"as is\" 18446744073709551615", "text comes back untouched")
	# Everything torn at once.
	for round in rounds(30):
		Saves.remove(name)
		for i in 3: Saves.write(name, {"n": i, "words": "é".repeat(40)})
		for i in 4: put(Saves.path_of(name, i), tear(bytes(name, i)))
		Saves.list("smoke_")
		var got: Variant = Saves.read(name)
		if got == null: plain(Saves.error, "a save past saving")
		else: ok(got is Dictionary and got.get("words") == "é".repeat(40), "what opens is whole")
	Saves.remove(name)
	ok(not Saves.exists(name) and Saves.list("smoke_").is_empty() and not Array(DirAccess.get_files_at(Saves.dir)).any(func(f: String) -> bool: return f.begins_with(name)), "removed means gone, copies and all")
	said.clear()
	smoke._ears.errors.clear() # bad UTF-8 is mentioned in the log by the engine, which is fair


func newer() -> void:
	var name := "war_newer"
	for h: Dictionary in [{"format": Saves.FORMAT + 1, "sha": "made some other way"}, {"rules": Core.version["rules"] + 1}]:
		said.clear()
		forge(name, "{\"what\": \"ever\"}", h)
		var was := bytes(name)
		ok(Saves.read(name) == null and "newer version" in Saves.error, "a newer save is refused as newer")
		plain(Saves.error, "a newer save")
		ok(not Saves.write(name, {"n": 1}) and bytes(name) == was, "and is never written over")
		ok(Saves.list("war_newer")[0]["newer"], "the list knows")
		ok(not WarGame.load_from(name) and "newer version" in Core.error and not WarGame.live, "the war screen says so too")
	Saves.remove(name)
	said.clear()


# ---- a folder that cannot be written ----

func nowhere() -> void:
	var real := Saves.dir
	WarGame.next_seed = 3
	ok(WarGame.campaign_new("journeyman") and WarGame.start_mission(), "a campaign to lose: " + Core.error)
	ok(Saves.exists("campaign") and Saves.exists("war_campaign"), "is on the disk")
	var was := [bytes("campaign"), bytes("war_campaign")]
	said.clear()
	Saves.dir = "/proc/nowhere" if OS.get_name() != "Windows" else "?:/nowhere"
	ok(not Saves.write("campaign", {"n": 1}), "a folder that cannot be written is noticed")
	plain(Saves.error, "it")
	ok(not WarGame.save_auto() and said.size() >= 2, "each time, aloud")
	ok(not WarGame.campaign_keep(), "the campaign knows it was not kept")
	Saves.touch()
	ok(not Saves.flush() and Saves._dirty, "the profile waits for a better moment")
	# The mission is finished while nothing can be written (its end is forged into the save, for speed).
	var save := Core.war_save().replace("\"status\":\"running\"", "\"status\":\"won\"")
	ok(Core.war_load(save), "a finished mission")
	var d := WarGame.finish_mission()
	ok(d.get("won", false) and WarGame.owed, "it counts, and is owed to the disk")
	Saves.dir = real
	ok(bytes("campaign") == was[0] and bytes("war_campaign") == was[1], "both files are as they were: closing now would lose only the end of the mission")
	await App.go("campaign", {"debrief": d})
	await dev.frames(2)
	ok(App.screen.find_children("*", "Label", true, false).any(func(x: Label) -> bool: return "not on the disk" in x.text), "the report says so")
	ok(WarGame.campaign_settle() and not WarGame.owed and not Saves.exists("war_campaign"), "once it can be written, the mission's own save goes")
	ok(Core.campaign_load(Saves.read("campaign")["campaign"]) and Core.campaign_view()["next"] == 1, "and the disk has the next mission")
	ok(Saves.flush() and FileAccess.file_exists(Saves.path_of("profile")), "and the profile")
	# A full disk, when the tester has a small one: SD_FULL=<folder on it>.
	var small := OS.get_environment("SD_FULL")
	if small != "":
		Saves.dir = small
		Saves.remove("full")
		ok(Saves.write("full", {"n": 1}), "a small save fits")
		said.clear()
		ok(not Saves.write("full", "x".repeat(4 << 20)), "a large one does not")
		plain(Saves.error, "a full disk")
		print("     full disk: ", Saves.error)
		ok(Saves.read("full") == {"n": 1} and not FileAccess.file_exists(Saves.path_of("full") + ".tmp"), "and the small one is still there")
		Saves.dir = real
	Saves.remove("campaign")
	Saves.remove("war_campaign")
	said.clear()
	UI.clear_toasts()


# ---- the player's own things ----

func profile() -> void:
	await load("res://tests/demo.gd").fill()
	App.allow_saves = true
	Saves.add_version(Saves.design_list()[0]["id"], "First idea", Saves.design_list()[1]["design"])
	Saves.profile["campaign"] = {"conquest": {"size": "large", "density": 0.7, "faction": "ember", "seed": 4, "wealth": 1.0}, "conquest_level": "master"}
	Saves.profile["duel"] = {"names": ["Ana", "Bo"], "purse": 5000, "ships": 3, "list": "all", "env": "ice", "best": 3, "minutes": 0}
	await App.go("skirmish")
	Saves._dirty = true
	Saves.flush()
	var good: Dictionary = Core.ints(JSON.parse_string(JSON.stringify(Saves.profile, "", false, true)))
	Saves.load_profile()
	for k in good:
		ok(Saves.profile.get(k) == good[k], "a sound profile comes back as it was: %s" % k)
	var text := JSON.stringify(good, "", false, true)
	for round in rounds(24):
		var p: Variant = Core.ints(JSON.parse_string(text))
		for i in _rng.randi_range(1, 6):
			p = harm(p)
		if not p is Dictionary or p.is_empty():
			continue
		forge("profile", JSON.stringify(p, "", false, true))
		smoke._ears.errors.clear()
		Saves.load_profile()
		var place: String = ["designs", "workshop", "skirmish", "challenges", "duel", "conquest", "main_menu"][round % 7]
		await App.go(place, {"tab": ["designs", "fleets", "replays"][round % 3]} if place == "workshop" else {})
		await dev.frames(2)
		for e: String in smoke._ears.errors.slice(0, 2):
			ok(false, "round %d, %s: %s" % [round, place, e])
		smoke._ears.errors.clear()
	# Two drawings kept in the same second, with the same dice, are still two drawings.
	var had: int = Saves.profile["designs"].size()
	for i in 2:
		seed(1)
		Saves.put_design(Core.new_design("Twin", "corvette_wren"))
	randomize()
	ok(Saves.profile["designs"].size() == had + 2, "no drawing takes another's place")
	# A drawing with a part nobody has heard of keeps the rest; one without a hull is put aside, not thrown away.
	var q := good.duplicate(true)
	var ids: Array = q["designs"].keys()
	var parts: int = q["designs"][ids[0]]["design"]["inside"].size()
	q["designs"][ids[0]]["design"]["inside"][0]["part"] = "steam_whistle"
	q["designs"][ids[1]]["design"]["hull"] = "airship"
	forge("profile", JSON.stringify(q, "", false, true))
	said.clear()
	Saves.load_profile()
	ok(Saves.profile["designs"][ids[0]]["design"]["inside"].size() == parts - 1 and not Saves.profile["designs"].has(ids[1]), "an unknown part is left out, an unknown hull is put aside")
	ok(Saves.profile["set_aside"].size() == 1 and Saves.profile["set_aside"][0]["what"]["design"]["hull"] == "airship", "with everything it had")
	await dev.frames(1)
	plain("" if said.is_empty() else said[0], "a lost drawing")
	# A newer profile is left alone, and nothing new is written over it.
	forge("profile", "{\"designs\": 5}", {"format": Saves.FORMAT + 1})
	var was := bytes("profile")
	said.clear()
	Saves.load_profile()
	Saves.profile["seen"]["x"] = true
	Saves._dirty = true
	ok(Saves.flush() and bytes("profile") == was, "a newer profile is not touched")
	await dev.frames(1)
	plain("" if said.is_empty() else said[0], "a newer profile")
	# One past saving says what is lost, and is kept aside.
	Saves.remove("profile")
	put(Saves.path_of("profile"), "rubbish".to_utf8_buffer())
	said.clear()
	Saves.load_profile()
	await dev.frames(1)
	ok(said.size() == 1 and said[0].begins_with("Your designs and medals") and FileAccess.file_exists(Saves.path_of("profile") + ".damaged"), "a lost profile is named, and its file kept: %s" % [said])
	Saves.remove("profile")
	Saves._dirty = false
	Saves.profile = good
	said.clear()
	await App.home()


# ---- wars ----

func wars() -> void:
	WarGame.next_seed = 8
	ok(WarGame.start_conquest({"size": "small", "faction": "halyard", "seed": 8}, "journeyman"), "a war: " + Core.error)
	for i in 40: Core.war_step(1.0)
	ok(WarGame.save_as("war_slot_1"), "saved")
	var good: Dictionary = Saves.read("war_slot_1")
	var text := JSON.stringify(good, "", false, true)
	# Torn files, all copies of them.
	var file := bytes("war_slot_1")
	for round in rounds(20):
		put(Saves.path_of("war_slot_1"), tear(file))
		if WarGame.load_from("war_slot_1"):
			ok(not Core.war_view().is_empty(), "what opens can be seen")
		else:
			plain(Core.error, "a torn war")
		Saves.remove("war_slot_1")
	# Vouched for, but changed: round the war, and in it.
	for round in rounds(24):
		var d: Variant = JSON.parse_string(text)
		if round % 2 == 0:
			d["memo"] = {"speed": 2, "note": 4, "line": 1, "since": 0.0, "focus": [1.0, 2.0], "dist": 200.0, "chosen": 3, "plans": {"3": {"k": "idle"}}}
			d = harm(d) if round % 4 == 0 else d
			if d is Dictionary and d.has("memo"): d["memo"] = harm(d["memo"])
		else:
			var w: Variant = JSON.parse_string(d["war"])
			for i in 3: w = harm(w)
			d["war"] = JSON.stringify(w, "", false, true)
		if not d is Dictionary:
			continue
		forge("war_slot_1", JSON.stringify(d, "", false, true))
		smoke._ears.errors.clear()
		if WarGame.load_from("war_slot_1"):
			await App.go("war", {"resume": true})
			await dev.frames(4)
		else:
			plain(Core.error, "a changed war")
		for e: String in smoke._ears.errors.slice(0, 2):
			ok(false, "war round %d: %s" % [round, e])
		smoke._ears.errors.clear()
		UI.close_sheets()
		WarGame.live = false
		WarGame.report = {}
		Saves.remove("war_conquest")
		Saves.remove("war_slot_1")
	await App.home()
	# From older rules: it goes on, and the player hears about it.
	var o := good.duplicate(true)
	o["war"] = (o["war"] as String).replace("{\"rules\":%d," % Core.version["rules"], "{\"rules\":0,")
	ok(o["war"] != good["war"], "made older")
	forge("war_slot_1", JSON.stringify(o, "", false, true), {"rules": 0})
	ok(WarGame.load_from("war_slot_1") and Core.war_step(1.0), "a war from older rules goes on: " + Core.error)
	ok(JSON.parse_string(Core.war_save())["rules"] == Core.version["rules"], "under today's")
	# From newer rules inside an honest file.
	o["war"] = (good["war"] as String).replace("{\"rules\":%d," % Core.version["rules"], "{\"rules\":99,")
	forge("war_slot_1", JSON.stringify(o, "", false, true))
	ok(not WarGame.load_from("war_slot_1") and "newer version" in Core.error, "one from newer rules does not: " + Core.error)
	Saves.remove("war_slot_1")
	campaigns(good)
	await two_campaigns()
	await two_wars()
	await lost_campaign()
	await spoilt()


## Opening some other save never costs the campaign.
func campaigns(conquest: Dictionary) -> void:
	WarGame.next_seed = 3
	ok(WarGame.campaign_new("journeyman") and WarGame.start_mission() and WarGame.save_as("war_slot_2"), "a mission: " + Core.error)
	# A mission's end that is still owed to the disk stays owed when a conquest is opened.
	forge("war_slot_1", JSON.stringify(conquest, "", false, true))
	WarGame.owed = true
	ok(WarGame.load_from("war_slot_1") and WarGame.owed, "opening a conquest does not forget a campaign that is not written yet")
	WarGame.owed = false
	# A save with a sound campaign and a broken war, when no campaign has been opened yet.
	var d: Dictionary = Saves.read("war_slot_2")
	d["war"] = "{}"
	forge("war_slot_2", JSON.stringify(d, "", false, true))
	for i in range(1, 4): DirAccess.remove_absolute(Saves.path_of("war_slot_2", i))
	var engine := Core.sd
	Core.sd = SdCore.new()
	ok(not WarGame.load_from("war_slot_2"), "a broken war does not open")
	plain(Core.error, "it")
	ok(Core.campaign_view().is_empty(), "and leaves no campaign behind")
	Core.sd = engine
	for n in ["war_slot_1", "war_slot_2", "campaign", "war_campaign"]: Saves.remove(n)
	WarGame.live = false
	said.clear()
	UI.clear_toasts()


func files(prefix: String) -> Array:
	return Saves.list(prefix).map(func(x: Dictionary) -> String: return x["name"])


## Ends the mission in hand as won, through the same door as the map screen.
func win() -> void:
	ok(Core.war_load(Core.war_save().replace("\"status\":\"running\"", "\"status\":\"won\"")), "a finished mission: " + Core.error)
	ok(WarGame.finish_mission().get("won", false), "is counted")


func clean() -> void:
	for n: String in files("war_") + files("campaign") + files("conquest_aside_"): Saves.remove(n)
	Core.sd = SdCore.new() # as after a new start of the game
	WarGame.live = false
	WarGame.owed = false
	WarGame.kept = ""
	UI.clear_toasts()


func says(words: String) -> bool:
	return UI.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return words in l.text and not l.is_queued_for_deletion())


## An old save of a mission never costs what was done after it: the later campaign is put aside whole, and comes back whole.
func two_campaigns() -> void:
	clean()
	WarGame.next_seed = 3
	ok(WarGame.campaign_new("journeyman") and WarGame.start_mission() and WarGame.save_as("war_slot_2"), "an early save: " + Core.error)
	for i in 3:
		win()
		if i < 2: ok(WarGame.start_mission(), "the next one: " + Core.error)
	# Between missions, Continue means the campaign, although the early save is the newest war there is.
	await App.home()
	await dev.step("push Continue")
	await dev.frames(4)
	ok(App.screen_name == "campaign" and Core.campaign_view()["next"] == 3, "Continue between missions opens the campaign, not an old save")
	ok(WarGame.start_mission(), "a fourth one, left half done: " + Core.error)
	for i in 20: Core.war_step(1.0)
	ok(WarGame.save_auto(), "and kept")
	var later: String = Saves.read("campaign")["campaign"]
	var half: String = Saves.read("war_campaign")["war"]
	# Asked first, and no means no.
	await App.go("campaign")
	var was := [bytes("campaign"), bytes("war_campaign")]
	WarSheets.loads(null, "campaign")
	await dev.frames(2)
	UI.top_sheet().find_children("*", "BaseButton", true, false).filter(func(b: BaseButton) -> bool: return b.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with(Core.mission_map("clocking_off")["name"])))[0].pressed.emit()
	await dev.frames(3)
	ok(UI.top_sheet() != null and UI.top_sheet().title_label.text == "Load this one?" and UI.top_sheet().find_children("*", "Label", true, false).any(func(l: Label) -> bool: return "3 of 12" in l.text and "put aside" in l.text), "an old save asks first, and says what happens to the later campaign")
	await dev.step("push Leave it")
	ok([bytes("campaign"), bytes("war_campaign")] == was and files("campaign_aside_").is_empty(), "saying no changes nothing")
	# Yes, and the early mission is finished.
	ok(WarGame.load_from("war_slot_2"), "it opens: " + Core.error)
	await dev.frames(1)
	ok(says("put aside"), "the player is told where the later one went")
	var aside := files("campaign_aside_")
	ok(aside.size() == 1, "the later campaign is put aside")
	ok(Saves.read("campaign")["campaign"] == JSON.parse_string(JSON.stringify(Saves.read("war_slot_2")))["campaign"], "and the disk follows the one in hand")
	win()
	ok(Core.campaign_view()["next"] == 1 and Saves.exists(aside[0]), "finishing the old mission leaves the later campaign alone")
	ok(WarGame.load_from("war_slot_2") and files("campaign_aside_").size() == 2, "whatever is new is put aside each time")
	ok(WarGame.load_from("war_slot_2") and files("campaign_aside_").size() == 2, "and nothing is put aside twice")
	# A folder that cannot be written: rather no old save than a lost campaign.
	ok(WarGame.campaign_swap(aside[0]), "back to the later one: " + Core.error)
	ok(Core.campaign_view()["next"] == 3 and Saves.read("campaign")["campaign"] == later and Saves.read("war_campaign")["war"] == half, "with every mission, and the fourth as it was left")
	ok(not Saves.exists(aside[0]), "it is in use again, not put aside")
	var real := Saves.dir
	var copy := OS.get_temp_dir() + "/seconddraft-locked-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(copy)
	for n in ["campaign", "war_campaign", "war_slot_2"]: DirAccess.copy_absolute(Saves.path_of(n), "%s/%s.sd" % [copy, n])
	Saves.dir = copy
	var blocked := WarGame.ASIDE + JSON.stringify(WarGame._would_lose(Saves.peek("war_slot_2")["campaign"], "war_slot_2"), "", true, true).sha256_text().left(12)
	DirAccess.make_dir_recursive_absolute(Saves.path_of(blocked) + ".tmp") # nothing can be written under that name
	was = [bytes("campaign"), bytes("war_campaign")]
	ok(not WarGame.load_from("war_slot_2") and "put aside" in Core.error and [bytes("campaign"), bytes("war_campaign")] == was, "when it cannot be put aside the old save stays shut: " + Core.error)
	DirAccess.remove_absolute(Saves.path_of(blocked) + ".tmp")
	for f in DirAccess.get_files_at(copy): DirAccess.remove_absolute(copy + "/" + f)
	DirAccess.remove_absolute(copy)
	Saves.dir = real
	# Through the page: the list shows it, and it can be opened again. A damaged file that has its name already is no reason to trust it.
	put(Saves.path_of(aside[0]), "rubbish".to_utf8_buffer())
	ok(WarGame.load_from("war_slot_2"), "once more: " + Core.error)
	var kept: Variant = Saves.peek(aside[0])
	ok(kept != null and kept["campaign"] == later and kept["mission"]["war"] == half, "a damaged file in its place does not stop the later campaign from being kept")
	WarGame.live = false
	await App.go("campaign")
	await dev.frames(2)
	await dev.step("push Load")
	await dev.step("push Your campaign, 3 of 12 missions done, and one half done")
	await dev.step("push Go back to it")
	await dev.frames(6)
	ok(App.screen_name == "campaign" and Core.campaign_view()["next"] == 3 and dev.find_button("Back to the mission") != null, "a campaign put aside comes back from the Load list")
	# An older save of the very same mission: nothing to put aside, but the player is asked.
	ok(WarGame.load_from("war_campaign") and WarGame.save_as("war_slot_3"), "a save of the same mission")
	var n := files("campaign_aside_").size()
	ok(WarGame.moves_aside("war_slot_3") == "" and WarGame.goes_back("war_slot_3"), "going back within a mission is asked about in other words")
	ok(WarGame.load_from("war_slot_3") and files("campaign_aside_").size() == n, "and puts nothing aside")
	# From inside the mission, its own last save.
	await App.go("war", {"resume": true})
	App.screen.paused = true
	ok(WarSheets.before_load(true, "war_campaign") == "Your mission goes on from this save. What you did after it is lost.", "and so is going back to the game's own save of it")
	# A new campaign: what is said of the old one is what happens to it.
	await App.go("campaign", {}, true)
	await dev.frames(2)
	was = [bytes("campaign"), bytes("war_campaign")]
	await dev.step("push New campaign")
	ok(asked("is deleted when you choose a level") and not asked("put away"), "a new campaign says that the old one is deleted")
	await dev.step("push Start again")
	await dev.frames(4)
	ok([bytes("campaign"), bytes("war_campaign")] == was, "and it is there until a level is chosen")
	await App.go("war", {"load": "war_campaign"})
	# A finished mission that is still owed to the disk is written before anything else is opened.
	Saves.dir = "/proc/nowhere" if OS.get_name() != "Windows" else "?:/nowhere"
	win()
	Saves.dir = real
	ok(WarGame.owed and WarGame.load_from("war_slot_2"), "an old save, with a mission's end still owed: " + Core.error)
	ok(files("campaign_aside_").any(func(x: String) -> bool: return Saves.peek(x)["campaign"].count("\"optional\"") == 4), "the end that was owed is in what was put aside")
	clean()
	await App.home()
	said.clear()


## Do these words stand in the question on the screen?
func asked(words: String) -> bool:
	return UI.top_sheet() != null and UI.top_sheet().find_children("*", "Label", true, false).any(func(l: Label) -> bool: return words in l.text)


func war_on_disk(name: String) -> String:
	var d: Variant = Saves.peek(name)
	return d["war"] if d is Dictionary else ""


func title(name: String) -> String:
	return Saves.list(name)[0]["about"]["title"]


## Picks a save in the open list by its title.
func pick(words: String) -> void:
	await dev.step("push " + words)
	await dev.frames(2)


## Opening some other save never costs a conquest either: the war in progress is put aside whole, and comes back whole.
func two_wars() -> void:
	clean()
	WarGame.next_seed = 8
	ok(WarGame.start_conquest({"size": "small", "faction": "halyard", "seed": 8}, "journeyman"), "a conquest: " + Core.error)
	for i in 40: Core.war_step(1.0)
	ok(WarGame.save_as("war_slot_1"), "an early save")
	for i in 100: Core.war_step(1.0)
	ok(WarGame.save_auto(), "and the war goes on")
	var t: float = Core.war_view()["t"]
	WarGame.live = false
	var early := war_on_disk("war_slot_1")
	var later := war_on_disk("war_conquest")
	var was := [bytes("war_conquest"), bytes("war_slot_1")]
	var words := title("war_conquest")
	# From the Conquest page. No means no.
	await App.go("conquest")
	await dev.step("push Load")
	await pick(title("war_slot_1"))
	ok(asked("Load this one?") and asked(words + ", will be put aside, and stays under Load on the Conquest page."), "an older save of a conquest asks first, and says what happens to the later war")
	await dev.step("push Leave it")
	await dev.frames(2)
	ok(App.screen_name == "conquest" and [bytes("war_conquest"), bytes("war_slot_1")] == was and files("conquest_aside_").is_empty(), "saying no changes nothing")
	# Yes.
	await dev.step("push Load")
	await pick(title("war_slot_1"))
	await dev.step("push Load")
	await dev.frames(6)
	ok(App.screen_name == "war" and WarGame.live and WarGame.kind == "conquest", "saying yes opens it")
	App.screen.paused = true
	ok(says(words + ", was put aside. It is under Load on the Conquest page."), "the player is told where the later one went")
	var aside := files("conquest_aside_")
	ok(aside.size() == 1 and war_on_disk(aside[0]) == later, "the later war is put aside whole")
	ok(war_on_disk("war_conquest") == early, "and the disk follows the one in hand at once")
	for i in 20: Core.war_step(1.0)
	ok(WarGame.save_auto() and war_on_disk(aside[0]) == later, "saving goes on beside it")
	# From inside a war: the one in hand is kept as it is now, not as it was last saved.
	for i in 5: Core.war_step(1.0)
	App.screen.refresh()
	var hand := Core.war_save()
	WarSheets.loads(App.screen)
	await dev.frames(2)
	await pick(words)
	ok(asked(WarGame._war_title(Core.war_view_light()) + ", will be put aside, and stays under Load on the Conquest page."), "inside a war the question names the war in hand")
	await dev.step("push Load")
	await dev.frames(6)
	App.screen.paused = true
	ok(App.screen_name == "war" and absf(Core.war_view()["t"] - t) < 3.0 and war_on_disk("war_conquest") == later, "the later war is back")
	ok(not Saves.exists(aside[0]), "in use again, and not put aside any more")
	aside = files("conquest_aside_")
	ok(aside.size() == 1 and war_on_disk(aside[0]) == hand, "and the one that was in hand is put aside to the second")
	# Its own last save, opened from inside it.
	for i in 5: Core.war_step(1.0)
	App.screen.refresh()
	hand = Core.war_save()
	var last := title("war_conquest")
	WarSheets.loads(App.screen)
	await dev.frames(2)
	await pick(last)
	ok(asked(WarGame._war_title(Core.war_view_light()) + ", will be put aside"), "going back to the last save asks as well")
	await dev.step("push Load")
	await dev.frames(6)
	App.screen.paused = true
	ok(war_on_disk("war_conquest") == later and files("conquest_aside_").any(func(n: String) -> bool: return war_on_disk(n) == hand), "and keeps what came after it")
	# A save made by hand takes the game's own save along, so there is nothing to put aside.
	for i in 5: Core.war_step(1.0)
	WarSheets.slots(App.screen)
	await dev.frames(2)
	await dev.step("push Empty")
	ok(war_on_disk("war_slot_2") == war_on_disk("war_conquest") and war_on_disk("war_slot_2") == Core.war_save(), "a save by hand and the game's own are the same war")
	ok(WarGame.war_aside("war_slot_2") == "" and WarGame.war_aside("war_conquest", true) == "", "and opening either puts nothing aside")
	ok(WarSheets.before_load(true, "war_slot_2") == "The war in hand has been saved as it is now.", "which is what is said")
	# Its own last save, with every copy damaged: nothing is asked, nothing is opened, and the war in hand goes on.
	for i in 5: Core.war_step(1.0)
	App.screen.refresh()
	hand = Core.war_save()
	var whole := {}
	for file in DirAccess.get_files_at(Saves.dir):
		if file.begins_with("war_conquest.sd"):
			whole[file] = FileAccess.get_file_as_bytes(Saves.dir.path_join(file))
			var f := FileAccess.open(Saves.dir.path_join(file), FileAccess.WRITE)
			f.store_string("damaged")
			f.close()
	await WarSheets.open_save(App.screen, "war_conquest")
	var why := Core.error
	await dev.frames(2)
	ok(whole.size() > 0 and WarGame.live and App.screen_name == "war" and Core.war_save() == hand and "damaged" in why, "a damaged last save is not opened over the war in hand: " + why)
	for file: String in whole:
		var f := FileAccess.open(Saves.dir.path_join(file), FileAccess.WRITE)
		f.store_buffer(whole[file])
		f.close()
	# When the war in hand cannot be put aside, the old save stays shut.
	for i in 5: Core.war_step(1.0)
	ok(WarGame.save_auto(), "later still")
	var what: Dictionary = WarGame._other_war("war_slot_1")
	var blocked := Saves.path_of(WarGame.WAR_ASIDE + JSON.stringify(what, "", true, true).sha256_text().left(12)) + ".tmp"
	DirAccess.make_dir_recursive_absolute(blocked)
	var there := bytes("war_conquest")
	WarGame.live = false
	ok(not WarGame.load_from("war_slot_1") and "put aside" in Core.error and bytes("war_conquest") == there, "when the later war cannot be put aside, the old save stays shut: " + Core.error)
	DirAccess.remove_absolute(blocked)
	# Continue takes the newest save. Should that be a slot from another point, it asks like any other door.
	var slot: String = JSON.stringify(Saves.peek("war_slot_1"), "", false, true)
	forge("war_slot_1", slot, {"time": int(Time.get_unix_time_from_system()) + 60, "about": {"title": "Newest", "kind": "conquest", "level": "journeyman"}})
	await App.home()
	await dev.frames(2)
	await dev.step("push Continue")
	await dev.frames(2)
	ok(asked("stays under Load on the Conquest page") and bytes("war_conquest") == there, "Continue asks too when a later war would make way")
	await dev.step("push Leave it")
	# Between a conquest and a campaign: neither costs the other, and what is said is so.
	ok(WarGame.load_from("war_conquest"), "the conquest again: " + Core.error)
	await App.go("war", {"resume": true})
	App.screen.paused = true
	WarGame.save_auto()
	later = Core.war_save()
	WarGame.next_seed = 3
	ok(WarGame.campaign_new("journeyman") and WarGame.start_mission() and WarGame.save_as("war_slot_3"), "and a mission: " + Core.error)
	for i in 5: Core.war_step(1.0)
	ok(WarGame.save_auto() and war_on_disk("war_conquest") == later, "starting a mission leaves the conquest alone")
	await App.go("war", {"resume": true}, true)
	App.screen.paused = true
	for i in 5: Core.war_step(1.0)
	App.screen.refresh()
	hand = Core.war_save()
	var n := files("conquest_aside_").size()
	WarSheets.open_save(App.screen, "war_slot_1")
	await dev.frames(3)
	ok(asked("will be put aside, and stays under Load on the Conquest page. Your mission has been saved, and waits on the campaign page.") and war_on_disk("war_campaign") == hand, "a mission in hand is saved before a conquest is opened")
	await dev.step("push Load")
	await dev.frames(6)
	App.screen.paused = true
	ok(WarGame.kind == "conquest" and files("conquest_aside_").size() == n + 1 and war_on_disk("war_campaign") == hand, "and both other wars are whole")
	WarSheets.open_save(App.screen, "war_campaign")
	await dev.frames(3)
	ok(asked("The war in hand has been saved") and not asked("lost"), "back to the mission, with nothing lost")
	await dev.step("push Load")
	await dev.frames(6)
	ok(WarGame.kind == "campaign" and App.screen_name == "war", "which opens")
	clean()
	await App.home()
	smoke._ears.errors.clear()
	said.clear()


## Every copy of the campaign is past reading, but the mission's own save holds one.
func lost_campaign() -> void:
	for answer in ["Get my campaign back", "Start a new one"]:
		clean()
		WarGame.next_seed = 3
		ok(WarGame.campaign_new("master") and WarGame.start_mission(), "a campaign: " + Core.error)
		win()
		ok(WarGame.start_mission() and WarGame.campaign_keep() and WarGame.campaign_keep() and WarGame.campaign_keep(), "in its second mission, with all its copies")
		var whole: String = Saves.read("campaign")["campaign"]
		var mission := bytes("war_campaign")
		for i in 4: put(Saves.path_of("campaign", i), "rubbish".to_utf8_buffer())
		Core.sd = SdCore.new()
		WarGame.live = false
		await App.go("campaign")
		await dev.frames(3)
		ok(dev.find_button("Get my campaign back") != null and bytes("war_campaign") == mission, "the copy in the mission's save is offered, and still there")
		await App.home()
		await App.go("campaign")
		await dev.frames(3)
		ok(dev.find_button("Get my campaign back") != null, "also the next time, when the damaged files are out of the way")
		await dev.step("push " + answer)
		await dev.frames(4)
		if answer == "Get my campaign back":
			ok(Core.campaign_view().get("next") == 1 and Saves.read("campaign")["campaign"] == whole and bytes("war_campaign") == mission, "the campaign is back as it was, and so is the mission")
			ok(dev.find_button("Back to the mission") != null, "which can be gone on with")
		else:
			ok(bytes("war_campaign") == mission, "asking for a new one deletes nothing yet")
			await dev.step("push Journeyman")
			await dev.frames(4)
			var aside := files("campaign_aside_")
			ok(Core.campaign_view().get("next") == 0 and aside.size() == 1 and Saves.peek(aside[0])["campaign"] == whole and Saves.peek(aside[0])["mission"]["war"].length() > 1000, "a new one begins, and the old one is put aside with its mission")
			ok(WarGame.campaign_swap(aside[0]) and Core.campaign_view()["next"] == 1, "from where it can be had back: " + Core.error)
	# Only a save the player made is left.
	clean()
	WarGame.next_seed = 3
	ok(WarGame.campaign_new("journeyman") and WarGame.start_mission() and WarGame.save_as("war_slot_4"), "a save of one's own")
	Saves.remove("campaign")
	Saves.remove("war_campaign")
	ok(WarGame.campaign_found() == "war_slot_4" and WarGame.campaign_rescue() and WarGame.campaign_found() == "", "does as well")
	clean()
	await App.home()
	smoke._ears.errors.clear()
	said.clear()


## The rules engine breaks off half way: the war is never saved again, and the last save is offered.
func spoilt() -> void:
	WarGame.next_seed = 8
	ok(WarGame.start_conquest({"size": "small", "faction": "halyard", "seed": 8}, "journeyman"), "another war")
	await App.go("war", {"resume": true})
	await dev.frames(4)
	WarGame.save_auto()
	var was := bytes("war_conquest")
	for how in ["step", "command", "resolve"]:
		Core.sd.war_trip()
		match how:
			"step":
				ok(not Core.war_step(0.25), "a step breaks")
			"command":
				ok(Core.war_command(0, {"c": "disband", "squad": 1}) != "", "an order breaks")
			"resolve":
				var b := await Core.run_battle(smoke.setup())
				# The map screen may have stepped into it first; either way the war is spoilt.
				ok(not Core.war_resolve(1, b), "a result breaks")
		plain(Core.error, "a broken war")
		ok(Core.war_spoilt() and Core.war_view().is_empty() and Core.war_save() == "" and not WarGame.save_auto(), "it cannot be seen or saved any more")
		await dev.frames(3)
		ok(UI.top_sheet() != null and UI.top_sheet().title_label.text == "Something went wrong", "the player is told after a broken %s" % how)
		ok(bytes("war_conquest") == was, "the last save is untouched")
		if how == "resolve":
			await dev.step("push Main menu")
			await dev.frames(6)
			ok(App.screen_name == "main_menu" and not WarGame.live and bytes("war_conquest") == was, "or leaves it for now")
		else:
			await dev.step("push Load the last save")
			await dev.frames(6)
			ok(App.screen_name == "war" and not Core.war_spoilt() and WarGame.live and not App.screen.view.is_empty(), "and goes back to the last save")
			was = bytes("war_conquest")
	smoke._ears.errors.clear() # the break itself is in the log, as it should be
	Core.war_close()
	WarGame.live = false
	Saves.remove("war_conquest")
	UI.clear_toasts()
	said.clear()


# ---- battles kept ----

func replays() -> void:
	for r in Replays.list(): Replays.remove(r["id"])
	var setup: Dictionary = smoke.setup()
	var id := Replays.keep(setup, "A fight")
	ok(Replays.setup(id) == Core.setup_today(setup) and Core.cannot_watch(Replays.setup(id)) == "", "a kept battle can be watched")
	var text := JSON.stringify(setup, "", false, true)
	for round in rounds(24):
		var s: Variant = Core.ints(JSON.parse_string(text))
		s = harm(s)
		if not s is Dictionary: continue
		forge(id, JSON.stringify(s, "", false, true), {"about": harm({"title": "x", "keep": true, "star": false, "end": "", "line": "", "key": 5})})
		smoke._ears.errors.clear()
		await App.go("workshop", {"tab": "replays", "pick": id})
		await dev.frames(2)
		var again := Replays.setup(id)
		if not again.is_empty() and Core.cannot_watch(again) == "":
			var b := await Core.run_battle(again)
			if b == null: plain(Core.error, "a battle that cannot be fought")
		for e: String in smoke._ears.errors.slice(0, 2):
			ok(false, "replay round %d: %s" % [round, e])
		smoke._ears.errors.clear()
	# Older rules: who fought is still there to see, but the battle is not shown as something it was not.
	setup["rules"] = 0
	forge(id, JSON.stringify(setup, "", false, true), {"rules": 0, "about": {"title": "An old one", "keep": true}})
	await App.go("workshop", {"tab": "replays", "pick": id})
	await dev.frames(2)
	var watch: BaseButton = dev.find_button("Watch")
	ok(watch != null and watch.disabled, "an old battle cannot be watched")
	plain(Core.cannot_watch(Replays.setup(id)), "an old battle")
	ok(App.screen.find_children("*", "Label", true, false).any(func(x: Label) -> bool: return "older rules" in x.text), "and the page says why")
	ok(dev.find_button("Change the fleets") != null, "its fleets can still be used")
	ok(await Core.run_battle(setup) == null and "older rules" in Core.error, "nothing else runs it either")
	Replays.remove(id)
	await App.home()


# ---- settings ----

## Only where the whole user folder belongs to the tests: settings have one fixed place.
func settings() -> void:
	if not "seconddraft-tests" in OS.get_environment("XDG_DATA_HOME") or FileAccess.file_exists(Settings.PATH):
		print("     settings files not tried: this is not the tests' own folder")
		return
	var was := [Settings.values.duplicate(), Settings.binds.duplicate(true)]
	var good := "[video]\n\nmode=\"window\"\nquality=\"low\"\nfps_limit=60\nrender_scale=0.7\n\n[access]\n\ntext_scale=1.2\n\n[binds]\n\nrotate={\n\"keys\": [\"E\"],\n\"pad\": [\"y\"]\n}\n"
	var tries := ["", "\u0000\u0001", "[", "[video]\nmode=5\nquality=\"ultra\"\nfps_limit=-9\nrender_scale=1e300\n", "[access]\ntext_scale=99999.0\n", "[binds]\nrotate={\"keys\": [5, \"\", \"mouse:99\", \"ls:sideways\", \"Ctrl+\"], \"pad\": [\"zz\"]}\n", "[audio]\nmaster=1e99\nmusic=-4.0\n",
		"[video]\nrender_scale=nan\nbrightness=inf\n\n[access]\ntext_scale=nan\n\n[audio]\nmaster=nan\n"]
	for i in rounds(30): tries.append(tear(good.to_utf8_buffer()).get_string_from_utf8())
	# A sound file with one changed control loads without a word in the log.
	put(Settings.PATH, good.to_utf8_buffer())
	smoke._ears.errors.clear()
	ok(Settings._load() and Settings.binds["rotate"]["keys"] == ["E"] and Settings.binds["undo"]["keys"] == ["Ctrl+Z"], "a sound file is read")
	ok(smoke._ears.errors.is_empty(), "and nothing is said about controls left as they came: %s" % [smoke._ears.errors.slice(0, 1)])
	Settings.values = was[0].duplicate()
	Settings.binds = was[1].duplicate(true)
	for t: String in tries:
		put(Settings.PATH, t.to_utf8_buffer())
		smoke._ears.errors.clear()
		Settings._load()
		Settings.apply_binds()
		Settings._apply_all()
		for e: String in smoke._ears.errors:
			if not "config_file" in e and not "variant_parser" in e and not "nicode" in e:
				ok(false, "settings %s: %s" % [t.left(60).c_escape(), e])
		var k: float = Settings.values["access/text_scale"]
		ok(k >= 0.8 and k <= 1.6, "text stays readable")
		ok(Settings.values.values().all(func(v: Variant) -> bool: return not v is float or is_finite(v)), "every number is a number")
		Settings.values = was[0].duplicate()
		Settings.binds = was[1].duplicate(true)
	smoke._ears.errors.clear()
	# One past reading is kept aside before a new one is written, each under its own name, and the player is told.
	for i in 2:
		var bad := ("[binds]\nrotate={\"keys\": [\"E\" and then %d" % i).to_utf8_buffer()
		put(Settings.PATH, bad)
		said.clear()
		ok(not Settings._load() and Settings._unreadable, "a torn settings file is noticed")
		Settings.write()
		await dev.frames(1)
		var to := "user://settings_damaged%s.cfg" % ("" if i == 0 else "_2")
		ok(FileAccess.get_file_as_bytes(to) == bad, "and kept as it was: " + to)
		ok(said.size() == 1 and to.get_file() in said[0] and "Settings" in said[0], "and the player is told: %s" % [said])
		ok(Settings._load() and not Settings._unreadable, "the new file is sound")
	smoke._ears.errors.clear() # the engine mentions the torn file in the log, which is fair
	for f in ["user://settings_damaged.cfg", "user://settings_damaged_2.cfg"]: DirAccess.remove_absolute(f)
	DirAccess.remove_absolute(Settings.PATH)
	said.clear()
	ok(not Settings._load() and not Settings._unreadable, "no file at all is only a first start")
	# "--bench --set video/quality=high --stay": what was lent goes back, what the player then chooses stays.
	Settings.values = was[0].duplicate()
	Settings.set_v("video/quality", "low")
	Settings.set_v("play/captions", true)
	var own := Settings.values.duplicate()
	Settings.set_v("video/quality", "high")
	Settings.set_v("video/mode", "window")
	Settings.lend(own)
	ok(Settings.to_keep() == own and not Settings._chosen, "what a measurement borrows is not kept")
	Settings.set_v("video/quality", "medium")
	Settings.write()
	Settings.lend({})
	Settings.values = was[0].duplicate()
	ok(Settings._load() and Settings.values["video/quality"] == "medium" and Settings.values["video/shadows"] == "simple" and Settings.values["play/captions"] and Settings.values["video/mode"] == own["video/mode"], "the quality chosen after it is, with everything else as the player had it")
	Settings.values = was[0].duplicate()
	Settings.binds = was[1].duplicate(true)
	DirAccess.remove_absolute(Settings.PATH)
	Settings.apply_binds()
	Settings._apply_all()
