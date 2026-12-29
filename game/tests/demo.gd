extends RefCounted
## A lived-in profile for pictures and tests: ships drawn, fleets kept, medals won, battles fought. Step `demo` in app/dev.gd.


static func fill() -> void:
	App.allow_saves = true
	var ids := []
	for s in Core.stock_designs().slice(0, 9):
		ids.append(Saves.put_design(s["design"]))
	Saves.put_design(Core.new_design("Half a Mind", "destroyer_lark"))
	Saves.star_design(ids[2], true)
	var free := DraftRules.new()
	var a := FleetDraw.fleet(5000, free, 1)
	a.keep()
	var b := FleetDraw.fleet(5200, free, 3, true)
	b.keep()
	for r in Replays.list():
		Replays.remove(r["id"])
	for i in 3:
		var setup := Fleet.battle(a, b, {"env": Places.ALL[i]["id"], "seed": i + 1})
		var bt := await Core.run_battle(setup)
		Replays.note(setup, "%s against %s" % [a.name, b.name], Core.info(bt))
	var all := Core.challenges()
	for i in 7:
		Saves.profile["medals"][all[i]["id"]] = {"medal": ["gold", "silver", "bronze"][i % 3], "tries": 3, "losses": 0, "secs": 61.0, "hull": 0.62, "lost": 0, "scrap": 2075}
	App.allow_saves = false
