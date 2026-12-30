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
	settings()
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
	DirAccess.remove_absolute(Settings.PATH)
	Settings.apply_binds()
	Settings._apply_all()
