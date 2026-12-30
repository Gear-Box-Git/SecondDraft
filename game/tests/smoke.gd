extends Node
## Opens every screen, builds ships with mouse and gamepad events, and checks the bridge. Run with tools/smoke.sh.
## Any script or engine error anywhere counts as a failure.

class Ears extends Logger:
	var errors: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

var _ears := Ears.new()
var _failed := 0
var _checks := 0
var dev: Node


func run() -> int:
	OS.add_logger(_ears)
	dev = get_parent()
	var only := OS.get_environment("SMOKE")
	for t in ["bridge", "codes", "battle", "war", "saves", "screens", "designer_mouse", "designer_pad", "designer_edits", "settings", "access", "picture", "hulls", "modes", "war_screens", "war_tools", "war_guide", "war_text", "war_mission", "war_thoughts", "war_resume", "no_retry", "unlocks", "places", "war_missions", "war_conquest"]:
		if only == "" or t in only.split(","):
			var before := _failed
			var start := Time.get_ticks_msec()
			_ears.errors.clear()
			await call("test_" + t)
			for e in _ears.errors.slice(0, 5):
				ok(false, "error: " + e)
			print("%s %s (%d ms)" % ["ok  " if _failed == before else "FAIL", t, Time.get_ticks_msec() - start])
	for long: Array in [["play", "war_campaign"], ["long", "long_session"], ["flashes", "flashes"]]: # only when asked for: see tools/play.sh, long_session.gd and tools/flashes.sh
		if not long[0] in only.split(","):
			continue
		await _part(long[1])
		for e in _ears.errors.slice(0, 5):
			ok(false, "error: " + e)
	await load("res://tests/battle_smoke.gd").new().run(self, only)
	print("%d checks, %d failed" % [_checks, _failed])
	return 1 if _failed else 0


func ok(good: bool, what: String) -> void:
	_checks += 1
	if not good:
		_failed += 1
		printerr("  FAILED: ", what)


## Hulls drawn low, and what has to meet on them.
func test_hulls() -> void:
	await load("res://tests/hulls.gd").new().run(self)


# ---- the bridge ----

func test_bridge() -> void:
	ok(Core.hulls.size() == 12, "12 hulls")
	var d := Core.new_design("Test", "corvette_wren")
	var c := Core.check(d)
	ok(not c["buildable"] and c["problems"].size() >= 4, "an empty hull has problems")
	ok(Core.cannot_place(d, DesignModel.placed("ammo_s", 0, 4, 1, false)).contains("lift"), "the lift is in the way")
	ok(Core.cannot_mount(d, "port1", "gun_s") != "", "no guns on the side")
	var p := Core.places(d, "engine_m", 0, false)
	ok(p[Vector2i(0, 0)] == "" and p[Vector2i(6, 0)] != "", "places says where it fits")
	for st in Core.styles():
		var hull: String = {"carrier": "carrier_rookery", "bomber": "bomber_anvil", "hauler": "hauler_mule"}.get(st["for"], "destroyer_lark")
		ok(Core.check(Core.draft(hull, st["id"], [], 5))["buildable"], "draft %s flies" % st["id"])
		ok(Core.check(Core.autofill(Core.new_design("A", hull), st["id"]))["buildable"], "auto-fill %s flies" % st["id"])
	# Taking every suggestion ends in a ship that can be built.
	var n := 0
	var s: Variant = Core.suggest(d)
	while s != null and n < 60:
		if s["inside"]:
			ok(Core.cannot_place(d, s["inside"]) == "", "suggested place is free")
			d["inside"].append(s["inside"])
		else:
			DesignModel.fit(d, s["outside"]["mount"], s["outside"]["part"])
		n += 1
		s = Core.suggest(d)
	ok(s == null and Core.check(d)["buildable"], "suggestions build a ship in %d steps" % n)
	# Rubbish never crashes.
	ok(Core.check({"nonsense": 1}).is_empty() and Core.error != "", "a bad design gives words, not a crash")
	ok(Core.draft("no_such_hull", "balanced", [], 1) == null, "an unknown hull gives words")
	var wild := Core.new_design("W", "corvette_wren")
	wild["inside"].append({"part": "engine_l", "deck": 99999, "x": 2147483647, "z": -2147483648, "rot": true})
	Core.check(wild)
	ok(true, "wild numbers survive")


func test_codes() -> void:
	var d: Dictionary = Core.draft("cruiser_bastion", "gunline", [], 3)
	var code: Variant = Core.to_code("design", d)
	ok(code is String and code.begins_with("SD1-"), "a code is made")
	ok(Core.from_code("design", code) == d, "and opens as the same ship")
	ok(Core.code_kind(code) == "design", "its kind is known")
	for bad in ["", "hello", "SD1-", code.left(40), code.replace("A", "B"), "SD1-D" + "x".repeat(5000)]:
		ok(Core.from_code("design", bad) == null and Core.error.length() > 5, "bad code refused: " + bad.left(12))


func setup(battle_seed := 7) -> Dictionary:
	var side := func(f: String, hull: String, style: String, first: int) -> Dictionary:
		var ships := []
		for i in 2:
			ships.append({"id": first + i, "name": "Ship %d" % (first + i), "design": Core.draft(hull, style, [], first + i)})
		return {"faction": f, "name": f.capitalize(), "ships": ships}
	return {"rules": Core.version["rules"], "seed": battle_seed, "env": "clear", "sides": [side.call("halyard", "destroyer_lark", "balanced", 1), side.call("ember", "destroyer_shrike", "gunline", 11)]}


func test_battle() -> void:
	var a := await Core.run_battle(setup())
	ok(a != null, "a battle runs: " + Core.error)
	if a == null:
		return
	var b := await Core.run_battle(setup())
	var i := Core.info(a)
	ok(i["hash"] == Core.info(b)["hash"], "the same battle twice")
	ok(i["ships"].size() == 4 and i["seconds"] > 5, "it has ships and lasts")
	var mid: float = i["seconds"] / 2.0
	ok(a.ships_at(mid).size() == 4 * SdBattle.SHIP, "ship positions")
	var shots := 0
	for k in 40:
		shots += a.shots_alive(i["seconds"] * k / 40.0).size() / SdBattle.SHOT
	ok(shots > 0, "shots fly")
	ok(a.shots_between(0, i["seconds"] + 1).size() / SdBattle.SHOT == i["shots"], "every shot starts once")
	var d: Dictionary = i["setup"]["sides"][0]["ships"][0]["design"]
	ok(a.room_state(0, 0).size() == d["inside"].size() + d["outside"].size(), "room state for every part")
	ok(a.ships_at(-5).size() == a.ships_at(9999).size(), "any time is safe")
	ok(a.ships_at(mid) == a.ships_at(mid), "rewind is exact")
	if not i["events"].is_empty():
		ok(not JSON.parse_string(a.explain(i["events"].back()["id"]))["v"].is_empty(), "events explain themselves")
	var bad := setup()
	bad["sides"] = 5
	ok(await Core.run_battle(bad) == null and Core.error != "", "a bad setup gives words")


func test_war() -> void:
	ok(Core.war_view() == {} and Core.error != "", "no war yet")
	var map := Core.conquest_map({"size": "small", "seed": 4})
	ok(Core.war_new(map, 99, "journeyman"), "a war starts: " + Core.error)
	for k in 20:
		Core.war_step(1.0)
	var v := Core.war_view(0)
	ok(v.has("squads") and v.has("bases"), "it can be seen")
	var save := Core.war_save()
	ok(save.length() > 1000 and Core.war_load(save), "saved and loaded: " + Core.error)
	ok(Core.war_save() == save, "and it is the same war")
	ok(Core.war_command(0, {"c": "disband", "squad": 987654}) != "", "a bad order is refused in words")
	ok(not Core.war_load("{\"broken\": true}"), "a broken save is refused")
	ok(Core.war_view(0) == v or not Core.war_view(0).is_empty(), "and the war carries on")
	ok(Core.campaign_new(7, "journeyman"), "a campaign starts: " + Core.error)
	var c := Core.campaign_view()
	ok(c["count"] == 12 and c["next"] == 0 and c["briefing"]["name"] != "", "twelve missions, the first in hand")
	ok(Core.campaign_start() and Core.war_step(1.0), "its first mission can be played: " + Core.error)
	ok(Core.campaign_finish().is_empty() and Core.error.contains("not over"), "an unfinished mission is not counted")
	var kept := Core.campaign_save()
	ok(kept.length() > 50 and Core.campaign_load(kept) and Core.campaign_save() == kept, "the campaign is saved and loaded")
	var seen := [Core.draft("destroyer_lark", "gunline", [], 3)]
	ok(Core.check(Core.counter(seen, "cruiser_bastion", [], 4)["design"])["buildable"], "a counter flies")
	ok(Core.foreman(seen, [], 4)["why"] != "", "the Foreman says what changed")


func test_saves() -> void:
	await _part("saves_test")


## Runs a file of tests that is a node with `smoke`, `dev` and `run()`.
func _part(file: String) -> void:
	var p: Node = load("res://tests/%s.gd" % file).new()
	p.smoke = self
	p.dev = dev
	add_child(p)
	await p.run()
	p.queue_free()


# ---- screens ----

func test_screens() -> void:
	for name in DirAccess.get_directories_at("res://screens"):
		if not App.has_screen(name) or name == "war": # the map needs a war; war_play.gd opens it with one
			continue
		_ears.errors.clear()
		await App.go(name)
		await dev.frames(3)
		ok(App.screen_name == name, "%s opens" % name)
		var f := App.screen.first_focus()
		ok(f != null or name in ["kit", "battle"], "%s has somewhere for a gamepad to land" % name)
		for e in _ears.errors:
			ok(false, "%s: %s" % [name, e])
		_ears.errors.clear()
	await App.home()
	ok(App.screen_name == "main_menu", "home is the main menu")


# ---- the belt: see war_play.gd ----

func _war(what: String) -> void:
	var p: Node = load("res://tests/%s.gd" % {"tools": "war_tools", "guide": "war_guide", "text": "war_text", "no_retry": "proofs", "unlocks": "proofs", "places": "proofs"}.get(what, "war_play")).new()
	p.smoke = self
	p.dev = dev
	add_child(p)
	await p.call(what)
	p.queue_free()


func test_war_screens() -> void: await _war("screens")
func test_war_tools() -> void: await _war("tools")
func test_war_guide() -> void: await _war("guide")
func test_war_text() -> void: await _war("text")
func test_war_mission() -> void: await _war("first_mission")
func test_war_thoughts() -> void: await _war("second_thoughts")
func test_no_retry() -> void: await _war("no_retry")
func test_unlocks() -> void: await _war("unlocks")
func test_places() -> void: await _war("places")
func test_war_resume() -> void: await _war("resume")
func test_war_missions() -> void: await _war("every_mission")
func test_war_conquest() -> void: await _war("conquests")


# ---- the drawing board ----

func _board(hull := "destroyer_lark") -> Screen:
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	await App.go("designer", {"hull": hull})
	await dev.frames(4)
	return App.screen


func _square(d: Screen, deck: int, sq: Vector2) -> Vector2:
	return d.view.screen(d.view.deck_point(deck, sq))


func test_designer_mouse() -> void:
	Settings.pad = false
	var d := await _board()
	d.set_mode(1, true)
	await dev.frames(3)
	d.view.reset_camera(true)
	# Click a card, move over the deck, click to put it down.
	d.picker.choose("engine")
	await dev.frames(3)
	var card: Button = d.picker.cards.get_child(1)
	await _click(card.get_global_rect().get_center())
	ok(d.held != null and d.held.part == "engine_m", "clicking a card picks the part up")
	if d.held == null:
		return
	await dev._mouse(_square(d, 1, Vector2(1.5, 2.5)))
	ok(d.held.fits, "it fits there: " + d.held.why)
	ok(d.model.design["inside"].is_empty(), "nothing is placed yet")
	await _click(_square(d, 1, Vector2(1.5, 2.5)))
	ok(d.model.design["inside"].size() == 1, "clicking puts it down")
	var p: Dictionary = d.model.design["inside"][0]
	ok(p["deck"] == 1 and p["x"] == 1 and p["z"] == 2, "in the right place: " + str(p))
	# Drag a card straight on to the deck.
	card = d.picker.cards.get_child(0)
	var from := card.get_global_rect().get_center()
	var to := _square(d, 1, Vector2(6, 1))
	await dev.step("drag %f %f %f %f" % [from.x, from.y, to.x, to.y])
	ok(d.model.design["inside"].size() == 2 and d.held == null, "dragging a card places it")
	# On the lift it is refused, stays in hand, and says why.
	await _click(card.get_global_rect().get_center())
	await dev._mouse(_square(d, 1, Vector2(8, 2)))
	ok(d.held and not d.held.fits and d.held.why.contains("lift"), "the lift refuses it in words")
	await _click(_square(d, 1, Vector2(8, 2)))
	ok(d.held != null and d.model.design["inside"].size() == 2, "and it stays in hand")
	await dev.step("key Escape")
	ok(d.held == null and App.screen == d, "Escape drops it and stays here")
	# Drag a placed part elsewhere, then undo and redo.
	var a := _square(d, 1, Vector2(6, 1))
	var b := _square(d, 1, Vector2(6, 4))
	await dev.step("drag %f %f %f %f" % [a.x, a.y - 8, b.x, b.y - 8])
	ok(d.model.design["inside"][1]["z"] == 4, "dragging a placed part moves it: " + str(d.model.design["inside"][1]))
	await dev.step("key Ctrl+Z")
	ok(d.model.design["inside"][1]["z"] == 1, "undo")
	await dev.step("key Ctrl+Y")
	ok(d.model.design["inside"][1]["z"] == 4, "redo")
	# Remove with the pointer on it.
	await dev._mouse(_square(d, 1, Vector2(6, 4)) - Vector2(0, 8))
	await dev.step("key X")
	ok(d.model.design["inside"].size() == 1, "X takes out the part under the pointer")
	# Outside: a gun on the back.
	d.set_mode("outside", true)
	d.view.reset_camera(true)
	d.picker.choose("gun")
	await dev.frames(3)
	card = d.picker.cards.get_child(1)
	await _click(card.get_global_rect().get_center())
	var m: Vector2 = d.view.screen(d.view.mounts["top2"]["node"].global_position)
	await _click(m)
	ok(DesignModel.on_mount(d.model.design, "top2") == "gun_m", "a gun goes on the top mount")
	card = d.picker.cards.get_child(2)
	await _click(card.get_global_rect().get_center())
	await _click(d.view.screen(d.view.mounts["starboard2"]["node"].global_position))
	ok(DesignModel.on_mount(d.model.design, "starboard2") == "" and d.held != null, "a gun is refused on the side")
	d.cancel_held()


func _click(at: Vector2) -> void:
	await dev.step("click %f %f" % [at.x, at.y])


func test_designer_pad() -> void:
	Settings.pad = true
	Settings.device_changed.emit(true)
	var d := await _board("corvette_wren")
	ok(d.board.has_focus(), "a gamepad starts on the ship")
	await dev.step("pad lb") # from outside down to the upper deck
	ok(str(d.view.mode) == "1", "shoulder button changes deck: " + str(d.view.mode))
	d.view.reset_camera(true)
	await dev.step("pad x")
	ok(d.picker.is_ancestor_of(get_viewport().gui_get_focus_owner()), "X goes to the parts")
	await dev.step("pad a")
	ok(d.held != null, "A picks the part up")
	if d.held == null:
		return
	var tries := 0
	while not d.held.fits and tries < 12:
		await dev.step("pad dpad_left")
		tries += 1
	ok(d.held.fits, "the cursor finds a free square in %d steps" % tries)
	await dev.step("pad y")
	await dev.step("pad a")
	ok(d.held == null and d.model.design["inside"].size() == 1, "A puts it down")
	await dev.step("pad a")
	ok(d.held != null and d.held.from == 0, "A again picks it back up")
	await dev.step("pad l3")
	ok(d.held == null and d.model.design["inside"].is_empty(), "left stick click takes it out")
	await dev.step("pad select")
	ok(d.picker.is_ancestor_of(get_viewport().gui_get_focus_owner()), "View moves to the panels")
	await dev.step("pad select")
	ok(d.tools["bar"].is_ancestor_of(get_viewport().gui_get_focus_owner()), "and on to the tools")
	await dev.step("pad a")
	ok(UI.top_sheet() != null, "A opens a sheet")
	await dev.step("pad a")
	ok(d.model.check["buildable"], "A fills the ship in the first style")
	await dev.step("pad rb")
	d.set_mode("outside", true)
	d.board.grab_focus()
	await dev.step("pad dpad_right")
	ok(d._hover_mount != "", "the stick walks the mounts")
	await dev.step("pad a")
	ok(d.held != null, "and A takes the part off")
	await dev.step("pad b")
	ok(d.held == null, "B puts it back")
	Settings.pad = false
	Settings.device_changed.emit(false)


func test_designer_edits() -> void:
	var d := await _board()
	var m: DesignModel = d.model
	m.replace_all("fill", Core.autofill(m.design, "balanced"))
	await dev.frames(2)
	var parts: int = m.design["inside"].size()
	for sheet in ["Orders", "Shutdown list", "Computers", "Versions", "More", "Fill the rest"]:
		await dev.step("push " + sheet)
		ok(UI.top_sheet() != null, sheet + " opens")
		ok(get_viewport().gui_get_focus_owner() != null, sheet + " takes focus")
		await dev.step("back")
		ok(UI.top_sheet() == null, sheet + " closes")
	DesignSheets.share(d)
	await dev.frames(2)
	UI.close_sheets()
	# Every problem has somewhere to go.
	var bad := Core.new_design("Bad", "destroyer_lark")
	bad["inside"] = [DesignModel.placed("ammo_s", 0, 2, 2, false), DesignModel.placed("engine_m", 1, 7, 1, false)]
	bad["outside"] = [{"mount": "top1", "part": "gun_s"}, {"mount": "port1", "part": "emitter_s"}]
	m.replace_all("bad", bad)
	await dev.frames(2)
	for p in m.check["problems"]:
		d._go_to_problem(p)
		await dev.frames(1)
		UI.close_sheets()
	ok(m.check["problems"].size() >= 6, "a bad ship has a list")
	m.undo()
	ok(m.design["inside"].size() == parts, "undo brings back the whole ship")
	# Every hull can be shown and changed to.
	for h in Core.hulls:
		m.replace_all("hull", DesignSheets.onto(m.design, h))
		ok(m.check["problems"].all(func(p: Dictionary) -> bool: return p["code"] not in ["place", "mount", "part"]), "%s holds only what fits" % h)
		d.set_mode("all", true)
		d.set_mode(0, true)
		d.set_mode("outside", true)
		await dev.frames(1)
	# Main computer index survives a removal before it.
	var e := Core.new_design("I", "destroyer_lark")
	e["inside"] = [DesignModel.placed("fuel_s", 0, 4, 2, false), DesignModel.placed("computer_s", 0, 5, 2, false)]
	e["main"] = 1
	DesignModel.take_out(e, 0)
	ok(e["main"] == 0, "the main computer is still the same one")
	ok(DesignModel.bill(e, {"parts": {}})["short"] == {"computer_s": 1}, "stock knows what is short")
	ok(DesignModel.bill(e, {"parts": {}}, e)["short"] == {}, "a refit does not count what is already aboard")


func test_picture() -> void:
	await load("res://tests/picture.gd").new().run(self)


func test_modes() -> void:
	await load("res://tests/modes.gd").new().run(self)


func test_access() -> void: await _part("access")


func test_settings() -> void:
	await App.go("settings", {"tab": "control"})
	var lost := Settings.bind("rotate", "E", false)
	ok("Open the parts list" in lost and Settings.binds["parts"]["keys"].is_empty(), "taking a key says who lost it")
	Settings.reset_binds()
	# A changed key and a changed gamepad button do the work, and the old ones no longer do.
	Settings.bind("next_moment", "K", false)
	Settings.bind("order", "rb", true)
	await App.go("test_range")
	await dev.frames(3)
	for x in [["mouse", "key N", 0], ["mouse", "key K", 1], ["pad", "pad x", 0], ["pad", "pad rb", 1]]:
		await dev.step("device " + x[0])
		var luck: int = App.screen.luck
		await dev.step(x[1])
		await dev.frames(2)
		ok(App.screen.luck - luck == x[2], "after a change of controls \"%s\" %s" % [x[1], "works" if x[2] else "does nothing"])
	await dev.step("device mouse")
	Settings.reset_binds()
	await App.go("settings", {"tab": "control"})
	for t in ["video", "audio", "access", "play", "control"]:
		App.screen._show(t)
		await dev.frames(1)
	for k: float in [0.8, 1.6]:
		Settings.set_v("access/text_scale", k)
		await App.go("designer", {"hull": "carrier_gantry"})
		await dev.frames(4)
		var d := App.screen
		var view := d.get_viewport_rect()
		for c: Control in [d._left, d._right_scroll, d.picker, d.tools["bar"]]:
			ok(view.grow(1).encloses(c.get_global_rect()), "at %d%% text nothing leaves the screen: %s" % [k * 100, c.get_global_rect()])
	Settings.set_v("access/text_scale", 1.0)
