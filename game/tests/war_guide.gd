extends "res://tests/war_play.gd"
## Help by difficulty, the shapes for the two sides, the Foreman's room, and two pages of the drawing board. SMOKE=war_guide tools/smoke.sh


func guide() -> void:
	await _next_steps()
	await _marks()
	await _room()
	await _board()


## An Apprentice is always told what to do next, and following it gets on with the job; nobody else is told.
func _next_steps() -> void:
	for m in ["clocking_off", "slip_four", "finders", "kiln", "night_shift"]:
		await App.go("war", {"rehearse": {"mission": m, "level": "apprentice"}})
		await dev.frames(3)
		var n := WarGuide.next(App.screen)
		ok(n.get("text", "") != "" and not n["text"].contains("%"), "an Apprentice is told what to do first in %s" % m)
	await App.go("war", {"rehearse": {"mission": "finders", "level": "journeyman"}})
	await dev.frames(3)
	ok(WarGuide.next(App.screen).is_empty(), "a Journeyman is not")
	for l in [["journeyman", true], ["master", false], ["foreman", false]]:
		WarGame.difficulty = l[0]
		Hints.forget()
		Settings.set_v("play/hints", true)
		ok(Hints.once("map_wreck", "Wreck", "Words.") == l[1], "small notes %s a %s" % ["are for" if l[1] else "are not for", l[0]])
		UI.close_notes()
		ok(Hints.once("map_move", "Move", "Words."), "how to move is said to a %s" % l[0])
		UI.close_notes()
	Settings.set_v("play/hints", false)


func _marks() -> void:
	var was: bool = Settings.get_v("access/marks")
	for on in [true, false]:
		Settings.set_v("access/marks", on)
		await App.go("war", {"rehearse": {"mission": "slip_four"}})
		await dev.frames(4)
		var seen := App.screen.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is SideMark and n.is_visible_in_tree())
		ok(seen.is_empty() != on, "with side marks %s the map %s them" % ["on" if on else "off", "shows" if on else "has none of"])
	Settings.set_v("access/marks", was)


func _room() -> void:
	for option in 2:
		await App.go("war", {"rehearse": {"mission": "night_shift"}})
		await dev.frames(3)
		var w := App.screen
		w.dev_room()
		await dev.frames(4)
		ok(w.room != null and UI.top_sheet() == null, "the choice is made in the room itself")
		ok(w.on_back() and w.room != null, "backing out does not dodge the question")
		await push(Core.mission_map("night_shift")["choices"][0]["options"][option][0])
		ok(await until(func() -> bool: return w.room == null and not w.busy), "and after answer %d the map goes on" % (option + 1))


func _board() -> void:
	ok(NumbersPanel.words(NumbersPanel.values(Core.check(Core.new_design("Bare", "corvette_wren")))["shots"], "secs") == "–", "an unarmed ship has no time its shots last")
	for outside in [false, true]:
		PartSizes.open(outside)
		await dev.frames(3)
		var words: Array = UI.top_sheet().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		ok(("15 tubes" if outside else "400") in words, "the page of sizes shows what the largest give")
		UI.close_sheets()
		await dev.frames(2)
