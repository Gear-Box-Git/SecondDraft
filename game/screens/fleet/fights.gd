class_name Fights
extends RefCounted
## The way to the battle screen, for every mode that is not the war. Each fight goes on the list of recent replays.

## Tests put a Callable here to stand in for the battle screen: it is given the arguments.
static var stand_in := Callable()


## `args` as the battle screen takes them (setup, purpose, title, then, ..).
static func begin(args: Dictionary) -> void:
	var then: Callable = args.get("then", Callable())
	# Not `args` itself: it would hold this function and this function it, and the whole battle would stay in memory.
	var setup: Dictionary = args["setup"]
	var title: String = args.get("title", "Battle")
	args["then"] = func(r: Dictionary) -> void:
		Replays.note(r.get("setup", setup), title, r.get("info", {}))
		if then.is_valid():
			then.call(r)
		else:
			App.back()
	if stand_in.is_valid():
		stand_in.call(args)
	elif App.has_screen("battle"):
		App.go("battle", args)
	else:
		UI.toast("The battle screen is not here yet.", "bad")


## Opens a battle that is already over at its report. It is not noted again.
static func look_back(args: Dictionary) -> void:
	if stand_in.is_valid():
		stand_in.call(args)
	else:
		App.go("battle", args)


static func watch(setup: Dictionary, title: String) -> void:
	var a := {"setup": setup, "purpose": "replay", "title": title, "then": func(_r: Dictionary) -> void: App.back()}
	if stand_in.is_valid():
		stand_in.call(a)
	elif App.has_screen("battle"):
		App.go("battle", a)
	else:
		UI.toast("The battle screen is not here yet.", "bad")


## Takes fleets to the skirmish page: {setup}, {mine} or {theirs}. A line-up there that would make way, and is not kept yet,
## goes on the shelf first; the player is asked.
static func to_skirmish(args: Dictionary) -> void:
	var lost := makes_way(args)
	if not lost.is_empty():
		var names := " and ".join(lost.map(func(f: Fleet) -> String: return "\"%s\"" % f.name))
		if not await UI.confirm("Take it to the skirmish?", "%s in your last skirmish will make way. You find %s again under Fleets there." % [names, "both" if lost.size() > 1 else "it"], "Take it there", "Leave it"):
			return
		for f: Fleet in lost:
			f.keep()
	App.go("skirmish", args)


## The fleets on the skirmish page that `args` would replace and that are nowhere else.
static func makes_way(args: Dictionary) -> Array:
	var out := []
	var state: Variant = Saves.profile.get("skirmish")
	if not state is Dictionary:
		return out
	var ships := func(f: Fleet) -> Array: return f.ships.map(func(s: Dictionary) -> Array: return [s["name"], s["design"]])
	for i in 2:
		var k: String = ["mine", "theirs"][i]
		if not state.has(k) or not (args.has("setup") or args.has(k)):
			continue
		var here := Fleet.make(state[k])
		var next := Fleet.from_side(args["setup"]["sides"][i]) if args.has("setup") else Fleet.make(args[k])
		var known := [next] + Fleet.kept().map(func(e: Dictionary) -> Fleet: return Fleet.make(e["fleet"])) + out
		if not here.ships.is_empty() and not known.any(func(f: Fleet) -> bool: return ships.call(f) == ships.call(here)):
			out.append(here)
	return out
