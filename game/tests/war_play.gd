extends Node
## Plays the belt the way a person would: through the buttons where there are buttons, and with the same orders the map gives.
## Run with SMOKE=war_mission (or war_screens, war_missions, war_conquest) tools/smoke.sh.

var smoke: Node
var dev: Node
var said := 0 # seconds a person would have spent reading before the first battle


func ok(good: bool, what: String) -> void:
	smoke.ok(good, what)


func push(words: String) -> bool:
	var b: BaseButton = dev.find_button(words)
	ok(b != null and not b.disabled, "\"%s\" can be pressed on %s" % [words, App.screen_name])
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await dev.frames(4)
	return true


## Waits for something: so many frames, and on a busy machine at least so many seconds.
func until(what: Callable, frames := 400) -> bool:
	var i := 0
	var clock := Time.get_ticks_msec()
	while i < frames or Time.get_ticks_msec() - clock < frames * 10:
		i += 1
		if what.call():
			return true
		await dev.frames(1)
	return false


func on_screen(name: String) -> bool:
	return await until(func() -> bool: return App.screen_name == name and App.screen != null and App.screen.is_inside_tree() and not App.screen.is_queued_for_deletion())


func has_button(words: String) -> bool:
	return dev.find_button(words) != null


## Lets the map run at a hurry until `stop` says so, a battle or a choice comes, or the time is up.
func run(secs: float, stop := Callable()) -> void:
	var w := App.screen
	for i in int(secs / 0.5):
		if App.screen != w or w.view["battle"] != null or w.view["choice"] != null or w.view["status"] != "running" or stop.is_valid() and stop.call():
			return
		Core.war_step(0.5)
		if i % 4 == 3:
			w.refresh()
			if i % 40 == 39:
				await dev.frames(1)
	if App.screen == w:
		w.refresh()


## Goes through contact, the battle and the report. True when we won it.
func battle(watch := false) -> bool:
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("To battle")), "the contact sheet opens")
	if watch and App.has_screen("battle"):
		await push("To battle")
		ok(await on_screen("battle"), "the battle is shown")
		ok(Saves.exists(WarGame.auto_name()), "and was saved before it was shown")
		var b := App.screen
		b.finish()
		await dev.frames(10)
		if b.has_method("leave"):
			b.leave()
		ok(await on_screen("war"), "and the map comes back after it")
	else:
		await push("Just tell me how it ends")
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("Carry on"), 3000), "the report opens")
	if OS.get_environment("LOUD") != "":
		print("     %s: %s, t %d" % [WarGame.report["pending"]["setup"]["sides"].map(func(x: Dictionary) -> String: return x["name"]), WarGame.report["outcome"]["verdict"], Core.war_view_light()["t"]])
	var won: bool = WarGame.report["outcome"]["verdict"] == "side%d" % WarGame.report["we"]
	await push("Carry on")
	await until(func() -> bool: return App.screen != null and (App.screen_name != "war" or not App.screen.busy))
	return won


# ---- screens ----

func screens() -> void:
	App.allow_saves = true
	await App.go("war", {"rehearse": {"mission": "kiln", "minutes": 1}})
	await dev.frames(4)
	var w := App.screen
	ok(App.screen_name == "war" and not w.view.is_empty(), "the map opens")
	ok(w.first_focus() != null, "a gamepad lands on it")
	# Orders by mouse.
	var q: Dictionary = w.view["squads"][0]
	w.choose(q["id"])
	# Open space: names float beside their things, and a click on one is meant for the thing.
	var at := WarBelt.v3(q["pos"])
	var p := Vector2.ZERO
	for by: Vector3 in [Vector3(30, 0, 20), Vector3(40, 0, 0), Vector3(30, 0, -25), Vector3(50, 0, 35), Vector3(60, 0, -10)]:
		w.belt.look_at_place(at + by, 200, true)
		await dev.frames(4)
		p = w.belt.screen(at + by)
		if w.pick(p) == "":
			at += by
			break
	await dev.step("click %f %f right" % [p.x, p.y])
	q = w.squad(q["id"])
	ok(q["task"]["k"] == "go", "a right click sends the squad: %s" % q["task"]["k"])
	if q["task"]["k"] == "go":
		var to: Variant = q["task"]["path"][0]
		ok(WarBelt.v3(to).distance_to(at) < 8.0, "to where it was clicked")
	await dev.step("press map_order")
	await dev.frames(2)
	ok(w.menu.visible, "the list of orders opens")
	await dev.step("back")
	ok(not w.menu.visible, "and closes with back")
	await dev.step("press map_pause")
	ok(w.paused and w.pace() == 0.0, "pause")
	await dev.step("press map_pause")
	ok(not w.paused, "and go on")
	# A teaching note holds the clock, lies on nothing that matters, and any "go on" puts it away.
	var seen: Dictionary = Saves.profile["seen"].duplicate()
	Saves.profile["seen"].erase("map_move")
	w.belt.look_at_place(WarBelt.v3(w.view["bases"][0]["pos"]), 300, true)
	await dev.frames(3)
	WarTeach.look(w)
	await dev.frames(5)
	ok(UI.noted() and w.pace() == 0.0, "the map waits while a note is read")
	var note: Control = UI._note_layer.get_children().back()
	var things: Dictionary = w.belt.things
	for k: String in things:
		if things[k]["kind"] == "base":
			ok(not note.get_global_rect().has_point(w.belt.screen(things[k]["at"])), "the note does not lie on %s" % things[k]["data"]["name"])
	await dev.step("press map_pause")
	await dev.frames(2)
	ok(not UI.noted() and not w.paused and w.pace() > 0.0, "and goes on when it is put away")
	Saves.profile["seen"] = seen
	await dev.step("press map_faster")
	ok(w.speed == 2, "faster: %d" % w.speed)
	Input.action_press("map_hold")
	ok(w.pace() == 8.0, "holding hurries: %s" % w.pace())
	Input.action_release("map_hold")
	ok(w.pace() == 2.0, "and letting go does not: %s" % w.pace())
	# Gamepad: cursor to a base, orders with X.
	Settings.pad = true
	Settings.device_changed.emit(true)
	w.choose(q["id"])
	w.cursor = w.belt.screen(at + Vector3(20, 0, 0))
	w.board.grab_focus()
	await dev.frames(3)
	await dev.step("pad x")
	ok(w.menu.visible, "X opens the orders on a gamepad")
	var f := get_viewport().gui_get_focus_owner()
	ok(f != null and w.menu.is_ancestor_of(f), "and lands on the first one")
	await dev.step("pad a")
	ok(not w.menu.visible, "A gives it")
	await dev.step("pad select")
	f = get_viewport().gui_get_focus_owner()
	ok(f != null and w.hud.is_ancestor_of(f), "View goes to the panels")
	await dev.step("pad b")
	ok(w.board.has_focus(), "B goes back to the map")
	Settings.pad = false
	Settings.device_changed.emit(false)
	# A base.
	w.open_base(w.view["bases"][0]["id"])
	await dev.frames(5)
	ok(w.base_view != null and w.base_view.first_focus() != null, "the base opens")
	for b in ["Build a ship", "Ships and squads"]:
		await push(b)
		ok(UI.top_sheet() != null, b + " opens")
		await dev.step("back")
		ok(UI.top_sheet() == null, b + " closes")
	await push("Build a ship")
	await push("The yard's drawings")
	var made := false
	for b: Button in UI.top_sheet().find_children("*", "Button", true, false):
		if b.text == "Build" and not b.disabled:
			b.pressed.emit()
			made = true
			break
	await dev.frames(3)
	ok(made and not w.own_base(w.base_view.base_id)["queue"].is_empty(), "a ship goes into the dock")
	UI.close_sheets()
	await push("To the map")
	ok(w.base_view == null, "back on the map")
	# To the drawing board and back with an order to build.
	w.open_base(w.view["bases"][0]["id"])
	await dev.frames(3)
	w.to_drawing_board(w.own_base(w.base_view.base_id), Core.stock_designs()[0]["design"].duplicate(true))
	ok(await on_screen("designer"), "the drawing board opens")
	await dev.frames(3)
	if await push("Build it"):
		ok(await on_screen("war") and await until(func() -> bool: return UI.top_sheet() != null), "and comes back with a price")
	UI.close_sheets()
	await dev.frames(2)
	w = App.screen
	# In and out of the drawing board leaves nothing behind.
	var had := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	w.open_base(w.view["bases"][0]["id"])
	await dev.frames(2)
	await App.go("war", {"resume": true})
	await dev.frames(4)
	ok(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) <= had + 1, "nothing is left over: %d, had %d" % [Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), had])
	w = App.screen
	# Menus.
	for b in ["Save", "Load", "Jobs and talk so far", "Settings"]:
		w.pause_menu()
		await dev.frames(2)
		await push(b)
		if b == "Settings":
			ok(await on_screen("settings"), "settings open from the map")
			App.go_back()
			ok(await on_screen("war"), "and lead back to it")
			w = App.screen
		else:
			ok(UI.top_sheet() != null, b + " opens")
		UI.close_sheets()
		await dev.frames(2)
	# Saves.
	var t: float = w.view["t"]
	ok(WarGame.save_as("war_slot_6"), "saved by hand: " + Core.error)
	print("     a save takes %d ms, a look %d ms" % [WarGame.auto_save_took, _look_ms()])
	await run(20)
	await App.go("war", {"load": "war_slot_6"})
	await dev.frames(3)
	ok(absf(App.screen.view["t"] - t) < 3.0, "and loaded: %.1f, was %.1f" % [App.screen.view["t"], t])
	Saves.remove("war_slot_6")
	# Big words, and a small window's worth of room.
	for k: float in [1.4, 1.6, 1.0]:
		Settings.set_v("access/text_scale", k)
		await App.go("war", {"resume": true})
		await dev.frames(6)
		var room := App.screen.get_viewport_rect().grow(2)
		for c in App.screen.hud.solid():
			if c.is_visible_in_tree():
				ok(room.encloses(c.get_global_rect()), "at %d%% %s stays on the screen: %s" % [k * 100, c.name, c.get_global_rect()])
	Saves.remove("war_conquest")
	WarGame.live = false
	# Every ending and the story's choice.
	for e in Core.book()["endings"]:
		await App.go("campaign")
		await dev.frames(2)
		App.screen._ending(e)
		await dev.frames(4)
		ok(App.screen_name == "ending", "%s has a place of its own" % e["title"])
		dev.find_button("Next line").pressed.emit() # past the title
		await dev.frames(2)
		var n := 0
		while App.screen_name == "ending" and n < 40:
			dev.find_button("Next line" if has_button("Next line") else "Main menu").pressed.emit()
			await dev.frames(2)
			n += 1
		ok(await on_screen("main_menu"), "%s ends at the main menu" % e["title"])
		await App.go("campaign")
		await dev.frames(2)
		App.screen._ending(e)
		await dev.frames(4)
		App.home()
		App.home() # pressed twice
		await dev.frames(6)
		var menus := App.get_tree().root.get_children().filter(func(c: Node) -> bool: return c is Screen and not c.is_queued_for_deletion())
		ok(App.screen_name == "main_menu" and menus.size() == 1, "two presses open one main menu: %d" % menus.size())
	App.allow_saves = false


func _look_ms() -> int:
	var t := Time.get_ticks_msec()
	for i in 10:
		App.screen.refresh()
	return (Time.get_ticks_msec() - t) / 10


# ---- the first mission, from New Game ----

func first_mission() -> void:
	App.allow_saves = true
	for n in ["campaign", "war_campaign"]:
		Saves.remove(n)
	Core.campaign_load("")
	WarGame.live = false
	await App.go("main_menu")
	await dev.frames(3)
	await App.go("campaign")
	await dev.frames(3)
	if has_button("New campaign"):
		await push("New campaign")
		await push("Start again")
	var clock := 6.0 + 12.0 # the menu, and choosing how hard
	await push("Journeyman")
	for l in Core.campaign_view()["briefing"]["brief"]:
		clock += WarTalk.reading(l["text"])
	await push("Begin")
	ok(await on_screen("war"), "the mission opens")
	await dev.frames(3)
	var w := App.screen
	await run(8)
	# The gun that says it is empty.
	WarTeach.fix_guns(w)
	ok(await on_screen("designer"), "the job leads to the drawing board")
	await dev.frames(5)
	var d := App.screen
	var i: int = d.model.design["inside"].find_custom(func(p: Dictionary) -> bool: return p["part"] == "ammo_l")
	var p: Dictionary = d.model.design["inside"][i]
	ok(str(d.view.mode) == str(p["deck"]), "on the deck with the store: %s" % d.view.mode)
	d.view.reset_camera(true)
	var a: Vector2 = d.view.screen(d.view.deck_point(p["deck"], Vector2(p["x"] + 1, p["z"] + 1)))
	var b: Vector2 = d.view.screen(d.view.deck_point(p["deck"], Vector2(p["x"] + 3, p["z"] + 1)))
	await dev.step("drag %f %f %f %f" % [a.x, a.y - 8, b.x, b.y - 8])
	p = d.model.design["inside"][i]
	ok(i in d.model.check["fed"], "dragging it two squares feeds the guns: %s" % p)
	clock += 30.0 # finding it and dragging it
	await push("Refit her")
	ok(await on_screen("war") and await until(func() -> bool: return UI.top_sheet() != null), "and back with a price")
	await push("Refit")
	w = App.screen
	if w.base_view:
		w.close_base()
	await dev.frames(2)
	await run(60, func() -> bool: return w.view["enemies"].any(func(e: Dictionary) -> bool: return e["now"]))
	ok(not w.view["enemies"].is_empty(), "the patrol comes into sight")
	# A right click on it, as the hint says.
	w.choose(w.view["squads"][0]["id"])
	w.go_to(WarBelt.v3(w.view["enemies"][0]["pos"]))
	await dev.frames(3)
	w.belt.focus = w.belt._want_focus
	await dev.frames(2)
	var at: Vector2 = w.belt.screen(w.belt.things["enemy%d" % w.view["enemies"][0]["id"]]["at"]) if w.belt.things.has("enemy%d" % w.view["enemies"][0]["id"]) else Vector2.ZERO
	await dev.step("click %f %f right" % [at.x, at.y])
	ok(w.view["squads"][0]["task"]["k"] == "attack", "a right click on it is an attack: %s, %s" % [w.view["squads"][0]["task"]["k"], w.belt.things.keys()])
	w.give({"k": "attack", "squad": w.view["enemies"][0]["id"]})
	await run(120)
	var secs: float = w.view["t"]
	print("     the first battle comes after %d s: %d s of reading and drawing, %d s on the map" % [clock + secs, clock, secs])
	ok(w.view["battle"] != null and clock + secs < 180.0, "the first battle comes within three minutes")
	ok(await battle(true), "and it is won")
	var fights := 1
	for k in 120:
		await until(func() -> bool: return App.screen != null and not App.screen.get("_finished"))
		if App.screen_name != "war":
			break
		w = App.screen
		if w.view["battle"] != null:
			fights += 1
			await battle()
			continue
		_play(w, true)
		await run(10)
		await dev.frames(2)
	ok(await on_screen("campaign"), "the mission ends )")
	await dev.frames(3)
	ok(has_button("Next mission"), "and it was won after %d battles" % fights)
	ok(Core.campaign_view()["next"] == 1, "the second mission is next")
	await push("Next mission")
	ok(has_button("Begin"), "with its briefing")
	for n in ["campaign", "war_campaign"]:
		Saves.remove(n)
	App.allow_saves = false


# ---- a player of middling skill ----

## One look at the map and the orders that follow from it.
func _play(w: Node, first := false) -> void:
	var v: Dictionary = w.view
	for q in v["squads"]:
		if q["locked"]:
			continue
		var at := WarBelt.v3(q["pos"])
		var armed: bool = q["ships"].any(func(s: Dictionary) -> bool: return s["armed"] and s["class"] != "hauler")
		if not armed:
			# Only haulers can take a base, and only once its walls are down and nobody guards it.
			var open: Array = v["sites"].filter(func(x: Dictionary) -> bool: return x["owner"] != 0 and x["walls"] <= 0.05 and x["guards"] == 0)
			if not open.is_empty() and q["cargo_room"] > 0.0:
				if q["task"]["k"] != "capture":
					w.command({"c": "task", "squad": q["id"], "task": {"k": "capture", "base": _nearest(at, open)["id"]}}, true)
			elif w.plan_of(q["id"]) == null and not v["wrecks"].is_empty():
				w.give({"k": "salvage", "wreck": _nearest(at, v["wrecks"])["id"]}, {"k": "every_wreck"}, q["id"])
			continue
		var foe: Variant = null
		for e in v["enemies"]:
			if e["now"] and (foe == null or at.distance_to(WarBelt.v3(e["pos"])) < at.distance_to(WarBelt.v3(foe["pos"]))):
				foe = e
		var weak: bool = q["fuel"] < 0.2 or q["ammo"] < 0.3 or q["ships"].any(func(x: Dictionary) -> bool: return x["condition"]["hull"] < 0.4)
		if first:
			var mule: Array = v["squads"].filter(func(x: Dictionary) -> bool: return x["locked"])
			if foe != null and at.distance_to(WarBelt.v3(foe["pos"])) < 70 and foe["ships"].size() < 3 and not foe["name"].contains("Landlord"):
				w.command({"c": "task", "squad": q["id"], "task": {"k": "attack", "squad": foe["id"]}}, true)
			elif q["task"]["k"] != "go":
				w.command({"c": "task", "squad": q["id"], "task": {"k": "go", "path": [{"x": 185, "y": 0, "z": 165}, {"x": 255, "y": 0, "z": 175}, {"x": 385, "y": 0, "z": 130}]}}, true)
			continue
		var may := func(task: Dictionary) -> bool: return Core.war_may(0, q["id"], [task])[0] == ""
		var tell := func(task: Dictionary) -> void:
			if q["task"]["k"] != task["k"] or task["k"] in ["attack", "go"]:
				w.command({"c": "task", "squad": q["id"], "task": task}, true)
		if weak and not v["bases"].is_empty():
			tell.call({"k": "dock", "base": _nearest(at, v["bases"])["id"]})
			continue
		if q["docked"] != null and (q["fuel"] < 0.8 or q["ammo"] < 0.8):
			continue
		if foe != null and at.distance_to(WarBelt.v3(foe["pos"])) < 110 and foe["ships"].size() <= q["ships"].size() + 1:
			tell.call({"k": "attack", "squad": foe["id"]})
			continue
		var want := {}
		for o in v["objectives"]:
			if o["state"] != "open" or not want.is_empty() or o["at"] == null:
				continue
			var g: Dictionary = o["goal"]
			match g["k"]:
				"capture":
					want = {"k": "raid", "base": g["base"]}
					if v["sites"].any(func(x: Dictionary) -> bool: return x["id"] == g["base"] and x["walls"] <= 0.05 and x["guards"] == 0):
						want = {"k": "go", "path": [_xyz(o["at"])]} if at.distance_to(WarBelt.v3(o["at"])) > 20.0 else {"k": "idle"}
				"destroy": want = {"k": "attack", "squad": g["squad"]} if may.call({"k": "attack", "squad": g["squad"]}) else {"k": "go", "path": [_xyz(o["at"])]}
				"escort": want = {"k": "escort", "squad": g["squad"]}
				"ambush": want = {"k": "go", "path": [_xyz(o["at"])]} if at.distance_to(WarBelt.v3(o["at"])) > 12.0 else {"k": "ambush"}
				"hold", "reach": want = {"k": "go", "path": [_xyz(o["at"])]} if at.distance_to(WarBelt.v3(o["at"])) > 12.0 else {"k": "idle"}
		if want.is_empty() and not v["sites"].is_empty() and v["sites"].any(func(x: Dictionary) -> bool: return x["owner"] != 0) and WarGame.report.is_empty() and v["objectives"].is_empty():
			var x: Dictionary = _nearest(at, v["sites"])
			want = {"k": "raid", "base": x["id"]}
		if want.is_empty() and v["objectives"].is_empty() and not v["signals"].is_empty():
			want = {"k": "go", "path": [_xyz(_nearest(at, v["signals"])["pos"])]}
		if want.is_empty() and (q["task"]["k"] == "idle" or q["docked"] != null) and v["objectives"].any(func(o: Dictionary) -> bool: return o["state"] == "open" and o["goal"]["k"] in ["destroy", "salvage"]):
			want = {"k": "go", "path": [{"x": w.belt.size.x * 0.58, "y": 0.0, "z": w.belt.size.y * 0.5}]} # nobody has seen them: go and look
		if not want.is_empty():
			if may.call(want):
				tell.call(want)
			else:
				last_why = Core.war_may(0, q["id"], [want])[0]
	for b in v["bases"]:
		var supply: Array = v["objectives"].filter(func(o: Dictionary) -> bool: return o["state"] == "open" and o["goal"]["k"] == "supply" and o["goal"]["base"] != b["id"])
		if not supply.is_empty():
			var item: String = supply[0]["goal"]["item"]
			var haulers: Array = v["squads"].filter(func(q: Dictionary) -> bool: return q["docked"] == b["id"] and q["cargo_room"] > 0.0 and q["task"]["k"] == "idle" and q["fuel"] > 0.5)
			for q in haulers:
				if b["stock"][item] > 300:
					var load := {"scrap": 0.0, "fuel": 0.0, "ammo": 0.0, "parts": {}}
					load[item] = minf(b["stock"][item] - 150.0, floorf(q["cargo_room"] / {"fuel": 0.6, "ammo": 0.2}[item]) - 10.0)
					w.command({"c": "load", "squad": q["id"], "stock": load}, true)
					w.command({"c": "task", "squad": q["id"], "task": {"k": "dock", "base": supply[0]["goal"]["base"]}}, true)
		# New ships join whoever is in the dock, or go out together.
		if not b["berth"].is_empty():
			var ids: Array = b["berth"].map(func(s: Dictionary) -> int: return s["id"])
			var into: Array = v["squads"].filter(func(q: Dictionary) -> bool: return q["docked"] == b["id"] and not q["locked"] and q["cargo_room"] == 0.0 and q["ships"].size() + ids.size() <= 6)
			w.command({"c": "form_squad", "base": b["id"], "ships": ids, "name": "", "into": into[0]["id"] if not into.is_empty() else null}, true)
		elif b["queue"].is_empty() and v["t"] > 20:
			for hull in ["cruiser", "destroyer", "corvette"]:
				var done := false
				for x in Core.stock_designs():
					if (x["unlock"] == null or x["unlock"] in v["unlocked"]) and x["design"]["hull"].begins_with(hull):
						var quote := Core.war_quote(0, b["id"], x["design"])
						if not quote.is_empty() and quote["problem"] == "" and quote["scrap"] < quote["have"] * 0.8:
							done = w.command({"c": "build", "base": b["id"], "design": x["design"], "name": ""}, true)
							break
				if done:
					break


var last_why := ""
var elsewhere := 0


static func _nearest(at: Vector3, list: Array) -> Dictionary:
	var best: Dictionary = list[0]
	for x in list:
		if at.distance_to(WarBelt.v3(x["pos"])) < at.distance_to(WarBelt.v3(best["pos"])):
			best = x
	return best


func _xyz(p: Dictionary) -> Dictionary:
	return {"x": p["x"], "y": 0.0, "z": p["z"]}


## Plays on for some map minutes, whatever comes. Gives [battles, seconds played].
func _play_on(minutes: float) -> Array:
	var fights := 0
	var t := 0.0
	var choices := 0
	while t < minutes * 60.0 and App.screen != null and App.screen_name == "war" and App.screen.view["status"] == "running":
		var w := App.screen
		if w.view["battle"] != null and not w.view["battle"]["ours"]:
			elsewhere += 1
			ok(await until(func() -> bool: return not w.busy and w.view["battle"] == null, 3000) and UI.top_sheet() == null, "a fight between others passes without a word")
			continue
		if w.view["battle"] != null:
			fights += 1
			await battle()
			continue
		if w.view["choice"] != null:
			choices += 1
			var words: String = w.view["choice"]["options"][0][0]
			ok(await until(func() -> bool: return has_button(words)), "the choice is put")
			await push(words)
			await until(func() -> bool: return not w.busy)
			continue
		_play(w)
		var was: float = w.view["t"]
		await run(10)
		if OS.get_environment("LOUD") == "2" and int(t / 60.0) != int((t + 10.0) / 60.0):
			print("     t %d %s" % [t, w.view["squads"].map(func(q: Dictionary) -> String: return "%s x%d %s @%d,%d dock %s fuel %.1f ammo %.1f" % [q["name"], q["ships"].size(), q["task"], q["pos"]["x"], q["pos"]["z"], q["docked"], q["fuel"], q["ammo"]])])
		t = w.view["t"] if w.view["t"] > was else t + 1.0
	return [fights, t]


func every_mission() -> void:
	App.allow_saves = false
	var only := OS.get_environment("MISSION")
	ok(Core.campaign_new(5, "journeyman"), "a campaign")
	for m in Core.campaign_view()["missions"]:
		if only != "" and m["id"] not in only.split(","):
			continue
		var clock := Time.get_ticks_msec()
		await App.go("war", {"rehearse": {"mission": m["id"], "minutes": 0}})
		await dev.frames(3)
		ok(App.screen_name == "war" and not App.screen.view.is_empty(), "%s opens" % m["name"])
		var r := await _play_on(float(OS.get_environment("MINUTES")) if OS.get_environment("MINUTES") != "" else 6.0)
		var v := Core.war_view_light() if App.screen_name == "war" else {}
		print("     %-18s %d battles in %s of map time, %s, jobs %s (%d ms)" % [m["name"], r[0], UI.clock(r[1]), v.get("status", "over"),
			" ".join(v.get("objectives", []).map(func(o: Dictionary) -> String: return "%s:%s" % [o["id"], o["state"]])), Time.get_ticks_msec() - clock])
		if last_why != "":
			print("       refused: ", last_why)
			last_why = ""
		await until(func() -> bool: return App.screen_name != "war" or not App.screen._finished, 200)
		UI.close_sheets()
		WarGame.report = {}
		WarGame.live = false


func conquests() -> void:
	await _others_fight()
	for side in ["halyard", "ember"]:
		await App.go("conquest")
		await dev.frames(3)
		ok(WarGame.start_conquest({"size": "small", "faction": side, "seed": 11}, "journeyman") or not App.allow_saves, "a war as %s: %s" % [side, Core.error])
		await App.go("war", {"resume": true})
		await dev.frames(3)
		ok(App.screen.we_ember == (side == "ember"), "the colours are %s's" % side)
		var r := await _play_on(12.0)
		var v: Dictionary = Core.war_view_light() if App.screen_name == "war" else {}
		print("     as %s: %d battles (%d of others) in %s, %s, %d squads, %d bases, tally %s" % [side, r[0], elsewhere, UI.clock(r[1]), v.get("status", "over"), v.get("squads", []).size(), v.get("bases", []).size(), v.get("tally")])
		UI.close_sheets()
		WarGame.live = false


# ---- pulling out, and fighting it again ----

func second_thoughts() -> void:
	App.allow_saves = true
	await App.go("war", {"rehearse": {"mission": "slip_four", "minutes": 0}})
	await dev.frames(3)
	while App.screen.view["battle"] == null and App.screen.view["t"] < 400:
		_play(App.screen)
		await run(10)
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("To battle")), "contact")
	await push("To battle")
	ok(await on_screen("battle"), "the battle is shown")
	var b := App.screen
	await dev.frames(3)
	b.seek(4.0)
	await dev.frames(2)
	b.withdraw()
	await dev.frames(3)
	await push("Withdraw")
	await until(func() -> bool: return not b.args["setup"].get("withdraw", []).is_empty(), 2000)
	await dev.frames(5)
	b.leave()
	ok(await on_screen("war") and await until(func() -> bool: return has_button("Carry on")), "back on the map with the report")
	ok(WarGame.report["withdrew"] and WarGame.report["outcome"]["verdict"] != "side0", "the withdrawal counts: %s, %s" % [WarGame.report["outcome"]["verdict"], WarGame.report["outcome"]["how"]])
	var left: int = WarGame.report["tokens"]
	await push("Redraft (%d left)" % left)
	await push("Spend a token")
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("To battle")), "the same moment comes again")
	ok(Core.war_view()["tokens"] == left - 1, "and cost a token")
	ok(Core.war_pending()["redone"], "with new dice")
	await push("Just tell me how it ends")
	ok(await until(func() -> bool: return has_button("Carry on"), 3000), "and has an end")
	ok(not has_button("Redraft (%d left)" % (left - 1)), "which stays")
	await push("Carry on")
	# Left while a battle was waiting: the war opens at the contact.
	var kept: bool = Saves.exists("war_conquest")
	ok(kept, "saved after the battle")
	await App.go("war", {"load": "war_conquest"})
	await dev.frames(3)
	ok(App.screen_name == "war" and UI.top_sheet() == null, "and it opens again, past the battle")
	Saves.remove("war_conquest")
	WarGame.live = false
	App.allow_saves = false


## The other side raids a base that is nobody's: the war goes on without stopping for it.
func _others_fight() -> void:
	await App.go("war", {"rehearse": {"size": "medium", "faction": "ember", "seed": 4, "minutes": 4}})
	await dev.frames(2)
	var w := App.screen
	var met := false
	for i in 300:
		var p: Variant = Core.war_pending()
		if p != null and not 0 in p["sides"]:
			met = true
		if met and w.view["battle"] == null:
			break
		await dev.frames(1)
		if not met and p == null:
			await run(10)
	ok(met, "the others met")
	ok(w.view["battle"] == null and UI.top_sheet() == null and not w.busy, "a fight between others passes without a word")
	WarGame.live = false


# ---- coming back later ----

func resume() -> void:
	App.allow_saves = true
	Saves.remove("campaign")
	Core.campaign_load("")
	Settings.pad = true
	Settings.device_changed.emit(true)
	await App.go("campaign")
	await dev.frames(4)
	if has_button("New campaign"):
		await push("New campaign")
		await push("Start again")
	# All the way in with the gamepad alone.
	ok(get_viewport().gui_get_focus_owner() != null, "a gamepad lands on how hard")
	await dev.step("pad a")
	await dev.frames(4)
	ok(has_button("Begin"), "A opens the briefing")
	await dev.step("pad a")
	ok(await on_screen("war"), "A begins")
	Settings.pad = false
	Settings.device_changed.emit(false)
	await dev.frames(3)
	await run(20)
	var t: float = App.screen.view["t"]
	App.screen.pause_menu()
	await dev.frames(2)
	await push("Leave for now")
	ok(await on_screen("main_menu"), "leaving goes to the main menu")
	await dev.frames(3)
	# As if the game had been closed.
	WarGame.live = false
	Core.war_new(Core.conquest_map({"size": "small", "seed": 1}), 1, "journeyman")
	await push("Continue")
	ok(await on_screen("war"), "Continue opens the war again")
	await dev.frames(3)
	ok(absf(App.screen.view["t"] - t) < 2.0 and WarGame.kind == "campaign" and App.screen.view["map"] == "clocking_off", "where it was left: %s" % App.screen.view["t"])
	# Losing it.
	for k in 200:
		if App.screen_name != "war" or App.screen.view["status"] != "running":
			break
		if App.screen.view["battle"] != null:
			await battle()
			continue
		# Nobody mends the gun, and out she goes to meet them.
		App.screen.command({"c": "task", "squad": App.screen.view["squads"][0]["id"], "task": {"k": "go", "path": [{"x": 205, "y": 0, "z": 120}]}}, true)
		await run(10)
	ok(await on_screen("campaign"), "a lost mission ends")
	await dev.frames(3)
	ok(has_button("Try again") and Core.campaign_view()["next"] == 0, "and can be tried again")
	await push("Try again")
	ok(has_button("Begin"), "from its briefing")
	Saves.remove("campaign")
	Saves.remove("war_campaign")
	# Conquest by its own form, as Ember.
	await App.go("conquest")
	await dev.frames(3)
	await push("Ember")
	await dev.frames(3)
	await push("Start")
	ok(await on_screen("war") and App.screen.we_ember, "Conquest starts as Ember from its form")
	App.screen.pause_menu()
	await dev.frames(2)
	await push("Give up this war")
	await dev.frames(2)
	ok(UI.top_sheet() != null, "giving up is asked twice")
	UI.close_sheets()
	Saves.remove("war_conquest")
	WarGame.live = false
	App.allow_saves = false
