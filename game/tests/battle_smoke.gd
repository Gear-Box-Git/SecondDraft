extends RefCounted
## The battle screen, looking back, the cutaway, withdrawal, practice and the test range. Part of tools/smoke.sh;
## SMOKE=battle_screen, battle_views, battle_openings, battle_after, battle_withdraw, battle_practice or test_range runs one group.

var s: Node


func run(smoke: Node, only: String) -> void:
	s = smoke
	for t in ["battle_screen", "battle_views", "battle_openings", "battle_after", "battle_withdraw", "battle_practice", "test_range"]:
		if only != "" and not t in only.split(","):
			continue
		var before: int = s._failed
		var start := Time.get_ticks_msec()
		s._ears.errors.clear()
		await call("test_" + t)
		for e: String in s._ears.errors.slice(0, 5):
			s.ok(false, "error: " + e)
		print("%s %s (%d ms)" % ["ok  " if s._failed == before else "FAIL", t, Time.get_ticks_msec() - start])


func _stock(id: String) -> Dictionary:
	for d in Core.stock_designs():
		if d["id"] == id: return d["design"]
	return {}


func _setup(a: Array, b: Array, env := "clear", dice := 5, base: Variant = null) -> Dictionary:
	var side := func(f: String, list: Array, first: int) -> Dictionary:
		var ships := []
		for i in list.size():
			ships.append({"id": first + i, "name": "%s %d" % [f.capitalize(), i + 1], "design": _stock(list[i]), "condition": null, "traits": []})
		return {"faction": f, "name": "", "ships": ships}
	return {"rules": Core.version["rules"], "seed": dice, "env": env, "ambush": null, "base": base, "withdraw": [], "sides": [side.call("halyard", a, 1), side.call("ember", b, 101)]}


func _open(set_up: Dictionary, more := {}) -> Screen:
	var a := {"setup": set_up, "purpose": "skirmish", "withdraw_side": 0}
	a.merge(more, true)
	await App.go("battle", a)
	await s.dev.frames(2)
	return App.screen


## What is drawn right now, as numbers.
func _picture(b: Screen) -> Array:
	var out := [b.director.cam.global_transform]
	for k: String in b.world._mm:
		out.append(b.world._mm[k].buffer if b.world._mm[k].instance_count > 0 else PackedFloat32Array())
	for x: ShipBody in b.world.ships:
		out.append([x.transform, x.visible, x.frame.duplicate(true)])
	return out


func test_battle_screen() -> void:
	for env in [["clear", null], ["ice", null], ["wreckfield", null], ["dust", {"name": "Depot", "walls": 1.0, "guns": [1, 1, 1, 1], "tier": 1}]]:
		var b := await _open(_setup(["lark_standard", "rookery_wings"], ["shrike_hunter", "wren_cutter"], env[0], 5, env[1]))
		s.ok(b.world != null, "%s: the battle opens" % env[0])
		if b.world == null: return
		# Rewind: the picture at a time does not depend on how we got there.
		var at: float = b.world.seconds * 0.4
		b.seek(at)
		var first := _picture(b)
		for t in [0.0, b.world.seconds, at + 3.0, at + 0.1]:
			b.seek(t)
		b.seek(at)
		s.ok(_picture(b) == first, "%s: the same moment is the same picture however it is reached" % env[0])
	var b: Screen = App.screen
	b.hold(false)
	var was: float = b.t
	await s.dev.frames(6)
	s.ok(b.t > was, "it plays")
	for a in ["pause", "faster", "slower", "next_ship", "prev_ship", "next_moment", "prev_moment", "cam_reset"]:
		await s.dev._action(a, 0.0)
	s.ok(b.after == null and b.director.mode == "director", "the camera is handed back")
	# Two ships of one name are told apart, on their tags and in the story.
	var twins := _setup(["lark_standard", "lark_standard"], ["shrike_hunter"])
	for x in twins["sides"][0]["ships"]:
		x["name"] = "Umbrella"
	b = await _open(twins)
	var names: Array = b.info["setup"]["sides"][0]["ships"].map(func(x: Dictionary) -> String: return x["name"])
	s.ok(names == ["Umbrella", "Umbrella II"], "ships that share a name get numbers")
	# The words under the clock agree with how it ends.
	b = await _open(_setup(["lark_standard"], ["shrike_hunter", "wren_cutter", "shrike_hunter"]))
	b.seek(0.0)
	var start: Array = load("res://screens/battle/battle_words.gd").lead(b.world, 0)
	b.seek(b.world.seconds)
	var end: Array = load("res://screens/battle/battle_words.gd").lead(b.world, 0)
	var won: int = {"side0": 0, "side1": 1}.get(b.info["outcome"]["verdict"], -1)
	s.ok(float(start[1]) < 0.5, "one against three starts behind")
	s.ok(won < 0 or (float(end[1]) > 0.5) == (won == 0), "who is ahead at the end is who won")
	await s.dev._action("next_ship", 0.0)
	s.ok(b.director.mode == "follow", "next ship follows one")
	await s.dev._action("go_back", 0.0)
	s.ok(b.director.mode == "director" and App.screen == b, "back lets the camera go first")
	await s.dev._action("go_back", 0.0)
	s.ok(b.after != null, "and then goes to the result")
	await _by_pad()


## Every hint on the strip does what it says when the gamepad is used, whatever button has the focus.
func _by_pad() -> void:
	Settings.pad = true
	Settings.device_changed.emit(true)
	var b := await _open(_setup(["lark_standard", "rookery_wings"], ["shrike_hunter", "wren_cutter"]))
	b.hold()
	await s.dev.frames(3)
	var focus: Control = b.first_focus()
	focus.grab_focus()
	await s.dev.step("pad dpad_right")
	var first: float = b.t
	b.hold()
	await s.dev.step("pad dpad_right")
	s.ok(first > 0.0 and b.t > first, "pad: right goes to the next key moment, and the next: %.1f, %.1f" % [first, b.t])
	b.hold()
	await s.dev.step("pad dpad_left")
	s.ok(b.t < first + 1.0, "pad: left goes back one: %.1f" % b.t)
	b.hold()
	await s.dev.step("pad dpad_up")
	var one: int = b.picked
	await s.dev.step("pad dpad_up")
	s.ok(one >= 0 and b.picked >= 0 and b.picked != one, "pad: up goes from ship to ship")
	s.ok(focus.has_focus(), "pad: and none of it moves the focus")
	await s.dev.step("pad ls:right")
	s.ok(not focus.has_focus(), "pad: the left stick does")
	await s.dev.step("pad y")
	await s.dev.frames(3)
	s.ok(b.inside != null, "pad: Y looks inside")
	var shown: int = b.inside.ship
	await s.dev.step("pad dpad_up")
	s.ok(b.inside != null and b.inside.ship != shown, "pad: up shows the next ship's rooms")
	await s.dev.step("pad y")
	await s.dev.frames(3)
	s.ok(b.inside == null, "pad: and Y goes back outside")
	for i in 3:
		if b.after == null: await s.dev.step("pad b")
	await s.dev.frames(4)
	s.ok(b.after != null and s.get_viewport().gui_get_focus_owner() != null, "pad: B goes to the result")
	Settings.pad = false
	Settings.device_changed.emit(false)


## The first view of every challenge: whoever is in it is in it whole, in a wide window and in a squarer one.
func _first_views(views: GDScript) -> void:
	var hulls := {"corvette": "corvette_dart", "carrier": "carrier_rookery", "destroyer": "destroyer_lark", "cruiser": "cruiser_bastion", "bomber": "bomber_anvil"}
	var seen := 0
	for c: Dictionary in Core.challenges():
		var may: Array = c["limits"].get("classes", [])
		var ship: Dictionary = FleetDraw.one(hulls.get(may[0], "destroyer_lark") if not may.is_empty() else "destroyer_lark", "balanced", 5, DraftRules.make(c["limits"]))
		var set_up := {}
		for n in range(mini(2, c["limits"]["ships"]), 0, -1): # two if they may go, else one
			set_up = Core.challenge_setup(c["id"], range(n).map(func(_i: int) -> Dictionary: return ship))
			if not set_up.is_empty(): break
		if set_up.is_empty():
			continue
		seen += 1
		for size: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 800)]:
			s.dev.get_window().size = size
			var b := await _open(set_up, {"purpose": "challenge"})
			b.hold()
			b.seek(0.0)
			await s.dev.frames(1)
			var cut: Array = views.cut(b)
			s.ok(cut.is_empty(), "%s on %s: nobody is cut by the edge of the first view: %s" % [c["name"], size, cut])
	s.dev.get_window().size = Vector2i(1600, 900)
	s.ok(seen >= 20, "the first view of %d challenges was looked at" % seen)


## A made-up battle with up to six ships a side: plain, a raid, an ambush by either side, or a raid with an ambush.
func _made_up(dice: int, kind: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = dice * 7919 + hash(kind)
	var all: Array = Core.stock_designs().map(func(d: Dictionary) -> String: return d["id"])
	var sides := [[], []]
	for list: Array in sides:
		for i in (1 if kind == "duel" else rng.randi_range(1, 6)):
			list.append(all[rng.randi_range(0, all.size() - 1)])
	var base: Variant = null
	if "raid" in kind:
		var guns := range(rng.randi_range(1, 6)).map(func(_i: int) -> float: return 1.0)
		base = {"name": "Kiln", "walls": 1.0, "guns": guns, "tier": rng.randi_range(1, 3)}
	var out := _setup(sides[0], sides[1], ["clear", "dust", "rocks", "ice", "giant", "wreckfield"][rng.randi_range(0, 5)], dice, base)
	if "ambush" in kind:
		out["ambush"] = rng.randi_range(0, 1)
	return out


## The first view of made-up battles, all through it: every ship is in it whole, and the near side of the base, in 16:9, 21:9 and 4:3 windows.
## OPENINGS="100,140" looks at seeds from 100 up to 139 instead; LOUD=1 prints a line for each.
func test_battle_openings() -> void:
	var views: GDScript = load("res://tests/battle_views.gd")
	var seeds := OS.get_environment("OPENINGS").split_floats(",") if OS.has_environment("OPENINGS") else PackedFloat64Array([701, 704])
	var loud := OS.get_environment("LOUD") != ""
	for dice in range(int(seeds[0]), int(seeds[1])):
		for kind: String in ["duel", "plain", "raid", "ambush", "raid and ambush"]:
			var set_up := _made_up(dice, kind)
			var done := await Core.run_battle(set_up)
			s.ok(done != null, "%s %d is fought: %s" % [kind, dice, Core.error])
			if done == null: continue
			for size: Vector2i in [Vector2i(1600, 900), Vector2i(1680, 720), Vector2i(1200, 900)]:
				s.dev.get_window().size = size
				var b := await _open(set_up, {"battle": done})
				b.hold()
				var first: Dictionary = b.director.plan[0]
				var bad := []
				var small := []
				var fronts := []
				var hidden := []
				for k in 5:
					b.seek(lerpf(0.0, first["t1"] - 0.02, k / 4.0))
					await s.dev.frames(1)
					bad.append(views.cut(b).size())
					small.append(views.sizes(b))
					fronts.append(views.base_out(b))
					hidden.append(views.covered(b).size())
				var what := "%s %d on %s" % [kind, dice, size]
				s.ok(first["t1"] >= minf(2.4, b.world.seconds), "%s: the first view lasts long enough to take in: %.1f s" % [what, first["t1"]])
				s.ok(bad.max() == 0, "%s: nobody is cut by the edge of the first view: %s" % [what, bad])
				s.ok(small[0][0] == b.world.ships.size(), "%s: every ship is in it: %d of %d" % [what, small[0][0], b.world.ships.size()])
				s.ok(fronts.max() == 0, "%s: and so is the near side of the base: %s corners out" % [what, fronts])
				s.ok(small[0][2] > 0.04, "%s: and ships are not made tiny for it: %.3f of its width on average" % [what, small[0][2]])
				if loud: print("%s %d %s, %d v %d, %s for %.1f s: cut %s, sizes %s, base out %s, under %s" % [kind, dice, size, set_up["sides"][0]["ships"].size(), set_up["sides"][1]["ships"].size(), first["kind"], first["t1"], bad, small[0], fronts, hidden])
	s.dev.get_window().size = Vector2i(1600, 900)


## The automatic camera, in figures: see battle_views.gd. Three battles like the concept's hero, duel and raid.
func test_battle_views() -> void:
	var views: GDScript = load("res://tests/battle_views.gd")
	await _first_views(views)
	var crucible := {"name": "The Crucible", "walls": 1.0, "guns": [1, 1, 1, 1, 1, 1], "tier": 3}
	var fights := {
		"two lines": _setup(["bastion_fort", "lark_lancer", "lark_racks", "wren_picket"], ["halberd_side", "bastion_racks", "shrike_hunter", "anvil_plated"], "clear", 5),
		"duel": _setup(["bastion_fort"], ["bastion_racks"], "clear", 3),
		"raid": _setup(["anvil_drop", "anvil_drop", "kestrel_dash", "lark_escort"], ["shrike_hunter"], "dust", 4, crucible)}
	for name: String in fights:
		var b := await _open(fights[name])
		var d: Director = b.director
		var end: float = b.world.seconds
		var whole: bool = d.plan[0]["t0"] == 0.0 and d.plan.back().has("end")
		var short := 0
		for i in d.plan.size() - 1:
			if i > 0 and absf(d.plan[i]["t0"] - d.plan[i - 1]["t1"]) > 0.06: whole = false
			if d.plan[i]["t1"] - d.plan[i]["t0"] < 1.2: short += 1
		s.ok(whole and absf(d.plan[-2]["t1"] - end) < 0.06, "%s: every moment has its view" % name)
		s.ok(short == 0, "%s: no view is gone before it is seen (%d)" % [name, short])
		var again := Director.new()
		again.world = b.world
		again.cam = d.cam
		again._make_plan()
		var same := again.plan.size() == d.plan.size()
		for i in mini(again.plan.size(), d.plan.size()):
			var at: float = (d.plan[i]["t0"] + d.plan[i]["t1"]) * 0.5
			same = same and again.view(again.plan[i], at) == d.view(d.plan[i], at)
		s.ok(same, "%s: the same battle is always filmed the same way" % name)
		var m: Dictionary = views.measure(b)
		print("     %s: %s" % [name, m])
		s.ok(m["astern"] <= 0.15, "%s: seldom seen from behind (%s)" % [name, m["astern"]])
		s.ok(m["length"] >= 0.75, "%s: hulls are seen along their length (%s)" % [name, m["length"]])
		s.ok(m["both"] >= 0.70, "%s: both sides are in the picture (%s)" % [name, m["both"]])
		s.ok(m["big"] >= 0.28, "%s: and large (%s)" % [name, m["big"]])
		s.ok(views.measure(b, d.plan[0]["t0"], d.plan[0]["t1"])["both"] == 1.0, "%s: it opens on both sides" % name)
		if name == "raid":
			s.ok(m["fell"] > 5 and m["bombs"] >= 0.9, "every bomb is seen to land (%s of %d)" % [m["bombs"], m["fell"]])
			var h: PackedFloat32Array = b.battle.heard(0.0, end)
			for i in range(0, h.size(), 12):
				if h[i] == 1.0 and h[i + 1] == 6.0:
					var before: int = views.puffs_at(b, h[i + 11] - 0.05, Vector3(h[i + 6], h[i + 7], h[i + 8]))
					var after: int = views.puffs_at(b, h[i + 11] + 0.4, Vector3(h[i + 6], h[i + 7], h[i + 8]))
					s.ok(after > before + 3, "a bomb goes off where it struck (%d, then %d)" % [before, after])
					break
		# The view left behind the result.
		b.finish()
		await s.dev.frames(3)
		d._blend = 0.0
		b._look(0.0)
		s.ok(d.plan[d.shot_at(b.t)].has("end"), "%s: the result has a view of its own" % name)
		if name != "raid": # both were defeats
			s.ok(b.world.ships[b.watching()].side == 0 and b.world.ships[b.watching()].is_lost(b.t), "%s: after a defeat it speaks of the ship that was lost" % name)
		var bad: Array = views.crowders(b)
		s.ok(bad.is_empty(), "%s: no ship is cut off or shows its engines large behind the result: %s" % [name, bad])
	# Less movement: the camera glides nowhere and never shakes. Less flashing: the flashes are told.
	var b: Screen = App.screen
	b.watch_again()
	b.hold()
	Settings.set_v("access/reduced_motion", true)
	b.director.shake(1.0)
	s.ok(b.director._shake == 0.0, "less movement: no shaking")
	b.director.follow(0)
	b.director.give_back()
	s.ok(b.director._blend == 0.0, "less movement: no gliding")
	Settings.set_v("access/reduced_motion", false)
	Settings.set_v("access/reduced_flashing", true)
	var mat: ShaderMaterial = b.world.get_node("puffs").material_override
	s.ok(mat.get_shader_parameter("flash") == 0.0, "less flashing reaches the blasts")
	Settings.set_v("access/reduced_flashing", false)
	s.ok(mat.get_shader_parameter("flash") == 1.0, "and lets go again")


## Names in the see-inside view of every ship at the end, wrecks first of all: they cover neither one another nor a panel.
func _names_apart(b: Screen) -> void:
	for i in b.world.ships.size():
		b.see_inside(i)
		await s.dev.frames(3)
		var list: Array = b.inside.notes()
		var clash := 0
		for k in list.size():
			var box: Rect2 = list[k]["box"]
			if box.intersects(b.inside._left.get_rect()) or box.intersects(b.inside._bottom.get_rect()): clash += 1
			for j in k:
				if box.intersects(list[j]["box"]): clash += 1
			for j in b.inside._rooms.size():
				if box.has_point(b.inside.view.screen(b.inside.view.part_point(j))): clash += 1
		s.ok(clash == 0, "%s: names lie clear of one another, of the rooms and of the panels (%d clash)" % [b.world.ships[i].ship_name, clash])
		var hurt: int = Array(b.inside._rooms).filter(func(v: float) -> bool: return v < 0.98).size()
		s.ok(list.size() <= BattleCutaway.NAMES and (hurt == 0) == list.is_empty(), "%s: %d hurt rooms, %d names" % [b.world.ships[i].ship_name, hurt, list.size()])
		b.see_inside()
		await s.dev.frames(1)


func test_battle_after() -> void:
	var left := [false]
	var b := await _open(_setup(["lark_standard"], ["lark_gunline"]), {"then": func(r: Dictionary) -> void: left[0] = r.has("info") and r["battle"] is SdBattle})
	b.finish()
	await s.dev.frames(2)
	s.ok(b.after != null, "the aftermath opens")
	for i in b.info["moments"].size():
		b.go_moment(i)
		var told := 0
		var m: Dictionary = b.info["moments"][i]
		for x: Array in b.after._steps(m):
			if x[1] != null: told += 1
		s.ok(told == m["chain"].size(), "moment %d: every cause can be gone to" % (i + 1))
	for tab in ["ships", "advice", "moments"]:
		b.after._open_tab(tab)
		await s.dev.frames(1)
		s.ok(b.after._box.get_child_count() > 0, "%s has something in it" % tab)
	await _advice_offers(b)
	b.see_inside(1)
	await s.dev.frames(2)
	s.ok(b.inside != null and b.inside._rooms.size() == b.world.ships[1].design["inside"].size(), "a ship can be opened")
	b.seek(3.0)
	b.next_ship(1)
	await s.dev._action("cutaway", 0.0)
	s.ok(b.inside == null and b.after.visible, "and shut again")
	b.seek(b.world.seconds)
	await _names_apart(b)
	b.set_speed(-2.0)
	var was: float = b.t
	await s.dev.frames(4)
	s.ok(b.t < was, "it runs backwards")
	b.watch_again()
	await s.dev.frames(2)
	s.ok(b.after == null and b.hud.visible, "it can be watched again")
	b.finish()
	var code: Variant = Core.to_code("setup", b.args["setup"])
	var again: Variant = Core.from_code("setup", code) if code != null else null
	s.ok(again != null and Core.info(await Core.run_battle(again))["hash"] == b.info["hash"], "the replay code plays the same battle")
	b.leave()
	s.ok(left[0], "leaving hands the result over")
	# One that came through whole: nothing has to change, so nothing is offered to be tried on it but the plain choice of a ship.
	b = await _open(_setup(["bastion_fort"], ["wren_cutter"]))
	b.finish()
	await s.dev.frames(2)
	s.ok(b.info["advice"].any(func(a: Dictionary) -> bool: return a["fix"].begins_with("Nothing here has to change")), "an easy win is told that nothing has to change: %s" % [b.info["advice"]])
	await _advice_offers(b)
	s.ok(s.dev.find_button("Halyard 1") != null and s.dev.find_button("Try it on Halyard 1") == null, "and the ship can still be changed by choice")


## "Try it on .." stands under each piece of advice that a change to that ship can follow, and under no other.
func _advice_offers(b: Screen) -> void:
	b.after._open_tab("advice")
	await s.dev.frames(1)
	var mine: int = b.my_side()
	var want := []
	for a: Dictionary in b.info["advice"]:
		var x: ShipBody = b.world.ships[b.after._index_of(int(a["ship"]))]
		if (mine < 0 or x.side == mine) and not a["code"] in ["lead", "worn"]:
			want.append("Try it on " + x.ship_name)
	var got: Array = b.after._box.find_children("*", "Button", true, false).map(func(x: Button) -> String: return x.text).filter(func(t: String) -> bool: return t.begins_with("Try it on"))
	s.ok(got == want, "what can be tried is offered, and nothing else: %s, %s" % [got, want])


func test_battle_withdraw() -> void:
	var b := await _open(_setup(["bastion_fort", "lark_standard"], ["halberd_side", "shrike_hunter"]))
	b.seek(9.0)
	s.ok(b.withdraw_open(), "the squad can be called home")
	var first: SdBattle = b.battle
	b.withdraw()
	await s.dev.frames(3)
	s.ok(UI.top_sheet() != null, "it asks first")
	var yes: Variant = s.dev.find_button("Withdraw")
	for x in UI.top_sheet().find_children("*", "Button", true, false):
		if x.text == "Withdraw": yes = x
	yes.pressed.emit()
	for i in 200:
		await s.dev.frames(1)
		if b.battle != first: break
	s.ok(b.battle != first, "the battle is run again with the order in it")
	s.ok(not b.withdraw_open(), "the order is given once")
	for k in 90:
		var t := k / 10.0
		if first.ships_at(t) != b.battle.ships_at(t) or first.shots_alive(t).size() != b.battle.shots_alive(t).size():
			s.ok(k >= 89, "the past is the same up to the order, but differs at %.1f" % t)
			break
	s.ok(b.info["outcome"]["verdict"] == "side1" or b.info["outcome"]["how"] in ["withdrew", "destroyed", "mutual"], "and it ends")
	b.hold()


func test_battle_practice() -> void:
	var b := await _open(_setup(["lark_standard"], ["lark_gunline"]))
	b.finish()
	b.refight(0, _stock("lark_wall"))
	for i in 300:
		await s.dev.frames(1)
		if App.screen != b and App.screen_name == "battle" and App.screen.world and not App._busy: break
	var c: Screen = App.screen
	s.ok(c != b and c.args["setup"]["sides"][0]["ships"][0]["design"]["name"] == _stock("lark_wall")["name"], "the changed ship fights the same battle")
	c.finish()
	c.after._toggle_compare()
	c.seek(8.0)
	await s.dev.frames(2)
	s.ok(c.after.compare != null and c.after.compare._worlds.size() == 2, "both can be seen side by side")
	c.after._toggle_compare()
	c.leave()
	await s.dev.frames(20)
	s.ok(App.screen_name == "battle" and App.screen.after != null, "and back to the first battle's result")


func test_test_range() -> void:
	await App.go("test_range", {"design": _stock("lark_racks")})
	for k in ["hulk", "dummy", "mover", "fleet", "stock:wren_picket"]:
		await App.screen.choose(k, "close_in")
		var a: Dictionary = App.screen.about()
		s.ok(a["seconds"] > 3.0 and a["weapons"] > 0, "%s: a test runs (%s, %.0f s)" % [k, a["how"], a["seconds"]])
		if k == "hulk":
			s.ok(App.screen.info["outcome"]["ships"][0]["damage_dealt"] > 0.0 and App.screen.info["outcome"]["ships"][0]["damage_taken"] == 0.0, "a hulk takes it and gives nothing back")
	await App.home()
