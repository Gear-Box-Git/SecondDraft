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


static func watch(setup: Dictionary, title: String) -> void:
	var a := {"setup": setup, "purpose": "replay", "title": title, "then": func(_r: Dictionary) -> void: App.back()}
	if stand_in.is_valid():
		stand_in.call(a)
	elif App.has_screen("battle"):
		App.go("battle", a)
	else:
		UI.toast("The battle screen is not here yet.", "bad")
