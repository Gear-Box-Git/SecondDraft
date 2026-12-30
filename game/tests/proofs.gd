extends "res://tests/war_play.gd"
## Things the checklist promises, gone through one by one: every unlock, every place, and that quitting is no second try.
## SMOKE=unlocks,places,no_retry tools/smoke.sh


# ---- every unlock ----

func unlocks() -> void:
	var brings := {} # key -> the hulls and parts it opens
	for list in ["hulls", "inside", "outside"]:
		for x in Core.catalog[list]:
			if x.get("unlock") != null:
				brings.get_or_add(x["unlock"], []).append(x)
	var given := {}
	ok(Core.campaign_new(5, "journeyman"), "a campaign")
	for m in Core.campaign_view()["missions"]:
		for k in Core.mission_map(m["id"])["rewards"]:
			given[k] = m["name"]
	ok(given.size() == brings.size() and brings.keys().all(func(k: String) -> bool: return given.has(k)), "missions give every unlock there is, and no other: %s, %s" % [given.keys(), brings.keys()])
	var was: Array = Saves.profile["unlocks"]
	Saves.profile["unlocks"] = []
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	await App.go("designer", {"hull": "destroyer_lark"})
	await dev.frames(4)
	var got := []
	for k: String in brings:
		for x in brings[k]:
			await _opens(x, false, k)
		got.append(k)
		WarGame._learn([k])
		ok(Saves.profile["unlocks"] == got, "%s, from %s, is learnt for good" % [k, given.get(k, "nowhere")])
		for x in brings[k]:
			await _opens(x, true, k)
		var campaign: GDScript = load("res://screens/campaign/campaign.gd")
		var cards: Array = campaign._unlock_cards(k)
		ok(cards.size() == brings[k].size(), "%s has its card in the report" % k)
		for c: Node in cards: c.free()
	for d in Core.stock_designs():
		ok(d["unlock"] == null or d["unlock"] in got, "the yard's own drawing %s comes with one of them" % d["id"])
	Saves.profile["unlocks"] = was
	await App.home()


## Tries the thing at the drawing board: shut, it says why and stays on the shelf; open, it can be had and fits a ship.
func _opens(x: Dictionary, open: bool, key: String) -> void:
	var what := "%s (%s) %s" % [x["name"], key, "opens" if open else "is shut before"]
	if x.has("decks"):
		var chosen := []
		var page := HullPicker.make("destroyer_lark", func(id: String) -> void: chosen.append(id))
		App.screen.add_child(page)
		for i in Core.catalog["hulls"].size():
			if Core.catalog["hulls"][i]["id"] == x["id"]:
				page.get_child(i).pressed.emit()
		page.queue_free()
		ok(chosen == ([x["id"]] if open else []), what)
		if open:
			var style: String = {"carrier": "carrier", "bomber": "bomber", "hauler": "hauler"}.get(x["class"], "balanced")
			var d: Variant = Core.draft(x["id"], style, Saves.profile["unlocks"], 5)
			ok(d is Dictionary and Core.check(d)["buildable"], "%s, and the yard draws one that can be built: %s" % [what, Core.error])
		UI.clear_toasts()
		return
	var inside := Core.inside.has(x["id"])
	var b := App.screen
	b.set_mode(1 if inside else "outside", true)
	b.picker.choose(x["kind"])
	b.picker._fill()
	await dev.frames(2)
	var card: Array = b.picker.cards.get_children().filter(func(c: Node) -> bool: return c.get_meta("part") == x["id"])
	ok(card.size() == 1, "%s has a card" % x["name"])
	if card.is_empty():
		return
	card[0].pressed.emit()
	await dev.frames(1)
	ok((b.held != null and b.held.part == x["id"]) == open, what)
	if b.held != null:
		b.cancel_held()
	UI.clear_toasts()
	if open:
		ok(Core.catalog["hulls"].any(func(h: Dictionary) -> bool: return _fits(x, h, inside)), "%s, and fits a ship" % what)


func _fits(x: Dictionary, h: Dictionary, inside: bool) -> bool:
	var d := Core.new_design("Try", h["id"])
	if not inside:
		return h["mounts"].any(func(m: Dictionary) -> bool: return Core.cannot_mount(d, m["id"], x["id"]) == "")
	return range(h["decks"].size()).any(func(deck: int) -> bool: return "" in Core.places(d, x["id"], deck, false).values())


# ---- all six places ----

func places() -> void:
	ok(Places.ALL.size() == 6, "six places")
	var ends := {}
	var skies := {}
	for p in Places.ALL:
		var set_up: Dictionary = smoke.setup()
		set_up["env"] = p["id"]
		await App.go("battle", {"setup": set_up, "purpose": "skirmish", "withdraw_side": 0})
		await dev.frames(2)
		var w: BattleWorld = App.screen.world
		ok(w != null and w.info["setup"]["env"] == p["id"], "%s: a battle there is fought and shown" % p["name"])
		if w == null:
			continue
		var kinds: Array = w.info["obstacles"].map(func(o: Dictionary) -> int: return o["kind"])
		var rocks := kinds.filter(func(k: int) -> bool: return k < 32).size()
		var hulks := kinds.filter(func(k: int) -> bool: return k >= 32 and k < 100).size()
		ok(rocks > 0 or p["id"] != "rocks", "%s has %d rocks" % [p["name"], rocks])
		ok(hulks > 0 if p["id"] == "wreckfield" else hulks == 0, "%s has %d hulks" % [p["name"], hulks])
		for at in [0.0, w.seconds * 0.5, w.seconds]:
			App.screen.seek(at)
			await dev.frames(1)
		ends[w.info["hash"]] = p["id"]
		var sky: Texture2D = w.space.sky_mat.get_shader_parameter("dust_tex")
		skies[sky.resource_path if sky else "none"] = p["id"]
		ok(p["about"].ends_with(".") and WarContact.ENV.has(p["id"]), "%s is explained when fleets are chosen and when they meet" % p["name"])
		var words: Array = WarContact.ENV.get(p["id"], ["", ""])
		ok(words[0] == p["name"], "under one name: %s" % words[0])
	ok(ends.size() == 6, "the same fleets with the same dice fight six different battles")
	print("     skies: ", skies)
	await App.home()


# ---- quitting is no second try ----

## The program is gone, and is started again: nothing is left but the disk.
func _killed() -> void:
	if App.screen != null:
		App.screen.queue_free()
		App.screen = null
		await dev.frames(2)
		UI.close_sheets()
		await dev.frames(2)
	Core.sd = SdCore.new()
	WarGame.live = false
	WarGame.report = {}
	WarGame.memo = {}


func no_retry() -> void:
	App.allow_saves = true
	await App.go("war", {"rehearse": {"mission": "slip_four", "minutes": 0}})
	await dev.frames(3)
	while App.screen.view["battle"] == null and App.screen.view["t"] < 400:
		_play(App.screen)
		await run(10)
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("To battle")), "two squads meet")
	# Closing the window at the contact: the same battle waits, with the same dice, so it ends the same way.
	var met: Dictionary = Core.war_pending()
	App.screen.close()
	var ends := []
	for i in 2:
		await _killed()
		ok(WarGame.load_from("war_conquest"), "quit at the contact, and back: " + Core.error)
		var p: Variant = Core.war_pending()
		ok(p != null and p["id"] == met["id"] and p["setup"] == met["setup"], "the same battle waits, dice and all")
		var b := await Core.run_battle(p["setup"])
		ends.append(Core.info(b)["hash"])
	ok(ends[0] == ends[1], "and ends the same way each time")
	# Watching it: the result is on the disk before the first picture.
	await App.go("war", {"load": "war_conquest"})
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("To battle")), "the contact again")
	await push("To battle")
	ok(await on_screen("battle"), "the battle is shown")
	ok(Core.info(App.screen.args["battle"])["hash"] == ends[0], "it is that very battle")
	App.screen.seek(3.0)
	# Loading shuts the one door that was open: a withdrawal while the first showing lasts.
	var settled := Core.war_save().replace("\"open\":true", "\"open\":false")
	var tokens: int = Core.war_view()["tokens"]
	ok(tokens > 0, "a token is there to be spent")
	var again: Dictionary = App.screen.args["setup"].duplicate(true)
	await _killed()
	ok(WarGame.load_from("war_conquest"), "quit three seconds into it, and back: " + Core.error)
	ok(Core.war_pending() == null, "no battle waits: it has been fought")
	ok(Core.war_save() == settled, "with the losses it ended in")
	again["withdraw"] = [{"tick": 60, "side": 0}]
	var other := await Core.run_battle(again)
	ok(other != null and not Core.war_resolve(met["id"], other) and Core.war_save() == settled, "another ending is refused: " + Core.error)
	ok(Core.war_view()["tokens"] == tokens, "nothing was paid, and nothing was given")
	ok(Core.war_command(0, {"c": "redraft", "battle": met["id"]}) == "" and Core.war_view()["tokens"] == tokens - 1, "a second try costs a token, as it does without quitting: " + Core.error)
	Saves.remove("war_conquest")
	WarGame.live = false
	await App.home()
	App.allow_saves = false
