class_name WarGuide
extends RefCounted
## For an Apprentice: one line that always says what to do next, worked out from what the player can see.
## Never gives anything away: it reads the same view as the screen.


static func wanted() -> bool:
	return WarGame.difficulty == "apprentice" and Settings.get_v("play/hints")


## {text, at (Vector3 or null), base (id to open, or -1), fix (true: take me to the drawing board)}. {} when there is nothing to say.
## `{action}` in the text is drawn as the key or button. What to do is worked out in `core/src/war/advice.rs`, where it is also tested
## by playing every mission by it; here it only gets the words for the mouse or the pad.
static func next(w: Node) -> Dictionary:
	if not wanted() or w.view.is_empty() or w.view["status"] != "running":
		return {}
	var s := Core.war_advice()
	if s.is_empty():
		return {}
	var text: String = s["text"]
	if s["send"] != null:
		text = (text + " " + _send(w, s["send"])).strip_edges()
	return {"text": text, "at": WarBelt.v3(s["at"]) if s["at"] != null else null, "base": s["base"] if s["base"] != null else -1, "fix": s["fix"]}


## "Choose Lark squad, then right-click Kiln to raid it."
static func _send(w: Node, o: Dictionary) -> String:
	var pick: String = "" if w.chosen == o["squad"] else "Choose %s, then " % o["name"]
	var how: String
	if o.get("pick") != null:
		how = "open the orders list on %s with {map_order}, and pick \"%s\"" % [o["to"], o["pick"]]
	else:
		how = ("point at %s and press {map_order}" if Settings.pad else "right-click %s") % o["to"]
		if o["why"] != "":
			how += " " + o["why"]
	if pick == "":
		how = how.substr(0, 1).to_upper() + how.substr(1)
	return "%s%s." % [pick, how]


## What pressing the line does.
static func follow(w: Node, s: Dictionary) -> void:
	if s["fix"]:
		WarTeach.fix_guns(w)
	elif s["base"] >= 0:
		w.open_base(s["base"])
	elif s["at"] != null:
		w.go_to(s["at"])
