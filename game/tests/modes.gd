extends RefCounted
## Skirmish, challenges, duel and workshop, played from end to end. Battles run for real; the battle screen is stood in for here.
## Called by smoke.gd: `await load("res://tests/modes.gd").new().run(self)`.

var t: Node # smoke.gd: ok()
var dev: Node
var last := {} # what the battle screen was given


func run(smoke: Node) -> void:
	t = smoke
	dev = smoke.dev
	App.allow_saves = false
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	Fights.stand_in = func(a: Dictionary) -> void:
		last = a
		App.go("credits", {"battle": a}) # any other screen, so that going back is the real thing
	await _rules()
	await _skirmish()
	await _challenges()
	await _duel()
	await _range()
	await _workshop()
	await _by_pad()
	await _tap()
	await _sizes()
	Fights.stand_in = Callable()
	last = {}
	await _for_real()
	Settings.pad_only = Settings.ANY_PAD


func ok(good: bool, what: String) -> void:
	t.ok(good, what)


func _push(words: String) -> void:
	var b: BaseButton = dev.find_button(words)
	ok(b != null and not b.disabled, "\"%s\" can be pressed" % words)
	if b and not b.disabled:
		await dev.step("push " + words)
		await dev.frames(3)


## Plays the battle that was asked for and hands the result back, as the real screen does when the player leaves the aftermath.
func _play() -> Dictionary:
	await dev.frames(4)
	ok(not last.is_empty(), "a battle was asked for")
	if last.is_empty():
		return {}
	var a := last
	last = {}
	ok(Core.to_code("setup", a["setup"]) != null, "its setup is sound: " + Core.error)
	var b: SdBattle = await Core.run_battle(a["setup"])
	ok(b != null, "and it runs: " + Core.error)
	var info := Core.info(b)
	a["then"].call({"info": info, "setup": a["setup"], "battle": b})
	await dev.frames(6)
	return info


# ---- the rules object and the yard's pencil ----

func _rules() -> void:
	for c in Core.challenges():
		var r := DraftRules.make(c["limits"])
		var plain := r.words().map(func(w: String) -> String: return w.replace(",", ""))
		ok(plain == c["rules"].map(func(w: String) -> String: return w.replace(",", "")), "%s: the same rules in the same words: %s" % [c["id"], plain])
		# Our answer and the engine's agree for every stock design.
		for s in Core.stock_designs():
			var one := Fleet.new()
			one.add(s["design"])
			var ours := r.fleet(one).is_empty()
			var theirs := Core.challenge_refuse(c["id"], [s["design"]]).is_empty()
			ok(ours == theirs, "%s and %s: we say %s, the engine says %s" % [c["id"], s["id"], ours, theirs])
	for money in [1200, 3000, 6000, 12000]:
		for draw_seed in 4:
			var r := DraftRules.make({"scrap": money, "ships": 4})
			var f := FleetDraw.fleet(0, r, draw_seed)
			ok(r.fleet(f).is_empty(), "a drawn fleet keeps the rules (%d scrap): %s" % [money, r.fleet(f)])
			ok(money > 9000 or f.cost() > money * 0.6, "and uses the money: %d of %d" % [f.cost(), money])
	var bare := DraftRules.make({"without": ["gun", "missile", "ammo"], "ships": 1})
	var d := FleetDraw.one("destroyer_lark", "lancer", 3, bare)
	ok(not d.is_empty() and "gun" not in DraftRules.kinds(d), "the yard can draw without shells")


# ---- skirmish ----

func _skirmish() -> void:
	Saves.profile.erase("skirmish")
	Saves.profile["designs"] = {}
	await App.go("skirmish")
	await dev.frames(3)
	var s: Screen = App.screen
	ok(s.mine.ships.size() > 0 and s.theirs.ships.size() > 0, "two fleets stand ready the first time")
	ok(not s._go_button.disabled, "and can fight at once: " + str(s.desk.reasons()))
	# Press a ship, use every row of its sheet.
	var n: int = s.mine.ships.size()
	s.desk.lineup.pressed.emit(0, 0)
	await dev.frames(2)
	ok(UI.top_sheet() != null, "a ship opens its sheet")
	await _push("One more the same")
	ok(s.mine.ships.size() == n + 1 and s.mine.ships[n]["name"] != s.mine.ships[0]["name"], "one more, with its own name")
	s.desk.lineup.pressed.emit(0, n)
	await dev.frames(2)
	await _push("Lead the fleet")
	await dev.frames(2)
	s.desk.lineup.pressed.emit(0, 1)
	await dev.frames(2)
	await _push("Leave it at home")
	ok(s.mine.ships.size() == n, "and one fewer")
	# To the drawing board and back, by the button and by Escape.
	s.desk.lineup.pressed.emit(0, 0)
	await dev.frames(2)
	await _push("Change the drawing")
	await dev.frames(3)
	ok(App.screen_name == "designer", "the drawing board opens")
	App.screen.model.rename("Second Try")
	await dev.frames(1)
	await _push("Back to the fleet")
	await dev.frames(4)
	s = App.screen
	ok(App.screen_name == "skirmish" and s.mine.ships[0]["name"] == "Second Try", "the changed ship is back in its place")
	ok(s.mine.ships[0]["id"] != "" and Saves.design_entry(s.mine.ships[0]["id"])["design"]["name"] == "Second Try", "and it is in the library")
	s.desk.draw_new(0, "corvette_wren")
	await dev.frames(4)
	var m: DesignModel = App.screen.model
	m.replace_all("fill", Core.autofill(m.design, "skirmisher"))
	await dev.step("back")
	await dev.frames(4)
	s = App.screen
	ok(App.screen_name == "skirmish" and s.mine.ships.back()["design"]["hull"] == "corvette_wren", "a new drawing joins the fleet, also by Escape")
	# Every tab of the chooser, and taking one.
	for tab in ["mine", "yard", "draw", "new"]:
		FleetSheets.choose(s.desk, 1, 0, tab)
		await dev.frames(2)
		ok(UI.top_sheet() != null, "chooser: " + tab)
		if tab == "draw":
			await _push("Draw another")
			await _push("Take this one")
			ok(UI.top_sheet() == null, "taking a ship closes the chooser")
		UI.close_sheets()
		await dev.frames(1)
	# The yard's opponents.
	await _push("Draw me an opponent")
	ok(s.theirs.ships.size() > 0 and absf(s.theirs.cost() - s.mine.cost()) < s.mine.cost() * 0.5, "an opponent for about the same money: %d, %d" % [s.theirs.cost(), s.mine.cost()])
	s._draw_beat()
	var wait := 0
	while s._busy and wait < 1200:
		await dev.frames(1)
		wait += 1
	ok(not s._busy and s.theirs.why.ends_with("."), "something to beat me, and why: " + s.theirs.why)
	# Every place, both ambushes, each base, with and without a guard, both colours.
	var seen := {}
	for i in 6:
		s.state["env"] = Places.ALL[i]["id"]
		s.state["raid"] = [0, 1, 2, 3, 3, 0][i]
		s.state["ambush"] = [-1, 0, 1, -1, 0, 1][i]
		s.state["ember"] = i % 2 == 1
		s.state["fixed"] = i < 2
		if i == 4: s.theirs.clear()
		if i == 5: s._draw_theirs()
		s._again()
		await dev.frames(3)
		s._fight()
		var asked: Dictionary = last.get("setup", {})
		ok(asked.get("env", "") == Places.ALL[i]["id"] and (asked.get("base") != null) == (s.state["raid"] > 0), "the battle asked for is the one chosen")
		ok(asked["sides"][0]["faction"] == ("ember" if i % 2 == 1 else "halyard"), "in the chosen colours")
		seen[asked["seed"]] = true
		await _play()
		s = App.screen
		ok(App.screen_name == "skirmish", "and back to the skirmish")
	ok(seen.size() >= 4, "new dice each time, unless fixed")
	# A limit that is broken says so and stops the fight.
	s.state["budget"] = 2500
	s._again()
	await dev.frames(3)
	ok(s._go_button.disabled and s._why.text.contains("over the limit"), "too dear a fleet stays at home: " + s._why.text)
	s.state["budget"] = 0
	s.state["raid"] = 0
	s._again()
	await dev.frames(2)


# ---- challenges ----

func _challenges() -> void:
	Saves.profile["medals"] = {}
	Saves.profile["answers"] = {}
	await App.go("challenges")
	await dev.frames(3)
	var s: Screen = App.screen
	ok(s._tiles.size() == 24, "twenty-four on the shelves")
	ok(s.args["id"] == "first_coat", "the first is in hand")
	for c in s.all:
		s._show(c["id"], false)
		ok(s.first_focus() != null, "%s can be looked at" % c["id"])
	ok(s._go_button.disabled, "the last shelf is still shut")
	s._show("first_coat", true)
	await dev.frames(2)
	ok(s._go_button.disabled, "nobody goes without a ship")
	# What is not allowed is said on the drawing board before it is tried.
	s._show("no_shells", true)
	await dev.frames(1)
	s.desk.draw_new(0, "destroyer_lark")
	await dev.frames(4)
	var d: Screen = App.screen
	ok(d.rules != null and d.rules_card.visible, "the rules hang by the board")
	ok(d.picker.barred(Core.part("gun_s")).contains("No guns"), "guns are barred in words: " + d.picker.barred(Core.part("gun_s")))
	ok(d.picker.barred(Core.part("beam_s")) == "", "beams are not")
	d.picker.choose("gun")
	await dev.frames(1)
	d.picker.cards.get_child(0).pressed.emit()
	await dev.frames(1)
	ok(d.held == null, "a barred part does not leave the shelf")
	d.model.replace_all("fill", DesignSheets._keep_to(d.model, Core.autofill(d.model.design, "lancer", d.model.unlocks()), d.model.design))
	ok(d.rules.part(Core.part("ammo_s")) != "" and DraftRules.kinds(d.model.design).all(func(k: String) -> bool: return k not in ["gun", "missile", "ammo"]), "auto-fill keeps to the rules")
	await dev.step("back")
	await dev.frames(4)
	s = App.screen
	ok(App.screen_name == "challenges" and s.args["answer"] and s.mine.ships.size() == 1, "and the ship is in the answer")
	# Win the first one. Several answers from the yard, as a player would try them.
	s._show("first_coat", true)
	await dev.frames(1)
	var won := {}
	for style in ["balanced", "brawler", "gunline", "missileer", "skirmisher", "lancer"]:
		s.mine.clear()
		s.mine.add(FleetDraw.one("corvette_dart", style, 5, s.desk.rules[0]))
		ok(not s._go_button.disabled, "a corvette may go")
		s._send()
		await _play()
		s = App.screen
		ok(App.screen_name == "challenges" and UI.top_sheet() != null, "the result is shown")
		won = s.record("first_coat")
		UI.close_sheets()
		await dev.frames(1)
		if won["medal"] != "none": break
	ok(won["medal"] != "none", "first_coat can be won: " + str(won.get("medal")))
	ok(won.has("fleet") and won["tries"] >= 1, "the winning fleet is kept")
	# After a loss, a limit that was kept is not crossed out: the loss is.
	s._report({"won": false, "medal": "none", "before": "none", "secs": 60.0, "scrap": 1146, "lost": 1, "hull": 0.0, "lines": [["bronze", "Win", false], ["silver", "Spend no more than 7900 scrap", false], ["gold", "Lose no ships", false]]})
	await dev.frames(2)
	var marks: Array = UI.top_sheet().body.find_children("*", "Control", true, false).filter(func(x: Node) -> bool: return x is Icon).map(func(x: Icon) -> String: return x.icon)
	ok(marks == ["stop", "dot", "dot"], "a lost challenge marks the loss and leaves the medals open: %s" % [marks])
	UI.close_sheets()
	await dev.frames(1)
	# A worse try never takes a medal away.
	var kept: Dictionary = won.duplicate(true)
	s.keep("first_coat", {"won": false, "medal": "none", "secs": 5.0, "scrap": 1, "lost": 1, "hull": 0.0, "lines": []}, {})
	ok(s.record("first_coat")["medal"] == kept["medal"] and s.record("first_coat")["secs"] == kept["secs"], "the best result is kept")
	for i in 4:
		Saves.profile["medals"][s.all[i]["id"]] = {"medal": "bronze", "tries": 1, "losses": 0, "secs": 60.0, "hull": 0.5, "lost": 0, "scrap": 2000}
	ok(s.shelf_open(1) and not s.shelf_open(2), "four wins open the second shelf")
	for j in [{"won": true, "secs": 72.0, "scrap": 2300, "lost": 1, "hull": 0.4, "lines": [["bronze", "Win", true], ["silver", "Win within 1:05", false]]}]:
		ok(s.next_goal(j).contains("1:05") and s.next_goal(j).contains("1:12"), "the next goal says how near it was: " + s.next_goal(j))
	var lost := {"won": false, "secs": 29.0, "scrap": 601, "lost": 1, "hull": 0.0, "lines": [["bronze", "Win", false]]}
	ok(s.next_goal(lost).begins_with("Win it first"), "a first loss says to win it first")
	lost["before"] = "silver"
	ok(s.next_goal(lost).begins_with("Your silver stays") and not s.next_goal(lost).contains("Win it first"), "a loss after a win says the medal stays: " + s.next_goal(lost))


# ---- duel ----

func _duel() -> void:
	Saves.profile.erase("duel")
	Saves.profile["designs"] = {}
	await App.go("duel")
	await dev.frames(3)
	var s: Screen = App.screen
	s.bout["names"] = ["Ann", "Bram"]
	s.bout["purse"] = 3500
	s.bout["best"] = 3
	s.bout["minutes"] = 5
	await _push("Begin")
	var rounds := 0
	while s.bout["stage"] != "end" and rounds < 12:
		var stage: String = s.bout["stage"]
		match stage:
			"hand":
				var me: int = s._turn()
				ok(not _any_text(s, s.bout["fleets"][1 - me]["ships"].map(func(x: Dictionary) -> String: return x["name"])), "nothing of the other fleet shows on the curtain")
				await _push("I am " + s._name(me))
			"draw":
				ok(s._clock != null, "the clock runs")
				if s.desk.fleets[0].ships.is_empty(): await _push("Draw me a fleet")
				if rounds == 0:
					# To the board with one: it must not land in the shared library, and the clock goes along.
					s.desk.draw_ship(0, 0)
					await dev.frames(4)
					ok(App.screen_name == "designer" and App.screen.clock_card != null, "the clock is on the board too")
					App.screen.model.rename("Secret")
					await _push("Back to the fleet")
					await dev.frames(4)
					s = App.screen
					ok(s.desk.fleets[0].ships[0]["name"] == "Secret", "the ship comes back")
					ok(Saves.design_list().is_empty(), "and nobody finds it in the library")
				if rounds == 0 and s._turn() == 0:
					# A ship sent home just before the clock runs out: the offer to bring it back names it.
					var f: Fleet = s.desk.fleets[0]
					var gone: Dictionary = f.ships[0]
					var before := f.data()
					s.desk.lineup.pressed.emit(0, 0)
					await dev.frames(2)
					await _push("Leave it at home")
					ok(_seen_anywhere([gone["name"]]), "sending one home says its name")
					f.become(Fleet.make(before))
					s._put_away()
					await dev.frames(3)
					var names: Array = before["ships"].map(func(x: Dictionary) -> String: return x["name"])
					ok(s.bout["stage"] == "hand" and not _seen_anywhere(names), "and the curtain takes that away too")
					await _push("I am " + s._name(1))
					ok(not _seen_anywhere(names), "nor does the second player see it at the table")
					for tab in ["mine", "yard", "draw", "new"]:
						FleetSheets.choose(s.desk, 0, -1, tab)
						await dev.frames(2)
						ok(not _seen_anywhere(["Secret"]), "nor in the chooser: " + tab)
						UI.close_sheets()
						await dev.frames(1)
					FleetSheets.shelf(s.desk, 0)
					await dev.frames(2)
					ok(not _seen_anywhere(names), "nor among the kept fleets")
					UI.close_sheets()
					await dev.frames(1)
					continue
				await _push("My fleet is ready")
				await _push("Ready")
			"look": await _push("Show them")
			"reveal":
				ok(s.desk.fleets[0].ships.size() > 0 and s.desk.fleets[1].ships.size() > 0, "both are shown at once")
				ok(s.desk.fleets.all(func(f: Fleet) -> bool: return f.cost() <= 3500), "within the same purse")
				await _push("Fight")
				await _play()
				s = App.screen
				ok(App.screen_name == "duel" and s.bout["stage"] in ["score", "end"], "the round is counted")
				rounds += 1
			"score":
				if rounds == 1:
					await _push("Same ships, new round")
				else:
					s._show("hand")
					await dev.frames(2)
	ok(s.bout["stage"] == "end" and s.bout["score"].max() == 2, "somebody wins two rounds: " + str(s.bout["score"]))
	ok(s.bout["log"].size() == rounds, "every round is on the list")
	await _push("Keep both fleets")
	ok(Fleet.kept().size() >= 2, "both fleets go on the shelf")
	# Time running out ends the turn, with a fleet, wherever the player is.
	await _push("Another duel")
	s._begin_drawing()
	await dev.frames(2)
	s.bout["until"] = Time.get_ticks_msec() - 1
	await dev.frames(3)
	ok(s.bout["stage"] == "hand" and s._turn() == 1 and not s.bout["fleets"][0]["ships"].is_empty(), "time up: the yard draws and the other takes over")
	# Only the right gamepad counts.
	s.bout["hands"] = [0, 1]
	Settings.pad_only = 1
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_A
	e.device = 0
	ok(not InputMap.event_is_action(e, "ui_accept"), "the other gamepad does nothing")
	e.device = 1
	ok(InputMap.event_is_action(e, "ui_accept"), "one's own does")
	Settings.pad_only = Settings.ANY_PAD
	e.device = 0
	ok(InputMap.event_is_action(e, "ui_accept"), "and afterwards any will do")
	# Counting.
	var even := {"seconds": 120.0, "outcome": {"verdict": "draw", "ships": [{"side": 0, "state": "fighting", "condition": {"hull": 0.5}}, {"side": 1, "state": "wreck", "condition": {"hull": 0.0}}, {"side": 1, "state": "fighting", "condition": {"hull": 0.8}}]}}
	ok(s.winner(even) == 0, "after a draw the fuller hulls win, lost ships counting as nothing")


## Any of these words, or a sentence with one, anywhere in the picture: screen, sheets, toasts, notes and tips.
func _seen_anywhere(words: Array) -> bool:
	for l: Label in App.get_tree().root.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and words.any(func(w: String) -> bool: return l.text == w or l.text.begins_with(w + " ")):
			return true
	return false


# ---- test range ----

func _range() -> void:
	Saves.profile["designs"] = {}
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	var id := Saves.put_design(Core.stock_designs()[0]["design"])
	await App.go("test_range")
	await dev.frames(3)
	# On a gamepad the directions belong to the focus; the dice have their own button, and the hint shows it.
	await dev.step("device pad")
	App._focus_first()
	var luck: int = App.screen.luck
	await dev.step("pad dpad_right")
	await dev.frames(2)
	ok(App.screen.luck == luck, "a direction on the gamepad does not roll new dice")
	ok(App.screen.hints()[0][0] == "order", "the hint shows the button that does")
	luck = App.screen.luck
	await dev.step("pad x")
	await dev.frames(2)
	ok(App.screen.luck == luck + 1, "and that button rolls them")
	await dev.step("device mouse")
	await dev.step("key N")
	await dev.frames(2)
	ok(App.screen.luck == luck + 2, "so does N on a keyboard")
	await App.go("test_range", {"id": id})
	await dev.frames(3)
	var depth: int = App._stack.size()
	await _push("Change ship")
	await dev.frames(4)
	ok(App.screen_name == "designer", "the range sends the ship to the board")
	App.screen.model.rename("Changed Mind")
	await dev.step("back")
	await dev.frames(6)
	ok(App.screen_name == "test_range" and App.screen.design["name"] == "Changed Mind" and App.screen.design_id == id, "and tests it as it was changed there: " + App.screen.design["name"])
	ok(App.screen.info["setup"]["sides"][0]["ships"][0]["design"]["name"] == "Changed Mind", "also in the battle")
	await _push("Change ship")
	await dev.frames(4)
	await _push("Back to the range")
	await dev.frames(6)
	ok(App.screen_name == "test_range" and App._stack.size() == depth, "going to and fro piles up no pages")
	await App.go("designer", {"id": id})
	await dev.frames(3)
	depth = App._stack.size()
	await _push("Test fire")
	await dev.frames(4)
	await _push("Change ship")
	await dev.frames(4)
	ok(App.screen_name == "designer" and App._stack.size() == depth, "nor from the board to the range and back")
	await App.home()


func _any_text(n: Node, words: Array) -> bool:
	for l: Label in n.find_children("*", "Label", true, false):
		if l.text in words and l.is_visible_in_tree():
			return true
	return false


# ---- workshop ----

func _workshop() -> void:
	Saves.profile["designs"] = {}
	Saves.profile["fleets"] = {}
	App.allow_saves = true
	for r in Replays.list(): Replays.remove(r["id"])
	var d: Dictionary = Core.stock_designs()[3]["design"]
	var f := FleetDraw.fleet(5000, DraftRules.new(), 9)
	var b := Fleet.battle(f, FleetDraw.fleet(5000, DraftRules.new(), 12, true), {"env": "ice", "seed": 77, "base": Places.base(2), "ambush": 1})
	var codes := {"design": Core.to_code("design", d), "fleet": Core.to_code("fleet", f.data()), "setup": Core.to_code("setup", b)}
	await App.go("workshop")
	await dev.frames(2)
	var s: Screen = App.screen
	for kind in codes:
		ok(codes[kind] is String, "%s makes a code: %s" % [kind, Core.error])
		var before := [Saves.design_list().size(), Fleet.kept().size(), Replays.list().size()]
		ok(s.look_inside(codes[kind]) == "", "%s opens" % kind)
		await dev.frames(2)
		ok(before == [Saves.design_list().size(), Fleet.kept().size(), Replays.list().size()], "looking keeps nothing")
		s.keep_incoming()
		await dev.frames(2)
		ok(s._items().size() == 1, "%s is kept" % kind)
	ok(Replays.setup(s.args["pick"])["seed"] == 77, "a kept battle has its dice")
	# Out and in again through a file.
	var path := Saves.dir + "/smoke_share.sd1"
	ok(ShareFiles.write(path, codes["design"]) == "" and ShareFiles.read(path) == [codes["design"], ""], "a file holds the same code")
	s._dropped(PackedStringArray([path]))
	await dev.frames(2)
	ok(s._incoming.get("kind", "") == "design" and s._incoming["notes"][0][1].contains("already"), "a dropped file is looked into, and a twin gets a new name")
	s.keep_incoming()
	ok(Saves.design_list().size() == 2, "and kept beside the first")
	# Nothing hostile gets further than a sentence.
	for bad in ["", "hello", "SD1-", codes["design"].left(80), codes["fleet"].replace("a", "b"), "SD1-D" + "A".repeat(130000), "SD9-Dxxxxxxxx", "<script>alert(1)</script>", "../../etc/passwd", "SD1-R" + codes["design"].substr(5)]:
		var why: String = s.look_inside(bad)
		ok(why.length() > 8 and why.ends_with(".") and not why.contains("json"), "refused in words: %s -> %s" % [bad.left(16), why])
		ok(s._incoming.is_empty(), "and nothing is shown")
	# From other versions of the game. Drawings outlive the rules; battles do not.
	var rules := int(Core.version["rules"])
	var cat := int(Core.catalog["version"])
	ok(other_version("D", d, rules, cat).begins_with("SD1-D") and s.look_inside(other_version("D", d, rules, cat)) == "", "a code made here by hand is a real one: " + Core.error)
	ok(s.look_inside(other_version("D", d, rules - 1, cat)) == "" and s.look_inside(other_version("F", Core.from_code("fleet", codes["fleet"]), rules - 1, cat)) == "", "a drawing and a fleet from older rules open")
	s._incoming = {}
	for x in [[other_version("R", b, rules - 1, cat), "older rules"], [other_version("R", b, rules + 1, cat), "newer version"], [other_version("D", d, rules, cat + 1), "newer version"], ["SD2-Dabcdefgh", "different version"]]:
		var why: String = s.look_inside(x[0])
		ok(why.contains(x[1]) and s._incoming.is_empty(), "and what cannot be opened says why: " + why)
		if x[1] != "older rules":
			ok(why.contains("Update the game") or why.contains("You have version"), "and what to do about it")
	# Every single letter that goes missing or changes is noticed.
	var let_in := 0
	for i in range(0, codes["design"].length(), 7):
		for bad: String in [codes["design"].erase(i), codes["design"].left(i) + ("x" if codes["design"][i] != "x" else "y") + codes["design"].substr(i + 1)]:
			if s.look_inside(bad) == "": let_in += 1
	ok(let_in == 0, "no code with one letter wrong gets in: %d did" % let_in)
	var raw := FileAccess.open(path, FileAccess.WRITE)
	raw.store_buffer(PackedByteArray([0, 255, 254, 13, 80, 75, 3, 4]))
	raw.close()
	ok(ShareFiles.read(path)[1].contains("not a Second Draft file"), "a file of something else is refused")
	raw = FileAccess.open(path, FileAccess.WRITE)
	raw.store_string("A".repeat(400000))
	raw.close()
	ok(ShareFiles.read(path)[1].contains("too big"), "so is a huge one")
	ok(ShareFiles.read("user://no_such_file.sd1")[1] != "", "and one that is not there")
	DirAccess.remove_absolute(path)
	ok(ShareFiles.safe_name("..\\evil/na:me*?") == "evilname", "file names are made safe: " + ShareFiles.safe_name("..\\evil/na:me*?"))
	# Replays: rename, favourite, watch, prune, delete.
	s.args["tab"] = "replays"
	s._fill(true)
	var id: String = s._picked["id"]
	Replays.change(id, {"title": "The long one"})
	s._star(s._picked)
	await dev.frames(1)
	ok(Replays.list()[0]["about"]["title"] == "The long one" and Replays.list()[0]["about"]["star"], "renamed and starred")
	for i in 15:
		b["seed"] = 1000 + i
		Replays.note(b, "Fight %d" % i, {})
	ok(Replays.list().size() == Replays.RECENT + 1, "old ones make room, kept ones stay: %d" % Replays.list().size())
	await _push("Watch")
	ok(last.get("purpose", "") == "replay", "a battle can be watched again")
	await _play()
	ok(App.screen_name == "workshop", "and back to the workshop")
	# A shared fleet is there on the very first visit to the skirmish page as well.
	Saves.profile.erase("skirmish")
	s = App.screen
	ok(s.look_inside(codes["fleet"]) == "", "a fleet's code opens")
	await dev.frames(2)
	await _push("Fight it")
	await dev.frames(6)
	ok(App.screen_name == "skirmish" and App.screen.theirs.ships.map(func(x: Dictionary) -> String: return x["name"]) == f.ships.map(func(x: Dictionary) -> String: return x["name"]) and not App.screen.mine.ships.is_empty(), "the shared fleet stands on the other side: " + App.screen.theirs.name)
	await App.go("workshop", {"tab": "replays"})
	await dev.frames(3)
	# Taking a battle to the skirmish page keeps the line-ups that make way for it.
	var mine := FleetDraw.fleet(3000, DraftRules.new(), 21)
	var theirs := FleetDraw.fleet(3000, DraftRules.new(), 22, true)
	mine.name = "Old Hands"
	theirs.name = "Visitors"
	Saves.profile["skirmish"] = {"mine": mine.data(), "theirs": theirs.data()}
	Saves.profile["fleets"] = {}
	await _push("Change the fleets")
	ok(UI.top_sheet() != null and UI.top_sheet().find_children("*", "Label", true, false).any(func(l: Label) -> bool: return "\"Old Hands\" and \"Visitors\"" in l.text and "under Fleets" in l.text), "it asks first, and says what makes way")
	await _push("Leave it")
	ok(App.screen_name == "workshop" and Fleet.kept().is_empty() and Saves.profile["skirmish"]["mine"] == mine.data(), "saying no changes nothing")
	await _push("Change the fleets")
	await _push("Take it there")
	await dev.frames(8)
	ok(App.screen_name == "skirmish" and App.screen.mine.ships[0]["name"] == b["sides"][0]["ships"][0]["name"], "saying yes brings the battle's fleets")
	ok(Fleet.kept().size() == 2 and Fleet.kept().all(func(e: Dictionary) -> bool: return e["fleet"]["ships"] in [mine.data()["ships"], theirs.data()["ships"]]), "and the two that were there are on the shelf")
	FleetSheets.shelf(App.screen.desk, 0)
	await dev.frames(2)
	ok(UI.top_sheet().find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text == "Old Hands"), "where Fleets shows them")
	var now: Dictionary = App.screen.mine.data()
	await _push("Send these")
	ok(App.screen.mine.data() != now, "a kept fleet takes the place of the one on the page")
	await _push("Undo")
	ok(App.screen.mine.data() == now, "which one press brings back")
	ok(Fights.makes_way({"setup": b}).is_empty() and Fights.makes_way({"mine": theirs.data()}).size() == 1 and Fights.makes_way({"theirs": mine.data()}).size() == 1, "only a side that is replaced, and by something else, makes way")
	Saves.profile["skirmish"]["mine"] = mine.data()
	ok(Fights.makes_way({"mine": theirs.data()}).is_empty(), "nor is a fleet kept twice")
	for r in Replays.list(): Replays.remove(r["id"])
	App.allow_saves = false


## A code as a version with these rules and this catalogue would have written it. The middle is packed without being pressed smaller.
static func other_version(letter: String, data: Dictionary, rules: int, cat: int) -> String:
	var json := JSON.stringify({"rules": rules, "catalog": cat, "data": data}).to_utf8_buffer()
	var bytes := PackedByteArray([1, json.size() & 255, json.size() >> 8, ~json.size() & 255, (~json.size() >> 8) & 255]) + json
	var body := letter + Marshalls.raw_to_base64(bytes).replace("+", "-").replace("/", "_").replace("=", "")
	var crc := 0xFFFFFFFF
	for x in body.to_ascii_buffer():
		crc ^= x
		for i in 8:
			crc = (crc >> 1) ^ (0xEDB88320 if crc & 1 else 0)
	crc ^= 0xFFFFFFFF
	for i in 5:
		body += "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"[(crc >> (i * 6)) & 63]
	return "SD1-" + body


# ---- by gamepad alone ----

func _by_pad() -> void:
	Settings.pad = true
	Settings.device_changed.emit(true)
	Saves.profile["answers"] = {}
	await App.home()
	await App.go("challenges", {"id": "first_coat"})
	await dev.frames(3)
	await dev.step("pad a") # Draw an answer
	ok(App.screen.args["answer"], "pad: to the answer")
	await dev.frames(3)
	await dev.step("pad a") # the empty place
	ok(UI.top_sheet() != null, "pad: the chooser opens")
	await dev.step("pad dpad_down")
	await dev.step("pad a")
	await dev.frames(3)
	ok(App.screen.mine.ships.size() == 1, "pad: a ship is chosen")
	await dev.step("pad select")
	await dev.frames(2)
	last = {}
	await dev.step("pad a")
	ok(last.get("purpose", "") == "challenge", "pad: and sent")
	await _play()
	ok(UI.top_sheet() != null and get_focus() != null, "pad: the result has somewhere to press")
	await dev.step("pad b")
	await dev.step("pad b")
	await dev.frames(2)
	ok(not App.screen.args["answer"], "pad: B goes to the shelves")
	for name in ["skirmish", "duel", "workshop", "challenges", "main_menu", "designs", "settings", "credits"]:
		await App.go(name)
		await dev.frames(3)
		_all_reachable(name)
	for k: float in [1.0, 1.6]:
		Settings.set_v("access/text_scale", k)
		await App.go("designer", {"hull": "destroyer_lark"})
		await dev.frames(5)
		_all_reachable("the panels of the drawing board at %d%%" % (k * 100), App.screen.deck_tabs.get_child(0))
	Settings.set_v("access/text_scale", 1.0)
	Settings.pad = false
	Settings.device_changed.emit(false)


## A tap that is over within one frame leaves the button as large as it was; so does a long press.
func _tap() -> void:
	await App.home()
	await dev.frames(3)
	var presses := [0]
	var b := UI.button("Tap", func() -> void: presses[0] += 1)
	b.position = Vector2(700, 300)
	App.screen.add_child(b)
	await dev.frames(2)
	var at := b.get_global_rect().get_center()
	await dev._mouse(at)
	for held: float in [0.0, 0.1]:
		var least := 1.0
		dev._button(at, MOUSE_BUTTON_LEFT, true)
		if held > 0.0:
			await dev.get_tree().create_timer(held).timeout
			least = b.scale.x
		dev._button(at, MOUSE_BUTTON_LEFT, false)
		await dev.get_tree().create_timer(0.45).timeout
		ok(b.scale.is_equal_approx(Vector2.ONE), "a button pressed for %.1f s is its own size again: %s" % [held, b.scale])
		ok(held == 0.0 or least < 0.99, "and dips while it is held: %.3f" % least)
	ok(presses[0] == 2, "both presses count: %d" % presses[0])
	b.queue_free()


func get_focus() -> Control:
	return dev.get_viewport().gui_get_focus_owner()


## Walks the focus in four directions from where it lands; every button that shows must be found.
func _all_reachable(what: String, from: Control = null) -> void:
	var root: Node = UI.top_sheet() if UI.top_sheet() else App.screen
	var start: Control = App.first_focus_in(UI.top_sheet().body) if UI.top_sheet() else App.screen.first_focus()
	if from: start = from
	var found := {}
	var todo := [start]
	while not todo.is_empty():
		var c: Control = todo.pop_back()
		if c == null or found.has(c) or not root.is_ancestor_of(c):
			continue
		found[c] = true
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			todo.append(c.find_valid_focus_neighbor(side))
	var missed := []
	for b: BaseButton in root.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL and not found.has(b):
			missed.append(b.text if b is Button and b.text != "" else str(b.get_meta("tip", b.name)))
	ok(missed.is_empty(), "%s: a gamepad reaches everything, but not %s" % [what, missed])


# ---- big words, small screens ----

func _sizes() -> void:
	Saves.profile["designs"] = {}
	for s in Core.stock_designs().slice(0, 4): Saves.put_design(s["design"])
	Settings.set_v("play/captions", true)
	for size in [Vector2i(1600, 900), Vector2i(1280, 800), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		dev.get_window().size = size
		for k: float in [0.8, 1.6]:
			Settings.set_v("access/text_scale", k)
			for at in [["skirmish", {}], ["challenges", {"id": "corrected"}], ["challenges", {"id": "four_of_a_kind", "answer": true}], ["duel", {}], ["workshop", {}]]:
				await App.go(at[0], at[1].duplicate())
				await dev.frames(5)
				_inside("%s at %d%% on %s" % [at[0], k * 100, size])
			for name in ["main_menu", "designs", "settings", "credits"]:
				await App.go(name)
				await dev.frames(4)
				_buttons_inside("%s at %d%% on %s" % [name, k * 100, size])
			App._caption("[a long caption, shield fails on the port side]")
			ok(App.get_viewport().get_visible_rect().encloses(App._captions.get_global_rect()) and not App._captions.get_global_rect().intersects(App._strip.get_child(0).get_global_rect()), "captions stay clear of the hints at %d%%" % (k * 100))
			await _board_fits("%d%% on %s" % [k * 100, size])
	Settings.set_v("play/captions", false)
	Settings.set_v("access/text_scale", 1.0)
	dev.get_window().size = Vector2i(1600, 900)


## Nothing that shows may leave the picture, and the ships must keep a fair share of it.
func _inside(what: String) -> void:
	var s: Screen = App.screen
	var view := s.get_viewport_rect().grow(2)
	var desk: FleetDesk = s.desk
	for c: Control in desk.head_row.get_children() + desk.foot.get_children():
		ok(view.encloses(c.get_global_rect()), "%s: %s stays in the picture: %s of %s" % [what, c.get_class(), c.get_global_rect(), view])
	ok(desk.foot.get_global_rect().end.y < view.end.y - 30, "%s: the foot leaves room for the hints" % what)
	ok(desk.lineup.size.y > view.size.y * 0.33, "%s: the ships keep %d%% of the height" % [what, desk.lineup.size.y / view.size.y * 100])


## The drawing board: no panel over another, none outside, and room for the ship between them.
func _board_fits(what: String) -> void:
	for hull in ["destroyer_lark", "cruiser_bastion"]:
		await App.go("designer", {"design": Core.autofill(Core.new_design("Broad Side", hull), "balanced"), "view": "outside"})
		await dev.frames(6)
		var d: Screen = App.screen
		var view := d.get_viewport_rect().grow(1)
		for mode in ["outside", "all", 1]:
			d.set_mode(mode)
			await dev.frames(5)
			var boxes := {"tabs": d.deck_tabs, "info": d.info, "tools": d.tools["bar"], "numbers": d._right_scroll, "shelf": d.picker}
			for a in boxes:
				ok(view.encloses(boxes[a].get_global_rect()), "board %s, %s, %s: %s stays in the picture: %s" % [what, hull, mode, a, boxes[a].get_global_rect()])
				for b in boxes:
					ok(a >= b or not boxes[a].get_global_rect().grow(-1).intersects(boxes[b].get_global_rect().grow(-1)), "board %s, %s, %s: %s and %s keep apart: %s %s" % [what, hull, mode, a, b, boxes[a].get_global_rect(), boxes[b].get_global_rect()])
			var ship: float = (d.picker.get_global_rect().position.y - d.info.get_global_rect().end.y) / view.size.y
			ok(ship > 0.4, "board %s, %s: the ship keeps its room: %d%%" % [what, hull, ship * 100])
			ok(d._right.get_combined_minimum_size().y <= d._right_scroll.size.y + 1 or UI.big_text(), "board %s: numbers and problems fit" % what)


## Every button that is not in a scrolling list is wholly in the picture.
func _buttons_inside(what: String) -> void:
	var view := App.screen.get_viewport_rect().grow(1)
	for b: BaseButton in App.screen.find_children("*", "BaseButton", true, false):
		var up: Node = b
		while up and not up is ScrollContainer: up = up.get_parent()
		if b.is_visible_in_tree() and up == null:
			ok(view.encloses(b.get_global_rect()), "%s: \"%s\" stays in the picture: %s" % [what, b.text if b is Button else "", b.get_global_rect()])
	for l: ScrollContainer in App.screen.find_children("*", "ScrollContainer", true, false):
		ok(view.encloses(l.get_global_rect()) and l.size.y > 100, "%s: the list keeps its room: %s" % [what, l.get_global_rect()])


# ---- with the real battle screen ----

func _see_it_through(what: String) -> void:
	var n := 0
	while (App.screen_name != "battle" or App.screen.world == null) and n < 600:
		await dev.frames(1)
		n += 1
	ok(App.screen_name == "battle" and App.screen.world != null, "%s: the battle opens" % what)
	if App.screen_name != "battle":
		return
	App.screen.finish()
	await dev.frames(4)
	await _push("Continue")
	await dev.frames(8)


func _for_real() -> void:
	await App.home()
	Saves.profile["medals"] = {}
	Saves.profile["answers"] = {}
	Saves.profile.erase("skirmish")
	await App.go("skirmish")
	App.screen._draw_theirs()
	await _push("Fight")
	await _see_it_through("skirmish")
	ok(App.screen_name == "skirmish" and not App.screen._go_button.disabled, "and back to the same two fleets")
	await App.go("challenges", {"id": "first_coat", "answer": true})
	await dev.frames(3)
	App.screen.mine.add(FleetDraw.one("corvette_dart", "balanced", 5, App.screen.desk.rules[0]))
	await _push("Send them")
	await _see_it_through("challenge")
	ok(App.screen_name == "challenges" and UI.top_sheet() != null and Saves.profile["medals"]["first_coat"]["tries"] == 1, "the challenge is judged")
	# The result sends the player back to the battle, not to a report that is gone.
	await _push("See the battle again")
	for i in 200:
		if App.screen_name == "battle" and App.screen.after: break
		await dev.frames(1)
	ok(App.screen_name == "battle" and App.screen.after != null, "at its report")
	await _push("Ships")
	await dev.frames(3)
	var side: Control = App.screen.after._side
	ok(side.get_global_rect().end.x <= App.screen.size.x - UI.MARGIN + 1.0, "which keeps to its margin: %s" % side.get_global_rect())
	await _push("Continue")
	await dev.frames(8)
	ok(UI.top_sheet() != null and Saves.profile["medals"]["first_coat"]["tries"] == 1, "and it comes back to the same result, judged once")
	UI.close_sheets()
	await App.home()
	await App.go("duel")
	var b: Dictionary = App.screen.bout
	for i in 2:
		b["fleets"][i] = FleetDraw.fleet(3000, DraftRules.new(), 40 + i, i == 1).data()
	App.screen._show("reveal")
	await dev.frames(3)
	await _push("Fight")
	await _see_it_through("duel")
	ok(App.screen_name == "duel" and b["log"].size() == 1, "the duel's round is counted")
	await App.home()
	await App.go("workshop")
	ok(App.screen.look_inside(Core.to_code("setup", Fleet.battle(Fleet.make(b["fleets"][0]), Fleet.make(b["fleets"][1])))) == "", "a battle's code opens")
	await dev.frames(3)
	await _push("Watch")
	await _see_it_through("replay")
	ok(App.screen_name == "workshop", "and back to the workshop")
