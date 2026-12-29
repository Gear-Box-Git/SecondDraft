class_name WarTeach
extends RefCounted
## Lessons given when they are needed, once each, beside the thing they are about.


## Looks at the war every second or two and says at most one thing.
static func look(w: Node) -> void:
	if w.busy or w.base_view != null or UI.top_sheet() != null:
		return
	var v: Dictionary = w.view
	var h: WarHud = w.hud
	var pad: bool = Settings.pad
	for o in v["objectives"]:
		if o["state"] == "open" and o["goal"]["k"] == "feed_guns":
			if Hints.once("map_fix", "Her guns are empty", "The shells are aboard but cannot reach the lift. Choose this job and the crane takes you straight to the store that has to move.", h._jobs):
				return
			return # one thing at a time in the first minutes
	var free: Array = v["squads"].filter(func(q: Dictionary) -> bool: return not q["locked"])
	if free.is_empty():
		return
	if Hints.once("map_move", "Sending a squad", ("The stick moves the cursor. Press X for the list of orders at that spot." if pad else "Right-click where the squad should go. Right-click a ship, a wreck or a base to deal with it. Press O for every order there is."), h._squads):
		return
	if v["enemies"].any(func(e: Dictionary) -> bool: return e["now"]):
		if Hints.once("map_enemy", "They are in sight", "When two squads meet they fight, and the ships do it by themselves. What you drew is what you get. Pause whenever you like and think."):
			return
	if v["t"] > 40 and Hints.once("map_speed", "Time", "Pause at any moment; orders can still be given. Hold this to hurry through the quiet parts.", h._hold):
		return
	for q in free:
		if q["docked"] == null and q["fuel"] < 0.35:
			if Hints.once("map_fuel", "Fuel", "%s is running low. Dock it at a base and it fills up, rearms and mends by itself. A dry squad crawls, but always gets home." % q["name"], h._squads):
				return
	if not v["wrecks"].is_empty() and free.any(func(q: Dictionary) -> bool: return q["cargo_room"] > 0.0):
		if Hints.once("map_wreck", "Wrecks are worth having", "Send a hauler to cut one up. The parts go on your shelves, and you may learn to make them. The other side wants them too."):
			return
	if not v["zones"].is_empty() and not free.is_empty():
		for q in free:
			if q["env"] in ["dust", "rocks", "ice", "wreckfield"] and q["docked"] == null:
				if Hints.once("map_hide", "Somewhere to hide", "A squad that lies still in dust, rocks, ice or wrecks is hard to see. Give it the order to lie in wait, and it strikes first from close in."):
					return
	if v["bases"].any(func(b: Dictionary) -> bool: return not b["berth"].is_empty()):
		if Hints.once("map_berth", "A ship is waiting", "New ships wait in the berth until they join a squad. Open the base, then Ships and squads.", h._bases):
			return


## What choosing a job does: takes the player to where it is done, and says how.
static func show_job(w: Node, o: Dictionary) -> void:
	var g: Dictionary = o["goal"]
	if o["state"] == "open" and g["k"] == "feed_guns":
		fix_guns(w)
		return
	if o["at"] != null:
		w.go_to(WarBelt.v3(o["at"]))
	if o["hint"] != "":
		UI.toast(o["hint"])


## Straight to the drawing board with the ship whose store does not reach the lift, on the right deck.
static func fix_guns(w: Node) -> void:
	for q in w.view["squads"]:
		if q["docked"] == null or q["locked"]:
			continue
		for s in q["ships"]:
			var d: Dictionary = w.belt._designs.get(s["design"], {})
			if d.is_empty():
				continue
			var c := Core.check(d)
			var fed: Array = c.get("fed", [])
			for i in d["inside"].size():
				if Core.part(d["inside"][i]["part"]).get("kind", "") == "ammo" and i not in fed:
					var b: Dictionary = w.own_base(q["docked"])
					if b.is_empty():
						continue
					w.to_drawing_board(b, d, s["id"], d["inside"][i]["deck"])
					return
	UI.toast("Dock the ship first; the crane is at the base.")
