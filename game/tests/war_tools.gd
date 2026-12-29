extends "res://tests/war_play.gd"
## Everything a base and a squad can do, through the sheets and lists a player uses. SMOKE=war_tools tools/smoke.sh


func row_with(words: String) -> BaseButton:
	for l: Label in UI.top_sheet().find_children("*", "Label", true, false):
		if l.text == words:
			var p: Node = l
			while p != null and not p is BaseButton:
				p = p.get_parent()
			if p != null:
				return p
	return null


## Presses a line of the orders list for the chosen squad, at a place or on a thing.
func order(line: String, at: Vector3, key := "") -> bool:
	var w := App.screen
	w.open_orders(key, at, Vector2(700, 400))
	await dev.frames(3)
	var b := dev.find_button(line) as BaseButton
	ok(b != null and not b.disabled, "\"%s\" is on the list" % line)
	if b == null or b.disabled:
		w.menu.shut()
		return false
	b.pressed.emit()
	await dev.frames(3)
	return true


func called(name: String) -> Dictionary:
	for q in App.screen.view["squads"]:
		if q["name"] == name:
			return q
	return {}


func stock(what: String) -> float:
	return App.screen.own_base(App.screen.base_view.base_id)["stock"][what]


func tools() -> void:
	App.allow_saves = true
	await App.go("war", {"rehearse": {"mission": "marked_drawings", "minutes": 0}})
	await dev.frames(3)
	var w := App.screen
	var home: int = w.view["bases"][0]["id"]
	# Squads in dock can be picked off the map; orders pointed at them go to the dock.
	var lark := called("Lark squad")
	var hammer := called("Hammer squad")
	w.belt.look_at_place(WarBelt.v3(lark["pos"]), 230, true)
	await dev.frames(3)
	var key := "squad%d" % hammer["id"]
	var p: Vector2 = w.belt.screen(w.belt.things[key]["at"])
	ok(w.pick(p) == key, "a squad in dock is picked where it lies: %s" % w.pick(p))
	ok(w._target(key) == "base%d" % home, "and an order there means the dock")
	# Merging: the bombers join the line.
	w.open_base(home)
	await dev.frames(3)
	await push("Ships and squads")
	for s in hammer["ships"]:
		row_with(s["name"]).button_pressed = true
	await dev.frames(2)
	await push("Into Lark squad")
	ok(called("Hammer squad").is_empty() and called("Lark squad")["ships"].size() == 6, "two squads become one of six")
	for s in hammer["ships"]:
		row_with(s["name"]).button_pressed = true
	await dev.frames(2)
	await push("New squad")
	ok(w.view["squads"].size() == 3 and called("Lark squad")["ships"].size() == 4, "and part again")
	UI.close_sheets()
	await dev.frames(2)
	# Refit: off to the drawing board, back with a price, and the ship comes out changed.
	var ship: Dictionary = called("Lark squad")["ships"].filter(func(s: Dictionary) -> bool: return s["class"] == "corvette")[0]
	await push("Ships and squads")
	row_with(ship["name"]).button_pressed = true
	await dev.frames(2)
	await push("Refit")
	ok(await on_screen("designer"), "Refit opens the drawing board")
	await dev.frames(5)
	var other: Dictionary = Core.stock_designs().filter(func(x: Dictionary) -> bool: return x["id"] == "wren_racks")[0]["design"]
	ok(other["hull"] == ship["hull"], "the same hull")
	for k in other:
		if k != "name":
			App.screen.model.design[k] = other[k].duplicate(true) if other[k] is Array or other[k] is Dictionary else other[k]
	await push("Refit her")
	ok(await until(func() -> bool: return UI.top_sheet() != null and has_button("Refit")), "and the price is shown")
	w = App.screen
	await push("Refit")
	ok(w.own_base(home)["queue"].any(func(x: Dictionary) -> bool: return x["refit"] == ship["id"]), "it goes into the dock")
	await run(150, func() -> bool: return App.screen.own_base(home)["queue"].is_empty())
	var after: Array = called("Lark squad")["ships"].filter(func(s: Dictionary) -> bool: return s["id"] == ship["id"])
	ok(after.size() == 1 and after[0]["design"] != ship["design"], "and comes out changed")
	# The shelves: melting, and loading a hauler by hand.
	w = App.screen
	if w.base_view == null:
		w.open_base(home)
		await dev.frames(3)
	BaseSheets.stock(w, home)
	await dev.frames(3)
	var scrap := stock("scrap")
	var melt: Array = UI.top_sheet().find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.begins_with("Melt one"))
	ok(not melt.is_empty(), "there is something to melt")
	melt[0].pressed.emit()
	await dev.frames(2)
	ok(stock("scrap") > scrap, "melting a part gives scrap: %d, was %d" % [stock("scrap"), scrap])
	var fuel := stock("fuel")
	var slides: Array = UI.top_sheet().find_children("*", "HSlider", true, false)
	ok(slides.size() == 3, "three things to load: %d" % slides.size())
	slides[1].value = 200
	await push("Load it")
	ok(absf(called("Mule squad")["cargo"]["fuel"] - 200.0) < 1.0 and absf(stock("fuel") - (fuel - 200.0)) < 5.0, "200 fuel goes aboard: %s" % called("Mule squad")["cargo"])
	UI.close_sheets()
	await dev.frames(2)
	await push("To the map")
	# Lying in wait, mines and a drone, from the list of orders.
	w.choose(called("Lark squad")["id"])
	var here := WarBelt.v3(w.own_base(home)["pos"])
	var rocks := Vector3(262, 0, 96)
	await order("Send a scout drone here", here + Vector3(60, 0, 20))
	ok(w.view["drones"].size() == 1, "a drone is out")
	await order("Lay mines here", here + Vector3(55, 0, -20))
	await run(90, func() -> bool: return App.screen.view["mines"].size() > 0 and called("Lark squad")["task"]["k"] == "idle")
	ok(w.view["mines"].size() > 0 and w.view["mines"][0]["side"] == 0, "mines are laid: %d" % w.view["mines"].size())
	await order("Go there and lie in wait", rocks)
	await run(240, func() -> bool: return called("Lark squad")["task"]["k"] == "ambush" and called("Lark squad")["hidden"])
	ok(called("Lark squad")["task"]["k"] == "ambush" and called("Lark squad")["hidden"], "the squad lies hidden: %s" % called("Lark squad")["task"]["k"])
	# Saving by hand, from the menu, and loading it from the menu.
	for i in range(1, 7):
		Saves.remove("war_slot_%d" % i)
	w = App.screen
	var t: float = w.view["t"]
	w.pause_menu()
	await dev.frames(2)
	await push("Save")
	row_with("Save here").pressed.emit()
	await dev.frames(3)
	ok(Saves.exists("war_slot_1"), "the first place is written")
	await run(20)
	Saves.remove("war_conquest")
	Saves.remove("war_campaign")
	App.screen.pause_menu()
	await dev.frames(2)
	await push("Load")
	var saved: Array = UI.top_sheet().body.find_children("*", "BaseButton", true, false)
	ok(saved.size() >= 1, "and is on the list")
	var old := w.get_instance_id()
	saved[0].pressed.emit()
	await dev.frames(3)
	await push("Load")
	ok(await until(func() -> bool: return App.screen.get_instance_id() != old and App.screen_name == "war" and not App._busy and App.screen.view.has("t")), "it loads")
	await dev.frames(3)
	ok(absf(App.screen.view["t"] - t) < 3.0, "where it was: %.1f, was %.1f" % [App.screen.view["t"], t])
	ok(App.screen.view["mines"].size() > 0 and called("Lark squad")["hidden"], "mines, ambush and all")
	Saves.remove("war_slot_1")
	await _leave_at_contact()
	Saves.remove("war_conquest")
	WarGame.live = false
	App.allow_saves = false


## A battle that comes up in the moment the map is left must not follow the player out.
func _leave_at_contact() -> void:
	await App.go("war", {"rehearse": {"mission": "slip_four", "minutes": 0}})
	await dev.frames(3)
	var w := App.screen
	for i in 400:
		if Core.war_pending() != null:
			break
		if i % 20 == 0:
			_play(w)
		Core.war_step(0.5)
	ok(Core.war_pending() != null, "a battle is waiting")
	w.refresh()
	App.home()
	await dev.frames(2)
	await on_screen("main_menu")
	await dev.frames(20)
	ok(App.screen_name == "main_menu" and UI.top_sheet() == null, "nothing hangs over the main menu")
