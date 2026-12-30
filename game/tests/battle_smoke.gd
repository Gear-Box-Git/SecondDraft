extends RefCounted
## The battle screen, looking back, the cutaway, withdrawal, practice and the test range. Part of tools/smoke.sh;
## SMOKE=battle_screen, battle_after, battle_withdraw, battle_practice or test_range runs one group.

var s: Node


func run(smoke: Node, only: String) -> void:
	s = smoke
	for t in ["battle_screen", "battle_after", "battle_withdraw", "battle_practice", "test_range"]:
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
	b.see_inside(1)
	await s.dev.frames(2)
	s.ok(b.inside != null and b.inside._rooms.size() == b.world.ships[1].design["inside"].size(), "a ship can be opened")
	b.seek(3.0)
	b.next_ship(1)
	await s.dev._action("cutaway", 0.0)
	s.ok(b.inside == null and b.after.visible, "and shut again")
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
