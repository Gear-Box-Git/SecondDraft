extends Node
## A long evening: hundreds of screens, dozens of battles, hours of map time, with what it costs written down as it goes.
## SMOKE=long SMOKE_TIMEOUT=900 tools/smoke.sh     ROUNDS=40 how many times round.

const PLACES := ["designs", "designer", "workshop", "skirmish", "challenges", "duel", "conquest", "campaign", "settings", "test_range", "credits", "main_menu"]
const HULLS := ["destroyer_lark", "corvette_wren", "cruiser_bastion", "destroyer_shrike", "carrier_rookery", "bomber_anvil"]

var smoke: Node
var dev: Node
var play: Node
var screens := 0
var battles := 0
var map_time := 0.0


func ok(good: bool, what: String) -> void:
	smoke.ok(good, what)


func go(place: String, args := {}) -> void:
	await App.go(place, args)
	screens += 1
	await dev.frames(3)


## [objects, nodes, orphans, resources, engine memory in MB, all memory in MB]
func measure() -> Array:
	await dev.frames(5)
	var all := 0.0
	if FileAccess.file_exists("/proc/self/statm"):
		var f := FileAccess.open("/proc/self/statm", FileAccess.READ)
		all = int(f.get_line().get_slice(" ", 1)) * 4096.0 / 1048576.0
	return [int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, all]


func run() -> void:
	var rounds := int(OS.get_environment("ROUNDS")) if OS.get_environment("ROUNDS") != "" else 40
	App.allow_saves = true
	await load("res://tests/demo.gd").fill()
	App.allow_saves = true
	Saves.profile["seen"] = {"designer": true, "ammo": true, "computer": true, "core": true, "suggest": true}
	var log := []
	play = load("res://tests/war_play.gd").new()
	play.smoke = smoke
	play.dev = dev
	add_child(play)
	print("     round  screens  battles  map    objects  nodes  orphans  resources  engine MB  all MB")
	for r in rounds:
		await _round(r)
		if r % 5 == 4 or r == 0:
			await App.home()
			var m := await measure()
			log.append(m)
			print("     %5d  %7d  %7d  %5s  %7d  %5d  %7d  %9d  %9.1f  %6.0f" % [r + 1, screens, battles, UI.clock(map_time), m[0], m[1], m[2], m[3], m[4], m[5]])
	if log.size() >= 5:
		# The first rounds fill what is kept on purpose (models, pictures, checked designs). After that it must stand still.
		var a: Array = log[2]
		var b: Array = log[-1]
		ok(b[2] <= a[2] and b[2] == 0, "no nodes are left outside the tree: %d" % b[2])
		ok(b[1] <= a[1] + 5, "nodes stand still: %d, then %d" % [a[1], b[1]])
		ok(b[0] <= a[0] * 1.02, "objects stand still: %d, then %d" % [a[0], b[0]])
		# Without a picture the engine keeps some 50 bytes for every control ever made, in a table that grows by doubling:
		# 2 to 3 MB for a hundred screens. With a picture it does not (measured: 440,000 controls, nothing).
		ok(b[4] <= a[4] + 10.0 + screens * 0.03, "the engine's memory stands still: %.1f MB, then %.1f" % [a[4], b[4]])
		ok(b[5] <= a[5] * 1.25, "so does all memory: %.0f MB, then %.0f" % [a[5], b[5]])
	for f in ["campaign", "war_campaign", "war_conquest"]: Saves.remove(f)
	App.allow_saves = false


func _round(r: int) -> void:
	smoke._ears.errors.clear()
	for place: String in PLACES:
		match place:
			"designer":
				await go(place, {"hull": HULLS[r % HULLS.size()]})
				var m: DesignModel = App.screen.model
				m.replace_all("fill", Core.autofill(m.design, "balanced"))
				await dev.frames(2)
				for sheet in ["Orders", "Shutdown list", "Versions"]:
					await dev.step("push " + sheet)
					await dev.step("back")
			"workshop":
				await go(place, {"tab": ["designs", "fleets", "replays"][r % 3]})
			_:
				await go(place)
	# A battle, looked at here and there, and what comes after it.
	var setup: Dictionary = smoke.setup(100 + r)
	Fights.begin({"setup": setup, "purpose": "skirmish", "title": "Round %d" % r})
	await _on("battle")
	if App.screen_name == "battle":
		var s := App.screen
		for k in 100:
			if s.hud != null: break
			await dev.frames(1)
		for k in 4:
			s.seek(s.world.seconds * k / 3.0)
			await dev.frames(2)
		s.leave()
		await dev.frames(6)
		battles += 1
	# The belt: some minutes of it, with every battle that comes.
	WarGame.next_seed = 50 + r
	if r % 2 == 0:
		ok(WarGame.start_conquest({"size": "small", "faction": "halyard", "seed": 50 + r % 7}, "journeyman"), "a war: " + Core.error)
	elif WarGame.campaign_new("journeyman"):
		ok(WarGame.start_mission(), "a mission: " + Core.error)
	await go("war", {"resume": true})
	var got: Array = await play._play_on(12.0)
	battles += got[0]
	map_time += got[1]
	await play.until(func() -> bool: return App.screen_name != "war" or not App.screen._finished, 200)
	if App.screen_name == "war" and not App._busy and App.screen.view["battle"] == null and App.screen.view["status"] == "running" and not App.screen.view["bases"].is_empty():
		UI.close_sheets()
		var id: int = App.screen.view["bases"][0]["id"]
		App.screen.open_base(id)
		await dev.frames(2)
		for open: Callable in [BaseSheets.build, BaseSheets.ships, BaseSheets.stock]:
			open.call(App.screen, id)
			await dev.frames(1)
			UI.close_sheets()
		App.screen.close_base()
	if WarGame.live and App.screen_name == "war" and App.screen.view["status"] == "running" and not App._busy:
		WarGame.save_auto()
		await go("war", {"load": WarGame.auto_name()})
		ok(App.screen_name == "war" and WarGame.live, "and it opens again: " + Core.error)
	WarGame.live = false
	await App.home()
	for e: String in smoke._ears.errors.slice(0, 3):
		ok(false, "round %d: %s" % [r, e])
	smoke._ears.errors.clear()


func _on(place: String) -> void:
	for k in 200:
		if App.screen_name == place and not App._busy:
			screens += 1
			return
		await dev.frames(1)
